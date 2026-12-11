/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Accessible 44x44px clickable action button inheriting ThemedButtonBase.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "../../code/ThemeUtils.js" as ThemeUtils

ThemedButtonBase {
    id: btn

    property string variant: "primary" // "primary" | "secondary" | "subtle"
    property color accentColor: themeAccent
    property color textColor: themeText
    property color subTextColor: themeSubText
    property color surfaceColor: themeSurface
    property string fontFamily: themeFontFamily
    property string iconSource: ""

    implicitWidth: Math.max(44, rowContent.implicitWidth + 28)
    implicitHeight: 44
    Accessible.name: btn.text

    readonly property color resolvedFill: {
        if (!btn.enabled) {
            return Qt.rgba(btn.textColor.r, btn.textColor.g, btn.textColor.b, 0.08);
        }
        if (btn.variant === "primary") {
            if (btn.down) return Qt.darker(btn.accentColor, 1.15);
            if (btn.hovered) return Qt.lighter(btn.accentColor, 1.08);
            return btn.accentColor;
        }
        if (btn.variant === "secondary") {
            if (btn.down) return Qt.rgba(btn.accentColor.r, btn.accentColor.g, btn.accentColor.b, 0.34);
            if (btn.hovered) return Qt.rgba(btn.accentColor.r, btn.accentColor.g, btn.accentColor.b, 0.24);
            return Qt.rgba(btn.accentColor.r, btn.accentColor.g, btn.accentColor.b, 0.16);
        }
        if (btn.down) return Qt.rgba(btn.textColor.r, btn.textColor.g, btn.textColor.b, 0.22);
        if (btn.hovered) return Qt.rgba(btn.textColor.r, btn.textColor.g, btn.textColor.b, 0.14);
        return Qt.rgba(btn.textColor.r, btn.textColor.g, btn.textColor.b, 0.08);
    }

    readonly property color resolvedInk: {
        if (!btn.enabled) return btn.subTextColor;
        return btn.variant === "primary" ? ThemeUtils.contrastInk(btn.resolvedFill) : btn.textColor;
    }

    bgColor: btn.resolvedFill
    borderColor: btn.activeFocus
        ? btn.textColor
        : (btn.variant === "primary"
            ? Qt.darker(btn.resolvedFill, 1.2)
            : Qt.rgba(btn.textColor.r, btn.textColor.g, btn.textColor.b, btn.enabled ? 0.38 : 0.22))

    contentItem: Item {
        RowLayout {
            id: rowContent
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                visible: btn.iconSource !== ""
                source: btn.iconSource
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                color: btn.resolvedInk
            }

            QQC2.Label {
                visible: btn.text !== ""
                textFormat: Text.PlainText
                text: btn.text
                font.family: btn.fontFamily
                font.pixelSize: 13
                font.bold: btn.variant === "primary"
                color: btn.resolvedInk
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
