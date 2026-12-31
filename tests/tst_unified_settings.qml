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

import "../src/qml/SettingsModel.js" as SettingsModel
import "../src/qml/SettingsIndex.js" as SettingsIndex

/*
 * The unified Settings app: SettingsMainWindow lists every category and opens
 * the one that is picked through GenericCategoryWindow's own loader, with the
 * header's Back key returning to the list. The separate per-category apps stay
 * the default; this checks the one-app variant's list and navigation without
 * a device.
 */
Item {
    id: root
    width: 480
    height: 800

    readonly property url windowUrl: Qt.resolvedUrl("../src/qml/SettingsMainWindow.qml")
    property var app: null

    TestCase {
        name: "UnifiedSettings"
        when: windowShown

        function makeWindow(includeDev) {
            var component = Qt.createComponent(root.windowUrl);
            if (component.status === Component.Error)
                fail(component.errorString());
            var window = component.createObject(null, { includeDev: includeDev === true,
                                                         applicationsDir: Qt.resolvedUrl("data/none/") });
            verify(window !== null, "the unified window was not made");
            return window;
        }

        function cleanup() {
            if (root.app) {
                root.app.destroy();
                root.app = null;
            }
            wait(20);
        }

        // The list names every shipped category, and only those: the model
        // is exactly SettingsModel's non-dev entries, in the same order.
        function test_drawer_lists_every_shipped_category() {
            app = makeWindow(false);
            var expected = SettingsModel.drawerCategories(false);
            compare(app._categoryModel.count, expected.length,
                    "the list has a row per shipped category");
            verify(expected.length > 0, "there are categories to show");
            for (var i = 0; i < expected.length; i++) {
                compare(app._categoryModel.get(i).categoryAppId, expected[i].appId,
                        "row " + i + " is " + expected[i].appId);
                compare(app._categoryModel.get(i).categorySection, expected[i].section,
                        expected[i].appId + " is in its section");
            }
            // The Testing page is left out of the shipped list.
            for (var j = 0; j < app._categoryModel.count; j++)
                verify(app._categoryModel.get(j).categoryAppId !== "org.webosports.app.settings.example",
                       "the Testing page is not in the shipped list");
        }

        // The pages of hardware that not every device has are apps of their
        // own, left out of the image where the hardware is missing. The list
        // and the search leave them out as well.
        function test_pages_that_are_not_installed_are_left_out() {
            app = makeWindow(false);
            app.applicationsDir = Qt.resolvedUrl("data/applications/");
            app._fillModel();
            verify(rowFor("org.webosports.app.settings.nfc", "") !== null, "NFC is installed there");
            verify(rowFor("org.webosports.app.settings.esim", "") === null, "eSIM is not");
            verify(rowFor("org.webosports.app.settings.cellbroadcast", "") === null, "nor Emergency Broadcast");
            verify(rowFor("org.webosports.app.settings.battery", "") !== null, "Battery is on every device");
            app.searchText = "sim";
            for (var i = 0; i < app._categoryModel.count; i++)
                verify(app._categoryModel.get(i).categoryAppId !== "org.webosports.app.settings.esim",
                       "the search does not offer eSIM");
        }

        // Buttons is in every image, and luneos-device-config hides it
        // ("visible": false) on a device with no keys to set up.
        function test_a_page_the_device_hid_is_left_out() {
            app = makeWindow(false);
            app.applicationsDir = Qt.resolvedUrl("data/applications/");
            app._fillModel();
            verify(rowFor("org.webosports.app.settings.buttons", "") === null, "Buttons is hidden there");
        }

        // Each appinfo.json is read once, not again for every letter typed.
        function test_appinfo_is_read_once() {
            app = makeWindow(false);
            app.applicationsDir = Qt.resolvedUrl("data/applications/");
            app._fillModel();
            app._appinfoCache["org.webosports.app.settings.esim"] = "{}";
            app.searchText = "esim";
            verify(rowFor("org.webosports.app.settings.esim", "") !== null,
                   "the search went by what was read before");
        }

        // Nothing to go by (the desktop harness): everything is listed.
        function test_everything_is_listed_when_settings_is_not_installed() {
            app = makeWindow(false);
            app.applicationsDir = Qt.resolvedUrl("data/no-such-directory/");
            app._fillModel();
            compare(app._categoryModel.count, SettingsModel.drawerCategories(false).length);
        }

        // The desktop harness (includeDev) adds the Testing page.
        function test_harness_adds_the_testing_page() {
            app = makeWindow(true);
            var found = false;
            for (var i = 0; i < app._categoryModel.count; i++)
                if (app._categoryModel.get(i).categoryAppId === "org.webosports.app.settings.example")
                    found = true;
            verify(found, "the harness lists the Testing page");
        }

        // It starts on the list: no page, the header reads "Settings", and the
        // full-screen list is shown. Going back is the gesture, so the header
        // shows no Back button here or anywhere.
        function test_starts_on_the_category_list() {
            app = makeWindow(false);
            verify(app.onCategoryList, "starts on the list");
            compare(app.categoryFile, "", "no page is loaded yet");
            compare(app.categoryTitle, "Settings", "the header reads Settings");
            compare(app._categoryHeader.showBack, false, "no Back button on the list");
            verify(app._categoryList.visible, "the category list shows on start");
        }

        // Picking a category shows that page through the shared map; still no
        // header Back button (the gesture goes back).
        function test_picking_a_category_opens_its_page() {
            app = makeWindow(false);
            app.appId = "org.webosports.app.settings.battery";
            compare(app.onCategoryList, false, "no longer on the list");
            compare(app.categoryFile, "General/BatteryPage.qml", "the Battery page is resolved");
            compare(app.categoryTitle, "Battery", "the header names the category");
            compare(app._categoryHeader.showBack, false, "no Back button on a page");
        }

        // Going back (the gesture, via showCategoryList) returns to the list
        // and shows it again.
        function test_back_returns_to_the_list() {
            app = makeWindow(false);
            app.appId = "org.webosports.app.settings.display";
            compare(app.onCategoryList, false, "on a page");
            verify(!app._categoryList.visible, "the list is hidden behind a page");
            app.showCategoryList();
            verify(app.onCategoryList, "back returns to the list");
            compare(app.categoryFile, "", "the page is cleared");
            verify(app._categoryList.visible, "the list shows again after going back");
        }

        // The index the search looks through is the real page labels, not an
        // invented list: a known setting is present under its category.
        function test_index_is_grounded_in_the_pages() {
            var labels = SettingsIndex.labelsFor("org.webosports.app.settings.deviceinfo");
            verify(labels.indexOf("Wi-Fi MAC Address") !== -1,
                   "Device Info indexes its Wi-Fi MAC Address row");
        }

        // A result row for the given appId with the given target ("" for a
        // whole category), or null.
        function rowFor(appId, target) {
            for (var i = 0; i < app._categoryModel.count; i++) {
                var r = app._categoryModel.get(i);
                if (r.categoryAppId === appId && r.target === target)
                    return r;
            }
            return null;
        }

        // A query lists the matching categories, and clearing it restores the
        // full catalogue. The category matches are whole-category rows (no
        // deep-link target).
        function test_search_lists_matching_categories() {
            app = makeWindow(false);
            var full = app._categoryModel.count;
            verify(full > 1, "there is more than one category to narrow from");

            app.searchText = "bluetooth";
            var cat = rowFor("org.webosports.app.settings.bluetooth", "");
            verify(cat !== null, "the Bluetooth category is a result");
            compare(cat.subtitle, cat.categorySection, "a category row shows its section");

            app.searchText = "";
            compare(app._categoryModel.count, full, "clearing the search restores the list");
        }

        // The point of the deep search: a setting inside a page is found, named
        // with the page it is on, and carries the label the page will jump to.
        function test_deep_search_finds_a_setting_inside_a_page() {
            app = makeWindow(false);
            app.searchText = "mac address";
            var hit = rowFor("org.webosports.app.settings.deviceinfo", "Wi-Fi MAC Address");
            verify(hit !== null, "the Wi-Fi MAC Address setting is a result");
            compare(hit.title, "Wi-Fi MAC Address", "the result is named for the setting");
            compare(hit.subtitle, "in Device Info", "it names the page it lives on");
        }

        // Category matches come before the individual-setting matches.
        function test_categories_rank_before_settings() {
            app = makeWindow(false);
            app.searchText = "wi-fi";
            var sawItem = false;
            for (var i = 0; i < app._categoryModel.count; i++) {
                var r = app._categoryModel.get(i);
                if (r.target === "")
                    verify(!sawItem, "no category row appears after a setting row");
                else
                    sawItem = true;
            }
            verify(sawItem, "there are setting-level matches for 'wi-fi'");
            verify(rowFor("org.webosports.app.settings.wifi", "") !== null,
                   "the Wi-Fi category is among them");
        }

        // Opening a setting result opens its page and hands that page the
        // setting to jump to; opening a whole category hands it nothing.
        function test_opening_a_setting_targets_it() {
            app = makeWindow(false);
            app.openResult("org.webosports.app.settings.deviceinfo", "Wi-Fi MAC Address");
            compare(app.appId, "org.webosports.app.settings.deviceinfo", "the page is opened");
            var page = app._categoryLoader.item;
            verify(page !== null, "the page loaded");
            tryCompare(page, "searchTarget", "Wi-Fi MAC Address",
                       2000, "the page is told which setting to jump to");
        }

        // Opening a whole category (no target) jumps to nothing.
        function test_opening_a_category_jumps_nowhere() {
            app = makeWindow(false);
            app.openResult("org.webosports.app.settings.display", "");
            var page = app._categoryLoader.item;
            verify(page !== null, "the page loaded");
            compare(page.searchTarget, "", "no setting is targeted");
        }

        // The search is case-insensitive, and a query that matches nothing
        // empties the list (the no-match notice takes over).
        function test_search_is_case_insensitive_and_can_empty() {
            app = makeWindow(false);
            app.searchText = "WI-FI";
            verify(rowFor("org.webosports.app.settings.wifi", "") !== null,
                   "'WI-FI' matches Wi-Fi regardless of case");

            app.searchText = "zzzznosuchsetting";
            compare(app._categoryModel.count, 0, "nothing matches");
        }

        // A section name matches every category in that section.
        function test_search_matches_a_section() {
            app = makeWindow(false);
            var rows = SettingsModel.drawerCategories(false);
            app.searchText = "connectivity";
            for (var i = 0; i < rows.length; i++)
                if (rows[i].section === "Connectivity")
                    verify(rowFor(rows[i].appId, "") !== null,
                           rows[i].appId + " is listed for its section");
        }

        // Returning to the list (the gesture, via showCategoryList) closes the
        // search and clears what was typed.
        function test_leaving_the_list_closes_the_search() {
            app = makeWindow(false);
            app.searching = true;
            app.searchText = "wifi";
            app.showCategoryList();
            compare(app.searching, false, "going back closes the search");
            compare(app.searchText, "", "going back clears the query");
            compare(app._categoryModel.count, SettingsModel.drawerCategories(false).length,
                    "the full list is back");
        }
    }
}
