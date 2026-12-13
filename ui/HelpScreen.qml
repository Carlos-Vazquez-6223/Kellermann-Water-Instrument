import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia

Item {
    property string title: "Help"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        Video {
            id: videoPlayer
            Layout.fillWidth: true
            Layout.fillHeight: true
            source: Qt.resolvedUrl("../assets/tutorial.mp4")
            fillMode: VideoOutput.PreserveAspectFit
            muted: true
            onErrorOccurred: (error, errorString) => console.log("Video error:", error, errorString)

            property bool posterLoaded: false
            onPositionChanged: {
                if (!posterLoaded && position > 0) {
                    pause()
                    posterLoaded = true
                }
            }

            Component.onCompleted: play()
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            spacing: 16

            Rectangle {
                width: 120
                height: 44
                radius: 2
                color: playArea.pressed ? "#e8fbe8" : "white"
                border.color: "#12be54"
                border.width: 2

                Text {
                    anchors.centerIn: parent
                    text: videoPlayer.playbackState === MediaPlayer.PlayingState ? "Pause" : "Play"
                    color: "#2d3436"
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: playArea
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (videoPlayer.playbackState === MediaPlayer.PlayingState)
                            videoPlayer.pause()
                        else
                            videoPlayer.play()
                    }
                }
            }

            Slider {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                from: 0
                to: videoPlayer.duration
                value: videoPlayer.position
                onMoved: videoPlayer.seek(value)

                background: Rectangle {
                    x: parent.leftPadding
                    y: parent.topPadding + parent.availableHeight / 2 - height / 2
                    width: parent.availableWidth
                    height: 4
                    radius: 2
                    color: "#dfe6e9"

                    Rectangle {
                        width: parent.parent.visualPosition * parent.width
                        height: parent.height
                        radius: 2
                        color: "#12be54"
                    }
                }

                handle: Rectangle {
                    x: parent.leftPadding + parent.visualPosition * (parent.availableWidth - width)
                    y: parent.topPadding + parent.availableHeight / 2 - height / 2
                    width: 28
                    height: 28
                    radius: 2
                    color: parent.pressed ? "#e8fbe8" : "white"
                    border.color: "#12be54"
                    border.width: 2
                }
            }
        }
    }
}
