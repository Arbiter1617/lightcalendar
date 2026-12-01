/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Compact representation (taskbar clock) for Light Calendar.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components 3.0 as PlasmaComponents3

MouseArea {
    id: compactRoot

    required property var root

    property bool wasExpanded: false
    readonly property bool isVerticalPanel: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property bool isStackedWithDate: Plasmoid.configuration.clockLayout === 0 && Plasmoid.configuration.showDate
    readonly property real panelH: isVerticalPanel
        ? Math.max(24, Math.min(48, width > 0 ? width * 0.72 : 32))
        : Math.max(22, height > 0 ? height : 40)
    // Match KDE Digital Clock proportions: time scales to ~58% of inner panel height, date to 80% of time.
    readonly property int autoTimePx: isStackedWithDate
        ? Math.max(11, Math.min(40, Math.round(panelH * 0.58)))
        : Math.max(12, Math.min(44, Math.round(panelH * 0.68)))
    readonly property int autoDatePx: Math.max(10, Math.min(32, Math.round(autoTimePx * 0.80)))

    Layout.minimumWidth: isVerticalPanel ? 0 : (compactLayout.implicitWidth + 14)
    Layout.preferredWidth: isVerticalPanel ? -1 : (compactLayout.implicitWidth + 14)
    Layout.maximumWidth: isVerticalPanel ? Infinity : (compactLayout.implicitWidth + 14)
    Layout.fillHeight: !isVerticalPanel
    Layout.minimumHeight: isVerticalPanel ? (compactLayout.implicitHeight + 8) : 0
    Layout.preferredHeight: isVerticalPanel ? (compactLayout.implicitHeight + 8) : -1

    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton
    activeFocusOnTab: true
    onContainsMouseChanged: root.compactHovered = containsMouse
    Component.onDestruction: root.compactHovered = false

    Accessible.role: Accessible.Button
    Accessible.name: {
        var _t = root.clockTick;
        return i18n("Calendar and clock. Currently %1", root.formatTimeInTZ(Math.floor(Date.now() / 1000), root.mainTZ));
    }

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.expanded = !root.expanded;
            event.accepted = true;
        }
    }

    onPressed: wasExpanded = root.expanded
    onClicked: root.expanded = !wasExpanded

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: compactRoot.pressed
            ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
            : (compactRoot.containsMouse
                ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.08)
                : "transparent")
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        height: 2
        radius: 1
        color: root.accentCol
        visible: compactRoot.activeFocus
    }

    WheelHandler {
        enabled: Plasmoid.configuration.wheelSwitchTimeZone
        onWheel: function(event) {
            var tzList = Plasmoid.configuration.selectedTimeZones;
            if (!tzList || tzList.length === 0) return;
            var allTZ = ["Local"];
            for (var i = 0; i < tzList.length; i++) {
                if (tzList[i] !== "" && allTZ.indexOf(tzList[i]) === -1)
                    allTZ.push(tzList[i]);
            }
            var currentMain = Plasmoid.configuration.mainTimeZone;
            var idx = allTZ.indexOf(currentMain);
            if (idx < 0) idx = 0;
            if (event.angleDelta.y > 0) {
                idx = (idx + 1) % allTZ.length;
            } else {
                idx = (idx - 1 + allTZ.length) % allTZ.length;
            }
            Plasmoid.configuration.mainTimeZone = allTZ[idx];
        }
    }

    Loader {
        id: compactLayout
        anchors.centerIn: parent
        sourceComponent: Plasmoid.configuration.clockLayout === 0 ? stackedComp : sideBySideComp
    }

    Component {
        id: stackedComp
        Column {
            spacing: Plasmoid.configuration.showDate
                ? (Plasmoid.configuration.useCustomFont ? -2 : -Math.round(compactRoot.panelH * 0.24))
                : 0

            PlasmaComponents3.Label {
                id: stackedTimeLbl
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: root.formatTimeInTZ(Math.floor(Date.now() / 1000) + root.clockTick * 0, root.mainTZ, Plasmoid.configuration.showSeconds)
                font.family: root.fontFamily
                font.pixelSize: Plasmoid.configuration.useCustomFont
                    ? Plasmoid.configuration.timeFontSize
                    : compactRoot.autoTimePx
                font.bold: Plasmoid.configuration.boldTime
                horizontalAlignment: Text.AlignHCenter
            }

            PlasmaComponents3.Label {
                id: stackedDateLbl
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Plasmoid.configuration.showDate
                textFormat: Text.PlainText
                text: {
                    var _t = root.clockTick;
                    return root.formatDateInTZ(root.mainTZ);
                }
                font.family: root.fontFamily
                font.pixelSize: Plasmoid.configuration.useCustomFont
                    ? Plasmoid.configuration.dateFontSize
                    : compactRoot.autoDatePx
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    Component {
        id: sideBySideComp
        Row {
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents3.Label {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.formatTimeInTZ(Math.floor(Date.now() / 1000) + root.clockTick * 0, root.mainTZ, Plasmoid.configuration.showSeconds)
                font.family: root.fontFamily
                font.pixelSize: Plasmoid.configuration.useCustomFont
                    ? Plasmoid.configuration.timeFontSize
                    : compactRoot.autoTimePx
                font.bold: Plasmoid.configuration.boldTime
            }
            PlasmaComponents3.Label {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                visible: Plasmoid.configuration.showDate
                text: {
                    var _t = root.clockTick;
                    return root.formatDateInTZ(root.mainTZ);
                }
                font.family: root.fontFamily
                font.pixelSize: Plasmoid.configuration.useCustomFont
                    ? Plasmoid.configuration.dateFontSize
                    : compactRoot.autoDatePx
            }
        }
    }
}
