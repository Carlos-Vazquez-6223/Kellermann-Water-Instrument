import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: screen
    property string title: "Calibration Logs"

    // Each item here is a SESSION (one calibration run), not a single
    // sensor — so a "Calibrate All" run shows up as one row covering all
    // four sensors, not four separate rows.
    property var sessions: []

    function reload() {
        sessions = backend.getCalibrationSessions()
    }

    function dateOf(timestamp) {
        return timestamp ? timestamp.split("T")[0] : "—"
    }
    function timeOf(timestamp) {
        return timestamp && timestamp.indexOf("T") >= 0 ? timestamp.split("T")[1] : ""
    }
    function sensorList(sensors) {
        return sensors && sensors.length > 0 ? sensors.join(", ") : "—"
    }

    Component.onCompleted: reload()
    StackView.onStatusChanged: {
        if (StackView.status === StackView.Active) reload()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        Text {
            text: "Calibration Logs"
            color: "#2d3436"
            font.pixelSize: 22
            font.weight: Font.Bold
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
                text: "No calibrations logged yet"
                color: "#636e72"
                font.pixelSize: 16
            }

            ListView {
                id: listView
                anchors.fill: parent
                anchors.margins: 4
                clip: true
                model: screen.sessions
                spacing: 6

                delegate: Rectangle {
                    width: ListView.view.width
                    height: 68
                    radius: 2
                    border.color: "#dfe6e9"
                    border.width: 1
                    color: "white"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: screen.dateOf(modelData.timestamp)
                                color: "#2d3436"
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: screen.sensorList(modelData.sensors)
                                color: "#12be54"
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                        }
                        Text {
                            text: modelData.operator ? modelData.operator : "—"
                            color: "#636e72"
                            font.pixelSize: 14
                        }
                        Text {
                            text: screen.timeOf(modelData.timestamp)
                            color: "#636e72"
                            font.pixelSize: 13
                        }
                        Text {
                            text: "\u203a"
                            color: "#b2bec3"
                            font.pixelSize: 22
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stackView.push(calibrationLogDetailScreen, { session: modelData })
                    }
                }
            }
        }
    }
}
