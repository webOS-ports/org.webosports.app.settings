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
 * Text Assist's Pre Keyboard group: the vibration strength under Vibrate on
 * Keys, and the words deleted from the keys' bar with Put Back. Against
 * luneos-components' stand-ins; run with tests/run-tests.sh.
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
        name: "TextAssistPre"
        when: windowShown

        function findByText(item, text) {
            if (item.text === text && item.visible)
                return item;
            for (var i = 0; i < item.children.length; ++i) {
                var found = findByText(item.children[i], text);
                if (found)
                    return found;
            }
            return null;
        }

        function page() {
            var p = createTemporaryObject(pageComponent, root);
            verify(p !== null, "the page did not load");
            // The settings write the whole keyboard preference; keep what they write here.
            p.setKeyboardPreference = function (key, value) { p.keyboardPrefs[key] = value; };
            return p;
        }

        function test_vibration_strength_index() {
            var p = page();
            p.pre = {};
            compare(p.preLevel(), 1, "unset is Firmer, as the keyboard has it");
            p.pre = { "vibrateLevel": 2 };
            compare(p.preLevel(), 1);
            p.pre = { "vibrateLevel": 3 };
            compare(p.preLevel(), 2);
            p.pre = { "vibrateLevel": 9 };
            compare(p.preLevel(), 2, "held to Strong");
            p.pre = { "vibrateLevel": "loud" };
            compare(p.preLevel(), 1, "not a number is Firmer");
        }

        function test_strength_shown_only_while_vibrating() {
            var p = page();
            p.phone = true;
            p.pre = { "vibrate": false };
            compare(findByText(p, "Vibration Strength"), null);
            p.pre = { "vibrate": true, "vibrateLevel": 2 };
            verify(findByText(p, "Vibration Strength") !== null, "no strength while vibrating");
        }

        // Unset, as the Pre Keyboard has them: Vibrate on Keys on at Firmer, small letters until Shift.
        function test_pre_defaults() {
            var p = createTemporaryObject(pageComponent, root);
            verify(p !== null, "the page did not load");
            if (!p.phone)
                skip("the stand-ins' profile is a tablet: no Pre Keyboard group");
            p._handleGetPreferences({ "keyboard": { "pre": {} } });
            verify(p.preFlag("vibrate", true), "vibration off when unset");
            verify(findByText(p, "Vibration Strength") !== null, "no strength when unset");
            compare(p.preLevel(), 1);
            var small = findByText(p, "Small Letters Until Shift");
            verify(small !== null, "no Small Letters Until Shift");
            var vibrate = findByText(p, "Vibrate on Keys");
            verify(vibrate !== null, "no Vibrate on Keys");
            compare(small.checked, true, "Small Letters Until Shift off when unset");
            compare(vibrate.checked, true, "Vibrate on Keys off when unset");
        }

        function test_size_on_a_phone() {
            var p = page();
            p.phone = true;
            verify(findByText(p, "Size") !== null, "no Size on a phone: the Pre Keyboard's height");
            compare(findByText(p, "Layout"), null);
            compare(findByText(p, "Height"), null);
        }

        function test_tablet_layouts_are_luneos_only() {
            var p = page();
            p.phone = false;
            verify(findByText(p, "Layout") !== null, "no Layout on a tablet");
            compare(JSON.stringify(p.layoutValues), JSON.stringify(["LuneOS", "Dvorak", "Thumb"]),
                    "the Pre look is the phone's only");
            compare(findByText(p, "Pre Keyboard"), null, "the Pre Keyboard's settings on a tablet");
        }

        function test_emoji_suggestions_switch() {
            var p = page();
            p.phone = true;
            p.pre = {};
            verify(findByText(p, "Emoji Suggestions") !== null, "no Emoji Suggestions switch");
        }

        // Checked against the "pre" object the switches write (the page's own, before it is saved).
        function test_number_row_switches() {
            var p = createTemporaryObject(pageComponent, root);
            verify(p !== null, "the page did not load");
            if (!p.phone)
                skip("the stand-ins' profile is a tablet: no Pre Keyboard group");
            p.pre = {};
            verify(findByText(p, "Number Row") !== null, "no Number Row switch");
            compare(findByText(p, "Hide Digits on Letters"), null, "Hide Digits shown with the number row off");
            p.setPreSetting("numberRow", true);
            compare(p.pre.numberRow, true);
            verify(findByText(p, "Hide Digits on Letters") !== null, "no Hide Digits with the number row on");
            p.setPreSetting("hideKeyDigits", true);
            compare(p.pre.hideKeyDigits, true);
            compare(p.pre.numberRow, true, "the number row kept");
            p.setPreSetting("numberRow", false);
            compare(findByText(p, "Hide Digits on Letters"), null, "Hide Digits shown with the number row off again");
        }

        /*
         * Sound on Keys, beside Vibrate on Keys as on Android: the keyboard's
         * keyPressFeedback (Sounds & Alerts' Keyboard Clicks), off when unset as
         * the keyboard reads it, following the preference when it changes.
         */
        function test_sound_on_keys_switch() {
            var p = createTemporaryObject(pageComponent, root);
            verify(p !== null, "the page did not load");
            if (!p.phone)
                skip("the stand-ins' profile is a tablet: no Pre Keyboard group");
            p._handleGetPreferences({ "keyboard": { "pre": {} } });
            var sw = findByText(p, "Sound on Keys");
            verify(sw !== null, "no Sound on Keys switch");
            compare(p.keyPressSoundFeedback, false, "unset is off, as the keyboard reads it");
            compare(sw.checked, false);
            p._handleGetPreferences({ "keyboard": { "keyPressFeedback": true, "pre": { "vibrate": true } } });
            compare(p.keyPressSoundFeedback, true);
            compare(sw.checked, true, "the switch did not follow the preference");
            compare(p.pre.vibrate, true, "the pre object kept");
            p._handleGetPreferences({ "keyboard": { "keyPressFeedback": false, "pre": {} } });
            compare(sw.checked, false);
        }

        function test_deleted_words_listed_and_put_back() {
            var p = page();
            p.phone = true;
            p.pre = { "style": "white", "removed": { "en": ["yest", "om"], "de": ["Dom"] } };
            var listed = p.preDeletedWords();
            compare(listed.length, 3);
            compare(listed[0].language, "de");
            compare(listed[0].word, "Dom");
            compare(listed[1].word, "om", "a language's words in order");
            compare(listed[2].word, "yest");
            verify(findByText(p, "Deleted Words") !== null, "no Deleted Words with words deleted");

            p.putBackPreWord("en", "yest");
            compare(JSON.stringify(p.pre.removed), JSON.stringify({ "en": ["om"], "de": ["Dom"] }));
            compare(p.pre.style, "white", "the rest of the pre object kept");
            p.putBackPreWord("de", "Dom");
            verify(!p.pre.removed.hasOwnProperty("de"), "an empty language is dropped");
            p.putBackPreWord("en", "om");
            compare(p.preDeletedWords().length, 0);
            compare(findByText(p, "Deleted Words"), null);
        }
    }
}
