/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Full popup representation for Light Calendar.
 */

import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import org.kde.plasma.extras 2.0 as PlasmaExtras
import "../code/ThemeUtils.js" as ThemeUtils
import "components"
import "views"

Item {
    id: popupRoot

    required property var root

    readonly property int targetWidth: Math.max(820, Math.round(Kirigami.Units.gridUnit * 46))
    readonly property int targetHeight: Math.max(500, Math.round(Kirigami.Units.gridUnit * 28))

    // Allow resizing across both panel popups and desktop widgets while enforcing safe split-pane minimums.
    Layout.minimumWidth: Math.max(740, Math.round(Kirigami.Units.gridUnit * 41))
    Layout.minimumHeight: Math.max(460, Math.round(Kirigami.Units.gridUnit * 25))
    Layout.preferredWidth: targetWidth
    Layout.preferredHeight: targetHeight
    Layout.maximumWidth: Infinity
    Layout.maximumHeight: Infinity

    Keys.onEscapePressed: function(event) {
        if (root.creatorOpen) {
            event.accepted = true;
            root.closeCreator();
        }
    }

    // Background layer
    Rectangle {
        anchors.fill: parent
        visible: !root.useCustom
        color: "transparent"
    }

    Rectangle {
        anchors.fill: parent
        visible: root.useCustom && Plasmoid.configuration.bgMode === 0
        color: Qt.rgba(
            Qt.color(Plasmoid.configuration.solidColor).r,
        Qt.color(Plasmoid.configuration.solidColor).g,
        Qt.color(Plasmoid.configuration.solidColor).b,
        Plasmoid.configuration.bgOpacity
        )
        radius: Plasmoid.configuration.borderRadius
    }

    Rectangle {
        anchors.fill: parent
        visible: root.useCustom && Plasmoid.configuration.bgMode === 1
        radius: Plasmoid.configuration.borderRadius
        opacity: Plasmoid.configuration.bgOpacity
        gradient: Gradient {
            orientation: Plasmoid.configuration.gradOrientation === 0
            ? Gradient.Vertical : Gradient.Horizontal
            GradientStop { position: 0.0; color: Plasmoid.configuration.gradStartColor }
            GradientStop { position: 1.0; color: Plasmoid.configuration.gradEndColor }
        }
    }

    Image {
        anchors.fill: parent
        visible: root.useCustom && Plasmoid.configuration.bgMode === 2
        source: root.expanded && Plasmoid.configuration.bgImagePath !== ""
        ? "file://" + Plasmoid.configuration.bgImagePath : ""
        cache: false
        sourceSize: Qt.size(popupRoot.width, popupRoot.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    Image {
        anchors.fill: parent
        visible: root.useCustom && Plasmoid.configuration.bgMode === 3
        source: root.expanded && root.slideshowCurrentImage !== ""
        ? "file://" + root.slideshowCurrentImage : ""
        cache: false
        sourceSize: Qt.size(popupRoot.width, popupRoot.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    Rectangle {
        anchors.fill: parent
        visible: root.useCustom && (Plasmoid.configuration.bgMode === 2 || Plasmoid.configuration.bgMode === 3)
        color: "black"
        opacity: Plasmoid.configuration.bgImageDim
        radius: Plasmoid.configuration.borderRadius
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Unified full-width header matching PlasmaExtras.PlasmoidHeading
        PlasmaExtras.PlasmoidHeading {
            id: popupHeader
            Layout.fillWidth: true
            leftPadding: Kirigami.Units.largeSpacing
            rightPadding: Kirigami.Units.largeSpacing
            topPadding: Kirigami.Units.smallSpacing
            bottomPadding: 0

            background.visible: !root.useCustom

            contentItem: RowLayout {
                spacing: 0

                // Left header column
                ColumnLayout {
                    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 18)
                    Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 21)
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44

                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: Qt.formatDate(root.selectedDate, "dddd, d MMMM yyyy")
                            font.family: root.fontFamily
                            font.pixelSize: root.fontTitle
                            font.weight: Font.Normal
                            color: root.textCol
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                            Layout.fillWidth: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44
                        spacing: 4

                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: {
                                if (root.leftPaneMode === "clock_hub") return i18n("Clock Tools");
                                if (root.leftPaneMode === "timer")     return i18n("Timer");
                                if (root.leftPaneMode === "pomodoro")  return i18n("Pomodoro");
                                if (root.leftPaneMode === "alarm")     return i18n("New Alarm");
                                if (root.leftPaneMode === "stopwatch") return i18n("Stopwatch");
                                return i18n("Events");
                            }
                            font.family: root.fontFamily
                            font.pixelSize: root.fontBody
                            font.weight: Font.Medium
                            color: root.subTextCol
                            verticalAlignment: Text.AlignVCenter
                            Layout.fillWidth: true
                        }

                        PlasmaComponents3.ToolButton {
                            id: addEventButton
                            implicitWidth: 44
                            implicitHeight: 44
                            icon.name: "list-add"
                            display: PlasmaComponents3.AbstractButton.IconOnly
                            Accessible.name: i18n("Create new event")
                            QQC2.ToolTip.text: i18n("New event")
                            QQC2.ToolTip.visible: hovered || activeFocus
                            onClicked: root.openCreator(false, null, addEventButton)
                        }

                        PlasmaComponents3.ToolButton {
                            implicitWidth: 44
                            implicitHeight: 44
                            icon.name: "chronometer"
                            display: PlasmaComponents3.AbstractButton.IconOnly
                            highlighted: root.leftPaneMode !== "events" || root.hasRunningTimers || root.stopwatchRunning || root.pomodoroStatus === "running"
                            Accessible.name: i18n("Clock Tools: Timer, Pomodoro, Alarm, Stopwatch")
                            QQC2.ToolTip.text: i18n("Clock Tools")
                            QQC2.ToolTip.visible: hovered || activeFocus
                            onClicked: {
                                root.creatorOpen = false;
                                root.leftPaneMode = (root.leftPaneMode === "events") ? "clock_hub" : "events";
                            }
                        }

                        PlasmaComponents3.ToolButton {
                            id: syncButton
                            implicitWidth: 44
                            implicitHeight: 44
                            icon.name: "view-refresh"
                            display: PlasmaComponents3.AbstractButton.IconOnly
                            enabled: !root.isSyncing
                            Accessible.name: root.isSyncing ? i18n("Refreshing calendars") : i18n("Refresh all calendars")
                            QQC2.ToolTip.text: i18n("Refresh all calendars")
                            QQC2.ToolTip.visible: hovered || activeFocus
                            onClicked: root.triggerMasterSync()

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 1000
                                loops: Animation.Infinite
                                running: root.isSyncing && Kirigami.Units.longDuration > 0
                                onRunningChanged: if (!running) syncButton.rotation = 0
                            }
                        }
                    }
                }

                // Header center divider
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing
                    Layout.rightMargin: Kirigami.Units.largeSpacing
                    color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
                }

                // Right header column
                ColumnLayout {
                    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 20)
                    Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 23)
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44
                        spacing: 4

                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: {
                                if (root.currentView === "years") {
                                    var baseYear = Math.floor(root.displayedMonth.getFullYear() / 12) * 12;
                                    return baseYear + " - " + (baseYear + 11);
                                }
                                return Qt.formatDate(root.displayedMonth, "MMMM yyyy");
                            }
                            font.family: root.fontFamily
                            font.pixelSize: root.fontTitle
                            font.weight: Font.Normal
                            color: root.textCol
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                            Layout.fillWidth: true
                        }

                        PlasmaComponents3.ToolButton {
                            implicitWidth: 44
                            implicitHeight: 44
                            icon.name: "configure"
                            display: PlasmaComponents3.AbstractButton.IconOnly
                            Accessible.name: i18n("Configure calendar applet")
                            QQC2.ToolTip.text: i18n("Settings")
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            QQC2.ToolTip.visible: hovered || visualFocus
                            onClicked: Plasmoid.internalAction("configure").trigger()
                        }

                        PlasmaComponents3.ToolButton {
                            implicitWidth: 44
                            implicitHeight: 44
                            icon.name: root.isPinned ? "window-unpin" : "window-pin"
                            display: PlasmaComponents3.AbstractButton.IconOnly
                            Accessible.name: root.isPinned ? i18n("Unpin calendar popup") : i18n("Pin calendar popup")
                            QQC2.ToolTip.text: root.isPinned ? i18n("Unpin") : i18n("Pin")
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            QQC2.ToolTip.visible: hovered || visualFocus
                            checkable: true
                            checked: root.isPinned
                            onClicked: root.isPinned = !root.isPinned
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44
                        spacing: 2

                        Repeater {
                            model: [
                                { label: i18n("Days"),   view: "days"   },
                                { label: i18n("Months"), view: "months" },
                                { label: i18n("Years"),  view: "years"  }
                            ]
                            delegate: QQC2.AbstractButton {
                                id: viewTabBtn
                                required property var modelData
                                readonly property bool isActive: root.currentView === modelData.view
                                Layout.fillWidth: true
                                Layout.minimumWidth: Math.max(54, tabLabel.implicitWidth + 12)
                                implicitHeight: 44
                                activeFocusOnTab: true
                                focusPolicy: Qt.StrongFocus
                                Accessible.role: Accessible.PageTab
                                Accessible.name: modelData.label
                                Accessible.checked: isActive

                                Keys.onReturnPressed: function(event) {
                                    event.accepted = true;
                                    root.currentView = modelData.view;
                                }
                                Keys.onEnterPressed: function(event) {
                                    event.accepted = true;
                                    root.currentView = modelData.view;
                                }
                                onClicked: root.currentView = modelData.view

                                background: Rectangle {
                                    radius: 4
                                    color: viewTabBtn.down
                                    ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.22)
                                        : (viewTabBtn.hovered
                                        ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.08)
                                        : "transparent")
                                    border.width: viewTabBtn.activeFocus ? 2 : 0
                                    border.color: root.accentCol
                                }

                                contentItem: Item {
                                    PlasmaComponents3.Label {
                                        id: tabLabel
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: viewTabBtn.modelData.label
                                        font.family: root.fontFamily
                                        font.pixelSize: root.fontBody
                                        font.weight: viewTabBtn.isActive ? Font.Medium : Font.Normal
                                        color: viewTabBtn.isActive ? root.textCol : root.subTextCol
                                    }
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 2
                                        color: root.accentCol
                                        visible: viewTabBtn.isActive
                                    }
                                }

                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                            }
                        }

                        PlasmaComponents3.ToolButton {
                            implicitWidth: 44
                            implicitHeight: 44
                            icon.name: "go-previous"
                            display: PlasmaComponents3.AbstractButton.IconOnly
                            Accessible.name: i18n("Previous period")
                            QQC2.ToolTip.text: i18n("Previous")
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            QQC2.ToolTip.visible: hovered || visualFocus
                            onClicked: root.navigatePrevious()
                        }

                        PlasmaComponents3.ToolButton {
                            implicitWidth: Math.max(56, implicitContentWidth + 16)
                            implicitHeight: 44
                            text: i18n("Today")
                            font.family: root.fontFamily
                            font.pixelSize: root.fontBody
                            Accessible.name: i18n("Jump to today")
                            onClicked: {
                                root.selectedDate = new Date();
                                root.displayedMonth = new Date();
                                root.currentView = "days";
                            }
                        }

                        PlasmaComponents3.ToolButton {
                            implicitWidth: 44
                            implicitHeight: 44
                            icon.name: "go-next"
                            display: PlasmaComponents3.AbstractButton.IconOnly
                            Accessible.name: i18n("Next period")
                            QQC2.ToolTip.text: i18n("Next")
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            QQC2.ToolTip.visible: hovered || visualFocus
                            onClicked: root.navigateNext()
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            visible: root.useCustom
            color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            spacing: 0

            // Left pane: Events & Clock Tools
            Item {
                id: leftPane
                Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 18)
                Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 21)
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.InlineMessage {
                        Layout.fillWidth: true
                        type: Kirigami.MessageType.Error
                        visible: root.errorMessage !== ""
                        text: root.errorMessage
                        showCloseButton: true
                        onVisibleChanged: if (!visible) root.errorMessage = ""
                        actions: [
                            Kirigami.Action {
                                icon.name: "view-refresh"
                                text: i18n("Retry")
                                onTriggered: {
                                    if (root.lastFailedCmd !== "") {
                                        root.runCmd(root.lastFailedCmd);
                                    } else {
                                        root.requestReadCache(true);
                                    }
                                }
                            }
                        ]
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        ClockToolsPane {
                            anchors.fill: parent
                            visible: root.leftPaneMode !== "events"

                            leftPaneMode: root.leftPaneMode
                            activeTimers: root.activeTimers
                            stopwatchRunning: root.stopwatchRunning
                            stopwatchStartEpochMs: root.stopwatchStartEpochMs
                            stopwatchAccumulatedMs: root.stopwatchAccumulatedMs
                            stopwatchLaps: root.stopwatchLaps
                            clockTick: root.clockTick
                            selectedDate: root.selectedDate
                            popupExpanded: root.expanded

                            accentCol: root.accentCol
                            textCol: root.textCol
                            subTextCol: root.subTextCol
                            bgCol: root.bgCol
                            fontFamily: root.fontFamily
                            eventColorPalette: root.eventColorPalette
                            useCustomTheme: root.useCustom
                            use24Hour: root.use24Hour
                            cornerRadius: Plasmoid.configuration.borderRadius

                            pomodoroPhase: root.pomodoroPhase
                            pomodoroStatus: root.pomodoroStatus
                            pomodoroFocusMin: root.pomodoroFocusMin
                            pomodoroShortBreakMin: root.pomodoroShortBreakMin
                            pomodoroLongBreakMin: root.pomodoroLongBreakMin
                            pomodoroLongBreakEvery: root.pomodoroLongBreakEvery
                            pomodoroCompletedFocus: root.pomodoroCompletedFocus
                            pomodoroTotalCompleted: root.pomodoroTotalCompleted
                            pomodoroAutoAdvance: root.pomodoroAutoAdvance
                            pomodoroEndEpochMs: root.pomodoroEndEpochMs
                            pomodoroRemainingMs: root.pomodoroRemainingMs

                            onModeRequested: function(mode) {
                                root.leftPaneMode = mode;
                            }
                            onTimersChanged: function(newTimers) {
                                root.activeTimers = newTimers;
                                root.hasRunningTimers = newTimers.some(function(t) { return t.status === "running"; });
                                root.persistTimers(newTimers);
                            }
                            onStopwatchStateChanged: function(running, startMs, accMs) {
                                root.stopwatchRunning = running;
                                root.stopwatchStartEpochMs = startMs;
                                root.stopwatchAccumulatedMs = accMs;
                            }
                            onLapsChanged: function(newLaps) {
                                root.stopwatchLaps = newLaps;
                            }
                            onSaveAlarmRequested: function(alarmData) {
                                alarmData.target = "alarms";
                                root.saveEvent(alarmData, Boolean(alarmData.uid && alarmData.uid !== ""));
                            }
                            onDeleteAlarmRequested: function(uid, occurrenceDate) {
                                root.deleteEvent(uid, occurrenceDate, "alarms");
                            }
                            onPomodoroStartOrResumeRequested: root.startOrResumePomodoro()
                            onPomodoroPauseRequested: root.pausePomodoro()
                            onPomodoroResetRequested: root.resetPomodoro()
                            onPomodoroSkipPhaseRequested: root.advancePomodoroPhase(false)
                            onPomodoroPhaseSelected: function(nextPhase) { root.selectPomodoroPhase(nextPhase); }
                            onPomodoroSettingsChanged: function(f, s, l, autoNext) { root.updatePomodoroSettings(f, s, l, autoNext); }
                        }

                        Item {
                            id: eventsPaneContainer
                            anchors.fill: parent
                            visible: root.leftPaneMode === "events"

                            property bool showEarlierToday: false
                            readonly property int currentMinuteBucket: {
                                var _t = root.clockTick;
                                return Math.floor(Date.now() / 60000);
                            }
                            readonly property var dayPartition: {
                                var _rev = root.eventsRevision;
                                var _min = currentMinuteBucket;
                                var all = root.eventsForDate(root.selectedDate);
                                if (!root.isSameLocalDay(root.selectedDate, new Date())) {
                                    return { active: all, earlier: [] };
                                }
                                var minuteStart = _min * 60;
                                var activeList = [];
                                var earlierList = [];
                                for (var i = 0; i < all.length; i++) {
                                    var ev = all[i];
                                    if (!ev.start_utc || Boolean(ev.is_all_day || ev.all_day)) {
                                        activeList.push(ev);
                                    } else {
                                        var endEpoch = (ev.end_utc && ev.end_utc > ev.start_utc)
                                            ? ev.end_utc
                                            : (ev.start_utc + 60);
                                        if (minuteStart >= endEpoch) {
                                            earlierList.push(ev);
                                        } else {
                                            activeList.push(ev);
                                        }
                                    }
                                }
                                return { active: activeList, earlier: earlierList };
                            }
                            readonly property var displayedEvents: showEarlierToday
                                ? dayPartition.active.concat(dayPartition.earlier)
                                : dayPartition.active

                            Connections {
                                target: root
                                function onSelectedDateChanged() {
                                    eventsPaneContainer.showEarlierToday = false;
                                }
                                function onExpandedChanged() {
                                    if (!root.expanded) {
                                        eventsPaneContainer.showEarlierToday = false;
                                    }
                                }
                            }

                            ColumnLayout {
                                id: runningTimersStrip
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 4
                                visible: root.pomodoroStatus !== "idle" || root.activeTimers.some(function(t) { return t.status === "running"; })

                                Rectangle {
                                    visible: root.pomodoroStatus !== "idle"
                                    Layout.fillWidth: true
                                    implicitHeight: Math.max(48, pomoStripRow.implicitHeight + 8)
                                    radius: 6
                                    color: Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.16)
                                    border.color: Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.65)
                                    border.width: 1

                                    RowLayout {
                                        id: pomoStripRow
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        spacing: 4

                                        QQC2.AbstractButton {
                                            id: pomoStripBtn
                                            Layout.fillWidth: true
                                            implicitHeight: Math.max(40, pomoBodyRow.implicitHeight + 8)
                                            activeFocusOnTab: true
                                            focusPolicy: Qt.StrongFocus
                                            Accessible.role: Accessible.Button
                                            Accessible.name: i18n("Open Pomodoro timer")
                                            Keys.onReturnPressed: function(event) { event.accepted = true; root.leftPaneMode = "pomodoro"; }
                                            Keys.onEnterPressed: function(event) { event.accepted = true; root.leftPaneMode = "pomodoro"; }
                                            onClicked: root.leftPaneMode = "pomodoro"

                                            background: Rectangle {
                                                radius: 4
                                                color: pomoStripBtn.hovered
                                                    ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.08)
                                                    : "transparent"
                                                border.width: pomoStripBtn.activeFocus ? 2 : 0
                                                border.color: root.textCol
                                            }

                                            contentItem: RowLayout {
                                                id: pomoBodyRow
                                                spacing: 6

                                                Kirigami.Icon {
                                                    source: "view-calendar-time-spent"
                                                    Layout.preferredWidth: 16
                                                    Layout.preferredHeight: 16
                                                    color: root.accentCol
                                                }

                                                PlasmaComponents3.Label {
                                                    textFormat: Text.PlainText
                                                    text: root.pomodoroPhase === "focus"
                                                        ? i18n("Pomodoro Focus")
                                                        : (root.pomodoroPhase === "short_break" ? i18n("Short Break") : i18n("Long Break"))
                                                    font.family: root.fontFamily
                                                    font.pixelSize: root.fontMeta
                                                    color: root.textCol
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                PlasmaComponents3.Label {
                                                    textFormat: Text.PlainText
                                                    text: {
                                                        var _tick = root.clockTick;
                                                        var rem = (root.pomodoroStatus === "running" && root.pomodoroEndEpochMs > 0)
                                                            ? Math.max(0, root.pomodoroEndEpochMs - Date.now())
                                                            : Math.max(0, root.pomodoroRemainingMs);
                                                        var totalSecs = Math.ceil(rem / 1000);
                                                        var s = totalSecs % 60;
                                                        var m = Math.floor(totalSecs / 60);
                                                        var pad = function(n) { return n < 10 ? "0" + n : "" + n; };
                                                        return pad(m) + ":" + pad(s);
                                                    }
                                                    font.family: "monospace"
                                                    font.pixelSize: root.fontMeta
                                                    font.bold: true
                                                    color: root.accentCol
                                                }
                                            }

                                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        }

                                        PlasmaComponents3.ToolButton {
                                            icon.name: root.pomodoroStatus === "running" ? "media-playback-pause" : "media-playback-start"
                                            icon.width: 14
                                            icon.height: 14
                                            implicitWidth: 44
                                            implicitHeight: 44
                                            Accessible.name: root.pomodoroStatus === "running" ? i18n("Pause Pomodoro") : i18n("Resume Pomodoro")
                                            QQC2.ToolTip.text: root.pomodoroStatus === "running" ? i18n("Pause Pomodoro") : i18n("Resume Pomodoro")
                                            QQC2.ToolTip.visible: hovered || activeFocus
                                            onClicked: root.pomodoroStatus === "running" ? root.pausePomodoro() : root.startOrResumePomodoro()
                                        }

                                        PlasmaComponents3.ToolButton {
                                            icon.name: "edit-delete"
                                            icon.width: 14
                                            icon.height: 14
                                            implicitWidth: 44
                                            implicitHeight: 44
                                            Accessible.name: i18n("Reset Pomodoro")
                                            QQC2.ToolTip.text: i18n("Reset Pomodoro")
                                            QQC2.ToolTip.visible: hovered || activeFocus
                                            onClicked: root.resetPomodoro()
                                        }
                                    }
                                }

                                Repeater {
                                    model: root.activeTimers.filter(function(t) { return t.status === "running"; })
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: Math.max(48, timerStripRow.implicitHeight + 8)
                                        radius: 6
                                        color: Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.16)
                                        border.color: Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.65)
                                        border.width: 1

                                        RowLayout {
                                            id: timerStripRow
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            spacing: 4

                                            QQC2.AbstractButton {
                                                id: timerStripButton
                                                Layout.fillWidth: true
                                                implicitHeight: Math.max(40, bodyRow.implicitHeight + 8)
                                                activeFocusOnTab: true
                                                focusPolicy: Qt.StrongFocus
                                                Accessible.role: Accessible.Button
                                                Accessible.name: i18n("Open active timer %1", modelData.label || i18n("Timer"))

                                                Keys.onReturnPressed: function(event) {
                                                    event.accepted = true;
                                                    root.leftPaneMode = "timer";
                                                }
                                                Keys.onEnterPressed: function(event) {
                                                    event.accepted = true;
                                                    root.leftPaneMode = "timer";
                                                }
                                                onClicked: root.leftPaneMode = "timer"

                                                background: Rectangle {
                                                    radius: 4
                                                    color: timerStripButton.hovered
                                                    ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.08)
                                                        : "transparent"
                                                    border.width: timerStripButton.activeFocus ? 2 : 0
                                                    border.color: root.textCol
                                                }

                                                contentItem: RowLayout {
                                                    id: bodyRow
                                                    spacing: 6

                                                    Kirigami.Icon {
                                                        source: "chronometer"
                                                        Layout.preferredWidth: 16
                                                        Layout.preferredHeight: 16
                                                        color: root.accentCol
                                                    }

                                                    PlasmaComponents3.Label {
                                                        textFormat: Text.PlainText
                                                        text: modelData.label || i18n("Timer")
                                                        font.family: root.fontFamily
                                                        font.pixelSize: root.fontMeta
                                                        color: root.textCol
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: true
                                                    }

                                                    PlasmaComponents3.Label {
                                                        textFormat: Text.PlainText
                                                        text: {
                                                            var _tick = root.clockTick;
                                                            if (!modelData.end_epoch_ms) return "";
                                                            var rem = modelData.end_epoch_ms - Date.now();
                                                            if (rem <= 0) return i18n("Done");
                                                            var totalSecs = Math.ceil(rem / 1000);
                                                            var s = totalSecs % 60;
                                                            var m = Math.floor(totalSecs / 60) % 60;
                                                            var h = Math.floor(totalSecs / 3600);
                                                            var pad = function(n) { return n < 10 ? "0" + n : "" + n; };
                                                            return h > 0 ? pad(h) + ":" + pad(m) + ":" + pad(s) : pad(m) + ":" + pad(s);
                                                        }
                                                        font.family: "monospace"
                                                        font.pixelSize: root.fontMeta
                                                        font.bold: true
                                                        color: root.accentCol
                                                    }
                                                }

                                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                            }

                                            PlasmaComponents3.ToolButton {
                                                icon.name: "media-playback-pause"
                                                icon.width: 14
                                                icon.height: 14
                                                implicitWidth: 44
                                                implicitHeight: 44
                                                Accessible.name: i18n("Pause timer %1", modelData.label || "")
                                                QQC2.ToolTip.text: i18n("Pause timer")
                                                QQC2.ToolTip.visible: hovered || activeFocus
                                                onClicked: {
                                                    var updated = [];
                                                    var now2 = Date.now();
                                                    for (var i = 0; i < root.activeTimers.length; i++) {
                                                        var t = root.activeTimers[i];
                                                        if (t.id === modelData.id) {
                                                            var rem2 = Math.max(0, t.end_epoch_ms - now2);
                                                            updated.push({
                                                                id: t.id, label: t.label,
                                                                total_ms: t.total_ms || rem2,
                                                                status: "paused", remaining_ms: rem2,
                                                                end_epoch_ms: null
                                                            });
                                                        } else {
                                                            updated.push(t);
                                                        }
                                                    }
                                                    root.activeTimers = updated;
                                                    root.hasRunningTimers = updated.some(function(t2) { return t2.status === "running"; });
                                                    root.persistTimers(updated);
                                                }
                                            }

                                            PlasmaComponents3.ToolButton {
                                                icon.name: "edit-delete"
                                                icon.width: 14
                                                icon.height: 14
                                                implicitWidth: 44
                                                implicitHeight: 44
                                                Accessible.name: i18n("Remove timer %1", modelData.label || "")
                                                QQC2.ToolTip.text: i18n("Remove timer")
                                                QQC2.ToolTip.visible: hovered || activeFocus
                                                onClicked: {
                                                    var updated2 = root.activeTimers.filter(function(t) { return t.id !== modelData.id; });
                                                    root.activeTimers = updated2;
                                                    root.hasRunningTimers = updated2.some(function(t) { return t.status === "running"; });
                                                    root.persistTimers(updated2);
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                visible: root.isLoadingCache && eventListView.count === 0 && !runningTimersStrip.visible
                                spacing: Kirigami.Units.smallSpacing

                                QQC2.BusyIndicator {
                                    Layout.alignment: Qt.AlignHCenter
                                    running: parent.visible
                                }
                                PlasmaComponents3.Label {
                                    textFormat: Text.PlainText
                                    text: i18n("Loading events...")
                                    font.family: root.fontFamily
                                    font.pixelSize: root.fontBody
                                    color: root.subTextCol
                                }
                            }

                            ColumnLayout {
                                anchors.centerIn: emptyStateHost
                                visible: !root.isLoadingCache && eventListView.count === 0 && !runningTimersStrip.visible
                                spacing: Kirigami.Units.largeSpacing

                                Rectangle {
                                    width: 68
                                    height: 68
                                    radius: 34
                                    color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.10)
                                    Layout.alignment: Qt.AlignHCenter

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        source: "checkmark"
                                        width: 34
                                        height: 34
                                        color: root.textCol
                                        opacity: 0.72
                                    }
                                }

                                PlasmaComponents3.Label {
                                    textFormat: Text.PlainText
                                    text: eventsPaneContainer.dayPartition.earlier.length > 0
                                        ? i18n("No upcoming events today")
                                        : i18n("No events for this day")
                                    font.family: root.fontFamily
                                    font.pixelSize: root.fontSection
                                    color: root.textCol
                                    opacity: 0.85
                                    Layout.alignment: Qt.AlignHCenter
                                }
                            }

                            Item {
                                id: emptyStateHost
                                anchors.top: runningTimersStrip.visible ? runningTimersStrip.bottom : parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: earlierToggleBtn.visible ? earlierToggleBtn.top : parent.bottom
                            }

                            PlasmaComponents3.Label {
                                anchors.top: runningTimersStrip.bottom
                                anchors.topMargin: 12
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: !root.isLoadingCache && eventListView.count === 0 && runningTimersStrip.visible
                                textFormat: Text.PlainText
                                text: eventsPaneContainer.dayPartition.earlier.length > 0
                                    ? i18n("No upcoming events today")
                                    : i18n("No events for this day")
                                font.family: root.fontFamily
                                font.pixelSize: root.fontMeta
                                color: root.subTextCol
                            }

                            ListView {
                                id: eventListView
                                anchors.top: runningTimersStrip.visible ? runningTimersStrip.bottom : parent.top
                                anchors.topMargin: runningTimersStrip.visible ? 6 : 0
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: earlierToggleBtn.visible ? earlierToggleBtn.top : parent.bottom
                                anchors.bottomMargin: earlierToggleBtn.visible ? 6 : 0
                                model: eventsPaneContainer.displayedEvents
                                spacing: Kirigami.Units.smallSpacing
                                clip: true

                                delegate: Rectangle {
                                    id: eventCard
                                    required property var modelData
                                    width: eventListView.width
                                    implicitHeight: eventCardLayout.implicitHeight + 2 * Kirigami.Units.smallSpacing
                                    radius: 8

                                    property color evColor: modelData.color ? modelData.color : root.accentCol
                                    property string sourceKind: modelData.source_type || "ics"
                                    readonly property bool isEarlier: {
                                        var _m = eventsPaneContainer.currentMinuteBucket;
                                        if (!root.isSameLocalDay(root.selectedDate, new Date())) return false;
                                        if (!modelData.start_utc || Boolean(modelData.is_all_day || modelData.all_day)) return false;
                                        var endEpoch = (modelData.end_utc && modelData.end_utc > modelData.start_utc)
                                            ? modelData.end_utc
                                            : (modelData.start_utc + 60);
                                        return (_m * 60) >= endEpoch;
                                    }

                                    color: isEarlier
                                        ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.05)
                                        : (sourceKind === "astronomical" || sourceKind === "holiday"
                                            ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.06)
                                            : Qt.rgba(evColor.r, evColor.g, evColor.b, 0.16))
                                    border.color: isEarlier
                                        ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.34)
                                        : Qt.rgba(evColor.r, evColor.g, evColor.b, 0.72)
                                    border.width: 1

                                    ColumnLayout {
                                        id: eventCardLayout
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        anchors.topMargin: Kirigami.Units.smallSpacing
                                        anchors.bottomMargin: Kirigami.Units.smallSpacing
                                        spacing: 4

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            PlasmaComponents3.Label {
                                                textFormat: Text.PlainText
                                                text: eventCard.modelData.title || eventCard.modelData.summary || i18n("Untitled")
                                                font.family: root.fontFamily
                                                font.pixelSize: root.fontBody
                                                font.bold: true
                                                color: root.textCol
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            PlasmaComponents3.ToolButton {
                                                visible: eventCard.sourceKind === "local" || eventCard.sourceKind === "alarm"
                                                icon.name: "document-edit"
                                                icon.width: 14
                                                icon.height: 14
                                                implicitWidth: 44
                                                implicitHeight: 44
                                                Accessible.name: i18n("Edit %1", eventCard.modelData.title || i18n("event"))
                                                QQC2.ToolTip.text: i18n("Edit")
                                                QQC2.ToolTip.visible: hovered || activeFocus
                                                onClicked: root.openCreator(true, eventCard.modelData, this)
                                            }

                                            PlasmaComponents3.ToolButton {
                                                visible: eventCard.sourceKind === "local" || eventCard.sourceKind === "alarm"
                                                icon.name: "edit-delete"
                                                icon.width: 14
                                                icon.height: 14
                                                implicitWidth: 44
                                                implicitHeight: 44
                                                Accessible.name: i18n("Delete %1", eventCard.modelData.title || i18n("event"))
                                                QQC2.ToolTip.text: i18n("Delete")
                                                QQC2.ToolTip.visible: hovered || activeFocus
                                                onClicked: {
                                                    var evTarget = (eventCard.sourceKind === "alarm") ? "alarms" : "local";
                                                    var masterUid = eventCard.modelData.master_uid || eventCard.modelData.uid || "";
                                                    var isRep = Boolean(eventCard.modelData.repeats || (eventCard.modelData.rrule && eventCard.modelData.rrule !== ""));
                                                    if (isRep) {
                                                        deleteRecurringDialog.eventUid = masterUid;
                                                        deleteRecurringDialog.eventDate = root.selectedDate;
                                                        deleteRecurringDialog.eventTarget = evTarget;
                                                        deleteRecurringDialog.open();
                                                    } else {
                                                        root.deleteEvent(masterUid, "", evTarget);
                                                    }
                                                }
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            PlasmaComponents3.Label {
                                                textFormat: Text.PlainText
                                                text: {
                                                    if (eventCard.modelData.is_all_day || eventCard.modelData.all_day) return i18n("All Day");
                                                    var s = root.formatTimeInTZ(eventCard.modelData.start_utc, root.mainTZ);
                                                    var e = root.formatTimeInTZ(eventCard.modelData.end_utc, root.mainTZ);
                                                    return s + " - " + e;
                                                }
                                                font.family: root.fontFamily
                                                font.pixelSize: 12
                                                color: root.subTextCol
                                                Layout.fillWidth: true
                                            }

                                            Rectangle {
                                                visible: eventCard.isEarlier
                                                implicitWidth: endedBadgeLabel.implicitWidth + 12
                                                implicitHeight: 22
                                                radius: 6
                                                color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
                                                border.width: 1
                                                border.color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.36)
                                                PlasmaComponents3.Label {
                                                    id: endedBadgeLabel
                                                    anchors.centerIn: parent
                                                    textFormat: Text.PlainText
                                                    text: i18n("Ended")
                                                    font.family: root.fontFamily
                                                    font.pixelSize: 12
                                                    color: root.textCol
                                                }
                                            }

                                            Rectangle {
                                                visible: Boolean(eventCard.modelData.feed_name)
                                                implicitWidth: feedNameLabel.implicitWidth + 14
                                                implicitHeight: 22
                                                radius: 6
                                                color: eventCard.evColor
                                                PlasmaComponents3.Label {
                                                    id: feedNameLabel
                                                    anchors.centerIn: parent
                                                    textFormat: Text.PlainText
                                                    text: eventCard.modelData.feed_name || ""
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                    color: ThemeUtils.contrastInk(eventCard.evColor)
                                                }
                                            }
                                        }

                                        PlasmaComponents3.ToolButton {
                                            visible: Boolean(eventCard.modelData.join_link && eventCard.modelData.join_link !== "")
                                            Layout.minimumHeight: 44
                                            icon.name: "internet-services"
                                            text: i18n("Join Meeting")
                                            font.pixelSize: 12
                                            Accessible.name: text
                                            onClicked: {
                                                var link = eventCard.modelData.join_link;
                                                if (ThemeUtils.isValidUrl(link, false)) {
                                                    Qt.openUrlExternally(link);
                                                } else {
                                                    root.errorMessage = i18n("Invalid meeting link protocol.");
                                                }
                                            }
                                        }

                                        RowLayout {
                                            visible: Boolean(eventCard.modelData.location && eventCard.modelData.location !== "")
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Kirigami.Icon {
                                                source: "mark-location"
                                                Layout.preferredWidth: 14
                                                Layout.preferredHeight: 14
                                                color: root.subTextCol
                                            }
                                            PlasmaComponents3.Label {
                                                textFormat: Text.PlainText
                                                text: eventCard.modelData.location || ""
                                                font.family: root.fontFamily
                                                font.pixelSize: 12
                                                color: root.subTextCol
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        Flow {
                                            visible: Boolean(eventCard.modelData.attachments && eventCard.modelData.attachments.length > 0)
                                            Layout.fillWidth: true
                                            spacing: 4
                                            Repeater {
                                                model: eventCard.modelData.attachments || []
                                                delegate: PlasmaComponents3.ToolButton {
                                                    required property var modelData
                                                    property string attPath: (typeof modelData === "string") ? modelData : (modelData.path || "")
                                                    property string attName: (typeof modelData === "object" && modelData.name)
                                                        ? modelData.name : (attPath.substring(attPath.lastIndexOf("/") + 1) || i18n("File"))
                                                    Layout.minimumHeight: 44
                                                    icon.name: "mail-attachment"
                                                    text: attName
                                                    font.pixelSize: 12
                                                    Accessible.name: i18n("Open attachment %1", attName)
                                                    onClicked: {
                                                        if (attPath !== "") Qt.openUrlExternally("file://" + attPath);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            QQC2.AbstractButton {
                                id: earlierToggleBtn
                                objectName: "earlierTodayToggle"
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                visible: !root.isLoadingCache && eventsPaneContainer.dayPartition.earlier.length > 0
                                implicitHeight: 44
                                height: visible ? 44 : 0
                                hoverEnabled: true
                                activeFocusOnTab: true
                                focusPolicy: Qt.StrongFocus
                                Accessible.role: Accessible.Button
                                Accessible.name: eventsPaneContainer.showEarlierToday
                                    ? i18n("Hide earlier events from today (%1)", eventsPaneContainer.dayPartition.earlier.length)
                                    : i18n("Show earlier events from today (%1)", eventsPaneContainer.dayPartition.earlier.length)
                                Keys.onReturnPressed: function(event) {
                                    event.accepted = true;
                                    eventsPaneContainer.showEarlierToday = !eventsPaneContainer.showEarlierToday;
                                }
                                Keys.onEnterPressed: function(event) {
                                    event.accepted = true;
                                    eventsPaneContainer.showEarlierToday = !eventsPaneContainer.showEarlierToday;
                                }
                                Keys.onSpacePressed: function(event) {
                                    event.accepted = true;
                                    eventsPaneContainer.showEarlierToday = !eventsPaneContainer.showEarlierToday;
                                }
                                onClicked: eventsPaneContainer.showEarlierToday = !eventsPaneContainer.showEarlierToday

                                HoverHandler { cursorShape: Qt.PointingHandCursor }

                                background: Rectangle {
                                    radius: 6
                                    color: earlierToggleBtn.pressed
                                        ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.16)
                                        : (earlierToggleBtn.hovered
                                            ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.10)
                                            : Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.06))
                                    border.width: earlierToggleBtn.activeFocus ? 2 : 1
                                    border.color: earlierToggleBtn.activeFocus
                                        ? root.accentCol
                                        : Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.34)
                                }

                                contentItem: RowLayout {
                                    spacing: 6
                                    Item { Layout.fillWidth: true }
                                    Kirigami.Icon {
                                        source: eventsPaneContainer.showEarlierToday ? "go-up" : "go-down"
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        color: root.textCol
                                    }
                                    PlasmaComponents3.Label {
                                        textFormat: Text.PlainText
                                        text: eventsPaneContainer.showEarlierToday
                                            ? i18n("Hide earlier today (%1)", eventsPaneContainer.dayPartition.earlier.length)
                                            : i18n("Earlier today (%1)", eventsPaneContainer.dayPartition.earlier.length)
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: root.textCol
                                    }
                                    Item { Layout.fillWidth: true }
                                }
                            }
                        }
                    }
                }

                // Slide-over Event/Alarm Creator Drawer
                FocusScope {
                    id: creatorPanel
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width
                    x: root.creatorOpen ? 0 : -parent.width
                    z: 10
                    visible: root.creatorOpen || x > -parent.width

                    Keys.onEscapePressed: function(event) {
                        event.accepted = true;
                        root.closeCreator();
                    }

                    Behavior on x {
                        NumberAnimation {
                            duration: Kirigami.Units.longDuration > 0 ? 250 : 0
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: root.useCustom ? Qt.darker(root.bgCol, 1.15) : Kirigami.Theme.backgroundColor
                        radius: Math.min(8, Plasmoid.configuration.borderRadius)
                        border.color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.42)
                        border.width: 1
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.smallSpacing
                            visible: root.creatorOpen

                            RowLayout {
                                Layout.fillWidth: true
                                PlasmaComponents3.Label {
                                    textFormat: Text.PlainText
                                    text: root.creatorIsEdit
                                    ? ((root.creatorEditData && root.creatorEditData.source_type === "alarm") ? i18n("Edit Alarm") : i18n("Edit Event"))
                                        : i18n("New Event")
                                    font.family: root.fontFamily
                                    font.pixelSize: root.fontSection
                                    font.bold: true
                                    color: root.textCol
                                    Layout.fillWidth: true
                                }
                                PlasmaComponents3.ToolButton {
                                    implicitWidth: 44
                                    implicitHeight: 44
                                    icon.name: "dialog-close"
                                    Accessible.name: i18n("Close event editor")
                                    QQC2.ToolTip.text: i18n("Close (Esc)")
                                    QQC2.ToolTip.visible: hovered || activeFocus
                                    onClicked: root.closeCreator()
                                }
                            }

                            EventEditorForm {
                                id: creatorForm
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                targetStore: (root.creatorEditData && root.creatorEditData.source_type === "alarm") ? "alarms" : "local"
                                isEdit: root.creatorIsEdit
                                editData: root.creatorEditData
                                defaultDate: root.selectedDate
                                showBackButton: false
                                showSaveButton: true
                                accentCol: root.accentCol
                                textCol: root.textCol
                                subTextCol: root.subTextCol
                                bgCol: root.bgCol
                                fontFamily: root.fontFamily
                                useCustomTheme: root.useCustom
                                use24Hour: root.use24Hour
                                eventColorPalette: root.eventColorPalette

                                onSaveRequested: function(eventData) {
                                    root.saveEvent(eventData, root.creatorIsEdit);
                                    root.closeCreator();
                                }

                                Connections {
                                    target: root
                                    function onCreatorOpenChanged() {
                                        if (root.creatorOpen) {
                                            if (root.creatorIsEdit)
                                            creatorForm.prepareForEdit(root.creatorEditData);
                                            else
                                            creatorForm.prepareForNew(root.selectedDate);
                                            Qt.callLater(function() {
                                                creatorForm.focusInitialInput();
                                            });
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Body center divider
            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
            }

            // Right pane: Calendar grid
            Loader {
                Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 20)
                Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 23)
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: {
                    if (root.currentView === "months") return monthsGridComp;
                    if (root.currentView === "years")  return yearsGridComp;
                    return daysGridComp;
                }
            }
        }
    }

    // Days view component
    Component {
        id: daysGridComp
        ColumnLayout {
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: {
                        var days = [i18n("Sun"), i18n("Mon"), i18n("Tue"), i18n("Wed"), i18n("Thu"), i18n("Fri"), i18n("Sat")];
                        if (Plasmoid.configuration.firstDayOfWeek === 1) {
                            days = [i18n("Mon"), i18n("Tue"), i18n("Wed"), i18n("Thu"), i18n("Fri"), i18n("Sat"), i18n("Sun")];
                        }
                        return days;
                    }
                    delegate: Item {
                        required property string modelData
                        Layout.fillWidth: true
                        implicitHeight: 28
                        PlasmaComponents3.Label {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: modelData
                            font.family: root.fontFamily
                            font.pixelSize: root.fontBody
                            font.weight: Font.Medium
                            color: root.textCol
                            opacity: 0.9
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7
                rowSpacing: 2
                columnSpacing: 2

                Repeater {
                    model: 42
                    delegate: QQC2.AbstractButton {
                        id: dayCell
                        required property int index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 44

                        property date cellDate: root.computeCellDate(index)
                        property bool isCurrentMonth: cellDate.getMonth() === root.displayedMonth.getMonth()
                            && cellDate.getFullYear() === root.displayedMonth.getFullYear()
                        property bool isToday: {
                            var now = new Date();
                            return cellDate.getFullYear() === now.getFullYear()
                                && cellDate.getMonth() === now.getMonth()
                                && cellDate.getDate() === now.getDate();
                        }
                        property bool isSelected: cellDate.getFullYear() === root.selectedDate.getFullYear()
                            && cellDate.getMonth() === root.selectedDate.getMonth()
                            && cellDate.getDate() === root.selectedDate.getDate()

                        activeFocusOnTab: true
                        focusPolicy: Qt.StrongFocus
                        Accessible.role: Accessible.Button
                        Accessible.name: {
                            var label = Qt.formatDate(cellDate, "dddd, d MMMM yyyy");
                            if (isToday) label += ", " + i18n("Today");
                            if (isSelected) label += ", " + i18n("Selected");
                            return label;
                        }

                        Keys.onReturnPressed: function(event) {
                            event.accepted = true;
                            dayCell.clicked();
                        }
                        Keys.onEnterPressed: function(event) {
                            event.accepted = true;
                            dayCell.clicked();
                        }

                        onClicked: {
                            root.selectedDate = cellDate;
                            if (!isCurrentMonth) {
                                root.displayedMonth = new Date(cellDate.getFullYear(), cellDate.getMonth(), 1);
                            }
                        }

                        background: Rectangle {
                            radius: 6
                            color: dayCell.down
                            ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.28)
                                : (dayCell.isSelected
                                ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.22)
                                : (dayCell.hovered
                                ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.1)
                                : "transparent"))
                            border.width: dayCell.activeFocus ? 2 : (dayCell.isSelected || dayCell.isToday ? 2 : 0)
                            border.color: dayCell.activeFocus
                            ? root.textCol
                                : (dayCell.isSelected
                                ? root.accentCol
                                : (dayCell.isToday ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.72) : "transparent"))
                        }

                        contentItem: ColumnLayout {
                            spacing: 2

                            Item { Layout.fillHeight: true }

                            Row {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 2
                                Repeater {
                                    model: root.getEventDotsForDate(dayCell.cellDate)
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 5
                                        height: 5
                                        radius: 2
                                        color: modelData
                                    }
                                }
                            }

                            PlasmaComponents3.Label {
                                textFormat: Text.PlainText
                                text: dayCell.cellDate.getDate()
                                font.family: root.fontFamily
                                font.pixelSize: root.fontSection
                                font.bold: dayCell.isToday || dayCell.isSelected
                                color: dayCell.isCurrentMonth ? root.textCol : root.subTextCol
                                opacity: dayCell.isCurrentMonth ? 1.0 : 0.65
                                Layout.alignment: Qt.AlignHCenter
                            }

                            Item { Layout.fillHeight: true }
                        }

                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
            }
        }
    }

    // Months view component
    Component {
        id: monthsGridComp
        GridLayout {
            columns: 4
            rowSpacing: Kirigami.Units.smallSpacing
            columnSpacing: Kirigami.Units.smallSpacing

            Repeater {
                model: [
                    i18n("Jan"), i18n("Feb"), i18n("Mar"), i18n("Apr"),
                    i18n("May"), i18n("Jun"), i18n("Jul"), i18n("Aug"),
                    i18n("Sep"), i18n("Oct"), i18n("Nov"), i18n("Dec")
                ]
                delegate: QQC2.AbstractButton {
                    id: monthCell
                    required property string modelData
                    required property int index
                    readonly property bool isCurrent: index === new Date().getMonth()
                        && root.displayedMonth.getFullYear() === new Date().getFullYear()
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 44
                    activeFocusOnTab: true
                    focusPolicy: Qt.StrongFocus
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData + " " + root.displayedMonth.getFullYear()

                    Keys.onReturnPressed: function(event) {
                        event.accepted = true;
                        monthCell.clicked();
                    }
                    Keys.onEnterPressed: function(event) {
                        event.accepted = true;
                        monthCell.clicked();
                    }

                    onClicked: {
                        root.displayedMonth = new Date(root.displayedMonth.getFullYear(), index, 1);
                        root.currentView = "days";
                    }

                    background: Rectangle {
                        radius: 6
                        color: monthCell.down
                        ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.28)
                            : (monthCell.isCurrent
                            ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.2)
                            : (monthCell.hovered ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.1) : "transparent"))
                        border.width: monthCell.activeFocus ? 2 : (monthCell.isCurrent ? 1 : 0)
                        border.color: monthCell.activeFocus
                        ? root.textCol
                            : (monthCell.isCurrent ? root.accentCol : "transparent")
                    }

                    contentItem: PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: monthCell.modelData
                        font.family: root.fontFamily
                        font.pixelSize: root.fontSection
                        font.bold: monthCell.isCurrent
                        color: root.textCol
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }
    }

    // Years view component
    Component {
        id: yearsGridComp
        GridLayout {
            id: yearsGrid
            columns: 4
            rowSpacing: Kirigami.Units.smallSpacing
            columnSpacing: Kirigami.Units.smallSpacing

            property int baseYear: Math.floor(root.displayedMonth.getFullYear() / 12) * 12

            Repeater {
                model: 12
                delegate: QQC2.AbstractButton {
                    id: yearCell
                    required property int index
                    readonly property int yearVal: yearsGrid.baseYear + index
                    readonly property bool isCurrent: yearVal === new Date().getFullYear()
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 44
                    activeFocusOnTab: true
                    focusPolicy: Qt.StrongFocus
                    Accessible.role: Accessible.Button
                    Accessible.name: String(yearVal)

                    Keys.onReturnPressed: function(event) {
                        event.accepted = true;
                        yearCell.clicked();
                    }
                    Keys.onEnterPressed: function(event) {
                        event.accepted = true;
                        yearCell.clicked();
                    }

                    onClicked: {
                        root.displayedMonth = new Date(yearVal, root.displayedMonth.getMonth(), 1);
                        root.currentView = "months";
                    }

                    background: Rectangle {
                        radius: 6
                        color: yearCell.down
                        ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.28)
                            : (yearCell.isCurrent
                            ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.2)
                            : (yearCell.hovered ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.1) : "transparent"))
                        border.width: yearCell.activeFocus ? 2 : (yearCell.isCurrent ? 1 : 0)
                        border.color: yearCell.activeFocus
                        ? root.textCol
                            : (yearCell.isCurrent ? root.accentCol : "transparent")
                    }

                    contentItem: PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: yearCell.yearVal
                        font.family: root.fontFamily
                        font.pixelSize: root.fontSection
                        font.bold: yearCell.isCurrent
                        color: root.textCol
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }
    }

    // Delete recurring event confirmation dialog
    QQC2.Dialog {
        id: deleteRecurringDialog
        title: i18n("Delete Recurring Event")
        modal: true
        closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside
        anchors.centerIn: parent
        property string eventUid: ""
        property date eventDate: new Date()
        property string eventTarget: "local"

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: i18n("This is a recurring event. What do you want to delete?")
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                color: root.textCol
            }

            QQC2.Button {
                Layout.minimumHeight: 44
                text: i18n("Only this occurrence")
                Layout.fillWidth: true
                onClicked: {
                    root.deleteEvent(deleteRecurringDialog.eventUid, Qt.formatDate(deleteRecurringDialog.eventDate, "yyyy-MM-dd"), deleteRecurringDialog.eventTarget);
                    deleteRecurringDialog.close();
                }
            }

            QQC2.Button {
                Layout.minimumHeight: 44
                text: i18n("All occurrences")
                Layout.fillWidth: true
                onClicked: {
                    root.deleteEvent(deleteRecurringDialog.eventUid, "", deleteRecurringDialog.eventTarget);
                    deleteRecurringDialog.close();
                }
            }
        }

        footer: QQC2.DialogButtonBox {
            QQC2.Button {
                Layout.minimumHeight: 44
                text: i18n("Cancel")
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
            }
        }
    }
}
