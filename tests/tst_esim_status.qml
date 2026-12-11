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
import QtTest
import LuneOS.Service 1.0
import LunaNext.Common 0.1

import "../src/qml/Connectivity"

/*
 * The eSIM page's getStatus subscription outlives the service: when the
 * adapter goes away the hub ends the subscription with a last reply, and the
 * page takes it out again - after a second, then longer while the service
 * stays away - and reads the card once it is back. Against a stand-in for
 * com.webos.service.esim that answers as the adapter and the hub do.
 * Run with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings"
    property Component actionHeaderComponent

    readonly property string esim: "luna://com.webos.service.esim/"

    Component {
        id: pageComponent
        EsimPage { anchors.fill: parent }
    }

    Component {
        id: fakeLunaComponent
        LunaService {
            property var calls: []
            property var subscriber: null
            property var subscriberError: null
            property int cancelled: 0
            // How the next subscribe goes: "open", or "unsent" when the
            // call cannot go out at all (the plugin's error callback)
            property string nextSubscribe: "open"

            function _answer(fct, response) {
                if (fct)
                    fct({"payload": JSON.stringify(response)});
            }
            function call(uri, args, ok, err) {
                calls.push({"uri": uri, "args": JSON.parse(args)});
                if (uri === root.esim + "getProfiles")
                    _answer(ok, {"returnValue": true, "result": []});
                else if (uri === root.esim + "getChipInfo")
                    _answer(ok, {"returnValue": true, "result": {"eidValue": "0"}});
                else
                    _answer(ok, {"returnValue": true});
            }
            function subscribe(uri, args, ok, err) {
                var fake = this;
                calls.push({"uri": uri, "args": JSON.parse(args)});
                if (nextSubscribe === "unsent") {
                    err("Failed to call remote service: not permitted");
                    return null;
                }
                subscriber = ok;
                subscriberError = err;
                return {"cancel": function () { fake.cancelled++; }};
            }
            function sendStatus(status) {
                var reply = {"returnValue": true, "subscribed": true};
                for (var k in status)
                    reply[k] = status[k];
                _answer(subscriber, reply);
            }
            // As luna-service2 ends a call whose service has gone
            function serviceDown() {
                var ended = subscriber;
                subscriber = null;
                _answer(ended, {"serviceName": "com.webos.service.esim",
                                "returnValue": false, "errorCode": -1,
                                "errorText": "com.webos.service.esim is not running."});
            }
            function callsTo(method) {
                return calls.filter(function (c) { return c.uri === root.esim + method; });
            }
        }
    }

    TestCase {
        name: "EsimStatus"
        when: windowShown

        property var page
        property var luna

        readonly property var present: ({"available": true, "slotCount": 1,
                                         "activeSlot": 1, "simPresent": true})

        function init() {
            luna = createTemporaryObject(fakeLunaComponent, root);
            page = createTemporaryObject(pageComponent, root, {"luna": luna});
            verify(page !== null, "the page did not load");
            compare(luna.callsTo("getStatus").length, 1, "the page did not subscribe");
            compare(luna.callsTo("getStatus")[0].args, {"subscribe": true});
        }

        function test_backAfterRestart() {
            luna.sendStatus(present);
            compare(page.esimAvailable, true);
            compare(luna.callsTo("getProfiles").length, 1);

            luna.serviceDown();
            compare(page.esimAvailable, false);
            tryVerify(function () { return luna.callsTo("getStatus").length === 2; }, 3000,
                      "the subscription was not taken out again");

            luna.sendStatus(present);
            compare(page.esimAvailable, true, "the page did not come back");
            compare(luna.callsTo("getProfiles").length, 2, "the card was not read again");
            compare(luna.callsTo("getChipInfo").length, 2);
        }

        // While the service stays away the page asks less and less often
        function test_backoff() {
            luna.serviceDown();
            compare(page._resubscribeDelay, 1000);
            tryVerify(function () { return luna.callsTo("getStatus").length === 2; }, 3000);

            luna.serviceDown();
            compare(page._resubscribeDelay, 2000);
            wait(1300);
            compare(luna.callsTo("getStatus").length, 2, "asked again before its time");
            tryVerify(function () { return luna.callsTo("getStatus").length === 3; }, 3000);

            // A status starts the wait over
            luna.sendStatus(present);
            compare(page._resubscribeDelay, 0);
            luna.serviceDown();
            compare(page._resubscribeDelay, 1000);
        }

        function test_backoffCapped() {
            page._resubscribeDelay = 16000;
            luna.serviceDown();
            compare(page._resubscribeDelay, 30000);
            luna.serviceDown();
            compare(page._resubscribeDelay, 30000);
        }

        // A subscription the service itself refused is cancelled, not left open
        function test_refusedIsCancelled() {
            luna.sendStatus(present);
            luna.subscriber({"payload": JSON.stringify({"returnValue": false,
                                                        "errorText": "refused"})});
            compare(page.esimAvailable, false);
            tryVerify(function () { return luna.callsTo("getStatus").length === 2; }, 3000);
            compare(luna.cancelled, 1, "the old subscription was not cancelled");
        }

        // A call that could not go out at all: the error callback
        function test_unsentRetried() {
            luna.serviceDown();
            luna.nextSubscribe = "unsent";
            tryVerify(function () { return luna.callsTo("getStatus").length === 2; }, 3000);
            compare(page._resubscribeDelay, 2000);
            luna.nextSubscribe = "open";
            tryVerify(function () { return luna.callsTo("getStatus").length === 3; }, 4000);
            luna.sendStatus(present);
            compare(page.esimAvailable, true);
        }

        // Closing the page ends the wait with it
        function test_noRetryAfterClose() {
            luna.serviceDown();
            page.destroy();
            wait(1500);
            compare(luna.callsTo("getStatus").length, 1);
        }
    }
}
