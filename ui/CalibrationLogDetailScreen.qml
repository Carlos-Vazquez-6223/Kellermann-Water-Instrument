import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: screen
    property string title: "Calibration Detail"
    // A whole session (one calibration run) — may cover 1 sensor
    // ("Calibrate One") or all 4 ("Calibrate All"), all shown together
    // on this one page.
    property var session: ({})

    // Turns a settings/values dict into an array of {k, v} pairs a
    // Repeater can iterate, with numbers rounded for display.
    function pairs(obj) {
        var out = []
        if (!obj) return out
        var keys = Object.keys(obj)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            var v = obj[k]
            if (typeof v === "number") {
                v = (Math.round(v * 10000) / 10000).toString()
            }
            out.push({ k: k, v: v })
        }
        return out
    }

    function dateOf(timestamp) {
        return timestamp ? timestamp.split("T")[0] : "—"
    }
    function timeOf(timestamp) {
        return timestamp && timestamp.indexOf("T") >= 0 ? timestamp.split("T")[1] : ""
    }

    // Reusable labeled key/value block used for pre/post/true-value sections.
    component KeyValueSection: ColumnLayout {
        property string sectionTitle: ""
        property var kvData: ({})
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: sectionTitle
            color: "#2d3436"
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: pairsCol.implicitHeight + 20
            color: "white"
            border.color: "#dfe6e9"
            border.width: 1
            radius: 2

            ColumnLayout {
                id: pairsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 4

                Repeater {
                    model: screen.pairs(kvData)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        Text {
                            text: modelData.k
                            color: "#636e72"
                            font.pixelSize: 13
                            Layout.preferredWidth: 140
                        }
                        Text {
                            text: modelData.v
                            color: "#2d3436"
                            font.pixelSize: 13
                            font.family: "monospace"
                            Layout.fillWidth: true
                        }
                    }
                }

                Text {
                    visible: screen.pairs(kvData).length === 0
                    text: "—"
                    color: "#b2bec3"
                    font.pixelSize: 13
                }
            }
        }
    }

    // One sensor's worth of results within the session — sensor name
    // header plus its own true/pre/post sections.
    component SensorResultBlock: ColumnLayout {
        property var sensorEntry: ({})
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: "#dfe6e9"
        }

        Text {
            text: sensorEntry.sensor_display ? sensorEntry.sensor_display : sensorEntry.sensor
            color: "#12be54"
            font.pixelSize: 17
            font.weight: Font.Bold
        }

        KeyValueSection {
            sectionTitle: "Reference Values Used"
            kvData: sensorEntry.true_values
        }
        KeyValueSection {
            sectionTitle: "Before Calibration"
            kvData: sensorEntry.pre_calibration
        }
        KeyValueSection {
            sectionTitle: "After Calibration"
            kvData: sensorEntry.post_calibration
        }
    }

    ScrollView {
        anchors.fill: parent
        clip: true

        ColumnLayout {
            width: screen.width - 32
            x: 16
            y: 16
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                spacing: 24

                Text {
                    text: screen.dateOf(screen.session.timestamp)
                    color: "#2d3436"
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: screen.timeOf(screen.session.timestamp)
                    color: "#636e72"
                    font.pixelSize: 14
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: "#dfe6e9"
            }

            // Operator info shown once — it's the same for every sensor
            // calibrated in this session.
            KeyValueSection {
                sectionTitle: "Operator Info"
                kvData: ({
                    "Name": screen.session.operator ? screen.session.operator : "—",
                    "Settlement": screen.session.settlement ? screen.session.settlement : "—",
                    "Location": screen.session.location ? screen.session.location : "—"
                })
            }

            // One block per sensor calibrated in this session — for
            // "Calibrate All" this repeats up to 4 times on this same page.
            Repeater {
                model: screen.session.entries ? screen.session.entries : []
                SensorResultBlock {
                    sensorEntry: modelData
                }
            }

            Item { Layout.preferredHeight: 16 }
        }
    }
}
