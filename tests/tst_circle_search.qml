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
import "../src/qml/SettingsIndex.js" as SettingsIndex
import "../src/qml/General"

/*
 * Settings > Circle Search against a circle search service that lists the
 * engines it is given, and a systemservice that keeps what it is told. Run
 * with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings.circlesearch"
    property Component actionHeaderComponent

    // As the service's getStatus lists them, its default first; two of each
    // are enough here.
    readonly property var textEngines: [
        { "id": "duckduckgo", "name": "DuckDuckGo", "url": "https://duckduckgo.com/?q=#{searchTerms}" },
        { "id": "google", "name": "Google", "url": "https://www.google.com/search?q=#{searchTerms}" }
    ]
    readonly property var imageEngines: [
        { "id": "google", "name": "Google Lens", "takesTerms": true },
        { "id": "saucenao", "name": "SauceNAO", "takesTerms": false }
    ]

    Component {
        id: serviceComponent
        LunaService {
            // The reply of getStatus; null is a device without the service.
            property var status: ({ "returnValue": true })
            property var preferences: ({})
            property bool enabled: true
            // Every setPreferences and tweaks set, in order.
            property var sets: []

            function call(uri, args, ok, err) {
                if (uri === "luna://com.webos.service.circlesearch/getStatus") {
                    if (status === null) {
                        err("Service does not exist");
                        return;
                    }
                    ok({ "payload": JSON.stringify(status) });
                } else if (uri === "luna://com.webos.service.systemservice/getPreferences") {
                    // As systemservice does: only the keys that are set.
                    var reply = { "subscribed": false, "returnValue": true };
                    var keys = JSON.parse(args).keys;
                    for (var i = 0; i < keys.length; i++) {
                        if (preferences[keys[i]] !== undefined)
                            reply[keys[i]] = preferences[keys[i]];
                    }
                    ok({ "payload": JSON.stringify(reply) });
                } else if (uri === "luna://com.webos.service.systemservice/setPreferences") {
                    sets.push(JSON.parse(args));
                    ok({ "payload": JSON.stringify({ "returnValue": true }) });
                } else if (uri === "luna://org.webosports.service.tweaks.prefs/get") {
                    ok({ "payload": JSON.stringify({ "returnValue": true,
                                                     "enableCircleSearch": enabled }) });
                } else if (uri === "luna://org.webosports.service.tweaks.prefs/set") {
                    sets.push(JSON.parse(args));
                    ok({ "payload": JSON.stringify({ "returnValue": true }) });
                }
            }
        }
    }

    Component {
        id: pageComponent
        CircleSearchPage { anchors.fill: parent }
    }

    // The first item under item for which test(item) holds.
    function find(item, test) {
        for (var i = 0; i < item.children.length; i++) {
            var child = item.children[i];
            if (test(child))
                return child;
            var below = find(child, test);
            if (below)
                return below;
        }
        return null;
    }

    TestCase {
        name: "CircleSearchPage"
        when: windowShown

        property var service: null

        function makePage(status, preferences, enabled) {
            service = createTemporaryObject(serviceComponent, root, {
                "status": status === undefined ? { "returnValue": true,
                                                   "imageSearchEngines": root.imageEngines,
                                                   "textSearchEngines": root.textEngines }
                                               : status,
                "preferences": preferences || {},
                "enabled": enabled !== false
            });
            var page = createTemporaryObject(pageComponent, root, { "luna": service });
            verify(page !== null, "the page did not load");
            return page;
        }

        // The row of one kind of engine, by its label.
        function row(page, label) {
            var found = root.find(page, function (item) {
                return item.hasOwnProperty("engines") && item.label === label;
            });
            verify(found !== null, "no row called " + label);
            return found;
        }

        function group(page) {
            var found = root.find(page, function (item) {
                return item.hasOwnProperty("title") && item.title === "Search with";
            });
            verify(found !== null, "no Search with group");
            return found;
        }

        function explanation(page) {
            var found = root.find(page, function (item) {
                return typeof item.text === "string" && item.text.indexOf("search engine") >= 0;
            });
            verify(found !== null, "no explanation");
            return found;
        }

        // What an application of this repository asks the bus for.
        function permissions(file) {
            var request = new XMLHttpRequest();
            request.open("GET", Qt.resolvedUrl("../data/" + file), false);
            request.send();
            verify(request.responseText !== "", file + " could not be read");
            return JSON.parse(request.responseText).requiredPermissions;
        }

        // getStatus is in the service's circlesearch.query group. The bus
        // refuses the call to an application that has not asked for the group,
        // and then there are no engines to show. Both applications that show
        // the page ask for it: its own, and the unified Settings.
        function test_thePageMayAskTheServiceForItsEngines() {
            verify(permissions("appinfo.circlesearch.json").indexOf("circlesearch.query") >= 0,
                   "the Circle Search settings do not ask for circlesearch.query");
            verify(permissions("appinfo.json").indexOf("circlesearch.query") >= 0,
                   "the unified Settings do not ask for circlesearch.query");
        }

        // Both lists are the service's, in its order, by name.
        function test_theServicesEnginesAreOffered() {
            var page = makePage();
            verify(group(page).visible);
            verify(explanation(page).visible);
            var text = row(page, "Text");
            var images = row(page, "Images");
            verify(text.visible);
            verify(images.visible);
            compare(text.model, ["DuckDuckGo", "Google"]);
            compare(text.values, ["duckduckgo", "google"]);
            compare(images.model, ["Google Lens", "SauceNAO"]);
            compare(images.values, ["google", "saucenao"]);
        }

        // Nothing picked yet: the service's default, its first, is shown, and
        // showing it writes nothing.
        function test_nothingPickedShowsTheDefault() {
            var page = makePage();
            compare(row(page, "Text").currentIndex, 0);
            compare(row(page, "Images").currentIndex, 0);
            compare(service.sets.length, 0);
        }

        function test_whatWasPickedIsShown() {
            var page = makePage(undefined, { "circleSearchTextEngine": "google",
                                             "circleSearchImageEngine": "saucenao" });
            compare(row(page, "Text").currentIndex, 1);
            compare(row(page, "Images").currentIndex, 1);
            compare(service.sets.length, 0);
        }

        // Each row writes its own preference, and stays on what was chosen.
        function test_choosingWritesThePreference() {
            var page = makePage();
            var text = row(page, "Text");
            var images = row(page, "Images");

            text.chosen("google");
            compare(service.sets.length, 1);
            compare(service.sets[0], { "circleSearchTextEngine": "google" });
            compare(text.currentIndex, 1);
            compare(images.currentIndex, 0);

            images.chosen("saucenao");
            compare(service.sets.length, 2);
            compare(service.sets[1], { "circleSearchImageEngine": "saucenao" });
            compare(images.currentIndex, 1);
            compare(text.currentIndex, 1);
        }

        // An engine picked once that the service no longer has: its default is
        // shown, and the preference is left alone until the user picks.
        function test_anEngineTheServiceDroppedFallsBackToTheDefault() {
            var page = makePage(undefined, { "circleSearchImageEngine": "tineye" });
            compare(row(page, "Images").currentIndex, 0);
            compare(service.sets.length, 0);
        }

        // A service from before it had engines: no group, no explanation.
        function test_anOlderServiceShowsNoEngines() {
            var page = makePage({ "returnValue": true, "languages": "eng", "ocrAvailable": true });
            verify(!group(page).visible);
            verify(!explanation(page).visible);
        }

        function test_noServiceShowsNoEngines() {
            var page = makePage(null);
            verify(!group(page).visible);
            verify(!explanation(page).visible);
            compare(page.textEngines.length, 0);
            compare(page.imageEngines.length, 0);
        }

        // Only one kind of engine: its row alone. What is said about sending
        // what was selected holds for text as well, so it is still shown.
        function test_aKindWithNoEnginesHasNoRow() {
            var page = makePage({ "returnValue": true, "textSearchEngines": root.textEngines });
            verify(group(page).visible);
            verify(row(page, "Text").visible);
            verify(!row(page, "Images").visible);
            verify(explanation(page).visible);
        }

        // SauceNAO is explained only when the service has it.
        function test_sauceNaoIsExplainedOnlyWhenOffered() {
            var page = makePage();
            verify(explanation(page).text.indexOf("SauceNAO") >= 0);

            page = makePage({ "returnValue": true,
                              "imageSearchEngines": [root.imageEngines[0]],
                              "textSearchEngines": root.textEngines });
            verify(explanation(page).visible);
            compare(explanation(page).text.indexOf("SauceNAO"), -1);
        }

        // The unified Settings' search finds a setting by its label and the
        // page scrolls to it by that label, so the index has to list what is
        // on the page now: tools/gen-settings-index.py was run.
        function test_theSearchIndexListsWhatIsOnThePage() {
            var labels = SettingsIndex.labelsFor(root.appId);
            compare(labels, ["Circle Search", "Enable Circle Search",
                             "Search with", "Text", "Images"]);
            var page = makePage();
            for (var i = 0; i < labels.length; i++) {
                var label = labels[i];
                verify(root.find(page, function (item) {
                    return (item.hasOwnProperty("label") && item.label === label)
                        || (item.hasOwnProperty("title") && item.title === label);
                }) !== null, "the index lists " + label + ", which is not on the page");
            }
        }

        // With Circle Search off the engines are still shown, but not to be changed.
        function test_theEnginesAreDisabledWithCircleSearchOff() {
            var page = makePage(undefined, {}, false);
            verify(group(page).visible);
            verify(!group(page).enabled);
            page.setTweak("enableCircleSearch", true);
            verify(group(page).enabled);
        }

        // The language is picked in the overlay now; the page does not ask for it.
        function test_theTranslationLanguageIsNotOnThePage() {
            var page = makePage();
            compare(root.find(page, function (item) {
                return item.hasOwnProperty("label") && item.label === "Language";
            }), null);
        }
    }
}
