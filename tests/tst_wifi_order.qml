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

import "../src/qml/Connectivity/WiFiOrder.js" as WiFiOrder

/*
 * The Wi-Fi list's order: in use first, then saved, then the rest, each
 * by name; and the moves that get the list there. Run with
 * tests/run-tests.sh.
 */
TestCase {
    name: "WiFiOrder"

    function net(name, fields) {
        var n = { "name": name, "path": "/net/connman/service/" + name, "state": "idle",
                  "connected": false, "connecting": false, "saved": false, "favorite": false,
                  "strength": 50 };
        for (var k in fields)
            n[k] = fields[k];
        return n;
    }

    function names(list) {
        return list.map(function (n) { return n.name; });
    }

    function test_group_data() {
        return [
            { tag: "online", fields: { state: "online", connected: true }, group: 0 },
            { tag: "ready", fields: { state: "ready" }, group: 0 },
            { tag: "association", fields: { state: "association" }, group: 0 },
            { tag: "configuration", fields: { state: "configuration" }, group: 0 },
            { tag: "connect pending", fields: { connecting: true }, group: 0 },
            { tag: "saved", fields: { saved: true }, group: 1 },
            { tag: "favorite", fields: { favorite: true }, group: 1 },
            { tag: "saved, failed", fields: { saved: true, state: "failure" }, group: 1 },
            { tag: "new", fields: {}, group: 2 },
            { tag: "failed", fields: { state: "failure" }, group: 2 },
        ];
    }

    function test_group(data) {
        compare(WiFiOrder.group(net("x", data.fields)), data.group);
    }

    function test_sorted() {
        var list = [net("zeta"), net("Beta", { saved: true }), net("", {}),
                    net("alpha"), net("Home", { state: "online", connected: true }),
                    net("Attic", { saved: true })];
        compare(names(WiFiOrder.sorted(list)), ["Home", "Attic", "Beta", "alpha", "zeta", ""]);
    }

    // Signal strength is in the icon, not in the order.
    function test_strengthDoesNotOrder() {
        var a = net("a", { strength: 10 }), b = net("b", { strength: 90 });
        compare(names(WiFiOrder.sorted([b, a])), ["a", "b"]);
    }

    // Two networks of one name, two bands: always the same way round.
    function test_sameNameByPath() {
        var a = net("Home"), b = net("Home");
        a.path = "/net/connman/service/wifi_a";
        b.path = "/net/connman/service/wifi_b";
        compare(WiFiOrder.sorted([b, a])[0], a);
        compare(WiFiOrder.sorted([a, b])[0], a);
    }

    function apply(rows, steps) {
        rows = rows.slice();
        for (var i = 0; i < steps.length; ++i) {
            var s = steps[i];
            if (s.op === "insert")
                rows.splice(s.index, 0, s.item);
            else if (s.op === "move")
                rows.splice(s.to, 0, rows.splice(s.from, 1)[0]);
            else
                rows.splice(s.index, s.count);
        }
        return rows;
    }

    function test_plan_data() {
        var a = net("a"), b = net("b"), c = net("c"), d = net("d");
        return [
            { tag: "fill", current: [], wanted: [a, b, c] },
            { tag: "same", current: [a, b, c], wanted: [a, b, c], steps: 0 },
            { tag: "one up", current: [a, b, c], wanted: [c, a, b], steps: 1 },
            { tag: "one down", current: [c, a, b], wanted: [a, b, c] },
            { tag: "gone", current: [a, b, c], wanted: [a, c] },
            { tag: "new and gone", current: [a, b, c], wanted: [d, a] },
            { tag: "emptied", current: [a, b], wanted: [] },
            { tag: "reversed", current: [a, b, c, d], wanted: [d, c, b, a] },
        ];
    }

    function test_plan(data) {
        var steps = WiFiOrder.plan(data.current, data.wanted);
        compare(names(apply(data.current, steps)), names(data.wanted));
        if (data.steps !== undefined)
            compare(steps.length, data.steps);
    }
}
