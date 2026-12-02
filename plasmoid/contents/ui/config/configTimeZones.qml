/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Time Zones configuration page for Light Calendar.
 *  Two-view layout: configured timezone list and searchable picker with map.
 */

import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as Plasma5Support
import "../../code/ThemeUtils.js" as ThemeUtils
import "../../code/WorldMapData.js" as WorldMapData

KCM.SimpleKCM {
    id: root

    property string cfg_mainTimeZone
    property var cfg_selectedTimeZones: []
    property alias cfg_wheelSwitchTimeZone: wheelSwitchCheck.checked

    property bool showAddView: false
    property string selectedCandidate: ""
    property string selectedCandidateCity: ""
    property string selectedCandidateCountry: ""
    property string regionFilter: "All"
    property string searchFilter: ""
    property bool loadingZones: true
    property string errorMessage: ""
    property int clockTick: 0
    property int mapRevision: 0

    property var allTimeZones: []
    property var tzOffsetMap: ({})

    readonly property string helperPath: StandardPaths.writableLocation(StandardPaths.GenericDataLocation).toString().replace(/^file:\/\//, "") + "/lightcalendar/ics_sync.py"

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.clockTick++
    }

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []

        onNewData: function(source, data) {
            disconnectSource(source);
            var stdout = (data["stdout"] || "").trim();
            var stderr = (data["stderr"] || "").trim();
            var exitCode = data["exit code"];

            if (source.indexOf("list-timezones") !== -1) {
                root.loadingZones = false;
                if (exitCode !== 0) {
                    root.errorMessage = stderr || i18n("Could not query system timezones; showing common cities.");
                    applyTimeZones(generateFallbackTimeZones());
                    return;
                }
                parseTimeZones(stdout);
            } else if (source.indexOf("kcmshell6") !== -1 && exitCode !== 0) {
                root.errorMessage = stderr || i18n("Could not open KDE Date & Time settings (exit %1).", exitCode);
            }
        }

        function exec(cmd) { connectSource(cmd); }
    }

    function selectCandidate(tzId, city, countryName) {
        root.selectedCandidate = tzId || "";
        root.selectedCandidateCity = city || (tzId ? cityName(tzId) : "");
        root.selectedCandidateCountry = countryName || "";
        root.mapRevision++;
    }

    function buildOffsetMap(entries) {
        var map = {};
        for (var i = 0; i < entries.length; i++) {
            var item = entries[i];
            var key = item.id || item.tz || "";
            if (key !== "" && item.offset_sec !== undefined && item.offset_sec !== null) {
                map[key] = Number(item.offset_sec);
            }
        }
        root.tzOffsetMap = map;
    }

    function applyTimeZones(rawEntries) {
        var normalized = [];
        for (var i = 0; i < rawEntries.length; i++) {
            var row = rawEntries[i];
            var tzId = row.id || row.tz || "";
            if (!tzId) continue;
            var city = row.city || cityName(tzId);
            var country = row.country || "";
            var countryLabel = row.country_name || "";
            var searchTerms = row.search_terms || "";
            normalized.push({
                tzId: tzId,
                id: tzId,
                tz: tzId,
                city: city,
                region: row.region || "",
                country: country,
                country_name: countryLabel,
                search_terms: searchTerms,
                searchText: (tzId + " " + city + " " + country + " " + countryLabel + " " + searchTerms).toLowerCase(),
                lat: Number(row.lat || 0),
                lon: Number(row.lon || 0),
                offset_sec: row.offset_sec !== undefined && row.offset_sec !== null ? Number(row.offset_sec) : null
            });
        }
        root.allTimeZones = normalized;
        buildOffsetMap(root.allTimeZones);
        filteredModel.update();
        root.mapRevision++;
    }

    function parseTimeZones(jsonStr) {
        try {
            var parsed = JSON.parse(jsonStr);
            if (!Array.isArray(parsed) || parsed.length === 0) {
                throw new Error("Empty timezone list");
            }
            root.errorMessage = "";
            applyTimeZones(parsed);
        } catch (e) {
            root.errorMessage = i18n("Timezone helper unavailable; showing major cities fallback.");
            applyTimeZones(generateFallbackTimeZones());
        }
    }

    function generateFallbackTimeZones() {
        return [
            { id: "Pacific/Honolulu",    city: "Honolulu",     region: "Pacific",   country: "US", country_name: "United States",  search_terms: "USA America Hawaii",            lat: 21.31,  lon: -157.86, offset_sec: -36000 },
            { id: "America/Anchorage",   city: "Anchorage",    region: "America",   country: "US", country_name: "United States",  search_terms: "USA America Alaska",            lat: 61.22,  lon: -149.90, offset_sec: -32400 },
            { id: "America/Los_Angeles", city: "Los Angeles",  region: "America",   country: "US", country_name: "United States",  search_terms: "USA America California",        lat: 34.05,  lon: -118.24, offset_sec: -28800 },
            { id: "America/Denver",      city: "Denver",       region: "America",   country: "US", country_name: "United States",  search_terms: "USA America Mountain",          lat: 39.74,  lon: -104.98, offset_sec: -25200 },
            { id: "America/Chicago",     city: "Chicago",      region: "America",   country: "US", country_name: "United States",  search_terms: "USA America Central",           lat: 41.88,  lon: -87.63,  offset_sec: -21600 },
            { id: "America/New_York",    city: "New York",     region: "America",   country: "US", country_name: "United States",  search_terms: "USA America Eastern",           lat: 40.71,  lon: -74.01,  offset_sec: -18000 },
            { id: "America/Sao_Paulo",   city: "Sao Paulo",    region: "America",   country: "BR", country_name: "Brazil",         search_terms: "",                              lat: -23.55, lon: -46.63,  offset_sec: -10800 },
            { id: "Atlantic/Reykjavik",  city: "Reykjavik",    region: "Atlantic",  country: "IS", country_name: "Iceland",        search_terms: "",                              lat: 64.15,  lon: -21.94,  offset_sec: 0 },
            { id: "Europe/London",       city: "London",       region: "Europe",    country: "GB", country_name: "United Kingdom", search_terms: "Britain Great Britain UK",      lat: 51.51,  lon: -0.13,   offset_sec: 0 },
            { id: "Europe/Paris",        city: "Paris",        region: "Europe",    country: "FR", country_name: "France",         search_terms: "",                              lat: 48.86,  lon: 2.35,    offset_sec: 3600 },
            { id: "Europe/Berlin",       city: "Berlin",       region: "Europe",    country: "DE", country_name: "Germany",        search_terms: "Deutschland",                   lat: 52.52,  lon: 13.41,   offset_sec: 3600 },
            { id: "Europe/Moscow",       city: "Moscow",       region: "Europe",    country: "RU", country_name: "Russia",         search_terms: "Russian Federation",            lat: 55.76,  lon: 37.62,   offset_sec: 10800 },
            { id: "Africa/Cairo",        city: "Cairo",        region: "Africa",    country: "EG", country_name: "Egypt",          search_terms: "",                              lat: 30.04,  lon: 31.24,   offset_sec: 7200 },
            { id: "Africa/Johannesburg", city: "Johannesburg", region: "Africa",    country: "ZA", country_name: "South Africa",   search_terms: "",                              lat: -26.20, lon: 28.04,   offset_sec: 7200 },
            { id: "Asia/Dubai",          city: "Dubai",        region: "Asia",      country: "AE", country_name: "United Arab Emirates", search_terms: "UAE",                     lat: 25.20,  lon: 55.27,   offset_sec: 14400 },
            { id: "Asia/Kolkata",        city: "Kolkata",      region: "Asia",      country: "IN", country_name: "India",          search_terms: "IST Bharat",                    lat: 22.57,  lon: 88.36,   offset_sec: 19800 },
            { id: "Asia/Bangkok",        city: "Bangkok",      region: "Asia",      country: "TH", country_name: "Thailand",       search_terms: "",                              lat: 13.76,  lon: 100.50,  offset_sec: 25200 },
            { id: "Asia/Shanghai",       city: "Shanghai",     region: "Asia",      country: "CN", country_name: "China",          search_terms: "Beijing PRC",                   lat: 31.23,  lon: 121.47,  offset_sec: 28800 },
            { id: "Asia/Tokyo",          city: "Tokyo",        region: "Asia",      country: "JP", country_name: "Japan",          search_terms: "JST",                           lat: 35.68,  lon: 139.69,  offset_sec: 32400 },
            { id: "Asia/Seoul",          city: "Seoul",        region: "Asia",      country: "KR", country_name: "South Korea",    search_terms: "Korea",                         lat: 37.57,  lon: 126.98,  offset_sec: 32400 },
            { id: "Australia/Sydney",    city: "Sydney",       region: "Australia", country: "AU", country_name: "Australia",      search_terms: "",                              lat: -33.87, lon: 151.21,  offset_sec: 39600 },
            { id: "Pacific/Auckland",    city: "Auckland",     region: "Pacific",   country: "NZ", country_name: "New Zealand",    search_terms: "",                              lat: -36.85, lon: 174.76,  offset_sec: 46800 }
        ];
    }

    function formatLocationLabel(city, countryName) {
        if (!countryName || countryName.toLowerCase() === (city || "").toLowerCase()) {
            return city || "";
        }
        return i18n("%1, %2", city || "", countryName);
    }

    function matchRank(tz, sf, cityStr, idStr, countryLabel) {
        if (!sf) return 0;
        var cityLow = cityStr.toLowerCase();
        var countryLow = countryLabel.toLowerCase();
        var codeLow = (tz.country || "").toLowerCase();
        var idLow = idStr.toLowerCase();
        if (cityLow === sf || countryLow === sf || codeLow === sf || idLow === sf) {
            return 0;
        }
        var termTokens = (tz.search_terms || "").toLowerCase().split(/[\s,]+/);
        for (var i = 0; i < termTokens.length; i++) {
            if (termTokens[i] === sf) return 1;
        }
        if (cityLow.indexOf(sf) === 0 || countryLow.indexOf(sf) === 0) {
            return 2;
        }
        var searchable = tz.searchText || "";
        if (searchable.indexOf(" " + sf) !== -1 || idLow.indexOf("/" + sf) !== -1) {
            return 3;
        }
        return 4;
    }

    ListModel {
        id: filteredModel
        function update() {
            clear();
            var rg = root.regionFilter;
            var sf = root.searchFilter.trim().toLowerCase();
            var tokens = sf.length > 0 ? sf.split(/\s+/) : [];
            var buckets = [[], [], [], [], []];
            for (var i = 0; i < root.allTimeZones.length; i++) {
                var tz = root.allTimeZones[i];
                var idStr = tz.id || tz.tz || "";
                var cityStr = tz.city || idStr;
                var countryLabel = tz.country_name || tz.country || "";
                if (rg !== "All" && tz.region !== rg) continue;
                if (tokens.length > 0) {
                    var searchable = tz.searchText || (idStr + " " + cityStr + " " + countryLabel).toLowerCase();
                    var matchedAll = true;
                    for (var t = 0; t < tokens.length; t++) {
                        if (tokens[t].length > 0 && searchable.indexOf(tokens[t]) === -1) {
                            matchedAll = false;
                            break;
                        }
                    }
                    if (!matchedAll) continue;
                }
                var rank = matchRank(tz, sf, cityStr, idStr, countryLabel);
                buckets[rank].push({
                    tzId: idStr,
                    city: cityStr,
                    countryName: countryLabel,
                    region: tz.region || ""
                });
            }
            for (var b = 0; b < buckets.length; b++) {
                for (var k = 0; k < buckets[b].length; k++) {
                    filteredModel.append(buckets[b][k]);
                }
            }
            Qt.callLater(function() {
                if (tzListView.contentY > tzListView.originY && tzListView.contentY + tzListView.height > tzListView.contentHeight + tzListView.originY) {
                    tzListView.returnToBounds();
                }
            });
        }
    }

    onRegionFilterChanged: filteredModel.update()
    onSearchFilterChanged: filteredModel.update()
    onShowAddViewChanged: {
        if (root.showAddView) {
            root.mapRevision++;
            Qt.callLater(function() {
                tzListView.contentY = tzListView.originY;
                tzListView.lastOriginY = tzListView.originY;
            });
        }
    }

    readonly property var regions: [
        "All", "Africa", "America", "Antarctica", "Arctic",
        "Asia", "Atlantic", "Australia", "Europe", "Indian", "Pacific"
    ]

    Component.onCompleted: {
        executable.exec("python3 \"" + helperPath + "\" list-timezones --json");
    }

    function currentTimeIn(tzId) {
        var _tick = root.clockTick;
        var offsetSec = ThemeUtils.resolveTzOffsetSec(tzId, root.tzOffsetMap);
        return ThemeUtils.formatEpochInTz(Math.floor(Date.now() / 1000), offsetSec, "hh:mm AP");
    }

    function cityName(tzId) {
        if (!tzId || tzId === "Local") return i18n("Local (System)");
        var parts = tzId.split("/");
        return parts[parts.length - 1].replace(/_/g, " ");
    }

    StackLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        currentIndex: root.showAddView ? 1 : 0

        QQC2.ScrollView {
            id: configuredScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 8
            clip: true
            contentWidth: availableWidth

            ColumnLayout {
                width: configuredScroll.availableWidth
                spacing: Kirigami.Units.largeSpacing

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    type: Kirigami.MessageType.Warning
                    visible: root.errorMessage !== ""
                    text: root.errorMessage
                    showCloseButton: true
                    onVisibleChanged: if (!visible) root.errorMessage = ""
                }

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: i18n("Time Zones")
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                        font.bold: true
                        Layout.fillWidth: true
                    }
                    QQC2.Button {
                        Layout.minimumHeight: 44
                        icon.name: "list-add"
                        text: i18n("Add Time Zone")
                        Accessible.name: text
                        onClicked: root.showAddView = true
                    }
                }

                QQC2.Label {
                    text: root.loadingZones
                        ? i18n("Loading system timezones...")
                        : (cfg_selectedTimeZones.length === 0
                            ? i18n("Following local system timezone (%1).", Qt.formatDateTime(new Date(), "t") || i18n("Local"))
                            : i18n("Configured Time Zones"))
                    color: Kirigami.Theme.disabledTextColor
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                Repeater {
                    model: cfg_selectedTimeZones

                    delegate: Kirigami.AbstractCard {
                        Layout.fillWidth: true
                        readonly property string tzId: modelData

                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing

                            QQC2.RadioButton {
                                checked: cfg_mainTimeZone === tzId || (cfg_mainTimeZone === "Local" && index === 0)
                                Accessible.name: i18n("Set %1 as main time zone", cityName(tzId))
                                onClicked: cfg_mainTimeZone = tzId
                                QQC2.ToolTip.text: i18n("Set as main time zone")
                                QQC2.ToolTip.visible: hovered || activeFocus
                            }

                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true

                                QQC2.Label {
                                    text: cityName(tzId)
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                QQC2.Label {
                                    text: tzId
                                    color: Kirigami.Theme.disabledTextColor
                                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                                    elide: Text.ElideRight
                                }
                            }

                            QQC2.Label {
                                text: root.currentTimeIn(tzId)
                                color: Kirigami.Theme.textColor
                            }

                            QQC2.ToolButton {
                                implicitWidth: 44
                                implicitHeight: 44
                                icon.name: "edit-delete-remove"
                                Accessible.name: i18n("Remove %1", cityName(tzId))
                                QQC2.ToolTip.text: i18n("Remove")
                                QQC2.ToolTip.visible: hovered || activeFocus
                                onClicked: {
                                    var newList = [];
                                    for (var i = 0; i < cfg_selectedTimeZones.length; i++) {
                                        if (cfg_selectedTimeZones[i] !== tzId)
                                            newList.push(cfg_selectedTimeZones[i]);
                                    }
                                    cfg_selectedTimeZones = newList;
                                    if (cfg_mainTimeZone === tzId) {
                                        cfg_mainTimeZone = newList.length > 0 ? newList[0] : "Local";
                                    }
                                }
                            }
                        }
                    }
                }

                Kirigami.Separator { Layout.fillWidth: true }

                QQC2.Button {
                    Layout.minimumHeight: 44
                    icon.name: "preferences-system"
                    text: i18n("Switch Systemwide Time Zone")
                    Accessible.name: text
                    onClicked: {
                        executable.exec("kcmshell6 kcm_clock");
                    }
                }

                QQC2.CheckBox {
                    id: wheelSwitchCheck
                    text: i18n("Switch displayed time zone by scrolling over clock applet")
                }

                QQC2.Label {
                    text: i18n("Hold pointer over the clock widget on the taskbar and scroll up or down to cycle through your time zones.")
                    color: Kirigami.Theme.disabledTextColor
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                QQC2.ToolButton {
                    implicitWidth: 44
                    implicitHeight: 44
                    icon.name: "go-previous"
                    Accessible.name: i18n("Back to configured time zones")
                    QQC2.ToolTip.text: i18n("Back")
                    QQC2.ToolTip.visible: hovered || activeFocus
                    onClicked: {
                        root.showAddView = false;
                        root.selectCandidate("", "", "");
                    }
                }
                QQC2.Label {
                    text: i18n("Add Time Zone")
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                    font.bold: true
                    Layout.fillWidth: true
                }
            }

            QQC2.ScrollView {
                id: tzScrollView
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: Kirigami.Units.gridUnit * 8
                Layout.preferredHeight: Kirigami.Units.gridUnit * 8
                clip: true

                ListView {
                    id: tzListView
                    model: filteredModel
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    property real lastOriginY: 0
                    Component.onCompleted: lastOriginY = originY
                    onOriginYChanged: {
                        if (Math.abs(contentY - lastOriginY) < 2) {
                            contentY = originY;
                        }
                        lastOriginY = originY;
                    }

                    header: Item {
                        width: tzListView.width
                        height: headerCol.implicitHeight

                        ColumnLayout {
                            id: headerCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            spacing: Kirigami.Units.smallSpacing

                            Rectangle {
                                id: mapFrame
                                Layout.fillWidth: true
                                Layout.minimumHeight: Kirigami.Units.gridUnit * 12
                                Layout.preferredHeight: Math.max(240, Math.min(340, Math.round((headerCol.width > 0 ? headerCol.width : 740) / 2.35)))
                                radius: 6
                                color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                                border.color: activeFocus
                                    ? Kirigami.Theme.highlightColor
                                    : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.38)
                                border.width: activeFocus ? 2 : 1
                                clip: true
                                activeFocusOnTab: true
                                focusPolicy: Qt.StrongFocus
                                Accessible.role: Accessible.Pane
                                Accessible.name: i18n("Timezone world map. Use Left or Right arrow keys to cycle cities, or use the searchable list below.")

                                property real mapZoom: 1.0
                                property int keyboardDotIndex: -1

                                function stepMarker(delta) {
                                    if (root.allTimeZones.length === 0) return;
                                    if (keyboardDotIndex < 0) {
                                        keyboardDotIndex = 0;
                                    } else {
                                        keyboardDotIndex = (keyboardDotIndex + delta + root.allTimeZones.length) % root.allTimeZones.length;
                                    }
                                    var chosen = root.allTimeZones[keyboardDotIndex];
                                    root.selectCandidate(chosen.id || chosen.tz || "", chosen.city || "", chosen.country_name || chosen.country || "");
                                    worldCanvas.hoveredDotIndex = keyboardDotIndex;
                                    worldCanvas.requestPaint();
                                }

                                Keys.onLeftPressed: function(event) { event.accepted = true; stepMarker(-1); }
                                Keys.onRightPressed: function(event) { event.accepted = true; stepMarker(1); }

                                Canvas {
                                    id: worldCanvas
                                    anchors.fill: parent

                                    property int hoveredDotIndex: -1
                                    readonly property real maxLat: 84.0
                                    readonly property real minLat: -76.0

                                    Connections {
                                        target: root
                                        function onMapRevisionChanged() {
                                            worldCanvas.requestPaint();
                                        }
                                    }

                                    onPaint: {
                                        var ctx = getContext("2d");
                                        var w = width;
                                        var h = height;
                                        ctx.clearRect(0, 0, w, h);

                                        // Subtle graticule lines for orientation (equator, tropics spacing, prime meridian)
                                        ctx.strokeStyle = Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.07);
                                        ctx.lineWidth = 1;
                                        var lats = [60, 30, 0, -30, -60];
                                        for (var gi = 0; gi < lats.length; gi++) {
                                            var gy = latToY(lats[gi], h);
                                            ctx.beginPath();
                                            ctx.moveTo(0, gy);
                                            ctx.lineTo(w, gy);
                                            ctx.stroke();
                                        }
                                        var lons = [-120, -60, 0, 60, 120];
                                        for (var gj = 0; gj < lons.length; gj++) {
                                            var gx = lonToX(lons[gj], w);
                                            ctx.beginPath();
                                            ctx.moveTo(gx, 0);
                                            ctx.lineTo(gx, h);
                                            ctx.stroke();
                                        }

                                        ctx.strokeStyle = Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.24);
                                        ctx.lineWidth = 0.8;
                                        ctx.fillStyle = Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14);

                                        drawContinents(ctx, w, h);

                                        for (var i = 0; i < root.allTimeZones.length; i++) {
                                            var tz = root.allTimeZones[i];
                                            var tzId = tz.id || tz.tz || "";
                                            var px = lonToX(tz.lon, w);
                                            var py = latToY(tz.lat, h);
                                            var isSelected = (tzId === root.selectedCandidate);
                                            var isHovered = (i === hoveredDotIndex);

                                            var dotR = (isSelected || isHovered) ? 5.0 : 3.0;
                                            ctx.beginPath();
                                            ctx.arc(px, py, dotR, 0, 2 * Math.PI);

                                            if (isSelected) {
                                                ctx.fillStyle = Kirigami.Theme.highlightColor.toString();
                                            } else if (isHovered) {
                                                ctx.fillStyle = Kirigami.Theme.activeTextColor.toString();
                                            } else {
                                                ctx.fillStyle = Kirigami.Theme.textColor.toString();
                                            }
                                            ctx.fill();

                                            if (isSelected || isHovered) {
                                                ctx.strokeStyle = Kirigami.Theme.backgroundColor.toString();
                                                ctx.lineWidth = 1.5;
                                                ctx.stroke();
                                            }
                                        }
                                    }

                                    function lonToX(lon, w) {
                                        var base = ((lon + 180) / 360) * w;
                                        return (base - w * 0.5) * mapFrame.mapZoom + w * 0.5;
                                    }

                                    function latToY(lat, h) {
                                        var clamped = Math.max(minLat, Math.min(maxLat, lat));
                                        var base = ((maxLat - clamped) / (maxLat - minLat)) * h;
                                        return (base - h * 0.5) * mapFrame.mapZoom + h * 0.5;
                                    }

                                    function drawContinents(ctx, w, h) {
                                        var polys = WorldMapData.LAND_POLYGONS;
                                        for (var p = 0; p < polys.length; p++) {
                                            var flat = polys[p];
                                            if (flat.length < 6) continue;
                                            ctx.beginPath();
                                            ctx.moveTo(lonToX(flat[0], w), latToY(flat[1], h));
                                            for (var i = 2; i < flat.length; i += 2) {
                                                ctx.lineTo(lonToX(flat[i], w), latToY(flat[i + 1], h));
                                            }
                                            ctx.closePath();
                                            ctx.fill();
                                            ctx.stroke();
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor

                                        onClicked: function(mouse) {
                                            var idx = findNearestDot(mouse.x, mouse.y);
                                            if (idx >= 0) {
                                                var chosen = root.allTimeZones[idx];
                                                root.selectCandidate(chosen.id || chosen.tz || "", chosen.city || "", chosen.country_name || chosen.country || "");
                                            }
                                        }

                                        onPositionChanged: function(mouse) {
                                            var idx = findNearestDot(mouse.x, mouse.y);
                                            if (idx !== worldCanvas.hoveredDotIndex) {
                                                worldCanvas.hoveredDotIndex = idx;
                                                worldCanvas.requestPaint();
                                            }
                                        }

                                        onExited: {
                                            worldCanvas.hoveredDotIndex = -1;
                                            worldCanvas.requestPaint();
                                        }

                                        function findNearestDot(mx, my) {
                                            var best = -1;
                                            var bestDist = 20 * 20;
                                            for (var i = 0; i < root.allTimeZones.length; i++) {
                                                var tz = root.allTimeZones[i];
                                                var px = worldCanvas.lonToX(tz.lon, worldCanvas.width);
                                                var py = worldCanvas.latToY(tz.lat, worldCanvas.height);
                                                var dx = px - mx;
                                                var dy = py - my;
                                                var d = dx * dx + dy * dy;
                                                if (d < bestDist) {
                                                    bestDist = d;
                                                    best = i;
                                                }
                                            }
                                            return best;
                                        }
                                    }

                                    QQC2.ToolTip {
                                        id: dotTooltip
                                        visible: worldCanvas.hoveredDotIndex >= 0
                                        text: {
                                            if (worldCanvas.hoveredDotIndex < 0 || worldCanvas.hoveredDotIndex >= root.allTimeZones.length) {
                                                return "";
                                            }
                                            var tz = root.allTimeZones[worldCanvas.hoveredDotIndex];
                                            return root.formatLocationLabel(tz.city, tz.country_name) + "\n" + (tz.id || tz.tz);
                                        }
                                        delay: 0
                                    }
                                }

                                RowLayout {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: Kirigami.Units.smallSpacing
                                    spacing: 4

                                    QQC2.ToolButton {
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        icon.name: "zoom-in"
                                        Accessible.name: i18n("Zoom in map")
                                        QQC2.ToolTip.text: i18n("Zoom in")
                                        QQC2.ToolTip.visible: hovered || activeFocus
                                        onClicked: {
                                            mapFrame.mapZoom = Math.min(mapFrame.mapZoom + 0.5, 3.0);
                                            worldCanvas.requestPaint();
                                        }
                                    }
                                    QQC2.ToolButton {
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        icon.name: "zoom-out"
                                        Accessible.name: i18n("Zoom out map")
                                        QQC2.ToolTip.text: i18n("Zoom out")
                                        QQC2.ToolTip.visible: hovered || activeFocus
                                        onClicked: {
                                            mapFrame.mapZoom = Math.max(mapFrame.mapZoom - 0.5, 1.0);
                                            worldCanvas.requestPaint();
                                        }
                                    }
                                }
                            }

                            QQC2.Label {
                                text: root.selectedCandidate !== ""
                                    ? i18n("Selected: %1 (%2)",
                                           root.formatLocationLabel(root.selectedCandidateCity || cityName(root.selectedCandidate), root.selectedCandidateCountry),
                                           root.selectedCandidate)
                                    : i18n("Click a city marker on the map or pick from the searchable list below.")
                                color: root.selectedCandidate !== "" ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing

                                QQC2.Label { text: i18n("Region:") }
                                QQC2.ComboBox {
                                    id: regionFilterCombo
                                    model: root.regions
                                    onActivated: root.regionFilter = model[currentIndex]
                                    Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                                    Accessible.name: i18n("Filter time zones by region")
                                }

                                Kirigami.SearchField {
                                    id: searchField
                                    text: root.searchFilter
                                    placeholderText: i18n("Search city, country, or timezone...")
                                    Layout.fillWidth: true
                                    onTextChanged: root.searchFilter = text
                                    Accessible.name: i18n("Search time zones by city, country, or ID")
                                }
                            }

                            QQC2.Label {
                                visible: filteredModel.count === 0
                                Layout.fillWidth: true
                                topPadding: Kirigami.Units.smallSpacing
                                bottomPadding: Kirigami.Units.smallSpacing
                                color: Kirigami.Theme.disabledTextColor
                                wrapMode: Text.WordWrap
                                text: i18n("No time zones match \"%1\".", root.searchFilter.trim())
                            }

                            Item { Layout.preferredHeight: 2 }
                        }
                    }

                    delegate: QQC2.ItemDelegate {
                        required property string tzId
                        required property string city
                        required property string countryName
                        width: tzListView.width
                        implicitHeight: Math.max(implicitContentHeight + topPadding + bottomPadding, 44)
                        highlighted: tzId === root.selectedCandidate
                        Accessible.name: root.formatLocationLabel(city, countryName) + ", " + tzId
                        onClicked: root.selectCandidate(tzId, city, countryName)

                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing

                            QQC2.Label {
                                text: root.formatLocationLabel(city, countryName)
                                font.bold: tzId === root.selectedCandidate
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                text: tzId
                                color: Kirigami.Theme.disabledTextColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Item { Layout.fillWidth: true }

                QQC2.Button {
                    Layout.minimumHeight: 44
                    text: i18n("Cancel")
                    onClicked: {
                        root.showAddView = false;
                        root.selectCandidate("", "", "");
                    }
                }

                QQC2.Button {
                    Layout.minimumHeight: 44
                    icon.name: "list-add"
                    text: i18n("Add Selected Time Zone")
                    enabled: root.selectedCandidate.length > 0
                    highlighted: true
                    onClicked: {
                        var already = false;
                        for (var i = 0; i < cfg_selectedTimeZones.length; i++) {
                            if (cfg_selectedTimeZones[i] === root.selectedCandidate) {
                                already = true;
                                break;
                            }
                        }
                        if (!already) {
                            var newList = cfg_selectedTimeZones.slice();
                            newList.push(root.selectedCandidate);
                            cfg_selectedTimeZones = newList;
                        }
                        root.selectCandidate("", "", "");
                        root.showAddView = false;
                    }
                }
            }
        }
    }
}
