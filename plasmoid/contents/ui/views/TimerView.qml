/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Countdown Timer view for Light Calendar.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

Item {
    id: timerView

    required property var root
    property color dangerCol: "#c62828"

    signal backRequested()

    function generateTimerId(): string {
        var chars = "0123456789abcdef";
        var hex = "";
        for (var i = 0; i < 16; i++) {
            hex += chars.charAt(Math.floor(Math.random() * 16));
        }
        return hex;
    }

    component DurationBox: RowLayout {
        id: dbox
        property string unitText: "m"
        property int maxVal: 59
        property int value: 0
        property string accessibleTitle: i18n("Duration")
        property bool _syncingFromInput: false

        spacing: 4
        Layout.fillWidth: true

        function stepBy(delta) {
            var range = dbox.maxVal + 1;
            dbox.value = (dbox.value + delta + range) % range;
            numInput.text = String(dbox.value);
        }

        QQC2.TextField {
            id: numInput
            Layout.fillWidth: true
            Layout.minimumWidth: 42
            implicitHeight: 44
            text: String(dbox.value)
            horizontalAlignment: Text.AlignHCenter
            font.family: "monospace"
            font.pixelSize: 16
            font.bold: true
            selectByMouse: true
            inputMethodHints: Qt.ImhDigitsOnly
            validator: IntValidator { bottom: 0; top: dbox.maxVal }
            Accessible.name: dbox.accessibleTitle
            onTextEdited: {
                dbox._syncingFromInput = true;
                var parsed = parseInt(text, 10);
                if (!isNaN(parsed)) {
                    dbox.value = Math.min(dbox.maxVal, Math.max(0, parsed));
                } else if (text === "") {
                    dbox.value = 0;
                }
                dbox._syncingFromInput = false;
            }
            onActiveFocusChanged: {
                if (activeFocus) {
                    selectAll();
                } else {
                    text = String(dbox.value);
                }
            }
            onEditingFinished: text = String(dbox.value)
            Keys.onUpPressed: function(event) { event.accepted = true; dbox.stepBy(1); }
            Keys.onDownPressed: function(event) { event.accepted = true; dbox.stepBy(-1); }

            WheelHandler {
                onWheel: function(event) {
                    dbox.stepBy(event.angleDelta.y > 0 ? 1 : -1);
                }
            }
        }

        PlasmaComponents3.Label {
            textFormat: Text.PlainText
            text: dbox.unitText
            font.family: timerView.root.fontFamily
            font.pixelSize: 13
            font.bold: true
            color: timerView.root.subTextCol
        }

        Connections {
            target: dbox
            function onValueChanged() {
                if (!dbox._syncingFromInput) {
                    numInput.text = String(dbox.value);
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            QQC2.TextField {
                id: timerLabel
                Layout.fillWidth: true
                placeholderText: i18n("Timer label (optional)")
                font.family: timerView.root.fontFamily
                Accessible.name: i18n("Timer label")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                DurationBox {
                    id: timerHours
                    unitText: i18n("h")
                    maxVal: 99
                    value: 0
                    accessibleTitle: i18n("Timer hours")
                }
                DurationBox {
                    id: timerMins
                    unitText: i18n("m")
                    maxVal: 59
                    value: 5
                    accessibleTitle: i18n("Timer minutes")
                }
                DurationBox {
                    id: timerSecs
                    unitText: i18n("s")
                    maxVal: 59
                    value: 0
                    accessibleTitle: i18n("Timer seconds")
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: [
                        { label: "1m", h: 0, m: 1, s: 0 },
                        { label: "5m", h: 0, m: 5, s: 0 },
                        { label: "10m", h: 0, m: 10, s: 0 },
                        { label: "15m", h: 0, m: 15, s: 0 },
                        { label: "30m", h: 0, m: 30, s: 0 },
                        { label: "1h", h: 1, m: 0, s: 0 }
                    ]
                    delegate: ThemedButtonBase {
                        id: presetChip
                        required property var modelData
                        theme: timerView.root
                        implicitWidth: Math.max(44, presetLbl.implicitWidth + 14)
                        implicitHeight: 34
                        Accessible.name: i18n("Set timer to %1", modelData.label)
                        bgColor: Qt.rgba(timerView.root.textCol.r, timerView.root.textCol.g, timerView.root.textCol.b, presetChip.down ? 0.22 : (presetChip.hovered ? 0.14 : 0.08))
                        borderColor: presetChip.activeFocus ? timerView.root.accentCol : Qt.rgba(timerView.root.textCol.r, timerView.root.textCol.g, timerView.root.textCol.b, 0.30)
                        onClicked: {
                            timerHours.value = modelData.h;
                            timerMins.value = modelData.m;
                            timerSecs.value = modelData.s;
                        }

                        contentItem: PlasmaComponents3.Label {
                            id: presetLbl
                            textFormat: Text.PlainText
                            text: presetChip.modelData.label
                            font.family: timerView.root.fontFamily
                            font.pixelSize: 12
                            color: timerView.root.textCol
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            ActionButton {
                Layout.alignment: Qt.AlignRight
                variant: "primary"
                theme: timerView.root
                iconSource: "media-playback-start"
                text: i18n("Start Timer")
                enabled: timerHours.value > 0 || timerMins.value > 0 || timerSecs.value > 0
                onClicked: {
                    var totalMs = (timerHours.value * 3600 + timerMins.value * 60 + timerSecs.value) * 1000;
                    var label = timerLabel.text.trim() || i18n("Timer #%1", timerView.root.activeTimers.length + 1);
                    var newTimer = {
                        id: timerView.generateTimerId(),
                        label: label,
                        total_ms: totalMs,
                        end_epoch_ms: Date.now() + totalMs,
                        remaining_ms: totalMs,
                        status: "running"
                    };
                    var updated = timerView.root.activeTimers.slice();
                    updated.push(newTimer);
                    timerView.root.updateTimers(updated);
                    timerLabel.text = "";
                    timerHours.value = 0;
                    timerMins.value = 5;
                    timerSecs.value = 0;
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.rgba(timerView.root.textCol.r, timerView.root.textCol.g, timerView.root.textCol.b, 0.25)
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            PlasmaComponents3.Label {
                anchors.centerIn: parent
                visible: timerView.root.activeTimers.length === 0
                textFormat: Text.PlainText
                text: i18n("No active timers")
                font.pixelSize: 12
                color: timerView.root.subTextCol
            }

            ListView {
                anchors.fill: parent
                model: timerView.root.activeTimers
                spacing: Kirigami.Units.smallSpacing
                clip: true

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    implicitHeight: timerCardCol.implicitHeight + 2 * Kirigami.Units.smallSpacing
                    radius: 8
                    color: modelData.status === "running"
                        ? Qt.rgba(timerView.root.accentCol.r, timerView.root.accentCol.g, timerView.root.accentCol.b, 0.14)
                        : Qt.rgba(timerView.root.textCol.r, timerView.root.textCol.g, timerView.root.textCol.b, 0.07)
                    border.color: modelData.status === "running"
                        ? Qt.rgba(timerView.root.accentCol.r, timerView.root.accentCol.g, timerView.root.accentCol.b, 0.68)
                        : Qt.rgba(timerView.root.textCol.r, timerView.root.textCol.g, timerView.root.textCol.b, 0.36)
                    border.width: 1

                    property real remainingMs: {
                        var _tick = timerView.root.clockTick;
                        return modelData.status === "running"
                            ? Math.max(0, modelData.end_epoch_ms - Date.now())
                            : (modelData.remaining_ms || 0);
                    }

                    ColumnLayout {
                        id: timerCardCol
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: Kirigami.Units.smallSpacing
                        }
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true

                            PlasmaComponents3.Label {
                                textFormat: Text.PlainText
                                text: modelData.label
                                font.family: timerView.root.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                color: timerView.root.textCol
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            IconButton {
                                icon.name: modelData.status === "running"
                                    ? "media-playback-pause" : "media-playback-start"
                                tooltipText: modelData.status === "running" ? i18n("Pause") : i18n("Resume")
                                Accessible.name: modelData.status === "running"
                                    ? i18n("Pause timer %1", modelData.label)
                                    : i18n("Resume timer %1", modelData.label)
                                onClicked: timerView.root.toggleTimerPause(modelData.id, false)
                            }

                            IconButton {
                                icon.name: "edit-delete"
                                tooltipText: i18n("Remove timer")
                                Accessible.name: i18n("Remove timer %1", modelData.label)
                                onClicked: timerView.root.removeTimer(modelData.id)
                            }
                        }

                        RowLayout {
                            PlasmaComponents3.Label {
                                textFormat: Text.PlainText
                                text: ThemeUtils.formatCountdownMs(remainingMs, false)
                                font.family: "monospace"
                                font.pixelSize: 18
                                font.bold: true
                                color: (modelData.status === "running" && remainingMs <= 10000)
                                    ? timerView.dangerCol
                                    : (modelData.status === "paused" ? timerView.root.subTextCol : timerView.root.accentCol)
                            }
                            PlasmaComponents3.Label {
                                visible: modelData.status === "paused"
                                textFormat: Text.PlainText
                                text: i18n("Paused")
                                font.pixelSize: 12
                                color: timerView.root.subTextCol
                            }
                        }
                    }
                }
            }
        }

        ActionButton {
            variant: "subtle"
            theme: timerView.root
            iconSource: "go-previous"
            text: i18n("Back")
            Accessible.name: i18n("Back to Clock Tools")
            onClicked: timerView.backRequested()
        }
    }
}
