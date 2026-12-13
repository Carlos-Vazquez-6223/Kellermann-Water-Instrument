import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: root
    visible: true
    width: 800
    height: 480
    title: "Water Quality Instrument"
    color: "#f5f7fa"

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // -- Header bar --
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            color: "white"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                // Back button (visible only on sub-screens)
                Text {
                    id: backButton
                    text: "Back"
                    color: "#12be54"
                    font.pixelSize: 26
                    font.weight: Font.DemiBold
                    visible: stackView.depth > 1
                    Layout.preferredWidth: visible ? 92 : 0
                    Layout.preferredHeight: 56
                    verticalAlignment: Text.AlignVCenter

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -10
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stackView.pop()
                    }
                }

                // Logo (visible only on Home)
                Image {
                    source: "../assets/Kellermann_Foundation_Logo_green_clean.png"
                    Layout.preferredHeight: 40
                    Layout.preferredWidth: 48
                    fillMode: Image.PreserveAspectFit
                    visible: stackView.depth === 1
                }

                // Title
                Text {
                    id: headerTitle
                    text: stackView.depth === 1 ? "Water Quality Instrument" : stackView.currentItem.title
                    color: "#2d3436"
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }

                // Help icon button
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: helpIconArea.pressed ? "#e8f1fb" : "white"
                    border.color: "#3498db"
                    border.width: 2

                    Text {
                        anchors.centerIn: parent
                        text: "?"
                        font.pixelSize: 18
                        font.weight: Font.Bold
                        color: "#3498db"
                    }

                    MouseArea {
                        id: helpIconArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stackView.push(helpScreen)
                    }
                }

                // Update repository icon button
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: updateIconArea.pressed ? "#e8fbe8" : "white"
                    border.color: "#12be54"
                    border.width: 2

                    Text {
                        anchors.centerIn: parent
                        text: "\u27F3"
                        font.pixelSize: 18
                        color: "#12be54"
                    }

                    MouseArea {
                        id: updateIconArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: updateConfirmDialog.open()
                    }
                }

                // Shutdown icon button
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: shutdownIconArea.pressed ? "#fdeaea" : "white"
                    border.color: "#e74c3c"
                    border.width: 2

                    Text {
                        anchors.centerIn: parent
                        text: "\u23FB"
                        font.pixelSize: 16
                        color: "#e74c3c"
                    }

                    MouseArea {
                        id: shutdownIconArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: shutdownConfirmDialog.open()
                    }
                }
            }

            // Green underline
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 2
                color: "#12be54"
            }
        }

        // -- Main content --
        StackView {
            id: stackView
            Layout.fillWidth: true
            Layout.fillHeight: true
            initialItem: homeScreen
        }
    }

    // ── Shutdown confirmation ────────────────────────────────────────────
    Popup {
        id: shutdownConfirmDialog
        anchors.centerIn: Overlay.overlay
        width: 420
        modal: true
        closePolicy: Popup.CloseOnEscape

        height: shutdownCol.implicitHeight + 48

        background: Rectangle {
            color: "white"
            border.color: "#e74c3c"
            border.width: 2
            radius: 6
        }

        ColumnLayout {
            id: shutdownCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            Text {
                text: "Shut Down Device"
                font.pixelSize: 20
                font.weight: Font.Bold
                color: "#2d3436"
            }

            Text {
                Layout.fillWidth: true
                text: "This will safely power off the instrument. Make sure any readings you want to keep have already been saved."
                font.pixelSize: 14
                color: "#636e72"
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                MeasureButton {
                    text: "Shut Down"
                    buttonWidth: 140
                    buttonHeight: 44
                    onClicked: {
                        shutdownConfirmDialog.close()
                        backend.shutdownDevice()
                    }
                }

                Item { Layout.fillWidth: true }

                MeasureButton {
                    text: "Cancel"
                    buttonWidth: 100
                    buttonHeight: 44
                    onClicked: shutdownConfirmDialog.close()
                }
            }
        }
    }

    // ── Update repository confirmation + result ─────────────────────────
    Popup {
        id: updateConfirmDialog
        anchors.centerIn: Overlay.overlay
        width: 460
        modal: true
        closePolicy: Popup.CloseOnEscape

        property bool running: false
        property bool showResult: false
        property string resultText: ""
        property bool success: false

        onOpened: {
            running = false
            showResult = false
            resultText = ""
        }

        height: updateCol.implicitHeight + 48

        background: Rectangle {
            color: "white"
            border.color: "#12be54"
            border.width: 2
            radius: 6
        }

        ColumnLayout {
            id: updateCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            Text {
                text: "Update Repository"
                font.pixelSize: 20
                font.weight: Font.Bold
                color: "#2d3436"
            }

            Text {
                visible: !updateConfirmDialog.showResult
                Layout.fillWidth: true
                text: "Pull the latest code from the repository? This requires a network connection. The app will need to be restarted afterward for changes to take effect."
                font.pixelSize: 14
                color: "#636e72"
                wrapMode: Text.WordWrap
            }

            Text {
                visible: updateConfirmDialog.running
                Layout.fillWidth: true
                text: "Checking for updates\u2026"
                font.pixelSize: 14
                font.italic: true
                color: "#636e72"
            }

            Text {
                visible: updateConfirmDialog.showResult
                Layout.fillWidth: true
                text: updateConfirmDialog.resultText
                font.pixelSize: 13
                font.family: "monospace"
                color: updateConfirmDialog.success ? "#12be54" : "#e74c3c"
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                MeasureButton {
                    visible: !updateConfirmDialog.showResult
                    text: "Check for Updates"
                    buttonWidth: 180
                    buttonHeight: 44
                    enabled: !updateConfirmDialog.running
                    onClicked: {
                        updateConfirmDialog.running = true
                        var result = backend.updateRepository()
                        updateConfirmDialog.running = false
                        updateConfirmDialog.showResult = true
                        updateConfirmDialog.success = !result.startsWith("ERROR:")
                        updateConfirmDialog.resultText = result
                    }
                }

                MeasureButton {
                    visible: updateConfirmDialog.showResult
                    text: "Done"
                    buttonWidth: 110
                    buttonHeight: 44
                    onClicked: updateConfirmDialog.close()
                }

                Item { Layout.fillWidth: true }

                MeasureButton {
                    visible: !updateConfirmDialog.showResult
                    text: "Cancel"
                    buttonWidth: 100
                    buttonHeight: 44
                    enabled: !updateConfirmDialog.running
                    onClicked: updateConfirmDialog.close()
                }
            }
        }
    }

    Component {
        id: homeScreen
        HomeScreen {}
    }

    Component {
        id: measureScreen
        MeasureScreen {}
    }

    Component {
        id: historyScreen
        HistoryScreen {}
    }

    Component {
        id: historySettlementsScreen
        HistorySettlementsScreen {}
    }

    Component {
        id: historyLocationsScreen
        HistoryLocationsScreen {}
    }

    Component {
        id: calibrateScreen
        CalibrateScreen {}
    }

    Component {
        id: helpScreen
        HelpScreen {}
    }

    Component {
        id: historyDetailScreen
        HistoryDetailScreen {}
    }

    Component {
        id: calibrationLogsScreen
        CalibrationLogsScreen {}
    }

    Component {
        id: calibrationLogDetailScreen
        CalibrationLogDetailScreen {}
    }
}
