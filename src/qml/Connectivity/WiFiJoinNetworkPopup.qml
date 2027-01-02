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
// Units & font sizes
import LunaNext.Common 0.1
// LS2 access
import LuneOS.Service 1.0
import LuneOS.Forms 1.0

import "WiFiSecurity.js" as WiFiSecurity

/*
 * Join a network through com.webos.service.wifi/connect rather than
 * connman's agent, for what the agent cannot ask:
 *
 * - an 802.1X (WPA-Enterprise) network in the list (openEnterprise): connman
 *   joins one only from a provisioning file, which the adapter writes from
 *   what is filled in here;
 * - Add network (openAdd): a network that is not in the list, because it
 *   does not broadcast its name or is not in range yet. It is saved, so it
 *   is joined when it comes into range.
 */
Popup {
    id: joinPopup

    // var, not LunaService, so a test can hand it a stand-in
    property var luna

    // The network's name; fixed for a network from the list
    property string ssid: ""
    // true: Add network, with a name field and a choice of security
    property bool adding: false
    property string message: ""
    property bool busy: false

    readonly property string security: adding ? securityBox.currentValue : "ieee8021x"
    readonly property string problem: {
        if (adding && ssidField.text === "")
            return "Enter the network's name.";
        if (adding && WiFiSecurity.utf8Length(ssidField.text) > 32)
            return "A network name has at most 32 bytes.";
        if (security === "ieee8021x")
            return enterpriseFields.problem;
        if (security === "psk" || security === "wep")
            return WiFiSecurity.passkeyProblem(security, passkeyField.text);
        return "";
    }

    // The adapter's answer, for the page and tests
    signal finished(bool joined, string ssid)

    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape

    width: Math.min(parent.width - Units.gu(4), Units.gu(46))
    // keyboardTop: the window's height, or where the on-screen keys start
    height: Math.min(keyboardTop - Units.gu(4), Units.gu(70))

    function openEnterprise(name) {
        _reset();
        adding = false;
        ssid = name;
        open();
    }

    function openAdd() {
        _reset();
        adding = true;
        ssid = "";
        open();
        ssidField.forceActiveFocus();
    }

    function _reset() {
        message = "";
        busy = false;
        ssidField.text = "";
        hiddenBox.checked = true;
        securityBox.currentIndex = WiFiSecurity.addNetworkSecurities.length - 2; // psk
        passkeyField.text = "";
        enterpriseFields.clear();
    }

    function submit() {
        if (problem !== "") {
            message = problem;
            return;
        }
        var name = adding ? ssidField.text : ssid;
        var request = WiFiSecurity.addNetworkRequest(name, security, passkeyField.text,
                                                     adding && hiddenBox.checked,
                                                     enterpriseFields.form);
        busy = true;
        message = "";
        luna.call("luna://com.webos.service.wifi/connect", JSON.stringify(request),
                  function (reply) { _answer(name, reply); },
                  function (error) { _answer(name, { "payload": JSON.stringify(
                                         { "returnValue": false, "errorText": "" + error }) }); });
    }

    function _answer(name, reply) {
        busy = false;
        var response = {};
        try {
            response = JSON.parse(reply.payload);
        } catch (e) {
            response = { "returnValue": false };
        }
        if (response.returnValue) {
            finished(true, name);
            close();
            return;
        }
        // Not in range: the adapter has saved it (storeProfile), and it is
        // joined when it is.
        if (response.errorCode === 102 && adding) {
            finished(false, name);
            close();
            return;
        }
        message = response.errorText ? "Could not join: " + response.errorText
                                     : "Could not join the network.";
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Units.gu(1)

        Label {
            Layout.fillWidth: true
            text: joinPopup.adding ? "Add network" : joinPopup.ssid
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: FontUtils.sizeToPixels("18pt")
            font.weight: Font.Bold
        }

        Flickable {
            id: formFlickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: formColumn.height
            flickableDirection: Flickable.AutoFlickIfNeeded

            Column {
                id: formColumn
                width: formFlickable.width
                spacing: Units.gu(1)

                FormTextField {
                    id: ssidField
                    objectName: "ssid"
                    width: parent.width
                    visible: joinPopup.adding
                    placeholderText: "Network name"
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                                      | Qt.ImhPreferLowercase
                }
                CheckBox {
                    id: hiddenBox
                    objectName: "hidden"
                    width: parent.width
                    visible: joinPopup.adding
                    text: "Hidden network"
                    LayoutMirroring.enabled: true
                }

                Label {
                    visible: joinPopup.adding
                    text: "Security"
                    font.pixelSize: FontUtils.sizeToPixels("small")
                }
                ComboBox {
                    id: securityBox
                    objectName: "security"
                    width: parent.width
                    visible: joinPopup.adding
                    textRole: "text"
                    valueRole: "value"
                    model: WiFiSecurity.addNetworkSecurities
                }

                FormTextField {
                    id: passkeyField
                    objectName: "passkey"
                    width: parent.width
                    visible: joinPopup.security === "psk" || joinPopup.security === "wep"
                    placeholderText: "Password"
                    echoMode: TextInput.Password
                    revealable: true
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                }

                WiFiEnterpriseFields {
                    id: enterpriseFields
                    objectName: "enterpriseFields"
                    width: parent.width
                    visible: joinPopup.security === "ieee8021x"
                }
            }

            ScrollIndicator.vertical: ScrollIndicator { }
        }

        // The form stays up until the network is joined or refuses, which
        // takes seconds for an 802.1X network: say it is being joined.
        RowLayout {
            objectName: "joinBusy"
            Layout.fillWidth: true
            visible: joinPopup.busy
            spacing: Units.gu(1)

            BusyIndicator {
                objectName: "joinBusyIndicator"
                running: joinPopup.busy
                Layout.preferredWidth: Units.gu(3)
                Layout.preferredHeight: Units.gu(3)
            }
            Label {
                Layout.fillWidth: true
                text: joinPopup.adding ? "Saving\u2026" : "Connecting\u2026"
                color: Colors.secondaryText
                font.pixelSize: FontUtils.sizeToPixels("small")
            }
        }

        Label {
            objectName: "joinMessage"
            Layout.fillWidth: true
            // The adapter's refusal, or else what the form still needs,
            // which is why Connect is not available yet
            visible: text !== ""
            text: joinPopup.message !== "" ? joinPopup.message : joinPopup.problem
            wrapMode: Text.WordWrap
            color: joinPopup.message !== "" ? "red" : Colors.secondaryText
            font.pixelSize: FontUtils.sizeToPixels("small")
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Units.gu(1)

            Button {
                Layout.fillWidth: true
                text: "Cancel"
                LuneOSButton.mainColor: LuneOSButton.secondaryColor
                onClicked: joinPopup.close()
            }
            Button {
                objectName: "joinButton"
                Layout.fillWidth: true
                text: joinPopup.adding ? "Save" : "Connect"
                enabled: !joinPopup.busy && joinPopup.problem === ""
                LuneOSButton.mainColor: LuneOSButton.affirmativeColor
                onClicked: joinPopup.submit()
            }
        }
    }
}
