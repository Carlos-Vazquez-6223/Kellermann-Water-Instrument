import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Thresholds.js" as Thresholds

Item {
    property string title: "Measure"

    property string flowState: "idle"
    property int step: 0
    property string errorText: ""

    readonly property var steps: [
        { key: "temp",  label: "temperature" },
        { key: "ph",    label: "pH"          },
        { key: "orp",   label: "ORP"         },
        { key: "EC",    label: "Electrical Conductivity"},
        { key: "tds",   label: "TDS"         }
    ]

    property string tempStatus: "unread"
    property string phStatus:   "unread"
    property string orpStatus:  "unread"
    property string tdsStatus:  "unread"

    property string tempValueText: "--.-"
    property string phValueText:   "--.--"
    property string orpValueText:  "---"
    property string tdsValueText:  "---"
    property string conductivityValueText: "---"
    property string conductivityStatus: "unread"

    property string toastText: ""

    // -- Settlement / location picker -----------------------------------
    property var settlementNames: []
    property var locationNames: []
    property string selectedSettlement: ""
    property string selectedLocation: ""
    property string addDialogMode: ""   // "settlement" | "location"
    property string addDialogError: ""

    function refreshSettlements() {
        settlementNames = backend.settlementNames()
    }

    function refreshLocations() {
        locationNames = selectedSettlement.length > 0
                         ? backend.locationsForSettlement(selectedSettlement)
                         : []
    }

    function selectSettlement(name) {
        selectedSettlement = name
        selectedLocation = ""
        refreshLocations()
    }

    function selectLocation(name) {
        selectedLocation = name
    }

    function openAddDialog(mode) {
        addDialogMode = mode
        addDialogField.text = ""
        addDialogError = ""
        addDialog.open()
        addDialogField.forceActiveFocus()
    }

    function confirmAddDialog() {
        var name = addDialogField.text.trim()
        if (name.length === 0) {
            addDialogError = "Name is required"
            return
        }
        var result
        if (addDialogMode === "settlement") {
            result = backend.addSettlement(name)
            if (result.indexOf("ERROR:") === 0) { addDialogError = result.substring(7).trim(); return }
            refreshSettlements()
            selectSettlement(result)
        } else {
            result = backend.addLocation(selectedSettlement, name)
            if (result.indexOf("ERROR:") === 0) { addDialogError = result.substring(7).trim(); return }
            refreshLocations()
            selectLocation(result)
        }
        addDialog.close()
    }

    Component.onCompleted: refreshSettlements()
    StackView.onStatusChanged: {
        if (StackView.status === StackView.Active) {
            refreshSettlements()
            refreshLocations()
        }
    }

    function startReading() {
        tempStatus = "unread"; phStatus = "unread"
        orpStatus = "unread";  tdsStatus = "unread"
        tempValueText = "--.-"; phValueText = "--.--"
        orpValueText = "---";   tdsValueText = "---"
        conductivityValueText = "---"
        conductivityStatus = "unread"
        toastText = ""
        errorText = ""
        step = 0
        flowState = "reading"
    }

    function advanceReading() {
        var value = 0
        if (step === 0) {
            value = backend.takeTempReading()
            tempValueText = value.toFixed(1)
            tempStatus = Thresholds.classifyTemp(value)
        } else if (step === 1) {
            value = backend.takePhReading()
            phValueText = value.toFixed(2)
            phStatus = Thresholds.classifyPh(value)
        } else if (step === 2) {
            value = backend.takeOrpReading()
            orpValueText = value.toFixed(0)
            orpStatus = Thresholds.classifyOrp(value)
        } else if (step === 3) {
            value = backend.takeTdsReading()
            tdsValueText = value.toFixed(0)
            tdsStatus = Thresholds.classifyTds(value)
            conductivityValueText = backend.lastConductivity().toFixed(0)
            conductivityStatus = tdsStatus   // shares TDS's status — no independent threshold, same as PDF export

        }
        step = step + 1
        if (step >= 4) {
            flowState = "ready"
        }
    }

    function saveReading() {
        if (selectedSettlement.length === 0) {
            errorText = "Settlement is required"
            return
        }
        if (selectedLocation.length === 0) {
            errorText = "Location is required"
            return
        }
        errorText = ""
        var savedSettlement = selectedSettlement
        var savedLocation = selectedLocation
        backend.saveReading(savedSettlement, savedLocation)
        toastText = "Saved"
        toastTimer.restart()
        flowState = "idle"
        tempStatus = "unread"; phStatus = "unread"
        orpStatus = "unread";  tdsStatus = "unread"
        tempValueText = "--.-"; phValueText = "--.--"
        orpValueText = "---";   tdsValueText = "---"
        conductivityText = ""
        selectedSettlement = ""
        selectedLocation = ""
        // Jump straight to this location's reading list, skipping the
        // settlement/location picker screens, so the operator immediately
        // sees the reading they just saved.
        stackView.replace(historyScreen, { settlement: savedSettlement, location: savedLocation })
    }

    Timer {
        id: toastTimer
        interval: 2000
        onTriggered: toastText = ""
    }

    // -- "Add new settlement / location" modal ---------------------------
    Popup {
        id: addDialog
        anchors.centerIn: Overlay.overlay
        width: 420
        modal: true
        closePolicy: Popup.CloseOnEscape
        height: addDialogCol.implicitHeight + 48
        onClosed: addDialogMode = ""

        background: Rectangle {
            color: "white"
            border.color: "#12be54"
            border.width: 2
            radius: 6
        }

        ColumnLayout {
            id: addDialogCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            Text {
                text: addDialogMode === "settlement" ? "Add New Settlement" : "Add New Location"
                font.pixelSize: 20
                font.weight: Font.Bold
                color: "#2d3436"
            }

            TextField {
                id: addDialogField
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                font.pixelSize: 18
                color: "#2d3436"
                placeholderText: addDialogMode === "settlement" ? "e.g. Rio Verde" : "e.g. Well 1"
                background: Rectangle {
                    color: "white"
                    border.color: "#b2bec3"
                    border.width: 1
                    radius: 2
                }
                Keys.onReturnPressed: confirmAddDialog()
            }

            Text {
                visible: addDialogError.length > 0
                text: addDialogError
                color: "#d63031"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Item { Layout.fillWidth: true }
                MeasureButton {
                    text: "Cancel"
                    buttonWidth: 120
                    buttonHeight: 48
                    onClicked: addDialog.close()
                }
                MeasureButton {
                    text: "Add"
                    buttonWidth: 120
                    buttonHeight: 48
                    onClicked: confirmAddDialog()
                }
            }
        }
    }

    // -- Settlement / location dropdown menus -----------------------------
    Menu {
        id: settlementMenu
        Repeater {
            model: settlementNames
            MenuItem { text: modelData; onTriggered: selectSettlement(modelData) }
        }
        MenuSeparator { visible: settlementNames.length > 0 }
        MenuItem { text: "+ Add new settlement"; onTriggered: openAddDialog("settlement") }
    }

    Menu {
        id: locationMenu
        Repeater {
            model: locationNames
            MenuItem { text: modelData; onTriggered: selectLocation(modelData) }
        }
        MenuSeparator { visible: locationNames.length > 0 }
        MenuItem { text: "+ Add new location"; onTriggered: openAddDialog("location") }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        GridLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 212
            columns: 3
            rows: 2
            columnSpacing: 12
            rowSpacing: 12

            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "Temperature"; unit: "°C"
                valueText: tempValueText; status: tempStatus
                active: flowState === "reading" && step === 0
            }
            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "pH"; unit: ""
                valueText: phValueText; status: phStatus
                active: flowState === "reading" && step === 1
            }
            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "ORP"; unit: "mV"
                valueText: orpValueText; status: orpStatus
                active: flowState === "reading" && step === 2
            }
            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "TDS"; unit: "ppm"
                valueText: tdsValueText; status: tdsStatus
                active: flowState === "reading" && step === 3
            }
            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "Conductivity"; unit: "µS/cm"
                valueText: conductivityValueText; status: conductivityStatus
                active: flowState === "reading" && step === 3
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                Text {
                    text: "Settlement:"
                    color: "#2d3436"
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }
                MeasureButton {
                    id: settlementBtn
                    text: selectedSettlement.length > 0 ? selectedSettlement : "Choose \u25be"
                    buttonWidth: 240
                    buttonHeight: 52
                    onClicked: settlementMenu.popup(settlementBtn, 0, settlementBtn.height + 4)
                }
                Text {
                    text: "Location:"
                    color: "#2d3436"
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }
                MeasureButton {
                    id: locationBtn
                    text: selectedLocation.length > 0 ? selectedLocation : "Choose \u25be"
                    buttonWidth: 240
                    buttonHeight: 52
                    enabled: selectedSettlement.length > 0
                    opacity: enabled ? 1.0 : 0.4
                    onClicked: locationMenu.popup(locationBtn, 0, locationBtn.height + 4)
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                visible: flowState === "ready" && errorText.length > 0
                text: errorText
                color: "#d63031"
                font.pixelSize: 16
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 64

            RowLayout {
                anchors.fill: parent
                visible: flowState === "idle"
                spacing: 12

                Item { Layout.fillWidth: true }

                MeasureButton {
                    text: "Take Reading"
                    buttonWidth: 190
                    buttonHeight: 58
                    onClicked: startReading()
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: toastText
                    color: "#12be54"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    visible: toastText.length > 0
                }
            }

            RowLayout {
                anchors.fill: parent
                visible: flowState === "reading"
                spacing: 16

                Text {
                    Layout.fillWidth: true
                    text: step < 4 ? ("Swish " + steps[step].label + " probe in water") : ""
                    color: "#12be54"
                    font.pixelSize: 28
                    font.weight: Font.Bold
                }

                MeasureButton {
                    text: "Continue"
                    buttonWidth: 190
                    buttonHeight: 58
                    onClicked: advanceReading()
                }
            }

            RowLayout {
                anchors.fill: parent
                visible: flowState === "ready"
                spacing: 12

                Item { Layout.fillWidth: true }

                MeasureButton {
                    text: "Retake"
                    buttonWidth: 190
                    buttonHeight: 58
                    onClicked: startReading()
                }

                MeasureButton {
                    text: "Save"
                    buttonWidth: 190
                    buttonHeight: 58
                    onClicked: saveReading()
                }

                Item { Layout.fillWidth: true }
            }

        }
    }
}
