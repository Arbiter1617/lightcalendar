/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Mobile-style two-step circular analog clock dialog for selecting HH:MM times.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../../code/ThemeUtils.js" as ThemeUtils

QQC2.Popup {
    id: picker

    property color accentCol: Kirigami.Theme.highlightColor
    property color textCol: Kirigami.Theme.textColor
    property color subTextCol: Kirigami.Theme.disabledTextColor
    property color bgCol: Kirigami.Theme.backgroundColor
    property bool useCustomTheme: false
    property string fontFamily: Qt.application.font.family
    property bool use24Hour: false
    property string titleText: i18n("Select Time")

    property int hour24: 9
    property int minute: 0
    property string activeStep: "hour" // "hour" | "minute"
    property Item restoreFocusTarget: null

    signal timeAccepted(string hhmm)

    parent: QQC2.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(304, parent ? Math.max(264, parent.width - 24) : 304)
    padding: Kirigami.Units.largeSpacing
    modal: true
    focus: true
    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside

    readonly property color cardBg: useCustomTheme ? Qt.darker(bgCol, 1.08) : Kirigami.Theme.backgroundColor
    readonly property color dialBg: Qt.rgba(textCol.r, textCol.g, textCol.b, 0.08)
    readonly property color accentInk: ThemeUtils.contrastInk(accentCol)
    readonly property color safeAccentText: ThemeUtils.accentText(accentCol, cardBg)
    readonly property bool isPm: hour24 >= 12
    readonly property int displayHour: use24Hour ? hour24 : ((hour24 % 12 === 0) ? 12 : (hour24 % 12))

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function formattedHHMM() {
        return pad2(hour24) + ":" + pad2(minute);
    }

    function openFor(hhmmStr, dialogTitle, focusTarget) {
        var match = /^(\d{1,2}):(\d{2})$/.exec(String(hhmmStr || "").trim());
        var h = 9;
        var m = 0;
        if (match) {
            h = Math.min(23, Math.max(0, parseInt(match[1], 10)));
            m = Math.min(59, Math.max(0, parseInt(match[2], 10)));
        }
        picker.hour24 = h;
        picker.minute = m;
        picker.activeStep = "hour";
        picker.titleText = dialogTitle || i18n("Select Time");
        picker.restoreFocusTarget = focusTarget || null;
        picker.open();
        Qt.callLater(function() {
            hourChip.forceActiveFocus();
            dialCanvas.requestPaint();
        });
    }

    function stepHour(delta) {
        picker.hour24 = (picker.hour24 + delta + 24) % 24;
    }

    function stepMinute(delta) {
        picker.minute = (picker.minute + delta + 60) % 60;
    }

    function setAmPm(pm) {
        var h12 = picker.hour24 % 12;
        picker.hour24 = pm ? (h12 + 12) : h12;
    }

    function acceptAndClose() {
        picker.timeAccepted(picker.formattedHHMM());
        picker.close();
    }

    onHour24Changed: dialCanvas.requestPaint()
    onMinuteChanged: dialCanvas.requestPaint()
    onActiveStepChanged: dialCanvas.requestPaint()
    onUse24HourChanged: dialCanvas.requestPaint()

    onClosed: {
        if (picker.restoreFocusTarget) {
            var target = picker.restoreFocusTarget;
            picker.restoreFocusTarget = null;
            Qt.callLater(function() {
                target.forceActiveFocus();
            });
        }
    }

    QQC2.Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.48)
    }

    background: Rectangle {
        radius: 8
        color: picker.cardBg
        border.width: 1
        border.color: Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.45)
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: picker.titleText
                font.family: picker.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: picker.textCol
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: picker.activeStep === "hour" ? i18n("Pick Hour") : i18n("Pick Minute")
                font.family: picker.fontFamily
                font.pixelSize: 12
                color: picker.safeAccentText
            }
        }

        // Digital HH:MM readout chips + AM/PM toggle
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6

            QQC2.AbstractButton {
                id: hourChip
                implicitWidth: 58
                implicitHeight: 46
                activeFocusOnTab: true
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.Button
                Accessible.name: i18n("Hour %1, use up or down arrows to adjust", picker.pad2(picker.displayHour))
                onClicked: picker.activeStep = "hour"
                Keys.onUpPressed: function(event) { event.accepted = true; picker.stepHour(1); }
                Keys.onDownPressed: function(event) { event.accepted = true; picker.stepHour(-1); }
                Keys.onRightPressed: function(event) {
                    event.accepted = true;
                    picker.activeStep = "minute";
                    minuteChip.forceActiveFocus();
                }
                Keys.onReturnPressed: function(event) {
                    event.accepted = true;
                    picker.activeStep = "minute";
                    minuteChip.forceActiveFocus();
                }
                Keys.onEnterPressed: function(event) {
                    event.accepted = true;
                    picker.activeStep = "minute";
                    minuteChip.forceActiveFocus();
                }

                background: Rectangle {
                    radius: 6
                    color: picker.activeStep === "hour"
                        ? picker.accentCol
                        : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, hourChip.hovered ? 0.16 : 0.08)
                    border.width: hourChip.activeFocus ? 2 : 1
                    border.color: hourChip.activeFocus
                        ? picker.textCol
                        : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.35)
                }

                contentItem: PlasmaComponents3.Label {
                    textFormat: Text.PlainText
                    text: picker.pad2(picker.displayHour)
                    font.family: "monospace"
                    font.pixelSize: 22
                    font.bold: true
                    color: picker.activeStep === "hour" ? picker.accentInk : picker.textCol
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: ":"
                font.family: "monospace"
                font.pixelSize: 22
                font.bold: true
                color: picker.subTextCol
            }

            QQC2.AbstractButton {
                id: minuteChip
                implicitWidth: 58
                implicitHeight: 46
                activeFocusOnTab: true
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.Button
                Accessible.name: i18n("Minute %1, use up or down arrows to adjust", picker.pad2(picker.minute))
                onClicked: picker.activeStep = "minute"
                Keys.onUpPressed: function(event) {
                    event.accepted = true;
                    picker.stepMinute((event.modifiers & Qt.ShiftModifier) ? 5 : 1);
                }
                Keys.onDownPressed: function(event) {
                    event.accepted = true;
                    picker.stepMinute((event.modifiers & Qt.ShiftModifier) ? -5 : -1);
                }
                Keys.onLeftPressed: function(event) {
                    event.accepted = true;
                    picker.activeStep = "hour";
                    hourChip.forceActiveFocus();
                }
                Keys.onReturnPressed: function(event) {
                    event.accepted = true;
                    picker.acceptAndClose();
                }
                Keys.onEnterPressed: function(event) {
                    event.accepted = true;
                    picker.acceptAndClose();
                }

                background: Rectangle {
                    radius: 6
                    color: picker.activeStep === "minute"
                        ? picker.accentCol
                        : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, minuteChip.hovered ? 0.16 : 0.08)
                    border.width: minuteChip.activeFocus ? 2 : 1
                    border.color: minuteChip.activeFocus
                        ? picker.textCol
                        : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.35)
                }

                contentItem: PlasmaComponents3.Label {
                    textFormat: Text.PlainText
                    text: picker.pad2(picker.minute)
                    font.family: "monospace"
                    font.pixelSize: 22
                    font.bold: true
                    color: picker.activeStep === "minute" ? picker.accentInk : picker.textCol
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }

            RowLayout {
                visible: !picker.use24Hour
                spacing: 4
                Layout.leftMargin: 4

                QQC2.AbstractButton {
                    id: amBtn
                    implicitWidth: 44
                    implicitHeight: 46
                    checkable: true
                    checked: !picker.isPm
                    activeFocusOnTab: true
                    focusPolicy: Qt.StrongFocus
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: i18n("AM")
                    Accessible.checked: checked
                    onClicked: picker.setAmPm(false)
                    Keys.onReturnPressed: function(event) { event.accepted = true; picker.setAmPm(false); }
                    Keys.onEnterPressed: function(event) { event.accepted = true; picker.setAmPm(false); }

                    background: Rectangle {
                        radius: 6
                        color: !picker.isPm
                            ? picker.accentCol
                            : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, amBtn.hovered ? 0.16 : 0.08)
                        border.width: amBtn.activeFocus ? 2 : 1
                        border.color: amBtn.activeFocus
                            ? picker.textCol
                            : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.35)
                    }

                    contentItem: PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: i18n("AM")
                        font.family: picker.fontFamily
                        font.pixelSize: 12
                        font.bold: !picker.isPm
                        color: !picker.isPm ? picker.accentInk : picker.textCol
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }

                QQC2.AbstractButton {
                    id: pmBtn
                    implicitWidth: 44
                    implicitHeight: 46
                    checkable: true
                    checked: picker.isPm
                    activeFocusOnTab: true
                    focusPolicy: Qt.StrongFocus
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: i18n("PM")
                    Accessible.checked: checked
                    onClicked: picker.setAmPm(true)
                    Keys.onReturnPressed: function(event) { event.accepted = true; picker.setAmPm(true); }
                    Keys.onEnterPressed: function(event) { event.accepted = true; picker.setAmPm(true); }

                    background: Rectangle {
                        radius: 6
                        color: picker.isPm
                            ? picker.accentCol
                            : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, pmBtn.hovered ? 0.16 : 0.08)
                        border.width: pmBtn.activeFocus ? 2 : 1
                        border.color: pmBtn.activeFocus
                            ? picker.textCol
                            : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.35)
                    }

                    contentItem: PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: i18n("PM")
                        font.family: picker.fontFamily
                        font.pixelSize: 12
                        font.bold: picker.isPm
                        color: picker.isPm ? picker.accentInk : picker.textCol
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }

        // Circular Analog Clock Dial
        Item {
            id: dialContainer
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 216
            Layout.preferredHeight: 216

            Canvas {
                id: dialCanvas
                objectName: "timePickerCanvas"
                anchors.fill: parent
                antialiasing: true

                onPaint: {
                    var ctx = getContext("2d");
                    var w = width;
                    var h = height;
                    var cx = w / 2;
                    var cy = h / 2;
                    var outerR = Math.min(w, h) / 2 - 4;
                    var numOuterR = outerR - 22;
                    var numInnerR = outerR - 56;
                    var isHour = picker.activeStep === "hour";

                    ctx.clearRect(0, 0, w, h);

                    // Dial face circle
                    ctx.beginPath();
                    ctx.arc(cx, cy, outerR, 0, Math.PI * 2);
                    ctx.fillStyle = Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.08).toString();
                    ctx.fill();
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.28).toString();
                    ctx.stroke();

                    // Determine active target position on dial
                    var targetAngleDeg = 0;
                    var targetRadius = numOuterR;
                    var exactTick = true;

                    if (isHour) {
                        if (picker.use24Hour) {
                            var isInner24 = (picker.hour24 === 0 || picker.hour24 >= 13);
                            var sector24 = picker.hour24 % 12;
                            targetAngleDeg = sector24 * 30;
                            targetRadius = isInner24 ? numInnerR : numOuterR;
                        } else {
                            targetAngleDeg = (picker.hour24 % 12) * 30;
                            targetRadius = numOuterR;
                        }
                    } else {
                        targetAngleDeg = picker.minute * 6;
                        targetRadius = numOuterR;
                        exactTick = (picker.minute % 5 === 0);
                    }

                    var targetRad = (targetAngleDeg - 90) * Math.PI / 180;
                    var kx = cx + targetRadius * Math.cos(targetRad);
                    var ky = cy + targetRadius * Math.sin(targetRad);

                    // Center pivot dot
                    ctx.beginPath();
                    ctx.arc(cx, cy, 4, 0, Math.PI * 2);
                    ctx.fillStyle = picker.accentCol.toString();
                    ctx.fill();

                    // Clock hand line
                    ctx.beginPath();
                    ctx.moveTo(cx, cy);
                    ctx.lineTo(kx, ky);
                    ctx.lineWidth = 2;
                    ctx.strokeStyle = picker.accentCol.toString();
                    ctx.stroke();

                    // Selection knob circle
                    var knobR = 17;
                    ctx.beginPath();
                    ctx.arc(kx, ky, knobR, 0, Math.PI * 2);
                    ctx.fillStyle = picker.accentCol.toString();
                    ctx.fill();

                    if (!isHour && !exactTick) {
                        ctx.beginPath();
                        ctx.arc(kx, ky, 3, 0, Math.PI * 2);
                        ctx.fillStyle = picker.accentInk.toString();
                        ctx.fill();
                    }

                    // Dial numerals
                    ctx.textAlign = "center";
                    ctx.textBaseline = "middle";

                    if (isHour) {
                        // Outer ring: 12, 1..11
                        ctx.font = "bold 13px " + picker.fontFamily;
                        for (var i = 0; i < 12; i++) {
                            var hrVal = i === 0 ? 12 : i;
                            var ang = (i * 30 - 90) * Math.PI / 180;
                            var nx = cx + numOuterR * Math.cos(ang);
                            var ny = cy + numOuterR * Math.sin(ang);
                            var isSelOuter = picker.use24Hour
                                ? (picker.hour24 === hrVal)
                                : ((picker.hour24 % 12 === 0 ? 12 : picker.hour24 % 12) === hrVal);
                            ctx.fillStyle = isSelOuter ? picker.accentInk.toString() : picker.textCol.toString();
                            ctx.fillText(String(hrVal), nx, ny);
                        }

                        // Inner ring for 24h mode: 00, 13..23
                        if (picker.use24Hour) {
                            ctx.font = "12px " + picker.fontFamily;
                            for (var j = 0; j < 12; j++) {
                                var hr24 = j === 0 ? 0 : (j + 12);
                                var ang24 = (j * 30 - 90) * Math.PI / 180;
                                var ix = cx + numInnerR * Math.cos(ang24);
                                var iy = cy + numInnerR * Math.sin(ang24);
                                var isSelInner = (picker.hour24 === hr24);
                                ctx.fillStyle = isSelInner ? picker.accentInk.toString() : picker.subTextCol.toString();
                                ctx.fillText(picker.pad2(hr24), ix, iy);
                            }
                        }
                    } else {
                        // Minute ticks: 00, 05..55
                        ctx.font = "bold 13px " + picker.fontFamily;
                        for (var m = 0; m < 12; m++) {
                            var mVal = m * 5;
                            var mang = (m * 30 - 90) * Math.PI / 180;
                            var mx = cx + numOuterR * Math.cos(mang);
                            var my = cy + numOuterR * Math.sin(mang);
                            var isSelMin = (picker.minute === mVal);
                            ctx.fillStyle = isSelMin ? picker.accentInk.toString() : picker.textCol.toString();
                            ctx.fillText(picker.pad2(mVal), mx, my);
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                function updateFromPoint(px, py) {
                    var cx = width / 2;
                    var cy = height / 2;
                    var dx = px - cx;
                    var dy = py - cy;
                    var dist = Math.sqrt(dx * dx + dy * dy);
                    var outerR = Math.min(width, height) / 2 - 4;
                    var deg = (Math.atan2(dx, -dy) * 180 / Math.PI + 360) % 360;

                    if (picker.activeStep === "hour") {
                        var sector = Math.round(deg / 30) % 12;
                        if (picker.use24Hour) {
                            var useInner = dist < outerR * 0.65;
                            picker.hour24 = useInner
                                ? (sector === 0 ? 0 : sector + 12)
                                : (sector === 0 ? 12 : sector);
                        } else {
                            var h12 = sector === 0 ? 12 : sector;
                            picker.hour24 = picker.isPm
                                ? (h12 === 12 ? 12 : h12 + 12)
                                : (h12 === 12 ? 0 : h12);
                        }
                    } else {
                        picker.minute = Math.round(deg / 6) % 60;
                    }
                }

                onPressed: function(mouse) {
                    updateFromPoint(mouse.x, mouse.y);
                }
                onPositionChanged: function(mouse) {
                    if (pressed) {
                        updateFromPoint(mouse.x, mouse.y);
                    }
                }
                onReleased: function(mouse) {
                    updateFromPoint(mouse.x, mouse.y);
                    if (picker.activeStep === "hour") {
                        picker.activeStep = "minute";
                        minuteChip.forceActiveFocus();
                    }
                }
            }
        }

        // Action Buttons
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing

            Item { Layout.fillWidth: true }

            QQC2.AbstractButton {
                id: cancelBtn
                implicitWidth: Math.max(76, cancelLabel.implicitWidth + 24)
                implicitHeight: 44
                activeFocusOnTab: true
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.Button
                Accessible.name: i18n("Cancel")
                onClicked: picker.close()
                Keys.onReturnPressed: function(event) { event.accepted = true; picker.close(); }
                Keys.onEnterPressed: function(event) { event.accepted = true; picker.close(); }

                background: Rectangle {
                    radius: 6
                    color: Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, cancelBtn.down ? 0.22 : (cancelBtn.hovered ? 0.14 : 0.08))
                    border.width: cancelBtn.activeFocus ? 2 : 1
                    border.color: cancelBtn.activeFocus ? picker.textCol : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.35)
                }

                contentItem: PlasmaComponents3.Label {
                    id: cancelLabel
                    textFormat: Text.PlainText
                    text: i18n("Cancel")
                    font.family: picker.fontFamily
                    font.pixelSize: 13
                    color: picker.textCol
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }

            QQC2.AbstractButton {
                id: okBtn
                objectName: "timePickerOkButton"
                implicitWidth: Math.max(76, okLabel.implicitWidth + 24)
                implicitHeight: 44
                activeFocusOnTab: true
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.Button
                Accessible.name: i18n("Set Time")
                onClicked: picker.acceptAndClose()
                Keys.onReturnPressed: function(event) { event.accepted = true; picker.acceptAndClose(); }
                Keys.onEnterPressed: function(event) { event.accepted = true; picker.acceptAndClose(); }

                background: Rectangle {
                    radius: 6
                    color: okBtn.down ? Qt.darker(picker.accentCol, 1.15) : (okBtn.hovered ? Qt.lighter(picker.accentCol, 1.08) : picker.accentCol)
                    border.width: okBtn.activeFocus ? 2 : 1
                    border.color: okBtn.activeFocus ? picker.textCol : Qt.darker(picker.accentCol, 1.2)
                }

                contentItem: PlasmaComponents3.Label {
                    id: okLabel
                    textFormat: Text.PlainText
                    text: i18n("OK")
                    font.family: picker.fontFamily
                    font.pixelSize: 13
                    font.bold: true
                    color: picker.accentInk
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
        }
    }
}
