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

import "../src/qml/General"

/*
 * The PIN dialog of the Screen Lock page: a new PIN takes four to eight
 * digits, the current one is checked at whatever length it has. Run with
 * tests/run-tests.sh.
 */
Item {
    id: root
    width: 720
    height: 720

    Component {
        id: popupComponent
        PasscodePopup {
            parent: root
        }
    }

    SignalSpy {
        id: chosenSpy
        signalName: "chosen"
    }
    SignalSpy {
        id: verifySpy
        signalName: "verifyRequested"
    }

    SignalSpy {
        id: cancelledSpy
        signalName: "cancelled"
    }

    TestCase {
        name: "PasscodePopup"
        when: windowShown

        property var popup: null

        function fields(item, out) {
            if (!item)
                return out;
            if (item.echoMode === TextInput.Password && item.placeholderText !== undefined)
                out.push(item);
            for (var i = 0; i < item.children.length; i++)
                fields(item.children[i], out);
            return out;
        }

        function open(mode, lockMode) {
            popup = createTemporaryObject(popupComponent, root, { mode: mode, lockMode: lockMode });
            verify(popup !== null, "the popup did not load");
            chosenSpy.target = popup;
            verifySpy.target = popup;
            chosenSpy.clear();
            verifySpy.clear();
            popup.open();
            tryCompare(popup, "opened", true);
            return fields(popup.contentItem, []);
        }

        function type(field, text) {
            field.text = text;
        }

        function test_new_pin_lengths_data() {
            return [
                { tag: "3 digits", pin: "735", valid: false },
                { tag: "4 digits", pin: "7351", valid: true },
                { tag: "6 digits", pin: "735190", valid: true },
                { tag: "8 digits", pin: "73519046", valid: true },
            ];
        }

        function test_new_pin_lengths(data) {
            var f = open("set", "pin");
            compare(f.length, 2);
            type(f[0], data.pin);
            type(f[1], data.pin);
            compare(f[0].text, data.pin);
            compare(popup.entryValid, data.valid);
        }

        function test_new_pin_stops_at_eight() {
            var f = open("set", "pin");
            type(f[0], "1357924680");
            compare(f[0].text.length, 8);
            compare(f[0].text, "13579246");
        }

        function test_new_pin_is_digits_only() {
            var f = open("set", "pin");
            type(f[0], "12a34b5");
            compare(f[0].text, "12345");
        }

        function test_mismatch_is_refused() {
            var f = open("set", "pin");
            type(f[0], "73519046");
            type(f[1], "73519047");
            compare(popup.entryValid, false);
        }

        function test_current_pin_any_length() {
            var f = open("verify", "pin");
            type(f[0], "135792468024");
            compare(f[0].text, "135792468024");
            verify(popup.entryValid);
            popup._submit();
            compare(verifySpy.count, 1);
            compare(verifySpy.signalArguments[0][0], "135792468024");
        }

        function find(item, text) {
            if (item.text === text && item.clicked !== undefined)
                return item;
            for (var i = 0; i < item.children.length; ++i) {
                var found = find(item.children[i], text);
                if (found)
                    return found;
            }
            return null;
        }

        // The keyboard is up while a field has the focus. Were a press on the
        // button to take that, the keyboard would go and the dialog with it,
        // from under the finger, and the tap would be lost.
        function test_one_tap_on_the_button_data() {
            return [
                { tag: "continue", mode: "verify", lockMode: "pin", button: "Continue" },
                { tag: "save", mode: "set", lockMode: "password", button: "Save" },
                { tag: "cancel", mode: "set", lockMode: "password", button: "Cancel" }
            ];
        }

        function test_one_tap_on_the_button(data) {
            var f = open(data.mode, data.lockMode);
            popup._keyboard.heightForTest = Qt.binding(function () {
                return f[0].activeFocus || (f[1] && f[1].activeFocus) ? 330 : 0;
            });
            for (var i = 0; i < f.length; ++i)
                type(f[i], "135792");
            cancelledSpy.target = popup;
            cancelledSpy.clear();
            tryCompare(popup._keyboard, "height", 330);

            var button = find(popup.contentItem, data.button);
            waitForRendering(button);
            // The finger stays where it is, whatever the dialog does
            var at = button.mapToItem(root, button.width / 2, button.height / 2);
            var finger = touchEvent(root);
            finger.press(0, root, at.x, at.y).commit();
            wait(50);
            // No finger is quite still, and it is then that Qt looks whether
            // it is on the button
            finger.move(0, root, at.x + 2, at.y + 1).commit();
            finger.release(0, root, at.x + 2, at.y + 1).commit();
            compare(verifySpy.count + chosenSpy.count + cancelledSpy.count, 1);
        }

        // A press does not give the buttons the focus, but Tab does: with a
        // hardware keyboard and no finger, Cancel is reached no other way.
        function test_tab_reaches_the_buttons() {
            var f = open("set", "password");
            cancelledSpy.target = popup;
            cancelledSpy.clear();
            var cancel = find(popup.contentItem, "Cancel");
            tryCompare(f[0], "activeFocus", true);
            for (var i = 0; i < 4 && !cancel.activeFocus; ++i)
                keyClick(Qt.Key_Tab);
            verify(cancel.activeFocus, "Tab did not reach Cancel");
            keyClick(Qt.Key_Space);
            compare(cancelledSpy.count, 1);
        }

        function test_long_password_is_not_cut() {
            var f = open("set", "password");
            var pw = "correct horse battery staple";
            type(f[0], pw);
            type(f[1], pw);
            compare(f[0].text, pw);
            verify(popup.entryValid);
        }
    }
}
