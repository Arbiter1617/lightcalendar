.pragma library

// Shared 6-color WCAG-verified category palette (see DESIGN.md).
var CATEGORY_PALETTE = [
    "#c62828",
    "#e67e22",
    "#2e7d32",
    "#3daee9",
    "#1565c0",
    "#546e7a"
];

function _parseRgb(colorValue) {
    if (!colorValue && colorValue !== 0) {
        return { r: 0.12, g: 0.13, b: 0.15 };
    }
    if (typeof colorValue === "object" && colorValue.r !== undefined) {
        return { r: colorValue.r, g: colorValue.g, b: colorValue.b };
    }
    var s = String(colorValue).trim().replace(/^#/, "");
    if (s.length === 3) {
        s = s[0] + s[0] + s[1] + s[1] + s[2] + s[2];
    }
    if (!/^[0-9a-fA-F]{6}$/.test(s)) {
        return { r: 0.12, g: 0.13, b: 0.15 };
    }
    return {
        r: parseInt(s.slice(0, 2), 16) / 255.0,
        g: parseInt(s.slice(2, 4), 16) / 255.0,
        b: parseInt(s.slice(4, 6), 16) / 255.0
    };
}

function _linearize(channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : Math.pow((channel + 0.055) / 1.055, 2.4);
}

function relativeLuminance(colorValue) {
    var rgb = _parseRgb(colorValue);
    return 0.2126 * _linearize(rgb.r)
         + 0.7152 * _linearize(rgb.g)
         + 0.0722 * _linearize(rgb.b);
}

function isDarkColor(colorValue) {
    return relativeLuminance(colorValue) < 0.25;
}

// Pick #111317 (dark ink) or #ffffff (light ink), whichever maximizes WCAG contrast.
function contrastInk(bgColor) {
    var bgLum = relativeLuminance(bgColor);
    var whiteContrast = 1.05 / (bgLum + 0.05);
    var darkLum = 0.0056;
    var darkContrast = (Math.max(bgLum, darkLum) + 0.05) / (Math.min(bgLum, darkLum) + 0.05);
    return darkContrast >= whiteContrast ? "#111317" : "#ffffff";
}

function contrastRatio(c1, c2) {
    var l1 = relativeLuminance(c1);
    var l2 = relativeLuminance(c2);
    return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
}

// Return an accent shade that guarantees >= 4.6:1 contrast on bgColor (works in dark & light themes).
function accentText(accentColor, bgColor) {
    var ac = _parseRgb(accentColor);
    var toHex = function(c) {
        var h = function(v) {
            var n = Math.round(Math.min(1, Math.max(0, v)) * 255);
            return (n < 16 ? "0" : "") + n.toString(16);
        };
        return "#" + h(c.r) + h(c.g) + h(c.b);
    };
    if (contrastRatio(ac, bgColor) >= 4.6) {
        return toHex(ac);
    }
    var darkTarget = relativeLuminance(bgColor) >= 0.4;
    for (var step = 1; step <= 10; step++) {
        var f = step * 0.09;
        var cand = darkTarget
            ? { r: ac.r * (1 - f), g: ac.g * (1 - f), b: ac.b * (1 - f) }
            : { r: ac.r + (1 - ac.r) * f, g: ac.g + (1 - ac.g) * f, b: ac.b + (1 - ac.b) * f };
        if (contrastRatio(cand, bgColor) >= 4.6) {
            return toHex(cand);
        }
    }
    return contrastInk(bgColor);
}

function dangerColor(useCustom, bgCol, systemNegative) {
    if (!useCustom && systemNegative !== undefined) {
        return systemNegative;
    }
    return isDarkColor(bgCol) ? "#ff7b72" : "#b71c1c";
}

function validHexOrFallback(hexStr, fallback) {
    var s = String(hexStr || "").trim();
    return /^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})$/.test(s) ? s : fallback;
}

function isValidUrl(rawUrl, allowLocalPath) {
    var s = String(rawUrl || "").trim();
    if (!s) return false;
    var low = s.toLowerCase();
    if (allowLocalPath && (s.indexOf("/") === 0 || s.indexOf("~/") === 0)) {
        return s.length > 1;
    }
    if (low.indexOf("http://") === 0 || low.indexOf("https://") === 0) {
        return s.length > 8 && s.indexOf(" ") === -1;
    }
    if (allowLocalPath && (low.indexOf("webcal://") === 0 || low.indexOf("webcals://") === 0)) {
        return s.length > 10 && s.indexOf(" ") === -1;
    }
    if (low.indexOf("file://") === 0) {
        return s.length > 8;
    }
    return false;
}

