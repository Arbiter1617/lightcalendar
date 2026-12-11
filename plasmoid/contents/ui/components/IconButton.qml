/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Accessible 44x44px icon-only Plasma toolbar button with standardized tooltip.
 */

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

PlasmaComponents3.ToolButton {
    property string tooltipText: ""

    implicitWidth: 44
    implicitHeight: 44
    display: PlasmaComponents3.AbstractButton.IconOnly
    Accessible.name: tooltipText
    QQC2.ToolTip.text: tooltipText
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    QQC2.ToolTip.visible: tooltipText !== "" && (hovered || visualFocus)
}
