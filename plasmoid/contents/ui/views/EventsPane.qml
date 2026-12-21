/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Left-pane events list view (including active Pomodoro & countdown strips) for Light Calendar.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

Item {
    id: eventsPane

    required property var root

    property string confirmingDeleteKey: ""
    property bool showEarlierToday: false
    readonly property int currentMinuteBucket: {
        var _t = root.clockTick;
        return Math.floor(Date.now() / 60000);
    }
    readonly property var dayPartition: {
        var _rev = root.eventsRevision;
        var _min = currentMinuteBucket;
        var all = root.eventsForDate(root.selectedDate);
        if (!root.isSameLocalDay(root.selectedDate, root.currentTodayDate())) {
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

    readonly property string emptyDayMessage: dayPartition.earlier.length > 0
        ? i18n("No upcoming events today")
        : i18n("No events for this day")

    component ClockStripCard: Rectangle {
        id: stripCard
        property string iconName: ""
        property string titleText: ""
        property string countdownText: ""
        property string buttonAccessible: ""
        property string toggleIcon: "media-playback-pause"
        property string toggleAccessible: ""
        property string toggleTooltip: ""
        property string removeAccessible: ""
        property string removeTooltip: ""

        signal opened()
        signal toggled()
        signal removed()

        Layout.fillWidth: true
        implicitHeight: Math.max(48, stripRow.implicitHeight + 8)
        radius: 6
        color: Qt.rgba(eventsPane.root.accentCol.r, eventsPane.root.accentCol.g, eventsPane.root.accentCol.b, 0.16)
        border.color: Qt.rgba(eventsPane.root.accentCol.r, eventsPane.root.accentCol.g, eventsPane.root.accentCol.b, 0.65)
        border.width: 1

        RowLayout {
            id: stripRow
            anchors.fill: parent
            anchors.margins: 4
            spacing: 4

            ThemedButtonBase {
                id: stripMainBtn
                theme: eventsPane.root
                cornerRadius: 4
                Layout.fillWidth: true
                implicitHeight: Math.max(40, stripBodyRow.implicitHeight + 8)
                Accessible.name: stripCard.buttonAccessible
                bgColor: stripMainBtn.hovered
                    ? Qt.rgba(eventsPane.root.textCol.r, eventsPane.root.textCol.g, eventsPane.root.textCol.b, 0.08)
                    : "transparent"
                borderWidth: stripMainBtn.activeFocus ? 2 : 0
                borderColor: eventsPane.root.textCol
                onClicked: stripCard.opened()

                contentItem: RowLayout {
                    id: stripBodyRow
                    spacing: 6

                    Kirigami.Icon {
                        source: stripCard.iconName
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        color: eventsPane.root.accentCol
                    }

                    PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: stripCard.titleText
                        font.family: eventsPane.root.fontFamily
                        font.pixelSize: eventsPane.root.fontMeta
                        color: eventsPane.root.textCol
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: stripCard.countdownText
                        font.family: "monospace"
                        font.pixelSize: eventsPane.root.fontMeta
                        font.bold: true
                        color: eventsPane.root.accentCol
                    }
                }
            }

            IconButton {
                icon.name: stripCard.toggleIcon
                icon.width: 14
                icon.height: 14
                tooltipText: stripCard.toggleTooltip
                Accessible.name: stripCard.toggleAccessible
                onClicked: stripCard.toggled()
            }

            IconButton {
                icon.name: "edit-delete"
                icon.width: 14
                icon.height: 14
                tooltipText: stripCard.removeTooltip
                Accessible.name: stripCard.removeAccessible
                onClicked: stripCard.removed()
            }
        }
    }

    Connections {
        target: eventsPane.root
        function onSelectedDateChanged() {
            eventsPane.showEarlierToday = false;
            eventsPane.confirmingDeleteKey = "";
        }
        function onExpandedChanged() {
            if (!eventsPane.root.expanded) {
                eventsPane.showEarlierToday = false;
                eventsPane.confirmingDeleteKey = "";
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

        ClockStripCard {
            visible: root.pomodoroStatus !== "idle"
            iconName: "view-calendar-time-spent"
            titleText: root.pomodoroPhase === "focus"
                ? i18n("Pomodoro Focus")
                : (root.pomodoroPhase === "short_break" ? i18n("Short Break") : i18n("Long Break"))
            countdownText: {
                var _tick = root.clockTick;
                var rem = (root.pomodoroStatus === "running" && root.pomodoroEndEpochMs > 0)
                    ? Math.max(0, root.pomodoroEndEpochMs - Date.now())
                    : Math.max(0, root.pomodoroRemainingMs);
                return ThemeUtils.formatCountdownMs(rem, true);
            }
            buttonAccessible: i18n("Open Pomodoro timer")
            toggleIcon: root.pomodoroStatus === "running" ? "media-playback-pause" : "media-playback-start"
            toggleAccessible: root.pomodoroStatus === "running" ? i18n("Pause Pomodoro") : i18n("Resume Pomodoro")
            toggleTooltip: toggleAccessible
            removeAccessible: i18n("Reset Pomodoro")
            removeTooltip: removeAccessible
            onOpened: root.leftPaneMode = "pomodoro"
            onToggled: root.pomodoroStatus === "running" ? root.pausePomodoro() : root.startOrResumePomodoro()
            onRemoved: root.resetPomodoro()
        }

        Repeater {
            model: root.activeTimers.filter(function(t) { return t.status === "running"; })
            delegate: ClockStripCard {
                required property var modelData
                iconName: "chronometer"
                titleText: modelData.label || i18n("Timer")
                countdownText: {
                    var _tick = root.clockTick;
                    if (!modelData.end_epoch_ms) return "";
                    var rem = modelData.end_epoch_ms - Date.now();
                    return rem <= 0 ? i18n("Done") : ThemeUtils.formatCountdownMs(rem, false);
                }
                buttonAccessible: i18n("Open active timer %1", modelData.label || i18n("Timer"))
                toggleIcon: "media-playback-pause"
                toggleAccessible: i18n("Pause timer %1", modelData.label || "")
                toggleTooltip: i18n("Pause timer")
                removeAccessible: i18n("Remove timer %1", modelData.label || "")
                removeTooltip: i18n("Remove timer")
                onOpened: root.leftPaneMode = "timer"
                onToggled: root.toggleTimerPause(modelData.id, true)
                onRemoved: root.removeTimer(modelData.id)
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
            text: eventsPane.emptyDayMessage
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
        text: eventsPane.emptyDayMessage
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
        model: eventsPane.displayedEvents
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
            readonly property string cardTarget: (eventCard.sourceKind === "alarm") ? "alarms" : "local"
            readonly property string cardMasterUid: eventCard.modelData.master_uid || eventCard.modelData.uid || ""
            readonly property string cardDeleteKey: cardTarget + ":" + cardMasterUid + ":" + Qt.formatDate(root.selectedDate, "yyyy-MM-dd")
            readonly property bool isConfirmingDelete: eventsPane.confirmingDeleteKey !== "" && eventsPane.confirmingDeleteKey === cardDeleteKey
            readonly property bool isEarlier: {
                var _m = eventsPane.currentMinuteBucket;
                if (!root.isSameLocalDay(root.selectedDate, root.currentTodayDate())) return false;
                if (!modelData.start_utc || Boolean(modelData.is_all_day || modelData.all_day)) return false;
                var endEpoch = (modelData.end_utc && modelData.end_utc > modelData.start_utc)
                    ? modelData.end_utc
                    : (modelData.start_utc + 60);
                return (_m * 60) >= endEpoch;
            }

            color: isEarlier
                ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.05)
                : (sourceKind === "astronomical"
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

                    IconButton {
                        visible: eventCard.sourceKind === "local" || eventCard.sourceKind === "alarm"
                        icon.name: "document-edit"
                        icon.width: 14
                        icon.height: 14
                        tooltipText: i18n("Edit")
                        Accessible.name: i18n("Edit %1", eventCard.modelData.title || i18n("event"))
                        onClicked: root.openEventEditor(true, eventCard.modelData)
                    }

                    IconButton {
                        visible: eventCard.sourceKind === "local" || eventCard.sourceKind === "alarm"
                        icon.name: "edit-delete"
                        icon.width: 14
                        icon.height: 14
                        tooltipText: i18n("Delete")
                        Accessible.name: i18n("Delete %1", eventCard.modelData.title || i18n("event"))
                        onClicked: {
                            var isRep = Boolean(eventCard.modelData.repeats || (eventCard.modelData.rrule && eventCard.modelData.rrule !== ""));
                            if (isRep) {
                                eventsPane.confirmingDeleteKey = eventCard.isConfirmingDelete ? "" : eventCard.cardDeleteKey;
                            } else {
                                root.deleteEvent(eventCard.cardMasterUid, "", eventCard.cardTarget);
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

                ColumnLayout {
                    visible: eventCard.isConfirmingDelete
                    Layout.fillWidth: true
                    spacing: 4

                    PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: i18n("Delete recurring event:")
                        font.family: root.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.textCol
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        ActionButton {
                            Layout.fillWidth: true
                            Layout.minimumHeight: 36
                            variant: "subtle"
                            theme: eventsPane.root
                            text: i18n("Only this")
                            Accessible.name: i18n("Delete only this occurrence")
                            onClicked: {
                                root.deleteEvent(eventCard.cardMasterUid, Qt.formatDate(root.selectedDate, "yyyy-MM-dd"), eventCard.cardTarget);
                                eventsPane.confirmingDeleteKey = "";
                            }
                        }

                        ActionButton {
                            Layout.fillWidth: true
                            variant: "secondary"
                            theme: eventsPane.root
                            accentColor: ThemeUtils.dangerColor(Boolean(root.useCustom), root.bgCol, Kirigami.Theme.negativeTextColor)
                            text: i18n("All")
                            Accessible.name: i18n("Delete all occurrences")
                            onClicked: {
                                root.deleteEvent(eventCard.cardMasterUid, "", eventCard.cardTarget);
                                eventsPane.confirmingDeleteKey = "";
                            }
                        }

                        ActionButton {
                            Layout.fillWidth: true
                            Layout.minimumHeight: 36
                            variant: "subtle"
                            theme: eventsPane.root
                            text: i18n("Cancel")
                            Accessible.name: i18n("Cancel recurring event deletion")
                            onClicked: eventsPane.confirmingDeleteKey = ""
                        }
                    }
                }
            }
        }
    }

    ThemedButtonBase {
        id: earlierToggleBtn
        objectName: "earlierTodayToggle"
        theme: eventsPane.root
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: !root.isLoadingCache && eventsPane.dayPartition.earlier.length > 0
        implicitHeight: 44
        height: visible ? 44 : 0
        hoverEnabled: true
        Accessible.name: eventsPane.showEarlierToday
            ? i18n("Hide earlier events from today (%1)", eventsPane.dayPartition.earlier.length)
            : i18n("Show earlier events from today (%1)", eventsPane.dayPartition.earlier.length)
        Keys.onSpacePressed: function(event) {
            event.accepted = true;
            eventsPane.showEarlierToday = !eventsPane.showEarlierToday;
        }
        onClicked: eventsPane.showEarlierToday = !eventsPane.showEarlierToday

        bgColor: earlierToggleBtn.down
            ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.16)
            : (earlierToggleBtn.hovered
                ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.10)
                : Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.06))
        borderColor: earlierToggleBtn.activeFocus
            ? root.accentCol
            : Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.34)

        contentItem: RowLayout {
            spacing: 6
            Item { Layout.fillWidth: true }
            Kirigami.Icon {
                source: eventsPane.showEarlierToday ? "go-up" : "go-down"
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                color: root.textCol
            }
            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: eventsPane.showEarlierToday
                    ? i18n("Hide earlier today (%1)", eventsPane.dayPartition.earlier.length)
                    : i18n("Earlier today (%1)", eventsPane.dayPartition.earlier.length)
                font.family: root.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: root.textCol
            }
            Item { Layout.fillWidth: true }
        }
    }
}
