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

import "../src/qml/Connectivity"
import "../src/qml/General"

/*
 * Popups with a text field and the on-screen keyboard, on a 480x800 phone
 * with the keys over the lower 45%: the Wi-Fi password popup (centred above
 * them by the LuneOS style) and the dictionary (which can be as tall as the
 * window, and caps itself at the keys). Needs the luneos-components whose
 * style Popup has keyboardTop. Run with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    Component {
        id: passphraseComponent
        WiFiProvidePassphrasePopup {
            serviceName: "Home"
            requestedFields: ({ "Passphrase": {} })
        }
    }

    Component {
        id: dictionaryComponent
        DictionaryPopup {
            words: [{ _id: "1", word: "LuneOS" }]
            shortcuts: [{ _id: "2", shortcut: "brb", substitution: "be right back" }]
        }
    }

    TestCase {
        name: "PopupsKeyboard"
        when: windowShown

        readonly property real keys: 360

        function showWithKeyboard(component) {
            var popup = createTemporaryObject(component, root);
            verify(popup !== null, "the popup did not load");
            popup._keyboard.heightForTest = keys;
            popup.open();
            tryVerify(function() { return popup.opened; });
            return popup;
        }

        function test_passphrase_above_keyboard() {
            var popup = showWithKeyboard(passphraseComponent);
            var top = popup.parent.height - keys;
            compare(popup.keyboardTop, top);
            verify(popup.y >= 0);
            verify(popup.y + popup.height <= top,
                   "the popup ends at " + (popup.y + popup.height) + ", the keys start at " + top);
        }

        function test_dictionary_capped_at_keyboard() {
            var popup = showWithKeyboard(dictionaryComponent);
            var top = popup.parent.height - keys;
            verify(popup.y >= 0);
            verify(popup.y + popup.height <= top,
                   "the popup ends at " + (popup.y + popup.height) + ", the keys start at " + top);
            // The keyboard gone, it is as tall as it was.
            popup._keyboard.heightForTest = 0;
            verify(popup.y + popup.height > top, "taller again without the keyboard");
        }

        function find(item, match) {
            if (match(item))
                return item;
            for (var i = 0; i < item.children.length; ++i) {
                var found = find(item.children[i], match);
                if (found)
                    return found;
            }
            return null;
        }

        function field(popup, placeholder) {
            return find(popup.contentItem, function(i) { return i.placeholderText === placeholder; });
        }

        function tab(popup, text) {
            return find(popup.contentItem, function(i) { return i.text === text && i.clicked !== undefined; });
        }

        // The tab of the field in use is changed: the typing goes to the
        // field that shows now. The tab is chosen without a press, which in
        // some versions of the style takes the focus itself.
        function test_dictionary_tab_takes_the_typing_along_data() {
            return [
                { tag: "from a word", from: "Words", field: "Add a word", to: "Shortcuts", expect: "brb" },
                { tag: "from a shortcut", from: "Shortcuts", field: "brb", to: "Words", expect: "Add a word" },
                { tag: "from its long form", from: "Shortcuts", field: "be right back", to: "Words", expect: "Add a word" }
            ];
        }

        function test_dictionary_tab_takes_the_typing_along(data) {
            var popup = showWithKeyboard(dictionaryComponent);
            tab(popup, data.from).checked = true;
            var before = field(popup, data.field);
            before.forceActiveFocus();
            verify(before.activeFocus);
            tab(popup, data.to).checked = true;
            var now = field(popup, data.expect);
            verify(now.visible);
            verify(now.activeFocus, "the field that shows has the focus");
            keyClick(Qt.Key_A);
            compare(now.text, "a");
            compare(before.text, "");
        }

        // No field in use: a tab does not bring the keyboard up
        function test_dictionary_tab_alone_focuses_nothing() {
            var popup = showWithKeyboard(dictionaryComponent);
            tab(popup, "Words").forceActiveFocus();
            tab(popup, "Shortcuts").checked = true;
            verify(!field(popup, "brb").activeFocus);
            verify(!field(popup, "Add a word").activeFocus);
        }
    }
}
