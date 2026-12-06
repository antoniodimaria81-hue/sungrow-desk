import QtQuick
import Quickshell
import qs.Commons as Commons
import qs.Ui as Ui
import "Model.js" as Model

Ui.Panel {
    id: root
    moduleName: "sungrow.desk"
    manageIpc: false

    property var anchorItem: null
    property var hostWidget: null
    property string currentTab: "flows"
    property string energyPeriod: "daily"

    property bool showPvSeries: true
    property bool showLoadSeries: true
    property bool showSocSeries: true
    property bool savedFlash: false

    readonly property var snap: hostWidget ? hostWidget.snapshot : ({})
    readonly property var historyData: (hostWidget && hostWidget.historyData) ? hostWidget.historyData : ({ points: [] })
    readonly property var cfg: (hostWidget && hostWidget.pluginConfig) ? hostWidget.pluginConfig : Model.parseConfigEnv("")
    readonly property string appVersion: (hostWidget && hostWidget.appVersion) ? hostWidget.appVersion : Model.VERSION
    readonly property real nowSec: hostWidget ? hostWidget.nowSec : (Date.now() / 1000)
    readonly property var statusInfo: hostWidget ? hostWidget.statusInfo : ({ ok: false, text: "Waiting" })
    readonly property var currentSpec: Model.OVERVIEW_SPECS[currentTab] || null
    readonly property var energyData: Model.energyView(snap, nowSec, energyPeriod)
    readonly property var histStats: Model.historyStats(historyData, nowSec)
    readonly property var sbsModules: Model.detectModules(snap)
    readonly property var tabsList: Model.visibleTabs(snap)

    readonly property bool connectionDirty: ipField.text.trim() !== cfg.host || (portField.text.trim() || "502") !== (cfg.port || "502")

    readonly property color solarColor: "#e0af68"
    readonly property color batChargeColor: "#9ece6a"
    readonly property color batDischargeColor: "#ad8ee6"
    readonly property color houseColor: "#7aa2f7"
    readonly property color gridImportColor: "#f7768e"
    readonly property color gridExportColor: "#7dcfff"
    readonly property color idleLineColor: Commons.Color.muted

    function val(key) {
        return Model.freshVal(snap, key, nowSec)
    }

    function anyVal(key) {
        return Model.anyVal(snap, key, nowSec)
    }

    function packPowerText(unitNum) {
        var v = anyVal("sbs_" + unitNum + "_voltage")
        var c = anyVal("sbs_" + unitNum + "_current")
        if (!Model.isFiniteNum(v) || !Model.isFiniteNum(c)) return "—"
        return Model.fmtWatts(v * c)
    }

    function drawFlowLeg(ctx, x1, y1, x2, y2, active, col, forward, withArrow) {
        ctx.save()
        ctx.lineWidth = active ? 2.4 : 1.4
        ctx.strokeStyle = active ? col : root.idleLineColor
        ctx.globalAlpha = active ? 0.9 : 0.35
        ctx.beginPath()
        ctx.moveTo(x1, y1)
        ctx.lineTo(x2, y2)
        ctx.stroke()

        if (active && withArrow) {
            var mx = (x1 + x2) / 2
            var my = (y1 + y2) / 2
            var ang = Math.atan2(y2 - y1, x2 - x1) + (forward ? 0 : Math.PI)
            var sz = 5.5
            ctx.fillStyle = col
            ctx.globalAlpha = 1.0
            ctx.beginPath()
            ctx.moveTo(mx + sz * Math.cos(ang), my + sz * Math.sin(ang))
            ctx.lineTo(mx - sz * Math.cos(ang - 0.55), my - sz * Math.sin(ang - 0.55))
            ctx.lineTo(mx - sz * Math.cos(ang + 0.55), my - sz * Math.sin(ang + 0.55))
            ctx.closePath()
            ctx.fill()
        }
        ctx.restore()
    }

    function requestTabPaint(tabId) {
        if (tabId === "flows") flowCanvas.requestPaint()
        else if (tabId === "history") historyCanvas.requestPaint()
        else if (tabId === "energy") energyCanvas.requestPaint()
    }

    function switchTabIndex(idx) {
        if (idx >= 0 && idx < tabsList.length) {
            currentTab = tabsList[idx].id
            requestTabPaint(currentTab)
        }
    }

    function stepTab(delta) {
        for (var i = 0; i < tabsList.length; i++) {
            if (tabsList[i].id === currentTab) {
                var next = (i + delta + tabsList.length) % tabsList.length
                switchTabIndex(next)
                return
            }
        }
    }

    function syncConnectionFields() {
        if (!ipField.activeFocus) ipField.text = cfg.host || ""
        if (!portField.activeFocus) portField.text = cfg.port || "502"
    }

    function saveConnectionSettings() {
        if (!hostWidget || typeof hostWidget.savePluginConfig !== "function") return
        var h = ipField.text.trim()
        var pRaw = portField.text.trim() || "502"
        var pNum = parseInt(pRaw, 10)
        if (!/^[A-Za-z0-9.:_-]{1,253}$/.test(h)) return
        if (!Model.isFiniteNum(pNum) || pNum < 1 || pNum > 65535) return
        hostWidget.savePluginConfig({ host: h, port: String(pNum) })
        keys.forceActiveFocus()
        savedFlash = true
        savedFlashTimer.restart()
    }

    function toggleConfig(key, value) {
        if (!hostWidget || typeof hostWidget.savePluginConfig !== "function") return
        var patch = {}
        patch[key] = !!value
        hostWidget.savePluginConfig(patch)
    }

    onSnapChanged: requestTabPaint(currentTab)
    onHistoryDataChanged: if (currentTab === "history") historyCanvas.requestPaint()
    onEnergyPeriodChanged: if (currentTab === "energy") energyCanvas.requestPaint()
    onShowPvSeriesChanged: if (currentTab === "history") historyCanvas.requestPaint()
    onShowLoadSeriesChanged: if (currentTab === "history") historyCanvas.requestPaint()
    onShowSocSeriesChanged: if (currentTab === "history") historyCanvas.requestPaint()
    onSbsModulesChanged: {
        if (currentTab === "batt" && sbsModules.length === 0) currentTab = "flows"
        if (currentTab === "flows") flowCanvas.requestPaint()
    }
    onCfgChanged: syncConnectionFields()
    onCurrentTabChanged: {
        if (currentTab === "settings") syncConnectionFields()
        requestTabPaint(currentTab)
    }

    Timer {
        id: savedFlashTimer
        interval: 1800
        repeat: false
        onTriggered: root.savedFlash = false
    }

    Ui.KeyboardPanel {
        id: panel
        anchorItem: root.anchorItem
        owner: root.hostWidget || root
        bar: root.bar
        open: root.opened
        focusTarget: keys
        contentWidth: panel.fittedContentWidth(Commons.Style.space(620))
        contentHeight: panel.fittedContentHeight(content.implicitHeight)

        Ui.PanelKeyCatcher {
            id: keys
            anchors.fill: parent
            blocked: ipField.activeFocus || portField.activeFocus
            onCloseRequested: root.close()
            onTabRequested: function(direction) { if (root.bar) root.bar.switchPanelFrom(root.hostWidget || root, direction) }
            onTextKey: function(text) {
                var ch = text.toLowerCase()
                if (ch === "r" && root.hostWidget) root.hostWidget.refresh()
                else if (ch === "h") root.stepTab(-1)
                else if (ch === "l") root.stepTab(1)
                else if (ch === "t" && root.currentTab === "energy") root.energyPeriod = (root.energyPeriod === "daily" ? "total" : "daily")
                else if (ch >= "1" && ch <= "8") root.switchTabIndex(parseInt(ch, 10) - 1)
            }

            Column {
                id: content
                width: parent.width
                spacing: Commons.Style.space(10)

                // Header
                Item {
                    width: parent.width
                    height: Math.max(titleCol.implicitHeight, headerActions.implicitHeight)

                    Column {
                        id: titleCol
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Commons.Style.space(2)

                        Text {
                            text: "Sungrow Desk"
                            color: Commons.Color.accent
                            font.family: Commons.Style.font.family
                            font.pixelSize: Commons.Style.font.subtitle
                            font.bold: true
                            textFormat: Text.PlainText
                        }

                        Row {
                            spacing: 0
                            Text {
                                text: "v" + root.appVersion + " · "
                                color: Commons.Color.muted
                                font.family: Commons.Style.font.family
                                font.pixelSize: Commons.Style.font.bodySmall
                                textFormat: Text.PlainText
                            }
                            Text {
                                text: Model.formatUpdatedStatus(root.statusInfo, root.snap, root.nowSec)
                                color: root.statusInfo.ok ? Commons.Color.muted : Commons.Color.urgent
                                font.family: Commons.Style.font.family
                                font.pixelSize: Commons.Style.font.bodySmall
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    Row {
                        id: headerActions
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Commons.Style.space(6)

                        Ui.Button {
                            text: "↻"
                            tooltipText: "Refresh (R)"
                            bordered: true
                            onClicked: if (root.hostWidget) root.hostWidget.refresh()
                        }
                    }
                }

                // Single-row Tab Bar
                Row {
                    width: parent.width
                    spacing: Commons.Style.space(3)
                    Repeater {
                        model: root.tabsList
                        Ui.Button {
                            required property var modelData
                            text: modelData.label
                            fontSize: Commons.Style.font.bodySmall
                            selected: root.currentTab === modelData.id
                            onClicked: {
                                root.currentTab = modelData.id
                                root.requestTabPaint(modelData.id)
                            }
                        }
                    }
                }

                Ui.PanelSeparator { width: parent.width }

                // TAB 1: FLOWS
                Column {
                    width: parent.width
                    visible: root.currentTab === "flows"
                    spacing: Commons.Style.space(10)

                    Item {
                        id: flowBoard
                        width: parent.width
                        height: root.sbsModules.length > 2 ? Commons.Style.space(340) : Commons.Style.space(266)

                        readonly property real pvVal: root.val("sg_total_dc_power") || 0
                        readonly property real mppt1Val: root.anyVal("sg_mppt1_power") || 0
                        readonly property real mppt2Val: root.anyVal("sg_mppt2_power") || 0
                        readonly property real batVal: root.val("sg_battery_power") || 0
                        readonly property real loadVal: root.val("sg_load_power") || 0
                        readonly property real gridVal: root.val("sg_battery_export_power_raw") || 0
                        readonly property real socVal: root.val("sg_battery_level")
                        readonly property real centerX: root.sbsModules.length > 0 ? width * 0.54 : width * 0.5

                        Canvas {
                            id: flowCanvas
                            anchors.fill: parent
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)

                                var cx = flowBoard.centerX
                                var pvBottomY = Commons.Style.space(52)
                                var hubY = Commons.Style.space(128)
                                var houseTopY = Commons.Style.space(204)

                                var batRightX = Commons.Style.space(176)
                                var batCenterX = Commons.Style.space(112)
                                var batBottomY = Commons.Style.space(160)
                                var gridLeftX = width - Commons.Style.space(140)

                                // MPPT1 -> PV & MPPT2 -> PV
                                var pvY = Commons.Style.space(26)
                                root.drawFlowLeg(ctx, cx - Commons.Style.space(98), pvY, cx - Commons.Style.space(66), pvY, flowBoard.mppt1Val > 10, root.solarColor, true, false)
                                root.drawFlowLeg(ctx, cx + Commons.Style.space(98), pvY, cx + Commons.Style.space(66), pvY, flowBoard.mppt2Val > 10, root.solarColor, true, false)

                                // PV -> Hub
                                root.drawFlowLeg(ctx, cx, pvBottomY, cx, hubY - Commons.Style.space(20), flowBoard.pvVal > 10, root.solarColor, true, true)
                                // Hub -> Home
                                root.drawFlowLeg(ctx, cx, hubY + Commons.Style.space(20), cx, houseTopY, flowBoard.loadVal > 10, root.houseColor, true, true)

                                // Battery <-> Hub
                                var batActive = Math.abs(flowBoard.batVal) > 10
                                var batCol = flowBoard.batVal > 0 ? root.batDischargeColor : root.batChargeColor
                                root.drawFlowLeg(ctx, batRightX, hubY, cx - Commons.Style.space(36), hubY, batActive, batCol, flowBoard.batVal > 0, true)

                                // Battery bus down to dynamic SBS modules
                                var modCount = root.sbsModules.length
                                if (modCount > 0) {
                                    var modBusTop = batBottomY
                                    var modRow1Y = Commons.Style.space(212)
                                    var modRow2Y = Commons.Style.space(292)
                                    var busBottom = modCount > 2 ? modRow2Y : modRow1Y
                                    root.drawFlowLeg(ctx, batCenterX, modBusTop, batCenterX, busBottom, batActive, batCol, false, false)
                                    root.drawFlowLeg(ctx, batCenterX - Commons.Style.space(18), modRow1Y, modCount >= 2 ? (batCenterX + Commons.Style.space(18)) : batCenterX, modRow1Y, batActive, batCol, false, false)
                                    if (modCount > 2) {
                                        root.drawFlowLeg(ctx, batCenterX - Commons.Style.space(18), modRow2Y, modCount >= 4 ? (batCenterX + Commons.Style.space(18)) : batCenterX, modRow2Y, batActive, batCol, false, false)
                                    }
                                }

                                // Hub <-> Grid
                                var gridActive = Math.abs(flowBoard.gridVal) > 10
                                var gridCol = flowBoard.gridVal > 0 ? root.gridExportColor : root.gridImportColor
                                root.drawFlowLeg(ctx, cx + Commons.Style.space(36), hubY, gridLeftX, hubY, gridActive, gridCol, flowBoard.gridVal > 0, true)
                            }
                        }

                        // Row 0: MPPT 1 + Solar PV + MPPT 2
                        Ui.BorderSurface {
                            x: flowBoard.centerX - Commons.Style.space(182)
                            y: Commons.Style.space(4)
                            width: Commons.Style.space(84)
                            height: Commons.Style.space(44)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.solarColor)
                            borderSpec: Commons.Border.controlSpec("normal", root.solarColor, root.solarColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "MPPT 1"; color: root.solarColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtWatts(root.anyVal("sg_mppt1_power")); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; font.bold: true; textFormat: Text.PlainText }
                            }
                        }

                        Ui.BorderSurface {
                            x: flowBoard.centerX - width / 2
                            y: 0
                            width: Commons.Style.space(132)
                            height: Commons.Style.space(52)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.solarColor)
                            borderSpec: Commons.Border.controlSpec("normal", root.solarColor, root.solarColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "SOLAR PV"; color: root.solarColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtWatts(root.val("sg_total_dc_power")); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                            }
                        }

                        Ui.BorderSurface {
                            x: flowBoard.centerX + Commons.Style.space(98)
                            y: Commons.Style.space(4)
                            width: Commons.Style.space(84)
                            height: Commons.Style.space(44)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.solarColor)
                            borderSpec: Commons.Border.controlSpec("normal", root.solarColor, root.solarColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "MPPT 2"; color: root.solarColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtWatts(root.anyVal("sg_mppt2_power")); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; font.bold: true; textFormat: Text.PlainText }
                            }
                        }

                        // Row 1 Left: Battery
                        Ui.BorderSurface {
                            x: Commons.Style.space(48)
                            y: Commons.Style.space(96)
                            width: Commons.Style.space(128)
                            height: Commons.Style.space(64)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.batChargeColor)
                            borderSpec: Commons.Border.controlSpec("normal", flowBoard.batVal > 10 ? root.batDischargeColor : root.batChargeColor, root.batChargeColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "BATTERY · " + (flowBoard.socVal !== null ? Model.fmtNum(flowBoard.socVal, 0) + "%" : "—"); color: flowBoard.batVal > 10 ? root.batDischargeColor : root.batChargeColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.batVal === 0 ? "0 W" : Model.fmtWatts(Math.abs(flowBoard.batVal)); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.batVal > 10 ? "Discharging" : (flowBoard.batVal < -10 ? "Charging" : "Idle"); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Row 1 Center: Inverter Hub
                        Ui.BorderSurface {
                            x: flowBoard.centerX - width / 2
                            y: Commons.Style.space(108)
                            width: Commons.Style.space(72)
                            height: Commons.Style.space(40)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Color.background
                            borderSpec: Commons.Border.controlSpec("normal", Commons.Color.accent, Commons.Color.accent)
                            Column {
                                anchors.centerIn: parent
                                spacing: 0
                                Text { anchors.horizontalCenter: parent.horizontalCenter; width: Commons.Style.space(66); horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.anyVal("sg_device_type") || "Sungrow"; color: Commons.Color.accent; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtValue("sg_inverter_temperature", root.anyVal("sg_inverter_temperature")); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Row 1 Right: Grid
                        Ui.BorderSurface {
                            anchors.right: parent.right
                            y: Commons.Style.space(96)
                            width: Commons.Style.space(140)
                            height: Commons.Style.space(64)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.gridImportColor)
                            borderSpec: Commons.Border.controlSpec("normal", flowBoard.gridVal > 10 ? root.gridExportColor : root.gridImportColor, root.gridImportColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "GRID"; color: flowBoard.gridVal > 10 ? root.gridExportColor : root.gridImportColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.gridVal === 0 ? "0 W" : Model.fmtWatts(Math.abs(flowBoard.gridVal)); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.gridVal > 10 ? "Exporting" : (flowBoard.gridVal < -10 ? "Importing" : "Balanced"); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Row 2 Center: Home
                        Ui.BorderSurface {
                            x: flowBoard.centerX - width / 2
                            y: Commons.Style.space(204)
                            width: Commons.Style.space(132)
                            height: Commons.Style.space(52)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.houseColor)
                            borderSpec: Commons.Border.controlSpec("normal", root.houseColor, root.houseColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "HOME"; color: root.houseColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtWatts(root.val("sg_load_power")); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                            }
                        }

                        // Row 2 Left: Dynamic Single Battery Modules (2x2)
                        Grid {
                            visible: root.sbsModules.length > 0
                            x: 0
                            y: Commons.Style.space(180)
                            columns: 2
                            columnSpacing: Commons.Style.space(24)
                            rowSpacing: Commons.Style.space(12)

                            Repeater {
                                model: root.sbsModules
                                Ui.BorderSurface {
                                    id: flowMod
                                    required property int modelData
                                    required property int index
                                    readonly property var modSoc: root.anyVal("sbs_" + modelData + "_soc")
                                    readonly property var modTemp: root.anyVal("sbs_" + modelData + "_temperature")
                                    width: Commons.Style.space(100)
                                    height: Commons.Style.space(66)
                                    radius: Commons.Style.cornerRadius
                                    color: Commons.Style.normalFillFor(Commons.Color.foreground, root.batChargeColor)
                                    borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, root.batChargeColor)

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 1
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "Bat " + (flowMod.index + 1)
                                            color: root.batChargeColor
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.caption
                                            font.bold: true
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: flowMod.modSoc !== null ? Model.fmtNum(flowMod.modSoc, 1) + "%" : "—"
                                            color: Commons.Color.foreground
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.bodySmall
                                            font.bold: true
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: root.packPowerText(flowMod.modelData) + " · " + (flowMod.modTemp !== null ? Model.fmtNum(flowMod.modTemp, 1) + "°" : "—")
                                            color: Commons.Color.muted
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.caption
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Brief metrics strip
                    Row {
                        width: parent.width
                        spacing: Commons.Style.space(8)
                        Repeater {
                            model: [
                                { label: "Today's PV", key: "sg_daily_pv_generation", energy: true },
                                { label: "Grid voltage", key: "sg_phase_a_voltage", energy: false },
                                { label: "Grid frequency", key: "sg_grid_frequency", energy: false }
                            ]
                            Ui.BorderSurface {
                                required property var modelData
                                width: (parent.width - Commons.Style.space(16)) / 3
                                height: Commons.Style.space(48)
                                radius: Commons.Style.cornerRadius
                                color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                                borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                                Column {
                                    anchors.centerIn: parent
                                    spacing: Commons.Style.space(2)
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.label
                                        color: Commons.Color.muted
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.caption
                                        textFormat: Text.PlainText
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.energy ? Model.fmtEnergy(root.anyVal(modelData.key)) : Model.fmtValue(modelData.key, root.anyVal(modelData.key))
                                        color: Commons.Color.foreground
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.body
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                }
                            }
                        }
                    }
                }

                // TAB 2: 24H HISTORY
                Column {
                    width: parent.width
                    visible: root.currentTab === "history"
                    spacing: Commons.Style.space(10)

                    // Top header & series toggles
                    Item {
                        width: parent.width
                        height: seriesRow.implicitHeight

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "LAST 24 HOURS"
                            color: Commons.Color.accent
                            font.family: Commons.Style.font.family
                            font.pixelSize: Commons.Style.font.caption
                            font.bold: true
                            textFormat: Text.PlainText
                        }

                        Row {
                            id: seriesRow
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Commons.Style.space(4)

                            Ui.Button {
                                text: "PV"
                                fontSize: Commons.Style.font.bodySmall
                                selected: root.showPvSeries
                                onClicked: root.showPvSeries = !root.showPvSeries
                            }
                            Ui.Button {
                                text: "Home"
                                fontSize: Commons.Style.font.bodySmall
                                selected: root.showLoadSeries
                                onClicked: root.showLoadSeries = !root.showLoadSeries
                            }
                            Ui.Button {
                                text: "Bat %"
                                fontSize: Commons.Style.font.bodySmall
                                selected: root.showSocSeries
                                onClicked: root.showSocSeries = !root.showSocSeries
                            }
                        }
                    }

                    // Dual-axis 24h chart
                    Ui.BorderSurface {
                        width: parent.width
                        height: Commons.Style.space(256)
                        radius: Commons.Style.cornerRadius
                        color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                        borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                        Canvas {
                            id: historyCanvas
                            anchors.fill: parent
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)

                                var hs = root.histStats
                                var pts = hs.points
                                var leftPad = Commons.Style.space(48)
                                var rightPad = Commons.Style.space(38)
                                var topPad = Commons.Style.space(14)
                                var bottomPad = Commons.Style.space(24)
                                var plotW = Math.max(10, width - leftPad - rightPad)
                                var plotH = Math.max(10, height - topPad - bottomPad)

                                var fontPx = Commons.Style.font.caption
                                var fontFam = Commons.Style.font.family
                                ctx.font = fontPx + "px \"" + fontFam + "\""

                                // Horizontal gridlines (0, 25, 50, 75, 100%)
                                for (var g = 0; g <= 4; g++) {
                                    var ratio = g / 4
                                    var gy = topPad + plotH * (1 - ratio)
                                    ctx.save()
                                    ctx.strokeStyle = root.idleLineColor
                                    ctx.lineWidth = g === 0 ? 1.2 : 0.8
                                    ctx.globalAlpha = g === 0 ? 0.45 : 0.2
                                    ctx.beginPath()
                                    ctx.moveTo(leftPad, gy)
                                    ctx.lineTo(leftPad + plotW, gy)
                                    ctx.stroke()
                                    ctx.restore()

                                    if (g % 2 === 0) {
                                        ctx.save()
                                        ctx.fillStyle = Commons.Color.muted
                                        ctx.textAlign = "right"
                                        ctx.textBaseline = "middle"
                                        ctx.fillText(Model.fmtWatts(hs.maxPower * ratio), leftPad - Commons.Style.space(6), gy)

                                        ctx.fillStyle = root.batChargeColor
                                        ctx.globalAlpha = 0.85
                                        ctx.textAlign = "left"
                                        ctx.fillText(Math.round(ratio * 100) + "%", leftPad + plotW + Commons.Style.space(6), gy)
                                        ctx.restore()
                                    }
                                }

                                // Vertical 4-hour time ticks
                                for (var h = 0; h <= 6; h++) {
                                    var tr = h / 6
                                    var tx = leftPad + plotW * tr
                                    ctx.save()
                                    ctx.strokeStyle = root.idleLineColor
                                    ctx.lineWidth = 0.8
                                    ctx.globalAlpha = 0.16
                                    ctx.beginPath()
                                    ctx.moveTo(tx, topPad)
                                    ctx.lineTo(tx, topPad + plotH)
                                    ctx.stroke()

                                    ctx.fillStyle = Commons.Color.muted
                                    ctx.globalAlpha = 0.85
                                    ctx.textAlign = h === 0 ? "left" : (h === 6 ? "right" : "center")
                                    ctx.textBaseline = "top"
                                    var tickT = hs.startT + tr * 86400
                                    var lbl = (h === 6) ? "Now" : Qt.formatDateTime(new Date(tickT * 1000), "HH:mm")
                                    ctx.fillText(lbl, tx, topPad + plotH + Commons.Style.space(6))
                                    ctx.restore()
                                }

                                if (pts.length === 0) {
                                    ctx.save()
                                    ctx.fillStyle = Commons.Color.muted
                                    ctx.textAlign = "center"
                                    ctx.textBaseline = "middle"
                                    ctx.fillText("Waiting for first 5-minute sample…", leftPad + plotW / 2, topPad + plotH / 2)
                                    ctx.restore()
                                    return
                                }

                                function xFor(t) {
                                    return leftPad + Math.max(0, Math.min(1, (t - hs.startT) / 86400)) * plotW
                                }
                                function yPower(w) {
                                    return topPad + plotH * (1 - Math.max(0, Math.min(1, w / hs.maxPower)))
                                }
                                function ySoc(s) {
                                    return topPad + plotH * (1 - Math.max(0, Math.min(1, s / 100)))
                                }

                                function drawSeries(field, yFn, col, fillArea) {
                                    var segs = []
                                    var cur = []
                                    var prevT = null
                                    for (var i = 0; i < pts.length; i++) {
                                        var p = pts[i]
                                        var v = p[field]
                                        if (!Model.isFiniteNum(v) || v < 0) {
                                            if (cur.length > 0) { segs.push(cur); cur = [] }
                                            prevT = null
                                            continue
                                        }
                                        if (prevT !== null && (p.t - prevT) > 1200) {
                                            if (cur.length > 0) { segs.push(cur); cur = [] }
                                        }
                                        cur.push({ x: xFor(p.t), y: yFn(v) })
                                        prevT = p.t
                                    }
                                    if (cur.length > 0) segs.push(cur)

                                    for (var sIdx = 0; sIdx < segs.length; sIdx++) {
                                        var seg = segs[sIdx]
                                        if (seg.length === 1) {
                                            ctx.save()
                                            ctx.fillStyle = col
                                            ctx.beginPath()
                                            ctx.arc(seg[0].x, seg[0].y, 3.5, 0, Math.PI * 2)
                                            ctx.fill()
                                            ctx.restore()
                                            continue
                                        }
                                        if (fillArea) {
                                            ctx.save()
                                            ctx.fillStyle = col
                                            ctx.globalAlpha = 0.16
                                            ctx.beginPath()
                                            ctx.moveTo(seg[0].x, topPad + plotH)
                                            for (var a = 0; a < seg.length; a++) ctx.lineTo(seg[a].x, seg[a].y)
                                            ctx.lineTo(seg[seg.length - 1].x, topPad + plotH)
                                            ctx.closePath()
                                            ctx.fill()
                                            ctx.restore()
                                        }
                                        ctx.save()
                                        ctx.strokeStyle = col
                                        ctx.lineWidth = 1.9
                                        ctx.lineJoin = "round"
                                        ctx.lineCap = "round"
                                        ctx.beginPath()
                                        ctx.moveTo(seg[0].x, seg[0].y)
                                        for (var b = 1; b < seg.length; b++) ctx.lineTo(seg[b].x, seg[b].y)
                                        ctx.stroke()
                                        ctx.restore()
                                    }
                                }

                                if (root.showPvSeries) drawSeries("pv", yPower, root.solarColor, true)
                                if (root.showLoadSeries) drawSeries("load", yPower, root.houseColor, false)
                                if (root.showSocSeries) drawSeries("soc", ySoc, root.batChargeColor, false)

                                if (pts.length === 1) {
                                    ctx.save()
                                    ctx.fillStyle = Commons.Color.muted
                                    ctx.textAlign = "center"
                                    ctx.textBaseline = "middle"
                                    ctx.fillText("Collecting 5-min samples (1 / 288)", leftPad + plotW / 2, topPad + plotH / 2)
                                    ctx.restore()
                                }
                            }
                        }
                    }

                    // Bottom 4-Card Summary Strip
                    Row {
                        width: parent.width
                        spacing: Commons.Style.space(8)
                        Repeater {
                            model: [
                                { label: "Peak PV", val: root.histStats.peakPv },
                                { label: "Peak Home", val: root.histStats.peakLoad },
                                { label: "SoC range", val: root.histStats.socRange },
                                { label: "Samples", val: root.histStats.samplesText }
                            ]
                            Ui.BorderSurface {
                                required property var modelData
                                width: (parent.width - Commons.Style.space(24)) / 4
                                height: Commons.Style.space(48)
                                radius: Commons.Style.cornerRadius
                                color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                                borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                                Column {
                                    anchors.centerIn: parent
                                    spacing: Commons.Style.space(2)
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.label
                                        color: Commons.Color.muted
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.caption
                                        textFormat: Text.PlainText
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.val
                                        color: Commons.Color.foreground
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.body
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                }
                            }
                        }
                    }
                }

                // TAB 3: INDIVIDUAL BATTERIES (DYNAMIC)
                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: Commons.Style.space(8)
                    rowSpacing: Commons.Style.space(8)
                    visible: root.currentTab === "batt" && root.sbsModules.length > 0

                    Repeater {
                        model: root.sbsModules
                        Ui.BorderSurface {
                            id: modCard
                            required property int modelData
                            required property int index
                            readonly property string pfx: "sbs_" + modelData + "_"
                            readonly property var soc: root.anyVal(pfx + "soc")
                            readonly property var soh: root.anyVal(pfx + "soh")
                            readonly property var volt: root.anyVal(pfx + "voltage")
                            readonly property var curr: root.anyVal(pfx + "current")
                            readonly property var temp: root.anyVal(pfx + "temperature")

                            width: (parent.width - Commons.Style.space(8)) / 2
                            height: modCol.implicitHeight + Commons.Style.space(16)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                            borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                            Column {
                                id: modCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: Commons.Style.space(8)
                                spacing: Commons.Style.space(6)

                                Item {
                                    width: parent.width
                                    height: Commons.Style.space(18)
                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Battery " + (modCard.index + 1)
                                        color: Commons.Color.accent
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.body
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modCard.soc !== null ? Model.fmtNum(modCard.soc, 1) + "%" : "—"
                                        color: Commons.Color.foreground
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.body
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                }

                                // SoC bar
                                Rectangle {
                                    width: parent.width
                                    height: Commons.Style.space(5)
                                    radius: Commons.Style.cornerRadius
                                    color: Commons.Color.muted
                                    opacity: 0.35
                                }
                                Rectangle {
                                    y: parent.children[1].y
                                    width: modCard.soc !== null ? parent.width * Math.max(0, Math.min(1, modCard.soc / 100)) : 0
                                    height: Commons.Style.space(5)
                                    radius: Commons.Style.cornerRadius
                                    color: root.batChargeColor
                                }

                                Grid {
                                    width: parent.width
                                    columns: 2
                                    rowSpacing: Commons.Style.space(3)

                                    Text { text: "Voltage"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.volt !== null ? Model.fmtNum(modCard.volt, 1) + " V" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }

                                    Text { text: "Current"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.curr !== null ? Model.fmtNum(modCard.curr, 1) + " A" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }

                                    Text { text: "Temperature"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.temp !== null ? Model.fmtNum(modCard.temp, 1) + " °C" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }

                                    Text { text: "Health (SoH)"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.soh !== null ? Model.fmtNum(modCard.soh, 0) + "%" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                }
                            }
                        }
                    }
                }

                // TAB 7: ENERGY
                Column {
                    width: parent.width
                    visible: root.currentTab === "energy"
                    spacing: Commons.Style.space(10)

                    // Top period switcher row
                    Item {
                        width: parent.width
                        height: periodRow.implicitHeight

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "CUMULATIVE ENERGY"
                            color: Commons.Color.accent
                            font.family: Commons.Style.font.family
                            font.pixelSize: Commons.Style.font.caption
                            font.bold: true
                            textFormat: Text.PlainText
                        }

                        Row {
                            id: periodRow
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Commons.Style.space(4)

                            Repeater {
                                model: [
                                    { id: "daily", label: "Today" },
                                    { id: "total", label: "Lifetime" }
                                ]
                                Ui.Button {
                                    required property var modelData
                                    text: modelData.label
                                    fontSize: Commons.Style.font.bodySmall
                                    selected: root.energyPeriod === modelData.id
                                    onClicked: root.energyPeriod = modelData.id
                                }
                            }
                        }
                    }

                    // Energy flow board
                    Item {
                        id: energyBoard
                        width: parent.width
                        height: Commons.Style.space(268)

                        readonly property var ev: root.energyData
                        readonly property real pvVal: Model.isFiniteNum(ev.pv) ? ev.pv : 0
                        readonly property real consumedVal: Model.isFiniteNum(ev.consumed) ? ev.consumed : 0
                        readonly property real batChgVal: Model.isFiniteNum(ev.batCharge) ? ev.batCharge : 0
                        readonly property real batDisVal: Model.isFiniteNum(ev.batDischarge) ? ev.batDischarge : 0
                        readonly property real gridExpVal: Model.isFiniteNum(ev.gridExport) ? ev.gridExport : 0
                        readonly property real gridImpVal: Model.isFiniteNum(ev.gridImport) ? ev.gridImport : 0

                        Canvas {
                            id: energyCanvas
                            anchors.fill: parent
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)

                                var cx = width * 0.5
                                var pvBottomY = Commons.Style.space(58)
                                var hubTopY = Commons.Style.space(113)
                                var hubBottomY = Commons.Style.space(155)
                                var hubY = Commons.Style.space(134)
                                var homeTopY = Commons.Style.space(210)
                                var hubHalfW = Commons.Style.space(42)
                                var batRightX = Commons.Style.space(176)
                                var gridLeftX = width - Commons.Style.space(176)
                                var trackOffset = Commons.Style.space(7)

                                // Solar PV -> Hub
                                root.drawFlowLeg(ctx, cx, pvBottomY, cx, hubTopY, energyBoard.pvVal > 0.01, root.solarColor, true, true)
                                // Hub -> Home
                                root.drawFlowLeg(ctx, cx, hubBottomY, cx, homeTopY, energyBoard.consumedVal > 0.01, root.houseColor, true, true)

                                // Hub <-> Battery (top: Hub -> Battery charge, bottom: Battery -> Hub discharge)
                                root.drawFlowLeg(ctx, cx - hubHalfW, hubY - trackOffset, batRightX, hubY - trackOffset, energyBoard.batChgVal > 0.01, root.batChargeColor, true, true)
                                root.drawFlowLeg(ctx, batRightX, hubY + trackOffset, cx - hubHalfW, hubY + trackOffset, energyBoard.batDisVal > 0.01, root.batDischargeColor, true, true)

                                // Hub <-> Grid (top: Hub -> Grid export, bottom: Grid -> Hub import)
                                root.drawFlowLeg(ctx, cx + hubHalfW, hubY - trackOffset, gridLeftX, hubY - trackOffset, energyBoard.gridExpVal > 0.01, root.gridExportColor, true, true)
                                root.drawFlowLeg(ctx, gridLeftX, hubY + trackOffset, cx + hubHalfW, hubY + trackOffset, energyBoard.gridImpVal > 0.01, root.gridImportColor, true, true)
                            }
                        }

                        // Top Center: SOLAR PV
                        Ui.BorderSurface {
                            x: energyBoard.width * 0.5 - width / 2
                            y: 0
                            width: Commons.Style.space(156)
                            height: Commons.Style.space(58)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.solarColor)
                            borderSpec: Commons.Border.controlSpec("normal", root.solarColor, root.solarColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "SOLAR PV"; color: root.solarColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtEnergy(energyBoard.ev.pv); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Direct: " + Model.fmtEnergy(energyBoard.ev.direct); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Middle Left: BATTERY
                        Ui.BorderSurface {
                            x: 0
                            y: Commons.Style.space(93)
                            width: Commons.Style.space(176)
                            height: Commons.Style.space(82)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.batChargeColor)
                            borderSpec: Commons.Border.controlSpec("normal", root.batChargeColor, root.batChargeColor)

                            Column {
                                anchors.fill: parent
                                anchors.margins: Commons.Style.space(7)
                                spacing: Commons.Style.space(4)

                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "BATTERY"; color: root.batChargeColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }

                                Row {
                                    width: parent.width
                                    Column {
                                        width: parent.width / 2
                                        spacing: 0
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "↓ IN"; color: root.batChargeColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtEnergy(energyBoard.ev.batCharge); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; font.bold: true; textFormat: Text.PlainText }
                                    }
                                    Column {
                                        width: parent.width / 2
                                        spacing: 0
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "↑ OUT"; color: root.batDischargeColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtEnergy(energyBoard.ev.batDischarge); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; font.bold: true; textFormat: Text.PlainText }
                                    }
                                }

                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "From PV: " + Model.fmtEnergy(energyBoard.ev.batChargePv); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Middle Center: Inverter Hub
                        Ui.BorderSurface {
                            x: energyBoard.width * 0.5 - width / 2
                            y: Commons.Style.space(113)
                            width: Commons.Style.space(84)
                            height: Commons.Style.space(42)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Color.background
                            borderSpec: Commons.Border.controlSpec("normal", Commons.Color.accent, Commons.Color.accent)
                            Column {
                                anchors.centerIn: parent
                                spacing: 0
                                Text { anchors.horizontalCenter: parent.horizontalCenter; width: Commons.Style.space(76); horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.anyVal("sg_device_type") || "Sungrow"; color: Commons.Color.accent; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: energyBoard.ev.selfSufficiencySub; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Middle Right: GRID
                        Ui.BorderSurface {
                            anchors.right: parent.right
                            y: Commons.Style.space(93)
                            width: Commons.Style.space(176)
                            height: Commons.Style.space(82)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.gridExportColor)
                            borderSpec: Commons.Border.controlSpec("normal", energyBoard.gridExpVal >= energyBoard.gridImpVal ? root.gridExportColor : root.gridImportColor, root.gridExportColor)

                            Column {
                                anchors.fill: parent
                                anchors.margins: Commons.Style.space(7)
                                spacing: Commons.Style.space(4)

                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "GRID"; color: energyBoard.gridExpVal >= energyBoard.gridImpVal ? root.gridExportColor : root.gridImportColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }

                                Row {
                                    width: parent.width
                                    Column {
                                        width: parent.width / 2
                                        spacing: 0
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "↑ OUT"; color: root.gridExportColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtEnergy(energyBoard.ev.gridExport); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; font.bold: true; textFormat: Text.PlainText }
                                    }
                                    Column {
                                        width: parent.width / 2
                                        spacing: 0
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "↓ IN"; color: root.gridImportColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtEnergy(energyBoard.ev.gridImport); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; font.bold: true; textFormat: Text.PlainText }
                                    }
                                }

                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "From PV: " + Model.fmtEnergy(energyBoard.ev.gridExportPv); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Bottom Center: HOME
                        Ui.BorderSurface {
                            x: energyBoard.width * 0.5 - width / 2
                            y: Commons.Style.space(210)
                            width: Commons.Style.space(156)
                            height: Commons.Style.space(58)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, root.houseColor)
                            borderSpec: Commons.Border.controlSpec("normal", root.houseColor, root.houseColor)
                            Column {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "HOME"; color: root.houseColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Model.fmtEnergy(energyBoard.ev.consumed); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Direct PV: " + Model.fmtEnergy(energyBoard.ev.direct); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }
                    }

                    // 2-Column Proportional Split Bars
                    Row {
                        width: parent.width
                        spacing: Commons.Style.space(8)

                        Repeater {
                            model: [
                                {
                                    title: "PV ALLOCATION",
                                    mix: root.energyData.pvSplit,
                                    colA: root.houseColor,
                                    colB: root.batChargeColor,
                                    colC: root.gridExportColor
                                },
                                {
                                    title: "HOME SUPPLY MIX",
                                    mix: root.energyData.homeSplit,
                                    colA: root.solarColor,
                                    colB: root.batDischargeColor,
                                    colC: root.gridImportColor
                                }
                            ]

                            Ui.BorderSurface {
                                id: mixCard
                                required property var modelData
                                readonly property bool aOn: modelData.mix.active && modelData.mix.a > 0.005
                                readonly property bool bOn: modelData.mix.active && modelData.mix.b > 0.005
                                readonly property bool cOn: modelData.mix.active && modelData.mix.c > 0.005
                                readonly property int activeCount: (aOn ? 1 : 0) + (bOn ? 1 : 0) + (cOn ? 1 : 0)
                                readonly property real segGap: Commons.Style.space(2)
                                readonly property real availW: Math.max(0, mixTrack.width - Math.max(0, activeCount - 1) * segGap)
                                readonly property real wA: aOn ? ((!bOn && !cOn) ? availW : Math.round(availW * modelData.mix.a)) : 0
                                readonly property real wB: bOn ? (!cOn ? Math.max(0, availW - wA) : Math.round(availW * modelData.mix.b)) : 0
                                readonly property real wC: cOn ? Math.max(0, availW - wA - wB) : 0

                                width: (parent.width - Commons.Style.space(8)) / 2
                                height: mixCol.implicitHeight + Commons.Style.space(16)
                                radius: Commons.Style.cornerRadius
                                color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                                borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                                Column {
                                    id: mixCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Commons.Style.space(8)
                                    spacing: Commons.Style.space(5)

                                    Text {
                                        text: mixCard.modelData.title
                                        color: Commons.Color.accent
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.caption
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }

                                    Item {
                                        id: mixTrack
                                        width: parent.width
                                        height: Commons.Style.space(7)

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: height / 2
                                            color: Commons.Color.muted
                                            opacity: 0.25
                                        }

                                        Row {
                                            anchors.fill: parent
                                            spacing: mixCard.segGap
                                            Rectangle { visible: mixCard.aOn && mixCard.wA > 0; width: mixCard.wA; height: parent.height; radius: height / 2; color: mixCard.modelData.colA }
                                            Rectangle { visible: mixCard.bOn && mixCard.wB > 0; width: mixCard.wB; height: parent.height; radius: height / 2; color: mixCard.modelData.colB }
                                            Rectangle { visible: mixCard.cOn && mixCard.wC > 0; width: mixCard.wC; height: parent.height; radius: height / 2; color: mixCard.modelData.colC }
                                        }
                                    }

                                    Row {
                                        width: parent.width
                                        spacing: Commons.Style.space(10)
                                        Repeater {
                                            model: [
                                                { col: mixCard.modelData.colA, txt: mixCard.modelData.mix.aText },
                                                { col: mixCard.modelData.colB, txt: mixCard.modelData.mix.bText },
                                                { col: mixCard.modelData.colC, txt: mixCard.modelData.mix.cText }
                                            ]
                                            Row {
                                                required property var modelData
                                                spacing: Commons.Style.space(4)
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: Commons.Style.space(6)
                                                    height: Commons.Style.space(6)
                                                    radius: width / 2
                                                    color: modelData.col
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: modelData.txt
                                                    color: Commons.Color.muted
                                                    font.family: Commons.Style.font.family
                                                    font.pixelSize: Commons.Style.font.caption
                                                    textFormat: Text.PlainText
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Bottom 3-Card Summary Strip
                    Row {
                        width: parent.width
                        spacing: Commons.Style.space(8)
                        Repeater {
                            model: [
                                { label: "Self-sufficiency", val: root.energyData.selfSufficiencyPct },
                                { label: "Self-consumption", val: root.energyData.selfConsumptionPct },
                                { label: "Net grid balance", val: root.energyData.netGridText }
                            ]
                            Ui.BorderSurface {
                                required property var modelData
                                width: (parent.width - Commons.Style.space(16)) / 3
                                height: Commons.Style.space(48)
                                radius: Commons.Style.cornerRadius
                                color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                                borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                                Column {
                                    anchors.centerIn: parent
                                    spacing: Commons.Style.space(2)
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.label
                                        color: Commons.Color.muted
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.caption
                                        textFormat: Text.PlainText
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.val
                                        color: Commons.Color.foreground
                                        font.family: Commons.Style.font.family
                                        font.pixelSize: Commons.Style.font.body
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                }
                            }
                        }
                    }
                }

                // TABS 4-6: OVERVIEW SPECS (prod, bank, grid)
                Column {
                    width: parent.width
                    visible: root.currentSpec !== null
                    spacing: Commons.Style.space(8)

                    Ui.BorderSurface {
                        width: parent.width
                        height: heroCol.implicitHeight + Commons.Style.space(16)
                        radius: Commons.Style.cornerRadius
                        color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                        borderSpec: Commons.Border.controlSpec("normal", Commons.Color.accent, Commons.Color.accent)

                        Column {
                            id: heroCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Commons.Style.space(8)
                            spacing: Commons.Style.space(2)

                            Text {
                                text: root.currentSpec ? root.currentSpec.heading : ""
                                color: Commons.Color.accent
                                font.family: Commons.Style.font.family
                                font.pixelSize: Commons.Style.font.caption
                                font.bold: true
                                textFormat: Text.PlainText
                            }
                            Text {
                                text: root.currentSpec ? Model.fmtValue(root.currentSpec.primary, root.anyVal(root.currentSpec.primary)) : "—"
                                color: Commons.Color.foreground
                                font.family: Commons.Style.font.family
                                font.pixelSize: Commons.Style.font.title
                                font.bold: true
                                textFormat: Text.PlainText
                            }
                            Text {
                                text: root.currentSpec ? root.currentSpec.caption : ""
                                color: Commons.Color.muted
                                font.family: Commons.Style.font.family
                                font.pixelSize: Commons.Style.font.bodySmall
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: Commons.Style.space(8)

                        Repeater {
                            model: root.currentSpec ? root.currentSpec.cards : []
                            Ui.BorderSurface {
                                id: detailCard
                                required property var modelData
                                width: (parent.width - Commons.Style.space(8)) / 2
                                height: detailCol.implicitHeight + Commons.Style.space(16)
                                radius: Commons.Style.cornerRadius
                                color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                                borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                                Column {
                                    id: detailCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Commons.Style.space(8)
                                    spacing: Commons.Style.space(5)

                                    Ui.PanelSectionHeader { text: detailCard.modelData.title }

                                    Repeater {
                                        model: detailCard.modelData.fields
                                        Item {
                                            required property var modelData
                                            width: detailCol.width
                                            height: Math.max(fLabel.implicitHeight, fVal.implicitHeight)

                                            Text {
                                                id: fLabel
                                                anchors.left: parent.left
                                                width: parent.width * 0.48
                                                text: modelData.label
                                                elide: Text.ElideRight
                                                color: Commons.Color.muted
                                                font.family: Commons.Style.font.family
                                                font.pixelSize: Commons.Style.font.bodySmall
                                                textFormat: Text.PlainText
                                            }
                                            Text {
                                                id: fVal
                                                anchors.right: parent.right
                                                width: parent.width * 0.52
                                                horizontalAlignment: Text.AlignRight
                                                text: Model.fmtValue(modelData.key, root.anyVal(modelData.key))
                                                elide: Text.ElideMiddle
                                                color: Commons.Color.foreground
                                                font.family: Commons.Style.font.family
                                                font.pixelSize: Commons.Style.font.bodySmall
                                                font.bold: true
                                                textFormat: Text.PlainText
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // TAB 8: UNIFIED SETTINGS (Connection, Polling, Notifications + Collapsed Technical & EMS Read-only)
                Column {
                    width: parent.width
                    visible: root.currentTab === "settings"
                    spacing: Commons.Style.space(8)

                    // Card 1: Connection & Polling
                    Ui.BorderSurface {
                        width: parent.width
                        height: connCol.implicitHeight + Commons.Style.space(14)
                        radius: Commons.Style.cornerRadius
                        color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                        borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                        Column {
                            id: connCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Commons.Style.space(7)
                            spacing: Commons.Style.space(6)

                            Ui.PanelSectionHeader { text: "Connection & polling" }

                            Row {
                                width: parent.width
                                spacing: Commons.Style.space(6)

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "IP"
                                    color: Commons.Color.muted
                                    font.family: Commons.Style.font.family
                                    font.pixelSize: Commons.Style.font.bodySmall
                                    textFormat: Text.PlainText
                                }

                                Ui.TextField {
                                    id: ipField
                                    width: parent.width - Commons.Style.space(194)
                                    font.pixelSize: Commons.Style.font.bodySmall
                                    verticalPadding: Commons.Style.space(4)
                                    placeholderText: "192.168.1.100"
                                    Keys.onEscapePressed: keys.forceActiveFocus()
                                    onAccepted: root.saveConnectionSettings()
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Port"
                                    color: Commons.Color.muted
                                    font.family: Commons.Style.font.family
                                    font.pixelSize: Commons.Style.font.bodySmall
                                    textFormat: Text.PlainText
                                }

                                Ui.TextField {
                                    id: portField
                                    width: Commons.Style.space(64)
                                    font.pixelSize: Commons.Style.font.bodySmall
                                    verticalPadding: Commons.Style.space(4)
                                    placeholderText: "502"
                                    validator: IntValidator { bottom: 1; top: 65535 }
                                    Keys.onEscapePressed: keys.forceActiveFocus()
                                    onAccepted: root.saveConnectionSettings()
                                }

                                Ui.Button {
                                    id: saveConnBtn
                                    width: Commons.Style.space(68)
                                    text: root.savedFlash ? "Saved ✓" : "Save"
                                    fontSize: Commons.Style.font.bodySmall
                                    bordered: true
                                    selected: root.connectionDirty || root.savedFlash
                                    onClicked: root.saveConnectionSettings()
                                }
                            }

                            Item {
                                width: parent.width
                                height: Math.max(fastLabel.implicitHeight, fastSwitch.implicitHeight)

                                Text {
                                    id: fastLabel
                                    anchors.left: parent.left
                                    anchors.right: fastSwitch.left
                                    anchors.rightMargin: Commons.Style.space(8)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Fast polling while open (500 ms)"
                                    elide: Text.ElideRight
                                    color: Commons.Color.foreground
                                    font.family: Commons.Style.font.family
                                    font.pixelSize: Commons.Style.font.bodySmall
                                    textFormat: Text.PlainText
                                }

                                Ui.ToggleSwitch {
                                    id: fastSwitch
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    trackHeight: 20
                                    cursorPad: 2
                                    checked: !!root.cfg.fastPolling
                                    onToggled: root.toggleConfig("fastPolling", !root.cfg.fastPolling)
                                }
                            }
                        }
                    }

                    // Card 2: Notifications
                    Ui.BorderSurface {
                        width: parent.width
                        height: notifCol.implicitHeight + Commons.Style.space(14)
                        radius: Commons.Style.cornerRadius
                        color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                        borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                        Column {
                            id: notifCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Commons.Style.space(7)
                            spacing: Commons.Style.space(5)

                            Ui.PanelSectionHeader { text: "Notifications" }

                            Repeater {
                                model: [
                                    { key: "notifyFault", label: "Inverter fault or derating", desc: "Fault, stop, or derating" },
                                    { key: "notifyOffGrid", label: "Off-grid / blackout transition", desc: "Grid loss and restore" },
                                    { key: "notifyLowBattery", label: "Low battery alert", desc: "At reserve threshold" }
                                ]
                                Item {
                                    id: notifRow
                                    required property var modelData
                                    width: notifCol.width
                                    height: Math.max(notifLblRow.implicitHeight, notifSwitch.implicitHeight)

                                    Row {
                                        id: notifLblRow
                                        anchors.left: parent.left
                                        anchors.right: notifSwitch.left
                                        anchors.rightMargin: Commons.Style.space(8)
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: Commons.Style.space(6)

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: notifRow.modelData.label
                                            color: Commons.Color.foreground
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.bodySmall
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "· " + notifRow.modelData.desc
                                            elide: Text.ElideRight
                                            color: Commons.Color.muted
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.caption
                                            textFormat: Text.PlainText
                                        }
                                    }

                                    Ui.ToggleSwitch {
                                        id: notifSwitch
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        trackHeight: 20
                                        cursorPad: 2
                                        checked: !!root.cfg[notifRow.modelData.key]
                                        onToggled: root.toggleConfig(notifRow.modelData.key, !root.cfg[notifRow.modelData.key])
                                    }
                                }
                            }
                        }
                    }

                    // Bottom 2-Column Row: Collapsed Inverter & EMS Read-only
                    Row {
                        width: parent.width
                        spacing: Commons.Style.space(8)

                        // Left: Inverter (Technical)
                        Ui.BorderSurface {
                            width: (parent.width - Commons.Style.space(8)) / 2
                            height: invCol.implicitHeight + Commons.Style.space(14)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                            borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                            Column {
                                id: invCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: Commons.Style.space(7)
                                spacing: Commons.Style.space(4)

                                Ui.PanelSectionHeader { text: "Inverter" }

                                Repeater {
                                    model: [
                                        { label: "Model", val: Model.fmtValue("sg_device_type", root.anyVal("sg_device_type")) },
                                        { label: "State", val: Model.fmtValue("sg_inverter_state", root.anyVal("sg_inverter_state")) },
                                        {
                                            label: "Temp / Rated",
                                            val: Model.fmtValue("sg_inverter_temperature", root.anyVal("sg_inverter_temperature")) + " · " + Model.fmtValue("sg_inverter_rated_output", root.anyVal("sg_inverter_rated_output"))
                                        },
                                        { label: "Inverter FW", val: Model.fmtValue("sg_inverter_firmware_version", root.anyVal("sg_inverter_firmware_version")) },
                                        { label: "Comm FW", val: Model.fmtValue("sg_communication_module_firmware_version", root.anyVal("sg_communication_module_firmware_version")) }
                                    ]
                                    Item {
                                        required property var modelData
                                        width: invCol.width
                                        height: Math.max(invL.implicitHeight, invV.implicitHeight)
                                        Text {
                                            id: invL
                                            anchors.left: parent.left
                                            width: parent.width * 0.40
                                            text: modelData.label
                                            elide: Text.ElideRight
                                            color: Commons.Color.muted
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.caption
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            id: invV
                                            anchors.right: parent.right
                                            width: parent.width * 0.60
                                            horizontalAlignment: Text.AlignRight
                                            text: modelData.val
                                            elide: Text.ElideMiddle
                                            color: Commons.Color.foreground
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.caption
                                            font.bold: true
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }
                            }
                        }

                        // Right: EMS · Read-only
                        Ui.BorderSurface {
                            width: (parent.width - Commons.Style.space(8)) / 2
                            height: emsCol.implicitHeight + Commons.Style.space(14)
                            radius: Commons.Style.cornerRadius
                            color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                            borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                            Column {
                                id: emsCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: Commons.Style.space(7)
                                spacing: Commons.Style.space(4)

                                Ui.PanelSectionHeader { text: "EMS · Read-only" }

                                Repeater {
                                    model: [
                                        { label: "Mode", val: Model.fmtValue("sg_ems_mode_selection_raw", root.anyVal("sg_ems_mode_selection_raw")) },
                                        {
                                            label: "SoC window",
                                            val: Model.fmtValue("uid_sg_battery_min_soc", root.anyVal("uid_sg_battery_min_soc")) + " – " + Model.fmtValue("uid_sg_battery_max_soc", root.anyVal("uid_sg_battery_max_soc"))
                                        },
                                        { label: "Backup reserve", val: Model.fmtValue("sg_battery_reserved_soc_for_backup", root.anyVal("sg_battery_reserved_soc_for_backup")) },
                                        {
                                            label: "Max chg / dis",
                                            val: Model.fmtValue("sg_battery_max_charge_power", root.anyVal("sg_battery_max_charge_power")) + " / " + Model.fmtValue("sg_battery_max_discharge_power", root.anyVal("sg_battery_max_discharge_power"))
                                        },
                                        { label: "Export limit", val: Model.fmtValue("sg_export_power_limit", root.anyVal("sg_export_power_limit")) }
                                    ]
                                    Item {
                                        required property var modelData
                                        width: emsCol.width
                                        height: Math.max(emsL.implicitHeight, emsV.implicitHeight)
                                        Text {
                                            id: emsL
                                            anchors.left: parent.left
                                            width: parent.width * 0.44
                                            text: modelData.label
                                            elide: Text.ElideRight
                                            color: Commons.Color.muted
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.caption
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            id: emsV
                                            anchors.right: parent.right
                                            width: parent.width * 0.56
                                            horizontalAlignment: Text.AlignRight
                                            text: modelData.val
                                            elide: Text.ElideMiddle
                                            color: Commons.Color.foreground
                                            font.family: Commons.Style.font.family
                                            font.pixelSize: Commons.Style.font.caption
                                            font.bold: true
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
