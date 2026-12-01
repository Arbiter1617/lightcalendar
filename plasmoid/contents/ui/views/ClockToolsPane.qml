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

    required property string leftPaneMode
    required property var activeTimers
    required property bool stopwatchRunning
    required property double stopwatchStartEpochMs
    required property double stopwatchAccumulatedMs
    required property var stopwatchLaps
    required property int clockTick
    required property date selectedDate
    required property bool popupExpanded

    property string pomodoroPhase: "focus"
    property string pomodoroStatus: "idle"
    property int pomodoroFocusMin: 25
    property int pomodoroShortBreakMin: 5
    property int pomodoroLongBreakMin: 15
    property int pomodoroLongBreakEvery: 4
    property int pomodoroCompletedFocus: 0
    property int pomodoroTotalCompleted: 0
    property bool pomodoroAutoAdvance: false
    property double pomodoroEndEpochMs: 0
    property double pomodoroRemainingMs: 25 * 60 * 1000

    signal modeRequested(string mode)
    signal timersChanged(var newTimers)
    signal stopwatchStateChanged(bool running, double startMs, double accMs)
    signal lapsChanged(var newLaps)
    signal saveAlarmRequested(var alarmData)
    signal editAlarmRequested(var alarmData)
    signal deleteAlarmRequested(string uid, string occurrenceDate)

    signal pomodoroStartOrResumeRequested()
    signal pomodoroPauseRequested()
    signal pomodoroResetRequested()
    signal pomodoroSkipPhaseRequested()
    signal pomodoroPhaseSelected(string nextPhase)
    signal pomodoroSettingsChanged(int focusMins, int shortMins, int longMins, bool autoNext)

    required property color accentCol
    required property color textCol
    required property color subTextCol
    required property color bgCol
    required property string fontFamily
    required property var eventColorPalette
    property bool useCustomTheme: false
    property bool use24Hour: false
    property real cornerRadius: 8

    readonly property color dangerCol: ThemeUtils.dangerColor(clockPane.useCustomTheme, clockPane.bgCol, Kirigami.Theme.negativeTextColor)
    readonly property color safeAccentText: ThemeUtils.accentText(clockPane.accentCol, clockPane.bgCol)

    onLeftPaneModeChanged: {
        if (leftPaneMode === "alarm") {
            alarmForm.prepareForNew(clockPane.selectedDate);
        }
    }

    Timer {
        id: stopwatchDisplayTimer
        interval: 50
        repeat: true
        running: clockPane.popupExpanded
                 && clockPane.leftPaneMode === "stopwatch"
                 && clockPane.stopwatchRunning
        onTriggered: stopwatchDisplayNonce++
    }
    property int stopwatchDisplayNonce: 0

    function getStopwatchElapsedMs(): real {
        stopwatchDisplayNonce;
        return Math.max(0, clockPane.stopwatchRunning
            ? (clockPane.stopwatchAccumulatedMs + (Date.now() - clockPane.stopwatchStartEpochMs))
            : clockPane.stopwatchAccumulatedMs);
    }

    function formatStopwatch(ms: real): string {
        var totalCs = Math.floor(Math.max(0, ms) / 10);
        var cs = totalCs % 100;
        var secs = Math.floor(totalCs / 100) % 60;
        var mins = Math.floor(totalCs / 6000) % 60;
        var hrs = Math.floor(totalCs / 360000);
        var pad2 = function(n) { return n < 10 ? "0" + n : "" + n; };
        if (hrs > 0)
            return pad2(hrs) + ":" + pad2(mins) + ":" + pad2(secs) + "." + pad2(cs);
        return pad2(mins) + ":" + pad2(secs) + "." + pad2(cs);
    }

    function formatCountdown(ms: real): string {
        if (ms <= 0) return "00:00";
        var totalSecs = Math.ceil(ms / 1000);
        var secs = totalSecs % 60;
        var mins = Math.floor(totalSecs / 60) % 60;
        var hrs = Math.floor(totalSecs / 3600);
        var pad2 = function(n) { return n < 10 ? "0" + n : "" + n; };
        if (hrs > 0)
            return pad2(hrs) + ":" + pad2(mins) + ":" + pad2(secs);
        return pad2(mins) + ":" + pad2(secs);
    }

    function generateTimerId(): string {
        var chars = "0123456789abcdef";
        var hex = "";
        for (var i = 0; i < 16; i++) {
            hex += chars.charAt(Math.floor(Math.random() * 16));
        }
        return hex;
    }

    component HubTileButton: QQC2.AbstractButton {
        id: tile
        property string iconName: ""
        property string titleText: ""
        property string subtitleText: ""
        property bool highlightedTile: false

        activeFocusOnTab: true
        focusPolicy: Qt.StrongFocus
        padding: 12
        Accessible.role: Accessible.Button
        Accessible.name: subtitleText !== "" ? (titleText + " (" + subtitleText + ")") : titleText

        Keys.onReturnPressed: function(event) {
            event.accepted = true;
            tile.clicked();
        }
        Keys.onEnterPressed: function(event) {
            event.accepted = true;
            tile.clicked();
        }

        background: Rectangle {
            radius: Math.min(8, clockPane.cornerRadius || 8)
            color: tile.down
                ? Qt.rgba(clockPane.accentCol.r, clockPane.accentCol.g, clockPane.accentCol.b, 0.26)
                : (tile.hovered || tile.highlightedTile
                    ? Qt.rgba(clockPane.accentCol.r, clockPane.accentCol.g, clockPane.accentCol.b, 0.16)
                    : Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, 0.08))
            border.width: tile.activeFocus ? 2 : 1
            border.color: tile.activeFocus
                ? clockPane.accentCol
                : (tile.highlightedTile
                    ? Qt.rgba(clockPane.accentCol.r, clockPane.accentCol.g, clockPane.accentCol.b, 0.72)
                    : Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, 0.38))
        }

        contentItem: ColumnLayout {
            spacing: 4

            Kirigami.Icon {
                source: tile.iconName
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                Layout.alignment: Qt.AlignLeft
                color: clockPane.accentCol
            }

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: tile.titleText
                font.family: clockPane.fontFamily
                font.pixelSize: 14
                font.bold: true
                color: clockPane.textCol
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                visible: tile.subtitleText !== ""
                text: tile.subtitleText
                font.family: clockPane.fontFamily
                font.pixelSize: 12
                color: tile.highlightedTile ? clockPane.safeAccentText : clockPane.subTextCol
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
            font.family: clockPane.fontFamily
            font.pixelSize: 13
            font.bold: true
            color: clockPane.subTextCol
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

    function getPomodoroRemainingMs(): real {
        var _t = clockPane.clockTick;
        if (clockPane.pomodoroStatus === "running" && clockPane.pomodoroEndEpochMs > 0) {
            return Math.max(0, clockPane.pomodoroEndEpochMs - Date.now());
        }
        return Math.max(0, clockPane.pomodoroRemainingMs);
    }

    StackLayout {
        anchors.fill: parent
        currentIndex: {
            if (clockPane.leftPaneMode === "clock_hub") return 0;
            if (clockPane.leftPaneMode === "timer")     return 1;
            if (clockPane.leftPaneMode === "pomodoro")  return 2;
            if (clockPane.leftPaneMode === "alarm")     return 3;
            if (clockPane.leftPaneMode === "stopwatch") return 4;
            return 0;
        }

        // 0. Clock Tools Launcher Hub
        Item {
            ColumnLayout {
                id: hubCol
                anchors.fill: parent
                spacing: Kirigami.Units.smallSpacing

                readonly property int runningTimerCount: clockPane.activeTimers.filter(function(t) { return t.status === "running"; }).length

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
                        highlightedTile: clockPane.pomodoroStatus === "running"
                        subtitleText: {
                            if (clockPane.pomodoroStatus === "idle") {
                                return i18n("%1m / %2m focus", clockPane.pomodoroFocusMin, clockPane.pomodoroShortBreakMin);
                            }
                            var phaseName = clockPane.pomodoroPhase === "focus"
                                ? i18n("Focus")
                                : i18n("Break");
                            return phaseName + " " + clockPane.formatCountdown(clockPane.getPomodoroRemainingMs());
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
                        highlightedTile: clockPane.stopwatchRunning
                        subtitleText: clockPane.stopwatchRunning
                            ? i18n("Running")
                            : i18n("Track laps")
                        onClicked: clockPane.modeRequested("stopwatch")
                    }
                }

                ActionButton {
                    variant: "subtle"
                    accentColor: clockPane.accentCol
                    textColor: clockPane.textCol
                    subTextColor: clockPane.subTextCol
                    surfaceColor: clockPane.bgCol
                    fontFamily: clockPane.fontFamily
                    iconSource: "go-previous"
                    text: i18n("Back to Events")
                    Accessible.name: text
                    onClicked: clockPane.modeRequested("events")
                }
            }
        }

        // 1. Timer View
        Item {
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
                        font.family: clockPane.fontFamily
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
                            delegate: QQC2.AbstractButton {
                                id: presetChip
                                required property var modelData
                                implicitWidth: Math.max(44, presetLbl.implicitWidth + 14)
                                implicitHeight: 34
                                activeFocusOnTab: true
                                focusPolicy: Qt.StrongFocus
                                Accessible.role: Accessible.Button
                                Accessible.name: i18n("Set timer to %1", modelData.label)
                                Keys.onReturnPressed: function(event) { event.accepted = true; presetChip.clicked(); }
                                Keys.onEnterPressed: function(event) { event.accepted = true; presetChip.clicked(); }
                                onClicked: {
                                    timerHours.value = modelData.h;
                                    timerMins.value = modelData.m;
                                    timerSecs.value = modelData.s;
                                }

                                background: Rectangle {
                                    radius: 6
                                    color: Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, presetChip.down ? 0.22 : (presetChip.hovered ? 0.14 : 0.08))
                                    border.width: presetChip.activeFocus ? 2 : 1
                                    border.color: presetChip.activeFocus ? clockPane.accentCol : Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, 0.30)
                                }

                                contentItem: PlasmaComponents3.Label {
                                    id: presetLbl
                                    textFormat: Text.PlainText
                                    text: presetChip.modelData.label
                                    font.family: clockPane.fontFamily
                                    font.pixelSize: 12
                                    color: clockPane.textCol
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }

                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                            }
                        }
                    }

                    ActionButton {
                        Layout.alignment: Qt.AlignRight
                        variant: "primary"
                        accentColor: clockPane.accentCol
                        textColor: clockPane.textCol
                        subTextColor: clockPane.subTextCol
                        surfaceColor: clockPane.bgCol
                        fontFamily: clockPane.fontFamily
                        iconSource: "media-playback-start"
                        text: i18n("Start Timer")
                        enabled: timerHours.value > 0 || timerMins.value > 0 || timerSecs.value > 0
                        onClicked: {
                            var totalMs = (timerHours.value * 3600 + timerMins.value * 60 + timerSecs.value) * 1000;
                            var label = timerLabel.text.trim() || i18n("Timer #%1", clockPane.activeTimers.length + 1);
                            var newTimer = {
                                id: clockPane.generateTimerId(),
                                label: label,
                                total_ms: totalMs,
                                end_epoch_ms: Date.now() + totalMs,
                                remaining_ms: totalMs,
                                status: "running"
                            };
                            var updated = clockPane.activeTimers.slice();
                            updated.push(newTimer);
                            clockPane.timersChanged(updated);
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
                    color: Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, 0.25)
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    PlasmaComponents3.Label {
                        anchors.centerIn: parent
                        visible: clockPane.activeTimers.length === 0
                        textFormat: Text.PlainText
                        text: i18n("No active timers")
                        font.pixelSize: 12
                        color: clockPane.subTextCol
                    }

                    ListView {
                        anchors.fill: parent
                        model: clockPane.activeTimers
                        spacing: Kirigami.Units.smallSpacing
                        clip: true

                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            width: ListView.view.width
                            implicitHeight: timerCardCol.implicitHeight + 2 * Kirigami.Units.smallSpacing
                            radius: 8
                            color: modelData.status === "running"
                                ? Qt.rgba(clockPane.accentCol.r, clockPane.accentCol.g, clockPane.accentCol.b, 0.14)
                                : Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, 0.07)
                            border.color: modelData.status === "running"
                                ? Qt.rgba(clockPane.accentCol.r, clockPane.accentCol.g, clockPane.accentCol.b, 0.68)
                                : Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, 0.36)
                            border.width: 1

                            property real remainingMs: {
                                var _tick = clockPane.clockTick;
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
                                        font.family: clockPane.fontFamily
                                        font.pixelSize: 13
                                        font.bold: true
                                        color: clockPane.textCol
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    PlasmaComponents3.ToolButton {
                                        icon.name: modelData.status === "running"
                                            ? "media-playback-pause" : "media-playback-start"
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        Accessible.name: modelData.status === "running"
                                            ? i18n("Pause timer %1", modelData.label)
                                            : i18n("Resume timer %1", modelData.label)
                                        QQC2.ToolTip.text: modelData.status === "running" ? i18n("Pause") : i18n("Resume")
                                        QQC2.ToolTip.visible: hovered || activeFocus
                                        onClicked: {
                                            var updated = [];
                                            var nowMs = Date.now();
                                            for (var i = 0; i < clockPane.activeTimers.length; i++) {
                                                var cur = clockPane.activeTimers[i];
                                                if (cur.id === modelData.id) {
                                                    var t = Object.assign({}, cur);
                                                    if (t.status === "running") {
                                                        t.remaining_ms = Math.max(0, t.end_epoch_ms - nowMs);
                                                        t.end_epoch_ms = null;
                                                        t.status = "paused";
                                                    } else {
                                                        t.end_epoch_ms = nowMs + t.remaining_ms;
                                                        t.status = "running";
                                                    }
                                                    updated.push(t);
                                                } else {
                                                    updated.push(cur);
                                                }
                                            }
                                            clockPane.timersChanged(updated);
                                        }
                                    }

                                    PlasmaComponents3.ToolButton {
                                        icon.name: "edit-delete"
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        Accessible.name: i18n("Remove timer %1", modelData.label)
                                        QQC2.ToolTip.text: i18n("Remove timer")
                                        QQC2.ToolTip.visible: hovered || activeFocus
                                        onClicked: {
                                            var updated = clockPane.activeTimers.filter(function(t) { return t.id !== modelData.id; });
                                            clockPane.timersChanged(updated);
                                        }
                                    }
                                }

                                RowLayout {
                                    PlasmaComponents3.Label {
                                        textFormat: Text.PlainText
                                        text: clockPane.formatCountdown(remainingMs)
                                        font.family: "monospace"
                                        font.pixelSize: 18
                                        font.bold: true
                                        color: (modelData.status === "running" && remainingMs <= 10000)
                                            ? clockPane.dangerCol
                                            : (modelData.status === "paused" ? clockPane.subTextCol : clockPane.accentCol)
                                    }
                                    PlasmaComponents3.Label {
                                        visible: modelData.status === "paused"
                                        textFormat: Text.PlainText
                                        text: i18n("Paused")
                                        font.pixelSize: 12
                                        color: clockPane.subTextCol
                                    }
                                }
                            }
                        }
                    }
                }

                ActionButton {
                    variant: "subtle"
                    accentColor: clockPane.accentCol
                    textColor: clockPane.textCol
                    subTextColor: clockPane.subTextCol
                    surfaceColor: clockPane.bgCol
                    fontFamily: clockPane.fontFamily
                    iconSource: "go-previous"
                    text: i18n("Back")
                    Accessible.name: i18n("Back to Clock Tools")
                    onClicked: clockPane.modeRequested("clock_hub")
                }
            }
        }

        // 2. Pomodoro View
        Item {
            PomodoroView {
                anchors.fill: parent
                phase: clockPane.pomodoroPhase
                status: clockPane.pomodoroStatus
                focusMin: clockPane.pomodoroFocusMin
                shortBreakMin: clockPane.pomodoroShortBreakMin
                longBreakMin: clockPane.pomodoroLongBreakMin
                longBreakEvery: clockPane.pomodoroLongBreakEvery
                completedFocus: clockPane.pomodoroCompletedFocus
                totalCompleted: clockPane.pomodoroTotalCompleted
                autoAdvance: clockPane.pomodoroAutoAdvance
                endEpochMs: clockPane.pomodoroEndEpochMs
                remainingMs: clockPane.pomodoroRemainingMs
                clockTick: clockPane.clockTick
                accentCol: clockPane.accentCol
                textCol: clockPane.textCol
                subTextCol: clockPane.subTextCol
                bgCol: clockPane.bgCol
                fontFamily: clockPane.fontFamily
                cornerRadius: clockPane.cornerRadius

                onStartOrResumeRequested: clockPane.pomodoroStartOrResumeRequested()
                onPauseRequested: clockPane.pomodoroPauseRequested()
                onResetRequested: clockPane.pomodoroResetRequested()
                onSkipPhaseRequested: clockPane.pomodoroSkipPhaseRequested()
                onPhaseSelected: function(nextPhase) { clockPane.pomodoroPhaseSelected(nextPhase); }
                onSettingsChanged: function(f, s, l, autoNext) { clockPane.pomodoroSettingsChanged(f, s, l, autoNext); }
                onBackRequested: clockPane.modeRequested("clock_hub")
            }
        }

        // 3. Alarm View
        Item {
            EventEditorForm {
                id: alarmForm
                anchors.fill: parent
                targetStore: "alarms"
                defaultDate: clockPane.selectedDate
                defaultNotifications: [0]
                showBackButton: true
                showSaveButton: true
                accentCol: clockPane.accentCol
                textCol: clockPane.textCol
                subTextCol: clockPane.subTextCol
                bgCol: clockPane.bgCol
                fontFamily: clockPane.fontFamily
                useCustomTheme: clockPane.useCustomTheme
                use24Hour: clockPane.use24Hour
                eventColorPalette: clockPane.eventColorPalette

                onBackRequested: clockPane.modeRequested("clock_hub")
                onSaveRequested: function(data) {
                    clockPane.saveAlarmRequested(data);
                    alarmForm.prepareForNew(clockPane.selectedDate);
                    clockPane.modeRequested("events");
                }
            }
        }

        // 4. Stopwatch View
        Item {
            ColumnLayout {
                anchors.fill: parent
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    textFormat: Text.PlainText
                    text: clockPane.formatStopwatch(clockPane.getStopwatchElapsedMs())
                    font.family: "monospace"
                    font.pixelSize: 32
                    font.bold: true
                    color: clockPane.textCol
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Kirigami.Units.smallSpacing

                    ActionButton {
                        variant: "primary"
                        accentColor: clockPane.accentCol
                        textColor: clockPane.textCol
                        subTextColor: clockPane.subTextCol
                        surfaceColor: clockPane.bgCol
                        fontFamily: clockPane.fontFamily
                        iconSource: clockPane.stopwatchRunning ? "media-playback-pause" : "media-playback-start"
                        text: clockPane.stopwatchRunning
                            ? i18n("Pause")
                            : (clockPane.stopwatchAccumulatedMs > 0 ? i18n("Resume") : i18n("Start"))
                        onClicked: {
                            if (clockPane.stopwatchRunning) {
                                var elapsed = clockPane.stopwatchAccumulatedMs + (Date.now() - clockPane.stopwatchStartEpochMs);
                                clockPane.stopwatchStateChanged(false, 0, elapsed);
                            } else {
                                clockPane.stopwatchStateChanged(true, Date.now(), clockPane.stopwatchAccumulatedMs);
                            }
                        }
                    }

                    ActionButton {
                        variant: "secondary"
                        accentColor: clockPane.accentCol
                        textColor: clockPane.textCol
                        subTextColor: clockPane.subTextCol
                        surfaceColor: clockPane.bgCol
                        fontFamily: clockPane.fontFamily
                        text: i18n("Lap")
                        enabled: clockPane.stopwatchRunning
                        onClicked: {
                            var totalMs = clockPane.getStopwatchElapsedMs();
                            var prevTotal = clockPane.stopwatchLaps.length > 0
                                ? clockPane.stopwatchLaps[0].totalMs : 0;
                            var lapMs = totalMs - prevTotal;
                            var newLaps = [{ num: clockPane.stopwatchLaps.length + 1, lapMs: lapMs, totalMs: totalMs }]
                                .concat(clockPane.stopwatchLaps);
                            clockPane.lapsChanged(newLaps);
                        }
                    }

                    ActionButton {
                        variant: "subtle"
                        accentColor: clockPane.accentCol
                        textColor: clockPane.textCol
                        subTextColor: clockPane.subTextCol
                        surfaceColor: clockPane.bgCol
                        fontFamily: clockPane.fontFamily
                        text: i18n("Reset")
                        enabled: !clockPane.stopwatchRunning && clockPane.stopwatchAccumulatedMs > 0
                        onClicked: {
                            clockPane.stopwatchStateChanged(false, 0, 0);
                            clockPane.lapsChanged([]);
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.rgba(clockPane.textCol.r, clockPane.textCol.g, clockPane.textCol.b, 0.25)
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    PlasmaComponents3.Label {
                        anchors.centerIn: parent
                        visible: clockPane.stopwatchLaps.length === 0
                        textFormat: Text.PlainText
                        text: i18n("Select Lap while running to record splits")
                        font.pixelSize: 12
                        color: clockPane.subTextCol
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        width: parent.width - 16
                    }

                    ListView {
                        anchors.fill: parent
                        model: clockPane.stopwatchLaps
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
                                    font.family: clockPane.fontFamily
                                    font.pixelSize: 12
                                    color: clockPane.subTextCol
                                    Layout.preferredWidth: 56
                                }
                                PlasmaComponents3.Label {
                                    textFormat: Text.PlainText
                                    text: "+" + clockPane.formatStopwatch(modelData.lapMs)
                                    font.family: "monospace"
                                    font.pixelSize: 12
                                    color: clockPane.accentCol
                                    Layout.fillWidth: true
                                }
                                PlasmaComponents3.Label {
                                    textFormat: Text.PlainText
                                    text: clockPane.formatStopwatch(modelData.totalMs)
                                    font.family: "monospace"
                                    font.pixelSize: 12
                                    color: clockPane.textCol
                                }
                            }
                        }
                    }
                }

                ActionButton {
                    variant: "subtle"
                    accentColor: clockPane.accentCol
                    textColor: clockPane.textCol
                    subTextColor: clockPane.subTextCol
                    surfaceColor: clockPane.bgCol
                    fontFamily: clockPane.fontFamily
                    iconSource: "go-previous"
                    text: i18n("Back")
                    Accessible.name: i18n("Back to Clock Tools")
                    onClicked: clockPane.modeRequested("clock_hub")
                }
            }
        }
    }
}
