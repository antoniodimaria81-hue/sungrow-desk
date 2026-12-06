import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui as Ui
import "Model.js" as Model

Ui.BarWidget {
    id: root
    moduleName: "sungrow.desk"

    property var snapshot: ({})
    property var historyData: ({ points: [] })
    property var pluginConfig: Model.parseConfigEnv("")
    property string appVersion: Model.VERSION
    property real nowSec: Date.now() / 1000
    property var saveQueue: []
    property var pendingLeaseCmd: null
    property bool destroying: false

    readonly property string ctlPath: decodeURIComponent(String(Qt.resolvedUrl("collector/ctl.py")).replace(/^file:\/\//, ""))
    readonly property var statusInfo: Model.overallStatus(snapshot, nowSec)
    readonly property bool opened: panelLoader.item ? panelLoader.item.opened : false
    readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing : false
    readonly property string activeTab: panelLoader.item ? panelLoader.item.currentTab : "flows"
    readonly property bool fastLeaseActive: root.opened && !!root.pluginConfig.fastPolling

    function refresh() {
        nowSec = Date.now() / 1000
        liveFile.reload()
        if (root.opened) historyFile.reload()
    }
    function open() {
        refresh()
        historyFile.reload()
        configFile.reload()
        if (panelLoader.item) panelLoader.item.open()
    }
    function close() { if (panelLoader.item) panelLoader.item.close() }
    function toggle() {
        if (root.opened) close()
        else open()
    }
    function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

    function injectPanel() {
        if (!panelLoader.item) return
        panelLoader.item.bar = bar
        panelLoader.item.anchorItem = button
        panelLoader.item.hostWidget = root
    }

    function parseLive(raw) {
        nowSec = Date.now() / 1000
        if (!raw || !raw.trim()) return
        try {
            snapshot = JSON.parse(raw)
        } catch (e) {}
    }

    function parseHistory(raw) {
        if (!raw || !raw.trim()) {
            historyData = ({ points: [] })
            return
        }
        try {
            const parsed = JSON.parse(raw)
            historyData = (parsed && Array.isArray(parsed.points)) ? parsed : ({ points: [] })
        } catch (e) {}
    }

    function savePluginConfig(patch) {
        if (!patch) return
        const next = {
            host: patch.host !== undefined ? String(patch.host).trim() : pluginConfig.host,
            port: patch.port !== undefined ? (String(patch.port).trim() || "502") : pluginConfig.port,
            unitId: pluginConfig.unitId,
            sbsUnits: pluginConfig.sbsUnits,
            hasUnitId: pluginConfig.hasUnitId,
            hasSbsUnits: pluginConfig.hasSbsUnits,
            fastPolling: patch.fastPolling !== undefined ? !!patch.fastPolling : pluginConfig.fastPolling,
            notifyFault: patch.notifyFault !== undefined ? !!patch.notifyFault : pluginConfig.notifyFault,
            notifyOffGrid: patch.notifyOffGrid !== undefined ? !!patch.notifyOffGrid : pluginConfig.notifyOffGrid,
            notifyLowBattery: patch.notifyLowBattery !== undefined ? !!patch.notifyLowBattery : pluginConfig.notifyLowBattery
        }
        pluginConfig = next

        const args = ["set"]
        if (patch.host !== undefined) args.push("--host", next.host)
        if (patch.port !== undefined) args.push("--port", next.port)
        if (patch.fastPolling !== undefined) args.push("--fast-polling", next.fastPolling ? "1" : "0")
        if (patch.notifyFault !== undefined) args.push("--notify-fault", next.notifyFault ? "1" : "0")
        if (patch.notifyOffGrid !== undefined) args.push("--notify-offgrid", next.notifyOffGrid ? "1" : "0")
        if (patch.notifyLowBattery !== undefined) args.push("--notify-low-bat", next.notifyLowBattery ? "1" : "0")
        if (args.length === 1) return

        saveQueue.push(["/usr/bin/python3", "-B", root.ctlPath].concat(args))
        pumpSaveQueue()
    }

    function pumpSaveQueue() {
        if (destroying || saveConfigProc.running) return
        if (saveQueue.length === 0) {
            configFile.reload()
            return
        }
        saveConfigProc.command = saveQueue.shift()
        saveConfigProc.running = true
    }

    function runLeaseCmd(args) {
        if (destroying) return
        const cmd = ["/usr/bin/python3", "-B", root.ctlPath].concat(args)
        if (leaseProc.running) {
            pendingLeaseCmd = cmd
            return
        }
        pendingLeaseCmd = null
        leaseProc.command = cmd
        leaseProc.running = true
    }

    implicitWidth: root.vertical ? root.barSize : button.implicitWidth
    implicitHeight: root.vertical ? button.implicitHeight : root.barSize
    onBarChanged: injectPanel()
    onFastLeaseActiveChanged: if (!fastLeaseActive) runLeaseCmd(["unlease"])
    onActiveTabChanged: if (fastLeaseActive) runLeaseCmd(["lease", activeTab])

    Component.onCompleted: {
        manifestFile.reload()
        configFile.reload()
        historyFile.reload()
        refresh()
    }

    Component.onDestruction: {
        destroying = true
        saveQueue = []
        pendingLeaseCmd = null
        if (leaseProc.running) leaseProc.running = false
        if (saveConfigProc.running) saveConfigProc.running = false
    }

    FileView {
        id: manifestFile
        path: decodeURIComponent(String(Qt.resolvedUrl("manifest.json")).replace(/^file:\/\//, ""))
        printErrors: false
        onLoaded: {
            try {
                const m = JSON.parse(text())
                if (m && typeof m.version === "string" && m.version.trim()) {
                    root.appVersion = m.version.trim()
                }
            } catch (e) {}
        }
    }

    FileView {
        id: liveFile
        path: Quickshell.env("HOME") + "/.cache/sungrow-desk/live.json"
        watchChanges: true
        printErrors: false
        onLoaded: root.parseLive(text())
        onFileChanged: reload()
        onLoadFailed: root.snapshot = ({})
    }

    FileView {
        id: historyFile
        path: Quickshell.env("HOME") + "/.cache/sungrow-desk/history.json"
        watchChanges: true
        printErrors: false
        onLoaded: root.parseHistory(text())
        onFileChanged: reload()
        onLoadFailed: root.historyData = ({ points: [] })
    }

    FileView {
        id: configFile
        path: Quickshell.env("HOME") + "/.config/sungrow-desk/config.env"
        watchChanges: true
        printErrors: false
        onLoaded: root.pluginConfig = Model.parseConfigEnv(text())
        onFileChanged: reload()
        onLoadFailed: root.pluginConfig = Model.parseConfigEnv("")
    }

    Timer {
        interval: root.opened ? 1000 : 2000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Timer {
        id: leaseTimer
        interval: 2200
        running: root.fastLeaseActive
        repeat: true
        triggeredOnStart: true
        onTriggered: root.runLeaseCmd(["lease", root.activeTab])
    }

    Process {
        id: leaseProc
        running: false
        onExited: {
            if (!root.destroying && root.pendingLeaseCmd) {
                const cmd = root.pendingLeaseCmd
                root.pendingLeaseCmd = null
                leaseProc.command = cmd
                leaseProc.running = true
            }
        }
    }

    Process {
        id: saveConfigProc
        running: false
        onExited: root.pumpSaveQueue()
    }

    Loader {
        id: panelLoader
        active: true
        visible: false
        source: Qt.resolvedUrl("Panel.qml")
        onLoaded: { root.injectPanel(); Qt.callLater(root.injectPanel) }
    }

    IpcHandler {
        target: "sungrow.desk"
        function refresh(): void { root.refresh() }
        function toggle(): void { root.toggle() }
        function status(): string {
            return JSON.stringify({
                version: root.appVersion,
                ok: root.statusInfo.ok,
                status: root.statusInfo.text,
                updated: root.snapshot.updated || 0,
                keys: root.snapshot.values ? Object.keys(root.snapshot.values).length : 0,
                opened: root.opened
            })
        }
    }

    Ui.WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        fontSize: root.vertical ? Commons.Style.font.caption : Commons.Style.font.body
        horizontalMargin: root.vertical ? 2 : 8.5
        text: root.vertical
            ? ((root.statusInfo.ok ? "☀\n" : "⚠\n") + Model.formatBarVertical(root.snapshot, root.nowSec))
            : ((root.statusInfo.ok ? "" : "⚠ ") + Model.formatBar(root.snapshot, root.nowSec))
        foreground: root.statusInfo.ok ? (root.bar ? root.bar.barForeground : Commons.Color.foreground) : Commons.Color.urgent
        tooltipText: root.statusInfo.ok
            ? (root.vertical ? ("Sungrow Desk · " + Model.formatBar(root.snapshot, root.nowSec)) : "Sungrow Desk · Click to open")
            : ("Sungrow Desk · " + root.statusInfo.text)
        onPressed: function(b) {
            if (b === Qt.MiddleButton) root.refresh()
            else root.toggle()
        }
    }
}
