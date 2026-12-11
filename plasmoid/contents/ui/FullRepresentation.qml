/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Full popup representation for Light Calendar.
 */

import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import org.kde.plasma.extras 2.0 as PlasmaExtras
import "../code/ThemeUtils.js" as ThemeUtils
import "components"
import "views"

Item {
    id: popupRoot

    required property var root

    readonly property int targetWidth: Math.max(820, Math.round(Kirigami.Units.gridUnit * 46))
    readonly property int targetHeight: Math.max(500, Math.round(Kirigami.Units.gridUnit * 28))

    // Allow resizing across both panel popups and desktop widgets while enforcing safe split-pane minimums.
    Layout.minimumWidth: Math.max(740, Math.round(Kirigami.Units.gridUnit * 41))
    Layout.minimumHeight: Math.max(460, Math.round(Kirigami.Units.gridUnit * 25))
    Layout.preferredWidth: targetWidth
    Layout.preferredHeight: targetHeight
    Layout.maximumWidth: Infinity
    Layout.maximumHeight: Infinity

    Keys.onEscapePressed: function(event) {
        if (root.creatorOpen) {
            event.accepted = true;
            root.closeCreator();
        }
    }

    // Background layer
    Rectangle {
        anchors.fill: parent
        visible: !root.useCustom
        color: "transparent"
    }

    Rectangle {
        anchors.fill: parent
        visible: root.useCustom && Plasmoid.configuration.bgMode === 0
        color: Qt.rgba(
            Qt.color(Plasmoid.configuration.solidColor).r,
        Qt.color(Plasmoid.configuration.solidColor).g,
        Qt.color(Plasmoid.configuration.solidColor).b,
        Plasmoid.configuration.bgOpacity
        )
        radius: Plasmoid.configuration.borderRadius
    }

    Rectangle {
        anchors.fill: parent
        visible: root.useCustom && Plasmoid.configuration.bgMode === 1
        radius: Plasmoid.configuration.borderRadius
        opacity: Plasmoid.configuration.bgOpacity
        gradient: Gradient {
            orientation: Plasmoid.configuration.gradOrientation === 0
            ? Gradient.Vertical : Gradient.Horizontal
            GradientStop { position: 0.0; color: Plasmoid.configuration.gradStartColor }
            GradientStop { position: 1.0; color: Plasmoid.configuration.gradEndColor }
        }
    }

    Image {
        anchors.fill: parent
        visible: root.useCustom && (Plasmoid.configuration.bgMode === 2 || Plasmoid.configuration.bgMode === 3)
        source: {
            if (!root.expanded) return "";
            var imgPath = (Plasmoid.configuration.bgMode === 3)
                ? root.slideshowCurrentImage
                : Plasmoid.configuration.bgImagePath;
            return imgPath !== "" ? ("file://" + imgPath) : "";
        }
        cache: false
        sourceSize: Qt.size(popupRoot.width, popupRoot.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    Rectangle {
        anchors.fill: parent
        visible: root.useCustom && (Plasmoid.configuration.bgMode === 2 || Plasmoid.configuration.bgMode === 3)
        color: "black"
        opacity: Plasmoid.configuration.bgImageDim
        radius: Plasmoid.configuration.borderRadius
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Unified full-width header matching PlasmaExtras.PlasmoidHeading
        PlasmaExtras.PlasmoidHeading {
            id: popupHeader
            Layout.fillWidth: true
            leftPadding: Kirigami.Units.largeSpacing
            rightPadding: Kirigami.Units.largeSpacing
            topPadding: Kirigami.Units.smallSpacing
            bottomPadding: 0

            background.visible: !root.useCustom

            contentItem: RowLayout {
                spacing: 0

                // Left header column
                ColumnLayout {
                    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 18)
                    Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 21)
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44

                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: Qt.formatDate(root.selectedDate, "dddd, d MMMM yyyy")
                            font.family: root.fontFamily
                            font.pixelSize: root.fontTitle
                            font.weight: Font.Normal
                            color: root.textCol
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                            Layout.fillWidth: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44
                        spacing: 4

                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: {
                                if (root.leftPaneMode === "clock_hub") return i18n("Clock Tools");
                                if (root.leftPaneMode === "timer")     return i18n("Timer");
                                if (root.leftPaneMode === "pomodoro")  return i18n("Pomodoro");
                                if (root.leftPaneMode === "alarm")     return i18n("New Alarm");
                                if (root.leftPaneMode === "stopwatch") return i18n("Stopwatch");
                                return i18n("Events");
                            }
                            font.family: root.fontFamily
                            font.pixelSize: root.fontBody
                            font.weight: Font.Medium
                            color: root.subTextCol
                            verticalAlignment: Text.AlignVCenter
                            Layout.fillWidth: true
                        }

                        IconButton {
                            id: addEventButton
                            icon.name: "list-add"
                            tooltipText: i18n("New event")
                            Accessible.name: i18n("Create new event")
                            onClicked: root.openCreator(false, null, addEventButton)
                        }

                        IconButton {
                            icon.name: "chronometer"
                            highlighted: root.leftPaneMode !== "events" || root.hasRunningTimers || root.stopwatchRunning || root.pomodoroStatus === "running"
                            tooltipText: i18n("Clock Tools")
                            Accessible.name: i18n("Clock Tools: Timer, Pomodoro, Alarm, Stopwatch")
                            onClicked: {
                                root.creatorOpen = false;
                                root.leftPaneMode = (root.leftPaneMode === "events") ? "clock_hub" : "events";
                            }
                        }

                        IconButton {
                            id: syncButton
                            icon.name: "view-refresh"
                            enabled: !root.isSyncing
                            tooltipText: i18n("Refresh all calendars")
                            Accessible.name: root.isSyncing ? i18n("Refreshing calendars") : i18n("Refresh all calendars")
                            onClicked: root.triggerMasterSync()

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 1000
                                loops: Animation.Infinite
                                running: root.isSyncing && Kirigami.Units.longDuration > 0
                                onRunningChanged: if (!running) syncButton.rotation = 0
                            }
                        }
                    }
                }

                // Header center divider
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing
                    Layout.rightMargin: Kirigami.Units.largeSpacing
                    color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
                }

                // Right header column
                ColumnLayout {
                    Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 20)
                    Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 23)
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44
                        spacing: 4

                        PlasmaComponents3.Label {
                            textFormat: Text.PlainText
                            text: {
                                if (root.currentView === "years") {
                                    var baseYear = Math.floor(root.displayedMonth.getFullYear() / 12) * 12;
                                    return baseYear + " - " + (baseYear + 11);
                                }
                                return Qt.formatDate(root.displayedMonth, "MMMM yyyy");
                            }
                            font.family: root.fontFamily
                            font.pixelSize: root.fontTitle
                            font.weight: Font.Normal
                            color: root.textCol
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                            Layout.fillWidth: true
                        }

                        IconButton {
                            icon.name: "configure"
                            tooltipText: i18n("Settings")
                            Accessible.name: i18n("Configure calendar applet")
                            onClicked: Plasmoid.internalAction("configure").trigger()
                        }

                        IconButton {
                            icon.name: root.isPinned ? "window-unpin" : "window-pin"
                            tooltipText: root.isPinned ? i18n("Unpin") : i18n("Pin")
                            Accessible.name: root.isPinned ? i18n("Unpin calendar popup") : i18n("Pin calendar popup")
                            checkable: true
                            checked: root.isPinned
                            onClicked: root.isPinned = !root.isPinned
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 44
                        Layout.preferredHeight: 44
                        spacing: 2

                        Repeater {
                            model: [
                                { label: i18n("Days"),   view: "days"   },
                                { label: i18n("Months"), view: "months" },
                                { label: i18n("Years"),  view: "years"  }
                            ]
                            delegate: ThemedButtonBase {
                                id: viewTabBtn
                                required property var modelData
                                readonly property bool isActive: root.currentView === modelData.view
                                theme: root
                                cornerRadius: 4
                                Layout.fillWidth: true
                                Layout.minimumWidth: Math.max(54, tabLabel.implicitWidth + 12)
                                implicitHeight: 44
                                Accessible.role: Accessible.PageTab
                                Accessible.name: modelData.label
                                Accessible.checked: isActive
                                bgColor: viewTabBtn.down
                                    ? Qt.rgba(root.accentCol.r, root.accentCol.g, root.accentCol.b, 0.22)
                                    : (viewTabBtn.hovered
                                        ? Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.08)
                                        : "transparent")
                                borderWidth: viewTabBtn.activeFocus ? 2 : 0
                                borderColor: root.accentCol
                                onClicked: root.currentView = modelData.view

                                contentItem: Item {
                                    PlasmaComponents3.Label {
                                        id: tabLabel
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: viewTabBtn.modelData.label
                                        font.family: root.fontFamily
                                        font.pixelSize: root.fontBody
                                        font.weight: viewTabBtn.isActive ? Font.Medium : Font.Normal
                                        color: viewTabBtn.isActive ? root.textCol : root.subTextCol
                                    }
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 2
                                        color: root.accentCol
                                        visible: viewTabBtn.isActive
                                    }
                                }
                            }
                        }

                        IconButton {
                            icon.name: "go-previous"
                            tooltipText: i18n("Previous")
                            Accessible.name: i18n("Previous period")
                            onClicked: root.navigatePrevious()
                        }

                        PlasmaComponents3.ToolButton {
                            implicitWidth: Math.max(56, implicitContentWidth + 16)
                            implicitHeight: 44
                            text: i18n("Today")
                            font.family: root.fontFamily
                            font.pixelSize: root.fontBody
                            Accessible.name: i18n("Jump to today")
                            onClicked: {
                                var today = root.currentTodayDate();
                                root.selectedDate = today;
                                root.displayedMonth = today;
                                root.currentView = "days";
                            }
                        }

                        IconButton {
                            icon.name: "go-next"
                            tooltipText: i18n("Next")
                            Accessible.name: i18n("Next period")
                            onClicked: root.navigateNext()
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            visible: root.useCustom
            color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            spacing: 0

            // Left pane: Events & Clock Tools
            Item {
                id: leftPane
                Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 18)
                Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 21)
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.InlineMessage {
                        Layout.fillWidth: true
                        type: Kirigami.MessageType.Error
                        visible: root.errorMessage !== ""
                        text: root.errorMessage
                        showCloseButton: true
                        onVisibleChanged: if (!visible) root.errorMessage = ""
                        actions: [
                            Kirigami.Action {
                                icon.name: "view-refresh"
                                text: i18n("Retry")
                                onTriggered: {
                                    if (root.lastFailedCmd !== "") {
                                        root.runCmd(root.lastFailedCmd);
                                    } else {
                                        root.requestReadCache(true);
                                    }
                                }
                            }
                        ]
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        ClockToolsPane {
                            anchors.fill: parent
                            visible: root.leftPaneMode !== "events"
                            root: popupRoot.root
                            cornerRadius: Plasmoid.configuration.borderRadius
                            onModeRequested: function(mode) {
                                root.leftPaneMode = mode;
                            }
                        }

                        EventsPane {
                            anchors.fill: parent
                            visible: root.leftPaneMode === "events"
                            root: popupRoot.root
                            onDeleteRecurringRequested: function(masterUid, occurrenceDate, targetStore) {
                                deleteRecurringDialog.eventUid = masterUid;
                                deleteRecurringDialog.eventDate = occurrenceDate;
                                deleteRecurringDialog.eventTarget = targetStore;
                                deleteRecurringDialog.open();
                            }
                        }
                    }
                }

                // Slide-over Event/Alarm Creator Drawer
                FocusScope {
                    id: creatorPanel
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width
                    x: root.creatorOpen ? 0 : -parent.width
                    z: 10
                    visible: root.creatorOpen || x > -parent.width

                    Keys.onEscapePressed: function(event) {
                        event.accepted = true;
                        root.closeCreator();
                    }

                    Behavior on x {
                        NumberAnimation {
                            duration: Kirigami.Units.longDuration > 0 ? 250 : 0
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: root.useCustom ? Qt.darker(root.bgCol, 1.15) : Kirigami.Theme.backgroundColor
                        radius: Math.min(8, Plasmoid.configuration.borderRadius)
                        border.color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.42)
                        border.width: 1
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.smallSpacing
                            visible: root.creatorOpen

                            RowLayout {
                                Layout.fillWidth: true
                                PlasmaComponents3.Label {
                                    textFormat: Text.PlainText
                                    text: root.creatorIsEdit
                                    ? ((root.creatorEditData && root.creatorEditData.source_type === "alarm") ? i18n("Edit Alarm") : i18n("Edit Event"))
                                        : i18n("New Event")
                                    font.family: root.fontFamily
                                    font.pixelSize: root.fontSection
                                    font.bold: true
                                    color: root.textCol
                                    Layout.fillWidth: true
                                }
                                IconButton {
                                    icon.name: "dialog-close"
                                    tooltipText: i18n("Close (Esc)")
                                    Accessible.name: i18n("Close event editor")
                                    onClicked: root.closeCreator()
                                }
                            }

                            EventEditorForm {
                                id: creatorForm
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                targetStore: (root.creatorEditData && root.creatorEditData.source_type === "alarm") ? "alarms" : "local"
                                isEdit: root.creatorIsEdit
                                editData: root.creatorEditData
                                defaultDate: root.selectedDate
                                showBackButton: false
                                showSaveButton: true
                                accentCol: root.accentCol
                                textCol: root.textCol
                                subTextCol: root.subTextCol
                                bgCol: root.bgCol
                                fontFamily: root.fontFamily
                                useCustomTheme: root.useCustom
                                use24Hour: root.use24Hour
                                eventColorPalette: root.eventColorPalette

                                onSaveRequested: function(eventData) {
                                    root.saveEvent(eventData, root.creatorIsEdit);
                                    root.closeCreator();
                                }

                                Connections {
                                    target: root
                                    function onCreatorOpenChanged() {
                                        if (root.creatorOpen) {
                                            if (root.creatorIsEdit)
                                            creatorForm.prepareForEdit(root.creatorEditData);
                                            else
                                            creatorForm.prepareForNew(root.selectedDate);
                                            Qt.callLater(function() {
                                                creatorForm.focusInitialInput();
                                            });
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Body center divider
            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                color: Qt.rgba(root.textCol.r, root.textCol.g, root.textCol.b, 0.14)
            }

            // Right pane: Calendar grid
            CalendarGridPane {
                Layout.minimumWidth: Math.round(Kirigami.Units.gridUnit * 20)
                Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 23)
                Layout.fillWidth: true
                Layout.fillHeight: true
                root: popupRoot.root
                firstDayOfWeek: Plasmoid.configuration.firstDayOfWeek
            }
        }
    }

    // Delete recurring event confirmation dialog
    QQC2.Dialog {
        id: deleteRecurringDialog
        title: i18n("Delete Recurring Event")
        modal: true
        closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside
        anchors.centerIn: parent
        property string eventUid: ""
        property date eventDate: new Date()
        property string eventTarget: "local"

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            PlasmaComponents3.Label {
                textFormat: Text.PlainText
                text: i18n("This is a recurring event. What do you want to delete?")
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                color: root.textCol
            }

            QQC2.Button {
                Layout.minimumHeight: 44
                text: i18n("Only this occurrence")
                Layout.fillWidth: true
                onClicked: {
                    root.deleteEvent(deleteRecurringDialog.eventUid, Qt.formatDate(deleteRecurringDialog.eventDate, "yyyy-MM-dd"), deleteRecurringDialog.eventTarget);
                    deleteRecurringDialog.close();
                }
            }

            QQC2.Button {
                Layout.minimumHeight: 44
                text: i18n("All occurrences")
                Layout.fillWidth: true
                onClicked: {
                    root.deleteEvent(deleteRecurringDialog.eventUid, "", deleteRecurringDialog.eventTarget);
                    deleteRecurringDialog.close();
                }
            }
        }

        footer: QQC2.DialogButtonBox {
            QQC2.Button {
                Layout.minimumHeight: 44
                text: i18n("Cancel")
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
            }
        }
    }
}
