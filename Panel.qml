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

    readonly property var snap: hostWidget ? hostWidget.snapshot : ({})
    readonly property string appVersion: (hostWidget && hostWidget.appVersion) ? hostWidget.appVersion : Model.VERSION
    readonly property real nowSec: hostWidget ? hostWidget.nowSec : (Date.now() / 1000)
    readonly property var statusInfo: hostWidget ? hostWidget.statusInfo : ({ ok: false, text: "Waiting" })
    readonly property var currentSpec: Model.OVERVIEW_SPECS[currentTab] || null
    readonly property var energyData: Model.energyView(snap, nowSec, energyPeriod)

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

    function switchTabIndex(idx) {
        if (idx >= 0 && idx < Model.TABS.length) {
            currentTab = Model.TABS[idx].id
            if (currentTab === "flows") flowCanvas.requestPaint()
            else if (currentTab === "energy") energyCanvas.requestPaint()
        }
    }

    function stepTab(delta) {
        for (var i = 0; i < Model.TABS.length; i++) {
            if (Model.TABS[i].id === currentTab) {
                var next = (i + delta + Model.TABS.length) % Model.TABS.length
                switchTabIndex(next)
                return
            }
        }
    }

    onSnapChanged: {
        if (currentTab === "flows") flowCanvas.requestPaint()
        else if (currentTab === "energy") energyCanvas.requestPaint()
    }
    onEnergyPeriodChanged: if (currentTab === "energy") energyCanvas.requestPaint()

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

                // Tab bar
                Flow {
                    width: parent.width
                    spacing: Commons.Style.space(4)
                    Repeater {
                        model: Model.TABS
                        Ui.Button {
                            required property var modelData
                            text: modelData.label
                            fontSize: Commons.Style.font.bodySmall
                            selected: root.currentTab === modelData.id
                            onClicked: {
                                root.currentTab = modelData.id
                                if (modelData.id === "flows") flowCanvas.requestPaint()
                                else if (modelData.id === "energy") energyCanvas.requestPaint()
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
                        height: Commons.Style.space(340)

                        readonly property real pvVal: root.val("sg_total_dc_power") || 0
                        readonly property real mppt1Val: root.anyVal("sg_mppt1_power") || 0
                        readonly property real mppt2Val: root.anyVal("sg_mppt2_power") || 0
                        readonly property real batVal: root.val("sg_battery_power") || 0
                        readonly property real loadVal: root.val("sg_load_power") || 0
                        readonly property real gridVal: root.val("sg_battery_export_power_raw") || 0
                        readonly property real socVal: root.val("sg_battery_level")

                        Canvas {
                            id: flowCanvas
                            anchors.fill: parent
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)

                                // Center column X (aligned with PV, Hub, Home)
                                var cx = width * 0.54
                                var pvBottomY = Commons.Style.space(52)
                                var hubY = Commons.Style.space(128)
                                var houseTopY = Commons.Style.space(204)

                                var batRightX = Commons.Style.space(176)
                                var batCenterX = Commons.Style.space(112)
                                var batBottomY = Commons.Style.space(160)
                                var gridLeftX = width - Commons.Style.space(140)

                                function drawLeg(x1, y1, x2, y2, active, col, forward, withArrow) {
                                    root.drawFlowLeg(ctx, x1, y1, x2, y2, active, col, forward, withArrow)
                                }

                                // MPPT1 -> PV & MPPT2 -> PV
                                var pvY = Commons.Style.space(26)
                                drawLeg(cx - Commons.Style.space(98), pvY, cx - Commons.Style.space(66), pvY, flowBoard.mppt1Val > 10, root.solarColor, true, false)
                                drawLeg(cx + Commons.Style.space(98), pvY, cx + Commons.Style.space(66), pvY, flowBoard.mppt2Val > 10, root.solarColor, true, false)

                                // PV -> Hub
                                drawLeg(cx, pvBottomY, cx, hubY - Commons.Style.space(20), flowBoard.pvVal > 10, root.solarColor, true, true)
                                // Hub -> House
                                drawLeg(cx, hubY + Commons.Style.space(20), cx, houseTopY, flowBoard.loadVal > 10, root.houseColor, true, true)

                                // Battery <-> Hub
                                var batActive = Math.abs(flowBoard.batVal) > 10
                                var batCol = flowBoard.batVal > 0 ? root.batDischargeColor : root.batChargeColor
                                drawLeg(batRightX, hubY, cx - Commons.Style.space(36), hubY, batActive, batCol, flowBoard.batVal > 0, true)

                                // Battery bus down to 4 modules
                                var modBusTop = batBottomY
                                var modRow1Y = Commons.Style.space(212)
                                var modRow2Y = Commons.Style.space(292)
                                drawLeg(batCenterX, modBusTop, batCenterX, modRow2Y, batActive, batCol, false, false)
                                drawLeg(batCenterX - Commons.Style.space(18), modRow1Y, batCenterX + Commons.Style.space(18), modRow1Y, batActive, batCol, false, false)
                                drawLeg(batCenterX - Commons.Style.space(18), modRow2Y, batCenterX + Commons.Style.space(18), modRow2Y, batActive, batCol, false, false)

                                // Hub <-> Grid
                                var gridActive = Math.abs(flowBoard.gridVal) > 10
                                var gridCol = flowBoard.gridVal > 0 ? root.gridExportColor : root.gridImportColor
                                drawLeg(cx + Commons.Style.space(36), hubY, gridLeftX, hubY, gridActive, gridCol, flowBoard.gridVal > 0, true)
                            }
                        }

                        // Row 0: MPPT 1 + Solar PV + MPPT 2
                        Ui.BorderSurface {
                            x: flowBoard.width * 0.54 - Commons.Style.space(182)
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
                            x: flowBoard.width * 0.54 - width / 2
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
                            x: flowBoard.width * 0.54 + Commons.Style.space(98)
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
                            x: flowBoard.width * 0.54 - width / 2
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
                            x: flowBoard.width * 0.54 - width / 2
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

                        // Row 2 Left: 4 Single Battery Modules (2x2)
                        Grid {
                            x: 0
                            y: Commons.Style.space(180)
                            columns: 2
                            columnSpacing: Commons.Style.space(24)
                            rowSpacing: Commons.Style.space(12)

                            Repeater {
                                model: Model.MODULES
                                Ui.BorderSurface {
                                    id: flowMod
                                    required property int modelData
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
                                            text: "Bat " + (flowMod.modelData - 4)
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

                // TAB 2: INDIVIDUAL BATTERIES
                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: Commons.Style.space(8)
                    rowSpacing: Commons.Style.space(8)
                    visible: root.currentTab === "batteries"

                    Repeater {
                        model: Model.MODULES
                        Ui.BorderSurface {
                            id: modCard
                            required property int modelData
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
                                        text: "Battery " + (modCard.modelData - 4)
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

                // TAB 3: ENERGY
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

                // TABS 4-8: OVERVIEW SPECS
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
            }
        }
    }
}

