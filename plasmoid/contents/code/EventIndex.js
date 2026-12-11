.pragma library
.import "ThemeUtils.js" as ThemeUtils

var _sharedDate = new Date(0);

function dateKeyFromDate(date) {
    var y = date.getFullYear();
    var m = date.getMonth() + 1;
    var d = date.getDate();
    var yStr = y < 10 ? "000" + y : (y < 100 ? "00" + y : (y < 1000 ? "0" + y : "" + y));
    return yStr + "-" + (m < 10 ? "0" : "") + m + "-" + (d < 10 ? "0" : "") + d;
}

function dateKeyFromUtcMs(ms) {
    _sharedDate.setTime(ms);
    var y = _sharedDate.getUTCFullYear();
    var m = _sharedDate.getUTCMonth() + 1;
    var d = _sharedDate.getUTCDate();
    return y + "-" + (m < 10 ? "0" : "") + m + "-" + (d < 10 ? "0" : "") + d;
}

function isSameLocalDay(a, b) {
    if (!a || !b) return false;
    return a.getFullYear() === b.getFullYear()
        && a.getMonth() === b.getMonth()
        && a.getDate() === b.getDate();
}

function allDayAnchorEpoch(ev, mainTZ, tzOffsets) {
    if (!ev || !ev.date) return 0;
    var src = ev.source_type || "";
    if (src !== "local" && src !== "alarm") return 0;
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(ev.date));
    if (!m) return 0;
    var y = parseInt(m[1], 10);
    var mo = parseInt(m[2], 10);
    var d = parseInt(m[3], 10);
    var offsetSec = ThemeUtils.resolveTzOffsetSec(mainTZ, tzOffsets);
    return Math.floor(Date.UTC(y, mo - 1, d, 9, 0, 0) / 1000) - offsetSec;
}

function _addEventToDay(byDate, dotsMap, key, ev, evColor) {
    var bucket = byDate[key];
    if (!bucket) {
        byDate[key] = [ev];
    } else {
        bucket.push(ev);
    }
    var dotList = dotsMap[key];
    if (!dotList) {
        dotsMap[key] = [evColor];
    } else if (dotList.length < 3 && dotList.indexOf(evColor) === -1) {
        dotList.push(evColor);
    }
}

function _sortDayBucket(a, b) {
    var aAll = Boolean(a.is_all_day || a.all_day);
    var bAll = Boolean(b.is_all_day || b.all_day);
    if (aAll && !bAll) return -1;
    if (!aAll && bAll) return 1;
    return (a.start_utc || 0) - (b.start_utc || 0);
}

function rebuildUpcomingAlerts(byDate, mainTZ, tzOffsets, todayDate) {
    var alerts = [];
    var seen = {};
    for (var offset = -1; offset <= 8; offset++) {
        var key = dateKeyFromDate(new Date(todayDate.getFullYear(), todayDate.getMonth(), todayDate.getDate() + offset));
        var list = byDate[key];
        if (!list) continue;
        for (var i = 0; i < list.length; i++) {
            var ev = list[i];
            if (!ev.notifications || ev.notifications.length === 0) continue;
            if (!ev.start_utc && !allDayAnchorEpoch(ev, mainTZ, tzOffsets)) continue;
            var uid = ev.uid || (key + "_" + i);
            if (seen[uid]) continue;
            seen[uid] = true;
            alerts.push(ev);
        }
    }
    return {
        alertEvents: alerts,
        lastAlertWindowDay: Math.floor(todayDate.getTime() / 86400000)
    };
}

function buildEventIndex(events, mainTZ, tzOffsets, defaultColor, todayDate, isCustom) {
    var byDate = {};
    var dotsMap = {};
    var offsetMs = ThemeUtils.resolveTzOffsetSec(mainTZ, tzOffsets) * 1000;

    for (var i = 0; i < events.length; i++) {
        var ev = events[i];
        if (!ev.start_utc && !ev.date) continue;
        var evColor = ev.color || defaultColor;
        var primaryKey = ev.date || "";

        if (primaryKey !== "") {
            _addEventToDay(byDate, dotsMap, primaryKey, ev, evColor);
        }

        if (ev.start_utc) {
            var startKey = dateKeyFromUtcMs(ev.start_utc * 1000 + offsetMs);
            if (startKey !== primaryKey) {
                _addEventToDay(byDate, dotsMap, startKey, ev, evColor);
            }
            if (ev.end_utc && ev.end_utc > ev.start_utc) {
                var endKey = dateKeyFromUtcMs(ev.end_utc * 1000 + offsetMs);
                if (endKey !== startKey) {
                    var dayCursor = Math.floor((ev.start_utc * 1000 + offsetMs) / 86400000);
                    var endDay = Math.floor((ev.end_utc * 1000 + offsetMs) / 86400000);
                    var span = Math.min(365, endDay - dayCursor);
                    for (var step = 1; step <= span; step++) {
                        var midKey = dateKeyFromUtcMs((dayCursor + step) * 86400000);
                        if (midKey !== primaryKey && midKey !== startKey) {
                            _addEventToDay(byDate, dotsMap, midKey, ev, evColor);
                        }
                    }
                }
            }
        }

        if (ev.occurrences) {
            for (var o = 0; o < ev.occurrences.length; o++) {
                var occKey = dateKeyFromUtcMs(ev.occurrences[o] * 1000 + offsetMs);
                if (occKey !== primaryKey) {
                    _addEventToDay(byDate, dotsMap, occKey, ev, evColor);
                }
            }
        }
    }

    var keys = Object.keys(byDate);
    for (var k = 0; k < keys.length; k++) {
        var list = byDate[keys[k]];
        if (list.length > 1) {
            list.sort(_sortDayBucket);
        }
    }

    var alertInfo = !isCustom ? rebuildUpcomingAlerts(byDate, mainTZ, tzOffsets, todayDate) : null;
    return {
        eventsByDate: byDate,
        dotsByDate: dotsMap,
        alertEvents: alertInfo ? alertInfo.alertEvents : null,
        lastAlertWindowDay: alertInfo ? alertInfo.lastAlertWindowDay : null
    };
}
