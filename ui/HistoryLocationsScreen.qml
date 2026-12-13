import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: screen
    property string settlement: ""
    property string title: settlement

    property var rows: []

    function reload() {
        rows = settlement.length > 0 ? backend.historyLocations(settlement) : []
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
            text: screen.settlement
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
                    height: 68
                    radius: 2
                    border.color: "#dfe6e9"
                    border.width: 1
                    color: "white"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 12

                        Text {
                            text: modelData.location
                            color: "#2d3436"
                            font.pixelSize: 18
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                        }
                        Text {
                            text: modelData.count + (modelData.count === 1 ? " test" : " tests")
                            color: "#636e72"
                            font.pixelSize: 14
                        }
                        Text {
                            text: modelData.latest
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
                        onClicked: stackView.push(historyScreen, {
                            settlement: screen.settlement,
                            location: modelData.location
                        })
                    }
                }
            }
        }
    }
}
