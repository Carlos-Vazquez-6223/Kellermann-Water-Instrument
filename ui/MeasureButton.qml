import QtQuick
import QtQuick.Layouts

Rectangle {
    id: btn
    signal clicked()

    property string text: ""
    property int buttonWidth: 160
    property int buttonHeight: 52

    implicitWidth: buttonWidth
    implicitHeight: buttonHeight
    Layout.preferredWidth: buttonWidth
    Layout.preferredHeight: buttonHeight
    radius: 2
    color: enabled && mouseArea.pressed ? "#e8fbe8" : "white"
    border.color: "#12be54"
    border.width: 2

    Text {
        anchors.centerIn: parent
        anchors.margins: 6
        text: btn.text
        color: "#2d3436"
        font.pixelSize: 17
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.WordWrap
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        enabled: btn.enabled
        onClicked: btn.clicked()
    }
}
