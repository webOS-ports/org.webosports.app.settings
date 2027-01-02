/*
 * (c) 2027 Herman van Hazendonk <github.com@herrie.org>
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

import "../src/qml/Connectivity/BluetoothOrder.js" as BluetoothOrder

/*
 * The Bluetooth list's order: connected, paired, found with a name, found
 * with only an address, each by signal strength in bands and then by name.
 * Run with tests/run-tests.sh.
 */
TestCase {
    name: "BluetoothOrder"

    function dev(name, address, fields) {
        var d = { "Name": name, "Address": address, "Paired": false, "Connected": false, "Rssi": -70 };
        for (var k in fields)
            d[k] = fields[k];
        return d;
    }

    function shown(devices, bands) {
        return BluetoothOrder.order(devices, bands).map(function (i) {
            return devices[i].Name || devices[i].Address;
        });
    }

    function test_addressOnly_data() {
        return [
            { tag: "no name", name: "", only: true },
            { tag: "undefined", name: undefined, only: true },
            { tag: "blank", name: "  ", only: true },
            { tag: "dashes", name: "02-00-00-AA-BB-01", only: true },
            { tag: "colons", name: "02:00:00:AA:BB:01", only: true },
            { tag: "lower case", name: "02-00-00-aa-bb-01", only: true },
            { tag: "no separators", name: "020000aabb01", only: true },
            { tag: "dots", name: "02.00.00.AA.BB.01", only: true },
            { tag: "eleven digits", name: "02-00-00-AA-BB-1", only: false },
            { tag: "a name", name: "Kitchen speaker", only: false },
            { tag: "a name of hex digits", name: "Cafe", only: false },
            { tag: "a name ending in the address", name: "Tag 02:00:00:AA:BB:01", only: false },
            { tag: "twelve hex letters and more", name: "deadbeefcafe1", only: false },
        ];
    }

    function test_addressOnly(data) {
        compare(BluetoothOrder.addressOnly(data.name), data.only);
    }

    function test_group_data() {
        var a = "02:00:00:AA:BB:01";
        return [
            { tag: "connected", device: dev("Headset", a, { Connected: true, Paired: true }), group: 0 },
            { tag: "connected, not paired", device: dev("Headset", a, { Connected: true }), group: 0 },
            { tag: "connected, no name", device: dev("", a, { Connected: true }), group: 0 },
            { tag: "paired", device: dev("Headset", a, { Paired: true }), group: 1 },
            { tag: "paired, no name", device: dev("02-00-00-AA-BB-01", a, { Paired: true }), group: 1 },
            { tag: "found, named", device: dev("Headset", a), group: 2 },
            { tag: "found, address only", device: dev("02-00-00-AA-BB-01", a), group: 3 },
            { tag: "found, no name", device: dev("", a), group: 3 },
            { tag: "nothing", device: null, group: 3 },
        ];
    }

    function test_group(data) {
        compare(BluetoothOrder.group(data.device), data.group);
    }

    function test_band_data() {
        return [
            { tag: "near", rssi: -40, band: 0 },
            { tag: "near edge", rssi: -65, band: 0 },
            { tag: "room", rssi: -66, band: 1 },
            { tag: "room edge", rssi: -80, band: 1 },
            { tag: "far", rssi: -81, band: 2 },
            { tag: "no reading", rssi: 0, band: 3 },
            { tag: "undefined", rssi: undefined, band: 3 },
            { tag: "not a number", rssi: "x", band: 3 },
            // one that had a band keeps it until 5 dB past the edge
            { tag: "near, a little weaker", rssi: -68, previous: 0, band: 0 },
            { tag: "near, at the margin", rssi: -70, previous: 0, band: 0 },
            { tag: "near, much weaker", rssi: -71, previous: 0, band: 1 },
            { tag: "near, gone far", rssi: -90, previous: 0, band: 2 },
            { tag: "room, a little stronger", rssi: -62, previous: 1, band: 1 },
            { tag: "room, much stronger", rssi: -60, previous: 1, band: 0 },
            { tag: "room, a little weaker", rssi: -84, previous: 1, band: 1 },
            { tag: "room, much weaker", rssi: -86, previous: 1, band: 2 },
            { tag: "far, a little stronger", rssi: -77, previous: 2, band: 2 },
            { tag: "far, much stronger", rssi: -75, previous: 2, band: 1 },
            { tag: "far, now near", rssi: -50, previous: 2, band: 0 },
            { tag: "was not heard", rssi: -68, previous: 3, band: 1 },
            { tag: "heard no more", rssi: 0, previous: 0, band: 3 },
        ];
    }

    function test_band(data) {
        compare(BluetoothOrder.band(data.rssi, data.previous), data.band);
    }

    function test_bandsAreKeptByAddress() {
        var list = [dev("a", "02:00:00:AA:BB:01", { Rssi: -60 }), dev("b", "02:00:00:AA:BB:02", { Rssi: -70 })];
        var first = BluetoothOrder.bands(list, undefined);
        compare(first, { "02:00:00:aa:bb:01": 0, "02:00:00:aa:bb:02": 1 });
        list[0].Rssi = -68;
        list[1].Rssi = -64;
        compare(BluetoothOrder.bands(list, first), first);
        compare(BluetoothOrder.bands(list, undefined), { "02:00:00:aa:bb:01": 1, "02:00:00:aa:bb:02": 0 });
    }

    function test_order() {
        var list = [
            dev("02-00-00-AA-BB-05", "02:00:00:AA:BB:05"),
            dev("zeta", "02:00:00:AA:BB:01"),
            dev("", "02:00:00:AA:BB:04"),
            dev("Old headset", "02:00:00:AA:BB:02", { Paired: true, Rssi: 0 }),
            dev("Alpha", "02:00:00:AA:BB:03"),
            dev("Car", "02:00:00:AA:BB:06", { Paired: true, Connected: true }),
            dev("Keyboard", "02:00:00:AA:BB:07", { Paired: true }),
        ];
        compare(shown(list, BluetoothOrder.bands(list)),
                ["Car", "Keyboard", "Old headset", "Alpha", "zeta", "02:00:00:AA:BB:04", "02-00-00-AA-BB-05"]);
    }

    function test_strongerFirstWithinAGroup() {
        var list = [
            dev("Far", "02:00:00:AA:BB:01", { Rssi: -90 }),
            dev("Room", "02:00:00:AA:BB:02", { Rssi: -70 }),
            dev("Near", "02:00:00:AA:BB:03", { Rssi: -50 }),
            dev("Another near", "02:00:00:AA:BB:04", { Rssi: -45 }),
            dev("", "02:00:00:AA:BB:05", { Rssi: -30 }),
        ];
        compare(shown(list, BluetoothOrder.bands(list)),
                ["Another near", "Near", "Room", "Far", "02:00:00:AA:BB:05"]);
        // without bands, by name
        compare(shown(list), ["Another near", "Far", "Near", "Room", "02:00:00:AA:BB:05"]);
    }

    // Readings that waver around where they were move no row.
    function test_waveringStrengthDoesNotReorder() {
        var list = [], i;
        for (i = 0; i < 12; ++i)
            list.push(dev(i % 3 ? "Device " + i : "", "02:00:00:AA:CC:" + (10 + i), { Rssi: -58 - 3 * i }));
        var bands = BluetoothOrder.bands(list);
        var first = BluetoothOrder.order(list, bands);
        for (var round = 0; round < 6; ++round) {
            for (i = 0; i < list.length; ++i)
                list[i].Rssi = -58 - 3 * i + [4, -4, 2, -3, 0, -1][(round + i) % 6];
            bands = BluetoothOrder.bands(list, bands);
            compare(BluetoothOrder.order(list, bands), first, "round " + round);
        }
    }

    function test_sameNameByAddress() {
        var a = dev("Speaker", "02:00:00:AA:BB:01"), b = dev("Speaker", "02:00:00:AA:BB:02");
        compare(BluetoothOrder.order([b, a]), [1, 0]);
        compare(BluetoothOrder.order([a, b]), [0, 1]);
    }

    // What a search near many beacons gives: the few with a name on top.
    function test_fiftyDevices() {
        var list = [], named = [];
        for (var i = 0; i < 50; ++i) {
            var address = "02:00:00:BB:00:" + (10 + i);
            var name = address.replace(/:/g, "-");
            if (i % 9 === 4) {
                name = "Thing " + String.fromCharCode(90 - named.length);
                named.push(name);
            }
            list.push(dev(name, address, { Rssi: -55 - (i * 7) % 40 }));
        }
        list[30].Name = "My headset";
        list[30].Paired = true;
        var order = BluetoothOrder.order(list, BluetoothOrder.bands(list));
        compare(order.length, 50);
        compare(order[0], 30);
        var groups = order.map(function (k) { return BluetoothOrder.group(list[k]); });
        compare(groups.slice(0, 1 + named.length), [1, 2, 2, 2, 2, 2, 2]);
        for (var g = 1 + named.length; g < 50; ++g)
            compare(groups[g], 3);
        var folded = BluetoothOrder.unnamed(list, order);
        compare(folded.count, 50 - 1 - named.length);
        compare(folded.first, list[order[1 + named.length]].Address);
    }

    function test_unnamed() {
        var list = [dev("", "02:00:00:AA:BB:01"), dev("Named", "02:00:00:AA:BB:02"),
                    dev("", "02:00:00:AA:BB:03", { Paired: true }), dev("", "02:00:00:AA:BB:00")];
        var folded = BluetoothOrder.unnamed(list, BluetoothOrder.order(list));
        compare(folded.count, 2);
        compare(folded.first, "02:00:00:AA:BB:00");
        compare(BluetoothOrder.unnamed([list[1]], [0]), { "count": 0, "first": "" });
    }

    function test_unnamedLabel() {
        compare(BluetoothOrder.unnamedLabel(43, false), "Show 43 devices without a name");
        compare(BluetoothOrder.unnamedLabel(43, true), "Hide 43 devices without a name");
        compare(BluetoothOrder.unnamedLabel(1, false), "Show 1 device without a name");
    }
}
