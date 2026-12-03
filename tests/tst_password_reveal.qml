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

import QtQuick
import QtQuick.Controls.LuneOS
import QtTest

import "../src/qml/Connectivity"
import "../src/qml/General"
import "../src/qml/Common"

/*
 * The Show/Hide toggle on the password fields that have one: the SIM PIN and
 * new PIN, the access point password, a certificate's passphrase and a VPN
 * password field, and none on a VPN text field. Needs luneos-components with
 * FormTextField's "revealable". Run with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings"
    property Component actionHeaderComponent

    Component {
        id: networkComponent
        NetworkSettingsPage {
            anchors.fill: parent
            apnDatabase: Qt.resolvedUrl("data/provision-test.json")
        }
    }

    Component {
        id: certificateComponent
        CertificatePage {
            anchors.fill: parent
        }
    }

    Component {
        id: vpnComponent
        VpnFormFieldsColumn {
            width: 400
            fields: [
                { id: "user", type: "textfield", label: "Username" },
                { id: "pass", type: "passwordfield", label: "Password" }
            ]
        }
    }

    TestCase {
        name: "PasswordReveal"
        when: windowShown

        function named(parent, name) {
            var c = findChild(parent, name);
            verify(c !== null, name);
            return c;
        }

        // Scroll a Flickable the field is in until the field is in view, as
        // a finger would, for the tap to land on its toggle.
        function scrollTo(field) {
            for (var p = field.parent; p; p = p.parent) {
                if (p.contentY !== undefined && p.contentHeight !== undefined) {
                    var y = field.mapToItem(p.contentItem, 0, 0).y;
                    p.contentY = Math.max(0, Math.min(y, p.contentHeight - p.height));
                    return;
                }
            }
        }

        // A password field with a toggle: masked until the toggle is tapped,
        // shown after, and masked again once emptied.
        function checkRevealable(field) {
            compare(field.revealable, true, "revealable");
            compare(field.echoMode, TextInput.Password, "masked at first");
            field.text = "1234";
            var toggle = named(field, "passwordRevealToggle");
            verify(toggle.visible, "toggle shown");
            scrollTo(field);
            mouseClick(toggle);
            compare(field.echoMode, TextInput.Normal, "shown after a tap");
            field.text = "";
            compare(field.echoMode, TextInput.Password, "masked again once emptied");
        }

        function test_sim_pin_fields() {
            var page = createTemporaryObject(networkComponent, root);
            verify(page !== null);
            var popup = named(page, "simPinPopup");
            popup.mode = "change";
            popup.open();
            tryCompare(popup, "opened", true, 2000);
            checkRevealable(named(popup.contentItem, "simPinField"));
            checkRevealable(named(popup.contentItem, "simNewPinField"));

            var pin = named(popup.contentItem, "simPinField");
            pin.text = "1234";
            pin.revealed = true;
            popup.close();
            tryCompare(popup, "visible", false, 2000);
            compare(pin.echoMode, TextInput.Password, "masked again once closed");
        }

        function test_apn_password() {
            var page = createTemporaryObject(networkComponent, root);
            verify(page !== null);
            var popup = named(page, "apnEditPopup");
            popup.open();
            tryCompare(popup, "opened", true, 2000);
            checkRevealable(named(popup.contentItem, "apnPassField"));
        }

        function test_certificate_passphrase() {
            var page = createTemporaryObject(certificateComponent, root);
            verify(page !== null);
            var popup = named(page, "certImportPopup");
            popup.open();
            tryCompare(popup, "opened", true, 2000);
            checkRevealable(named(popup.contentItem, "certPassphraseField"));
        }

        function test_vpn_fields() {
            var column = createTemporaryObject(vpnComponent, root);
            verify(column !== null);
            var toggles = [];
            var texts = [];
            // The two FormTextFields, in the order of the fields
            function walk(item) {
                for (var i = 0; i < item.children.length; ++i) {
                    var c = item.children[i];
                    if (c.hasOwnProperty("revealable") && c.hasOwnProperty("acceptable"))
                        texts.push(c);
                    else
                        walk(c);
                }
            }
            walk(column);
            compare(texts.length, 2);

            var user = texts[0], pass = texts[1];
            compare(user.echoMode, TextInput.Normal);
            user.text = "someone";
            compare(named(user, "passwordRevealToggle").visible, false, "no toggle on a text field");

            checkRevealable(pass);
            pass.text = "secret";
            pass.revealed = true;
            verify(pass.inputMethodHints & Qt.ImhNoPredictiveText, "ImhNoPredictiveText");
            verify(pass.inputMethodHints & Qt.ImhSensitiveData, "ImhSensitiveData");
        }
    }
}
