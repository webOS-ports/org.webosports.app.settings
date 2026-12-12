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

.pragma library

/*
 * The order of the Wi-Fi list.
 *
 * connman orders its services by state, then saved, then signal strength,
 * and every scan moves the strengths: shown as it is, the list reshuffles
 * under the finger, and a hold meant for one network opens another. Here
 * the order only changes when what a network is to the user does: the one
 * in use (or being joined) first, then the saved ones, then the rest, each
 * group by name. Strength is in the icon.
 */

var connectingStates = ["association", "configuration", "ready", "online"];

// 0 in use or being joined, 1 saved, 2 the rest
function group(service) {
    if (!service)
        return 2;
    if (service.connected || service.connecting
            || connectingStates.indexOf(service.state) >= 0)
        return 0;
    if (service.saved || service.favorite)
        return 1;
    return 2;
}

// A network that hides its name has none to sort by: after the named ones.
function compare(a, b) {
    var ga = group(a), gb = group(b);
    if (ga !== gb)
        return ga - gb;
    var na = a && a.name ? String(a.name) : "";
    var nb = b && b.name ? String(b.name) : "";
    if ((na === "") !== (nb === ""))
        return na === "" ? 1 : -1;
    var byName = na.toLowerCase().localeCompare(nb.toLowerCase());
    if (byName !== 0)
        return byName;
    var pa = a && a.path ? String(a.path) : "";
    var pb = b && b.path ? String(b.path) : "";
    return pa < pb ? -1 : (pa > pb ? 1 : 0);
}

function sorted(services) {
    var out = [];
    for (var i = 0; i < services.length; ++i)
        if (services[i])
            out.push(services[i]);
    // Array.prototype.sort is stable, and compare() never ties two networks
    // with different paths anyway.
    return out.sort(compare);
}

/*
 * The steps that turn the list as it is (current) into wanted: a list
 * of {op: "insert", index, item}, {op: "move", from, to} and
 * {op: "remove", index, count}, to apply in order. Rows already in place
 * do not move, so a row under the finger stays where it is unless its own
 * place in the order changed.
 */
function plan(current, wanted) {
    var rows = current.slice();
    var steps = [];
    for (var i = 0; i < wanted.length; ++i) {
        var j = rows.indexOf(wanted[i]);
        if (j === -1) {
            rows.splice(i, 0, wanted[i]);
            steps.push({ "op": "insert", "index": i, "item": wanted[i] });
        } else if (j !== i) {
            rows.splice(j, 1);
            rows.splice(i, 0, wanted[i]);
            steps.push({ "op": "move", "from": j, "to": i });
        }
    }
    if (rows.length > wanted.length)
        steps.push({ "op": "remove", "index": wanted.length,
                     "count": rows.length - wanted.length });
    return steps;
}
