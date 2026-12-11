/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Stopwatch and lap splits view for Light Calendar.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

Item {
    id: stopwatchView

    required property var root
    required property real elapsedMs

    signal backRequested()

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents3.Label {
            Layout.alignment: Qt.AlignHCenter
            textFormat: Text.PlainText
            text: ThemeUtils.formatStopwatchMs(stopwatchView.elapsedMs)
            font.family: "monospace"
            font.pixelSize: 32
            font.bold: true
            color: stopwatchView.root.textCol
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing

            ActionButton {
                variant: "primary"
                theme: stopwatchView.root
                iconSource: stopwatchView.root.stopwatchRunning ? "media-playback-pause" : "media-playback-start"
                text: stopwatchView.root.stopwatchRunning
                    ? i18n("Pause")
                    : (stopwatchView.root.stopwatchAccumulatedMs > 0 ? i18n("Resume") : i18n("Start"))
                onClicked: {
                    if (stopwatchView.root.stopwatchRunning) {
                        stopwatchView.root.stopwatchAccumulatedMs = stopwatchView.root.stopwatchAccumulatedMs + (Date.now() - stopwatchView.root.stopwatchStartEpochMs);
                        stopwatchView.root.stopwatchStartEpochMs = 0;
                        stopwatchView.root.stopwatchRunning = false;
                    } else {
                        stopwatchView.root.stopwatchStartEpochMs = Date.now();
                        stopwatchView.root.stopwatchRunning = true;
                    }
                }
            }

            ActionButton {
                variant: "secondary"
                theme: stopwatchView.root
                text: i18n("Lap")
                enabled: stopwatchView.root.stopwatchRunning
                onClicked: {
                    var totalMs = stopwatchView.elapsedMs;
                    var prevTotal = stopwatchView.root.stopwatchLaps.length > 0
                        ? stopwatchView.root.stopwatchLaps[0].totalMs : 0;
                    var lapMs = totalMs - prevTotal;
                    stopwatchView.root.stopwatchLaps = [{ num: stopwatchView.root.stopwatchLaps.length + 1, lapMs: lapMs, totalMs: totalMs }]
                        .concat(stopwatchView.root.stopwatchLaps);
                }
            }

            ActionButton {
                variant: "subtle"
                theme: stopwatchView.root
                text: i18n("Reset")
                enabled: !stopwatchView.root.stopwatchRunning && stopwatchView.root.stopwatchAccumulatedMs > 0
                onClicked: {
                    stopwatchView.root.stopwatchRunning = false;
                    stopwatchView.root.stopwatchStartEpochMs = 0;
                    stopwatchView.root.stopwatchAccumulatedMs = 0;
                    stopwatchView.root.stopwatchLaps = [];
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.rgba(stopwatchView.root.textCol.r, stopwatchView.root.textCol.g, stopwatchView.root.textCol.b, 0.25)
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            PlasmaComponents3.Label {
                anchors.centerIn: parent
                visible: stopwatchView.root.stopwatchLaps.length === 0
                textFormat: Text.PlainText
                text: i18n("Select Lap while running to record splits")
                font.pixelSize: 12
                color: stopwatchView.root.subTextCol
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                width: parent.width - 16
            }

            ListView {
                anchors.fill: parent
                model: stopwatchView.root.stopwatchLaps
                spacing: 2
                clip: true

                delegate: Item {
                    required property var modelData
                    width: ListView.view.width
                    height: 30

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8

                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: i18n("Lap %1", modelData.num)
                            font.family: stopwatchView.root.fontFamily
                            font.pixelSize: 12
                            color: stopwatchView.root.subTextCol
                            Layout.preferredWidth: 56
                        }
                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: "+" + ThemeUtils.formatStopwatchMs(modelData.lapMs)
                            font.family: "monospace"
                            font.pixelSize: 12
                            color: stopwatchView.root.accentCol
                            Layout.fillWidth: true
                        }
                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: ThemeUtils.formatStopwatchMs(modelData.totalMs)
                            font.family: "monospace"
                            font.pixelSize: 12
                            color: stopwatchView.root.textCol
                        }
                    }
                }
            }
        }

        ActionButton {
            variant: "subtle"
            theme: stopwatchView.root
            iconSource: "go-previous"
            text: i18n("Back")
            Accessible.name: i18n("Back to Clock Tools")
            onClicked: stopwatchView.backRequested()
        }
    }
}
