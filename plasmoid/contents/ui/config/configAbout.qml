/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  About configuration tab for Light Calendar.
 */

import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import "../../code/ThemeUtils.js" as ThemeUtils

KCM.SimpleKCM {
    id: aboutPage

    property alias cfg_sourceUrl: sourceUrlField.text
    property alias cfg_feedbackUrl: feedbackUrlField.text

    readonly property var metaData: (typeof Plasmoid !== "undefined" && Plasmoid.metaData) ? Plasmoid.metaData : null
    readonly property string appName: (metaData && metaData.name) ? metaData.name : i18n("Light Calendar")
    readonly property string appVersion: (metaData && metaData.version) ? String(metaData.version) : ""
    readonly property string appDescription: (metaData && metaData.description)
        ? metaData.description
        : i18n("Zero-daemon KDE Plasma 6 applet for offline-first ICS feeds and local calendars.")
    readonly property string appLicense: (metaData && metaData.license) ? metaData.license : "GPL-3.0-or-later"

    property string errorMessage: ""

    function openValidatedUrl(rawUrl, fallbackError) {
        var cleaned = String(rawUrl || "").trim();
        if (!ThemeUtils.isValidUrl(cleaned, false)) {
            errorMessage = fallbackError;
            return;
        }
        errorMessage = "";
        Qt.openUrlExternally(cleaned);
    }

    ColumnLayout {
        width: aboutPage.flickable ? Math.max(0, aboutPage.flickable.width - aboutPage.leftPadding - aboutPage.rightPadding) : aboutPage.width
        spacing: Kirigami.Units.largeSpacing

        Item { Layout.preferredHeight: Kirigami.Units.largeSpacing }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Warning
            visible: aboutPage.errorMessage !== ""
            text: aboutPage.errorMessage
            showCloseButton: true
            onVisibleChanged: if (!visible) aboutPage.errorMessage = ""
        }

        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                source: "office-calendar"
                width: Kirigami.Units.iconSizes.enormous
                height: Kirigami.Units.iconSizes.enormous
            }

            QQC2.Label {
                Layout.alignment: Qt.AlignHCenter
                text: aboutPage.appName
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.5
                font.bold: true
                color: Kirigami.Theme.textColor
            }

            QQC2.Label {
                Layout.alignment: Qt.AlignHCenter
                visible: aboutPage.appVersion !== ""
                text: i18n("Version %1", aboutPage.appVersion)
                color: Kirigami.Theme.disabledTextColor
            }

            QQC2.Label {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: 480
                text: aboutPage.appDescription
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }

            QQC2.Label {
                Layout.alignment: Qt.AlignHCenter
                text: i18n("License: %1", aboutPage.appLicense)
                color: Kirigami.Theme.disabledTextColor
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing

            QQC2.Button {
                Layout.alignment: Qt.AlignHCenter
                Layout.minimumWidth: 280
                Layout.minimumHeight: 44
                icon.name: "code-context"
                text: i18n("Source Code Repository")
                Accessible.name: text
                onClicked: aboutPage.openValidatedUrl(cfg_sourceUrl, i18n("Enter a valid Source URL (https:// or http://) before opening."))
            }

            QQC2.Button {
                Layout.alignment: Qt.AlignHCenter
                Layout.minimumWidth: 280
                Layout.minimumHeight: 44
                icon.name: "tools-report-bug"
                text: i18n("Report a Bug")
                Accessible.name: text
                onClicked: aboutPage.openValidatedUrl(cfg_feedbackUrl, i18n("Enter a valid Feedback URL (https:// or http://) before opening."))
            }

            QQC2.Button {
                Layout.alignment: Qt.AlignHCenter
                Layout.minimumWidth: 280
                Layout.minimumHeight: 44
                icon.name: "folder-open"
                text: i18n("Open Local Cache & Config Folder")
                Accessible.name: text
                onClicked: {
                    Qt.openUrlExternally(
                        "file://" + StandardPaths.writableLocation(StandardPaths.GenericDataLocation).toString().replace(/^file:\/\//, "")
                        + "/lightcalendar"
                    );
                }
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            QQC2.TextField {
                id: sourceUrlField
                Kirigami.FormData.label: i18n("Source URL:")
                Layout.fillWidth: true
                placeholderText: "https://github.com/Arbiter1617/lightcalendar"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Accessible.name: i18n("Source repository URL")
            }

            QQC2.TextField {
                id: feedbackUrlField
                Kirigami.FormData.label: i18n("Feedback URL:")
                Layout.fillWidth: true
                placeholderText: "https://github.com/Arbiter1617/lightcalendar/issues"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Accessible.name: i18n("Issue tracker URL")
            }
        }

        Item { Layout.fillHeight: true }
    }
}
