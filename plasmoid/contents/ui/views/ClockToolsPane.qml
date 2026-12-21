/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Clock Tools module for Light Calendar.
 *  Encapsulates the launcher hub, Timer, Pomodoro, Alarm, and Stopwatch views.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

Item {
    id: clockPane

    required property var root
    property real cornerRadius: 8
    readonly property bool hasOpenDialog: alarmForm.hasOpenDialog

    signal modeRequested(string mode)

    readonly property color dangerCol: ThemeUtils.dangerColor(Boolean(clockPane.root.useCustom), clockPane.root.bgCol, Kirigami.Theme.negativeTextColor)
    readonly property color safeAccentText: ThemeUtils.accentText(clockPane.root.accentCol, clockPane.root.bgCol)

    Connections {
        target: clockPane.root
        function onLeftPaneModeChanged() {
            if (clockPane.root.leftPaneMode === "alarm") {
                alarmForm.prepareForNew(clockPane.root.selectedDate);
            }
        }
    }

    Timer {
        id: stopwatchDisplayTimer
        interval: 50
        repeat: true
        running: clockPane.root.expanded
                 && clockPane.root.leftPaneMode === "stopwatch"
                 && clockPane.root.stopwatchRunning
        onTriggered: stopwatchDisplayNonce++
    }
    property int stopwatchDisplayNonce: 0

    function getStopwatchElapsedMs(): real {
        stopwatchDisplayNonce;
        return Math.max(0, clockPane.root.stopwatchRunning
            ? (clockPane.root.stopwatchAccumulatedMs + (Date.now() - clockPane.root.stopwatchStartEpochMs))
            : clockPane.root.stopwatchAccumulatedMs);
    }

    component HubTileButton: ThemedButtonBase {
        id: tile
        property string iconName: ""
        property string titleText: ""
        property string subtitleText: ""
        property bool highlightedTile: false

        theme: clockPane.root
        cornerRadius: Math.min(8, clockPane.cornerRadius || 8)
        padding: 12
        Accessible.name: subtitleText !== "" ? (titleText + " (" + subtitleText + ")") : titleText
        bgColor: tile.down
            ? Qt.rgba(clockPane.root.accentCol.r, clockPane.root.accentCol.g, clockPane.root.accentCol.b, 0.26)
            : (tile.hovered || tile.highlightedTile
                ? Qt.rgba(clockPane.root.accentCol.r, clockPane.root.accentCol.g, clockPane.root.accentCol.b, 0.16)
                : Qt.rgba(clockPane.root.textCol.r, clockPane.root.textCol.g, clockPane.root.textCol.b, 0.08))
        borderColor: tile.activeFocus
            ? clockPane.root.accentCol
            : (tile.highlightedTile
                ? Qt.rgba(clockPane.root.accentCol.r, clockPane.root.accentCol.g, clockPane.root.accentCol.b, 0.72)
                : Qt.rgba(clockPane.root.textCol.r, clockPane.root.textCol.g, clockPane.root.textCol.b, 0.38))

        contentItem: ColumnLayout {
            spacing: 4

            Kirigami.Icon {
                source: tile.iconName
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                Layout.alignment: Qt.AlignLeft
                color: clockPane.root.accentCol
            }

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: tile.titleText
                font.family: clockPane.root.fontFamily
                font.pixelSize: 14
                font.bold: true
                color: clockPane.root.textCol
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                visible: tile.subtitleText !== ""
                text: tile.subtitleText
                font.family: clockPane.root.fontFamily
                font.pixelSize: 12
                color: tile.highlightedTile ? clockPane.safeAccentText : clockPane.root.subTextCol
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    function getPomodoroRemainingMs(): real {
        var _t = clockPane.root.clockTick;
        if (clockPane.root.pomodoroStatus === "running" && clockPane.root.pomodoroEndEpochMs > 0) {
            return Math.max(0, clockPane.root.pomodoroEndEpochMs - Date.now());
        }
        return Math.max(0, clockPane.root.pomodoroRemainingMs);
    }

    StackLayout {
        anchors.fill: parent
        currentIndex: {
            if (clockPane.root.leftPaneMode === "clock_hub") return 0;
            if (clockPane.root.leftPaneMode === "timer")     return 1;
            if (clockPane.root.leftPaneMode === "pomodoro")  return 2;
            if (clockPane.root.leftPaneMode === "alarm")     return 3;
            if (clockPane.root.leftPaneMode === "stopwatch") return 4;
            return 0;
        }

        // 0. Clock Tools Launcher Hub
        Item {
            ColumnLayout {
                id: hubCol
                anchors.fill: parent
                spacing: Kirigami.Units.smallSpacing

                readonly property int runningTimerCount: clockPane.root.activeTimers.filter(function(t) { return t.status === "running"; }).length

                GridLayout {
                    id: hubGrid
                    objectName: "clockHubGrid"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 2
                    uniformCellWidths: true
                    uniformCellHeights: true
                    rowSpacing: Kirigami.Units.smallSpacing
                    columnSpacing: Kirigami.Units.smallSpacing

                    HubTileButton {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        Layout.minimumHeight: 84
                        iconName: "chronometer"
                        titleText: i18n("Timer")
                        highlightedTile: hubCol.runningTimerCount > 0
                        subtitleText: hubCol.runningTimerCount > 0
                            ? i18n("%1 active running", hubCol.runningTimerCount)
                            : i18n("Custom countdowns")
                        onClicked: clockPane.modeRequested("timer")
                    }

                    HubTileButton {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        Layout.minimumHeight: 84
                        iconName: "view-calendar-time-spent"
                        titleText: i18n("Pomodoro")
                        highlightedTile: clockPane.root.pomodoroStatus === "running"
                        subtitleText: {
                            if (clockPane.root.pomodoroStatus === "idle") {
                                return i18n("%1m / %2m focus", clockPane.root.pomodoroFocusMin, clockPane.root.pomodoroShortBreakMin);
                            }
                            var phaseName = clockPane.root.pomodoroPhase === "focus"
                                ? i18n("Focus")
                                : i18n("Break");
                            return phaseName + " " + ThemeUtils.formatCountdownMs(clockPane.getPomodoroRemainingMs(), true);
                        }
                        onClicked: clockPane.modeRequested("pomodoro")
                    }

                    HubTileButton {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        Layout.minimumHeight: 84
                        iconName: "notifications"
                        titleText: i18n("Alarm")
                        subtitleText: i18n("Schedule alarm")
                        onClicked: clockPane.modeRequested("alarm")
                    }

                    HubTileButton {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        Layout.minimumHeight: 84
                        iconName: "chronometer-start"
                        titleText: i18n("Stopwatch")
                        highlightedTile: clockPane.root.stopwatchRunning
                        subtitleText: clockPane.root.stopwatchRunning
                            ? i18n("Running")
                            : i18n("Track laps")
                        onClicked: clockPane.modeRequested("stopwatch")
                    }
                }

                ActionButton {
                    variant: "subtle"
                    theme: clockPane.root
                    iconSource: "go-previous"
                    text: i18n("Back to Events")
                    Accessible.name: text
                    onClicked: clockPane.modeRequested("events")
                }
            }
        }

        // 1. Timer View
        TimerView {
            root: clockPane.root
            dangerCol: clockPane.dangerCol
            onBackRequested: clockPane.modeRequested("clock_hub")
        }

        // 2. Pomodoro View
        PomodoroView {
            root: clockPane.root
            cornerRadius: clockPane.cornerRadius
            onBackRequested: clockPane.modeRequested("clock_hub")
        }

        // 3. Alarm View
        EventEditorForm {
            id: alarmForm
            targetStore: "alarms"
            defaultDate: clockPane.root.selectedDate
            defaultNotifications: [0]
            showBackButton: true
            showSaveButton: true
            accentCol: clockPane.root.accentCol
            textCol: clockPane.root.textCol
            subTextCol: clockPane.root.subTextCol
            bgCol: clockPane.root.bgCol
            fontFamily: clockPane.root.fontFamily
            useCustomTheme: clockPane.root.useCustom
            use24Hour: clockPane.root.use24Hour
            eventColorPalette: clockPane.root.eventColorPalette

            onBackRequested: clockPane.modeRequested("clock_hub")
            onSaveRequested: function(data) {
                data.target = "alarms";
                clockPane.root.saveEvent(data, Boolean(data.uid && data.uid !== ""));
                alarmForm.prepareForNew(clockPane.root.selectedDate);
                clockPane.modeRequested("events");
            }
        }

        // 4. Stopwatch View
        StopwatchView {
            root: clockPane.root
            elapsedMs: clockPane.getStopwatchElapsedMs()
            onBackRequested: clockPane.modeRequested("clock_hub")
        }
    }
}
