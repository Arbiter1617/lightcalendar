/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Reusable 8-row event / alarm editor form used by main.qml and ClockToolsPane.qml.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

Item {
    id: form

    property string targetStore: "local"
    property bool isEdit: false
    property var editData: null
    property var defaultDate: new Date()
    property var defaultNotifications: targetStore === "alarms" ? [0] : []
    property bool showBackButton: false
    property bool showSaveButton: true

    required property color accentCol
    required property color textCol
    required property color subTextCol
    required property color bgCol
    required property string fontFamily
    property bool useCustomTheme: false
    property bool use24Hour: false
    property var eventColorPalette: ThemeUtils.CATEGORY_PALETTE

    property string validationError: ""
    property string activeTimeTarget: "start"

    signal saveRequested(var data)
    signal backRequested()

    Component.onCompleted: _resetFields()

    function parseTimeMinutes(raw) {
        var m = /^(\d{1,2}):(\d{2})$/.exec(String(raw || "").trim());
        if (!m) return -1;
        var hh = parseInt(m[1], 10);
        var mm = parseInt(m[2], 10);
        if (isNaN(hh) || isNaN(mm) || hh < 0 || hh > 23 || mm < 0 || mm > 59) {
            return -1;
        }
        return hh * 60 + mm;
    }

    function formatMinutesHHMM(totalMinutes) {
        var clamped = Math.min(23 * 60 + 59, Math.max(0, totalMinutes));
        var hh = Math.floor(clamped / 60);
        var mm = clamped % 60;
        return (hh < 10 ? "0" : "") + hh + ":" + (mm < 10 ? "0" : "") + mm;
    }

    function openTimePicker(whichField, triggerItem) {
        form.activeTimeTarget = whichField;
        var currentVal = (whichField === "end") ? endTimeField.text : startTimeField.text;
        var dialogTitle = (whichField === "end")
            ? i18n("Select End Time")
            : (form.targetStore === "alarms" ? i18n("Select Alarm Time") : i18n("Select Start Time"));
        timePickerPopup.openFor(currentVal, dialogTitle, triggerItem);
    }

    function focusInitialInput() {
        titleField.forceActiveFocus();
    }

    function prepareForNew(date) {
        form.isEdit = false;
        form.editData = null;
        form.validationError = "";
        if (date) form.defaultDate = date;
        _resetFields();
    }

    function prepareForEdit(data) {
        form.isEdit = true;
        form.editData = data;
        form.validationError = "";
        _resetFields();
    }

    function _appendNotif(minutesVal) {
        var presets = [0, 5, 10, 15, 30, 60, 120];
        var m = parseInt(minutesVal, 10);
        if (isNaN(m) || m < 0) m = 0;
        notifModel.append({
            "minutes": m,
            "isCustom": presets.indexOf(m) === -1
        });
    }

    function _resetFields() {
        var ed = (form.isEdit && form.editData) ? form.editData : null;

        titleField.text = ed ? (ed.title || ed.summary || "") : "";

        var palette = (form.eventColorPalette && form.eventColorPalette.length > 0)
            ? form.eventColorPalette : ThemeUtils.CATEGORY_PALETTE;
        var defColor = (ed && ed.color) ? ed.color : (form.targetStore === "alarms" ? "#c62828" : palette[3]);
        colorRow.selectedColor = defColor;

        var defDate = Qt.formatDate(form.defaultDate || new Date(), "yyyy-MM-dd");
        if (ed && ed.date) defDate = ed.date;
        dateField.text = defDate;

        var hasRepeats = ed ? Boolean(ed.repeats || ed.rrule) : false;
        repeatsCheck.checked = hasRepeats;
        var freqStr = ed ? (ed.repeat_freq || ed.rrule || "WEEKLY") : "WEEKLY";
        var freqIdx = ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"].indexOf(String(freqStr).toUpperCase());
        repeatFreqCombo.currentIndex = freqIdx >= 0 ? freqIdx : 1;

        var isAllDay = ed ? Boolean(ed.is_all_day !== undefined ? ed.is_all_day : ed.all_day) : false;
        allDayCheck.checked = isAllDay;

        var defStart = (ed && (ed.raw_start || ed.start)) ? (ed.raw_start || ed.start) : "09:00";
        var defEnd = (ed && (ed.raw_end || ed.end)) ? (ed.raw_end || ed.end) : (form.targetStore === "alarms" ? defStart : "10:00");
        startTimeField.text = defStart;
        endTimeField.text = defEnd;

        joinLinkField.text = (ed && ed.join_link) ? ed.join_link : "";
        locationField.text = (ed && ed.location) ? ed.location : "";
        descriptionArea.text = (ed && ed.description) ? ed.description : "";

        attachmentModel.clear();
        if (ed && ed.attachments) {
            for (var a = 0; a < ed.attachments.length; a++) {
                var att = ed.attachments[a];
                var p = (typeof att === "string") ? att : (att.path || "");
                var n = (typeof att === "object" && att.name) ? att.name : (p.substring(p.lastIndexOf("/") + 1) || p);
                if (p !== "")
                    attachmentModel.append({"filePath": p, "fileName": n});
            }
        }

        notifModel.clear();
        if (ed && ed.notifications !== undefined && ed.notifications !== null) {
            for (var nn = 0; nn < ed.notifications.length; nn++) {
                _appendNotif(ed.notifications[nn]);
            }
        } else if (form.defaultNotifications && form.defaultNotifications.length > 0) {
            for (var dn = 0; dn < form.defaultNotifications.length; dn++) {
                _appendNotif(form.defaultNotifications[dn]);
            }
        }
    }

    function validateAndSubmit() {
        var dateVal = dateField.text.trim();
        if (!/^\d{4}-\d{2}-\d{2}$/.test(dateVal)) {
            form.validationError = i18n("Date must use YYYY-MM-DD format.");
            dateField.forceActiveFocus();
            return;
        }
        if (!allDayCheck.checked) {
            var startMins = parseTimeMinutes(startTimeField.text);
            var endMins = parseTimeMinutes(endTimeField.text);
            if (startMins < 0 || endMins < 0) {
                form.validationError = i18n("Start and end times must be valid HH:MM values (00:00 to 23:59).");
                return;
            }
            startTimeField.text = formatMinutesHHMM(startMins);
            endTimeField.text = formatMinutesHHMM(endMins);
        }
        var linkVal = joinLinkField.text.trim();
        if (linkVal !== "" && !ThemeUtils.isValidUrl(linkVal, false)) {
            form.validationError = i18n("Join link must start with https:// or http://.");
            joinLinkField.forceActiveFocus();
            return;
        }
        form.validationError = "";
        form.saveRequested(form.collectData());
    }

    function collectData() {
        var notifs = [];
        for (var n = 0; n < notifModel.count; n++) {
            notifs.push(notifModel.get(n).minutes);
        }
        var atts = [];
        for (var a = 0; a < attachmentModel.count; a++) {
            atts.push(attachmentModel.get(a).filePath);
        }
        var titleStr = titleField.text.trim();
        var data = {
            title: titleStr,
            summary: titleStr,
            color: colorRow.selectedColor,
            date: dateField.text.trim(),
            repeats: repeatsCheck.checked,
            repeat_freq: repeatsCheck.checked ? (["DAILY","WEEKLY","MONTHLY","YEARLY"][repeatFreqCombo.currentIndex] || "WEEKLY") : "",
            all_day: allDayCheck.checked,
            start: startTimeField.text.trim(),
            end: endTimeField.text.trim(),
            join_link: joinLinkField.text.trim(),
            location: locationField.text.trim(),
            description: descriptionArea.text,
            notifications: notifs,
            attachments: atts,
            target: form.targetStore
        };
        if (form.isEdit && form.editData) {
            var uidVal = form.editData.master_uid || form.editData.uid;
            if (uidVal) data.uid = uidVal;
        }
        return data;
    }

    component FieldHeading: RowLayout {
        property string iconName: ""
        property string headingText: ""
        spacing: 6
        Kirigami.Icon {
            visible: iconName !== ""
            source: iconName
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            color: form.subTextCol
        }
        PlasmaComponents3.Label {
            textFormat: Text.PlainText
            text: headingText
            font.family: form.fontFamily
            font.pixelSize: 12
            font.bold: true
            color: form.subTextCol
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: form.validationError !== ""
            text: form.validationError
            showCloseButton: true
            onVisibleChanged: if (!visible) form.validationError = ""
        }

        QQC2.ScrollView {
            id: formScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            ColumnLayout {
                width: formScroll.availableWidth > 0 ? formScroll.availableWidth : formScroll.width
                spacing: Kirigami.Units.smallSpacing

                QQC2.TextField {
                    id: titleField
                    Layout.fillWidth: true
                    placeholderText: form.targetStore === "alarms" ? i18n("Add alarm title") : i18n("Event title")
                    font.family: form.fontFamily
                    font.pixelSize: 15
                    font.bold: true
                    Accessible.name: form.targetStore === "alarms" ? i18n("Alarm title") : i18n("Event title")
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: 2
                    color: form.accentCol
                }

                FieldHeading {
                    headingText: i18n("Color")
                }
                Flow {
                    id: colorRow
                    Layout.fillWidth: true
                    spacing: 2
                    property string selectedColor: form.targetStore === "alarms" ? "#c62828" : ThemeUtils.CATEGORY_PALETTE[3]

                    Repeater {
                        model: form.eventColorPalette
                        delegate: ColorSwatchButton {
                            required property string modelData
                            swatchColor: modelData
                            focusRingColor: form.accentCol
                            labelInkColor: form.textCol
                            selected: colorRow.selectedColor.toLowerCase() === modelData.toLowerCase()
                            accessibleLabel: i18n("Color %1", modelData)
                            onClicked: colorRow.selectedColor = modelData
                        }
                    }

                    ColorSwatchButton {
                        customPicker: true
                        focusRingColor: form.accentCol
                        labelInkColor: form.textCol
                        accessibleLabel: i18n("Custom color picker")
                        onClicked: formColorDialog.open()
                    }

                    ColorDialog {
                        id: formColorDialog
                        title: form.targetStore === "alarms" ? i18n("Alarm Color") : i18n("Event Color")
                        selectedColor: colorRow.selectedColor
                        onAccepted: colorRow.selectedColor = selectedColor.toString()
                    }
                }

                FieldHeading {
                    iconName: "view-calendar"
                    headingText: i18n("Date & Schedule")
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.TextField {
                        id: dateField
                        Layout.fillWidth: true
                        placeholderText: "YYYY-MM-DD"
                        text: Qt.formatDate(form.defaultDate || new Date(), "yyyy-MM-dd")
                        font.family: form.fontFamily
                        Accessible.name: i18n("Event date (YYYY-MM-DD)")
                        validator: RegularExpressionValidator { regularExpression: /\d{4}-\d{2}-\d{2}/ }
                    }
                    QQC2.CheckBox {
                        id: repeatsCheck
                        text: i18n("Repeats")
                        checked: false
                        palette.windowText: form.textCol
                        contentItem: PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: repeatsCheck.text
                            font.family: form.fontFamily
                            font.pixelSize: 12
                            color: form.textCol
                            leftPadding: repeatsCheck.indicator.width + repeatsCheck.spacing
                            verticalAlignment: Text.AlignVCenter
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
                QQC2.ComboBox {
                    id: repeatFreqCombo
                    visible: repeatsCheck.checked
                    model: [i18n("Daily"), i18n("Weekly"), i18n("Monthly"), i18n("Yearly")]
                    Layout.fillWidth: true
                    Accessible.name: i18n("Repeat frequency")
                }

                QQC2.CheckBox {
                    id: allDayCheck
                    text: i18n("All day")
                    checked: false
                    palette.windowText: form.textCol
                    contentItem: PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: allDayCheck.text
                        font.family: form.fontFamily
                        font.pixelSize: 12
                        color: form.textCol
                        leftPadding: allDayCheck.indicator.width + allDayCheck.spacing
                        verticalAlignment: Text.AlignVCenter
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
                GridLayout {
                    visible: !allDayCheck.checked
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: Kirigami.Units.smallSpacing
                    rowSpacing: 4

                    PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: form.targetStore === "alarms" ? i18n("Time:") : i18n("Start:")
                        font.pixelSize: 12
                        color: form.subTextCol
                    }
                    QQC2.TextField {
                        id: startTimeField
                        placeholderText: "HH:MM"
                        text: "09:00"
                        Layout.fillWidth: true
                        Layout.minimumHeight: 40
                        font.family: "monospace"
                        Accessible.name: i18n("Start time (HH:MM)")
                        validator: RegularExpressionValidator { regularExpression: /\d{1,2}:\d{2}/ }
                        onTextEdited: {
                            if (form.targetStore === "alarms") {
                                endTimeField.text = text;
                            }
                        }
                    }
                    PlasmaComponents3.ToolButton {
                        id: startClockBtn
                        objectName: "startClockButton"
                        implicitWidth: 44
                        implicitHeight: 44
                        icon.name: "clock"
                        display: PlasmaComponents3.AbstractButton.IconOnly
                        Accessible.name: i18n("Choose start time with clock dial")
                        QQC2.ToolTip.text: i18n("Pick time with clock dial")
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                        QQC2.ToolTip.visible: hovered || visualFocus
                        onClicked: form.openTimePicker("start", startClockBtn)
                    }

                    PlasmaComponents3.Label {
                        visible: form.targetStore !== "alarms"
                        textFormat: Text.PlainText
                        text: i18n("End:")
                        font.pixelSize: 12
                        color: form.subTextCol
                    }
                    QQC2.TextField {
                        id: endTimeField
                        visible: form.targetStore !== "alarms"
                        placeholderText: "HH:MM"
                        text: "10:00"
                        Layout.fillWidth: true
                        Layout.minimumHeight: 40
                        font.family: "monospace"
                        Accessible.name: i18n("End time (HH:MM)")
                        validator: RegularExpressionValidator { regularExpression: /\d{1,2}:\d{2}/ }
                    }
                    PlasmaComponents3.ToolButton {
                        id: endClockBtn
                        visible: form.targetStore !== "alarms"
                        implicitWidth: 44
                        implicitHeight: 44
                        icon.name: "clock"
                        display: PlasmaComponents3.AbstractButton.IconOnly
                        Accessible.name: i18n("Choose end time with clock dial")
                        QQC2.ToolTip.text: i18n("Pick end time with clock dial")
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                        QQC2.ToolTip.visible: hovered || visualFocus
                        onClicked: form.openTimePicker("end", endClockBtn)
                    }
                }

                TimePickerPopup {
                    id: timePickerPopup
                    accentCol: form.accentCol
                    textCol: form.textCol
                    subTextCol: form.subTextCol
                    bgCol: form.bgCol
                    useCustomTheme: form.useCustomTheme
                    fontFamily: form.fontFamily
                    use24Hour: form.use24Hour
                    onTimeAccepted: function(hhmm) {
                        if (form.activeTimeTarget === "end") {
                            endTimeField.text = hhmm;
                        } else {
                            startTimeField.text = hhmm;
                            var startM = form.parseTimeMinutes(hhmm);
                            var endM = form.parseTimeMinutes(endTimeField.text);
                            if (form.targetStore === "alarms") {
                                endTimeField.text = hhmm;
                            } else if (startM >= 0 && (endM < 0 || endM <= startM)) {
                                endTimeField.text = form.formatMinutesHHMM(Math.min(23 * 60 + 59, startM + 60));
                            }
                        }
                    }
                }

                FieldHeading {
                    iconName: "internet-services"
                    headingText: i18n("Join Link")
                }
                QQC2.TextField {
                    id: joinLinkField
                    Layout.fillWidth: true
                    placeholderText: "https://meet.example.com/..."
                    font.family: form.fontFamily
                    Accessible.name: i18n("Meeting URL")
                }

                FieldHeading {
                    iconName: "mark-location"
                    headingText: i18n("Location")
                }
                QQC2.TextField {
                    id: locationField
                    Layout.fillWidth: true
                    placeholderText: i18n("Location")
                    font.family: form.fontFamily
                    Accessible.name: i18n("Event location")
                }

                FieldHeading {
                    iconName: "format-justify-left"
                    headingText: i18n("Description")
                }
                QQC2.TextArea {
                    id: descriptionArea
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    placeholderText: i18n("Description...")
                    wrapMode: Text.Wrap
                    font.family: form.fontFamily
                    Accessible.name: i18n("Event description")
                }

                FieldHeading {
                    iconName: "mail-attachment"
                    headingText: i18n("Attachments")
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        id: attachmentRepeater
                        model: ListModel { id: attachmentModel }
                        delegate: Rectangle {
                            required property int index
                            required property string filePath
                            required property string fileName
                            implicitWidth: attChipRow.implicitWidth + 12
                            implicitHeight: 44
                            radius: 6
                            color: Qt.rgba(form.accentCol.r, form.accentCol.g, form.accentCol.b, 0.16)
                            border.width: 1
                            border.color: Qt.rgba(form.textCol.r, form.textCol.g, form.textCol.b, 0.35)
                            Row {
                                id: attChipRow
                                anchors.centerIn: parent
                                spacing: 4
                                PlasmaComponents3.Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: fileName
                                    font.pixelSize: 12
                                    color: form.textCol
                                }
                                PlasmaComponents3.ToolButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon.name: "dialog-close"
                                    icon.width: 14
                                    icon.height: 14
                                    implicitWidth: 44
                                    implicitHeight: 44
                                    Accessible.name: i18n("Remove attachment %1", fileName)
                                    QQC2.ToolTip.text: i18n("Remove attachment")
                                    QQC2.ToolTip.visible: hovered || activeFocus
                                    onClicked: attachmentModel.remove(index)
                                }
                            }
                        }
                    }
                }
                PlasmaComponents3.ToolButton {
                    Layout.minimumHeight: 44
                    icon.name: "list-add"
                    text: i18n("Add Attachment")
                    font.pixelSize: 12
                    Accessible.name: text
                    onClicked: formAttachmentDialog.open()
                }
                FileDialog {
                    id: formAttachmentDialog
                    title: i18n("Select Attachment")
                    onAccepted: {
                        var path = selectedFile.toString().replace("file://", "");
                        var name = path.substring(path.lastIndexOf("/") + 1);
                        attachmentModel.append({"filePath": path, "fileName": name});
                    }
                }

                FieldHeading {
                    iconName: "notifications"
                    headingText: i18n("Notifications")
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        id: notifRepeater
                        model: ListModel { id: notifModel }
                        delegate: RowLayout {
                            required property int index
                            required property int minutes
                            required property bool isCustom
                            Layout.fillWidth: true
                            spacing: 4
                            QQC2.ComboBox {
                                id: notifPresetCombo
                                model: [
                                    i18n("At time of event"),
                                    i18n("5 min"),
                                    i18n("10 min"),
                                    i18n("15 min"),
                                    i18n("30 min"),
                                    i18n("1 hour"),
                                    i18n("2 hours"),
                                    i18n("Custom")
                                ]
                                Accessible.name: i18n("Notification timing")
                                currentIndex: {
                                    if (isCustom) return 7;
                                    var m = minutes;
                                    if (m === 0)   return 0;
                                    if (m === 5)   return 1;
                                    if (m === 10)  return 2;
                                    if (m === 15)  return 3;
                                    if (m === 30)  return 4;
                                    if (m === 60)  return 5;
                                    if (m === 120) return 6;
                                    return 7;
                                }
                                onActivated: function(idx) {
                                    var vals = [0, 5, 10, 15, 30, 60, 120, -1];
                                    if (vals[idx] >= 0) {
                                        notifModel.set(index, {"minutes": vals[idx], "isCustom": false});
                                    } else {
                                        notifModel.setProperty(index, "isCustom", true);
                                    }
                                }
                                Layout.fillWidth: true
                            }
                            QQC2.SpinBox {
                                visible: isCustom || notifPresetCombo.currentIndex === 7
                                from: 0
                                to: 10080
                                value: minutes
                                Accessible.name: i18n("Custom notification minutes")
                                onValueModified: notifModel.setProperty(index, "minutes", value)
                                Layout.preferredWidth: 80
                            }
                            PlasmaComponents3.ToolButton {
                                icon.name: "dialog-close"
                                icon.width: 14
                                icon.height: 14
                                implicitWidth: 44
                                implicitHeight: 44
                                Accessible.name: i18n("Remove notification")
                                QQC2.ToolTip.text: i18n("Remove")
                                QQC2.ToolTip.visible: hovered || activeFocus
                                onClicked: notifModel.remove(index)
                            }
                        }
                    }
                }
                PlasmaComponents3.ToolButton {
                    Layout.minimumHeight: 44
                    icon.name: "list-add"
                    text: i18n("Add Notification")
                    font.pixelSize: 12
                    Accessible.name: text
                    onClicked: form._appendNotif(form.targetStore === "alarms" ? 0 : 15)
                }

                Item { Layout.preferredHeight: Kirigami.Units.smallSpacing }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            visible: form.showBackButton || form.showSaveButton

            ActionButton {
                visible: form.showBackButton
                variant: "subtle"
                accentColor: form.accentCol
                textColor: form.textCol
                subTextColor: form.subTextCol
                surfaceColor: form.bgCol
                fontFamily: form.fontFamily
                iconSource: "go-previous"
                text: i18n("Back")
                Accessible.name: i18n("Back to Clock Tools")
                onClicked: form.backRequested()
            }

            Item { Layout.fillWidth: true }

            ActionButton {
                objectName: "saveEventButton"
                visible: form.showSaveButton
                variant: "primary"
                accentColor: form.accentCol
                textColor: form.textCol
                subTextColor: form.subTextCol
                surfaceColor: form.bgCol
                fontFamily: form.fontFamily
                iconSource: "document-save"
                text: form.targetStore === "alarms"
                    ? (form.isEdit ? i18n("Update Alarm") : i18n("Save Alarm"))
                    : (form.isEdit ? i18n("Update Event") : i18n("Save Event"))
                onClicked: form.validateAndSubmit()
            }
        }
    }
}
