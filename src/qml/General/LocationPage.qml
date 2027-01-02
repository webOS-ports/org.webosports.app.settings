/*
 * (c) 2017 Christophe Chapuis <chris.chapuis@gmail.com>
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
import QtQuick.Layouts 1.3

// Theme specific properties
import QtQuick.Controls.LuneOS 2.0
// Units & font sizes
import LunaNext.Common 0.1

import "../Common"
import LuneOS.Forms 1.0
import LuneOS.System 1.0

/*
 * Location Services, after the webOS 3.0.5 app of the same name
 * (com.palm.app.location).
 *
 * Same rows in the same order as the original: what websites may do with your
 * location and a way to forget what they were told, what applications may do
 * with it, whether photographs are stamped with it, and which of the sources
 * the device is allowed to locate itself from.
 *
 * The original put the source choice in the application menu ("Locate Me
 * Using... GPS / Google Services"). There is no application menu on a QML
 * settings page, so the two sources are a group of their own here; the second
 * one is called Network Location rather than Google Services because on LuneOS
 * that path goes through geoclue, not through HP's arrangement with Google.
 *
 * Where this stands on LuneOS:
 *   - GPS Status and Locate Me Using talk to com.webos.service.location, a
 *     considerably bigger LG/webOS-OSE-lineage service confirmed live against
 *     real hardware (sargo, mindphone). See the methods documented below -
 *     unchanged from the first version of this page.
 *   - For Websites / For Applications / Geotag Photos drove a guessed
 *     com.palm.location for a while. That guess turned out right about the
 *     bus name (the legacy service really was called that - the native
 *     mojolocation daemon, recovered from the shipped TouchPad rootfs at
 *     usr/palm/services/com.palm.location.service) but wrong about there
 *     being anything to port: mojolocation does not exist on LuneOS, has no
 *     replacement, and the shipped webOS Settings app's own JS
 *     (com.palm.app.location/app/controllers/main-assistant.js, same file
 *     byte-for-byte on both the TouchPad and 305att/Pre3 rootfs images this
 *     was checked against) only ever exposed one global "share location with
 *     websites" toggle and one bulk "Clear My Location Data" button - never a
 *     browsable per-site or per-app list, even though mojolocation's own
 *     data model could have supported one (db8 kind
 *     com.palm.location.LocationServicesAdvancedPrefs:1, indexed on "url",
 *     one row per appId or per site with a permissionState - see
 *     LocationCategoryHandler.cpp in the Pre3 mojolocation decompile).
 *
 *     So this page now does real things instead of pretending at one fake
 *     service:
 *       - autoLocate / webSetting / geotagPhotos are ordinary preferences
 *         (com.webos.service.systemservice), the same mechanism
 *         TextAssistPage's keyboard settings use - always available, no
 *         "service unavailable" gating needed for these three switches
 *         any more.
 *       - Application Access is genuinely per-app, and goes further than the
 *         legacy app's shipped UI ever did. It is what each web application
 *         was answered when it asked for the location through the
 *         Geolocation API: the web runtime (WebAppMgr) asks, and keeps the
 *         answer in the browser engine's own per-application settings, which
 *         is also what decides the next request. The list reads and changes
 *         those through WebAppMgr (Common/AppPermissionList.qml) rather than
 *         keeping a copy here. Applications that call
 *         com.webos.service.location directly are not asked and so are not
 *         listed; their access is their appinfo.json's requiredPermissions.
 *
 * The methods this page uses on com.webos.service.location, confirmed by
 * introspection and by calling them against sargo and mindphone:
 *   getLocationUpdates { subscribe: bool }
 *      -> { returnValue, errorCode, timestamp, latitude, longitude, altitude,
 *           direction, speed, horizAccuracy, vertAccuracy }
 *      One reply acknowledges the subscription (no position fields yet), then
 *      one per fix. horizAccuracy/timestamp/latitude/longitude are the same
 *      field names the original guess used, so only the method name and the
 *      subscribe payload actually needed to change.
 *   getAllLocationHandlers { subscribe: bool }
 *      -> { returnValue, handlers: [ { name, state } ] }
 *      name is "gps" or "network" on the devices this was tried against;
 *      state is a plain boolean here (unlike getState below).
 *   setState { Handler: string, state: bool }
 *      -> { returnValue }
 *      Handler capitalised - lowercase "handler" fails schema validation
 *      with errorCode 10 "Invalid input", found the hard way against real
 *      hardware. Same "gps"/"network" names as getAllLocationHandlers.
 *
 * getState (singular) exists too but was left unused: it answers "state" as
 * a number where every other call in this service uses a boolean, and
 * getAllLocationHandlers already carries the same information without the
 * inconsistency.
 */
