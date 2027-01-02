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
 * Whether it is on, and which engines it searches with, for text and for
 * pictures. The language it translates to is picked where it translates, in
 * the card shell's overlay.
 *
 * The engines are held as the systemservice preferences "circleSearchTextEngine"
 * and "circleSearchImageEngine", which the overlay reads on open. The lists of
 * them are the service's own, so without the service, or with an older one,
 * there are none and the group is not shown.
 */
BasePage {
    id: pageRoot

    // The service's search engines, { id, name }, its default first, and the
    // one picked: empty is that default.
    property var textEngines: []
    property string textEngine: ""
    property var imageEngines: []
    property string imageEngine: ""

    // Whether the card shell acts on the Circle Search gesture at all. Held as
    // the "enableCircleSearch" tweak (owner luna-next-cardshell) the shell reads
    // on open; off by default, so a long press does nothing until it is turned
    // on here. This panel and the shell are two editors of the one tweak.
    property bool enableCircleSearch: false
    readonly property string tweakOwner: "luna-next-cardshell"

    Component.onCompleted: retrieveProperties();

    component EngineSelector: LabelAndSelector {
        property var engines: []
        property string engine: ""
        visible: engines.length > 0
        width: parent.width
        model: engines.map(function (e) { return e.name; })
        values: engines.map(function (e) { return e.id; })
        value: values.indexOf(engine) >= 0 ? engine : values[0]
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

        ExplanationText {
            text: "Hold the gesture area at the bottom of the screen to " +
                  "search what is on it. On a device with extra buttons, one " +
                  "of them can do it too: choose it in Buttons."
        }

        GroupBox {
            width: parent.width
            title: "Search with"
            visible: pageRoot.textEngines.length > 0 || pageRoot.imageEngines.length > 0
            enabled: pageRoot.enableCircleSearch

            Column {
                width: parent.width

                EngineSelector {
                    label: "Text"
                    engines: pageRoot.textEngines
                    engine: pageRoot.textEngine
                    onChosen: (id) => pageRoot.setTextEngine(id)
                }
                EngineSelector {
                    label: "Images"
                    engines: pageRoot.imageEngines
                    engine: pageRoot.imageEngine
                    onChosen: (id) => pageRoot.setImageEngine(id)
                }
            }
        }

        // About every engine, so shown with either kind. Translation goes to
        // Google unless the service was given another translator. What
        // SauceNAO is for is said here and not in its name, and only when the
        // service has it.
        ExplanationText {
            visible: pageRoot.textEngines.length > 0 || pageRoot.imageEngines.length > 0
            text: "What you select is only sent to a search engine when you " +
                  "search for it, and to the translation service, Google " +
                  "unless another was set up, when you pick a language to " +
                  "translate it to." +
                  (pageRoot.hasImageEngine("saucenao")
                   ? " SauceNAO looks for artwork and anime only." : "")
        }
    }

    /*
     * Bindings with LuneOS settings
     */
    function retrieveProperties() {
        luna.call("luna://com.webos.service.systemservice/getPreferences",
                  JSON.stringify({ "keys": ["circleSearchImageEngine",
                                            "circleSearchTextEngine"] }),
                  _handleGetPreferences, _handleGetError);
        luna.call("luna://com.webos.service.circlesearch/getStatus", "{}",
                  _handleGetStatus, _handleGetError);
        retrieveTweaks();
    }

    function hasImageEngine(id) {
        return pageRoot.imageEngines.some(function (e) { return e.id === id; });
    }

    function _handleGetStatus(message) {
        if (!message || !message.payload)
            return;
        try {
            var r = JSON.parse(message.payload);
            pageRoot.imageEngines = r.imageSearchEngines || [];
            pageRoot.textEngines = r.textSearchEngines || [];
        } catch (e) {
            console.warn("CircleSearchPage: bad getStatus payload: " + e);
        }
    }

    // The enable flag is a card-shell tweak, so it lives in the tweaks prefs
    // store under the shell's owner - not in systemservice like the engines.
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
            pageRoot.imageEngine = String(r.circleSearchImageEngine || "");
            pageRoot.textEngine = String(r.circleSearchTextEngine || "");
        } catch (e) {
            console.warn("CircleSearchPage: bad getPreferences payload: " + e);
        }
    }

    function setTextEngine(id) {
        pageRoot.textEngine = id;
        _setPreference({ "circleSearchTextEngine": id });
    }

    function setImageEngine(id) {
        pageRoot.imageEngine = id;
        _setPreference({ "circleSearchImageEngine": id });
    }

    function _setPreference(preference) {
        luna.call("luna://com.webos.service.systemservice/setPreferences",
                  JSON.stringify(preference),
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
