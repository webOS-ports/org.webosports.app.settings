/*
 * (c) 2026 Herman van Hazendonk <github.com@herrie.org>
 *
 * This program is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License version 3, as published
 * by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful, but
 * WITHOUT ANY WARRANTY; without even the implied warranties of
 * MERCHANTABILITY, SATISFACTORY QUALITY, or FITNESS FOR A PARTICULAR
 * PURPOSE.  See the GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

// Theme specific properties
import QtQuick.Controls.LuneOS 2.0

import "../Common"

// Units & font sizes
import LunaNext.Common 0.1
import LuneOS.Forms 1.0

BasePage {
    id: fingerprintPageId

    // Mirrors com.webos.service.fingerprint/getStatus
    property bool sensorAvailable: false
    // FPC sensors store at most 5 templates; the HAL lets a 6th enrollment
    // run through all its scans and only errors out at the very end (with
    // HW_UNAVAILABLE rather than NO_SPACE on sargo), which looks like a
    // silently ignored add. Stop it up front instead.
    readonly property int maxFingerprints: 5

    // Index of the fingerprint currently being renamed, or -1. Kept at page
    // level so only one row edits at a time and so the content can lift above
    // the virtual keyboard (a low row would otherwise sit behind it).
    property int editingIndex: -1
    property string sensorState: ""
    property var fingerprints: []

    // Enrollment state
    property bool enrolling: false
    property int enrollProgress: 0
    property string enrollHint: ""
    property string enrollResult: ""
    property var _enrollCall: null

    // The passcode's token, kept for the next finger while luna-authmanager
    // still honours it for enrolling (enrollLifetime), as Android Settings
    // keeps its Gatekeeper password handle for 10 minutes.
    property string _enrollToken: ""
    property real _enrollTokenUntil: 0

    Component.onCompleted: subscribeStatus();
    Component.onDestruction: {
        if (enrolling)
            cancelEnroll();
        _forgetEnrollToken();
    }

    // An enrolment stops once Settings leaves the foreground (its card
    // minimized, the screen locked), as Android's enrolling screen stops in
    // onStop(): the sensor would otherwise go on waiting for a finger, with
    // its marker over whatever is shown now.
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (fingerprintPageId.enrolling && Qt.application.state !== Qt.ApplicationActive) {
                fingerprintPageId.cancelEnroll();
                fingerprintPageId.enrollResult = "Enrollment stopped when Settings was put away.";
            }
        }
    }

    // When enrollment starts, the Cancel button appears in the exact spot the
    // Add button occupied, so the second half of a double-tap (or a touch
    // bounce) would instantly abort the enrollment. Ignore Cancel briefly.
    onEnrollingChanged: if (enrolling) cancelGuard.restart();

    Timer {
        id: cancelGuard
        interval: 800
        repeat: false
    }

    Timer {
        id: statusRetry
        interval: 2000
        repeat: false
        onTriggered: fingerprintPageId.subscribeStatus()
    }

    function subscribeStatus() {
        luna.subscribe("luna://com.webos.service.fingerprint/getStatus",
                       JSON.stringify({"subscribe": true}),
                       onStatusChanged, _handleStatusError);
    }

    // One-shot refresh, used right after a rename/remove so the list updates
    // immediately even if the subscription missed the ListChanged.
    function refreshStatus() {
        luna.call("luna://com.webos.service.fingerprint/getStatus", "{}",
                  onStatusChanged, _handleStatusError);
    }

    function onStatusChanged(message) {
        var response = JSON.parse(message.payload);

        if (!response.returnValue) {
            // adapter dropped (e.g. restarted); re-subscribe so the panel
            // recovers on its own
            statusRetry.restart();
            return;
        }

        sensorAvailable = response.available === true;
        sensorState = response.state !== undefined ? response.state : "";
        fingerprints = response.fingerprints !== undefined ? response.fingerprints : [];
    }

    function _handleStatusError(message) {
        console.warn("Fingerprint getStatus error: " + message);
        statusRetry.restart();
    }

    function nextFingerName() {
        var i = 1;
        while (fingerprints.indexOf("finger-" + i) >= 0)
            i++;
        return "finger-" + i;
    }

    // The daemon relays the Android HAL acquisition feedback verbatim
    function acquisitionHint(info) {
        if (info === "FPACQUIRED_GOOD") return "Good scan";
        if (info === "FPACQUIRED_PARTIAL") return "Partial print, try again";
        if (info === "FPACQUIRED_INSUFFICIENT") return "Press more firmly";
        if (info === "FPACQUIRED_IMAGER_DIRTY") return "Sensor dirty";
        if (info === "FPACQUIRED_TOO_SLOW") return "Too slow";
        if (info === "FPACQUIRED_TOO_FAST") return "Too fast";
        return "";
    }

    /*
     * Enrolling takes the passcode: luna-authmanager answers a right
     * matchDevicePasscode with an unlockToken for this app, which the fingerprint adapter
     * spends (purpose "enroll") before it starts. Without one, anyone holding
     * an unlocked phone could add a finger of their own.
     */
    function askPasscodeThenEnroll() {
        enrollResult = "";
        if (_enrollToken !== "" && Date.now() < _enrollTokenUntil) {
            startEnroll(_enrollToken);
            return;
        }
        _forgetEnrollToken();
        luna.call("luna://com.webos.service.auth/getDeviceLockMode", "{}",
                  _lockModeForEnroll, _enrollPasscodeError);
    }

    function _lockModeForEnroll(message) {
        var response = JSON.parse(message.payload);
        var mode = response.returnValue && response.lockMode ? response.lockMode : "none";
        if (mode === "none") {
            enrollResult = "Set a PIN, password or pattern in Screen & Lock first.";
            return;
        }
        enrollPasscodePopup.mode = "verify";
        enrollPasscodePopup.lockMode = mode;
        enrollPasscodePopup.open();
    }

    function _verifyForEnroll(passcode) {
        luna.call("luna://com.webos.service.auth/matchDevicePasscode",
                  JSON.stringify({"passCode": passcode}),
                  _verifiedForEnroll, _enrollPasscodeError);
    }

    function _verifiedForEnroll(message) {
        var response = JSON.parse(message.payload);
        if (!response.returnValue || !response.unlockToken) {
            if (response.lockedOut && response.lockoutSeconds > 0)
                enrollPasscodePopup.reportFailure("Too many tries. Try again in "
                                                  + Math.ceil(response.lockoutSeconds / 60)
                                                  + " min.");
            else
                enrollPasscodePopup.reportFailure("That is not correct.");
            return;
        }
        enrollPasscodePopup.close();
        // No enrollLifetime (an older luna-authmanager): good for this finger only.
        _enrollToken = response.unlockToken;
        _enrollTokenUntil = response.enrollLifetime > 0
                            ? Date.now() + response.enrollLifetime * 1000 : 0;
        startEnroll(response.unlockToken);
    }

    function _forgetEnrollToken() {
        _enrollToken = "";
        _enrollTokenUntil = 0;
    }

    function _enrollPasscodeError(message) {
        console.warn("Cannot check the passcode: " + message);
        if (enrollPasscodePopup.opened)
            enrollPasscodePopup.reportFailure("The passcode could not be checked.");
        else
            enrollResult = "The passcode could not be checked.";
    }

    function startEnroll(token) {
        var name = enrollNameField.text !== "" ? enrollNameField.text
                                               : nextFingerName();

        enrolling = true;
        enrollProgress = 0;
        enrollHint = "";
        enrollResult = "";

        _enrollCall = luna.subscribe("luna://com.webos.service.fingerprint/enroll",
                                     JSON.stringify({"finger": name, "token": token, "subscribe": true}),
                                     onEnrollMessage, onEnrollError);
    }

    function onEnrollMessage(message) {
        var response = JSON.parse(message.payload);

        if (response.returnValue === false) {
            // Refused before it started, e.g. the token was no longer good:
            // the next finger asks for the passcode again.
            _forgetEnrollToken();
            _endEnroll();
            enrollResult = "Enrollment failed: " +
                           (response.errorText !== undefined ? response.errorText : "unknown error");
            return;
        }

        if (response.progress !== undefined)
            enrollProgress = response.progress;

        if (response.acquisitionInfo !== undefined)
            enrollHint = acquisitionHint(response.acquisitionInfo);

        if (response.finished === true) {
            _endEnroll();
            enrollResult = response.errorText !== undefined
                           ? ("Enrollment failed: " + response.errorText)
                           : "Fingerprint added.";
            if (response.errorText === undefined)
                enrollNameField.text = "";
        }
    }

    function onEnrollError(message) {
        _endEnroll();
        enrollResult = "Enrollment failed: " + message;
    }

    function _endEnroll() {
        enrolling = false;
        if (_enrollCall) {
            _enrollCall.cancel();
            _enrollCall = null;
        }
    }

    function cancelEnroll() {
        luna.call("luna://com.webos.service.fingerprint/abort", "{}",
                  _handleSetSuccess, _handleSetError);
        _endEnroll();
        enrollResult = "";
    }

    function removeFinger(name) {
        luna.call("luna://com.webos.service.fingerprint/remove",
                  JSON.stringify({"finger": name}),
                  _handleMutationDone, _handleSetError);
    }

    function renameFinger(oldName, newName) {
        if (newName === "" || newName === oldName)
            return;
        luna.call("luna://com.webos.service.fingerprint/rename",
                  JSON.stringify({"finger": oldName, "newName": newName}),
                  _handleMutationDone, _handleSetError);
    }

    function _handleMutationDone(message) {
        var response = JSON.parse(message.payload);
        if (!response.returnValue) {
            console.warn("Fingerprint operation failed: " + message.payload);
            return;
        }
        // The daemon persisted the change; pull the fresh list right away
        // rather than waiting on the subscription.
        refreshStatus();
    }

    ColumnLayout {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Units.gu(1)
        // The page margin, and on a wide screen the width of a phone's
        // column in the middle, as SettingsPageContent gives the other pages
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - Units.gu(2), Units.gu(56))
        // Keyed on the keyboard actually being up, not only on a row being in
        // edit mode. editingIndex is cleared when a rename is committed or when
        // the tap lands elsewhere, but not when the keyboard is simply
        // dismissed - so binding the margin to editingIndex alone left the page
        // permanently short by a keyboard's height, and the list inside it short
        // enough that three entries began to scroll.
        anchors.bottomMargin: (fingerprintPageId.editingIndex >= 0 && Qt.inputMethod.visible)
                              ? Qt.inputMethod.keyboardRectangle.height : Units.gu(1)
        spacing: Units.gu(1)

        Behavior on anchors.bottomMargin { NumberAnimation { duration: 150 } }

        Label {
            Layout.fillWidth: true
            visible: !fingerprintPageId.sensorAvailable
            wrapMode: Text.WordWrap
            text: "No fingerprint sensor was found on this device, or the " +
                  "fingerprint daemon is not running."
            font.pixelSize: FontUtils.sizeToPixels("medium")
        }

        // "Add a fingerprint" is kept at the top so its name field never ends
        // up hidden behind the virtual keyboard.
        GroupBox {
            Layout.fillWidth: true
            visible: fingerprintPageId.sensorAvailable

            title: "Add a fingerprint"

            ColumnLayout {
                anchors.fill: parent

                Label {
                    Layout.fillWidth: true
                    visible: !fingerprintPageId.enrolling &&
                             fingerprintPageId.fingerprints.length >= fingerprintPageId.maxFingerprints
                    wrapMode: Text.WordWrap
                    text: "The sensor can store at most " +
                          fingerprintPageId.maxFingerprints + " fingerprints. " +
                          "Remove one before adding another."
                    font.pixelSize: FontUtils.sizeToPixels("medium")
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Units.gu(1)
                    visible: !fingerprintPageId.enrolling &&
                             fingerprintPageId.fingerprints.length < fingerprintPageId.maxFingerprints

                    TextField {
                        id: enrollNameField
                        Layout.fillWidth: true
                        Layout.preferredHeight: Units.gu(5.5)
                        placeholderText: fingerprintPageId.nextFingerName()
                    }

                    Button {
                        text: "Add"
                        Layout.preferredHeight: Units.gu(5.5)
                        Layout.preferredWidth: Units.gu(20)
                        onClicked: fingerprintPageId.askPasscodeThenEnroll()
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: fingerprintPageId.enrolling

                    Label {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Touch the sensor repeatedly, moving your finger " +
                              "slightly between touches."
                        font.pixelSize: FontUtils.sizeToPixels("medium")
                    }

                    ProgressBar {
                        Layout.fillWidth: true
                        from: 0
                        to: 100
                        value: fingerprintPageId.enrollProgress
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Units.gu(1)

                        Label {
                            Layout.fillWidth: true
                            text: fingerprintPageId.enrollHint
                            font.pixelSize: FontUtils.sizeToPixels("small")
                        }

                        Button {
                            text: "Cancel"
                            enabled: !cancelGuard.running
                            Layout.preferredHeight: Units.gu(5.5)
                            Layout.preferredWidth: Units.gu(20)
                            onClicked: fingerprintPageId.cancelEnroll()
                        }
                    }
                }

                Label {
                    Layout.fillWidth: true
                    visible: fingerprintPageId.enrollResult !== ""
                    wrapMode: Text.WordWrap
                    text: fingerprintPageId.enrollResult
                    font.pixelSize: FontUtils.sizeToPixels("small")
                }
            }
        }

        GroupBox {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: fingerprintPageId.sensorAvailable

            title: "Fingerprints"

            ColumnLayout {
                anchors.fill: parent

                Label {
                    Layout.fillWidth: true
                    visible: fingerprintPageId.fingerprints.length === 0
                    wrapMode: Text.WordWrap
                    text: "No fingerprints are enrolled yet. Enrolled " +
                          "fingerprints unlock the device from the lock screen."
                    font.pixelSize: FontUtils.sizeToPixels("medium")
                }

                ListView {
                    id: listView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: fingerprintPageId.fingerprints.length > 0
                    clip: true

                    model: fingerprintPageId.fingerprints

                    // A small finger drag while pressing the Remove button used to
                    // be interpreted as a list flick, cancelling the click - keep
                    // the list from stealing presses unless it actually needs to
                    // scroll.
                    interactive: contentHeight > height

                    delegate: Item {
                        id: fingerRow
                        width: ListView.view.width
                        height: Units.gu(7)

                        property bool pendingDelete: false
                        readonly property bool editing: fingerprintPageId.editingIndex === index

                        // Normal row: the name, tappable to rename in place.
                        Item {
                            anchors.fill: parent
                            visible: !fingerRow.pendingDelete

                            Text {
                                id: nameLabel
                                visible: !fingerRow.editing
                                anchors.left: parent.left
                                anchors.leftMargin: Units.gu(1)
                                anchors.right: parent.right
                                anchors.rightMargin: Units.gu(1)
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                color: "#333333"
                                font.pixelSize: FontUtils.sizeToPixels("medium")
                                text: modelData
                            }

                            FormTextField {
                                id: nameField
                                visible: fingerRow.editing
                                anchors.left: parent.left
                                anchors.leftMargin: Units.gu(1)
                                anchors.right: parent.right
                                anchors.rightMargin: Units.gu(1)
                                anchors.verticalCenter: parent.verticalCenter
                                height: Units.gu(5)
                                verticalAlignment: TextInput.AlignVCenter
                                font.pixelSize: FontUtils.sizeToPixels("medium")

                                // Bound to the stored name so the field always
                                // shows the current value, even when a list
                                // refresh recreates the delegate mid-session (a
                                // plain one-off assignment left a blank field).
                                text: modelData
                                property string _committedText: ""

                                onEditingFinished: _fpCommit()
                                onAccepted: { _fpCommit(); fingerprintPageId.editingIndex = -1; }
                                // The virtual keyboard delivers Enter as a key
                                // event, not the accepted()/editingFinished()
                                // signals, so handle it explicitly too.
                                Keys.onReturnPressed: { _fpCommit(); fingerprintPageId.editingIndex = -1; }
                                Keys.onEnterPressed: { _fpCommit(); fingerprintPageId.editingIndex = -1; }
                                onActiveFocusChanged: {
                                    if (activeFocus) {
                                        _committedText = "";
                                    } else {
                                        _fpCommit();
                                        // typing broke the binding above; restore
                                        // it so the field re-syncs to the name
                                        text = Qt.binding(function() { return modelData; });
                                    }
                                }

                                // Commit whenever the text actually changed,
                                // regardless of which row is now active: tapping
                                // another row moves editingIndex before this
                                // field's focus-out fires, so guarding on it would
                                // drop the edit. _committedText de-dupes the
                                // editingFinished + focus-out double fire.
                                function _fpCommit() {
                                    if (text !== "" && text !== modelData && text !== _committedText) {
                                        _committedText = text;
                                        fingerprintPageId.renameFinger(modelData, text);
                                    }
                                    if (fingerprintPageId.editingIndex === index)
                                        fingerprintPageId.editingIndex = -1;
                                }
                            }

                            // Tap the name to edit it; swipe the row sideways to
                            // ask for delete confirmation (webOS delete gesture).
                            MouseArea {
                                anchors.fill: parent
                                enabled: !fingerRow.editing

                                property real _pressX: 0

                                onPressed: (mouse) => { _pressX = mouse.x; }
                                onReleased: (mouse) => {
                                    if (Math.abs(mouse.x - _pressX) > Units.gu(4)) {
                                        fingerRow.pendingDelete = true;
                                    } else {
                                        fingerprintPageId.editingIndex = index;
                                        listView.positionViewAtIndex(index, ListView.Contain);
                                        nameField.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        // Delete confirmation: Cancel (grey) + Delete (red),
                        // centred, matching the legacy webOS swipe-to-delete.
                        Row {
                            anchors.centerIn: parent
                            spacing: Units.gu(2)
                            visible: fingerRow.pendingDelete

                            Button {
                                text: "Cancel"
                                LuneOSButton.mainColor: LuneOSButton.secondaryColor
                                onClicked: fingerRow.pendingDelete = false
                            }

                            Button {
                                text: "Delete"
                                LuneOSButton.mainColor: LuneOSButton.negativeColor
                                LuneOSButton.textColor: "white"
                                onClicked: {
                                    fingerprintPageId.removeFinger(modelData);
                                    fingerRow.pendingDelete = false;
                                }
                            }
                        }

                        // Separator between rows, as in the other settings lists.
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 1
                            color: "#b0b0b0"
                        }
                    }
                }
            }
        }
    }

    PasscodePopup {
        id: enrollPasscodePopup

        onVerifyRequested: (passcode) => fingerprintPageId._verifyForEnroll(passcode)
    }
}
