import QtQuick
import QtQuick.Layouts

Item {
    property string title: "Home"

    GridLayout {
        anchors.fill: parent
        anchors.margins: 24
        columns: 2
        rows: 2
        columnSpacing: 16
        rowSpacing: 16

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.columnSpan: 2
            color: measureArea.pressed ? "#e8fbe8" : "white"
            border.color: "#12be54"
            border.width: 2
            radius: 2

            Text {
                anchors.centerIn: parent
                text: "Measure Water Quality"
                color: "#2d3436"
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: measureArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: stackView.push(measureScreen)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: calibrateArea.pressed ? "#e8fbe8" : "white"
            border.color: "#12be54"
            border.width: 2
            radius: 2

            Text {
                anchors.centerIn: parent
                text: "Calibrate Probes"
                color: "#2d3436"
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: calibrateArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: stackView.push(calibrateScreen)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: historyArea.pressed ? "#e8fbe8" : "white"
            border.color: "#12be54"
            border.width: 2
            radius: 2

            Text {
                anchors.centerIn: parent
                text: "View History"
                color: "#2d3436"
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }

            MouseArea {
                id: historyArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: stackView.push(historySettlementsScreen)
            }
        }
    }
}