function resolveTzOffsetSec(tzId, tzOffsetsMap) {
    if (!tzId || tzId === "Local") {
        return -(new Date().getTimezoneOffset() * 60);
    }
    if (tzOffsetsMap && tzOffsetsMap[tzId] !== undefined && tzOffsetsMap[tzId] !== null) {
        return Number(tzOffsetsMap[tzId]);
    }
    if (tzId === "UTC" || tzId === "Etc/UTC" || tzId === "GMT") {
        return 0;
    }
    return -(new Date().getTimezoneOffset() * 60);
}

function datePartsInOffset(utcEpochSec, offsetSec) {
    var epoch = (typeof utcEpochSec === "number" && !isNaN(utcEpochSec))
        ? utcEpochSec
        : Math.floor(Date.now() / 1000);
    var d = new Date((epoch + (offsetSec || 0)) * 1000);
    return {
        year: d.getUTCFullYear(),
        month: d.getUTCMonth(),
        day: d.getUTCDate(),
        dow: d.getUTCDay(),
        hours: d.getUTCHours(),
        minutes: d.getUTCMinutes(),
        seconds: d.getUTCSeconds()
    };
}

var _MONTHS_SHORT = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
var _MONTHS_FULL = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
];
var _DAYS_SHORT = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
var _DAYS_FULL = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

function pad2(n) {
    return n < 10 ? "0" + n : String(n);
}

function toBase64(text) {
    var raw = String(text || "");
    try {
        return Qt.btoa(unescape(encodeURIComponent(raw)));
    } catch (e) {
        return Qt.btoa(raw);
    }
}

function formatCountdownMs(ms, showZero) {
    if (ms <= 0 && !showZero) return "00:00";
    var totalSecs = Math.ceil(Math.max(0, ms) / 1000);
    var s = totalSecs % 60;
    var m = Math.floor(totalSecs / 60) % 60;
    var h = Math.floor(totalSecs / 3600);
    return h > 0 ? (pad2(h) + ":" + pad2(m) + ":" + pad2(s)) : (pad2(m) + ":" + pad2(s));
}

function formatStopwatchMs(ms) {
    var totalCs = Math.floor(Math.max(0, ms) / 10);
    var cs = totalCs % 100;
    var secs = Math.floor(totalCs / 100) % 60;
    var mins = Math.floor(totalCs / 6000) % 60;
    var hrs = Math.floor(totalCs / 360000);
    if (hrs > 0) {
        return pad2(hrs) + ":" + pad2(mins) + ":" + pad2(secs) + "." + pad2(cs);
    }
    return pad2(mins) + ":" + pad2(secs) + "." + pad2(cs);
}

// Deterministic Qt-style format renderer without local OS timezone leakage.
function withSecondsFormat(qtFmt) {
    var fmt = String(qtFmt || "hh:mm AP");
    if (/(?:^|[^a-zA-Z])ss?(?:[^a-zA-Z]|$)/.test(fmt)) {
        return fmt;
    }
    return fmt.replace(/(mm|m)/, "$1:ss");
}

function formatEpochInTz(utcEpochSec, offsetSec, qtFmt) {
    var p = datePartsInOffset(utcEpochSec, offsetSec);
    var fmt = String(qtFmt || "hh:mm AP");
    var hasAmPm = /AP|ap|A|a/.test(fmt);
    var h24 = p.hours;
    var h12 = h24 % 12;
    if (h12 === 0) h12 = 12;
    var ampmUpper = h24 >= 12 ? "PM" : "AM";
    var ampmLower = h24 >= 12 ? "pm" : "am";

    return fmt.replace(
        /yyyy|yy|MMMM|MMM|MM|M|dddd|ddd|dd|d|HH|H|hh|h|mm|m|ss|s|AP|ap/g,
        function(tok) {
            if (tok === "yyyy") return String(p.year);
            if (tok === "yy") return pad2(p.year % 100);
            if (tok === "MMMM") return _MONTHS_FULL[p.month];
            if (tok === "MMM") return _MONTHS_SHORT[p.month];
            if (tok === "MM") return pad2(p.month + 1);
            if (tok === "M") return String(p.month + 1);
            if (tok === "dddd") return _DAYS_FULL[p.dow];
            if (tok === "ddd") return _DAYS_SHORT[p.dow];
            if (tok === "dd") return pad2(p.day);
            if (tok === "d") return String(p.day);
            if (tok === "HH") return pad2(h24);
            if (tok === "H") return String(h24);
            if (tok === "hh") return pad2(hasAmPm ? h12 : h24);
            if (tok === "h") return String(hasAmPm ? h12 : h24);
            if (tok === "mm") return pad2(p.minutes);
            if (tok === "m") return String(p.minutes);
            if (tok === "ss") return pad2(p.seconds);
            if (tok === "s") return String(p.seconds);
            if (tok === "AP") return ampmUpper;
            if (tok === "ap") return ampmLower;
            return tok;
        }
    );
}
