/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Appearance configuration page for Light Calendar.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

KCM.SimpleKCM {
    id: root

    property alias cfg_useCustomTheme: useCustomThemeCheck.checked
    property alias cfg_bgMode: bgModeCombo.currentIndex
    property double cfg_bgOpacity
    property string cfg_solidColor
    property string cfg_gradStartColor
    property string cfg_gradEndColor
    property alias cfg_gradOrientation: gradOrientationCombo.currentIndex
    property string cfg_bgImagePath
    property string cfg_slideshowFolder
    property alias cfg_slideshowIntervalSec: slideshowIntervalSpin.value
    property double cfg_bgImageDim
    property string cfg_accentColor
    property string cfg_textColor
    property string cfg_subTextColor
    property alias cfg_borderRadius: borderRadiusSpin.value

    property bool cfg_useCustomFont
    property string cfg_customFontFamily
    property alias cfg_timeFontSize: timeFontSizeSpin.value
    property alias cfg_dateFontSize: dateFontSizeSpin.value
    property alias cfg_boldTime: boldTimeCheck.checked

    property string cfg_timeFormat
    property alias cfg_showSeconds: showSecondsCheck.checked
    property alias cfg_showDate: showDateCheck.checked
    property string cfg_dateFormat
    property alias cfg_clockLayout: clockLayoutCombo.currentIndex
    property alias cfg_firstDayOfWeek: firstDayCombo.currentIndex

    property string hexErrorMessage: ""
    property var pendingColorCallback: null

    function openColorPicker(currentColor, dialogTitle, onChosen) {
        root.pendingColorCallback = onChosen || null;
        sharedColorDialog.title = dialogTitle || i18n("Choose Color");
        sharedColorDialog.selectedColor = currentColor;
        sharedColorDialog.open();
    }

    Component.onDestruction: {
        if (sharedColorDialog.visible) sharedColorDialog.close();
        if (bgImageFileDialog.visible) bgImageFileDialog.close();
        if (slideshowFolderDialog.visible) slideshowFolderDialog.close();
        if (fontDialog.visible) fontDialog.close();
    }

    ColorDialog {
        id: sharedColorDialog
        onAccepted: {
            if (root.pendingColorCallback) {
                root.pendingColorCallback(selectedColor.toString());
            }
            root.pendingColorCallback = null;
        }
        onRejected: root.pendingColorCallback = null
    }

    FileDialog {
        id: bgImageFileDialog
        title: i18n("Choose Background Image")
        nameFilters: [i18n("Image files (*.png *.jpg *.jpeg *.bmp *.webp *.svg)")]
        onAccepted: {
            var path = selectedFile.toString().replace("file://", "");
            cfg_bgImagePath = path;
            bgImagePathField.text = path;
        }
    }

    FolderDialog {
        id: slideshowFolderDialog
        title: i18n("Choose Slideshow Folder")
        onAccepted: {
            var path = selectedFolder.toString().replace("file://", "");
            cfg_slideshowFolder = path;
            slideshowFolderField.text = path;
        }
    }

    FontDialog {
        id: fontDialog
        title: i18n("Choose Font")
        onAccepted: cfg_customFontFamily = selectedFont.family
    }

    component ColorPickerRow: RowLayout {
        id: pickerRow
        property string fieldLabel: ""
        property string colorValue: "#1e2026"
        property string dialogTitle: i18n("Choose Color")
        signal colorChosen(string newHex)

        Kirigami.FormData.label: fieldLabel
        spacing: Kirigami.Units.smallSpacing

        ColorSwatchButton {
            swatchColor: pickerRow.colorValue
            selected: false
            accessibleLabel: i18n("Pick %1", pickerRow.fieldLabel.replace(/:$/, ""))
            onClicked: root.openColorPicker(pickerRow.colorValue, pickerRow.dialogTitle, function(newHex) {
                hexField.text = newHex;
                root.hexErrorMessage = "";
                pickerRow.colorChosen(newHex);
            })
        }

        QQC2.TextField {
            id: hexField
            text: pickerRow.colorValue
            Layout.preferredWidth: Kirigami.Units.gridUnit * 7
            Accessible.name: i18n("%1 hex value", pickerRow.fieldLabel.replace(/:$/, ""))
            onEditingFinished: {
                var candidate = text.trim();
                if (candidate.length > 0 && candidate.charAt(0) !== "#") {
                    candidate = "#" + candidate;
                }
                var validated = ThemeUtils.validHexOrFallback(candidate, "");
                if (validated === "") {
                    root.hexErrorMessage = i18n("Invalid hex color '%1'. Expected #RRGGBB.", text);
                    text = pickerRow.colorValue;
                } else {
                    root.hexErrorMessage = "";
                    pickerRow.colorChosen(validated);
                }
            }
        }
    }

    component PercentSliderRow: RowLayout {
        id: sliderRow
        property string fieldLabel: ""
        property double sliderValue: 1.0
        property double minValue: 0.0
        property string accessibleName: ""
        signal valueMoved(double val)

        Kirigami.FormData.label: fieldLabel
        spacing: Kirigami.Units.smallSpacing

        QQC2.Slider {
            id: innerSlider
            from: sliderRow.minValue
            to: 1.0
            stepSize: 0.01
            value: sliderRow.sliderValue
            onMoved: sliderRow.valueMoved(value)
            Layout.fillWidth: true
            Accessible.name: sliderRow.accessibleName
        }
        QQC2.Label {
            text: Math.round(innerSlider.value * 100) + "%"
            Layout.preferredWidth: Kirigami.Units.gridUnit * 3
            horizontalAlignment: Text.AlignRight
        }
    }

    Kirigami.FormLayout {
        id: formLayout

        Kirigami.InlineMessage {
            Kirigami.FormData.label: ""
            Layout.fillWidth: true
            type: Kirigami.MessageType.Warning
            visible: root.hexErrorMessage !== ""
            text: root.hexErrorMessage
            showCloseButton: true
            onVisibleChanged: if (!visible) root.hexErrorMessage = ""
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Theme")
        }

        QQC2.CheckBox {
            id: useCustomThemeCheck
            Kirigami.FormData.label: i18n("Custom theme:")
            text: i18n("Use custom theme & background (uncheck for System Default)")
        }

        QQC2.ComboBox {
            id: bgModeCombo
            Kirigami.FormData.label: i18n("Background mode:")
            model: [
                i18n("Solid Color"),
                i18n("Gradient Colors"),
                i18n("Single Image"),
                i18n("Image Slideshow")
            ]
            enabled: cfg_useCustomTheme
        }

        PercentSliderRow {
            fieldLabel: i18n("Opacity:")
            enabled: cfg_useCustomTheme
            minValue: 0.05
            sliderValue: cfg_bgOpacity
            accessibleName: i18n("Background opacity")
            onValueMoved: function(val) { cfg_bgOpacity = val; }
        }

        ColorPickerRow {
            fieldLabel: i18n("Solid color:")
            visible: cfg_useCustomTheme && cfg_bgMode === 0
            colorValue: cfg_solidColor
            dialogTitle: i18n("Choose Solid Color")
            onColorChosen: function(newHex) { cfg_solidColor = newHex; }
        }

        ColorPickerRow {
            fieldLabel: i18n("Start color:")
            visible: cfg_useCustomTheme && cfg_bgMode === 1
            colorValue: cfg_gradStartColor
            dialogTitle: i18n("Choose Gradient Start Color")
            onColorChosen: function(newHex) { cfg_gradStartColor = newHex; }
        }

        ColorPickerRow {
            fieldLabel: i18n("End color:")
            visible: cfg_useCustomTheme && cfg_bgMode === 1
            colorValue: cfg_gradEndColor
            dialogTitle: i18n("Choose Gradient End Color")
            onColorChosen: function(newHex) { cfg_gradEndColor = newHex; }
        }

        QQC2.ComboBox {
            id: gradOrientationCombo
            Kirigami.FormData.label: i18n("Gradient orientation:")
            visible: cfg_useCustomTheme && cfg_bgMode === 1
            model: [i18n("Vertical"), i18n("Horizontal")]
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Background image:")
            visible: cfg_useCustomTheme && cfg_bgMode === 2
            spacing: Kirigami.Units.smallSpacing

            QQC2.TextField {
                id: bgImagePathField
                text: cfg_bgImagePath
                Layout.fillWidth: true
                readOnly: true
                placeholderText: i18n("No image selected")
            }
            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "document-open"
                text: i18n("Browse")
                onClicked: bgImageFileDialog.open()
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Slideshow folder:")
            visible: cfg_useCustomTheme && cfg_bgMode === 3
            spacing: Kirigami.Units.smallSpacing

            QQC2.TextField {
                id: slideshowFolderField
                text: cfg_slideshowFolder
                Layout.fillWidth: true
                readOnly: true
                placeholderText: i18n("No folder selected")
            }
            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "folder-open"
                text: i18n("Browse")
                onClicked: slideshowFolderDialog.open()
            }
        }

        QQC2.SpinBox {
            id: slideshowIntervalSpin
            Kirigami.FormData.label: i18n("Slideshow interval (sec):")
            visible: cfg_useCustomTheme && cfg_bgMode === 3
            from: 5
            to: 3600
            stepSize: 5
        }

        PercentSliderRow {
            fieldLabel: i18n("Dark overlay:")
            visible: cfg_useCustomTheme && (cfg_bgMode === 2 || cfg_bgMode === 3)
            sliderValue: cfg_bgImageDim
            accessibleName: i18n("Image dark overlay opacity")
            onValueMoved: function(val) { cfg_bgImageDim = val; }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Theme Colors")
            visible: cfg_useCustomTheme
        }

        ColorPickerRow {
            fieldLabel: i18n("Accent color:")
            visible: cfg_useCustomTheme
            colorValue: cfg_accentColor
            dialogTitle: i18n("Accent Color")
            onColorChosen: function(newHex) { cfg_accentColor = newHex; }
        }

        ColorPickerRow {
            fieldLabel: i18n("Text color:")
            visible: cfg_useCustomTheme
            colorValue: cfg_textColor
            dialogTitle: i18n("Text Color")
            onColorChosen: function(newHex) { cfg_textColor = newHex; }
        }

        ColorPickerRow {
            fieldLabel: i18n("Sub-text color:")
            visible: cfg_useCustomTheme
            colorValue: cfg_subTextColor
            dialogTitle: i18n("Sub-text Color")
            onColorChosen: function(newHex) { cfg_subTextColor = newHex; }
        }

        QQC2.SpinBox {
            id: borderRadiusSpin
            Kirigami.FormData.label: i18n("Border radius:")
            enabled: cfg_useCustomTheme
            from: 0
            to: 24
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Fonts")
        }

        ColumnLayout {
            Kirigami.FormData.label: i18n("Font family:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.RadioButton {
                id: systemFontRadio
                text: i18n("System Default: %1", Qt.application.font.family)
                checked: !cfg_useCustomFont
                onClicked: cfg_useCustomFont = false
            }
            QQC2.RadioButton {
                id: customFontRadio
                text: i18n("Choose Custom Font")
                checked: cfg_useCustomFont
                onClicked: cfg_useCustomFont = true
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Custom font:")
            visible: cfg_useCustomFont
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                text: cfg_customFontFamily
                font.family: cfg_customFontFamily
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Button {
                Layout.minimumHeight: 44
                icon.name: "preferences-desktop-font"
                text: i18n("Select Font")
                onClicked: fontDialog.open()
            }
        }

        QQC2.SpinBox {
            id: timeFontSizeSpin
            Kirigami.FormData.label: i18n("Time font size (px):")
            visible: cfg_useCustomFont
            from: 10
            to: 128
        }

        QQC2.SpinBox {
            id: dateFontSizeSpin
            Kirigami.FormData.label: i18n("Date font size (px):")
            visible: cfg_useCustomFont
            from: 10
            to: 128
        }

        QQC2.CheckBox {
            id: boldTimeCheck
            Kirigami.FormData.label: i18n("Bold time:")
            text: i18n("Display time in bold weight")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Clock & Calendar Format")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Time format:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.TextField {
                id: timeFormatField
                text: cfg_timeFormat
                Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                onEditingFinished: cfg_timeFormat = text
                Accessible.name: i18n("Time format pattern")
            }
            QQC2.ComboBox {
                id: timePresetCombo
                model: ["hh:mm AP", "HH:mm", "hh:mm:ss AP", "HH:mm:ss"]
                displayText: i18n("Presets")
                onActivated: function(index) {
                    cfg_timeFormat = model[index];
                    timeFormatField.text = cfg_timeFormat;
                }
            }
        }

        QQC2.CheckBox {
            id: showSecondsCheck
            Kirigami.FormData.label: i18n("Seconds:")
            text: i18n("Show seconds")
        }

        QQC2.CheckBox {
            id: showDateCheck
            Kirigami.FormData.label: i18n("Date:")
            text: i18n("Show date on compact representation")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Date format:")
            visible: cfg_showDate
            spacing: Kirigami.Units.smallSpacing

            QQC2.TextField {
                id: dateFormatField
                text: cfg_dateFormat
                Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                onEditingFinished: cfg_dateFormat = text
                Accessible.name: i18n("Date format pattern")
            }
            QQC2.ComboBox {
                id: datePresetCombo
                model: ["dd/MM/yy", "MM/dd/yy", "yyyy-MM-dd", "ddd, MMM d"]
                displayText: i18n("Presets")
                onActivated: function(index) {
                    cfg_dateFormat = model[index];
                    dateFormatField.text = cfg_dateFormat;
                }
            }
        }

        QQC2.ComboBox {
            id: clockLayoutCombo
            Kirigami.FormData.label: i18n("Clock layout:")
            model: [i18n("Stacked (Time over Date)"), i18n("Side-by-Side")]
        }

        QQC2.ComboBox {
            id: firstDayCombo
            Kirigami.FormData.label: i18n("First day of week:")
            model: [i18n("Sunday"), i18n("Monday")]
        }
    }
}
