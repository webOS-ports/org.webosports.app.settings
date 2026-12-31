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

import "../src/qml/General"

/*
 * Battery's Status line and gauge for a battery on a charger. batteryd's
 * Charging is "a charger is delivering power" and stays set at 100%; that the
 * battery has stopped taking charge is its Full. A full battery reads "Fully
 * charged", not "Charging", whichever way Charging is set.
 */
Item {
    id: root
    width: 480
    height: 800

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings"
    property Component actionHeaderComponent

    BatteryPage { id: page; anchors.fill: parent }

    TestCase {
        name: "BatteryFull"
        when: windowShown

        function battery(percent) {
            page._handleBatteryStatus({"payload": JSON.stringify({
                "percent": percent, "percent_ui": percent, "temperature_C": 25,
                "current_mA": 0, "avg_current_mA": 0, "voltage_mV": 4200,
                "capacity_mAh": 2000})});
        }

        function charger(fields) {
            var status = {"DockConnected": false, "DockPower": false, "DockSerialNo": "NULL",
                          "USBConnected": false, "USBName": "none", "Charging": false};
            for (var key in fields)
                status[key] = fields[key];
            page._handleChargerStatus({"payload": JSON.stringify(status)});
        }

        function test_full_on_a_charger_is_fully_charged() {
            battery(100);
            charger({"USBConnected": true, "USBName": "wall", "Charging": true, "Full": true});
            compare(page.chargeStateText(), "Fully charged");
            verify(page.gaugeFrame().indexOf("battery-charged.png") !== -1, page.gaugeFrame());
        }

        function test_full_and_not_charging_is_fully_charged() {
            battery(100);
            charger({"USBConnected": true, "USBName": "wall", "Charging": false, "Full": true});
            compare(page.chargeStateText(), "Fully charged");
            verify(page.gaugeFrame().indexOf("battery-charged.png") !== -1, page.gaugeFrame());
        }

        function test_full_on_a_dock_is_fully_charged() {
            battery(100);
            charger({"DockConnected": true, "DockPower": true, "Charging": true, "Full": true});
            compare(page.chargeStateText(), "Fully charged");
        }

        function test_charging_is_charging() {
            battery(60);
            charger({"USBConnected": true, "USBName": "pc", "Charging": true, "Full": false});
            compare(page.chargeStateText(), "Charging");
            verify(page.gaugeFrame().indexOf("battery-charging-") !== -1, page.gaugeFrame());
        }

        // 100% and still topping off: not full until batteryd says so.
        function test_hundred_percent_still_charging() {
            battery(100);
            charger({"USBConnected": true, "USBName": "wall", "Charging": true, "Full": false});
            compare(page.chargeStateText(), "Charging");
        }

        // A batteryd that sends no Full: as before.
        function test_no_full_field() {
            battery(100);
            charger({"USBConnected": true, "USBName": "wall", "Charging": true});
            compare(page.full, false);
            compare(page.chargeStateText(), "Charging");
            charger({"USBConnected": true, "USBName": "wall", "Charging": false});
            compare(page.chargeStateText(), "Fully charged");
            battery(60);
            compare(page.chargeStateText(), "Plugged in, not charging");
        }

        function test_unplugged_clears_full() {
            battery(100);
            charger({"USBConnected": true, "USBName": "wall", "Charging": true, "Full": true});
            compare(page.full, true);
            charger({});
            compare(page.full, false);
            compare(page.chargeStateText(), "On battery");
            verify(page.gaugeFrame().indexOf("battery-11.png") !== -1, page.gaugeFrame());
        }

        // The acknowledgement of a signal match is not a status.
        function test_an_ack_does_not_clear_full() {
            battery(100);
            charger({"USBConnected": true, "USBName": "wall", "Charging": true, "Full": true});
            page._handleChargerStatus({"payload": JSON.stringify({"returnValue": true})});
            compare(page.full, true);
            compare(page.chargeStateText(), "Fully charged");
        }
    }
}
