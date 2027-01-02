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
import LuneOS.Bluetooth 0.2

import "../src/qml/Connectivity"

/*
 * The Bluetooth page against luneos-components' stand-ins (its
 * test/imports, LuneOS.Bluetooth's BluetoothManager among them; one with
 * "discovering" and searchAgain(), from luneos-components' bt-discovery-trust
 * change on). Run with tests/run-tests.sh.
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
        BluetoothPage { anchors.fill: parent }
    }

    TestCase {
        name: "BluetoothPage"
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

        function findByText(item, text) {
            if (item.text === text)
                return item;
            for (var i = 0; i < item.children.length; ++i) {
                var found = findByText(item.children[i], text);
                if (found)
                    return found;
            }
            return null;
        }

        // The page's columns place their rows when they are next polished,
        // not as soon as a row appears; let them, before clicking where a
        // row will be.
        function waitForLayout(item) {
            for (var it = item; it; it = it.parent) {
                if (isPolishScheduled(it))
                    waitForPolish(it);
            }
        }

        function init() {
            BluetoothManager.discoveringMode = false;
            BluetoothManager.btManager.usableAdapter.stopDiscovery();
        }

        function test_thePageSearchesWhileItIsUp() {
            var page = createTemporaryObject(pageComponent, root);
            verify(page !== null, "the page did not load");
            verify(BluetoothManager.discoveringMode);
            page.destroy();
            wait(0);
            verify(!BluetoothManager.discoveringMode, "the search outlived the page");
        }

        function test_itSaysWhenItIsSearching() {
            var page = createTemporaryObject(pageComponent, root);
            tryCompare(BluetoothManager, "bluetoothOperational", true, 2000);
            BluetoothManager.btManager.usableAdapter.startDiscovery();
            var label = findByText(page, "Searching for devices…");
            verify(label !== null && label.visible, "no \"Searching\" while searching");
            var button = findByText(page, "Search again");
            verify(button !== null);
            verify(!button.visible, "\"Search again\" while searching");
        }

        function test_searchAgainOnceItHasStopped() {
            var page = createTemporaryObject(pageComponent, root);
            tryCompare(BluetoothManager, "bluetoothOperational", true, 2000);
            BluetoothManager.btManager.usableAdapter.stopDiscovery();
            verify(findByText(page, "Searching for devices…") === null);
            var button = findByText(page, "Search again");
            verify(button !== null && button.visible, "no \"Search again\" once stopped");
            waitForLayout(button);
            mouseClick(button);
            verify(BluetoothManager.discovering, "\"Search again\" did not search");
        }

        // "No devices found." goes by the list on screen. BluezQt's
        // DevicesModel, the one on the device, has no count, so going by the
        // model said it under a list of devices. Here the list is given its
        // own model, and the page's (the stand-in, which has a count) is
        // emptied, so only the list's count is right.
        function test_noDevicesFoundOnlyWhenTheListIsEmpty() {
            var page = createTemporaryObject(pageComponent, root);
            tryCompare(BluetoothManager, "bluetoothOperational", true, 2000);
            BluetoothManager.btManager.usableAdapter.stopDiscovery();
            var list = findByObjectName(page, "deviceList");
            verify(list !== null);
            var pageModel = list.model;
            var shown = createTemporaryQmlObject("import QtQuick; ListModel { ListElement { Address: \"11-22-33-44-55-66\"; Name: \"Headset\"; Paired: true; Connected: false } }", root);
            list.model = shown;
            pageModel.clear();
            // ListView passes a new count on once the event loop has run
            tryCompare(list, "count", 1);
            wait(50);
            compare(pageModel.count, 0);
            verify(findByText(page, "No devices found.") === null, "\"No devices found.\" under a device");
            shown.clear();
            tryVerify(function () {
                var label = findByText(page, "No devices found.");
                return label !== null && label.visible;
            }, 2000, "no \"No devices found.\" with no devices");
        }

        // A separator between devices and none under the last one, going by
        // the list too (BluezQt's DevicesModel has no count, and going by it
        // left the devices with no separators at all).
        function test_separatorsBetweenDevicesOnly() {
            var page = createTemporaryObject(pageComponent, root);
            tryCompare(BluetoothManager, "bluetoothOperational", true, 2000);
            var list = findByObjectName(page, "deviceList");
            var pageModel = list.model;
            var shown = createTemporaryQmlObject("import QtQuick; ListModel {" +
                "ListElement { Address: \"11-22-33-44-55-01\"; Name: \"One\"; Paired: true; Connected: false }" +
                "ListElement { Address: \"11-22-33-44-55-02\"; Name: \"Two\"; Paired: false; Connected: false }" +
                "ListElement { Address: \"11-22-33-44-55-03\"; Name: \"Three\"; Paired: true; Connected: true } }", root);
            list.model = shown;
            pageModel.clear();
            tryCompare(list, "count", 3);
            wait(50);
            for (var i = 0; i < 3; ++i) {
                var separator = findByObjectName(list.itemAtIndex(i), "deviceSeparator");
                verify(separator !== null);
                compare(separator.visible, i < 2,
                        i < 2 ? "no separator under device " + i : "a separator under the last device");
            }
            // One fewer: the new last one loses its separator
            shown.remove(2);
            tryCompare(list, "count", 2);
            wait(50);
            verify(findByObjectName(list.itemAtIndex(0), "deviceSeparator").visible);
            verify(!findByObjectName(list.itemAtIndex(1), "deviceSeparator").visible,
                   "a separator under the new last device");
        }

        function names(model) {
            var out = [];
            for (var i = 0; i < model.count; ++i)
                out.push(model.get(i).Name);
            return out;
        }

        // The stand-in lists its devices as found: no name, "Fake", "Fake
        // Paired", "Fake Connected", "Fake Paired Connected". The page
        // shows the connected first, then the paired, the named, and the
        // one with only an address last.
        function test_theDevicesAreInOrder() {
            var page = createTemporaryObject(pageComponent, root);
            var list = findByObjectName(page, "deviceList");
            tryCompare(list, "count", 5);
            tryVerify(function () { return list.model.get(0).Name === "Fake Connected"; }, 2000,
                      "the list is as the model gave it");
            compare(names(list.model), ["Fake Connected", "Fake Paired Connected", "Fake Paired", "Fake", ""]);
        }

        // One found later goes to its place, and to another once it has a
        // name or is connected.
        function test_aDeviceMovesToItsPlace() {
            var page = createTemporaryObject(pageComponent, root);
            var list = findByObjectName(page, "deviceList");
            tryCompare(list, "count", 5);
            tryVerify(function () { return list.model.get(0).Name === "Fake Connected"; }, 2000);
            list.model.append({ "Address": "02-00-00-AA-BB-01", "Name": "02-00-00-AA-BB-01", "Paired": false, "Connected": false });
            list.model.append({ "Address": "02-00-00-AA-BB-02", "Name": "Earbuds", "Paired": false, "Connected": false });
            tryVerify(function () { return list.model.get(3).Name === "Earbuds"; }, 2000, "a named device stays last");
            compare(names(list.model), ["Fake Connected", "Fake Paired Connected", "Fake Paired", "Earbuds", "Fake",
                                        "02-00-00-AA-BB-01", ""]);
            list.model.setProperty(5, "Name", "Watch");
            tryVerify(function () { return list.model.get(5).Name === "Watch"; }, 2000);
            compare(names(list.model)[6], "");
            list.model.setProperty(5, "Connected", true);
            tryVerify(function () { return list.model.get(2).Name === "Watch"; }, 2000,
                      "a device that connected stays among the found ones");
        }

        // No row moves under a finger: the order waits for it to lift.
        function test_theOrderWaitsForTheFinger() {
            var page = createTemporaryObject(pageComponent, root);
            var list = findByObjectName(page, "deviceList");
            tryCompare(list, "count", 5);
            tryVerify(function () { return list.model.get(0).Name === "Fake Connected"; }, 2000);
            var row = list.itemAtIndex(3);
            waitForLayout(row);
            mousePress(row, row.width / 2, row.height / 2);
            verify(page.rowHeld);
            list.model.setProperty(0, "Connected", false);
            wait(100);
            compare(list.model.get(0).Name, "Fake Connected", "a row moved under the finger");
            // a device that is neither paired nor connected: the release
            // only tries to connect it
            mouseRelease(row, row.width / 2, row.height / 2);
            tryVerify(function () { return list.model.get(0).Name === "Fake Paired Connected"; }, 2000,
                      "the order was not taken up once the finger lifted");
            compare(names(list.model), ["Fake Paired Connected", "Fake Paired", "Fake", "Fake Connected", ""]);
        }

        // The devices with only an address are folded into one row, which
        // unfolds them.
        function test_devicesWithoutANameAreFolded() {
            var page = createTemporaryObject(pageComponent, root);
            var list = findByObjectName(page, "deviceList");
            tryCompare(list, "count", 5);
            tryCompare(page, "unnamedCount", 1);
            for (var i = 0; i < 40; ++i)
                list.model.append({ "Address": "02-00-00-AA-CC-" + (10 + i), "Name": "02-00-00-AA-CC-" + (10 + i),
                                    "Paired": false, "Connected": false });
            tryCompare(page, "unnamedCount", 41);
            tryVerify(function () { return list.itemAtIndex(4) !== null && list.itemAtIndex(4).leadsUnnamed; }, 2000);
            var rowHeight = list.itemAtIndex(0).height;
            // four devices and the row for the others
            tryCompare(list, "contentHeight", 5 * rowHeight);
            var label = findByObjectName(list.itemAtIndex(4), "unnamedDevicesLabel");
            compare(label.text, "Show 41 devices without a name");
            verify(!findByObjectName(list.itemAtIndex(4), "deviceContent").visible, "a device without a name shows");
            verify(findByObjectName(list.itemAtIndex(3), "deviceSeparator").visible,
                   "no separator between the last device and the row for the others");

            waitForLayout(label);
            mouseClick(label);
            verify(page.showUnnamed, "a tap did not unfold them");
            compare(label.text, "Hide 41 devices without a name");
            tryCompare(list, "contentHeight", 46 * rowHeight);
            verify(findByObjectName(list.itemAtIndex(4), "deviceContent").visible);

            // a tap on the first of them is not one on the row above it
            var first = list.itemAtIndex(4);
            mouseClick(first, first.width / 2, first.height - rowHeight / 2);
            verify(page.showUnnamed, "a tap on a device folded them again");
            mouseClick(label);
            verify(!page.showUnnamed);
            tryCompare(list, "contentHeight", 5 * rowHeight);
        }

        function test_noRowWhenEveryDeviceHasAName() {
            var page = createTemporaryObject(pageComponent, root);
            var list = findByObjectName(page, "deviceList");
            tryCompare(page, "unnamedCount", 1);
            list.model.setProperty(4, "Name", "Named now");
            tryCompare(page, "unnamedCount", 0);
            for (var i = 0; i < 5; ++i)
                verify(!list.itemAtIndex(i).leadsUnnamed);
            tryCompare(list, "contentHeight", 5 * list.itemAtIndex(0).height);
        }
    }
}
