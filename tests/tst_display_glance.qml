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

import "../src/qml/General"

/*
 * Display's Screen Off group: Double Tap to Wake, Glance and Glance Timeout,
 * com.palm.display's tapToWake, glance and glanceTimeout properties. Each row
 * is only there where the display manager says the device can do it
 * (tapToWakeSupported, glanceSupported), Glance Timeout only with Glance on,
 * and a change the display manager refuses puts the row back.
 *
 * com.palm.display is a stand-in LunaService that answers as the display
 * manager does: getProperty replies with the properties asked for and keeps
 * the subscriber; setProperty answers returnValue true and posts the change
 * to the subscriber, or, when the test says so, refuses with returnValue
 * false (as the display manager does for an unsupported or invalid value) or
 * fails the call outright. Run with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings"
    property Component actionHeaderComponent

    readonly property string display: "luna://com.palm.display/control/"

    Component {
        id: pageComponent
        DisplayPage { anchors.fill: parent }
    }

    Component {
        id: fakeLunaComponent
        LunaService {
            property var calls: []
            property var subscriptions: []
            property var displaySubscriber: null
            // "ok", "refused" (returnValue false) or "error" (the call itself
            // failed: the error callback)
            property string setAnswer: "ok"
            // What getProperty reports
            property var state: ({})

            function _answer(fct, response) {
                if (fct)
                    fct({"payload": JSON.stringify(response)});
            }
            function call(uri, args, ok, err) {
                var params = JSON.parse(args);
                calls.push({"uri": uri, "args": params});
                if (uri !== root.display + "setProperty") {
                    _answer(ok, {"returnValue": true});
                    return;
                }
                if (setAnswer === "refused") {
                    _answer(ok, {"returnValue": false, "errorCode": 59,
                                 "errorText": "'glance' is not supported on this device"});
                } else if (setAnswer === "error") {
                    // The real LunaService hands its error callback a string
                    if (err)
                        err("Failed to call remote service: Denied");
                } else {
                    _answer(ok, {"returnValue": true});
                    for (var key in params)
                        post(key, params[key]);
                }
            }
            function subscribe(uri, args, ok, err) {
                var params = JSON.parse(args);
                subscriptions.push({"uri": uri, "args": params});
                if (uri === root.display + "getProperty") {
                    displaySubscriber = ok;
                    var reply = {"returnValue": true, "subscribed": true};
                    params.properties.forEach(function (p) {
                        if (state.hasOwnProperty(p))
                            reply[p] = state[p];
                    });
                    _answer(ok, reply);
                }
                return {"cancel": function () {}};
            }
            // A change the display manager posts to getProperty's subscribers
            function post(key, value) {
                state[key] = value;
                var push = {"returnValue": true, "subscribed": true};
                push[key] = value;
                _answer(displaySubscriber, push);
            }
            function setCalls() {
                return calls.filter(function (c) { return c.uri === root.display + "setProperty"; });
            }
        }
    }

    TestCase {
        name: "DisplayGlance"
        when: windowShown

        property var page
        property var luna

        function findIn(item, test) {
            if (!item)
                return null;
            if (test(item))
                return item;
            var kids = item.data !== undefined ? item.data : item.children;
            if (kids) {
                for (var i = 0; i < kids.length; ++i) {
                    var found = findIn(kids[i], test);
                    if (found)
                        return found;
                }
            }
            if (item.contentItem && item.contentItem !== item && item.contentItem.parent !== item)
                return findIn(item.contentItem, test);
            return null;
        }
        function byName(name) {
            var found = findIn(page, function (o) { return o.objectName === name; });
            verify(found !== null, "no " + name + " on the page");
            return found;
        }
        function tapToWakeRow() { return byName("tapToWakeSwitch"); }
        function glanceRow() { return byName("glanceSwitch"); }
        function timeoutRow() { return byName("glanceTimeoutSelector"); }
        function timeoutCombo() {
            var combo = findIn(timeoutRow(), function (o) {
                return o !== timeoutRow() && o.popup !== undefined && o.currentIndex !== undefined;
            });
            verify(combo !== null, "no picker in Glance Timeout");
            return combo;
        }

        // Open the page against a display manager reporting state
        function open(state) {
            luna = createTemporaryObject(fakeLunaComponent, root, {"state": state});
            page = createTemporaryObject(pageComponent, root, {"luna": luna});
            verify(page !== null, "the page did not load");
        }
        function openSupported(extra) {
            var state = {"timeout": 60, "maximumBrightness": 70,
                         "tapToWakeSupported": true, "tapToWake": false,
                         "glanceSupported": true, "glance": false, "glanceTimeout": 600};
            for (var k in extra)
                state[k] = extra[k];
            open(state);
        }
        // The user flips a switch
        function flip(row) {
            waitForRendering(row);
            mouseClick(row);
        }
        // The user picks entry index of Glance Timeout, as the ComboBox does
        function pickTimeout(index) {
            var combo = timeoutCombo();
            combo.currentIndex = index;
            combo.activated(index);
        }

        function test_subscribes_for_the_properties() {
            openSupported({});
            var sub = luna.subscriptions.filter(function (s) {
                return s.uri === root.display + "getProperty";
            });
            compare(sub.length, 1, "one getProperty subscription");
            compare(sub[0].args.subscribe, true);
            ["tapToWakeSupported", "tapToWake", "glanceSupported", "glance", "glanceTimeout"]
                .forEach(function (p) {
                    verify(sub[0].args.properties.indexOf(p) >= 0, "does not ask for " + p);
                });
            // The rows that were there before still are
            verify(sub[0].args.properties.indexOf("timeout") >= 0);
            verify(sub[0].args.properties.indexOf("maximumBrightness") >= 0);
        }

        function test_hidden_when_unsupported() {
            // Stored as on, but this device cannot: nothing to offer
            open({"tapToWakeSupported": false, "tapToWake": true,
                  "glanceSupported": false, "glance": true, "glanceTimeout": 600});
            compare(tapToWakeRow().visible, false);
            compare(glanceRow().visible, false);
            compare(timeoutRow().visible, false);
            compare(page.screenOffExplanation, "");
        }

        function test_hidden_when_not_reported() {
            // A display manager that does not know the properties leaves
            // them out of its reply
            open({"timeout": 60, "maximumBrightness": 70});
            compare(tapToWakeRow().visible, false);
            compare(glanceRow().visible, false);
            compare(timeoutRow().visible, false);
        }

        function test_shown_when_supported() {
            openSupported({"tapToWake": true});
            compare(tapToWakeRow().visible, true);
            compare(tapToWakeRow().checked, true);
            compare(glanceRow().visible, true);
            compare(glanceRow().checked, false);
            // Glance off: no timeout to choose
            compare(timeoutRow().visible, false);
            compare(timeoutRow().enabled, false);
            verify(page.screenOffExplanation.indexOf("Double Tap to Wake") >= 0);
            verify(page.screenOffExplanation.indexOf("Glance") >= 0);
        }

        function test_each_row_on_its_own_support() {
            openSupported({"glanceSupported": false, "glance": true});
            compare(tapToWakeRow().visible, true);
            compare(glanceRow().visible, false);
            compare(timeoutRow().visible, false, "a timeout for a glance that cannot be shown");
            verify(page.screenOffExplanation.indexOf("Glance") < 0);

            openSupported({"tapToWakeSupported": false, "glance": true});
            compare(tapToWakeRow().visible, false);
            compare(glanceRow().visible, true);
            compare(timeoutRow().visible, true);
            compare(timeoutRow().enabled, true);
            verify(page.screenOffExplanation.indexOf("Double Tap") < 0);
        }

        function test_switch_sends_setProperty_data() {
            return [
                {"tag": "tapToWake", "key": "tapToWake", "row": "tapToWakeSwitch"},
                {"tag": "glance", "key": "glance", "row": "glanceSwitch"}
            ];
        }
        function test_switch_sends_setProperty(data) {
            openSupported({});
            var row = byName(data.row);
            flip(row);
            var sent = luna.setCalls();
            compare(sent.length, 1);
            var expected = {};
            expected[data.key] = true;
            compare(sent[0].args, expected);
            compare(row.checked, true);
            compare(page[data.key], true);

            flip(row);
            sent = luna.setCalls();
            compare(sent.length, 2);
            expected[data.key] = false;
            compare(sent[1].args, expected);
            compare(row.checked, false);
        }

        function test_glance_on_offers_the_timeout() {
            openSupported({});
            compare(timeoutRow().visible, false);
            flip(glanceRow());
            tryCompare(timeoutRow(), "visible", true);
            compare(timeoutRow().enabled, true);
            flip(glanceRow());
            tryCompare(timeoutRow(), "visible", false);
            compare(timeoutRow().enabled, false);
        }

        function test_refused_puts_the_switch_back_data() {
            return [
                {"tag": "tapToWake refused", "key": "tapToWake", "row": "tapToWakeSwitch", "answer": "refused"},
                {"tag": "tapToWake error", "key": "tapToWake", "row": "tapToWakeSwitch", "answer": "error"},
                {"tag": "glance refused", "key": "glance", "row": "glanceSwitch", "answer": "refused"},
                {"tag": "glance error", "key": "glance", "row": "glanceSwitch", "answer": "error"}
            ];
        }
        function test_refused_puts_the_switch_back(data) {
            openSupported({});
            luna.setAnswer = data.answer;
            var row = byName(data.row);
            flip(row);
            compare(luna.setCalls().length, 1, "nothing was asked for");
            tryCompare(row, "checked", false);
            compare(page[data.key], false);
            if (data.key === "glance")
                compare(timeoutRow().visible, false);
        }

        function test_refused_puts_back_what_the_service_said() {
            // Not the switch's previous position: what was last reported
            openSupported({"glance": true});
            luna.post("glance", false);
            compare(glanceRow().checked, false);
            luna.setAnswer = "refused";
            flip(glanceRow());
            tryCompare(glanceRow(), "checked", false);
        }

        function test_unsupported_at_runtime_hides_glance() {
            openSupported({"glance": true});
            compare(glanceRow().visible, true);
            compare(timeoutRow().visible, true);
            // The compositor turned the low-power mode down
            luna.post("glanceSupported", false);
            tryCompare(glanceRow(), "visible", false);
            compare(timeoutRow().visible, false);
            compare(timeoutRow().enabled, false);
            compare(tapToWakeRow().visible, true, "Double Tap to Wake is not the glance");
        }

        function test_follows_the_service() {
            openSupported({});
            luna.post("tapToWake", true);
            compare(tapToWakeRow().checked, true);
            luna.post("glance", true);
            compare(glanceRow().checked, true);
            luna.post("glanceTimeout", 300);
            compare(timeoutCombo().currentIndex, 1);
            luna.post("glanceTimeout", 0);
            compare(timeoutCombo().currentText, "Never");
        }

        function test_timeout_sends_seconds_data() {
            return [
                {"tag": "1 minute", "index": 0, "seconds": 60},
                {"tag": "5 minutes", "index": 1, "seconds": 300},
                {"tag": "30 minutes", "index": 3, "seconds": 1800},
                {"tag": "Never", "index": 4, "seconds": 0}
            ];
        }
        function test_timeout_sends_seconds(data) {
            openSupported({"glance": true});
            compare(timeoutCombo().currentText, "10 minutes", "the reported 600 s");
            pickTimeout(data.index);
            var sent = luna.setCalls();
            compare(sent.length, 1);
            compare(sent[0].args, {"glanceTimeout": data.seconds});
            compare(typeof sent[0].args.glanceTimeout, "number");
            compare(page.glanceTimeout, data.seconds);
            compare(timeoutCombo().currentText, data.tag);
        }

        function test_timeout_refused_puts_it_back() {
            openSupported({"glance": true});
            luna.setAnswer = "refused";
            pickTimeout(3);
            compare(luna.setCalls().length, 1);
            compare(page.glanceTimeout, 600);
            tryCompare(timeoutCombo(), "currentIndex", 2);
            compare(timeoutCombo().currentText, "10 minutes");
        }
    }
}
