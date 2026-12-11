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

// Theme specific properties
import QtQuick.Controls.LuneOS 2.0
// Units & font sizes
import LunaNext.Common 0.1

import "../Common"
import LuneOS.Forms 1.0
import LuneOS.System 1.0

/*
 * Circle Search.
 *
 * The one setting Circle Search needs a home for: which language its Translate
 * action turns circled text into. It is held as the systemservice preference
 * "circleSearchTranslateLang" - the very key the card shell's Circle Search
 * overlay reads on open and writes from its own in-sheet picker, so this panel
 * and that picker are two editors of one value. When the preference is unset
 * the overlay falls back to the device language, which is why this page shows
 * the device language as the starting point until the user picks.
 *
 * Source auto-detection is the backend's job (Google / LibreTranslate), so the
 * only choice here is the target.
 */
BasePage {
    id: pageRoot

    // Offered targets: codes and their display names, kept in step with the
    // overlay's own list. The backend accepts any code, so this can grow.
    readonly property var langValues: ["en", "es", "fr", "de", "it", "pt", "nl",
        "ru", "pl", "tr", "sv", "da", "no", "fi", "el", "cs", "uk", "ar", "hi",
        "id", "th", "vi", "zh", "ja", "ko"]
    readonly property var langLabels: ["English", "Spanish", "French", "German",
        "Italian", "Portuguese", "Dutch", "Russian", "Polish", "Turkish",
        "Swedish", "Danish", "Norwegian", "Finnish", "Greek", "Czech",
        "Ukrainian", "Arabic", "Hindi", "Indonesian", "Thai", "Vietnamese",
        "Chinese", "Japanese", "Korean"]

    // Current target code. Loaded from the preference, falling back to the
    // device language; nothing is written until the user picks, so a default
    // taken from the device never overwrites a real choice.
    property string targetLang: "en"

    // Whether the card shell acts on the Circle Search gesture at all. Held as
    // the "enableCircleSearch" tweak (owner luna-next-cardshell) the shell reads
    // on open; off by default, so a long press does nothing until it is turned
    // on here. This panel and the shell are two editors of the one tweak.
    property bool enableCircleSearch: false
    readonly property string tweakOwner: "luna-next-cardshell"

    Component.onCompleted: retrieveProperties();

    function _indexOf(values, value, fallback) {
        var at = values.indexOf(value);
        return at >= 0 ? at : fallback;
    }

    SettingsPageContent {
        GroupBox {
            width: parent.width
            title: "Circle Search"

            LabelAndSwitch {
                id: enableSwitch
                width: parent.width
                label: "Enable Circle Search"

                checked: pageRoot.enableCircleSearch
                Connections {
                    target: pageRoot
                    function onEnableCircleSearchChanged() {
                        enableSwitch.checked = pageRoot.enableCircleSearch;
                    }
                }
                onToggled: pageRoot.setTweak("enableCircleSearch", checked)
            }
        }

        GroupBox {
            width: parent.width
            title: "Translation"
            enabled: pageRoot.enableCircleSearch

            LabelAndSelector {
                id: langSelector
                width: parent.width
                label: "Language"
                model: pageRoot.langLabels

                currentIndex: pageRoot._indexOf(pageRoot.langValues,
                                                pageRoot.targetLang, 0)
                Connections {
                    target: pageRoot
                    function onTargetLangChanged() {
                        langSelector.currentIndex =
                            pageRoot._indexOf(pageRoot.langValues,
                                              pageRoot.targetLang, 0);
                    }
                }
                onActivated: (index) => pageRoot.setTarget(pageRoot.langValues[index])
            }
        }

        ExplanationText {
            text: "Circle Search translates the text you circle into this " +
                  "language. It starts from your device language and can be " +
                  "changed here or from the Translate panel when you circle " +
                  "something. The language of the circled text is detected " +
                  "automatically."
        }
    }

    /*
     * Bindings with LuneOS settings
     */
    function retrieveProperties() {
        luna.call("luna://com.webos.service.systemservice/getPreferences",
                  JSON.stringify({ "keys": ["circleSearchTranslateLang", "locale"] }),
                  _handleGetPreferences, _handleGetError);
        retrieveTweaks();
    }

    // The enable flag is a card-shell tweak, so it lives in the tweaks prefs
    // store under the shell's owner - not in systemservice like the language.
    function retrieveTweaks() {
        luna.call("luna://org.webosports.service.tweaks.prefs/get",
                  JSON.stringify({ "owner": pageRoot.tweakOwner,
                                   "keys": ["enableCircleSearch"] }),
                  _handleGetTweaks, _handleGetError);
    }

    function _asBool(v, dflt) {
        if (typeof v === "boolean") return v;
        if (typeof v === "string") return v === "true";
        if (typeof v === "number") return v !== 0;
        return dflt;
    }

    function _handleGetTweaks(message) {
        if (!message || !message.payload)
            return;
        try {
            var r = JSON.parse(message.payload);
            pageRoot.enableCircleSearch = pageRoot._asBool(r.enableCircleSearch,
                                                           pageRoot.enableCircleSearch);
        } catch (e) {
            console.warn("CircleSearchPage: bad tweaks get payload: " + e);
        }
    }

    function _handleGetPreferences(message) {
        if (!message || !message.payload)
            return;
        try {
            var r = JSON.parse(message.payload);
            if (r.circleSearchTranslateLang)
                pageRoot.targetLang = String(r.circleSearchTranslateLang).toLowerCase();
            else if (r.locale && r.locale.languageCode)
                pageRoot.targetLang = String(r.locale.languageCode).toLowerCase();
        } catch (e) {
            console.warn("CircleSearchPage: bad getPreferences payload: " + e);
        }
    }

    function setTarget(code) {
        // Held locally as well as written: getPreferences here is a one-shot
        // read, not a subscription, so nothing else would move the row.
        pageRoot.targetLang = code;

        var params = { "circleSearchTranslateLang": code };
        luna.call("luna://com.webos.service.systemservice/setPreferences",
                  JSON.stringify(params),
                  _handleSetSuccess, _handleSetError);
    }

    function setTweak(key, value) {
        // Held locally as well as sent: /set has no subscription to report the
        // change back, so nothing else would move the switch.
        pageRoot[key] = value;

        var params = { "owner": pageRoot.tweakOwner };
        params[key] = value;
        luna.call("luna://org.webosports.service.tweaks.prefs/set",
                  JSON.stringify(params),
                  _handleSetSuccess, _handleSetError);
    }
}
