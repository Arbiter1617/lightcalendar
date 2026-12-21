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

    function formattedHHMM() {
        return ThemeUtils.pad2(hour24) + ":" + ThemeUtils.pad2(minute);
    }

    component PickerChip: ThemedButtonBase {
        id: chipBtn
        property string labelText: ""
        property bool active: false
        property int labelPixelSize: 22
        property string labelFontFamily: "monospace"
        property bool labelBold: true
        property bool radioRole: false

        theme: picker
        implicitHeight: 46
        checkable: radioRole
        checked: radioRole ? active : false
        Accessible.role: radioRole ? Accessible.RadioButton : Accessible.Button
        Accessible.checked: radioRole ? checked : false
        bgColor: chipBtn.active
            ? picker.accentCol
            : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, chipBtn.hovered ? 0.16 : 0.08)
        borderColor: chipBtn.activeFocus
            ? picker.textCol
            : Qt.rgba(picker.textCol.r, picker.textCol.g, picker.textCol.b, 0.35)

        contentItem: PlasmaComponents3.Label {
            textFormat: Text.PlainText
            text: chipBtn.labelText
            font.family: chipBtn.labelFontFamily
            font.pixelSize: chipBtn.labelPixelSize
            font.bold: chipBtn.labelBold
            color: chipBtn.active ? picker.accentInk : picker.textCol
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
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
            if (picker.visible) {
                hourChip.forceActiveFocus();
                dialCanvas.requestPaint();
            }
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
                if (target && target.visible) target.forceActiveFocus();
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

            PickerChip {
                id: hourChip
                implicitWidth: 58
                labelText: ThemeUtils.pad2(picker.displayHour)
                active: picker.activeStep === "hour"
                Accessible.name: i18n("Hour %1, use up or down arrows to adjust", ThemeUtils.pad2(picker.displayHour))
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
            }

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: ":"
                font.family: "monospace"
                font.pixelSize: 22
                font.bold: true
                color: picker.subTextCol
            }

            PickerChip {
                id: minuteChip
                implicitWidth: 58
                labelText: ThemeUtils.pad2(picker.minute)
                active: picker.activeStep === "minute"
                Accessible.name: i18n("Minute %1, use up or down arrows to adjust", ThemeUtils.pad2(picker.minute))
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
                Keys.onReturnPressed: function(event) { event.accepted = true; picker.acceptAndClose(); }
                Keys.onEnterPressed: function(event) { event.accepted = true; picker.acceptAndClose(); }
            }

            RowLayout {
                visible: !picker.use24Hour
                spacing: 4
                Layout.leftMargin: 4

                PickerChip {
                    implicitWidth: 44
                    radioRole: true
                    labelText: i18n("AM")
                    active: !picker.isPm
                    labelFontFamily: picker.fontFamily
                    labelPixelSize: 12
                    labelBold: !picker.isPm
                    Accessible.name: i18n("AM")
                    onClicked: picker.setAmPm(false)
                    Keys.onReturnPressed: function(event) { event.accepted = true; picker.setAmPm(false); }
                    Keys.onEnterPressed: function(event) { event.accepted = true; picker.setAmPm(false); }
                }

                PickerChip {
                    implicitWidth: 44
                    radioRole: true
                    labelText: i18n("PM")
                    active: picker.isPm
                    labelFontFamily: picker.fontFamily
                    labelPixelSize: 12
                    labelBold: picker.isPm
                    Accessible.name: i18n("PM")
                    onClicked: picker.setAmPm(true)
                    Keys.onReturnPressed: function(event) { event.accepted = true; picker.setAmPm(true); }
                    Keys.onEnterPressed: function(event) { event.accepted = true; picker.setAmPm(true); }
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
                                ctx.fillText(ThemeUtils.pad2(hr24), ix, iy);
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
                            ctx.fillText(ThemeUtils.pad2(mVal), mx, my);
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

            ActionButton {
                Layout.minimumWidth: 76
                variant: "subtle"
                theme: picker
                surfaceColor: picker.cardBg
                text: i18n("Cancel")
                Accessible.name: text
                onClicked: picker.close()
            }

            ActionButton {
                objectName: "timePickerOkButton"
                Layout.minimumWidth: 76
                variant: "primary"
                theme: picker
                surfaceColor: picker.cardBg
                text: i18n("OK")
                Accessible.name: i18n("Set Time")
                onClicked: picker.acceptAndClose()
            }
        }
    }
}