BasePage {
    id: pageRoot

    // The real, live service: GPS Status and Locate Me Using.
    readonly property string gpsService: "com.webos.service.location"

    property bool autoLocate: true
    property bool webSetting: true
    property bool geotagPhotos: false

    // Whether there is a camera to stamp. Assumed until the device says
    // otherwise: luneos-device-config publishes luneos.device.camera.available
    // only for an adaptation that declares deviceinfo_has_camera, because a
    // camera that enumerates is not necessarily one that exists - the
    // MindPhone has none fitted, yet its HAL lists reference-design sensors.
    readonly property string cameraConfig: "luneos.device.camera.available"
    property bool cameraAvailable: true

    // GPS Status: independent of the preferences above, and of whether they
    // ever arrive - com.webos.service.location already answers this today.
    property bool gpsTracking: false
    property bool gpsFixReceived: false
    property bool gpsReachable: true
    property real gpsLatitude: 0
    property real gpsLongitude: 0
    property real gpsAccuracy: 0
    property real gpsFixTimestamp: 0
    property var _trackingCall: null

    // Locate Me Using: also gpsService, also live - getAllLocationHandlers
    // rather than a guess at what com.palm.location might have offered.
    property bool handlersAvailable: false
    property bool gpsHandlerPresent: false
    property bool gpsHandlerEnabled: false
    property bool networkHandlerPresent: false
    property bool networkHandlerEnabled: false

    // Network Lookup: the server the network handler asks, beaconDB (open,
    // no key) by default or Google. Older location services lack the call;
    // then the row stays hidden.
    property bool networkProviderAvailable: false
    property string networkProvider: "beacondb"

    property var _handlersCall: null
    property var _providerCall: null

    Component.onCompleted: {
        retrieveLocationState();
        retrieveCameraAvailable();
    }

    // Asked again whenever the service comes (back) on the bus: one that
    // starts after the page opened, or restarts, makes it live without "Try
    // again". The first call stays above - an on-demand service is only
    // started by being called.
    ServiceStatus {
        id: serviceStatus

        property bool wentAway: false

        serviceName: pageRoot.gpsService
        onKnownChanged: if (known && !available) wentAway = true
        onAvailableChanged: {
            if (!available) {
                wentAway = true;
                pageRoot.handlersAvailable = false;
                pageRoot.networkProviderAvailable = false;
            } else if (wentAway) {
                wentAway = false;
                pageRoot.retrieveLocationState();
            }
        }
    }

    SettingsPageContent {
        GroupBox {
            width: parent.width
            title: "GPS Status"

            Column {
                width: parent.width

                LabelAndSwitch {
                    id: gpsTrackingSwitch
                    label: "Show My Location"

                    checked: pageRoot.gpsTracking
                    Connections {
                        target: pageRoot
                        function onGpsTrackingChanged() {
                            gpsTrackingSwitch.checked = pageRoot.gpsTracking;
                        }
                    }
                    onToggled: checked ? pageRoot.startGpsTracking() : pageRoot.stopGpsTracking()
                }

                HorizontalSeparator {
                    width: parent.width
                    visible: pageRoot.gpsFixReceived
                }

                LabelAndValue {
                    width: parent.width
                    visible: pageRoot.gpsFixReceived
                    label: "Latitude"
                    value: pageRoot.gpsFixReceived ? pageRoot.gpsLatitude.toFixed(5) : ""
                }
                LabelAndValue {
                    width: parent.width
                    visible: pageRoot.gpsFixReceived
                    label: "Longitude"
                    value: pageRoot.gpsFixReceived ? pageRoot.gpsLongitude.toFixed(5) : ""
                }
                LabelAndValue {
                    width: parent.width
                    visible: pageRoot.gpsFixReceived
                    label: "Accuracy"
                    value: pageRoot.gpsFixReceived ? Math.round(pageRoot.gpsAccuracy) + " m" : ""
                }
            }
        }

        ExplanationText {
            text: {
                if (!pageRoot.gpsReachable)
                    return "location-service did not answer. GPS may not be " +
                           "available on this device.";
                if (pageRoot.gpsTracking && !pageRoot.gpsFixReceived)
                    return "Waiting for a fix...";
                if (pageRoot.gpsFixReceived)
                    return "Last updated " +
                           new Date(pageRoot.gpsFixTimestamp * 1000).toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
                return "";
            }
        }

        GroupBox {
            width: parent.width

            title: "For Websites"
            Column {
                width: parent.width

                LabelAndSelector {
                    id: webSettingSelector
                    width: parent.width
                    label: "Location"
                    model: ["Never Share Location", "Always Ask"]

                    currentIndex: pageRoot.webSetting ? 1 : 0
                    Connections {
                        target: pageRoot
                        function onWebSettingChanged() {
                            webSettingSelector.currentIndex = pageRoot.webSetting ? 1 : 0;
                        }
                    }
                    onActivated: (index) => pageRoot.setWebSetting(index === 1)
                }

                HorizontalSeparator {
                    width: parent.width
                }

                ItemDelegate {
                    width: parent.width
                    height: Units.enyoPx(44)
                    text: "Clear My Location Data"
                    font.pixelSize: FontUtils.sizeToPixels("18px")

                    onClicked: clearDataDialog.open()
                }
            }
        }

        ExplanationText {
            text: pageRoot.webSetting
                  ? "You will be asked for authorization when a website requests your location."
                  : "Your location will never be provided to websites that request it."
        }

        GroupBox {
            width: parent.width

            title: "For Applications"

            /*
             * The master switch WebAppMgr obeys: off, an application's
             * request for the location is refused without asking. On is the
             * default, and means asked, not handed out - nothing gets the
             * location without an answer or a system grant.
             */
            LabelAndSwitch {
                id: autoLocateSwitch
                label: "Location"

                checked: pageRoot.autoLocate
                Connections {
                    target: pageRoot
                    function onAutoLocateChanged() {
                        autoLocateSwitch.checked = pageRoot.autoLocate;
                    }
                }
                onToggled: pageRoot.setAutoLocate(checked)
            }
        }

        ExplanationText {
            text: pageRoot.autoLocate
                  ? "Applications are asked before they can use your location."
                  : "Applications cannot use your location."
        }

        /*
         * Genuinely per-app, unlike the three groups above - the legacy app
         * never showed this even though its own data model supported it.
         */
        GroupBox {
            width: parent.width
            // Greyed out rather than hidden while For Applications is off:
            // the answers are kept and apply again once it is back on.
            enabled: pageRoot.autoLocate

            title: "Application Access"

            AppPermissionList {
                id: locationAccessList
                width: parent.width
                permission: "geolocation"
                luna: pageRoot.luna
                emptyText: "No application has asked for your location yet."
            }
        }

        ExplanationText {
            text: pageRoot.autoLocate
                  ? ""
                  : "These answers are kept, but none of them applies while " +
                    "For Applications is off."
        }

        /*
         * Only worth offering where there is a camera to stamp, and only while
         * applications are allowed the location in the first place - the same
         * two conditions the original hid this row on.
         */
        GroupBox {
            width: parent.width
            visible: pageRoot.cameraAvailable && pageRoot.autoLocate

            LabelAndSwitch {
                id: geotagSwitch
                label: "Geotag Photos"

                checked: pageRoot.geotagPhotos
                Connections {
                    target: pageRoot
                    function onGeotagPhotosChanged() {
                        geotagSwitch.checked = pageRoot.geotagPhotos;
                    }
                }
                onToggled: pageRoot.setGeotagPhotos(checked)
            }
        }

        ExplanationText {
            text: pageRoot.cameraAvailable && pageRoot.autoLocate
                  ? "Stores the GPS coordinates of your location when you use the camera."
                  : ""
        }

        /*
         * The original's "Locate Me Using..." application menu - and, unlike
         * the three groups above, not a guess: getAllLocationHandlers and
         * setState are real, confirmed by calling them against sargo and
         * mindphone.
         */
        ServiceUnavailableNotice {
            visible: !pageRoot.handlersAvailable

            serviceName: pageRoot.gpsService
            description: "Which location sources the device may use cannot be " +
                         "changed until this answers."

            onRetry: pageRoot.retrieveLocationState()
        }

        GroupBox {
            width: parent.width
            enabled: pageRoot.handlersAvailable

            title: "Locate Me Using"
            Column {
                width: parent.width

                LabelAndSwitch {
                    id: gpsSwitch
                    label: "GPS"
                    enabled: pageRoot.gpsHandlerPresent

                    checked: pageRoot.gpsHandlerEnabled
                    Connections {
                        target: pageRoot
                        function onGpsHandlerEnabledChanged() {
                            gpsSwitch.checked = pageRoot.gpsHandlerEnabled;
                        }
                    }
                    onToggled: pageRoot.setLocationHandlerEnabled("gps", checked)
                }

                HorizontalSeparator {
                    width: parent.width
                }

                LabelAndSwitch {
                    id: networkSwitch
                    label: "Network Location"
                    enabled: pageRoot.networkHandlerPresent

                    checked: pageRoot.networkHandlerEnabled
                    Connections {
                        target: pageRoot
                        function onNetworkHandlerEnabledChanged() {
                            networkSwitch.checked = pageRoot.networkHandlerEnabled;
                        }
                    }
                    onToggled: pageRoot.setLocationHandlerEnabled("network", checked)
                }

                HorizontalSeparator {
                    width: parent.width
                    visible: pageRoot.networkProviderAvailable
                }

                LabelAndSelector {
                    visible: pageRoot.networkProviderAvailable
                    enabled: pageRoot.networkHandlerPresent
                    label: "Network Lookup"
                    model: ["beaconDB", "Google"]
                    values: ["beacondb", "google"]
                    value: pageRoot.networkProvider
                    onChosen: (name) => pageRoot.setNetworkProvider(name)
                }
            }
        }

        ExplanationText {
            text: "GPS is accurate outdoors and costs battery. Network Location " +
                  "works indoors and is quicker, but only as precise as the " +
                  "nearby cells and access points allow." +
                  (pageRoot.networkProviderAvailable
                   ? (pageRoot.networkProvider === "google"
                      ? " Network Location asks Google, which needs a key installed on the device."
                      : " Network Location asks beaconDB, an open database of access points and cells.")
                   : "")
        }
    }

    /*
     * Forgetting what applications were told is not reversible, so it is asked
     * about first - the original opened a dialog here too.
     */
    /*
     * A Popup, not a Dialog: QtQuick.Controls.LuneOS has no styled Dialog at
     * all (see LanguagePickerPage.qml's applyDialog for the same gap), so a
     * plain Dialog falls all the way back to the unstyled Qt default -
     * square corners, left-aligned buttons. Popup does have the rounded
     * dialog-bg.png background every other popup in this app already uses.
     */
    Popup {
        id: clearDataDialog

        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape

        width: Math.min(parent.width - Units.gu(4), Units.gu(40))

        ColumnLayout {
            width: parent.width
            spacing: Units.gu(1.5)

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "Clear My Location Data"
                font.pixelSize: FontUtils.sizeToPixels("18pt")
                font.weight: Font.Bold
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                text: "Every application that has been given or refused your " +
                      "location will be asked about it again the next time it wants it."
                font.pixelSize: FontUtils.sizeToPixels("medium")
            }

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: Units.gu(1)

                Button {
                    text: "Cancel"
                    LuneOSButton.mainColor: LuneOSButton.secondaryColor
                    onClicked: clearDataDialog.close()
                }
                Button {
                    text: "Clear"
                    LuneOSButton.mainColor: LuneOSButton.negativeColor
                    onClicked: {
                        locationAccessList.resetAll();
                        clearDataDialog.close();
                    }
                }
            }
        }
    }

    /*
     * Bindings with LuneOS settings
     */
    // Subscribed, same as TextAssistPage's keyboard settings: another app (or
    // a future permission prompt) changing one of these should move the
    // switch here without a re-open. Only the first answer carries
    // returnValue; the pushes after a change are just the changed keys, which
    // _handleGetPrefs takes as they come.
    SystemPreferences {
        id: prefs
        clientName: appId
        keys: ["autoLocate", "webSetting", "geotagPhotos"]
        onUpdated: (response) => pageRoot._handleGetPrefs(response)
        onError: (message) => console.warn("Location preferences did not answer: " + message)
    }

    function _handleGetPrefs(response) {
        if (response.hasOwnProperty("autoLocate"))
            pageRoot.autoLocate = response.autoLocate;
        if (response.hasOwnProperty("webSetting"))
            pageRoot.webSetting = response.webSetting;
        if (response.hasOwnProperty("geotagPhotos"))
            pageRoot.geotagPhotos = response.geotagPhotos;
    }

    function setAutoLocate(on) {
        pageRoot.autoLocate = on;
        prefs.set("autoLocate", on);
    }

    function setWebSetting(on) {
        pageRoot.webSetting = on;
        prefs.set("webSetting", on);
    }

    function setGeotagPhotos(on) {
        pageRoot.geotagPhotos = on;
        prefs.set("geotagPhotos", on);
    }


    function retrieveCameraAvailable() {
        luna.call("luna://com.webos.service.config/getConfigs",
                  JSON.stringify({"configNames": [cameraConfig]}),
                  _handleCameraConfig, _handleCameraConfigError);
    }

    // A device whose adaptation says nothing gets the key back under
    // missingConfigs (returnValue still true); that, like any other
    // non-answer, leaves the row shown.
    function _handleCameraConfig(message) {
        var response = JSON.parse(message.payload);
        if (response.configs && response.configs[cameraConfig] === false)
            pageRoot.cameraAvailable = false;
    }

    function _handleCameraConfigError(message) {
        console.warn("Camera configuration did not answer: " + message);
    }

    /*
     * GPS Status
     */
    function startGpsTracking() {
        pageRoot.gpsTracking = true;
        pageRoot.gpsFixReceived = false;

        _trackingCall = luna.subscribe("luna://" + gpsService + "/getLocationUpdates",
                                       JSON.stringify({"subscribe": true}),
                                       _handleLocationFix, _handleLocationUnreachable);
    }

    function stopGpsTracking() {
        pageRoot.gpsTracking = false;
        if (_trackingCall) {
            _trackingCall.cancel();
            _trackingCall = null;
        }
    }

    function _handleLocationFix(message) {
        if (!message || !message.payload)
            return;

        var response = JSON.parse(message.payload);
        pageRoot.gpsReachable = true;

        // The subscription ack carries no fix of its own - just
        // "returnValue": true - so wait for a message that actually has one.
        if (!response.hasOwnProperty("latitude"))
            return;

        // errorCode is nonzero on a failure that still answered "true" (a
        // known quirk of this service, kept in mind rather than trusted).
        if (response.errorCode)
            return;

        pageRoot.gpsLatitude = response.latitude;
        pageRoot.gpsLongitude = response.longitude;
        pageRoot.gpsAccuracy = response.horizAccuracy !== undefined ? response.horizAccuracy : 0;
        pageRoot.gpsFixTimestamp = response.timestamp !== undefined ? response.timestamp
                                                                    : Date.now() / 1000;
        pageRoot.gpsFixReceived = true;
    }

    function _handleLocationUnreachable(message) {
        console.warn("location-service did not answer: " + message);
        pageRoot.gpsReachable = false;
        pageRoot.gpsTracking = false;
        pageRoot.gpsFixReceived = false;
    }

    /*
     * Locate Me Using
     */
    // Both subscriptions, opened afresh: at startup, on "Try again", when the
    // service comes back, and to undo a change it refused.
    function retrieveLocationState() {
        retrieveLocationHandlers();
        retrieveNetworkProvider();
    }

    function retrieveLocationHandlers() {
        // Subscribed: another app changing this (or the same setState call
        // this page just made) should move the switches without a re-open.
        if (_handlersCall)
            _handlersCall.cancel();
        _handlersCall = luna.subscribe("luna://" + gpsService + "/getAllLocationHandlers",
                                       JSON.stringify({"subscribe": true}),
                                       _handleLocationHandlers, _handleLocationHandlersUnavailable);
    }

    function _handleLocationHandlers(message) {
        if (!message || !message.payload)
            return;

        var response = JSON.parse(message.payload);
        if (!response.returnValue || !response.handlers)
            return;

        // Absent from the list entirely (rather than present and disabled)
        // is what a device with no GPS chip looks like; the switch is
        // disabled rather than hidden so the row still explains itself.
        pageRoot.gpsHandlerPresent = false;
        pageRoot.networkHandlerPresent = false;

        for (var i = 0; i < response.handlers.length; i++) {
            var handler = response.handlers[i];
            if (handler.name === "gps") {
                pageRoot.gpsHandlerPresent = true;
                pageRoot.gpsHandlerEnabled = handler.state === true;
            } else if (handler.name === "network") {
                pageRoot.networkHandlerPresent = true;
                pageRoot.networkHandlerEnabled = handler.state === true;
            }
        }

        pageRoot.handlersAvailable = true;
    }

    function _handleLocationHandlersUnavailable(message) {
        console.warn("Location handlers did not answer: " + message);
        pageRoot.handlersAvailable = false;
    }

    /*
     * setState and setNetworkProvider name these as their callbacks; until
     * now only NetworkSettingsPage defined them, so in this page the names
     * threw a ReferenceError before the call went out, and the GPS and
     * Network Location switches never reached the service. A refused change
     * is undone by reading the state back.
     */
    function _handleSetSuccess(message) {
        var response = JSON.parse(message.payload);
        if (response.returnValue === false) {
            console.warn("Location setting refused: " + message.payload);
            retrieveLocationState();
        }
    }

    function _handleSetError(message) {
        console.warn("Location setting failed: " + JSON.stringify(message));
        retrieveLocationState();
    }

    function retrieveNetworkProvider() {
        if (_providerCall)
            _providerCall.cancel();
        _providerCall = luna.subscribe("luna://" + gpsService + "/getNetworkProvider",
                                       JSON.stringify({"subscribe": true}),
                                       _handleNetworkProvider, _handleNetworkProviderUnavailable);
    }

    function _handleNetworkProvider(message) {
        var response = JSON.parse(message.payload);
        if (!response.returnValue || !response.hasOwnProperty("provider")) {
            pageRoot.networkProviderAvailable = false;
            return;
        }
        pageRoot.networkProvider = response.provider;
        pageRoot.networkProviderAvailable = true;
    }

    function _handleNetworkProviderUnavailable(message) {
        console.warn("getNetworkProvider did not answer: " + message);
        pageRoot.networkProviderAvailable = false;
    }

    function setNetworkProvider(name) {
        pageRoot.networkProvider = name;
        luna.call("luna://" + gpsService + "/setNetworkProvider",
                  JSON.stringify({"provider": name}),
                  _handleSetSuccess, _handleSetError);
    }

    function setLocationHandlerEnabled(handlerName, on) {
        if (handlerName === "gps")
            pageRoot.gpsHandlerEnabled = on;
        else
            pageRoot.networkHandlerEnabled = on;

        // "Handler" capitalised: setState rejects a lowercase "handler" as
        // a schema failure (errorCode 10, "Invalid input") rather than
        // simply ignoring it - found by calling this against real hardware.
        luna.call("luna://" + gpsService + "/setState",
                  JSON.stringify({"Handler": handlerName, "state": on}),
                  _handleSetSuccess, _handleSetError);
    }
}
