import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: screen
    property string title: "calibrate probes"
    property var status: ({ path: "", json: "{}" })
    property bool editMode: false
    property string editError: ""
    property bool jsonExpanded: false

    function reload() {
        status = backend.getCalibration()
        if (!editMode) jsonEditor.text = status.json
    }

    Component.onCompleted: reload()
    StackView.onStatusChanged: {
        if (StackView.status === StackView.Active) reload()
    }

    // ── Reusable calibration modal ────────────────────────────────────────
    // No raw voltage/temperature ever touches this layer — the backend
    // only ever hands back a calibrated "current" reading, and only ever
    // receives the known reference value the user typed in.
    component CalibDialog: Popup {
        id: dlg
        property string sensorName: ""
        property string instructions: ""
        property real currentValue: 0
        property string currentUnitLabel: ""
        property string inputPlaceholder: ""
        property string resultText: ""
        property bool success: false
        property bool isLastStep: false
        property string advanceMessage: "Moving to the next sensor…"

        signal lockIn(string userInput)

        // Shared polling infrastructure: rather than each dialog rolling
        // its own Timer, this fires pollRequested() every pollInterval ms
        // and tracks pollElapsed so the progress bar below can show how
        // long until the next automatic reading.
        signal pollRequested()
        property real pollElapsed: 0
        readonly property int pollInterval: 3000

        Timer {
            id: pollTimer
            interval: 50
            repeat: true
            running: dlg.visible
            onTriggered: {
                dlg.pollElapsed += interval
                if (dlg.pollElapsed >= dlg.pollInterval) {
                    dlg.pollElapsed = 0
                    dlg.pollRequested()
                }
            }
        }

        // Auto-advance to the next sensor when calibrating all sensors in
        // sequence. Give the user a moment to see the confirmation text
        // before the dialog closes itself and the next one opens.
        Timer {
            id: autoAdvanceTimer
            interval: 1200
            onTriggered: if (dlg.visible) dlg.close()
        }

        onSuccessChanged: {
            if (dlg.success && screen.calibratingAll) {
                autoAdvanceTimer.restart()
            }
        }

        anchors.centerIn: Overlay.overlay
        width: 500
        modal: true
        closePolicy: Popup.CloseOnEscape

        // auto-size height to content
        height: dlgCol.implicitHeight + 48

        background: Rectangle {
            color: "white"
            border.color: "#12be54"
            border.width: 2
            radius: 6
        }

        ColumnLayout {
            id: dlgCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            Text {
                text: dlg.sensorName
                font.pixelSize: 20
                font.weight: Font.Bold
                color: "#2d3436"
            }

            Text {
                Layout.fillWidth: true
                text: dlg.instructions
                font.pixelSize: 14
                color: "#636e72"
                wrapMode: Text.WordWrap
            }

            // Big, prominent box: what the instrument is currently
            // reporting — the calibrated value, polled periodically while
            // this dialog is open.
            Rectangle {
                visible: dlg.currentUnitLabel !== ""
                Layout.fillWidth: true
                height: 48
                color: "#f0faf4"
                border.color: "#12be54"
                border.width: 1
                radius: 4
                Text {
                    anchors.centerIn: parent
                    text: dlg.currentValue.toFixed(2) + " " + dlg.currentUnitLabel
                    font.pixelSize: 18
                    font.family: "monospace"
                    color: "#2d3436"
                }
            }

            // Poll progress meter: fills up over pollInterval ms, then
            // resets to 0 the instant a fresh reading comes in — a visual
            // countdown to the next automatic poll.
            Rectangle {
                visible: dlg.currentUnitLabel !== ""
                Layout.fillWidth: true
                height: 6
                radius: 3
                color: "#e8ecef"

                Rectangle {
                    height: parent.height
                    radius: 3
                    color: "#12be54"
                    width: parent.width * Math.min(1, dlg.pollElapsed / dlg.pollInterval)
                }
            }

            TextField {
                id: userInput
                Layout.fillWidth: true
                placeholderText: dlg.inputPlaceholder
                inputMethodHints: Qt.ImhFormattedNumbersOnly
                font.pixelSize: 15
            }

            Text {
                visible: dlg.resultText !== ""
                Layout.fillWidth: true
                text: dlg.resultText
                font.pixelSize: 13
                color: dlg.success ? "#12be54" : "#e74c3c"
                wrapMode: Text.WordWrap
            }

            Text {
                visible: dlg.success && screen.calibratingAll
                Layout.fillWidth: true
                text: dlg.isLastStep ? "All sensors calibrated \u2713" : dlg.advanceMessage
                font.pixelSize: 12
                font.italic: true
                color: "#636e72"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                MeasureButton {
                    visible: !dlg.success
                    text: dlg.isLastStep && screen.calibratingAll ? "Finish & Save" : "Lock In"
                    buttonWidth: 170
                    buttonHeight: 44
                    onClicked: dlg.lockIn(userInput.text)
                }

                // Shown once calibration is saved successfully — clear
                // confirmation instead of an ambiguous "Close".
                MeasureButton {
                    visible: dlg.success && !screen.calibratingAll
                    text: "Done ✓"
                    buttonWidth: 120
                    buttonHeight: 44
                    onClicked: { dlg.close() }
                }

                Item { Layout.fillWidth: true }

                MeasureButton {
                    visible: !dlg.success
                    text: "Close"
                    buttonWidth: 90
                    buttonHeight: 44
                    onClicked: { dlg.close(); screen.reload() }
                }
            }
        }
    }

    // ── Sensor modals ─────────────────────────────────────────────────────
    // pH uses its own popup (3-point). Each "Lock In" call sends only the
    // known buffer value to the backend — the backend reads its own raw
    // voltage at that moment and tracks the 3-point session itself.
    Popup {
        id: phDialog
        anchors.centerIn: Overlay.overlay
        width: 500
        modal: true
        closePolicy: Popup.CloseOnEscape
        onClosed: {
            pointAdvanceTimer.stop()
            backend.resetPhCalibration()
            screen.reload()
            if (screen.calibratingAll && complete) screen.calibrateAllNext("ph")
            else screen.calibratingAll = false
        }

        property int step: 0   // 0, 1, 2 = which point we are locking
        property real currentPh: 0
        property string resultText: ""
        property bool success: false
        property bool complete: false   // true only once all 3 points are saved

        readonly property var stepInstructions: [
            "Step 1 of 3 — Dip probe in pH 7 buffer. Enter 7.00 and lock in.",
            "Step 2 of 3 — Rinse probe, then dip in pH 4 buffer. Enter 4.00 and lock in.",
            "Step 3 of 3 — Rinse probe, then dip in pH 10 buffer. Enter 10.00 and lock in."
        ]
        readonly property var stepPlaceholders: ["e.g. 7.00", "e.g. 4.00", "e.g. 10.00"]

        // Poll progress tracking — same 3s cadence as the other sensors.
        property real pollElapsed: 0
        readonly property int pollInterval: 3000

        height: phCol.implicitHeight + 48

        background: Rectangle {
            color: "white"
            border.color: "#12be54"
            border.width: 2
            radius: 6
        }

        Timer {
            id: phPollTimer
            interval: 50
            repeat: true
            running: phDialog.visible
            onTriggered: {
                phDialog.pollElapsed += interval
                if (phDialog.pollElapsed >= phDialog.pollInterval) {
                    phDialog.pollElapsed = 0
                    phDialog.currentPh = backend.currentPh()
                }
            }
        }

        // Auto-advance to the next sensor when calibrating all sensors in
        // sequence, once all 3 pH points are saved.
        Timer {
            id: phAutoAdvanceTimer
            interval: 1200
            onTriggered: if (phDialog.visible) phDialog.close()
        }

        // Small pause between individual pH points (1→2, 2→3), matching
        // the feel of the sensor-to-sensor transition, so locking a point
        // doesn't instantly jump to the next buffer's instructions.
        property bool pointTransitioning: false
        Timer {
            id: pointAdvanceTimer
            interval: 900
            onTriggered: {
                phDialog.step++
                phDialog.pointTransitioning = false
                phDialog.success = false
                phDialog.resultText = ""
            }
        }

        onOpened: {
            backend.resetPhCalibration()
            step = 0
            currentPh = backend.currentPh()
            resultText = ""
            success = false
            complete = false
            pointTransitioning = false
            pollElapsed = 0
            phInput.text = ""
        }

        ColumnLayout {
            id: phCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            Text {
                text: "pH Calibration (3-Point)"
                font.pixelSize: 20
                font.weight: Font.Bold
                color: "#2d3436"
            }

            // Step progress dots
            RowLayout {
                spacing: 8
                Repeater {
                    model: 3
                    Rectangle {
                        width: 10; height: 10; radius: 5
                        color: index < phDialog.step ? "#12be54"
                             : index === phDialog.step ? "#2d3436"
                             : "#dfe6e9"
                    }
                }
                Text {
                    text: "Step " + (phDialog.step + 1) + " of 3"
                    font.pixelSize: 13
                    color: "#636e72"
                    leftPadding: 4
                }
            }

            Text {
                Layout.fillWidth: true
                text: phDialog.stepInstructions[phDialog.step]
                font.pixelSize: 14
                color: "#636e72"
                wrapMode: Text.WordWrap
            }

            // Big, prominent box: what the instrument is currently
            // reporting as pH, polled periodically while this dialog is
            // open.
            Rectangle {
                Layout.fillWidth: true
                height: 48
                color: "#f0faf4"
                border.color: "#12be54"
                border.width: 1
                radius: 4
                Text {
                    anchors.centerIn: parent
                    text: "pH " + phDialog.currentPh.toFixed(2)
                    font.pixelSize: 18
                    font.family: "monospace"
                    color: "#2d3436"
                }
            }

            // Poll progress meter: fills up over pollInterval ms, then
            // resets to 0 the instant a fresh reading comes in.
            Rectangle {
                Layout.fillWidth: true
                height: 6
                radius: 3
                color: "#e8ecef"

                Rectangle {
                    height: parent.height
                    radius: 3
                    color: "#12be54"
                    width: parent.width * Math.min(1, phDialog.pollElapsed / phDialog.pollInterval)
                }
            }

            TextField {
                id: phInput
                Layout.fillWidth: true
                placeholderText: phDialog.stepPlaceholders[phDialog.step]
                inputMethodHints: Qt.ImhFormattedNumbersOnly
                font.pixelSize: 15
            }

            Text {
                visible: phDialog.resultText !== ""
                Layout.fillWidth: true
                text: phDialog.resultText
                font.pixelSize: 13
                color: phDialog.success ? "#12be54" : "#e74c3c"
                wrapMode: Text.WordWrap
            }

            Text {
                visible: phDialog.complete && screen.calibratingAll
                Layout.fillWidth: true
                text: "Saving pH\u2026 moving to ORP"
                font.pixelSize: 12
                font.italic: true
                color: "#636e72"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                MeasureButton {
                    visible: !phDialog.complete && !phDialog.pointTransitioning
                    text: "Lock In Point " + (phDialog.step + 1)
                    buttonWidth: 190
                    buttonHeight: 44
                    onClicked: {
                        var val = parseFloat(phInput.text)
                        if (isNaN(val) || val < 0 || val > 14) {
                            phDialog.resultText = "Enter a valid pH (0–14)"
                            phDialog.success = false
                            return
                        }
                        var res = backend.lockPhPoint(val)
                        if (res.startsWith("ERROR:")) {
                            phDialog.resultText = res
                            phDialog.success = false
                            return
                        }
                        if (res.startsWith("OK:")) {
                            var nextPointNum = phDialog.step + 2
                            phDialog.resultText = "Point " + (phDialog.step + 1) + " locked \u2713 \u2014 moving to point " + nextPointNum + "\u2026"
                            phDialog.success = true
                            phDialog.complete = false
                            phDialog.pointTransitioning = true
                            phInput.text = ""
                            pointAdvanceTimer.restart()
                        } else if (res.startsWith("DONE:")) {
                            phDialog.resultText = "\u2713 Saved! " + res.substring(5)
                            phDialog.success = true
                            phDialog.complete = true
                            screen.reload()
                            if (screen.calibratingAll) {
                                // Leave the "Step 3 of 3" success state visible
                                // while we auto-advance.
                                phAutoAdvanceTimer.restart()
                            }
                            // Non-"Calibrate All" runs stay on this screen with
                            // the "Done ✓" button below.
                        }
                    }
                }

                MeasureButton {
                    visible: !phDialog.complete && !phDialog.pointTransitioning && phDialog.step > 0
                    text: "Restart"
                    buttonWidth: 100
                    buttonHeight: 44
                    onClicked: {
                        pointAdvanceTimer.stop()
                        backend.resetPhCalibration()
                        phDialog.pointTransitioning = false
                        phDialog.step = 0
                        phDialog.resultText = ""
                        phInput.text = ""
                    }
                }

                // Shown once all 3 points are saved — clear confirmation
                // instead of an ambiguous "Close".
                MeasureButton {
                    visible: phDialog.complete && !screen.calibratingAll
                    text: "Done ✓"
                    buttonWidth: 120
                    buttonHeight: 44
                    onClicked: { phDialog.close() }
                }

                Item { Layout.fillWidth: true }

                MeasureButton {
                    visible: !phDialog.complete && !phDialog.pointTransitioning
                    text: "Close"
                    buttonWidth: 90
                    buttonHeight: 44
                    onClicked: { pointAdvanceTimer.stop(); phDialog.close() }
                }
            }
        }
    }

    CalibDialog {
        id: orpDialog
        sensorName: "ORP Calibration"
        instructions: "Dip probe in reference ORP solution. Enter the known value in mV and lock in."
        currentUnitLabel: "mV"
        inputPlaceholder: "e.g. 225"
        advanceMessage: "Saving ORP\u2026 moving to TDS"
        onPollRequested: currentValue = backend.currentOrp()
        onOpened: {
            currentValue = backend.currentOrp()
            resultText = ""
            success = false
            pollElapsed = 0
        }
        onLockIn: function(input) {
            var mv = parseFloat(input)
            if (isNaN(mv)) { resultText = "Enter a valid mV value"; success = false; return }
            var res = backend.calibrateOrp(mv)
            resultText = res.startsWith("ERROR:") ? res : "✓ Saved! " + res
            success = !res.startsWith("ERROR:")
        }
        onClosed: { screen.reload(); if (screen.calibratingAll && success) screen.calibrateAllNext("orp"); else screen.calibratingAll = false }
    }

    CalibDialog {
        id: tempDialog
        sensorName: "Temperature Calibration"
        instructions: "Place probe next to a reference thermometer. Enter its reading and lock in."
        currentUnitLabel: "°C"
        inputPlaceholder: "e.g. 21.5"
        advanceMessage: "Saving temperature\u2026 moving to pH"
        onPollRequested: currentValue = backend.currentTemperature()
        onOpened: {
            currentValue = backend.currentTemperature()
            resultText = ""
            success = false
            pollElapsed = 0
        }
        onLockIn: function(input) {
            var known = parseFloat(input)
            if (isNaN(known)) { resultText = "Enter a valid temperature"; success = false; return }
            var offset = backend.calibrateTemperature(known)
            if (offset <= -999) { resultText = "ERROR: Could not save"; success = false }
            else { resultText = "✓ Saved! offset_c = " + (offset >= 0 ? "+" : "") + offset.toFixed(3); success = true }
        }
        onClosed: { screen.reload(); if (screen.calibratingAll && success) screen.calibrateAllNext("temp"); else screen.calibratingAll = false }
    }

    CalibDialog {
        id: tdsDialog
        sensorName: "TDS Calibration"
        instructions: "Dip probe in a known TDS solution. Enter the value in ppm and lock in."
        currentUnitLabel: "ppm"
        inputPlaceholder: "e.g. 500"
        isLastStep: true
        onPollRequested: currentValue = backend.currentTds()
        onOpened: {
            currentValue = backend.currentTds()
            resultText = ""
            success = false
            pollElapsed = 0
        }
        onLockIn: function(input) {
            var ppm = parseFloat(input)
            if (isNaN(ppm) || ppm <= 0) { resultText = "Enter a valid ppm (> 0)"; success = false; return }
            var res = backend.calibrateTds(ppm)
            resultText = res.startsWith("ERROR:") ? res : "✓ Saved! " + res
            success = !res.startsWith("ERROR:")
        }
        onClosed: { screen.reload(); if (screen.calibratingAll && success) screen.calibrateAllNext("tds"); else screen.calibratingAll = false }
    }

    // ════════════════════════════════════════════════════════════════════
    // TDS CONVERSION FACTOR — REMOVABLE BLOCK
    // ────────────────────────────────────────────────────────────────────
    // This adjusts settings["tds"]["conversion_factor"] in calibration.json
    // — the electrical-conductivity-to-ppm factor, which is a property of
    // the WATER's ion composition (NaCl/KCl/442 standards), not the probe.
    // It's separate from the guided sensor calibrations above because it
    // isn't derived from a live reading — the user enters a known value.
    //
    // If the client decides they don't want per-region/per-water-source
    // TDS calibration after all, delete:
    //   1. This entire Popup (tdsFactorDialog), down to its closing brace
    //   2. The "TDS Conversion Factor" MenuItem + MenuSeparator below
    // Matching backend pieces to remove: main.py's getTdsConversionFactor
    // / setTdsConversionFactor slots, and sensors.py's conversion_factor
    // field in default_settings/sensor_settings/voltage_to_tds (see the
    // NOTE comments there).
    // ════════════════════════════════════════════════════════════════════
    Popup {
        id: tdsFactorDialog
        anchors.centerIn: Overlay.overlay
        width: 460
        modal: true
        closePolicy: Popup.CloseOnEscape

        property real factorValue: 0.5
        property string resultText: ""
        property bool success: false

        height: tdsFactorCol.implicitHeight + 48

        background: Rectangle {
            color: "white"
            border.color: "#12be54"
            border.width: 2
            radius: 6
        }

        onOpened: {
            factorValue = backend.getTdsConversionFactor()
            factorInput.text = factorValue.toFixed(3)
            resultText = ""
            success = false
        }

        ColumnLayout {
            id: tdsFactorCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            Text {
                text: "TDS Conversion Factor"
                font.pixelSize: 20
                font.weight: Font.Bold
                color: "#2d3436"
            }

            Text {
                Layout.fillWidth: true
                text: "Converts the probe's conductivity reading into ppm. This depends on the water's ion makeup, not the probe — adjust it if you've checked this water source against a lab TDS reading."
                font.pixelSize: 13
                color: "#636e72"
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                MeasureButton {
                    text: "NaCl (0.50)"
                    buttonWidth: 130
                    buttonHeight: 40
                    onClicked: factorInput.text = "0.50"
                }
                MeasureButton {
                    text: "KCl (0.64)"
                    buttonWidth: 120
                    buttonHeight: 40
                    onClicked: factorInput.text = "0.64"
                }
                MeasureButton {
                    text: "442 (0.70)"
                    buttonWidth: 120
                    buttonHeight: 40
                    onClicked: factorInput.text = "0.70"
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Text {
                    text: "Value:"
                    font.pixelSize: 14
                    color: "#2d3436"
                }
                TextField {
                    id: factorInput
                    Layout.fillWidth: true
                    inputMethodHints: Qt.ImhFormattedNumbersOnly
                    font.pixelSize: 15
                }
            }

            Text {
                visible: tdsFactorDialog.resultText !== ""
                Layout.fillWidth: true
                text: tdsFactorDialog.resultText
                font.pixelSize: 13
                color: tdsFactorDialog.success ? "#12be54" : "#e74c3c"
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                MeasureButton {
                    visible: !tdsFactorDialog.success
                    text: "Save"
                    buttonWidth: 110
                    buttonHeight: 44
                    onClicked: {
                        var val = parseFloat(factorInput.text)
                        if (isNaN(val) || val <= 0 || val > 2.0) {
                            tdsFactorDialog.resultText = "Enter a value between 0 and 2.0"
                            tdsFactorDialog.success = false
                            return
                        }
                        var err = backend.setTdsConversionFactor(val)
                        if (err === "") {
                            tdsFactorDialog.resultText = "\u2713 Saved! conversion_factor = " + val.toFixed(3)
                            tdsFactorDialog.success = true
                        } else {
                            tdsFactorDialog.resultText = err
                            tdsFactorDialog.success = false
                        }
                    }
                }

                MeasureButton {
                    visible: tdsFactorDialog.success
                    text: "Done \u2713"
                    buttonWidth: 110
                    buttonHeight: 44
                    onClicked: { tdsFactorDialog.close() }
                }

                Item { Layout.fillWidth: true }

                MeasureButton {
                    visible: !tdsFactorDialog.success
                    text: "Close"
                    buttonWidth: 90
                    buttonHeight: 44
                    onClicked: { tdsFactorDialog.close() }
                }
            }
        }
    }
    // ════════════════════════════════════════════════════════════════════
    // END REMOVABLE BLOCK
    // ════════════════════════════════════════════════════════════════════

    // ── Single sensor picker menu ─────────────────────────────────────────
    // Picking a sensor doesn't open its dialog directly — it first opens
    // the session info popup (name/settlement/location), which then opens
    // the right dialog once the operator confirms. See pendingAction below.
    Menu {
        id: sensorMenu
        MenuItem { text: "Temperature"; onTriggered: screen.beginSession("temp") }
        MenuItem { text: "pH";          onTriggered: screen.beginSession("ph") }
        MenuItem { text: "ORP";         onTriggered: screen.beginSession("orp") }
        MenuItem { text: "TDS";         onTriggered: screen.beginSession("tds") }
        MenuSeparator {}
        // Removable — see the TDS CONVERSION FACTOR block above. Not a
        // sensor calibration, so it skips the session info popup entirely.
        MenuItem { text: "TDS Conversion Factor"; onTriggered: tdsFactorDialog.open() }
    }

    // ── Calibration log session ─────────────────────────────────────────
    // Which dialog to open once the operator confirms their session info:
    // "all", "temp", "ph", "orp", or "tds".
    property string pendingAction: ""

    function beginSession(action) {
        pendingAction = action
        sessionInfoDialog.open()
    }

    // ── Calibrate All — sequential wizard ────────────────────────────────
    // Runs temp → pH → ORP → TDS in order, opening each dialog in sequence.
    // Each dialog calls calibrateAllNext() on close when in "all" mode.
    property bool calibratingAll: false

    function startCalibrateAll() {
        calibratingAll = true
        tempDialog.open()
    }

    function calibrateAllNext(justFinished) {
        if (!calibratingAll) return
        if (justFinished === "temp") { phDialog.open(); return }
        if (justFinished === "ph")   { orpDialog.open(); return }
        if (justFinished === "orp")  { tdsDialog.open(); return }
        // TDS was last — done
        calibratingAll = false
    }

    // ── Session info popup ───────────────────────────────────────────────
    // Collects operator name, settlement, and location once per calibration
    // run (whether a single sensor or "Calibrate All") so every log entry
    // written during that run can be attributed correctly.
    Popup {
        id: sessionInfoDialog
        anchors.centerIn: Overlay.overlay
        width: 460
        modal: true
        closePolicy: Popup.CloseOnEscape

        property string errorText: ""

        height: sessionCol.implicitHeight + 48

        background: Rectangle {
            color: "white"
            border.color: "#12be54"
            border.width: 2
            radius: 6
        }

        onOpened: {
            errorText = ""
        }

        ColumnLayout {
            id: sessionCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 12

            Text {
                text: "Before You Calibrate"
                font.pixelSize: 20
                font.weight: Font.Bold
                color: "#2d3436"
            }

            Text {
                Layout.fillWidth: true
                text: "This gets recorded in the calibration log alongside the results."
                font.pixelSize: 13
                color: "#636e72"
                wrapMode: Text.WordWrap
            }

            Text { text: "Name"; font.pixelSize: 13; color: "#2d3436" }
            TextField {
                id: operatorField
                Layout.fillWidth: true
                placeholderText: "e.g. Jane Doe"
                font.pixelSize: 15
            }

            Text { text: "Settlement"; font.pixelSize: 13; color: "#2d3436" }
            TextField {
                id: settlementField
                Layout.fillWidth: true
                placeholderText: "e.g. Kanungu Village"
                font.pixelSize: 15
            }

            Text { text: "Location"; font.pixelSize: 13; color: "#2d3436" }
            TextField {
                id: locationField
                Layout.fillWidth: true
                placeholderText: "e.g. River bank, site A"
                font.pixelSize: 15
            }

            Text {
                visible: sessionInfoDialog.errorText !== ""
                Layout.fillWidth: true
                text: sessionInfoDialog.errorText
                font.pixelSize: 13
                color: "#e74c3c"
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                MeasureButton {
                    text: "Continue"
                    buttonWidth: 140
                    buttonHeight: 44
                    onClicked: {
                        if (operatorField.text.trim() === "" ||
                            settlementField.text.trim() === "" ||
                            locationField.text.trim() === "") {
                            sessionInfoDialog.errorText = "Fill in all three fields to continue."
                            return
                        }
                        backend.startCalibrationSession(
                            operatorField.text.trim(),
                            settlementField.text.trim(),
                            locationField.text.trim()
                        )
                        sessionInfoDialog.close()
                        operatorField.text = ""
                        settlementField.text = ""
                        locationField.text = ""

                        if (screen.pendingAction === "all")  { screen.startCalibrateAll(); return }
                        if (screen.pendingAction === "temp") { tempDialog.open(); return }
                        if (screen.pendingAction === "ph")   { phDialog.open(); return }
                        if (screen.pendingAction === "orp")  { orpDialog.open(); return }
                        if (screen.pendingAction === "tds")  { tdsDialog.open(); return }
                    }
                }

                Item { Layout.fillWidth: true }

                MeasureButton {
                    text: "Cancel"
                    buttonWidth: 100
                    buttonHeight: 44
                    onClicked: sessionInfoDialog.close()
                }
            }
        }
    }

    // ── Page layout ───────────────────────────────────────────────────────
    ColumnLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 24
        anchors.topMargin: 20
        spacing: 16

        // Header row
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: "Calibrate Probes"
                font.pixelSize: 22
                font.weight: Font.Bold
                color: "#2d3436"
                Layout.fillWidth: true
            }

            MeasureButton {
                id: calibrateAllBtn
                text: "Calibrate All"
                buttonWidth: 160
                buttonHeight: 48
                onClicked: screen.beginSession("all")
            }

            MeasureButton {
                id: calibrateOneBtn
                text: "Calibrate One ▾"
                buttonWidth: 170
                buttonHeight: 48
                onClicked: sensorMenu.popup(calibrateOneBtn, 0, calibrateOneBtn.height + 4)
            }

            MeasureButton {
                id: calibrationLogsBtn
                text: "Calibration Logs"
                buttonWidth: 170
                buttonHeight: 48
                onClicked: stackView.push(calibrationLogsScreen)
            }
        }

        // Calibrate All progress banner
        Rectangle {
            visible: screen.calibratingAll
            Layout.fillWidth: true
            height: 40
            color: "#f0faf4"
            border.color: "#12be54"
            border.width: 1
            radius: 4

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Text {
                    text: "Calibrating all sensors:"
                    font.pixelSize: 13
                    color: "#2d3436"
                    font.weight: Font.DemiBold
                }

                Repeater {
                    model: ["Temp", "pH", "ORP", "TDS"]
                    RowLayout {
                        spacing: 4
                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: "#12be54"
                            opacity: 1.0
                        }
                        Text {
                            text: modelData
                            font.pixelSize: 13
                            color: "#2d3436"
                        }
                        Text {
                            visible: index < 3
                            text: "→"
                            font.pixelSize: 13
                            color: "#636e72"
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: "Close any dialog to cancel"
                    font.pixelSize: 12
                    color: "#636e72"
                }
            }
        }

        // JSON dropdown
        Rectangle {
            id: jsonHeader
            Layout.fillWidth: true
            height: 52
            color: jsonHeaderArea.pressed ? "#e8fbe8" : "white"
            border.color: "#dfe6e9"
            border.width: 1
            radius: 2

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                Text {
                    text: jsonExpanded ? "\u2212" : "+"
                    color: "#12be54"
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    Layout.preferredWidth: 24
                    horizontalAlignment: Text.AlignHCenter
                }
                Text {
                    Layout.fillWidth: true
                    text: "Calibration Data (JSON)"
                    color: "#2d3436"
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }
                Text {
                    text: jsonExpanded ? "\u25B2" : "\u25BC"
                    color: "#636e72"
                    font.pixelSize: 12
                }
            }

            MouseArea {
                id: jsonHeaderArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    jsonExpanded = !jsonExpanded
                    if (jsonExpanded) screen.reload()
                }
            }
        }

        // JSON body
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: jsonExpanded ? 320 : 0
            visible: jsonExpanded
            color: "white"
            border.color: editMode ? "#12be54" : "#dfe6e9"
            border.width: editMode ? 2 : 1
            radius: 2
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                // Edit controls
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: screen.status.path
                        color: "#636e72"
                        font.pixelSize: 12
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }

                    MeasureButton {
                        visible: !editMode
                        text: "Refresh"
                        buttonWidth: 100
                        buttonHeight: 34
                        onClicked: screen.reload()
                    }
                    MeasureButton {
                        visible: !editMode
                        text: "Edit"
                        buttonWidth: 72
                        buttonHeight: 34
                        onClicked: { jsonEditor.text = status.json; editError = ""; editMode = true }
                    }
                    MeasureButton {
                        visible: editMode
                        text: "Save"
                        buttonWidth: 72
                        buttonHeight: 34
                        onClicked: {
                            var err = backend.setCalibration(jsonEditor.text)
                            if (err === "") { editMode = false; editError = ""; screen.reload() }
                            else { editError = err }
                        }
                    }
                    MeasureButton {
                        visible: editMode
                        text: "Cancel"
                        buttonWidth: 84
                        buttonHeight: 34
                        onClicked: { editMode = false; editError = ""; jsonEditor.text = status.json }
                    }
                }

                Text {
                    visible: editError !== ""
                    Layout.fillWidth: true
                    text: editError
                    color: "#e74c3c"
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                }

                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Text {
                        visible: !editMode
                        width: parent.width
                        text: screen.status.json
                        color: "#2d3436"
                        font.family: "monospace"
                        font.pixelSize: 14
                        wrapMode: Text.WrapAnywhere
                    }
                    TextArea {
                        id: jsonEditor
                        visible: editMode
                        width: parent.width
                        text: screen.status.json
                        color: "#2d3436"
                        font.family: "monospace"
                        font.pixelSize: 14
                        wrapMode: TextArea.WrapAnywhere
                        background: null
                        selectByMouse: true
                    }
                }
            }
        }
    }
}
