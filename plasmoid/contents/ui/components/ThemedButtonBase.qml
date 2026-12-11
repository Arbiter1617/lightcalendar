/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Shared keyboard-accessible button template with theme property delegation,
 *  Enter/Return key activation, pointer hover cursor, and rounded border surface.
 */

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.AbstractButton {
    id: control

    property var theme: null
    readonly property color themeAccent: theme ? theme.accentCol : Kirigami.Theme.highlightColor
    readonly property color themeText: theme ? theme.textCol : Kirigami.Theme.textColor
    readonly property color themeSubText: theme ? theme.subTextCol : Kirigami.Theme.disabledTextColor
    readonly property color themeSurface: theme ? theme.bgCol : Kirigami.Theme.backgroundColor
    readonly property string themeFontFamily: theme ? theme.fontFamily : Qt.application.font.family

    property real cornerRadius: 6
    property color bgColor: "transparent"
    property color borderColor: "transparent"
    property real borderWidth: activeFocus ? 2 : 1

    activeFocusOnTab: true
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.Button

    Keys.onReturnPressed: function(event) {
        if (control.enabled) {
            event.accepted = true;
            control.clicked();
        }
    }
    Keys.onEnterPressed: function(event) {
        if (control.enabled) {
            event.accepted = true;
            control.clicked();
        }
    }

    background: Rectangle {
        radius: control.cornerRadius
        color: control.bgColor
        border.width: control.borderWidth
        border.color: control.borderColor
    }

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
    }
}
