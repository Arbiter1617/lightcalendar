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

KCM.SimpleKCM {
    id: root

    property string cfg_mainTimeZone
    property var cfg_selectedTimeZones: []
    property alias cfg_wheelSwitchTimeZone: wheelSwitchCheck.checked

    property bool showAddView: false
    property string selectedCandidate: ""
    property string selectedCandidateCity: ""
    property string regionFilter: "All"
    property string searchFilter: ""
    property bool loadingZones: true
    property string errorMessage: ""
    property int clockTick: 0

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
                    root.allTimeZones = generateFallbackTimeZones();
                    buildOffsetMap(root.allTimeZones);
                    filteredModel.update();
                    return;
                }
                parseTimeZones(stdout);
            } else if (source.indexOf("kcmshell6") !== -1 && exitCode !== 0) {
                root.errorMessage = stderr || i18n("Could not open KDE Date & Time settings (exit %1).", exitCode);
            }
        }

        function exec(cmd) { connectSource(cmd); }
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

    function parseTimeZones(jsonStr) {
        try {
            var parsed = JSON.parse(jsonStr);
            if (!Array.isArray(parsed) || parsed.length === 0) {
                throw new Error("Empty timezone list");
            }
            var normalized = [];
            for (var i = 0; i < parsed.length; i++) {
                var row = parsed[i];
                var tzId = row.id || row.tz || "";
                if (!tzId) continue;
                normalized.push({
                    tzId: tzId,
                    id: tzId,
                    tz: tzId,
                    city: row.city || cityName(tzId),
                    region: row.region || "",
                    country: row.country || "",
                    lat: Number(row.lat || 0),
                    lon: Number(row.lon || 0),
                    offset_sec: row.offset_sec !== undefined ? Number(row.offset_sec) : null
                });
            }
            root.allTimeZones = normalized;
            root.errorMessage = "";
        } catch (e) {
            root.errorMessage = i18n("Timezone helper unavailable; showing major cities fallback.");
            root.allTimeZones = generateFallbackTimeZones();
        }
        buildOffsetMap(root.allTimeZones);
        filteredModel.update();
    }

    function generateFallbackTimeZones() {
        return [
            { tzId: "Pacific/Honolulu",    id: "Pacific/Honolulu",    city: "Honolulu",     region: "Pacific",    lat: 21.31,  lon: -157.86, offset_sec: -36000 },
            { tzId: "America/Anchorage",   id: "America/Anchorage",   city: "Anchorage",    region: "America",    lat: 61.22,  lon: -149.90, offset_sec: -32400 },
            { tzId: "America/Los_Angeles", id: "America/Los_Angeles", city: "Los Angeles",  region: "America",    lat: 34.05,  lon: -118.24, offset_sec: -28800 },
            { tzId: "America/Denver",      id: "America/Denver",      city: "Denver",       region: "America",    lat: 39.74,  lon: -104.98, offset_sec: -25200 },
            { tzId: "America/Chicago",     id: "America/Chicago",     city: "Chicago",      region: "America",    lat: 41.88,  lon: -87.63,  offset_sec: -21600 },
            { tzId: "America/New_York",    id: "America/New_York",    city: "New York",     region: "America",    lat: 40.71,  lon: -74.01,  offset_sec: -18000 },
            { tzId: "America/Sao_Paulo",   id: "America/Sao_Paulo",   city: "Sao Paulo",    region: "America",    lat: -23.55, lon: -46.63,  offset_sec: -10800 },
            { tzId: "Atlantic/Reykjavik",  id: "Atlantic/Reykjavik",  city: "Reykjavik",    region: "Atlantic",   lat: 64.15,  lon: -21.94,  offset_sec: 0 },
            { tzId: "Europe/London",       id: "Europe/London",       city: "London",       region: "Europe",     lat: 51.51,  lon: -0.13,   offset_sec: 0 },
            { tzId: "Europe/Paris",        id: "Europe/Paris",        city: "Paris",        region: "Europe",     lat: 48.86,  lon: 2.35,    offset_sec: 3600 },
            { tzId: "Europe/Berlin",       id: "Europe/Berlin",       city: "Berlin",       region: "Europe",     lat: 52.52,  lon: 13.41,   offset_sec: 3600 },
            { tzId: "Europe/Moscow",       id: "Europe/Moscow",       city: "Moscow",       region: "Europe",     lat: 55.76,  lon: 37.62,   offset_sec: 10800 },
            { tzId: "Africa/Cairo",        id: "Africa/Cairo",        city: "Cairo",        region: "Africa",     lat: 30.04,  lon: 31.24,   offset_sec: 7200 },
            { tzId: "Africa/Johannesburg", id: "Africa/Johannesburg", city: "Johannesburg", region: "Africa",     lat: -26.20, lon: 28.04,   offset_sec: 7200 },
            { tzId: "Asia/Dubai",          id: "Asia/Dubai",          city: "Dubai",        region: "Asia",       lat: 25.20,  lon: 55.27,   offset_sec: 14400 },
            { tzId: "Asia/Kolkata",        id: "Asia/Kolkata",        city: "Kolkata",      region: "Asia",       lat: 22.57,  lon: 88.36,   offset_sec: 19800 },
            { tzId: "Asia/Bangkok",        id: "Asia/Bangkok",        city: "Bangkok",      region: "Asia",       lat: 13.76,  lon: 100.50,  offset_sec: 25200 },
            { tzId: "Asia/Shanghai",       id: "Asia/Shanghai",       city: "Shanghai",     region: "Asia",       lat: 31.23,  lon: 121.47,  offset_sec: 28800 },
            { tzId: "Asia/Tokyo",          id: "Asia/Tokyo",          city: "Tokyo",        region: "Asia",       lat: 35.68,  lon: 139.69,  offset_sec: 32400 },
            { tzId: "Asia/Seoul",          id: "Asia/Seoul",          city: "Seoul",        region: "Asia",       lat: 37.57,  lon: 126.98,  offset_sec: 32400 },
            { tzId: "Australia/Sydney",    id: "Australia/Sydney",    city: "Sydney",       region: "Australia",  lat: -33.87, lon: 151.21,  offset_sec: 39600 },
            { tzId: "Pacific/Auckland",    id: "Pacific/Auckland",    city: "Auckland",     region: "Pacific",    lat: -36.85, lon: 174.76,  offset_sec: 46800 }
        ];
    }

    ListModel {
        id: filteredModel
        function update() {
            clear();
            var rg = root.regionFilter;
            var sf = root.searchFilter.toLowerCase();
            for (var i = 0; i < root.allTimeZones.length; i++) {
                var tz = root.allTimeZones[i];
                var idStr = tz.id || tz.tz || "";
                var cityStr = tz.city || idStr;
                if (rg !== "All" && tz.region !== rg) continue;
                if (sf.length > 0 && cityStr.toLowerCase().indexOf(sf) === -1 && idStr.toLowerCase().indexOf(sf) === -1) continue;
                filteredModel.append({
                    tzId: idStr,
                    city: cityStr,
                    region: tz.region || ""
                });
            }
        }
    }

    onRegionFilterChanged: filteredModel.update()
    onSearchFilterChanged: filteredModel.update()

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

        ColumnLayout {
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

            Item { Layout.fillHeight: true }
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
                        root.selectedCandidate = "";
                        root.selectedCandidateCity = "";
                    }
                }
                QQC2.Label {
                    text: i18n("Add Time Zone")
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                    font.bold: true
                    Layout.fillWidth: true
                }
            }

            Rectangle {
                id: mapFrame
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 12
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
                    root.selectedCandidate = chosen.id || chosen.tz || "";
                    root.selectedCandidateCity = chosen.city || root.selectedCandidate;
                    worldCanvas.hoveredDotIndex = keyboardDotIndex;
                    worldCanvas.requestPaint();
                }

                Keys.onLeftPressed: function(event) { event.accepted = true; stepMarker(-1); }
                Keys.onRightPressed: function(event) { event.accepted = true; stepMarker(1); }

                Canvas {
                    id: worldCanvas
                    anchors.fill: parent

                    property int hoveredDotIndex: -1

                    onPaint: {
                        var ctx = getContext("2d");
                        var w = width;
                        var h = height;
                        ctx.clearRect(0, 0, w, h);

                        ctx.strokeStyle = Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.28);
                        ctx.lineWidth = 1.2;
                        ctx.fillStyle = Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08);

                        drawContinents(ctx, w, h);

                        for (var i = 0; i < root.allTimeZones.length; i++) {
                            var tz = root.allTimeZones[i];
                            var tzId = tz.id || tz.tz || "";
                            var px = lonToX(tz.lon, w);
                            var py = latToY(tz.lat, h);
                            var isSelected = (tzId === root.selectedCandidate);
                            var isHovered = (i === hoveredDotIndex);

                            var dotR = (isSelected || isHovered) ? 5.5 : 3.2;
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

                            if (isSelected) {
                                ctx.strokeStyle = Kirigami.Theme.textColor.toString();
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
                        var base = ((90 - lat) / 180) * h;
                        return (base - h * 0.5) * mapFrame.mapZoom + h * 0.5;
                    }

                    function drawContinents(ctx, w, h) {
                        drawPoly(ctx, w, h, [
                            [-168,72],[-140,72],[-130,72],[-95,72],[-80,72],[-65,60],[-55,52],
                            [-60,45],[-70,44],[-82,40],[-81,25],[-90,18],[-105,20],[-117,32],
                            [-125,48],[-130,55],[-142,60],[-165,62],[-168,72]
                        ]);
                        drawPoly(ctx, w, h, [
                            [-80,10],[-75,5],[-60,-5],[-50,-5],[-35,-8],[-35,-20],[-40,-23],
                            [-48,-28],[-55,-34],[-65,-40],[-68,-55],[-72,-50],[-75,-42],
                            [-75,-30],[-70,-18],[-80,-5],[-80,10]
                        ]);
                        drawPoly(ctx, w, h, [
                            [-10,36],[0,38],[5,44],[0,50],[-5,50],[-10,54],[2,60],
                            [5,62],[10,60],[20,55],[30,50],[40,48],[30,40],[25,36],
                            [10,38],[-10,36]
                        ]);
                        drawPoly(ctx, w, h, [
                            [-17,15],[-15,10],[-10,5],[8,5],[10,2],[10,-5],[15,-15],
                            [25,-20],[30,-25],[35,-30],[30,-35],[28,-33],[22,-30],
                            [15,-25],[12,-15],[10,-5],[5,5],[0,5],[-5,5],[-10,8],
                            [-17,15]
                        ]);
                        drawPoly(ctx, w, h, [
                            [-17,15],[-15,30],[-5,36],[10,37],[25,33],[30,32],[35,30],
                            [40,15],[45,12],[50,8],[42,0],[33,2],[20,8],[10,5],[0,6],
                            [-5,8],[-17,15]
                        ]);
                        drawPoly(ctx, w, h, [
                            [30,40],[40,48],[50,55],[60,60],[70,68],[80,72],[100,75],
                            [120,72],[140,65],[150,60],[145,50],[130,45],[125,40],
                            [120,30],[110,22],[105,15],[100,10],[95,8],[80,8],[70,20],
                            [60,25],[50,30],[40,38],[30,40]
                        ]);
                        drawPoly(ctx, w, h, [
                            [115,-14],[120,-15],[130,-12],[140,-12],[150,-15],[155,-25],
                            [152,-30],[148,-35],[145,-38],[140,-38],[135,-35],[130,-32],
                            [125,-30],[115,-25],[113,-22],[115,-14]
                        ]);
                        drawPoly(ctx, w, h, [
                            [-180,-75],[-120,-70],[-60,-68],[0,-72],[60,-68],[120,-70],[180,-75],
                            [180,-90],[-180,-90],[-180,-75]
                        ]);
                    }

                    function drawPoly(ctx, w, h, coords) {
                        if (coords.length < 3) return;
                        ctx.beginPath();
                        ctx.moveTo(lonToX(coords[0][0], w), latToY(coords[0][1], h));
                        for (var i = 1; i < coords.length; i++) {
                            ctx.lineTo(lonToX(coords[i][0], w), latToY(coords[i][1], h));
                        }
                        ctx.closePath();
                        ctx.fill();
                        ctx.stroke();
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onClicked: function(mouse) {
                            var idx = findNearestDot(mouse.x, mouse.y);
                            if (idx >= 0) {
                                var chosen = root.allTimeZones[idx];
                                root.selectedCandidate = chosen.id || chosen.tz || "";
                                root.selectedCandidateCity = chosen.city || root.selectedCandidate;
                                worldCanvas.requestPaint();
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
                        text: worldCanvas.hoveredDotIndex >= 0
                              ? (root.allTimeZones[worldCanvas.hoveredDotIndex].city + "\n"
                                 + (root.allTimeZones[worldCanvas.hoveredDotIndex].id || root.allTimeZones[worldCanvas.hoveredDotIndex].tz))
                              : ""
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
                    ? i18n("Selected: %1 (%2)", root.selectedCandidateCity || cityName(root.selectedCandidate), root.selectedCandidate)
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
                    placeholderText: i18n("Search city or timezone...")
                    Layout.fillWidth: true
                    onTextChanged: root.searchFilter = text
                    Accessible.name: i18n("Search time zones")
                }
            }

            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 10

                ListView {
                    id: tzListView
                    model: filteredModel
                    clip: true

                    delegate: QQC2.ItemDelegate {
                        required property string tzId
                        required property string city
                        width: tzListView.width
                        implicitHeight: Math.max(implicitContentHeight + topPadding + bottomPadding, 44)
                        highlighted: tzId === root.selectedCandidate
                        Accessible.name: city + ", " + tzId
                        onClicked: {
                            root.selectedCandidate = tzId;
                            root.selectedCandidateCity = city;
                            worldCanvas.requestPaint();
                        }

                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing

                            QQC2.Label {
                                text: city
                                font.bold: tzId === root.selectedCandidate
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
                        root.selectedCandidate = "";
                        root.selectedCandidateCity = "";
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
                        root.selectedCandidate = "";
                        root.selectedCandidateCity = "";
                        root.showAddView = false;
                    }
                }
            }
        }
    }
}
