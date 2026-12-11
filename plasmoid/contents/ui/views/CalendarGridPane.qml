/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Right-pane calendar grid switcher (days, months, years) for Light Calendar.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../components"

Loader {
    id: gridPane

    required property var root
    property int firstDayOfWeek: 0

    sourceComponent: {
        if (root.currentView === "months") return monthsGridComp;
        if (root.currentView === "years")  return yearsGridComp;
        return daysGridComp;
    }

    component GridTile: ThemedButtonBase {
        id: tile
        property bool tileSelected: false
        property bool tileCurrent: false
        property bool prominentOutline: false

        theme: gridPane.root
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 44
        bgColor: tile.down
            ? Qt.rgba(gridPane.root.accentCol.r, gridPane.root.accentCol.g, gridPane.root.accentCol.b, 0.28)
            : (tile.tileSelected
                ? Qt.rgba(gridPane.root.accentCol.r, gridPane.root.accentCol.g, gridPane.root.accentCol.b, 0.22)
                : (tile.tileCurrent
                    ? Qt.rgba(gridPane.root.accentCol.r, gridPane.root.accentCol.g, gridPane.root.accentCol.b, 0.2)
                    : (tile.hovered ? Qt.rgba(gridPane.root.textCol.r, gridPane.root.textCol.g, gridPane.root.textCol.b, 0.1) : "transparent")))
        borderWidth: tile.activeFocus ? 2 : (tile.prominentOutline ? ((tile.tileSelected || tile.tileCurrent) ? 2 : 0) : (tile.tileCurrent ? 1 : 0))
        borderColor: tile.activeFocus
            ? gridPane.root.textCol
            : (tile.tileSelected
                ? gridPane.root.accentCol
                : (tile.tileCurrent
                    ? Qt.rgba(gridPane.root.accentCol.r, gridPane.root.accentCol.g, gridPane.root.accentCol.b, tile.prominentOutline ? 0.72 : 1.0)
                    : "transparent"))
    }

    Component {
        id: daysGridComp
        ColumnLayout {
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: {
                        var days = [i18n("Sun"), i18n("Mon"), i18n("Tue"), i18n("Wed"), i18n("Thu"), i18n("Fri"), i18n("Sat")];
                        if (gridPane.firstDayOfWeek === 1) {
                            days = [i18n("Mon"), i18n("Tue"), i18n("Wed"), i18n("Thu"), i18n("Fri"), i18n("Sat"), i18n("Sun")];
                        }
                        return days;
                    }
                    delegate: Item {
                        required property string modelData
                        Layout.fillWidth: true
                        implicitHeight: 28
                        PlasmaComponents3.Label {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: modelData
                            font.family: gridPane.root.fontFamily
                            font.pixelSize: gridPane.root.fontBody
                            font.weight: Font.Medium
                            color: gridPane.root.textCol
                            opacity: 0.9
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7
                rowSpacing: 2
                columnSpacing: 2

                Repeater {
                    model: 42
                    delegate: GridTile {
                        id: dayCell
                        required property int index
                        property date cellDate: gridPane.root.computeCellDate(index)
                        property bool isCurrentMonth: cellDate.getMonth() === gridPane.root.displayedMonth.getMonth()
                            && cellDate.getFullYear() === gridPane.root.displayedMonth.getFullYear()
                        property bool isToday: {
                            var _t = gridPane.root.clockTick;
                            var now = gridPane.root.currentTodayDate();
                            return cellDate.getFullYear() === now.getFullYear()
                                && cellDate.getMonth() === now.getMonth()
                                && cellDate.getDate() === now.getDate();
                        }
                        property bool isSelected: cellDate.getFullYear() === gridPane.root.selectedDate.getFullYear()
                            && cellDate.getMonth() === gridPane.root.selectedDate.getMonth()
                            && cellDate.getDate() === gridPane.root.selectedDate.getDate()

                        tileSelected: isSelected
                        tileCurrent: isToday
                        prominentOutline: true
                        Accessible.name: {
                            var label = Qt.formatDate(cellDate, "dddd, d MMMM yyyy");
                            if (isToday) label += ", " + i18n("Today");
                            if (isSelected) label += ", " + i18n("Selected");
                            return label;
                        }
                        onClicked: {
                            gridPane.root.selectedDate = cellDate;
                            if (!isCurrentMonth) {
                                gridPane.root.displayedMonth = new Date(cellDate.getFullYear(), cellDate.getMonth(), 1);
                            }
                        }

                        contentItem: ColumnLayout {
                            spacing: 2
                            Item { Layout.fillHeight: true }
                            Row {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 2
                                Repeater {
                                    model: gridPane.root.getEventDotsForDate(dayCell.cellDate)
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 5
                                        height: 5
                                        radius: 2
                                        color: modelData
                                    }
                                }
                            }
                            PlasmaComponents3.Label {
                                textFormat: Text.PlainText
                                text: dayCell.cellDate.getDate()
                                font.family: gridPane.root.fontFamily
                                font.pixelSize: gridPane.root.fontSection
                                font.bold: dayCell.isToday || dayCell.isSelected
                                color: dayCell.isCurrentMonth ? gridPane.root.textCol : gridPane.root.subTextCol
                                opacity: dayCell.isCurrentMonth ? 1.0 : 0.65
                                Layout.alignment: Qt.AlignHCenter
                            }
                            Item { Layout.fillHeight: true }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: monthsGridComp
        GridLayout {
            columns: 4
            rowSpacing: Kirigami.Units.smallSpacing
            columnSpacing: Kirigami.Units.smallSpacing

            Repeater {
                model: [
                    i18n("Jan"), i18n("Feb"), i18n("Mar"), i18n("Apr"),
                    i18n("May"), i18n("Jun"), i18n("Jul"), i18n("Aug"),
                    i18n("Sep"), i18n("Oct"), i18n("Nov"), i18n("Dec")
                ]
                delegate: GridTile {
                    id: monthCell
                    required property string modelData
                    required property int index
                    tileCurrent: {
                        var _t = gridPane.root.clockTick;
                        var now = gridPane.root.currentTodayDate();
                        return index === now.getMonth()
                            && gridPane.root.displayedMonth.getFullYear() === now.getFullYear();
                    }
                    Accessible.name: modelData + " " + gridPane.root.displayedMonth.getFullYear()
                    onClicked: {
                        gridPane.root.displayedMonth = new Date(gridPane.root.displayedMonth.getFullYear(), index, 1);
                        gridPane.root.currentView = "days";
                    }
                    contentItem: PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: monthCell.modelData
                        font.family: gridPane.root.fontFamily
                        font.pixelSize: gridPane.root.fontSection
                        font.bold: monthCell.tileCurrent
                        color: gridPane.root.textCol
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }

    Component {
        id: yearsGridComp
        GridLayout {
            id: yearsGrid
            columns: 4
            rowSpacing: Kirigami.Units.smallSpacing
            columnSpacing: Kirigami.Units.smallSpacing

            property int baseYear: Math.floor(gridPane.root.displayedMonth.getFullYear() / 12) * 12

            Repeater {
                model: 12
                delegate: GridTile {
                    id: yearCell
                    required property int index
                    readonly property int yearVal: yearsGrid.baseYear + index
                    tileCurrent: {
                        var _t = gridPane.root.clockTick;
                        return yearVal === gridPane.root.currentTodayDate().getFullYear();
                    }
                    Accessible.name: String(yearVal)
                    onClicked: {
                        gridPane.root.displayedMonth = new Date(yearVal, gridPane.root.displayedMonth.getMonth(), 1);
                        gridPane.root.currentView = "months";
                    }
                    contentItem: PlasmaComponents3.Label {
                        textFormat: Text.PlainText
                        text: yearCell.yearVal
                        font.family: gridPane.root.fontFamily
                        font.pixelSize: gridPane.root.fontSection
                        font.bold: yearCell.tileCurrent
                        color: gridPane.root.textCol
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
}
