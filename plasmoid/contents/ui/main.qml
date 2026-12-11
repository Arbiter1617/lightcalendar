/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Light Calendar - main widget (KDE Plasma 6 / Qt 6).
 *  Zero-daemon, offline-first ICS and local calendar applet.
 */

import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import org.kde.plasma.extras 2.0 as PlasmaExtras
import "../code/ThemeUtils.js" as ThemeUtils
import "../code/EventIndex.js" as EventIndex

PlasmoidItem {
    id: appletRoot

    property bool isPinned: false
    property date selectedDate: new Date()
    property date displayedMonth: new Date()
    property string lastKnownTodayKey: ""
    property string currentView: "days"
    property var eventsByDate: ({})
    property var dotsByDate: ({})
    property var alertEvents: []
    property int eventsRevision: 0
    property bool cacheReadInFlight: false
    property bool cacheLoadedOnce: false
    property string loadedWindowStart: ""
    property string loadedWindowEnd: ""
    property string defaultWindowStart: ""
    property string defaultWindowEnd: ""
    property bool isCustomWindow: false
    property string pendingWindowKey: ""
    property int lastAlertWindowDay: -1
    property var firedAlerts: ({})
    property var feedsStatus: ({})
    property var tzOffsets: ({})
    property var tzAbbrs: ({})
    property string localTzId: ""
    property bool isSyncing: false
    property bool isLoadingCache: true
    property string errorMessage: ""
    property string lastFailedCmd: ""

    property bool creatorOpen: false
    property bool creatorIsEdit: false
    property var creatorEditData: null
    property Item previousFocusItem: null

    property var slideshowFiles: []
    property int slideshowIndex: 0
    property string slideshowCurrentImage: ""

    property int clockTick: 0
    property bool compactHovered: false

    property string leftPaneMode: "events"
    property var activeTimers: []
    property bool hasRunningTimers: false
    property bool stopwatchRunning: false
    property double stopwatchStartEpochMs: 0
    property double stopwatchAccumulatedMs: 0
    property var stopwatchLaps: []

    property string pomodoroPhase: "focus"
    property string pomodoroStatus: "idle"
    property int pomodoroFocusMin: Math.max(1, Plasmoid.configuration.pomodoroFocusMin || 25)
    property int pomodoroShortBreakMin: Math.max(1, Plasmoid.configuration.pomodoroShortBreakMin || 5)
    property int pomodoroLongBreakMin: Math.max(1, Plasmoid.configuration.pomodoroLongBreakMin || 15)
    readonly property int pomodoroLongBreakEvery: 4
    property int pomodoroCompletedFocus: 0
    property int pomodoroTotalCompleted: 0
    property bool pomodoroAutoAdvance: Boolean(Plasmoid.configuration.pomodoroAutoAdvance)
    property double pomodoroEndEpochMs: 0
    property double pomodoroRemainingMs: pomodoroFocusMin * 60000

    readonly property string dataDir: StandardPaths.writableLocation(StandardPaths.GenericDataLocation).toString().replace(/^file:\/\//, "") + "/lightcalendar"
    readonly property string syncScriptCmd: "python3 '" + dataDir.replace(/'/g, "'\\''") + "/ics_sync.py'"
    readonly property bool use24Hour: !(/(AP|ap)/.test(Plasmoid.configuration.timeFormat || ""))

    readonly property bool useCustom: Plasmoid.configuration.useCustomTheme
    readonly property color accentCol: useCustom ? Plasmoid.configuration.accentColor : Kirigami.Theme.highlightColor
    readonly property color textCol: useCustom ? Plasmoid.configuration.textColor : Kirigami.Theme.textColor
    readonly property color subTextCol: useCustom ? Plasmoid.configuration.subTextColor : Kirigami.Theme.disabledTextColor
    readonly property color bgCol: useCustom ? Plasmoid.configuration.solidColor : Kirigami.Theme.backgroundColor

    readonly property string mainTZ: {
        var tz = Plasmoid.configuration.mainTimeZone;
        return (tz === "Local" || tz === "") ? "" : tz;
    }

    readonly property string fontFamily: Plasmoid.configuration.useCustomFont
        ? Plasmoid.configuration.customFontFamily
        : Qt.application.font.family

    readonly property int fontBase: {
        var d = Kirigami.Theme.defaultFont.pixelSize > 0
            ? Kirigami.Theme.defaultFont.pixelSize
            : Math.round(Kirigami.Theme.defaultFont.pointSize * 1.33);
        return Math.max(12, d);
    }
    readonly property int fontTitle: Math.max(17, Math.round(fontBase * 1.45))
    readonly property int fontSection: Math.max(14, Math.round(fontBase * 1.2))
    readonly property int fontBody: Math.max(13, fontBase)
    readonly property int fontMeta: Math.max(12, Math.round(fontBase * 0.92))

    readonly property var eventColorPalette: ThemeUtils.CATEGORY_PALETTE

    hideOnWindowDeactivate: !isPinned

    switchWidth: Math.max(740, Math.round(Kirigami.Units.gridUnit * 41))
    switchHeight: Math.max(460, Math.round(Kirigami.Units.gridUnit * 25))

    Plasmoid.icon: "office-calendar"

    toolTipTextFormat: Text.PlainText
    toolTipMainText: {
        var _t = appletRoot.clockTick;
        return formatFullDateInTZ(appletRoot.mainTZ);
    }
    toolTipSubText: {
        var _t = appletRoot.clockTick;
        var nowSec = Math.floor(Date.now() / 1000);
        var lines = [];
        var tzLabel = tzAbbreviation(appletRoot.mainTZ);
        lines.push(tzLabel + ": " + formatTimeInTZ(nowSec, appletRoot.mainTZ, true));
        var extras = Plasmoid.configuration.selectedTimeZones;
        if (extras && extras.length > 0) {
            for (var i = 0; i < extras.length; i++) {
                var extraTz = extras[i];
                if (!extraTz || extraTz === appletRoot.mainTZ) continue;
                if (appletRoot.mainTZ === "" && (extraTz === "Local" || (appletRoot.localTzId !== "" && extraTz === appletRoot.localTzId))) {
                    continue;
                }
                lines.push(tzAbbreviation(extraTz) + ": " + formatTimeInTZ(nowSec, extraTz, true));
            }
        }
        return lines.join("\n");
    }

    function openCreator(isEdit, editData, triggerItem) {
        appletRoot.previousFocusItem = triggerItem || null;
        appletRoot.leftPaneMode = "events";
        appletRoot.creatorIsEdit = isEdit;
        appletRoot.creatorEditData = editData || null;
        appletRoot.creatorOpen = true;
    }

    function closeCreator() {
        appletRoot.creatorOpen = false;
        if (appletRoot.previousFocusItem) {
            var target = appletRoot.previousFocusItem;
            appletRoot.previousFocusItem = null;
            Qt.callLater(function() {
                if (target) target.forceActiveFocus();
            });
        }
    }

    // 1. Command executor
    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        property var pendingTags: ({})

        onNewData: function(source, data) {
            var tag = pendingTags[source] || "";
            delete pendingTags[source];
            disconnectSource(source);

            if (tag === "read-cache" || tag === "window-cache") {
                appletRoot.isLoadingCache = false;
                appletRoot.cacheReadInFlight = false;
                if (data["exit code"] !== 0) {
                    appletRoot.pendingWindowKey = "";
                }
            }
            if (tag === "sync") {
                appletRoot.isSyncing = false;
            }

            if (data["exit code"] === 0) {
                try {
                    var result = JSON.parse(data["stdout"]);
                    appletRoot.errorMessage = "";
                    appletRoot.lastFailedCmd = "";
                    handleCommandResult(tag, result);
                } catch (e) {
                    appletRoot.errorMessage = (tag === "slideshow")
                        ? i18n("Could not parse slideshow directory listing.")
                        : i18n("Failed to read helper output.");
                    appletRoot.lastFailedCmd = source;
                }
            } else {
                var errTxt = (data["stderr"] || "").trim();
                appletRoot.errorMessage = errTxt !== ""
                    ? errTxt
                    : ((tag === "slideshow")
                        ? i18n("Could not read slideshow folder.")
                        : i18n("Calendar helper command failed (exit %1).", data["exit code"]));
                appletRoot.lastFailedCmd = source;
            }
        }

        function execTagged(tag, cmd) {
            pendingTags[cmd] = tag;
            connectSource(cmd);
        }

        function exec(cmd) {
            execTagged("", cmd);
        }
    }

    function runCmd(cmd) { executable.exec(cmd); }

    // 2. Compact representation (taskbar clock)
    compactRepresentation: CompactRepresentation { root: appletRoot }

    // 3. Clock timer aligned to wall-clock boundaries (+ Plasma time source for sleep/TZ sync)
    Timer {
        id: clockTimer

        readonly property bool tickEverySecond: Plasmoid.configuration.showSeconds
            || appletRoot.hasRunningTimers
            || appletRoot.pomodoroStatus === "running"
            || appletRoot.compactHovered
        interval: nextTickDelayMs()
        running: false
        repeat: false

        function nextTickDelayMs() {
            var nowMs = Date.now();
            if (tickEverySecond) {
                return Math.max(50, 1000 - (nowMs % 1000) + 15);
            }
            return Math.max(100, 60000 - (nowMs % 60000) + 25);
        }

        function syncTick() {
            var now = Date.now();
            var needsPersist = false;
            var updated = [];
            for (var ti = 0; ti < appletRoot.activeTimers.length; ti++) {
                var t = appletRoot.activeTimers[ti];
                if (t.status === "running" && t.end_epoch_ms !== null && t.end_epoch_ms !== undefined && now >= t.end_epoch_ms) {
                    if (/^[0-9a-f]{16}$/.test(t.id)) {
                        executable.exec(appletRoot.syncScriptCmd + " claim-timer-alert --tid " + t.id + appletRoot.soundFlags());
                    } else {
                        needsPersist = true;
                    }
                } else {
                    updated.push(t);
                }
            }
            if (updated.length !== appletRoot.activeTimers.length) {
                appletRoot.activeTimers = updated;
                appletRoot.hasRunningTimers = updated.some(function(t2) { return t2.status === "running"; });
                if (needsPersist) {
                    persistTimers(updated);
                }
            }
            if (appletRoot.pomodoroStatus === "running"
                    && appletRoot.pomodoroEndEpochMs > 0
                    && now >= appletRoot.pomodoroEndEpochMs) {
                appletRoot.pomodoroEndEpochMs = 0;
                appletRoot.advancePomodoroPhase(true);
            }
            appletRoot.clockTick++;
            appletRoot.syncTodayDates(false);
            checkNotifications();
            interval = nextTickDelayMs();
            restart();
        }

        Component.onCompleted: syncTick()
        onTickEverySecondChanged: syncTick()
        onTriggered: syncTick()
    }

    Plasma5Support.DataSource {
        id: timeSource
        engine: "time"
        connectedSources: ["Local"]
        interval: 60000
        intervalAlignment: Plasma5Support.Types.AlignToMinute
        onNewData: clockTimer.syncTick()
    }

    // 4. Auto-sync timer
    Timer {
        id: autoSyncTimer
        interval: {
            var minMins = 0;
            var status = appletRoot.feedsStatus;
            if (status) {
                var keys = Object.keys(status);
                for (var i = 0; i < keys.length; i++) {
                    var feed = status[keys[i]];
                    if (feed && feed.auto_minutes && feed.auto_minutes > 0) {
                        if (minMins === 0 || feed.auto_minutes < minMins)
                            minMins = feed.auto_minutes;
                    }
                }
            }
            return minMins > 0 ? minMins * 60000 : 3600000;
        }
        running: {
            var status = appletRoot.feedsStatus;
            if (!status) return false;
            var keys = Object.keys(status);
            for (var i = 0; i < keys.length; i++) {
                var feed = status[keys[i]];
                if (feed && feed.auto_minutes && feed.auto_minutes > 0)
                    return true;
            }
            return false;
        }
        repeat: true
        onTriggered: {
            executable.execTagged("sync", appletRoot.syncScriptCmd + " sync --due-only" + syncFlags() + tzFlag() + tzListFlag());
        }
    }

    // 4b. Debounced sync when Settings changes built-in holiday or astronomy options
    Timer {
        id: configSyncTimer
        interval: 150
        repeat: false
        onTriggered: appletRoot.triggerMasterSync()
    }

    // 5. Slideshow timer
    Timer {
        id: slideshowTimer
        interval: Plasmoid.configuration.slideshowIntervalSec * 1000
        running: appletRoot.expanded && Plasmoid.configuration.bgMode === 3 && appletRoot.slideshowFiles.length > 0
        repeat: true
        onTriggered: {
            if (appletRoot.slideshowFiles.length > 0) {
                appletRoot.slideshowIndex = (appletRoot.slideshowIndex + 1) % appletRoot.slideshowFiles.length;
                appletRoot.slideshowCurrentImage = appletRoot.slideshowFiles[appletRoot.slideshowIndex];
            }
        }
    }

    // 5b. Debounced on-demand window fetch when user navigates beyond loaded range
    Timer {
        id: windowFetchTimer
        interval: 150
        repeat: false
        onTriggered: appletRoot.fetchWindowForDisplayedMonth()
    }

    // 6. Full popup representation
    fullRepresentation: FullRepresentation { root: appletRoot }

    function currentTodayDate() {
        var epochSec = Math.floor(Date.now() / 1000);
        var offsetSec = ThemeUtils.resolveTzOffsetSec(appletRoot.mainTZ, appletRoot.tzOffsets);
        var p = ThemeUtils.datePartsInOffset(epochSec, offsetSec);
        return new Date(p.year, p.month, p.day, 0, 0, 0, 0);
    }

    function syncTodayDates(forceReset) {
        var todayNow = currentTodayDate();
        var todayKey = EventIndex.dateKeyFromDate(todayNow);
        var prevKey = appletRoot.lastKnownTodayKey;
        var dayChanged = (prevKey !== "" && todayKey !== prevKey);
        var shouldSnap = Boolean(forceReset)
            || (dayChanged && (!appletRoot.expanded || EventIndex.dateKeyFromDate(appletRoot.selectedDate) === prevKey))
            || (prevKey === "" && !appletRoot.expanded);
        appletRoot.lastKnownTodayKey = todayKey;
        if (shouldSnap) {
            appletRoot.selectedDate = todayNow;
            appletRoot.displayedMonth = todayNow;
            if (forceReset) {
                appletRoot.currentView = "days";
            }
        }
        if (dayChanged && appletRoot.cacheLoadedOnce && !appletRoot.isCustomWindow && !appletRoot.cacheReadInFlight) {
            requestReadCache(true);
        }
    }

    function soundFlags() {
        var flags = "";
        if (Plasmoid.configuration.notificationSoundEnabled === false) {
            return " --no-sound";
        }
        if (Plasmoid.configuration.notificationDirectSound === true) {
            flags += " --direct-sound";
        }
        var customPath = (Plasmoid.configuration.notificationCustomSound || "").trim();
        if (customPath !== "") {
            flags += " --custom-sound-b64 " + ThemeUtils.toBase64(customPath);
        }
        return flags;
    }

    function syncFlags() {
        var reg = String(Plasmoid.configuration.holidaysRegion || "in").trim();
        var safeReg = /^[A-Za-z0-9_\-]+$/.test(reg) ? reg : "in";
        return " --holidays-enabled " + (Plasmoid.configuration.holidaysEnabled ? "1" : "0")
            + " --holidays-region " + safeReg
            + " --astro-enabled " + (Plasmoid.configuration.astroEnabled ? "1" : "0")
            + " --astro-lunar " + (Plasmoid.configuration.astroLunarPhases ? "1" : "0")
            + " --astro-seasons " + (Plasmoid.configuration.astroSeasons ? "1" : "0");
    }

    Component.onCompleted: {
        syncTodayDates(true);
        requestReadCache(true);
        if (Plasmoid.configuration.bgMode === 3 && Plasmoid.configuration.slideshowFolder !== "") {
            loadSlideshowFiles();
        }
    }

    onExpandedChanged: {
        if (appletRoot.expanded) {
            syncTodayDates(false);
            clockTimer.syncTick();
            if (!appletRoot.cacheLoadedOnce) {
                requestReadCache(false);
            } else {
                ensureWindowForDisplayedMonth();
            }
        } else {
            windowFetchTimer.stop();
            syncTodayDates(true);
            if (appletRoot.isCustomWindow) {
                appletRoot.pendingWindowKey = "";
                requestReadCache(true);
            }
        }
    }

    onDisplayedMonthChanged: {
        ensureWindowForDisplayedMonth();
    }

    onCurrentViewChanged: {
        if (appletRoot.currentView === "days") {
            ensureWindowForDisplayedMonth();
        }
    }

    function _isRangeCovered(firstKey, lastKey, startKey, endKey) {
        return startKey !== "" && endKey !== "" && firstKey >= startKey && lastKey <= endKey;
    }

    function ensureWindowForDisplayedMonth() {
        if (!appletRoot.cacheLoadedOnce || appletRoot.currentView !== "days") return;
        var firstKey = EventIndex.dateKeyFromDate(computeCellDate(0));
        var lastKey = EventIndex.dateKeyFromDate(computeCellDate(41));
        if (_isRangeCovered(firstKey, lastKey, appletRoot.loadedWindowStart, appletRoot.loadedWindowEnd)) {
            appletRoot.pendingWindowKey = "";
            windowFetchTimer.stop();
            return;
        }
        windowFetchTimer.restart();
    }

    function fetchWindowForDisplayedMonth() {
        if (!appletRoot.cacheLoadedOnce || appletRoot.currentView !== "days") return;
        var firstKey = EventIndex.dateKeyFromDate(computeCellDate(0));
        var lastKey = EventIndex.dateKeyFromDate(computeCellDate(41));
        if (_isRangeCovered(firstKey, lastKey, appletRoot.loadedWindowStart, appletRoot.loadedWindowEnd)) {
            appletRoot.pendingWindowKey = "";
            return;
        }
        if (appletRoot.isCustomWindow && _isRangeCovered(firstKey, lastKey, appletRoot.defaultWindowStart, appletRoot.defaultWindowEnd)) {
            if (appletRoot.pendingWindowKey === "default" && appletRoot.cacheReadInFlight) return;
            appletRoot.pendingWindowKey = "default";
            requestReadCache(true);
            return;
        }
        var dm = appletRoot.displayedMonth;
        var startDate = new Date(dm.getFullYear(), dm.getMonth() - 1, 1);
        var endDate = new Date(dm.getFullYear(), dm.getMonth() + 6, 0);
        var wStart = EventIndex.dateKeyFromDate(startDate);
        var wEnd = EventIndex.dateKeyFromDate(endDate);
        if (firstKey < wStart) wStart = firstKey;
        if (lastKey > wEnd) wEnd = lastKey;
        var targetKey = wStart + ".." + wEnd;
        if (appletRoot.pendingWindowKey === targetKey && appletRoot.cacheReadInFlight) return;
        appletRoot.pendingWindowKey = targetKey;
        requestReadCacheWindow(wStart, wEnd);
    }

    function requestReadCache(forceReload) {
        if (appletRoot.cacheReadInFlight && !forceReload) return;
        appletRoot.cacheReadInFlight = true;
        executable.execTagged("read-cache", appletRoot.syncScriptCmd + " read-cache" + tzFlag() + tzListFlag());
    }

    function requestReadCacheWindow(wStart, wEnd) {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(wStart) || !/^\d{4}-\d{2}-\d{2}$/.test(wEnd)) return;
        appletRoot.cacheReadInFlight = true;
        appletRoot.isLoadingCache = true;
        executable.execTagged("window-cache", appletRoot.syncScriptCmd + " read-cache --window-start " + wStart + " --window-end " + wEnd + tzFlag() + tzListFlag());
    }

    function tzFlag() {
        var tz = appletRoot.mainTZ;
        if (tz !== "" && /^[A-Za-z0-9_\/+\-]+$/.test(tz)) {
            return " --timezone " + tz;
        }
        return "";
    }

    function tzListFlag() {
        var all = [];
        if (appletRoot.mainTZ !== "" && /^[A-Za-z0-9_\/+\-]+$/.test(appletRoot.mainTZ)) {
            all.push(appletRoot.mainTZ);
        }
        var extras = Plasmoid.configuration.selectedTimeZones;
        if (extras && extras.length > 0) {
            for (var i = 0; i < extras.length; i++) {
                var tz = extras[i];
                if (tz && /^[A-Za-z0-9_\/+\-]+$/.test(tz) && all.indexOf(tz) === -1) {
                    all.push(tz);
                }
            }
        }
        return all.length > 0 ? (" --tz-list " + all.join(",")) : "";
    }

    function handleCommandResult(tag, result) {
        if (!result) return;

        if (result.slideshow_files) {
            appletRoot.slideshowFiles = result.slideshow_files;
            if (appletRoot.slideshowFiles.length > 0) {
                appletRoot.slideshowIndex = 0;
                appletRoot.slideshowCurrentImage = appletRoot.slideshowFiles[0];
            }
            return;
        }

        if (result.tz_offsets) {
            appletRoot.tzOffsets = result.tz_offsets;
            if (!appletRoot.cacheLoadedOnce && !appletRoot.expanded) {
                syncTodayDates(false);
            }
        }
        if (result.tz_abbrs) {
            appletRoot.tzAbbrs = result.tz_abbrs;
        }
        if (result.local_tz_id) {
            appletRoot.localTzId = result.local_tz_id;
        }

        if (result.events !== undefined) {
            if (result.fired_alerts) {
                appletRoot.firedAlerts = result.fired_alerts;
            }
            if (result.feeds_status || result.feeds) {
                appletRoot.feedsStatus = result.feeds_status || result.feeds;
            }
            var customWin = Boolean(result.is_custom_window);
            var winStart = result.window_start || "";
            var winEnd = result.window_end || "";
            appletRoot.isCustomWindow = customWin;
            appletRoot.loadedWindowStart = winStart;
            appletRoot.loadedWindowEnd = winEnd;
            if (!customWin && winStart !== "" && winEnd !== "") {
                appletRoot.defaultWindowStart = winStart;
                appletRoot.defaultWindowEnd = winEnd;
            }
            appletRoot.pendingWindowKey = "";
            rebuildEventIndex(result.events || [], customWin);
            appletRoot.cacheLoadedOnce = true;
            if (!customWin) {
                checkNotifications();
            }
            if (!customWin && appletRoot.expanded) {
                ensureWindowForDisplayedMonth();
            }
            if (result.timers !== undefined) {
                var now = Date.now();
                var stale = [];
                var live = [];
                for (var ti = 0; ti < result.timers.length; ti++) {
                    var t = result.timers[ti];
                    if (t.status === "running" && t.end_epoch_ms !== null && t.end_epoch_ms !== undefined && now >= t.end_epoch_ms) {
                        stale.push(t);
                    } else {
                        live.push(t);
                    }
                }
                var needsStalePersist = false;
                for (var si = 0; si < stale.length; si++) {
                    var st = stale[si];
                    if (/^[0-9a-f]{16}$/.test(st.id)) {
                        executable.execTagged("timer-claim", appletRoot.syncScriptCmd + " claim-timer-alert --tid " + st.id + appletRoot.soundFlags());
                    } else {
                        needsStalePersist = true;
                    }
                }
                if (needsStalePersist) {
                    persistTimers(live);
                }
                appletRoot.activeTimers = live;
                appletRoot.hasRunningTimers = live.some(function(t2) { return t2.status === "running"; });
            }
        }

        if (result.events === undefined && (result.synced !== undefined || result.action === "synced")) {
            requestReadCache(true);
        }
        if (result.events === undefined && (result.action === "added" || result.action === "edited" || result.action === "deleted")) {
            requestReadCache(true);
        }
        if (result.action === "alert-fired" && result.alert_key) {
            appletRoot.firedAlerts[result.alert_key] = true;
        }
    }

    function _rebuildUpcomingAlerts(byDate) {
        var res = EventIndex.rebuildUpcomingAlerts(byDate, appletRoot.mainTZ, appletRoot.tzOffsets, currentTodayDate());
        appletRoot.alertEvents = res.alertEvents;
        appletRoot.lastAlertWindowDay = res.lastAlertWindowDay;
    }

    function rebuildEventIndex(events, isCustom) {
        var res = EventIndex.buildEventIndex(
            events,
            appletRoot.mainTZ,
            appletRoot.tzOffsets,
            appletRoot.accentCol.toString(),
            currentTodayDate(),
            isCustom
        );
        appletRoot.eventsByDate = res.eventsByDate;
        appletRoot.dotsByDate = res.dotsByDate;
        if (!isCustom && res.alertEvents !== null) {
            appletRoot.alertEvents = res.alertEvents;
            appletRoot.lastAlertWindowDay = res.lastAlertWindowDay;
        }
        appletRoot.eventsRevision++;
    }

    function eventsForDate(date) {
        var _rev = appletRoot.eventsRevision;
        var list = appletRoot.eventsByDate[EventIndex.dateKeyFromDate(date)];
        return list || [];
    }

    function tzAbbreviation(tzId) {
        if (!tzId || tzId === "Local") {
            if (appletRoot.tzAbbrs && appletRoot.tzAbbrs["Local"]) {
                return appletRoot.tzAbbrs["Local"];
            }
            var qtAbbr = Qt.formatDateTime(new Date(), "t");
            return qtAbbr || i18n("Local");
        }
        if (appletRoot.tzAbbrs && appletRoot.tzAbbrs[tzId]) {
            return appletRoot.tzAbbrs[tzId];
        }
        var parts = tzId.split("/");
        return parts[parts.length - 1].replace(/_/g, " ");
    }

    function formatTimeInTZ(utcEpoch, tzId, includeSeconds) {
        var epochSec = (typeof utcEpoch === "number" && !isNaN(utcEpoch))
            ? utcEpoch
            : Math.floor(Date.now() / 1000);
        var fmt = Plasmoid.configuration.timeFormat || "hh:mm AP";
        if (includeSeconds) {
            fmt = ThemeUtils.withSecondsFormat(fmt);
        }
        var offsetSec = ThemeUtils.resolveTzOffsetSec(tzId, appletRoot.tzOffsets);
        return ThemeUtils.formatEpochInTz(epochSec, offsetSec, fmt);
    }

    function formatDateInTZ(tzId) {
        var epochSec = Math.floor(Date.now() / 1000);
        var fmt = Plasmoid.configuration.dateFormat || "dd/MM/yy";
        var offsetSec = ThemeUtils.resolveTzOffsetSec(tzId, appletRoot.tzOffsets);
        return ThemeUtils.formatEpochInTz(epochSec, offsetSec, fmt);
    }

    function formatFullDateInTZ(tzId) {
        var epochSec = Math.floor(Date.now() / 1000);
        var offsetSec = ThemeUtils.resolveTzOffsetSec(tzId, appletRoot.tzOffsets);
        return ThemeUtils.formatEpochInTz(epochSec, offsetSec, "dddd, d MMMM yyyy");
    }

    function getEventDotsForDate(date) {
        var _rev = appletRoot.eventsRevision;
        return appletRoot.dotsByDate[EventIndex.dateKeyFromDate(date)] || [];
    }

    function triggerSync(feedId) {
        appletRoot.isSyncing = true;
        var feedArg = (feedId && /^[A-Za-z0-9_\-]+$/.test(feedId)) ? (" --feed-id " + feedId) : "";
        executable.execTagged("sync", appletRoot.syncScriptCmd + " sync" + feedArg + syncFlags() + tzFlag() + tzListFlag());
    }

    function triggerMasterSync() {
        appletRoot.isSyncing = true;
        executable.execTagged("sync", appletRoot.syncScriptCmd + " sync" + syncFlags() + tzFlag() + tzListFlag());
    }

    function saveEvent(eventData, isEdit) {
        var payload = Object.assign({}, eventData);
        var target = (payload.target === "alarms") ? "alarms" : "local";
        var b64 = ThemeUtils.toBase64(JSON.stringify(payload));
        var action = isEdit ? "edit-event" : "add-event";
        executable.execTagged("event-write", appletRoot.syncScriptCmd + " " + action
            + " --b64 " + b64 + " --target " + target + tzFlag() + tzListFlag());
    }

    function deleteEvent(uid, occurrenceDate, target) {
        var b64uid = ThemeUtils.toBase64(uid || "");
        var dateArg = (occurrenceDate && /^\d{4}-\d{2}-\d{2}$/.test(occurrenceDate))
            ? (" --occurrence-date " + occurrenceDate) : "";
        var targetArg = (target === "alarms") ? " --target alarms" : " --target local";
        executable.execTagged("event-write", appletRoot.syncScriptCmd + " delete-event --uid-b64 "
            + b64uid + dateArg + targetArg + tzFlag() + tzListFlag());
    }

    function persistTimers(timers) {
        var b64 = ThemeUtils.toBase64(JSON.stringify(timers));
        executable.execTagged("timer-save", appletRoot.syncScriptCmd + " save-timers --payload-b64 " + b64);
    }

    function updateTimers(newTimers) {
        appletRoot.activeTimers = newTimers;
        appletRoot.hasRunningTimers = newTimers.some(function(t) { return t.status === "running"; });
        persistTimers(newTimers);
    }

    function toggleTimerPause(timerId, forcePause) {
        var nowMs = Date.now();
        var updated = [];
        for (var i = 0; i < appletRoot.activeTimers.length; i++) {
            var cur = appletRoot.activeTimers[i];
            if (cur.id === timerId) {
                var t = Object.assign({}, cur);
                if (forcePause || t.status === "running") {
                    if (t.status === "running") {
                        t.remaining_ms = Math.max(0, t.end_epoch_ms - nowMs);
                    }
                    t.end_epoch_ms = null;
                    t.status = "paused";
                } else {
                    t.end_epoch_ms = nowMs + (t.remaining_ms || 0);
                    t.status = "running";
                }
                updated.push(t);
            } else {
                updated.push(cur);
            }
        }
        updateTimers(updated);
    }

    function removeTimer(timerId) {
        updateTimers(appletRoot.activeTimers.filter(function(t) { return t.id !== timerId; }));
    }

    function pomodoroDurationMsForPhase(phase) {
        if (phase === "short_break") return Math.max(1, appletRoot.pomodoroShortBreakMin) * 60000;
        if (phase === "long_break") return Math.max(1, appletRoot.pomodoroLongBreakMin) * 60000;
        return Math.max(1, appletRoot.pomodoroFocusMin) * 60000;
    }

    function startOrResumePomodoro() {
        var rem = (appletRoot.pomodoroStatus === "paused" && appletRoot.pomodoroRemainingMs > 0)
            ? appletRoot.pomodoroRemainingMs
            : pomodoroDurationMsForPhase(appletRoot.pomodoroPhase);
        appletRoot.pomodoroRemainingMs = rem;
        appletRoot.pomodoroEndEpochMs = Date.now() + rem;
        appletRoot.pomodoroStatus = "running";
    }

    function pausePomodoro() {
        if (appletRoot.pomodoroStatus !== "running") return;
        appletRoot.pomodoroRemainingMs = Math.max(0, appletRoot.pomodoroEndEpochMs - Date.now());
        appletRoot.pomodoroEndEpochMs = 0;
        appletRoot.pomodoroStatus = "paused";
    }

    function resetPomodoro() {
        appletRoot.pomodoroStatus = "idle";
        appletRoot.pomodoroEndEpochMs = 0;
        appletRoot.pomodoroRemainingMs = pomodoroDurationMsForPhase(appletRoot.pomodoroPhase);
    }

    function selectPomodoroPhase(nextPhase) {
        if (nextPhase !== "focus" && nextPhase !== "short_break" && nextPhase !== "long_break") return;
        appletRoot.pomodoroPhase = nextPhase;
        appletRoot.pomodoroStatus = "idle";
        appletRoot.pomodoroEndEpochMs = 0;
        appletRoot.pomodoroRemainingMs = pomodoroDurationMsForPhase(nextPhase);
    }

    function advancePomodoroPhase(completedNaturally) {
        var finishedPhase = appletRoot.pomodoroPhase;
        var nextPhase = "focus";
        if (finishedPhase === "focus") {
            if (completedNaturally) {
                appletRoot.pomodoroCompletedFocus += 1;
                appletRoot.pomodoroTotalCompleted += 1;
            }
            var cycleComplete = completedNaturally
                && appletRoot.pomodoroCompletedFocus > 0
                && (appletRoot.pomodoroCompletedFocus % appletRoot.pomodoroLongBreakEvery === 0);
            nextPhase = cycleComplete ? "long_break" : "short_break";
        }
        var nextDuration = pomodoroDurationMsForPhase(nextPhase);
        appletRoot.pomodoroPhase = nextPhase;
        appletRoot.pomodoroRemainingMs = nextDuration;
        var autoStart = Boolean(completedNaturally && appletRoot.pomodoroAutoAdvance);
        if (autoStart) {
            appletRoot.pomodoroEndEpochMs = Date.now() + nextDuration;
            appletRoot.pomodoroStatus = "running";
        } else {
            appletRoot.pomodoroEndEpochMs = 0;
            appletRoot.pomodoroStatus = "idle";
        }
        if (completedNaturally) {
            executable.execTagged("pomodoro-notify", appletRoot.syncScriptCmd + " notify-pomodoro"
                + " --phase " + finishedPhase
                + " --next-phase " + nextPhase
                + " --completed " + appletRoot.pomodoroCompletedFocus
                + " --auto-started " + (autoStart ? "1" : "0")
                + appletRoot.soundFlags());
        }
    }

    function updatePomodoroSettings(focusMins, shortMins, longMins, autoNext) {
        var f = Math.min(180, Math.max(1, parseInt(focusMins, 10) || 25));
        var s = Math.min(60, Math.max(1, parseInt(shortMins, 10) || 5));
        var l = Math.min(90, Math.max(1, parseInt(longMins, 10) || 15));
        appletRoot.pomodoroFocusMin = f;
        appletRoot.pomodoroShortBreakMin = s;
        appletRoot.pomodoroLongBreakMin = l;
        appletRoot.pomodoroAutoAdvance = Boolean(autoNext);
        Plasmoid.configuration.pomodoroFocusMin = f;
        Plasmoid.configuration.pomodoroShortBreakMin = s;
        Plasmoid.configuration.pomodoroLongBreakMin = l;
        Plasmoid.configuration.pomodoroAutoAdvance = Boolean(autoNext);
        if (appletRoot.pomodoroStatus === "idle") {
            appletRoot.pomodoroRemainingMs = pomodoroDurationMsForPhase(appletRoot.pomodoroPhase);
        }
    }

    function isSameLocalDay(a, b) {
        return EventIndex.isSameLocalDay(a, b);
    }

    function _formatCatchupBody(ev, nowEpoch, evStart) {
        var anchorEpoch = ev.start_utc ? Number(ev.start_utc) : evStart;
        var startTimeStr = formatTimeInTZ(anchorEpoch, appletRoot.mainTZ, false);
        if (nowEpoch < anchorEpoch) {
            return i18n("Scheduled for %1 (reminder missed while asleep)", startTimeStr);
        }
        var lateMins = Math.max(1, Math.floor((nowEpoch - anchorEpoch) / 60));
        if (lateMins < 60) {
            return i18n("Scheduled for %1 (%2m ago)", startTimeStr, lateMins);
        }
        var hrs = Math.floor(lateMins / 60);
        var remM = lateMins % 60;
        return remM > 0
            ? i18n("Scheduled for %1 (%2h %3m ago)", startTimeStr, hrs, remM)
            : i18n("Scheduled for %1 (%2h ago)", startTimeStr, hrs);
    }

    function checkNotifications() {
        var nowMs = Date.now();
        var curDay = Math.floor(currentTodayDate().getTime() / 86400000);
        if (curDay !== appletRoot.lastAlertWindowDay && appletRoot.cacheLoadedOnce && !appletRoot.isCustomWindow) {
            _rebuildUpcomingAlerts(appletRoot.eventsByDate);
        }
        if (appletRoot.alertEvents.length === 0) return;
        var nowEpoch = Math.floor(nowMs / 1000);
        var catchupLimitSec = 43200; // Catch up on missed alerts for up to 12 hours after PC sleep
        var sndFlags = appletRoot.soundFlags();

        for (var i = 0; i < appletRoot.alertEvents.length; i++) {
            var ev = appletRoot.alertEvents[i];
            if (!ev.notifications || ev.notifications.length === 0) continue;
            var evStart = ev.start_utc ? Number(ev.start_utc) : EventIndex.allDayAnchorEpoch(ev, appletRoot.mainTZ, appletRoot.tzOffsets);
            if (!evStart) continue;

            var liveHits = [];
            var missedHits = [];

            for (var n = 0; n < ev.notifications.length; n++) {
                var offsetMin = parseInt(ev.notifications[n], 10);
                if (isNaN(offsetMin)) continue;
                var alertEpoch = evStart - (offsetMin * 60);
                var alertKey = (ev.uid || i.toString()) + "_" + offsetMin + "_" + evStart;
                if (appletRoot.firedAlerts[alertKey]) continue;

                if (nowEpoch >= alertEpoch && nowEpoch < alertEpoch + 120) {
                    liveHits.push({ key: alertKey, offsetMin: offsetMin, alertEpoch: alertEpoch });
                } else if (nowEpoch >= alertEpoch + 120 && nowEpoch < alertEpoch + catchupLimitSec) {
                    missedHits.push({ key: alertKey, offsetMin: offsetMin, alertEpoch: alertEpoch });
                }
            }

            if (liveHits.length === 0 && missedHits.length === 0) continue;

            var evTitle = ev.title || ev.summary || i18n("Event");
            var uidB64 = ThemeUtils.toBase64(ev.uid || "");
            var kindArg = (ev.source_type === "alarm") ? " --kind alarm" : "";

            if (liveHits.length > 0) {
                var suppressedKeys = [];
                for (var m0 = 0; m0 < missedHits.length; m0++) {
                    appletRoot.firedAlerts[missedHits[m0].key] = true;
                    suppressedKeys.push(missedHits[m0].key);
                }
                for (var li = 0; li < liveHits.length; li++) {
                    var lh = liveHits[li];
                    appletRoot.firedAlerts[lh.key] = true;
                    var extraArg = (li === 0 && suppressedKeys.length > 0)
                        ? (" --also-keys-b64 " + ThemeUtils.toBase64(JSON.stringify(suppressedKeys))) : "";
                    executable.execTagged("alert", appletRoot.syncScriptCmd + " mark-alert-fired"
                        + " --uid-b64 " + uidB64
                        + " --alert-key-b64 " + ThemeUtils.toBase64(lh.key)
                        + " --summary-b64 " + ThemeUtils.toBase64(evTitle)
                        + " --minutes " + lh.offsetMin
                        + kindArg
                        + sndFlags
                        + extraArg);
                }
                continue;
            }

            // Coalesce multiple sleep-missed reminders for one event into the latest one
            missedHits.sort(function(a, b) { return b.alertEpoch - a.alertEpoch; });
            var primary = missedHits[0];
            var alsoKeys = [];
            for (var mi = 0; mi < missedHits.length; mi++) {
                appletRoot.firedAlerts[missedHits[mi].key] = true;
                if (mi > 0) alsoKeys.push(missedHits[mi].key);
            }
            var alsoArg = alsoKeys.length > 0 ? (" --also-keys-b64 " + ThemeUtils.toBase64(JSON.stringify(alsoKeys))) : "";
            executable.execTagged("alert", appletRoot.syncScriptCmd + " mark-alert-fired"
                + " --uid-b64 " + uidB64
                + " --alert-key-b64 " + ThemeUtils.toBase64(primary.key)
                + " --title-b64 " + ThemeUtils.toBase64(i18n("Missed Reminder: %1", evTitle))
                + " --body-b64 " + ThemeUtils.toBase64(_formatCatchupBody(ev, nowEpoch, evStart))
                + kindArg
                + sndFlags
                + alsoArg);
        }
    }

    function computeCellDate(cellIndex) {
        var year = appletRoot.displayedMonth.getFullYear();
        var month = appletRoot.displayedMonth.getMonth();
        var firstOfMonth = new Date(year, month, 1);
        var startDow = firstOfMonth.getDay();

        var offset = startDow;
        if (Plasmoid.configuration.firstDayOfWeek === 1) {
            offset = (startDow + 6) % 7;
        }

        var dayNumber = cellIndex - offset + 1;
        return new Date(year, month, dayNumber);
    }

    function navigatePrevious() {
        var d = appletRoot.displayedMonth;
        if (appletRoot.currentView === "days") {
            appletRoot.displayedMonth = new Date(d.getFullYear(), d.getMonth() - 1, 1);
        } else if (appletRoot.currentView === "months") {
            appletRoot.displayedMonth = new Date(d.getFullYear() - 1, d.getMonth(), 1);
        } else if (appletRoot.currentView === "years") {
            appletRoot.displayedMonth = new Date(d.getFullYear() - 12, d.getMonth(), 1);
        }
    }

    function navigateNext() {
        var d = appletRoot.displayedMonth;
        if (appletRoot.currentView === "days") {
            appletRoot.displayedMonth = new Date(d.getFullYear(), d.getMonth() + 1, 1);
        } else if (appletRoot.currentView === "months") {
            appletRoot.displayedMonth = new Date(d.getFullYear() + 1, d.getMonth(), 1);
        } else if (appletRoot.currentView === "years") {
            appletRoot.displayedMonth = new Date(d.getFullYear() + 12, d.getMonth(), 1);
        }
    }

    function loadSlideshowFiles() {
        var folder = Plasmoid.configuration.slideshowFolder;
        if (!folder || folder === "") return;
        executable.execTagged("slideshow", appletRoot.syncScriptCmd + " list-slideshow --folder-b64 " + ThemeUtils.toBase64(folder));
    }

    Connections {
        target: Plasmoid.configuration
        function onSlideshowFolderChanged() {
            if (Plasmoid.configuration.bgMode === 3) {
                loadSlideshowFiles();
            }
        }
        function onBgModeChanged() {
            if (Plasmoid.configuration.bgMode === 3) {
                loadSlideshowFiles();
            }
        }
        function onSelectedTimeZonesChanged() {
            requestReadCache(true);
        }
        function onMainTimeZoneChanged() {
            syncTodayDates(true);
            requestReadCache(true);
        }
        function onHolidaysEnabledChanged() { configSyncTimer.restart(); }
        function onHolidaysRegionChanged() { configSyncTimer.restart(); }
        function onAstroEnabledChanged() { configSyncTimer.restart(); }
        function onAstroLunarPhasesChanged() { configSyncTimer.restart(); }
        function onAstroSeasonsChanged() { configSyncTimer.restart(); }
        function onFeedsRevisionChanged() { requestReadCache(true); }
    }
}
