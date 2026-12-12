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
import Connman 0.2

import "../src/qml/Connectivity"

/*
 * Forget network in the network details popup. connman will not remove an
 * 802.1X network that the wifi service provisioned, so Forget also deletes
 * the wifi service's profile for that SSID, which takes the file with it.
 * The wifi service is a stand-in that remembers what it was asked.
 * Run with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    QtObject {
        id: fakeLuna
        property var calls: []
        property var profiles: []
        property bool listFails: false

        function reply(fields) { return { "payload": JSON.stringify(fields) }; }

        function call(uri, args, onReply, onError) {
            calls.push({ "uri": uri, "request": JSON.parse(args) });
            if (uri === "luna://com.webos.service.wifi/getprofilelist") {
                if (listFails)
                    onReply(reply({ "returnValue": false, "errorCode": 1 }));
                else
                    onReply(reply({ "returnValue": true, "profileList": profiles }));
            } else if (uri === "luna://com.webos.service.wifi/deleteprofile") {
                onReply(reply({ "returnValue": true }));
            } else {
                onError("unrecognized call: " + uri);
            }
        }

        function deleted() {
            var ids = [];
            for (var i = 0; i < calls.length; ++i)
                if (calls[i].uri === "luna://com.webos.service.wifi/deleteprofile")
                    ids.push(calls[i].request.profileId);
            return ids;
        }
    }

    Component {
        id: serviceComponent
        NetworkService {
            property int removed: 0
            function remove() { removed++; }
        }
    }

    Component {
        id: popupComponent
        WiFiNetworkInfoPopup { }
    }

    function profile(id, ssid) {
        return { "wifiProfile": { "ssid": ssid, "profileId": id,
                                  "security": { "securityType": ["ieee8021x"] } } };
    }

    TestCase {
        name: "WiFiForget"
        when: windowShown

        property var popup: null
        property var service: null

        function init() {
            fakeLuna.calls = [];
            fakeLuna.listFails = false;
            fakeLuna.profiles = [profile(1, "Home"), profile(2, "Corp"),
                                 profile(3, "Corp Guest")];
            service = createTemporaryObject(serviceComponent, root,
                                            { "name": "Corp", "favorite": true,
                                              "securityType": NetworkService.SecurityIEEE802 });
            popup = createTemporaryObject(popupComponent, root,
                                          { "service": service, "luna": fakeLuna });
            popup.open();
        }

        function test_enterpriseProfileDeleted() {
            verify(popup.forgettable);
            popup.forget();
            compare(service.removed, 1);
            compare(fakeLuna.deleted(), [2]);
            verify(!popup.opened);
        }

        // Only the profile of that exact SSID goes, however many there are.
        function test_onlyMatchingProfiles() {
            fakeLuna.profiles = [profile(4, "Corp"), profile(5, "corp"), profile(6, "Corp")];
            popup.forget();
            compare(fakeLuna.deleted(), [4, 6]);
        }

        function test_noProfile() {
            fakeLuna.profiles = [profile(1, "Home")];
            popup.forget();
            compare(service.removed, 1);
            compare(fakeLuna.deleted(), []);
        }

        // Without the wifi service, connman's removal still happens.
        function test_withoutLuna() {
            popup.luna = null;
            popup.forget();
            compare(service.removed, 1);
            compare(fakeLuna.calls.length, 0);
        }

        // The button says which network: the heading is easy to read past.
        function test_buttonNamesTheNetwork() {
            var button = findChild(popup.contentItem, "forgetButton");
            verify(button !== null);
            compare(button.text, "Forget Corp");
        }

        // The network in use is only forgotten on a second press.
        function test_connectedNetworkAsksFirst() {
            service.connected = true;
            var note = findChild(popup.contentItem, "forgetConfirmText");
            verify(!note.visible);
            popup.forget();
            compare(service.removed, 0);
            compare(fakeLuna.calls.length, 0);
            verify(popup.opened);
            verify(note.visible);
            verify(note.text.indexOf("Corp") >= 0);
            popup.forget();
            compare(service.removed, 1);
            compare(fakeLuna.deleted(), [2]);
            verify(!popup.opened);
        }

        // The question is for that network, that time.
        function test_confirmationDoesNotCarryOver() {
            service.connected = true;
            popup.forget();
            verify(popup.confirmForget);
            popup.close();
            verify(!popup.confirmForget);
            popup.open();
            popup.forget();
            compare(service.removed, 0);
        }

        function test_listFails() {
            fakeLuna.listFails = true;
            popup.forget();
            compare(service.removed, 1);
            compare(fakeLuna.deleted(), []);
        }
    }
}
