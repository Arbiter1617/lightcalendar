/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Interactive Canvas world map with city marker selection and zoom controls.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "../../code/WorldMapData.js" as WorldMapData

Rectangle {
    id: mapFrame

    required property var timeZones
    required property string selectedCandidate
    required property bool activeView
    required property int mapRevision

    signal candidateSelected(string tzId, string city, string countryName)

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
        if (mapFrame.timeZones.length === 0) return;
        if (keyboardDotIndex < 0) {
            keyboardDotIndex = 0;
        } else {
            keyboardDotIndex = (keyboardDotIndex + delta + mapFrame.timeZones.length) % mapFrame.timeZones.length;
        }
        var chosen = mapFrame.timeZones[keyboardDotIndex];
        mapFrame.candidateSelected(chosen.id || chosen.tz || "", chosen.city || "", chosen.country_name || chosen.country || "");
        worldCanvas.hoveredDotIndex = keyboardDotIndex;
        worldCanvas.requestPaint();
    }

    Keys.onLeftPressed: function(event) { event.accepted = true; stepMarker(-1); }
    Keys.onRightPressed: function(event) { event.accepted = true; stepMarker(1); }

    Canvas {
        id: worldCanvas
        anchors.fill: parent
        visible: mapFrame.activeView
        renderStrategy: Canvas.Cooperative

        property int hoveredDotIndex: -1
        readonly property real maxLat: 84.0
        readonly property real minLat: -76.0

        Connections {
            target: mapFrame
            function onMapRevisionChanged() {
                if (mapFrame.activeView && worldCanvas.visible && worldCanvas.width > 1 && worldCanvas.height > 1) {
                    worldCanvas.requestPaint();
                }
            }
            function onSelectedCandidateChanged() {
                if (mapFrame.activeView && worldCanvas.visible && worldCanvas.width > 1 && worldCanvas.height > 1) {
                    worldCanvas.requestPaint();
                }
            }
        }

        onPaint: {
            if (!mapFrame.activeView || !visible || width <= 1 || height <= 1) return;
            var ctx = getContext("2d");
            if (!ctx) return;
            var w = width;
            var h = height;
            ctx.clearRect(0, 0, w, h);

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

            for (var i = 0; i < mapFrame.timeZones.length; i++) {
                var tz = mapFrame.timeZones[i];
                var tzId = tz.id || tz.tz || "";
                var px = lonToX(tz.lon, w);
                var py = latToY(tz.lat, h);
                var isSelected = (tzId === mapFrame.selectedCandidate);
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
                    var chosen = mapFrame.timeZones[idx];
                    mapFrame.candidateSelected(chosen.id || chosen.tz || "", chosen.city || "", chosen.country_name || chosen.country || "");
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
                for (var i = 0; i < mapFrame.timeZones.length; i++) {
                    var tz = mapFrame.timeZones[i];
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
                if (worldCanvas.hoveredDotIndex < 0 || worldCanvas.hoveredDotIndex >= mapFrame.timeZones.length) {
                    return "";
                }
                var tz = mapFrame.timeZones[worldCanvas.hoveredDotIndex];
                var label = tz.country_name ? (tz.city + ", " + tz.country_name) : (tz.city || "");
                return label + "\n" + (tz.id || tz.tz);
            }
            delay: 0
        }
    }

    RowLayout {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: 4

        KcmIconButton {
            icon.name: "zoom-in"
            tooltipText: i18n("Zoom in")
            Accessible.name: i18n("Zoom in map")
            onClicked: {
                mapFrame.mapZoom = Math.min(mapFrame.mapZoom + 0.5, 3.0);
                worldCanvas.requestPaint();
            }
        }
        KcmIconButton {
            icon.name: "zoom-out"
            tooltipText: i18n("Zoom out")
            Accessible.name: i18n("Zoom out map")
            onClicked: {
                mapFrame.mapZoom = Math.max(mapFrame.mapZoom - 0.5, 1.0);
                worldCanvas.requestPaint();
            }
        }
    }
}
