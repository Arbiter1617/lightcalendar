/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Accessible 44x44px icon-only QQC2 toolbar button for KCM configuration pages.
 */

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.ToolButton {
    property string tooltipText: ""

    implicitWidth: 44
    implicitHeight: 44
    display: QQC2.AbstractButton.IconOnly
    Accessible.name: tooltipText
    QQC2.ToolTip.text: tooltipText
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    QQC2.ToolTip.visible: tooltipText !== "" && (hovered || visualFocus)
}
