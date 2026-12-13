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

import "../src/qml/General"

/*
 * Text Assist's Sticky Shift, in the Hardware Keyboard group: on until the
 * keyboard preference says false, and offered where there is a keyboard with a
 * Shift of its own. Against luneos-components' stand-ins; run with
 * tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings"
    property Component actionHeaderComponent

    Component {
        id: pageComponent
        TextAssistPage { anchors.fill: parent }
    }

    TestCase {
        name: "TextAssistStickyShift"
        when: windowShown

        function findByObjectName(item, name) {
            if (item.objectName === name)
                return item;
            for (var i = 0; i < item.children.length; ++i) {
                var found = findByObjectName(item.children[i], name);
                if (found)
                    return found;
            }
            return null;
        }

        function page() {
            var p = createTemporaryObject(pageComponent, root);
            verify(p !== null, "the page did not load");
            return p;
        }

        function keyboardStatus(p, hardware) {
            p._handleKeyboardStatus({ "payload": JSON.stringify({
                "returnValue": true, "hardwareKeyboard": hardware }) });
        }

        function test_on_until_the_preference_says_false() {
            var p = page();
            compare(p.stickyShift, true, "on before anything is read");

            p._handleGetPreferences({ "keyboard": { "autoCorrection": true } });
            compare(p.stickyShift, true, "no key is on");

            p._handleGetPreferences({ "keyboard": { "stickyShift": false } });
            compare(p.stickyShift, false);

            p._handleGetPreferences({ "keyboard": { "stickyShift": "no" } });
            compare(p.stickyShift, true, "only a false turns it off");
        }

        function test_switch_follows_and_writes_the_preference() {
            var p = page();
            keyboardStatus(p, { "present": true, "layout": "QWERTY" });
            p._handleGetPreferences({ "keyboard": { "stickyShift": false, "keyboardSize": "L" } });

            var sw = findByObjectName(p, "stickyShiftSwitch");
            verify(sw !== null, "no Sticky Shift switch");
            tryCompare(sw, "visible", true);
            compare(sw.checked, false);

            // Nothing is written before the preferences were read.
            tryCompare(p, "prefsLoaded", true);
            p._handleGetPreferences({ "keyboard": { "stickyShift": false, "keyboardSize": "L" } });
            p.setKeyboardPreference("stickyShift", true);
            compare(p.stickyShift, true);
            compare(sw.checked, true);
            compare(p.keyboardPrefs.stickyShift, true);
            compare(p.keyboardPrefs.keyboardSize, "L", "the rest of the object is kept");
        }

        function test_not_offered_for_a_keypad_or_without_a_keyboard() {
            var p = page();
            var sw = findByObjectName(p, "stickyShiftSwitch");
            verify(sw !== null, "no Sticky Shift switch");

            compare(sw.visible, false, "no keyboard, no group");

            keyboardStatus(p, { "present": true, "layout": "Unknown" });
            compare(sw.visible, false, "a keyboard nothing identified");

            keyboardStatus(p, { "present": true, "layout": "QWERTY" });
            tryCompare(sw, "visible", true);
        }
    }
}
