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

.pragma library

/*
 * The order of the Bluetooth list.
 *
 * A search finds every Bluetooth LE beacon in reach, dozens of them, most
 * with no name: bluetooth2 then gives the address as the name. Listed as
 * they are found, the few devices one can tell apart are lost among them.
 * Here the devices in use come first, then the paired ones, then the found
 * ones that have a name, and the ones with only an address last. Each
 * group goes by signal strength, in three wide bands so that a reading
 * that wavers does not move the row, and by name within a band.
 *
 * The devices are rows of LuneOS.Bluetooth's BluetoothDevicesModel (Name,
 * Address, Paired, Connected, Rssi).
 */

var _addressForm = /^\s*([0-9a-f]{2}[-:. _]?){5}[0-9a-f]{2}\s*$/i;

// No name, or an address for a name, in any spelling (AA:BB:.., aa-bb-..,
// AABB..): the device's own, or another one (an LE device changes its
// address, and the name may be the one it had before).
function addressOnly(name) {
    var text = String(name === undefined || name === null ? "" : name);
    return text.trim() === "" || _addressForm.test(text);
}

// 0 connected, 1 paired, 2 found and named, 3 found, address only
function group(device) {
    if (!device)
        return 3;
    if (device.Connected === true)
        return 0;
    if (device.Paired === true)
        return 1;
    return addressOnly(device.Name) ? 3 : 2;
}

/*
 * Signal strength as a band: 0 near, 1 in the room, 2 far, 3 not heard
 * (bluetooth2 gives 0 for a device it has no reading of). A device keeps
 * the band it had (previous) until its strength is bandMargin dB past the
 * edge, so one on an edge does not go up and down with every reading.
 */
var bandEdges = [-65, -80];
var bandMargin = 5;
var unknownBand = 3;

function band(rssi, previous) {
    var strength = Number(rssi);
    if (!isFinite(strength) || strength >= 0)
        return unknownBand;
    var plain = strength >= bandEdges[0] ? 0 : (strength >= bandEdges[1] ? 1 : 2);
    if (previous !== 0 && previous !== 1 && previous !== 2)
        return plain;
    if (plain < previous) {
        // stronger: only once clear of the upper edge of the band it had
        return strength >= bandEdges[previous - 1] + bandMargin ? plain : previous;
    }
    if (plain > previous)
        return strength < bandEdges[previous] - bandMargin ? plain : previous;
    return previous;
}

function _key(device) {
    return String(device && device.Address ? device.Address : "").toLowerCase();
}

// The band of each device, by address in lower case; previous is what this
// returned the last time (or nothing).
function bands(devices, previous) {
    var out = {};
    for (var i = 0; i < devices.length; ++i) {
        if (!devices[i])
            continue;
        var key = _key(devices[i]);
        out[key] = band(devices[i].Rssi, previous ? previous[key] : undefined);
    }
    return out;
}

function _compare(a, b) {
    if (a.group !== b.group)
        return a.group - b.group;
    if (a.band !== b.band)
        return a.band - b.band;
    var byName = a.name.localeCompare(b.name);
    if (byName !== 0)
        return byName;
    if (a.key !== b.key)
        return a.key < b.key ? -1 : 1;
    return a.index - b.index;
}

/*
 * The order to show devices in: the indexes into devices, first row
 * first. deviceBands is what bands() gave for them; without it strength
 * is left out.
 */
function order(devices, deviceBands) {
    var rows = [];
    for (var i = 0; i < devices.length; ++i) {
        var device = devices[i];
        if (!device)
            continue;
        var key = _key(device);
        var g = group(device);
        var deviceBand = deviceBands && deviceBands[key] !== undefined ? deviceBands[key] : unknownBand;
        rows.push({
            "index": i,
            "group": g,
            "band": deviceBand,
            // An address for a name says nothing: those go by address.
            "name": addressOnly(device.Name) ? "" : String(device.Name).trim().toLowerCase(),
            "key": key
        });
    }
    rows.sort(_compare);
    return rows.map(function (row) { return row.index; });
}

// The found devices with only an address, which the page folds away: how
// many, and the address of the first in the order given.
function unnamed(devices, indexes) {
    var count = 0, first = "";
    for (var i = 0; i < indexes.length; ++i) {
        var device = devices[indexes[i]];
        if (group(device) !== 3)
            continue;
        if (count === 0)
            first = String(device.Address);
        ++count;
    }
    return { "count": count, "first": first };
}

function unnamedLabel(count, shown) {
    return (shown ? "Hide " : "Show ") + count
        + (count === 1 ? " device without a name" : " devices without a name");
}
