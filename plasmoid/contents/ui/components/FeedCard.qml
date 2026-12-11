/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Per-feed subscription card for the Calendar Settings page.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Kirigami.AbstractCard {
    id: feedCard

    required property var modelData
    required property var refreshIntervals

    signal autoMinutesChanged(string feedId, int mins)
    signal syncRequested(string feedId)
    signal notificationsSaved(string feedId, var notifsArray)
    signal removeRequested(string feedId)

    Layout.fillWidth: true

    property var localNotifs: (modelData.notifications && Array.isArray(modelData.notifications))
        ? modelData.notifications.slice()
        : []

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            spacing: Kirigami.Units.smallSpacing

            Rectangle {
                width: Kirigami.Units.gridUnit
                height: Kirigami.Units.gridUnit
                radius: 4
                color: feedCard.modelData.color || "#3daee9"
                border.width: 1
                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.4)
            }

            QQC2.Label {
                text: feedCard.modelData.name || i18n("Unnamed")
                font.bold: true
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            QQC2.Label {
                text: {
                    var parts = [];
                    if (feedCard.modelData.last_sync) parts.push(feedCard.modelData.last_sync);
                    if (feedCard.modelData.event_count !== null && feedCard.modelData.event_count !== undefined) {
                        parts.push(i18n("%1 events", feedCard.modelData.event_count));
                    }
                    return parts.length > 0 ? parts.join(" | ") : i18n("Never synced");
                }
                color: Kirigami.Theme.disabledTextColor
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }

            QQC2.ComboBox {
                id: feedRefreshCombo
                model: {
                    var labels = [];
                    for (var i = 0; i < feedCard.refreshIntervals.length; i++)
                        labels.push(feedCard.refreshIntervals[i].label);
                    return labels;
                }
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                Accessible.name: i18n("Auto-refresh interval for %1", feedCard.modelData.name || "")
                currentIndex: {
                    var mins = Number(feedCard.modelData.auto_minutes || 0);
                    for (var j = 0; j < feedCard.refreshIntervals.length; j++) {
                        if (feedCard.refreshIntervals[j].mins === mins) return j;
                    }
                    return 0;
                }
                onActivated: function(idx) {
                    feedCard.autoMinutesChanged(feedCard.modelData.id, feedCard.refreshIntervals[idx].mins);
                }
            }

            KcmIconButton {
                icon.name: "view-refresh"
                tooltipText: i18n("Refresh this calendar")
                Accessible.name: i18n("Refresh %1", feedCard.modelData.name || "")
                onClicked: feedCard.syncRequested(feedCard.modelData.id)
            }

            KcmIconButton {
                id: notifBtn
                icon.name: "notifications"
                checkable: true
                tooltipText: i18n("Notifications")
                Accessible.name: i18n("Edit notifications for %1", feedCard.modelData.name || "")
            }

            KcmIconButton {
                icon.name: "edit-delete-remove"
                tooltipText: i18n("Remove this calendar")
                Accessible.name: i18n("Remove %1", feedCard.modelData.name || "")
                onClicked: feedCard.removeRequested(feedCard.modelData.id)
            }
        }

        QQC2.Label {
            visible: Boolean(feedCard.modelData.error && feedCard.modelData.error !== "")
            text: i18n("Sync error: %1", feedCard.modelData.error || "")
            color: Kirigami.Theme.negativeTextColor
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }

        ColumnLayout {
            visible: notifBtn.checked
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit * 2
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                text: i18n("Default reminder minutes before events:")
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                color: Kirigami.Theme.disabledTextColor
            }

            Repeater {
                model: feedCard.localNotifs
                delegate: RowLayout {
                    required property int index
                    required property int modelData
                    spacing: Kirigami.Units.smallSpacing

                    QQC2.SpinBox {
                        from: 0
                        to: 10080
                        value: modelData
                        Accessible.name: i18n("Reminder offset in minutes")
                        onValueModified: {
                            var next = feedCard.localNotifs.slice();
                            next[index] = value;
                            feedCard.localNotifs = next;
                        }
                    }
                    QQC2.Label { text: i18n("minutes before") }
                    KcmIconButton {
                        icon.name: "edit-delete-remove"
                        tooltipText: i18n("Remove reminder")
                        onClicked: {
                            var next = feedCard.localNotifs.slice();
                            next.splice(index, 1);
                            feedCard.localNotifs = next;
                        }
                    }
                }
            }

            RowLayout {
                spacing: Kirigami.Units.smallSpacing

                QQC2.Button {
                    Layout.minimumHeight: 44
                    text: i18n("Add Notification")
                    icon.name: "list-add"
                    onClicked: {
                        var next = feedCard.localNotifs.slice();
                        next.push(15);
                        feedCard.localNotifs = next;
                    }
                }

                QQC2.Button {
                    Layout.minimumHeight: 44
                    text: i18n("Save Notifications")
                    icon.name: "document-save"
                    highlighted: true
                    onClicked: {
                        feedCard.notificationsSaved(feedCard.modelData.id, feedCard.localNotifs);
                        notifBtn.checked = false;
                    }
                }
            }
        }
    }
}
