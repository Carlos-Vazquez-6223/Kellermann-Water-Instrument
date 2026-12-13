import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card

    property string label: ""
    property string valueText: "--"
    property string unit: ""
    property string subtext: ""
    property string status: "unread"  // "unread" | "ideal" | "warning" | "danger"
    property bool active: false

    readonly property var statusColors: ({
        "unread":  "#dfe6e9",
        "ideal":   "#c8f7d4",
        "warning": "#ffe9a8",
        "danger":  "#ffc9c9"
    })

    color: statusColors[status]
    border.color: active ? "#12be54" : "#b2bec3"
    border.width: 2
    radius: 2

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 4

        Text {
            text: card.label
            color: "#2d3436"
            font.pixelSize: 13
            font.weight: Font.DemiBold
            Layout.alignment: Qt.AlignHCenter
        }

        Item { Layout.fillHeight: true }

        Text {
            text: card.valueText + (card.unit ? " " + card.unit : "")
            color: "#2d3436"
            font.pixelSize: 24
            font.weight: Font.Bold
            Layout.alignment: Qt.AlignHCenter
        }

        Text {
            visible: card.subtext !== ""
            text: card.subtext
            color: "#636e72"
            font.pixelSize: 11
            Layout.alignment: Qt.AlignHCenter
        }

        Item { Layout.fillHeight: true }
    }
}
