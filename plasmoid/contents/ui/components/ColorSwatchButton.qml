/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Accessible 44x44px color swatch selector supporting keyboard focus,
 *  Space/Enter activation, tooltip on hover or focus, and high-contrast ring.
 */

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "../../code/ThemeUtils.js" as ThemeUtils

QQC2.AbstractButton {
    id: swatch

    property color swatchColor: "#3daee9"
    property color focusRingColor: Kirigami.Theme.highlightColor
    property color labelInkColor: Kirigami.Theme.textColor
    property bool selected: false
    property bool customPicker: false
    property string accessibleLabel: swatchColor.toString()

    implicitWidth: 44
    implicitHeight: 44
    checkable: !customPicker
    checked: selected
    activeFocusOnTab: true
    focusPolicy: Qt.StrongFocus

    Accessible.role: customPicker ? Accessible.Button : Accessible.RadioButton
    Accessible.name: swatch.accessibleLabel
    Accessible.checked: swatch.selected

    QQC2.ToolTip.text: swatch.accessibleLabel
    QQC2.ToolTip.visible: swatch.hovered || swatch.activeFocus

    Keys.onReturnPressed: function(event) {
        if (swatch.enabled) {
            event.accepted = true;
            swatch.clicked();
        }
    }
    Keys.onEnterPressed: function(event) {
        if (swatch.enabled) {
            event.accepted = true;
            swatch.clicked();
        }
    }

    background: Rectangle {
        radius: 6
        color: swatch.down
            ? Qt.rgba(swatch.labelInkColor.r, swatch.labelInkColor.g, swatch.labelInkColor.b, 0.16)
            : (swatch.hovered
                ? Qt.rgba(swatch.labelInkColor.r, swatch.labelInkColor.g, swatch.labelInkColor.b, 0.08)
                : "transparent")
        border.width: swatch.activeFocus ? 2 : 0
        border.color: swatch.focusRingColor
    }

    contentItem: Item {
        Rectangle {
            anchors.centerIn: parent
            width: 28
            height: 28
            radius: 6
            color: swatch.customPicker ? "transparent" : swatch.swatchColor
            border.width: swatch.selected ? 2 : 1
            border.color: swatch.selected
                ? swatch.labelInkColor
                : Qt.rgba(swatch.labelInkColor.r, swatch.labelInkColor.g, swatch.labelInkColor.b, 0.45)

            Kirigami.Icon {
                anchors.centerIn: parent
                visible: swatch.customPicker || swatch.selected
                width: 14
                height: 14
                source: swatch.customPicker ? "list-add" : "checkmark"
                color: swatch.customPicker
                    ? swatch.labelInkColor
                    : ThemeUtils.contrastInk(swatch.swatchColor)
            }
        }
    }

    HoverHandler {
        cursorShape: swatch.enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
    }
}
