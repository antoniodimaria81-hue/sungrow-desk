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
    property string appVersion: Model.VERSION
    property real nowSec: Date.now() / 1000
    readonly property var statusInfo: Model.overallStatus(snapshot, nowSec)
    readonly property bool opened: panelLoader.item ? panelLoader.item.opened : false
    readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing : false

    function refresh() {
        nowSec = Date.now() / 1000
        liveFile.reload()
    }
    function open() {
        refresh()
        if (panelLoader.item) panelLoader.item.open()
    }
    function close() { if (panelLoader.item) panelLoader.item.close() }
    function toggle() { if (panelLoader.item) panelLoader.item.toggle() }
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

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    onBarChanged: injectPanel()
    Component.onCompleted: {
        manifestFile.reload()
        refresh()
    }

    FileView {
        id: manifestFile
        path: decodeURIComponent(String(Qt.resolvedUrl("manifest.json")).replace(/^file:\/\//, ""))
        printErrors: false
        onLoaded: {
            try {
                var m = JSON.parse(text())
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

    Timer {
        interval: root.opened ? 1000 : 2000
        running: true
        repeat: true
        onTriggered: root.refresh()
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
        text: (root.statusInfo.ok ? "" : "⚠ ") + Model.formatBar(root.snapshot, root.nowSec)
        foreground: root.statusInfo.ok ? (root.bar ? root.bar.barForeground : Commons.Color.foreground) : Commons.Color.urgent
        tooltipText: root.statusInfo.ok ? "Sungrow Desk · Click to open" : ("Sungrow Desk · " + root.statusInfo.text)
        onPressed: function(b) {
            if (b === Qt.MiddleButton) root.refresh()
            else root.toggle()
        }
    }
}

