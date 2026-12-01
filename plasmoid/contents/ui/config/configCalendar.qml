/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Calendar configuration page for Light Calendar.
 *  Manages ICS feeds and built-in calendars via ics_sync.py helper.
 */

import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as Plasma5Support
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

KCM.SimpleKCM {
    id: root

    property alias cfg_holidaysEnabled: holidaysEnabledCheck.checked
    property string cfg_holidaysRegion
    property alias cfg_astroEnabled: astroEnabledCheck.checked
    property alias cfg_astroLunarPhases: lunarPhasesCheck.checked
    property alias cfg_astroSeasons: astroSeasonsCheck.checked

    readonly property string helperPath: StandardPaths.writableLocation(StandardPaths.GenericDataLocation).toString().replace(/^file:\/\//, "") + "/lightcalendar/ics_sync.py"
    property string lastSyncStatus: i18n("Not synced yet")
    property bool syncing: false
    property bool loadingFeeds: true
    property string errorMessage: ""
    property var feedsData: []

    readonly property var presetColors: ThemeUtils.CATEGORY_PALETTE

    readonly property var holidayRegions: [
        { code: "in", label: i18n("India") },
        { code: "us", label: i18n("United States") },
        { code: "gb", label: i18n("United Kingdom") },
        { code: "de", label: i18n("Germany") },
        { code: "ca", label: i18n("Canada") },
        { code: "au", label: i18n("Australia") },
        { code: "jp", label: i18n("Japan") },
        { code: "fr", label: i18n("France") },
        { code: "br", label: i18n("Brazil") },
        { code: "mx", label: i18n("Mexico") },
        { code: "kr", label: i18n("South Korea") },
        { code: "it", label: i18n("Italy") },
        { code: "es", label: i18n("Spain") },
        { code: "nl", label: i18n("Netherlands") },
        { code: "se", label: i18n("Sweden") },
        { code: "no", label: i18n("Norway") },
        { code: "ru", label: i18n("Russia") }
    ]

    readonly property var refreshIntervals: [
        { label: i18n("Never (Manual)"), mins: 0 },
        { label: i18n("Every 15 mins"),  mins: 15 },
        { label: i18n("Every 30 mins"),  mins: 30 },
        { label: i18n("Every 1 hr"),     mins: 60 },
        { label: i18n("Every 6 hrs"),    mins: 360 },
        { label: i18n("Every 24 hrs"),   mins: 1440 }
    ]

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []

        onNewData: function(source, data) {
            disconnectSource(source);
            var stdout = (data["stdout"] || "").trim();
            var stderr = (data["stderr"] || "").trim();
            var exitCode = data["exit code"];

            if (source.indexOf(" sync") !== -1) {
                root.syncing = false;
            }
            if (source.indexOf("list-feeds") !== -1) {
                root.loadingFeeds = false;
            }

            if (exitCode !== 0) {
                root.errorMessage = stderr || i18n("Calendar helper command failed (exit %1).", exitCode);
                return;
            }

            root.errorMessage = "";
            if (source.indexOf("list-feeds") !== -1 || source.indexOf("add-feed") !== -1 || source.indexOf("update-feed") !== -1 || source.indexOf("remove-feed") !== -1) {
                parseFeedList(stdout);
            } else if (source.indexOf(" sync") !== -1) {
                root.lastSyncStatus = i18n("Last synced: %1", Qt.formatDateTime(new Date(), "hh:mm:ss AP"));
                refreshFeeds();
            }
        }

        function exec(cmd) {
            connectSource(cmd);
        }
    }

    function refreshFeeds() {
        root.loadingFeeds = true;
        executable.exec("python3 \"" + helperPath + "\" list-feeds --json");
    }

    function parseFeedList(jsonStr) {
        try {
            var feeds = JSON.parse(jsonStr);
            if (!Array.isArray(feeds)) {
                root.errorMessage = i18n("Unexpected response from calendar helper.");
                return;
            }
            root.feedsData = feeds;
        } catch (e) {
            root.errorMessage = i18n("Could not parse feed list from helper.");
        }
    }

    function syncAll() {
        root.syncing = true;
        root.errorMessage = "";
        var flags = "";
        flags += " --holidays-enabled " + (cfg_holidaysEnabled ? "1" : "0");
        flags += " --holidays-region " + cfg_holidaysRegion;
        flags += " --astro-enabled " + (cfg_astroEnabled ? "1" : "0");
        flags += " --astro-lunar " + (cfg_astroLunarPhases ? "1" : "0");
        flags += " --astro-seasons " + (cfg_astroSeasons ? "1" : "0");
        executable.exec("python3 \"" + helperPath + "\" sync" + flags);
    }

    function syncFeed(feedId) {
        root.errorMessage = "";
        executable.exec("python3 \"" + helperPath + "\" sync --feed-id " + JSON.stringify(feedId));
    }

    function updateFeedAutoMinutes(feedId, mins) {
        root.errorMessage = "";
        executable.exec("python3 \"" + helperPath + "\" update-feed --feed-id " + JSON.stringify(feedId) + " --auto-minutes " + mins);
    }

    function updateFeedNotifications(feedId, notifsArray) {
        root.errorMessage = "";
        executable.exec(
            "python3 \"" + helperPath + "\" update-feed --feed-id " + JSON.stringify(feedId)
            + " --notifications " + JSON.stringify(JSON.stringify(notifsArray))
        );
    }

    function removeFeed(feedId) {
        root.errorMessage = "";
        executable.exec("python3 \"" + helperPath + "\" remove-feed --feed-id " + JSON.stringify(feedId));
    }

    Component.onCompleted: {
        for (var i = 0; i < holidayRegions.length; i++) {
            if (holidayRegions[i].code === cfg_holidaysRegion) {
                regionCombo.currentIndex = i;
                break;
            }
        }
        refreshFeeds();
    }

    Kirigami.FormLayout {
        id: formLayout

        Kirigami.InlineMessage {
            Kirigami.FormData.label: ""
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
                    onTriggered: refreshFeeds()
                }
            ]
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Sync & Cache")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Manual sync:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "view-refresh"
                text: root.syncing ? i18n("Syncing...") : i18n("Sync All Calendars Now")
                enabled: !root.syncing
                Accessible.name: text
                onClicked: syncAll()
            }

            QQC2.BusyIndicator {
                visible: root.syncing
                running: root.syncing
                implicitWidth: 24
                implicitHeight: 24
            }

            QQC2.Label {
                text: root.lastSyncStatus
                color: Kirigami.Theme.disabledTextColor
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Built-In Calendars")
        }

        QQC2.CheckBox {
            id: holidaysEnabledCheck
            Kirigami.FormData.label: i18n("Holidays:")
            text: i18n("National Holidays")
        }

        QQC2.ComboBox {
            id: regionCombo
            Kirigami.FormData.label: i18n("Country / Region:")
            visible: cfg_holidaysEnabled
            model: {
                var labels = [];
                for (var i = 0; i < holidayRegions.length; i++)
                    labels.push(holidayRegions[i].label);
                return labels;
            }
            onActivated: function(index) {
                cfg_holidaysRegion = holidayRegions[index].code;
            }
        }

        QQC2.CheckBox {
            id: astroEnabledCheck
            Kirigami.FormData.label: i18n("Astronomy:")
            text: i18n("Astronomical Events Calendar")
        }

        QQC2.CheckBox {
            id: lunarPhasesCheck
            Kirigami.FormData.label: ""
            text: i18n("Lunar Phases")
            visible: cfg_astroEnabled
            leftPadding: Kirigami.Units.gridUnit
        }

        QQC2.CheckBox {
            id: astroSeasonsCheck
            Kirigami.FormData.label: ""
            text: i18n("Astronomical Seasons (Solstices & Equinoxes)")
            visible: cfg_astroEnabled
            leftPadding: Kirigami.Units.gridUnit
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("ICS Calendars")
        }

        RowLayout {
            Kirigami.FormData.label: ""
            spacing: Kirigami.Units.smallSpacing

            QQC2.BusyIndicator {
                visible: root.loadingFeeds
                running: root.loadingFeeds
                implicitWidth: 20
                implicitHeight: 20
            }

            QQC2.Label {
                text: root.loadingFeeds
                    ? i18n("Loading calendars...")
                    : (root.feedsData.length === 0 ? i18n("No ICS calendars configured.") : i18n("%1 calendar(s)", root.feedsData.length))
                color: Kirigami.Theme.disabledTextColor
            }
        }

        ColumnLayout {
            Kirigami.FormData.label: ""
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: root.feedsData

                delegate: Kirigami.AbstractCard {
                    id: feedCard
                    required property var modelData
                    Layout.fillWidth: true

                    property var localNotifs: (modelData.notifications && Array.isArray(modelData.notifications))
                        ? modelData.notifications.slice()
                        : []

                    contentItem: ColumnLayout {
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            spacing: Kirigami.Units.smallSpacing

                            Rectangle {
                                width: Kirigami.Units.gridUnit
                                height: Kirigami.Units.gridUnit
                                radius: 4
                                color: feedCard.modelData.color || "#3daee9"
                                border.width: 1
                                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.4)
                            }

                            QQC2.Label {
                                text: feedCard.modelData.name || i18n("Unnamed")
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            QQC2.Label {
                                text: {
                                    var parts = [];
                                    if (feedCard.modelData.last_sync) parts.push(feedCard.modelData.last_sync);
                                    if (feedCard.modelData.event_count !== null && feedCard.modelData.event_count !== undefined) {
                                        parts.push(i18n("%1 events", feedCard.modelData.event_count));
                                    }
                                    return parts.length > 0 ? parts.join(" | ") : i18n("Never synced");
                                }
                                color: Kirigami.Theme.disabledTextColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                            }

                            QQC2.ComboBox {
                                id: feedRefreshCombo
                                model: {
                                    var labels = [];
                                    for (var i = 0; i < root.refreshIntervals.length; i++)
                                        labels.push(root.refreshIntervals[i].label);
                                    return labels;
                                }
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                                Accessible.name: i18n("Auto-refresh interval for %1", feedCard.modelData.name || "")
                                currentIndex: {
                                    var mins = Number(feedCard.modelData.auto_minutes || 0);
                                    for (var j = 0; j < root.refreshIntervals.length; j++) {
                                        if (root.refreshIntervals[j].mins === mins) return j;
                                    }
                                    return 0;
                                }
                                onActivated: function(idx) {
                                    updateFeedAutoMinutes(feedCard.modelData.id, root.refreshIntervals[idx].mins);
                                }
                            }

                            QQC2.ToolButton {
                                implicitWidth: 44
                                implicitHeight: 44
                                icon.name: "view-refresh"
                                Accessible.name: i18n("Refresh %1", feedCard.modelData.name || "")
                                QQC2.ToolTip.text: i18n("Refresh this calendar")
                                QQC2.ToolTip.visible: hovered || activeFocus
                                onClicked: syncFeed(feedCard.modelData.id)
                            }

                            QQC2.ToolButton {
                                id: notifBtn
                                implicitWidth: 44
                                implicitHeight: 44
                                icon.name: "notifications"
                                checkable: true
                                Accessible.name: i18n("Edit notifications for %1", feedCard.modelData.name || "")
                                QQC2.ToolTip.text: i18n("Notifications")
                                QQC2.ToolTip.visible: hovered || activeFocus
                            }

                            QQC2.ToolButton {
                                implicitWidth: 44
                                implicitHeight: 44
                                icon.name: "edit-delete-remove"
                                Accessible.name: i18n("Remove %1", feedCard.modelData.name || "")
                                QQC2.ToolTip.text: i18n("Remove this calendar")
                                QQC2.ToolTip.visible: hovered || activeFocus
                                onClicked: removeFeed(feedCard.modelData.id)
                            }
                        }

                        QQC2.Label {
                            visible: Boolean(feedCard.modelData.error && feedCard.modelData.error !== "")
                            text: i18n("Sync error: %1", feedCard.modelData.error || "")
                            color: Kirigami.Theme.negativeTextColor
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        ColumnLayout {
                            visible: notifBtn.checked
                            Layout.fillWidth: true
                            Layout.leftMargin: Kirigami.Units.gridUnit * 2
                            spacing: Kirigami.Units.smallSpacing

                            QQC2.Label {
                                text: i18n("Default reminder minutes before events:")
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                color: Kirigami.Theme.disabledTextColor
                            }

                            Repeater {
                                model: feedCard.localNotifs
                                delegate: RowLayout {
                                    required property int index
                                    required property int modelData
                                    spacing: Kirigami.Units.smallSpacing

                                    QQC2.SpinBox {
                                        from: 0
                                        to: 10080
                                        value: modelData
                                        Accessible.name: i18n("Reminder offset in minutes")
                                        onValueModified: {
                                            var next = feedCard.localNotifs.slice();
                                            next[index] = value;
                                            feedCard.localNotifs = next;
                                        }
                                    }
                                    QQC2.Label { text: i18n("minutes before") }
                                    QQC2.ToolButton {
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        icon.name: "edit-delete-remove"
                                        Accessible.name: i18n("Remove reminder")
                                        QQC2.ToolTip.text: i18n("Remove reminder")
                                        QQC2.ToolTip.visible: hovered || activeFocus
                                        onClicked: {
                                            var next = feedCard.localNotifs.slice();
                                            next.splice(index, 1);
                                            feedCard.localNotifs = next;
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                spacing: Kirigami.Units.smallSpacing

                                QQC2.Button {
                                    Layout.minimumHeight: 44
                                    text: i18n("Add Notification")
                                    icon.name: "list-add"
                                    onClicked: {
                                        var next = feedCard.localNotifs.slice();
                                        next.push(15);
                                        feedCard.localNotifs = next;
                                    }
                                }

                                QQC2.Button {
                                    Layout.minimumHeight: 44
                                    text: i18n("Save Notifications")
                                    icon.name: "document-save"
                                    highlighted: true
                                    onClicked: {
                                        updateFeedNotifications(feedCard.modelData.id, feedCard.localNotifs);
                                        notifBtn.checked = false;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Add Calendar")
        }

        QQC2.TextField {
            id: newFeedName
            Kirigami.FormData.label: i18n("Calendar name:")
            placeholderText: i18n("e.g., Work Calendar")
            Layout.fillWidth: true
            Accessible.name: i18n("New calendar name")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("ICS URL / File:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.TextField {
                id: newFeedUrl
                placeholderText: "https://calendar.example.com/feed.ics"
                Layout.fillWidth: true
                Accessible.name: i18n("ICS feed URL or local file path")
            }
            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "document-open"
                text: i18n("Local File")
                onClicked: localIcsDialog.open()
            }
            FileDialog {
                id: localIcsDialog
                title: i18n("Choose Local .ics File")
                nameFilters: [i18n("iCalendar files (*.ics)")]
                onAccepted: {
                    newFeedUrl.text = selectedFile.toString().replace("file://", "");
                }
            }
        }

        RowLayout {
            id: newColorRow
            Kirigami.FormData.label: i18n("Color:")
            spacing: 2

            property string selectedNewColor: presetColors[0]

            Repeater {
                model: presetColors
                delegate: ColorSwatchButton {
                    required property string modelData
                    swatchColor: modelData
                    selected: newColorRow.selectedNewColor.toLowerCase() === modelData.toLowerCase()
                    accessibleLabel: i18n("Select calendar color %1", modelData)
                    onClicked: newColorRow.selectedNewColor = modelData
                }
            }

            ColorSwatchButton {
                customPicker: true
                accessibleLabel: i18n("Choose custom calendar color")
                onClicked: newColorDialog.open()
            }

            ColorDialog {
                id: newColorDialog
                title: i18n("Custom Color")
                selectedColor: newColorRow.selectedNewColor
                onAccepted: {
                    newColorRow.selectedNewColor = selectedColor.toString();
                }
            }
        }

        QQC2.ComboBox {
            id: newFeedRefreshCombo
            Kirigami.FormData.label: i18n("Auto-refresh:")
            model: {
                var labels = [];
                for (var i = 0; i < refreshIntervals.length; i++)
                    labels.push(refreshIntervals[i].label);
                return labels;
            }
        }

        ColumnLayout {
            Kirigami.FormData.label: i18n("Default notifications:")
            spacing: Kirigami.Units.smallSpacing

            ListModel { id: newNotifModel }

            Repeater {
                model: newNotifModel
                delegate: RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.SpinBox {
                        from: 0
                        to: 10080
                        value: model.minutes
                        Accessible.name: i18n("Default reminder offset in minutes")
                        onValueModified: newNotifModel.setProperty(index, "minutes", value)
                    }
                    QQC2.Label { text: i18n("minutes before") }
                    QQC2.ToolButton {
                        implicitWidth: 44
                        implicitHeight: 44
                        icon.name: "edit-delete-remove"
                        Accessible.name: i18n("Remove default notification")
                        QQC2.ToolTip.text: i18n("Remove")
                        QQC2.ToolTip.visible: hovered || activeFocus
                        onClicked: newNotifModel.remove(index)
                    }
                }
            }

            QQC2.Button {
                Layout.minimumHeight: 44
                text: i18n("Add Notification")
                icon.name: "list-add"
                onClicked: newNotifModel.append({ minutes: 15 })
            }
        }

        QQC2.Button {
            Kirigami.FormData.label: ""
            Layout.minimumHeight: 44
            icon.name: "list-add"
            text: i18n("Add Calendar")
            enabled: newFeedName.text.trim().length > 0 && newFeedUrl.text.trim().length > 0
            Accessible.name: text

            onClicked: {
                var rawUrl = newFeedUrl.text.trim();
                if (!ThemeUtils.isValidUrl(rawUrl, true)) {
                    root.errorMessage = i18n("Enter an https://, http://, file:// URL, or local .ics path.");
                    return;
                }
                root.errorMessage = "";

                var color = newColorRow.selectedNewColor || presetColors[0];
                var autoMinutes = refreshIntervals[newFeedRefreshCombo.currentIndex].mins;

                var notifs = [];
                for (var i = 0; i < newNotifModel.count; i++) {
                    notifs.push(newNotifModel.get(i).minutes);
                }

                var cmd = "python3 \"" + helperPath + "\" add-feed"
                    + " --name " + JSON.stringify(newFeedName.text.trim())
                    + " --url " + JSON.stringify(rawUrl)
                    + " --color " + JSON.stringify(color)
                    + " --auto-minutes " + autoMinutes;

                if (notifs.length > 0) {
                    cmd += " --notifications " + JSON.stringify(JSON.stringify(notifs));
                }

                executable.exec(cmd);

                newFeedName.text = "";
                newFeedUrl.text = "";
                newNotifModel.clear();
                newFeedRefreshCombo.currentIndex = 0;
            }
        }
    }
}
