/*
 *  SPDX-FileCopyrightText: 2026 Arbiter1617
 *  SPDX-License-Identifier: GPL-3.0-or-later
 *
 *  Pomodoro focus & break timer view for Light Calendar.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import "../../code/ThemeUtils.js" as ThemeUtils
import "../components"

Item {
    id: pomoView

    property string phase: "focus" // "focus" | "short_break" | "long_break"
    property string status: "idle" // "idle" | "running" | "paused"
    property int focusMin: 25
    property int shortBreakMin: 5
    property int longBreakMin: 15
    property int longBreakEvery: 4
    property int completedFocus: 0
    property int totalCompleted: 0
    property bool autoAdvance: false
    property double endEpochMs: 0
    property double remainingMs: 25 * 60 * 1000
    property int clockTick: 0

    required property color accentCol
    required property color textCol
    required property color subTextCol
    required property color bgCol
    required property string fontFamily
    property int cornerRadius: 8

    signal startOrResumeRequested()
    signal pauseRequested()
    signal resetRequested()
    signal skipPhaseRequested()
    signal phaseSelected(string nextPhase)
    signal settingsChanged(int focusMins, int shortMins, int longMins, bool autoNext)
    signal backRequested()

    readonly property color safeAccentText: ThemeUtils.accentText(accentCol, bgCol)

    readonly property double currentPhaseTotalMs: {
        if (phase === "short_break") return Math.max(1, shortBreakMin) * 60000;
        if (phase === "long_break") return Math.max(1, longBreakMin) * 60000;
        return Math.max(1, focusMin) * 60000;
    }

    readonly property real liveRemainingMs: {
        var _t = pomoView.clockTick;
        if (pomoView.status === "running" && pomoView.endEpochMs > 0) {
            return Math.max(0, pomoView.endEpochMs - Date.now());
        }
        return Math.max(0, pomoView.remainingMs);
    }

    readonly property real progressFraction: {
        var total = pomoView.currentPhaseTotalMs;
        if (total <= 0) return 0;
        return Math.min(1, Math.max(0, (total - liveRemainingMs) / total));
    }

    function formatMMSS(ms) {
        var totalSecs = Math.ceil(Math.max(0, ms) / 1000);
        var mins = Math.floor(totalSecs / 60);
        var secs = totalSecs % 60;
        var pad = function(n) { return n < 10 ? ("0" + n) : String(n); };
        return pad(mins) + ":" + pad(secs);
    }

    function commitDurations() {
        var f = Math.min(180, Math.max(1, parseInt(focusBox.text, 10) || pomoView.focusMin));
        var s = Math.min(60, Math.max(1, parseInt(shortBox.text, 10) || pomoView.shortBreakMin));
        var l = Math.min(90, Math.max(1, parseInt(longBox.text, 10) || pomoView.longBreakMin));
        focusBox.text = String(f);
        shortBox.text = String(s);
        longBox.text = String(l);
        pomoView.settingsChanged(f, s, l, autoAdvanceCheck.checked);
    }

    onFocusMinChanged: if (!focusBox.inputFocused) focusBox.text = String(focusMin)
    onShortBreakMinChanged: if (!shortBox.inputFocused) shortBox.text = String(shortBreakMin)
    onLongBreakMinChanged: if (!longBox.inputFocused) longBox.text = String(longBreakMin)

    component PhaseChip: QQC2.AbstractButton {
        id: chip
        property string targetPhase: "focus"
        property bool activePhase: pomoView.phase === targetPhase
        Layout.fillWidth: true
        implicitHeight: 44
        activeFocusOnTab: true
        focusPolicy: Qt.StrongFocus
        Accessible.role: Accessible.PageTab
        Accessible.name: text
        Accessible.selected: activePhase
        onClicked: pomoView.phaseSelected(targetPhase)
        Keys.onReturnPressed: function(event) { event.accepted = true; pomoView.phaseSelected(targetPhase); }
        Keys.onEnterPressed: function(event) { event.accepted = true; pomoView.phaseSelected(targetPhase); }

        background: Rectangle {
            radius: 6
            color: chip.activePhase
                ? Qt.rgba(pomoView.accentCol.r, pomoView.accentCol.g, pomoView.accentCol.b, 0.22)
                : Qt.rgba(pomoView.textCol.r, pomoView.textCol.g, pomoView.textCol.b, chip.hovered ? 0.14 : 0.06)
            border.width: chip.activeFocus ? 2 : 1
            border.color: chip.activeFocus
                ? pomoView.textCol
                : (chip.activePhase ? pomoView.accentCol : Qt.rgba(pomoView.textCol.r, pomoView.textCol.g, pomoView.textCol.b, 0.28))
        }

        contentItem: PlasmaComponents3.Label {
            textFormat: Text.PlainText
            text: chip.text
            font.family: pomoView.fontFamily
            font.pixelSize: 12
            font.bold: chip.activePhase
            color: chip.activePhase ? pomoView.safeAccentText : pomoView.textCol
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    component IntervalInput: RowLayout {
        id: intervalRoot
        property string labelText: ""
        property int maxVal: 180
        property alias text: inputField.text
        readonly property bool inputFocused: inputField.activeFocus
        spacing: 4
        Layout.fillWidth: true

        PlasmaComponents3.Label {
            textFormat: Text.PlainText
            text: intervalRoot.labelText
            font.family: pomoView.fontFamily
            font.pixelSize: 12
            color: pomoView.subTextCol
        }

        QQC2.TextField {
            id: inputField
            Layout.fillWidth: true
            Layout.minimumWidth: 42
            implicitHeight: 40
            horizontalAlignment: Text.AlignHCenter
            font.family: "monospace"
            font.pixelSize: 13
            font.bold: true
            selectByMouse: true
            inputMethodHints: Qt.ImhDigitsOnly
            validator: IntValidator { bottom: 1; top: intervalRoot.maxVal }
            Accessible.name: intervalRoot.labelText + " " + i18n("minutes")
            onActiveFocusChanged: {
                if (activeFocus) selectAll();
                else pomoView.commitDurations();
            }
            onEditingFinished: pomoView.commitDurations()
            Keys.onUpPressed: function(event) {
                event.accepted = true;
                var v = Math.min(intervalRoot.maxVal, (parseInt(text, 10) || 1) + 1);
                text = String(v);
                pomoView.commitDurations();
            }
            Keys.onDownPressed: function(event) {
                event.accepted = true;
                var v = Math.max(1, (parseInt(text, 10) || 1) - 1);
                text = String(v);
                pomoView.commitDurations();
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        // Phase selector strip
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            PhaseChip { targetPhase: "focus"; text: i18n("Focus") }
            PhaseChip { targetPhase: "short_break"; text: i18n("Short Break") }
            PhaseChip { targetPhase: "long_break"; text: i18n("Long Break") }
        }

        // Countdown focal container
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 112
            radius: Math.min(8, pomoView.cornerRadius || 8)
            color: pomoView.status === "running"
                ? Qt.rgba(pomoView.accentCol.r, pomoView.accentCol.g, pomoView.accentCol.b, 0.12)
                : Qt.rgba(pomoView.textCol.r, pomoView.textCol.g, pomoView.textCol.b, 0.06)
            border.width: 1
            border.color: pomoView.status === "running"
                ? Qt.rgba(pomoView.accentCol.r, pomoView.accentCol.g, pomoView.accentCol.b, 0.55)
                : Qt.rgba(pomoView.textCol.r, pomoView.textCol.g, pomoView.textCol.b, 0.25)

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - 24
                spacing: 6

                PlasmaComponents3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    textFormat: Text.PlainText
                    text: {
                        var cycleNum = (pomoView.completedFocus % pomoView.longBreakEvery) + 1;
                        if (pomoView.phase === "focus") {
                            return i18n("Focus - Session %1 of %2", cycleNum, pomoView.longBreakEvery);
                        }
                        if (pomoView.phase === "short_break") {
                            return i18n("Short Break (%1 completed)", pomoView.totalCompleted);
                        }
                        return i18n("Long Break (%1 completed)", pomoView.totalCompleted);
                    }
                    font.family: pomoView.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    color: pomoView.phase === "focus" ? pomoView.safeAccentText : pomoView.subTextCol
                }

                PlasmaComponents3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    textFormat: Text.PlainText
                    text: pomoView.formatMMSS(pomoView.liveRemainingMs)
                    font.family: "monospace"
                    font.pixelSize: 34
                    font.bold: true
                    color: pomoView.textCol
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 220
                    Layout.alignment: Qt.AlignHCenter
                    height: 6
                    radius: 3
                    color: Qt.rgba(pomoView.textCol.r, pomoView.textCol.g, pomoView.textCol.b, 0.14)

                    Rectangle {
                        height: parent.height
                        width: Math.max(0, Math.round(parent.width * pomoView.progressFraction))
                        radius: 3
                        color: pomoView.accentCol
                    }
                }
            }
        }

        // Control buttons
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing

            ActionButton {
                variant: "primary"
                accentColor: pomoView.accentCol
                textColor: pomoView.textCol
                subTextColor: pomoView.subTextCol
                surfaceColor: pomoView.bgCol
                fontFamily: pomoView.fontFamily
                iconSource: pomoView.status === "running" ? "media-playback-pause" : "media-playback-start"
                text: pomoView.status === "running"
                    ? i18n("Pause")
                    : (pomoView.status === "paused" ? i18n("Resume") : i18n("Start"))
                onClicked: {
                    if (pomoView.status === "running") {
                        pomoView.pauseRequested();
                    } else {
                        pomoView.startOrResumeRequested();
                    }
                }
            }

            ActionButton {
                variant: "secondary"
                accentColor: pomoView.accentCol
                textColor: pomoView.textCol
                subTextColor: pomoView.subTextCol
                surfaceColor: pomoView.bgCol
                fontFamily: pomoView.fontFamily
                iconSource: "media-skip-forward"
                text: i18n("Skip")
                onClicked: pomoView.skipPhaseRequested()
            }

            ActionButton {
                variant: "subtle"
                accentColor: pomoView.accentCol
                textColor: pomoView.textCol
                subTextColor: pomoView.subTextCol
                surfaceColor: pomoView.bgCol
                fontFamily: pomoView.fontFamily
                text: i18n("Reset")
                enabled: pomoView.status !== "idle" || Math.abs(pomoView.liveRemainingMs - pomoView.currentPhaseTotalMs) > 500
                onClicked: pomoView.resetRequested()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.rgba(pomoView.textCol.r, pomoView.textCol.g, pomoView.textCol.b, 0.25)
        }

        // Presets + Auto-advance row
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            ActionButton {
                variant: (pomoView.focusMin === 25 && pomoView.shortBreakMin === 5 && pomoView.longBreakMin === 15) ? "secondary" : "subtle"
                accentColor: pomoView.accentCol
                textColor: pomoView.textCol
                subTextColor: pomoView.subTextCol
                surfaceColor: pomoView.bgCol
                fontFamily: pomoView.fontFamily
                text: "25/5"
                onClicked: pomoView.settingsChanged(25, 5, 15, autoAdvanceCheck.checked)
            }

            ActionButton {
                variant: (pomoView.focusMin === 50 && pomoView.shortBreakMin === 10 && pomoView.longBreakMin === 20) ? "secondary" : "subtle"
                accentColor: pomoView.accentCol
                textColor: pomoView.textCol
                subTextColor: pomoView.subTextCol
                surfaceColor: pomoView.bgCol
                fontFamily: pomoView.fontFamily
                text: "50/10"
                onClicked: pomoView.settingsChanged(50, 10, 20, autoAdvanceCheck.checked)
            }

            QQC2.CheckBox {
                id: autoAdvanceCheck
                Layout.fillWidth: true
                text: i18n("Auto-start next")
                checked: pomoView.autoAdvance
                font.family: pomoView.fontFamily
                font.pixelSize: 12
                palette.windowText: pomoView.textCol
                palette.text: pomoView.textCol
                contentItem: PlasmaComponents3.Label {
                    textFormat: Text.PlainText
                    text: autoAdvanceCheck.text
                    font: autoAdvanceCheck.font
                    color: pomoView.textCol
                    leftPadding: autoAdvanceCheck.indicator.width + autoAdvanceCheck.spacing
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onToggled: pomoView.settingsChanged(pomoView.focusMin, pomoView.shortBreakMin, pomoView.longBreakMin, checked)
            }
        }

        // Custom interval minutes row
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            IntervalInput {
                id: focusBox
                labelText: i18n("Focus:")
                maxVal: 180
                text: String(pomoView.focusMin)
            }
            IntervalInput {
                id: shortBox
                labelText: i18n("Short:")
                maxVal: 60
                text: String(pomoView.shortBreakMin)
            }
            IntervalInput {
                id: longBox
                labelText: i18n("Long:")
                maxVal: 90
                text: String(pomoView.longBreakMin)
            }
        }

        ActionButton {
            variant: "subtle"
            accentColor: pomoView.accentCol
            textColor: pomoView.textCol
            subTextColor: pomoView.subTextCol
            surfaceColor: pomoView.bgCol
            fontFamily: pomoView.fontFamily
            iconSource: "go-previous"
            text: i18n("Back")
            Accessible.name: i18n("Back to Clock Tools")
            onClicked: pomoView.backRequested()
        }
    }
}
