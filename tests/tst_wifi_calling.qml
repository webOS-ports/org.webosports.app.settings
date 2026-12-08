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

/*
 * The Mobile Network page's Wi-Fi calling choice: what telephonyd's
 * networkStatusQuery reports, and imsWfcPreferenceSet when the user picks
 * another, against a fake subscribe and call that answer as telephonyd
 * does. Run with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    // the networkStatusQuery subscription: { args, reply, error, cancelled }
    property var subscription: null
    property int subscribeCount: 0

    function fakeSubscribe(uri, json, onReply, onError) {
        var entry = { "uri": uri, "args": JSON.parse(json), "reply": onReply, "error": onError,
                      "cancelled": false };
        subscription = entry;
        subscribeCount++;
        return { "cancel": function() { entry.cancelled = true; } };
    }

    // imsWfcPreferenceSet calls as made: { uri, args, reply, error }
    property var calls: []

    function fakeCall(uri, json, onReply, onError) {
        calls = calls.concat([{ "uri": uri, "args": JSON.parse(json), "reply": onReply, "error": onError }]);
    }

    Component {
        id: sectionComponent
        WifiCallingSection {
            width: root.width
            subscribe: root.fakeSubscribe
            call: root.fakeCall
        }
    }

    Component {
        id: pageComponent
        NetworkSettingsPage {
            anchors.fill: parent
            apnDatabase: Qt.resolvedUrl("data/provision-test.json")
        }
    }

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings"
    property Component actionHeaderComponent

    TestCase {
        name: "WifiCalling"
        when: windowShown

        property var section: null

        function init() {
            root.subscription = null;
            root.subscribeCount = 0;
            root.calls = [];
            section = createTemporaryObject(sectionComponent, root);
            verify(section !== null, "the section did not load");
        }

        function selector() {
            var s = findChild(section, "wfcPreferenceSelector");
            verify(s !== null);
            return s;
        }

        // networkStatusQuery's answer, with an ims object as given
        function report(ims) {
            var extended = { "state": "service", "registration": "home", "simId": 0 };
            if (ims !== undefined)
                extended.ims = ims;
            root.subscription.reply({ "payload": JSON.stringify({ "returnValue": true, "extended": extended }) });
        }

        function answer(i, payload) {
            root.calls[i].reply({ "payload": JSON.stringify(payload) });
        }

        // the user picks entry index, as the ComboBox does
        function pick(index) {
            selector().currentIndex = index;
            selector().activated(index);
        }

        function test_followsTheVoiceSim() {
            compare(root.subscribeCount, 1);
            compare(root.subscription.uri, "luna://com.palm.telephony/networkStatusQuery");
            // no simId: the voice SIM's
            compare(root.subscription.args.simId, undefined);
            compare(root.subscription.args.subscribe, true);
        }

        function test_hiddenUntilReported() {
            verify(!section.visible);
            report({ "registered": true });
            verify(!section.visible);
            report(undefined);
            verify(!section.visible);
            report({ "registered": false, "wfcPreference": "cellular" });
            verify(section.visible);
            compare(selector().currentIndex, 1);
            report({ "registered": false, "wfcPreference": "wifi-only" });
            compare(selector().currentIndex, 2);
            // one it does not know: nothing to choose from
            report({ "registered": false, "wfcPreference": "unknown" });
            verify(!section.visible);
        }

        function test_failedQueryHides() {
            report({ "wfcPreference": "wifi" });
            verify(section.visible);
            root.subscription.reply({ "payload": JSON.stringify({ "returnValue": false }) });
            verify(!section.visible);
            report({ "wfcPreference": "wifi" });
            root.subscription.error("gone");
            verify(!section.visible);
        }

        function test_choose() {
            report({ "wfcPreference": "wifi" });
            pick(1);
            compare(root.calls.length, 1);
            compare(root.calls[0].uri, "luna://com.palm.telephony/imsWfcPreferenceSet");
            compare(root.calls[0].args.preference, "cellular");
            compare(root.calls[0].args.simId, undefined);
            // one at a time
            verify(section.pending);
            verify(!selector().enabled);
            section.choose("wifi-only");
            compare(root.calls.length, 1);

            answer(0, { "returnValue": true });
            verify(!section.pending);
            verify(selector().enabled);
            compare(section.preference, "cellular");
            compare(selector().currentIndex, 1);
            compare(section.errorText, "");

            pick(2);
            compare(root.calls[1].args.preference, "wifi-only");
        }

        function test_sameIsNotSent() {
            report({ "wfcPreference": "cellular" });
            pick(1);
            compare(root.calls.length, 0);
            section.choose("bogus");
            compare(root.calls.length, 0);
        }

        // a modem with Wi-Fi calling of its own: not available, not offered
        function test_modemKeepsItsOwn() {
            report({ "wfcPreference": "wifi" });
            pick(2);
            answer(0, { "returnValue": false, "errorCode": 3 });
            verify(!section.settable);
            verify(!section.visible);
            compare(section.preference, "wifi");
            compare(selector().currentIndex, 0);
            compare(section.errorText, "");
        }

        function test_failureShownAndReverted() {
            report({ "wfcPreference": "wifi" });
            pick(1);
            answer(0, { "returnValue": false, "errorCode": 5 });
            verify(section.visible);
            verify(section.errorText !== "");
            verify(findChild(section, "wfcPreferenceError").visible);
            compare(selector().currentIndex, 0);
            compare(section.preference, "wifi");

            // no answer at all
            pick(2);
            root.calls[1].error("timeout");
            compare(selector().currentIndex, 0);
            verify(!section.pending);

            // the next one that works clears it
            pick(1);
            answer(2, { "returnValue": true });
            compare(section.errorText, "");
        }

        // telephonyd gone and back: the subscription ends and starts again
        function test_serviceRestart() {
            report({ "wfcPreference": "cellular" });
            var first = root.subscription;
            section.serviceAvailable = false;
            verify(first.cancelled);
            verify(!section.visible);
            section.serviceAvailable = true;
            compare(root.subscribeCount, 2);
            verify(root.subscription !== first);
            report({ "wfcPreference": "cellular" });
            verify(section.visible);
        }

        function test_cancelledWhenDestroyed() {
            var s = root.subscription;
            section.destroy();
            wait(0);
            verify(s.cancelled);
        }

        function test_onThePage() {
            var page = createTemporaryObject(pageComponent, root);
            verify(page !== null, "the page did not load");
            var s = findChild(page, "wifiCallingSection");
            verify(s !== null);
            verify(s.subscribe !== null && s.call !== null);
        }
    }
}
