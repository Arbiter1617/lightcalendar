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

    property alias cfg_astroEnabled: astroEnabledCheck.checked
    property alias cfg_astroLunarPhases: lunarPhasesCheck.checked
    property alias cfg_astroSeasons: astroSeasonsCheck.checked
    property alias cfg_notificationSoundEnabled: soundEnabledCheck.checked
    property alias cfg_notificationDirectSound: directSoundCheck.checked
    property string cfg_notificationCustomSound

    readonly property string dataDir: StandardPaths.writableLocation(StandardPaths.GenericDataLocation).toString().replace(/^file:\/\//, "") + "/lightcalendar"
    readonly property string helperPath: dataDir + "/ics_sync.py"
    property bool alive: true
    property string lastSyncStatus: i18n("Not synced yet")
    property string testNotifStatus: ""
    property bool syncing: false
    property bool loadingFeeds: true
    property string errorMessage: ""
    property var feedsData: []

    Component.onDestruction: {
        root.alive = false;
        if (localIcsDialog.visible) localIcsDialog.close();
        if (newColorDialog.visible) newColorDialog.close();
        if (customSoundDialog.visible) customSoundDialog.close();
        var active = executable.connectedSources ? executable.connectedSources.slice() : [];
        for (var i = 0; i < active.length; i++) {
            executable.disconnectSource(active[i]);
        }
    }

    FileDialog {
        id: localIcsDialog
        title: i18n("Choose Local .ics File")
        nameFilters: [i18n("iCalendar files (*.ics)")]
        onAccepted: {
            newFeedUrl.text = selectedFile.toString().replace("file://", "");
        }
    }

    FileDialog {
        id: customSoundDialog
        title: i18n("Choose Custom Notification Sound")
        nameFilters: [
            i18n("Audio files (*.wav *.ogg *.oga *.mp3 *.flac *.opus *.m4a)"),
            i18n("All files (*)")
        ]
        onAccepted: {
            cfg_notificationCustomSound = selectedFile.toString().replace(/^file:\/\//, "");
        }
    }

    ColorDialog {
        id: newColorDialog
        title: i18n("Custom Color")
        selectedColor: newColorRow.selectedNewColor
        onAccepted: {
            newColorRow.selectedNewColor = selectedColor.toString();
        }
    }

    readonly property var presetColors: ThemeUtils.CATEGORY_PALETTE

    readonly property var holidayRegions: [
        { code: "none", label: i18n("None") },
        { code: "auto", label: i18n("Auto (From Timezone)") },
        { code: "in", label: i18n("India") },
        { code: "cn", label: i18n("China") },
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
        property var pendingTags: ({})

        onNewData: function(source, data) {
            var tag = pendingTags[source] || "";
            delete pendingTags[source];
            disconnectSource(source);
            if (!root.alive) return;
            var stdout = (data["stdout"] || "").trim();
            var stderr = (data["stderr"] || "").trim();
            var exitCode = data["exit code"];

            if (tag === "sync" || tag === "add-feed") {
                root.syncing = false;
            }
            if (tag === "list-feeds") {
                root.loadingFeeds = false;
            }

            if (exitCode !== 0) {
                root.errorMessage = stderr || i18n("Calendar helper command failed (exit %1).", exitCode);
                return;
            }

            root.errorMessage = "";
            if (tag === "add-feed" || tag === "list-feeds" || tag === "update-feed" || tag === "remove-feed") {
                parseFeedList(stdout);
                if (tag === "add-feed") {
                    root.lastSyncStatus = i18n("Last synced: %1", Qt.formatDateTime(new Date(), "hh:mm:ss AP"));
                }
            } else if (tag === "sync") {
                root.lastSyncStatus = i18n("Last synced: %1", Qt.formatDateTime(new Date(), "hh:mm:ss AP"));
                refreshFeeds();
            } else if (tag === "test-notif") {
                root.testNotifStatus = i18n("Test sent at %1", Qt.formatDateTime(new Date(), "hh:mm:ss AP"));
            }
        }

        function execTagged(tag, cmd) {
            if (root.alive) {
                pendingTags[cmd] = tag;
                connectSource(cmd);
            }
        }
    }

    function builtInSyncFlags() {
        var flags = "";
        flags += " --astro-enabled " + (cfg_astroEnabled ? "1" : "0");
        flags += " --astro-lunar " + (cfg_astroLunarPhases ? "1" : "0");
        flags += " --astro-seasons " + (cfg_astroSeasons ? "1" : "0");
        return flags;
    }

    function addHolidayPreset(code) {
        if (!code || code === "none") return;
        root.syncing = true;
        root.errorMessage = "";
        executable.execTagged("add-feed", "python3 \"" + helperPath + "\" add-holiday-feed --region " + code);
    }

    function refreshFeeds() {
        root.loadingFeeds = true;
        executable.execTagged("list-feeds", "python3 \"" + helperPath + "\" list-feeds --json");
    }

    function parseFeedList(jsonStr) {
        try {
            var parsed = JSON.parse(jsonStr);
            var feeds = Array.isArray(parsed)
                ? parsed
                : (parsed && Array.isArray(parsed.feeds) ? parsed.feeds : null);
            if (!feeds) {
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
        executable.execTagged("sync", "python3 \"" + helperPath + "\" sync" + builtInSyncFlags());
    }

    function syncFeed(feedId) {
        root.syncing = true;
        root.errorMessage = "";
        executable.execTagged(
            "sync",
            "python3 \"" + helperPath + "\" sync --feed-id " + JSON.stringify(feedId) + builtInSyncFlags()
        );
    }

    function updateFeedAutoMinutes(feedId, mins) {
        root.errorMessage = "";
        executable.execTagged(
            "update-feed",
            "python3 \"" + helperPath + "\" update-feed --feed-id " + JSON.stringify(feedId) + " --auto-minutes " + mins
        );
    }

    function updateFeedNotifications(feedId, notifsArray) {
        root.errorMessage = "";
        executable.execTagged(
            "update-feed",
            "python3 \"" + helperPath + "\" update-feed --feed-id " + JSON.stringify(feedId)
            + " --notifications-b64 " + ThemeUtils.toBase64(JSON.stringify(notifsArray))
        );
    }

    function removeFeed(feedId) {
        root.errorMessage = "";
        executable.execTagged("remove-feed", "python3 \"" + helperPath + "\" remove-feed --feed-id " + JSON.stringify(feedId));
    }

    Component.onCompleted: refreshFeeds()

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

        QQC2.Button {
            Kirigami.FormData.label: i18n("Local data:")
            Layout.minimumHeight: 44
            icon.name: "folder-open"
            text: i18n("Open Local Cache & Config Folder")
            Accessible.name: text
            onClicked: Qt.openUrlExternally("file://" + root.dataDir)
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Notifications & Sound")
        }

        QQC2.CheckBox {
            id: soundEnabledCheck
            Kirigami.FormData.label: i18n("Sound ping:")
            text: i18n("Play sound for reminders, alarms, timers, and Pomodoro")
        }

        QQC2.CheckBox {
            id: directSoundCheck
            Kirigami.FormData.label: ""
            text: i18n("Use direct system audio playback (pw-play / paplay)")
            enabled: soundEnabledCheck.checked
        }

        QQC2.Label {
            Kirigami.FormData.label: ""
            text: i18n("Enable direct playback if desktop notification popups appear without sound on your theme.")
            color: Kirigami.Theme.disabledTextColor
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Custom sound:")
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            enabled: soundEnabledCheck.checked

            QQC2.TextField {
                id: customSoundField
                Layout.fillWidth: true
                readOnly: true
                text: cfg_notificationCustomSound
                placeholderText: i18n("System default alert sound")
                Accessible.name: i18n("Custom notification sound file")
            }

            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "document-open"
                text: i18n("Browse...")
                Accessible.name: i18n("Choose custom notification sound file")
                onClicked: customSoundDialog.open()
            }

            KcmIconButton {
                icon.name: "edit-clear"
                enabled: soundEnabledCheck.checked && cfg_notificationCustomSound !== ""
                tooltipText: i18n("Use default sound")
                Accessible.name: i18n("Clear custom notification sound")
                onClicked: cfg_notificationCustomSound = ""
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Test:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "audio-volume-high"
                text: i18n("Test Notification & Sound")
                Accessible.name: text
                onClicked: {
                    root.errorMessage = "";
                    var cmd = "python3 \"" + helperPath + "\" test-notification";
                    if (!soundEnabledCheck.checked) {
                        cmd += " --no-sound";
                    } else {
                        if (directSoundCheck.checked) {
                            cmd += " --direct-sound";
                        }
                        var customPath = (cfg_notificationCustomSound || "").trim();
                        if (customPath !== "") {
                            cmd += " --custom-sound-b64 " + ThemeUtils.toBase64(customPath);
                        }
                    }
                    executable.execTagged("test-notif", cmd);
                }
            }

            QQC2.Label {
                text: root.testNotifStatus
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

                delegate: FeedCard {
                    refreshIntervals: root.refreshIntervals
                    onAutoMinutesChanged: function(feedId, mins) { updateFeedAutoMinutes(feedId, mins); }
                    onSyncRequested: function(feedId) { syncFeed(feedId); }
                    onNotificationsSaved: function(feedId, notifsArray) { updateFeedNotifications(feedId, notifsArray); }
                    onRemoveRequested: function(feedId) { removeFeed(feedId); }
                }
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Add Calendar")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Public holidays:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.ComboBox {
                id: holidayPresetCombo
                Layout.fillWidth: true
                model: {
                    var labels = [];
                    for (var i = 0; i < holidayRegions.length; i++)
                        labels.push(holidayRegions[i].label);
                    return labels;
                }
                Accessible.name: i18n("Select country for Google Public Holidays preset")
            }

            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "list-add"
                text: i18n("Add Holiday Feed")
                enabled: !root.syncing
                    && holidayPresetCombo.currentIndex >= 0
                    && holidayRegions[holidayPresetCombo.currentIndex].code !== "none"
                Accessible.name: text
                onClicked: {
                    if (holidayPresetCombo.currentIndex >= 0)
                        addHolidayPreset(holidayRegions[holidayPresetCombo.currentIndex].code);
                }
            }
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
                placeholderText: "https://calendar.google.com/calendar/ical/.../basic.ics"
                Layout.fillWidth: true
                Accessible.name: i18n("ICS feed URL or local file path")
            }
            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "document-open"
                text: i18n("Local File")
                onClicked: localIcsDialog.open()
            }
        }

        QQC2.Label {
            Kirigami.FormData.label: ""
            text: i18n("Supports https://, http://, webcal://, or local .ics files. For private Google Calendars, copy the 'Secret address in iCal format' from Google Calendar settings.")
            color: Kirigami.Theme.disabledTextColor
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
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
                onClicked: {
                    newColorDialog.selectedColor = newColorRow.selectedNewColor;
                    newColorDialog.open();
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
                    KcmIconButton {
                        icon.name: "edit-delete-remove"
                        tooltipText: i18n("Remove")
                        Accessible.name: i18n("Remove default notification")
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
            enabled: !root.syncing && newFeedName.text.trim().length > 0 && newFeedUrl.text.trim().length > 0
            Accessible.name: text

            onClicked: {
                var rawUrl = newFeedUrl.text.trim();
                if (!ThemeUtils.isValidUrl(rawUrl, true)) {
                    root.errorMessage = i18n("Enter an https://, http://, webcal://, file:// URL, or local .ics path.");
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
                    + " --name-b64 " + ThemeUtils.toBase64(newFeedName.text.trim())
                    + " --url-b64 " + ThemeUtils.toBase64(rawUrl)
                    + " --color " + JSON.stringify(color)
                    + " --auto-minutes " + autoMinutes
                    + " --sync";

                if (notifs.length > 0) {
                    cmd += " --notifications-b64 " + ThemeUtils.toBase64(JSON.stringify(notifs));
                }

                root.syncing = true;
                executable.execTagged("add-feed", cmd);

                newFeedName.text = "";
                newFeedUrl.text = "";
                newNotifModel.clear();
                newFeedRefreshCombo.currentIndex = 0;
            }
        }
    }
}
