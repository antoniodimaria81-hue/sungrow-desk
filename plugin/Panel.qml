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
    property string currentTab: "flussi"

    readonly property var snap: hostWidget ? hostWidget.snapshot : ({})
    readonly property real nowSec: hostWidget ? hostWidget.nowSec : (Date.now() / 1000)
    readonly property var statusInfo: hostWidget ? hostWidget.statusInfo : ({ ok: false, text: "In attesa" })
    readonly property var currentSpec: Model.OVERVIEW_SPECS[currentTab] || null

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

    function switchTabIndex(idx) {
        if (idx >= 0 && idx < Model.TABS.length) {
            currentTab = Model.TABS[idx].id
            if (currentTab === "flussi") flowCanvas.requestPaint()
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

    onSnapChanged: if (currentTab === "flussi") flowCanvas.requestPaint()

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

                        Text {
                            text: root.statusInfo.text + (root.snap && root.snap.updated ? " · " + Qt.formatDateTime(new Date(root.snap.updated * 1000), "HH:mm:ss") : "")
                            color: root.statusInfo.ok ? Commons.Color.muted : Commons.Color.urgent
                            font.family: Commons.Style.font.family
                            font.pixelSize: Commons.Style.font.bodySmall
                            textFormat: Text.PlainText
                        }
                    }

                    Row {
                        id: headerActions
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Commons.Style.space(6)

                        Ui.Button {
                            text: "↻"
                            tooltipText: "Aggiorna (R)"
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
                                if (modelData.id === "flussi") flowCanvas.requestPaint()
                            }
                        }
                    }
                }

                Ui.PanelSeparator { width: parent.width }

                // TAB 1: FLUSSI
                Column {
                    width: parent.width
                    visible: root.currentTab === "flussi"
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

                                // Center column X (aligned with PV, Hub, Casa)
                                var cx = width * 0.54
                                var pvBottomY = Commons.Style.space(52)
                                var hubY = Commons.Style.space(128)
                                var houseTopY = Commons.Style.space(204)

                                var batRightX = Commons.Style.space(176)
                                var batCenterX = Commons.Style.space(112)
                                var batBottomY = Commons.Style.space(160)
                                var gridLeftX = width - Commons.Style.space(140)

                                function drawLeg(x1, y1, x2, y2, active, col, forward, withArrow) {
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

                        // Row 0: MPPT 1 + Fotovoltaico + MPPT 2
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
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "FOTOVOLTAICO"; color: root.solarColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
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

                        // Row 1 Left: Batteria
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
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "BATTERIA · " + (flowBoard.socVal !== null ? Model.fmtNum(flowBoard.socVal, 0) + "%" : "—"); color: flowBoard.batVal > 10 ? root.batDischargeColor : root.batChargeColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.batVal === 0 ? "0 W" : Model.fmtWatts(Math.abs(flowBoard.batVal)); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.batVal > 10 ? "Scarica" : (flowBoard.batVal < -10 ? "Carica" : "In attesa"); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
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

                        // Row 1 Right: Rete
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
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "RETE"; color: flowBoard.gridVal > 10 ? root.gridExportColor : root.gridImportColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.gridVal === 0 ? "0 W" : Model.fmtWatts(Math.abs(flowBoard.gridVal)); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.subtitle; font.bold: true; textFormat: Text.PlainText }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: flowBoard.gridVal > 10 ? "Immissione" : (flowBoard.gridVal < -10 ? "Prelievo" : "In equilibrio"); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; textFormat: Text.PlainText }
                            }
                        }

                        // Row 2 Center: Casa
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
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "CASA"; color: root.houseColor; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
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
                                { label: "Produzione oggi", key: "sg_daily_pv_generation", energy: true },
                                { label: "Livello batteria", key: "sg_battery_level", energy: false },
                                { label: "Frequenza rete", key: "sg_grid_frequency", energy: false }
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

                // TAB 2: BATTERIE INDIVIDUALI
                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: Commons.Style.space(8)
                    rowSpacing: Commons.Style.space(8)
                    visible: root.currentTab === "batterie"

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
                                        text: "Batteria " + (modCard.modelData - 4)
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

                                    Text { text: "Tensione"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.volt !== null ? Model.fmtNum(modCard.volt, 1) + " V" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }

                                    Text { text: "Corrente"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.curr !== null ? Model.fmtNum(modCard.curr, 1) + " A" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }

                                    Text { text: "Temperatura"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.temp !== null ? Model.fmtNum(modCard.temp, 1) + " °C" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }

                                    Text { text: "Salute (SoH)"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                    Text { width: modCol.width * 0.5; horizontalAlignment: Text.AlignRight; text: modCard.soh !== null ? Model.fmtNum(modCard.soh, 0) + "%" : "—"; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                }
                            }
                        }
                    }
                }

                // TAB 3: ENERGIA
                Ui.BorderSurface {
                    width: parent.width
                    height: energyCol.implicitHeight + Commons.Style.space(16)
                    visible: root.currentTab === "energia"
                    radius: Commons.Style.cornerRadius
                    color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
                    borderSpec: Commons.Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)

                    Column {
                        id: energyCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Commons.Style.space(8)
                        spacing: Commons.Style.space(6)

                        Row {
                            width: parent.width
                            Text { width: parent.width * 0.52; text: "BILANCIO ENERGETICO"; color: Commons.Color.accent; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                            Text { width: parent.width * 0.24; horizontalAlignment: Text.AlignRight; text: "OGGI"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                            Text { width: parent.width * 0.24; horizontalAlignment: Text.AlignRight; text: "TOTALE"; color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.caption; font.bold: true; textFormat: Text.PlainText }
                        }

                        Ui.PanelSeparator { width: parent.width }

                        Repeater {
                            model: Model.ENERGY_ROWS
                            Row {
                                required property var modelData
                                width: energyCol.width
                                Text { width: parent.width * 0.52; text: modelData.label; elide: Text.ElideRight; color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
                                Text { width: parent.width * 0.24; horizontalAlignment: Text.AlignRight; text: Model.fmtEnergy(root.anyVal(modelData.daily)); color: Commons.Color.foreground; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; font.bold: true; textFormat: Text.PlainText }
                                Text { width: parent.width * 0.24; horizontalAlignment: Text.AlignRight; text: Model.fmtEnergy(root.anyVal(modelData.total)); color: Commons.Color.muted; font.family: Commons.Style.font.family; font.pixelSize: Commons.Style.font.bodySmall; textFormat: Text.PlainText }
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

