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

import QtQuick.Controls.LuneOS 2.0
import LunaNext.Common 0.1
import LuneOS.Forms 1.0

/*
 * Wi-Fi calling: whether calls go over Wi-Fi or the mobile network first,
 * or over Wi-Fi only, for the SIM that makes the calls.
 *
 * telephonyd's networkStatusQuery reports the preference (ims.wfcPreference)
 * where ofono has one; imsWfcPreferenceSet changes it. Where IMS over Wi-Fi
 * is done on the phone rather than by the modem (luneos-imsd), the choice is
 * the user's. A modem with Wi-Fi calling of its own keeps its own preference
 * and refuses the change as not available: the section then goes away, and
 * the Phone Information section still shows the modem's preference. Without
 * a preference reported there is nothing to choose and the section is not
 * shown either.
 *
 * Both calls name no simId, so both are the voice SIM's.
 */
GroupBox {
    id: section

    // As LunaService.subscribe, giving back a call with cancel()
    property var subscribe: null
    // As LunaService.call
    property var call: null
    // telephonyd on the bus; true while not known
    property bool serviceAvailable: true

    // as last reported; "" while none is
    property string preference: ""
    // false once telephonyd said this modem keeps its own
    property bool settable: true
    // a change asked for and not answered yet
    property bool pending: false
    property string errorText: ""

    readonly property var values: ["wifi", "cellular", "wifi-only"]

    property var _subscription: null
    // subscribe and serviceAvailable are set before completion: once then
    property bool _completed: false

    title: "Wi-Fi Calling"
    visible: preference !== "" && settable

    function _heard(message) {
        var response = message && message.payload ? JSON.parse(message.payload) : null;
        var ims = response && response.returnValue && response.extended ? response.extended.ims : undefined;
        var reported = ims && typeof ims.wfcPreference === "string" ? ims.wfcPreference : "";
        preference = values.indexOf(reported) !== -1 ? reported : "";
        _showPreference();
    }

    // The selector back on what is in force, after a change that did not happen
    function _showPreference() {
        selector.currentIndex = values.indexOf(preference);
    }

    function choose(value) {
        if (!call || pending || value === preference || values.indexOf(value) === -1)
            return;
        errorText = "";
        pending = true;
        call("luna://com.palm.telephony/imsWfcPreferenceSet", JSON.stringify({"preference": value}),
             function(message) { section._answered(value, message); },
             function(error) { section._answered(value, null); });
    }

    function _answered(value, message) {
        var response = message && message.payload ? JSON.parse(message.payload) : null;
        pending = false;
        if (response && response.returnValue) {
            // networkStatusQuery reports it too; this is for not waiting on it
            preference = value;
            return;
        }
        // telephonyd's TELEPHONY_ERROR_NOT_AVAILABLE: the modem keeps its own
        if (response && response.errorCode === 3)
            settable = false;
        else
            errorText = "Wi-Fi calling could not be changed.";
        _showPreference();
    }

    function _follow() {
        _stop();
        if (!_completed || !subscribe || !serviceAvailable)
            return;
        _subscription = subscribe("luna://com.palm.telephony/networkStatusQuery",
                                  JSON.stringify({"subscribe": true}),
                                  function(message) { section._heard(message); },
                                  function(error) { section._heard(null); }) || null;
    }

    function _stop() {
        if (_subscription && _subscription.cancel)
            _subscription.cancel();
        _subscription = null;
    }

    onServiceAvailableChanged: {
        if (!_completed)
            return;
        if (!serviceAvailable) {
            _stop();
            preference = "";
            pending = false;
        } else {
            _follow();
        }
    }
    onSubscribeChanged: _follow()
    Component.onCompleted: {
        _completed = true;
        _follow();
    }
    Component.onDestruction: _stop()

    Column {
        width: parent.width

        LabelAndSelector {
            id: selector
            objectName: "wfcPreferenceSelector"
            width: parent.width
            label: "Prefer"
            model: ["Wi-Fi", "Mobile network", "Wi-Fi only"]
            enabled: !section.pending
            onActivated: (index) => section.choose(section.values[index])
        }

        Label {
            objectName: "wfcPreferenceError"
            visible: section.errorText !== ""
            width: parent.width
            leftPadding: Units.gu(1)
            wrapMode: Text.WordWrap
            text: section.errorText
        }
    }
}
