import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Thresholds.js" as Thresholds

Item {
    id: screen
    property string settlement: ""
    property string location: ""
    property string title: settlement.length > 0 ? (settlement + "  \u2022  " + location) : "History"

    property var rows: []
    property var selectedIds: []
    property string toastText: ""
    property bool exportMode: false
    property var exportDrives: []
    property int selectedExportDrive: -1
    property var importFiles: []
    property var selectedImportPaths: []

    function reload() {
        rows = backend.historyReadings(settlement, location)
    }

    function enterExportMode() {
        selectedIds = []
        exportMode = true
    }

    function exitExportMode() {
        selectedIds = []
        exportMode = false
    }

    function toggleSelection(id) {
        var idx = selectedIds.indexOf(id)
        if (idx >= 0) {
            selectedIds.splice(idx, 1)
        } else {
            selectedIds.push(id)
        }
        selectedIds = selectedIds.slice()
    }

    function openExportDialog(exportAll) {
        if (exportAll) {
            selectedIds = screen.rows.map(function(r) { return r.id })
        }
        refreshExportDrives()
        exportDialog.visible = true
    }

    function refreshExportDrives() {
        var oldPath = selectedExportDrive >= 0 && selectedExportDrive < exportDrives.length
                      ? exportDrives[selectedExportDrive].path : ""
        exportDrives = backend.getUsbDrives()
        selectedExportDrive = -1
        for (var i = 0; i < exportDrives.length; i++) {
            if (exportDrives[i].path === oldPath) {
                selectedExportDrive = i
            }
        }
        if (selectedExportDrive < 0 && exportDrives.length === 1) {
            selectedExportDrive = 0
        }
    }

    function exportReadings(format) {
        var ids = selectedIds.join(",")
        var dest = exportDrives[selectedExportDrive].path
        var result = format === "csv" ? backend.exportCsv(ids, dest) : backend.exportPdf(ids, dest)
        exportDialog.visible = false
        exitExportMode()
        showMessage(result.length > 0 ? "Exported " + result.split("/").pop() : "Export failed")
    }

    function openImportDialog() {
        refreshImportFiles()
        selectedImportPaths = importFiles.length === 1 ? [importFiles[0].path] : []
        importDialog.visible = true
    }

    function refreshImportFiles() {
        var oldPaths = selectedImportPaths.slice()
        importFiles = backend.getUsbCsvFiles()
        selectedImportPaths = []
        for (var i = 0; i < importFiles.length; i++) {
            if (oldPaths.indexOf(importFiles[i].path) >= 0) {
                selectedImportPaths.push(importFiles[i].path)
            }
        }
        selectedImportPaths = selectedImportPaths.slice()
    }

    function toggleImportFile(path) {
        var idx = selectedImportPaths.indexOf(path)
        if (idx >= 0) {
            selectedImportPaths.splice(idx, 1)
        } else {
            selectedImportPaths.push(path)
        }
        selectedImportPaths = selectedImportPaths.slice()
    }

    function importReadings() {
        var imported = 0
        var skipped = 0
        var error = ""
        for (var i = 0; i < selectedImportPaths.length; i++) {
            var result = backend.importCsv(selectedImportPaths[i])
            if (result.error && result.error.length > 0) {
                error = result.error
            }
            imported += result.imported
            skipped += result.skipped
        }
        importDialog.visible = false
        reload()
        if (error.length > 0) {
            showMessage(error)
        } else {
            showMessage("Imported " + imported + ", skipped " + skipped + " duplicates")
        }
    }

    function showMessage(message) {
        toastText = message
        toastTimer.restart()
    }

    Component.onCompleted: reload()

    StackView.onStatusChanged: {
        if (StackView.status === StackView.Active) reload()
    }

    readonly property var statusColors: ({
        "unread":  "#b2bec3",
        "ideal":   "#12be54",
        "warning": "#f1c40f",
        "danger":  "#d63031"
    })

    function fmt(v, digits, suffix) {
        if (v === null || v === undefined) return "--"
        return Number(v).toFixed(digits) + suffix
    }

    // Conductivity has no threshold of its own (it's a direct derivative of
    // the TDS reading), so it rides along with the TDS chip as extra detail
    // rather than getting its own colored dot — same treatment as the
    // History Detail screen's TDS card subtext.
    function condSuffix(v) {
        if (v === null || v === undefined) return ""
        return " / " + Number(v).toFixed(0) + " \u00b5S/cm"
    }

    Timer {
        id: toastTimer
        interval: 3000
        onTriggered: screen.toastText = ""
    }

    Timer {
        interval: 1000
        repeat: true
        running: exportDialog.visible || importDialog.visible
        onTriggered: {
            if (exportDialog.visible) {
                screen.refreshExportDrives()
            }
            if (importDialog.visible) {
                screen.refreshImportFiles()
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // Normal top bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            visible: !screen.exportMode

            Text {
                text: screen.rows.length + (screen.rows.length === 1 ? " test" : " tests") + " at this location"
                color: "#636e72"
                font.pixelSize: 14
                Layout.fillWidth: true
            }

            MeasureButton {
                text: "Import"
                buttonWidth: 150
                onClicked: screen.openImportDialog()
            }

            MeasureButton {
                text: "Export"
                buttonWidth: 150
                onClicked: screen.enterExportMode()
            }
        }

        // Export mode top bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            visible: screen.exportMode

            Text {
                text: screen.selectedIds.length > 0
                      ? screen.selectedIds.length + " selected"
                      : "Select readings to export"
                color: "#2d3436"
                font.pixelSize: 14
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            MeasureButton {
                text: "Export All"
                buttonWidth: 150
                onClicked: screen.openExportDialog(true)
            }

            MeasureButton {
                text: "Export Selected"
                buttonWidth: 190
                enabled: screen.selectedIds.length > 0
                opacity: enabled ? 1.0 : 0.4
                onClicked: screen.openExportDialog(false)
            }

            MeasureButton {
                text: "Cancel"
                buttonWidth: 130
                onClicked: screen.exitExportMode()
            }
        }

        Text {
            text: screen.toastText
            color: "#12be54"
            font.pixelSize: 14
            font.weight: Font.DemiBold
            visible: screen.toastText.length > 0
            Layout.alignment: Qt.AlignHCenter
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "white"
            border.color: "#dfe6e9"
            border.width: 1
            radius: 2

            Text {
                anchors.centerIn: parent
                visible: listView.count === 0
                text: "No readings yet"
                color: "#636e72"
                font.pixelSize: 16
            }

            ListView {
                id: listView
                anchors.fill: parent
                anchors.margins: 4
                clip: true
                model: screen.rows
                spacing: 6

                delegate: Rectangle {
                    width: ListView.view.width
                    height: 80
                    radius: 2
                    border.color: "#dfe6e9"
                    border.width: 1
                    color: "white"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        // Selection indicator — only in export mode
                        Rectangle {
                            visible: screen.exportMode
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            Layout.alignment: Qt.AlignVCenter
                            radius: 2
                            color: screen.selectedIds.indexOf(modelData.id) >= 0 ? "#12be54" : "transparent"
                            border.color: screen.selectedIds.indexOf(modelData.id) >= 0 ? "#12be54" : "#b2bec3"
                            border.width: 2
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Text {
                                    text: "Reading #" + modelData.id
                                    color: "#2d3436"
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: modelData.timestamp
                                    color: "#636e72"
                                    font.pixelSize: 13
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14

                                Repeater {
                                    model: [
                                        { value: modelData.temp_c,  cls: Thresholds.classifyTemp(modelData.temp_c),  text: screen.fmt(modelData.temp_c, 1, " \u00b0C") },
                                        { value: modelData.ph,      cls: Thresholds.classifyPh(modelData.ph),       text: screen.fmt(modelData.ph, 2, " pH") },
                                        { value: modelData.orp_mv,  cls: Thresholds.classifyOrp(modelData.orp_mv),  text: screen.fmt(modelData.orp_mv, 0, " mV") },
                                        { value: modelData.tds_ppm, cls: Thresholds.classifyTds(modelData.tds_ppm), text: screen.fmt(modelData.tds_ppm, 0, " ppm") + screen.condSuffix(modelData.conductivity_us_cm) }
                                    ]
                                    delegate: RowLayout {
                                        spacing: 6
                                        Rectangle {
                                            width: 10; height: 10; radius: 5
                                            color: screen.statusColors[modelData.cls]
                                        }
                                        Text {
                                            text: modelData.text
                                            color: "#2d3436"
                                            font.pixelSize: 13
                                        }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (screen.exportMode) {
                                screen.toggleSelection(modelData.id)
                            } else {
                                stackView.push(historyDetailScreen, { reading: modelData })
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: exportDialog
        anchors.fill: parent
        color: "#80000000"
        visible: false
        z: 100

        MouseArea {
            anchors.fill: parent
            onClicked: exportDialog.visible = false
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(620, parent.width - 40)
            height: exportContent.implicitHeight + 48
            radius: 2
            color: "white"
            border.color: "#dfe6e9"
            border.width: 1

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: exportContent
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                Text {
                    text: "Export to USB"
                    color: "#2d3436"
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }

                Text {
                    text: screen.selectedIds.length > 0 ? screen.selectedIds.length + " readings selected" : "All readings"
                    color: "#636e72"
                    font.pixelSize: 13
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe6e9" }

                Text {
                    text: "USB Drives:"
                    color: "#2d3436"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }

                Text {
                    visible: screen.exportDrives.length === 0
                    text: "No USB drives found."
                    color: "#d63031"
                    font.pixelSize: 13
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: screen.exportDrives.length > 0

                    Repeater {
                        model: screen.exportDrives
                        delegate: RadioButton {
                            text: modelData.name
                            checked: screen.selectedExportDrive === index
                            onClicked: screen.selectedExportDrive = index
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe6e9" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Item { Layout.fillWidth: true }

                    MeasureButton {
                        text: "CSV"
                        buttonWidth: 130
                        enabled: screen.selectedExportDrive >= 0
                        opacity: enabled ? 1.0 : 0.4
                        onClicked: screen.exportReadings("csv")
                    }

                    MeasureButton {
                        text: "PDF"
                        buttonWidth: 130
                        enabled: screen.selectedExportDrive >= 0
                        opacity: enabled ? 1.0 : 0.4
                        onClicked: screen.exportReadings("pdf")
                    }

                    MeasureButton {
                        text: "Cancel"
                        buttonWidth: 130
                        onClicked: exportDialog.visible = false
                    }

                    Item { Layout.fillWidth: true }
                }
            }
        }
    }

    Rectangle {
        id: importDialog
        anchors.fill: parent
        color: "#80000000"
        visible: false
        z: 100

        MouseArea {
            anchors.fill: parent
            onClicked: importDialog.visible = false
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(620, parent.width - 40)
            height: importContent.implicitHeight + 48
            radius: 2
            color: "white"
            border.color: "#dfe6e9"
            border.width: 1

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: importContent
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                Text {
                    text: "Import from USB"
                    color: "#2d3436"
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe6e9" }

                Text {
                    text: "CSV files found:"
                    color: "#2d3436"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }

                Text {
                    visible: screen.importFiles.length === 0
                    text: "No CSV files found on USB drives."
                    color: "#d63031"
                    font.pixelSize: 13
                }

                ScrollView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(180, Math.max(70, screen.importFiles.length * 62))
                    visible: screen.importFiles.length > 0
                    clip: true

                    ColumnLayout {
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: screen.importFiles
                            delegate: Rectangle {
                                Layout.fillWidth: true
                                height: 54
                                color: "white"

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22
                                        radius: 2
                                        color: screen.selectedImportPaths.indexOf(modelData.path) >= 0 ? "#12be54" : "transparent"
                                        border.color: screen.selectedImportPaths.indexOf(modelData.path) >= 0 ? "#12be54" : "#b2bec3"
                                        border.width: 2
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name + " - " + modelData.count + " records"
                                              + (modelData.latest ? ", latest " + modelData.latest : "")
                                        color: "#2d3436"
                                        font.pixelSize: 14
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: screen.toggleImportFile(modelData.path)
                                }
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe6e9" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Item { Layout.fillWidth: true }

                    MeasureButton {
                        text: "Import"
                        buttonWidth: 150
                        enabled: screen.selectedImportPaths.length > 0
                        opacity: enabled ? 1.0 : 0.4
                        onClicked: screen.importReadings()
                    }

                    MeasureButton {
                        text: "Cancel"
                        buttonWidth: 130
                        onClicked: importDialog.visible = false
                    }

                    Item { Layout.fillWidth: true }
                }
            }
        }
    }
}
