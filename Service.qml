import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Item {
    id: root
    visible: false

    property var shell: null
    property var manifest: null

    readonly property string collectorPath: decodeURIComponent(String(Qt.resolvedUrl("collector/collector.py")).replace(/^file:\/\//, ""))
    readonly property string configEnvPath: Quickshell.env("HOME") + "/.config/sungrow-desk/config.env"
    readonly property string liveCachePath: Quickshell.env("HOME") + "/.cache/sungrow-desk/live.json"

    property bool destroying: false
    property bool pendingRestart: false
    property var pendingCommand: null
    property bool unconfigured: false
    property string lastConfigText: ""
    property bool configReady: false
    property string lastLiveText: ""

    property string lastAlertedState: ""
    property int offGridState: -1
    property bool lowBatArmed: true
    property var notifyQueue: []

    readonly property var parsedEnv: Model.parseConfigEnv(lastConfigText)

    function inlineSettings() {
        const cfg = shell && shell.barConfig ? shell.barConfig : null
        const layout = cfg && cfg.layout ? cfg.layout : null
        if (!layout) return null
        const sections = ["left", "centerBegin", "center", "centerEnd", "tray", "right"]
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
        const s = inlineSettings()
        if (!s) return []
        const args = []
        if (!parsedEnv.host && s.host !== undefined && s.host !== null && String(s.host).trim() !== "") {
            args.push("--host", String(s.host).trim())
            if (s.port !== undefined && s.port !== null && String(s.port).trim() !== "") {
                args.push("--port", String(s.port).trim())
            }
        }
        if (!parsedEnv.hasUnitId && s.unitId !== undefined && s.unitId !== null && String(s.unitId).trim() !== "") {
            args.push("--unit-id", String(s.unitId).trim())
        }
        if (!parsedEnv.hasSbsUnits && s.sbsUnits !== undefined && s.sbsUnits !== null) {
            if (Array.isArray(s.sbsUnits)) {
                args.push("--sbs-units", s.sbsUnits.join(","))
            } else {
                args.push("--sbs-units", String(s.sbsUnits).trim())
            }
        }
        return args
    }

    readonly property string desiredArgsJson: JSON.stringify(inlineArgs())
    readonly property string connectionSignature: [
        parsedEnv.host,
        parsedEnv.port,
        parsedEnv.unitId,
        parsedEnv.sbsUnits,
        desiredArgsJson
    ].join("|")

    function onConfigEnvLoaded(txt) {
        const normalized = String(txt || "")
        if (normalized !== lastConfigText) {
            lastConfigText = normalized
        }
    }

    function applyCollectorState() {
        if (destroying || !configReady) return
        retryTimer.stop()
        const cmd = ["/usr/bin/python3", "-B", root.collectorPath].concat(JSON.parse(root.desiredArgsJson))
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

    function enqueueNotification(urgency, title, body) {
        if (destroying) return
        notifyQueue.push({ urgency: urgency, title: title, body: body })
        pumpNotifyQueue()
    }

    function pumpNotifyQueue() {
        if (destroying || notifyProc.running || notifyQueue.length === 0) return
        const next = notifyQueue.shift()
        notifyProc.command = ["omarchy-notification-send", "--app-name", "Sungrow Desk", "-u", next.urgency, next.title, next.body]
        notifyProc.running = true
    }

    function evaluateNotifications(rawText) {
        if (destroying || !configReady || !rawText || !rawText.trim()) return
        let snap = null
        try {
            snap = JSON.parse(rawText)
        } catch (e) {
            return
        }
        const nowSec = Date.now() / 1000
        if (!snap || !snap.values || !Model.isFresh(snap.updated, nowSec, 60)) return

        const vals = snap.values
        const stateRaw = vals.sg_inverter_state
        const state = typeof stateRaw === "string" ? stateRaw.trim() : ""

        if (state) {
            const faultStates = [
                "Fault",
                "Emergency Stop",
                "Communicate fault",
                "Update Failed",
                "AFCI self-test shutdown",
                "Derating Running",
                "Warn Running"
            ]
            const isFault = faultStates.indexOf(state) !== -1 || state.indexOf("Unknown running state") === 0
            if (parsedEnv.notifyFault) {
                if (isFault && state !== lastAlertedState) {
                    lastAlertedState = state
                    const urg = (state.indexOf("Derating") !== -1 || state.indexOf("Warn") !== -1) ? "normal" : "critical"
                    enqueueNotification(urg, "Inverter Alert", "State: " + Model.stripMarkup(state))
                } else if (state === "Running" || state === "Standby" || state === "Initial standby") {
                    lastAlertedState = ""
                }
            } else {
                lastAlertedState = ""
            }

            const offGridStates = [
                "Running (off-grid)",
                "Off-grid Charge",
                "Microgrid Operation",
                "Emergency Charging Operation"
            ]
            const isOffGrid = offGridStates.indexOf(state) !== -1
            if (parsedEnv.notifyOffGrid) {
                if (offGridState === -1) {
                    offGridState = isOffGrid ? 1 : 0
                    if (isOffGrid) {
                        enqueueNotification("critical", "Off-Grid Operation", "Running on battery backup (" + Model.stripMarkup(state) + ")")
                    }
                } else if (isOffGrid && offGridState === 0) {
                    offGridState = 1
                    enqueueNotification("critical", "Off-Grid Operation", "Grid power lost — running on backup")
                } else if (!isOffGrid && offGridState === 1 && state === "Running") {
                    offGridState = 0
                    enqueueNotification("normal", "Grid Restored", "Inverter returned to on-grid operation")
                }
            } else {
                offGridState = isOffGrid ? 1 : 0
            }
        }

        const soc = vals.sg_battery_level
        if (Model.isFiniteNum(soc)) {
            const res = vals.sg_battery_reserved_soc_for_backup
            const minS = vals.uid_sg_battery_min_soc
            const threshold = Math.max(10, (Model.isFiniteNum(res) && res > 0) ? res : ((Model.isFiniteNum(minS) && minS > 0) ? minS : 15))
            if (parsedEnv.notifyLowBattery) {
                if (lowBatArmed && soc <= threshold) {
                    lowBatArmed = false
                    enqueueNotification("normal", "Low Battery (" + Math.round(soc) + "%)", "Reached reserve threshold (" + Math.round(threshold) + "%)")
                } else if (!lowBatArmed && soc >= threshold + 3) {
                    lowBatArmed = true
                }
            } else {
                lowBatArmed = soc >= threshold + 3
            }
        }
    }

    FileView {
        id: configEnvFile
        path: root.configEnvPath
        watchChanges: true
        printErrors: false
        onLoaded: {
            root.onConfigEnvLoaded(text())
            if (!root.configReady) {
                root.configReady = true
                reconcileTimer.restart()
                if (root.lastLiveText) root.evaluateNotifications(root.lastLiveText)
            }
        }
        onFileChanged: reload()
        onLoadFailed: {
            if (root.lastConfigText !== "") {
                root.lastConfigText = ""
            }
            if (!root.configReady) {
                root.configReady = true
                reconcileTimer.restart()
                if (root.lastLiveText) root.evaluateNotifications(root.lastLiveText)
            }
        }
    }

    FileView {
        id: liveWatch
        path: root.liveCachePath
        watchChanges: true
        printErrors: false
        onLoaded: {
            root.lastLiveText = text()
            root.evaluateNotifications(root.lastLiveText)
        }
        onFileChanged: reload()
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

    Process {
        id: notifyProc
        running: false
        onExited: root.pumpNotifyQueue()
    }

    onConnectionSignatureChanged: {
        unconfigured = false
        reconcileTimer.restart()
    }

    Component.onCompleted: {
        configEnvFile.reload()
        liveWatch.reload()
    }

    Component.onDestruction: {
        destroying = true
        notifyQueue = []
        reconcileTimer.stop()
        retryTimer.stop()
        unconfiguredWatchTimer.stop()
        collector.running = false
        notifyProc.running = false
    }
}
