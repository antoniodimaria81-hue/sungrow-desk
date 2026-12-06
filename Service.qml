import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    property var shell: null
    property var manifest: null

    readonly property string collectorPath: decodeURIComponent(String(Qt.resolvedUrl("collector/collector.py")).replace(/^file:\/\//, ""))
    readonly property string configEnvPath: Quickshell.env("HOME") + "/.config/sungrow-desk/config.env"

    property bool destroying: false
    property bool pendingRestart: false
    property var pendingCommand: null
    property bool unconfigured: false
    property string lastConfigText: ""

    function inlineSettings() {
        var cfg = shell && shell.barConfig ? shell.barConfig : null
        var layout = cfg && cfg.layout ? cfg.layout : null
        if (!layout) return null
        var sections = ["left", "centerBegin", "center", "centerEnd", "tray", "right"]
        for (let s = 0; s < sections.length; s++) {
            const list = layout[sections[s]]
            if (!Array.isArray(list)) continue
            for (let i = 0; i < list.length; i++) {
                const entry = list[i]
                if (entry && typeof entry === "object" && entry.id === "sungrow.desk") {
                    return entry
                }
            }
        }
        return null
    }

    function inlineArgs() {
        var s = inlineSettings()
        if (!s) return []
        var args = []
        if (s.host !== undefined && s.host !== null && String(s.host).trim() !== "") {
            args.push("--host", String(s.host).trim())
        }
        if (s.port !== undefined && s.port !== null && String(s.port).trim() !== "") {
            args.push("--port", String(s.port).trim())
        }
        if (s.unitId !== undefined && s.unitId !== null && String(s.unitId).trim() !== "") {
            args.push("--unit-id", String(s.unitId).trim())
        }
        if (s.sbsUnits !== undefined && s.sbsUnits !== null) {
            if (Array.isArray(s.sbsUnits)) {
                args.push("--sbs-units", s.sbsUnits.join(","))
            } else {
                args.push("--sbs-units", String(s.sbsUnits).trim())
            }
        }
        return args
    }

    readonly property string desiredArgsJson: JSON.stringify(inlineArgs())

    function onConfigEnvLoaded(txt) {
        var normalized = String(txt || "")
        if (normalized !== lastConfigText) {
            lastConfigText = normalized
            unconfigured = false
            reconcileTimer.restart()
        }
    }

    function applyCollectorState() {
        if (destroying) return
        retryTimer.stop()
        var cmd = ["/usr/bin/python3", "-B", root.collectorPath].concat(JSON.parse(root.desiredArgsJson))
        if (collector.running) {
            pendingCommand = cmd
            pendingRestart = true
            collector.running = false
            return
        }
        pendingRestart = false
        pendingCommand = null
        collector.command = cmd
        collector.running = true
    }

    FileView {
        id: configEnvFile
        path: root.configEnvPath
        watchChanges: true
        printErrors: false
        onLoaded: root.onConfigEnvLoaded(text())
        onFileChanged: reload()
        onLoadFailed: {
            if (root.lastConfigText !== "") {
                root.lastConfigText = ""
                reconcileTimer.restart()
            }
        }
    }

    Timer {
        id: reconcileTimer
        interval: 60
        repeat: false
        onTriggered: root.applyCollectorState()
    }

    Timer {
        id: retryTimer
        interval: 5000
        repeat: false
        onTriggered: if (!root.destroying) root.applyCollectorState()
    }

    Timer {
        id: unconfiguredWatchTimer
        interval: 3000
        repeat: true
        running: root.unconfigured && !root.destroying
        onTriggered: configEnvFile.reload()
    }

    Process {
        id: collector
        running: false
        onExited: function(code, status) {
            if (root.destroying) return
            if (root.pendingRestart) {
                root.pendingRestart = false
                if (root.pendingCommand) collector.command = root.pendingCommand
                root.pendingCommand = null
                collector.running = true
                return
            }
            if (code === 2) {
                root.unconfigured = true
                return
            }
            retryTimer.restart()
        }
    }

    onShellChanged: reconcileTimer.restart()
    onDesiredArgsJsonChanged: {
        unconfigured = false
        reconcileTimer.restart()
    }

    Component.onCompleted: {
        configEnvFile.reload()
        reconcileTimer.restart()
    }

    Component.onDestruction: {
        destroying = true
        reconcileTimer.stop()
        retryTimer.stop()
        unconfiguredWatchTimer.stop()
        collector.running = false
    }
}
