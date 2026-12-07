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

/*
 * The unified Settings app: SettingsMainWindow lists every category and opens
 * the one that is picked through GenericCategoryWindow's own loader, with the
 * header's Back key returning to the list. The separate per-category apps stay
 * the default; this checks the one-app variant's drawer and navigation without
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
            var window = component.createObject(null, { includeDev: includeDev === true });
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

        // The drawer lists every shipped category, and only those: the model
        // is exactly SettingsModel's non-dev entries, in the same order.
        function test_drawer_lists_every_shipped_category() {
            app = makeWindow(false);
            var expected = SettingsModel.drawerCategories(false);
            compare(app._categoryModel.count, expected.length,
                    "the drawer has a row per shipped category");
            verify(expected.length > 0, "there are categories to show");
            for (var i = 0; i < expected.length; i++) {
                compare(app._categoryModel.get(i).categoryAppId, expected[i].appId,
                        "row " + i + " is " + expected[i].appId);
                compare(app._categoryModel.get(i).categorySection, expected[i].section,
                        expected[i].appId + " is in its section");
            }
            // The Testing page is left out of the shipped drawer.
            for (var j = 0; j < app._categoryModel.count; j++)
                verify(app._categoryModel.get(j).categoryAppId !== "org.webosports.app.settings.example",
                       "the Testing page is not in the shipped drawer");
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
        // drawer is open.
        function test_starts_on_the_category_list() {
            app = makeWindow(false);
            verify(app.onCategoryList, "starts on the list");
            compare(app.categoryFile, "", "no page is loaded yet");
            compare(app.categoryTitle, "Settings", "the header reads Settings");
            compare(app._categoryHeader.showBack, false, "no Back key on the list");
            tryVerify(function() { return app._categoryDrawer.opened; }, 2000,
                      "the category drawer opens on start");
        }

        // Picking a category shows that page through the shared map, and the
        // header offers Back.
        function test_picking_a_category_opens_its_page() {
            app = makeWindow(false);
            app.appId = "org.webosports.app.settings.battery";
            compare(app.onCategoryList, false, "no longer on the list");
            compare(app.categoryFile, "General/BatteryPage.qml", "the Battery page is resolved");
            compare(app.categoryTitle, "Battery", "the header names the category");
            compare(app._categoryHeader.showBack, true, "Back is offered on a page");
        }

        // The header's Back key returns to the list and reopens the drawer.
        function test_back_returns_to_the_list() {
            app = makeWindow(false);
            app.appId = "org.webosports.app.settings.display";
            compare(app.onCategoryList, false, "on a page");
            app._categoryHeader.backClicked();
            verify(app.onCategoryList, "Back returns to the list");
            compare(app.categoryFile, "", "the page is cleared");
            compare(app._categoryHeader.showBack, false, "no Back key back on the list");
            tryVerify(function() { return app._categoryDrawer.opened; }, 2000,
                      "the drawer reopens after Back");
        }
    }
}
