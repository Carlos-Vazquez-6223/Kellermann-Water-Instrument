import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Thresholds.js" as Thresholds

Item {
    property string title: "History Detail"
    property var reading: ({})

    function fmt(v, digits) {
        if (v === null || v === undefined) return "--"
        return Number(v).toFixed(digits)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 24

            Text {
                text: (reading.label ? reading.label : "—")
                      + "  •  "
                      + (reading.location ? reading.location : "—")
                color: "#2d3436"
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            Text {
                text: reading.timestamp ? reading.timestamp : ""
                color: "#636e72"
                font.pixelSize: 14
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: "#dfe6e9"
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 2
            rows: 2
            columnSpacing: 12
            rowSpacing: 12

            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "Temperature"; unit: "°C"
                valueText: fmt(reading.temp_c, 1)
                status: Thresholds.classifyTemp(reading.temp_c)
                active: false
            }
            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "pH"; unit: ""
                valueText: fmt(reading.ph, 2)
                status: Thresholds.classifyPh(reading.ph)
                active: false
            }
            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "ORP"; unit: "mV"
                valueText: fmt(reading.orp_mv, 0)
                status: Thresholds.classifyOrp(reading.orp_mv)
                active: false
            }
            SensorCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                label: "TDS"; unit: "ppm"
                valueText: fmt(reading.tds_ppm, 0)
                status: Thresholds.classifyTds(reading.tds_ppm)
                subtext: (reading.conductivity_us_cm === null || reading.conductivity_us_cm === undefined)
                         ? "" : "Conductivity: " + fmt(reading.conductivity_us_cm, 0) + " \u00b5S/cm"
                active: false
            }
        }
    }
}
