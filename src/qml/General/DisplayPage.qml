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

// Theme specific properties
import QtQuick.Controls.LuneOS 2.0
// Units & font sizes
import LunaNext.Common 0.1

import "../Common"
import LuneOS.Forms 1.0
import LuneOS.System 1.0

/*
 * Display.
 *
 * webOS 3.0.5 had no display panel: brightness, Auto Dim and "Turn off After"
 * sat at the top of Screen & Lock, above the padlock settings, because the
 * screen turning itself off and the screen locking itself were one idea on a
 * Pre. Every other mobile Linux splits them - SFOS has display, UBports has
 * brightness plus a rotation lock entry, GNOME/Phosh has Display - and so does
 * this now: what dims and turns off the screen is here, what locks it stays on
 * Screen & Lock.
 *
 * The three moved rows keep the services they already used:
 *  - Brightness is com.palm.display's maximumBrightness control property, the
 *    same one the shell's device menu slider moves.
 *  - Turn off After is that service's timeout property, in seconds.
 *  - Auto Dim is the enableALS systemservice preference, which is what lets
 *    the ambient light sensor pull the backlight down. It is shown
 *    unconditionally, as the legacy app showed it: com.palm.ambientLightSensor
 *    will answer a status call whether or not there is a sensor behind it, and
 *    subscribing to find out has a side effect - the service counts
 *    subscribers and turns the sensor on for them - which is not something a
 *    settings panel should be doing just to decide whether to draw a row.
 *
 * Rotation Lock is new here, and is the rotationLock systemservice preference
 * that luna-next-cardshell already reads. Its value is an angle in degrees,
 * with 400 - the shell's "rotationInvalid" - standing for not locked. It is a
 * switch and not a list of orientations on purpose: the shell freezes the
 * screen at whatever it is showing when the preference changes
 * (OrientationHelper's onRotationLockChanged takes the live angle, not the
 * stored one), so offering "lock to Landscape" here would be offering
 * something nothing acts on. Any non-400 value means locked, and 0 is what
 * gets written.
 *
 * The Screen Off group is com.palm.display's again, and every row in it is
 * only there where the display manager says the device can do it:
 *  - Double Tap to Wake is its tapToWake property, offered where
 *    tapToWakeSupported says the touch panel has the wake gesture.
 *  - Glance is its glance property: with the display off the panel stays
 *    dimly lit, showing a clock, the date, the battery and notification
 *    icons. Offered where glanceSupported says the panel has a low-power mode
 *    to show it in. That can turn false while the page is open - the
 *    compositor can refuse the mode - and the subscription says so, so the
 *    rows go then too.
 *  - Glance Timeout is its glanceTimeout property, in seconds, 0 for as long
 *    as the display is off; it only means something with Glance on.
 * The display manager refuses tapToWake or glance switched on where they are
 * not supported, and a timeout that is not a number of seconds. A refused
 * change puts the row back to what the service last reported rather than
 * leaving it showing a setting that is not in force.
 *
 * Text size is not here. Scaling the interface is an accessibility setting and
 * lives on that panel; this one links across rather than keeping a second
 * copy.
 *
 * The E Ink group is only there on a device with an E Ink panel. It talks to
 * org.webosports.service.eink, which lists the modes it offers - the labels
 * come from the service, not from here, so a panel with a different set of
 * waveforms needs no change on this page - and applies and persists the
 * choice. The modes mirror what the Minimal Phone MP01's own quick settings
 * offer: Slow for reading, Ultra for anything that moves. "Refresh Screen Now"
 * is the full clear that removes ghosting. The group hides itself when the
 * service is absent or answers available:false, which is every device that is
 * not E Ink.
 */
BasePage {
    id: pageRoot

    // com.palm.display
    property int brightness: 100
    property int displayTimeout: 60
    // Off and unsupported until the display manager says otherwise: one that
    // does not know these properties leaves them out of its reply, and the
    // rows stay hidden.
    property bool tapToWakeSupported: false
    property bool tapToWake: false
    property bool glanceSupported: false
    property bool glance: false
    // The display manager's default.
    property int glanceTimeout: 600

    // What com.palm.display last reported for each property, which is what a
    // refused setProperty puts the page back to.
    property var _reportedDisplay: ({})

    readonly property bool glanceTimeoutShown: glanceSupported && glance

    // Preferences
    property bool autoDim: true
    property int rotationLockAngle: rotationUnlocked

    readonly property bool prefsLoaded: prefs.loaded

    SystemPreferences {
        id: prefs
        clientName: appId
        keys: ["enableALS", "rotationLock"]
        onUpdated: (response) => pageRoot._handleGetPreferences(response)
    }

    // The shell's "rotationInvalid": an angle that is not one, standing for
    // "follow the sensor".
    readonly property int rotationUnlocked: 400

    readonly property bool rotationLocked: rotationLockAngle !== rotationUnlocked

    // The choices the legacy Screen & Lock app offered, in seconds.
    readonly property var displayTimeouts: [60, 120, 300, 600]
    readonly property var displayTimeoutLabels: ["1 minute", "2 minutes", "5 minutes", "10 minutes"]

    // How long the glance stays up once the display is off, in seconds. 0 is
    // the display manager's "as long as the display is off".
    readonly property var glanceTimeouts: [60, 300, 600, 1800, 0]
    readonly property var glanceTimeoutLabels: ["1 minute", "5 minutes", "10 minutes", "30 minutes", "Never"]

    readonly property string screenOffExplanation: {
        var parts = [];
        if (tapToWakeSupported)
            parts.push("Double Tap to Wake turns the screen on with a double " +
                       "tap on it while it is off.");
        if (glanceSupported)
            parts.push("With Glance on, the screen stays dimly lit while it " +
                       "is off, showing the time, date, battery and " +
                       "notifications, for as long as Glance Timeout says.");
        return parts.join(" ");
    }

    // org.webosports.service.eink - mirrors getStatus
    property bool einkAvailable: false
    property string einkMode: ""
    // [{id, label, description}], as the service lists them
    property var einkModes: []

    readonly property var einkModeLabels: einkModes.map(function (m) { return m.label; })
    readonly property int einkModeIndex: einkModes.map(function (m) { return m.id; }).indexOf(einkMode)
    readonly property string einkModeDescription:
        einkModeIndex >= 0 ? einkModes[einkModeIndex].description : ""

    Component.onCompleted: {
        retrieveProperties();
        subscribeEink();
    }

    function _indexOf(values, value, fallback) {
        var at = values.indexOf(value);
        return at >= 0 ? at : fallback;
    }

    SettingsPageContent {
        GroupBox {
            width: parent.width

            title: "Backlight"

            Column {
                width: parent.width

                LabelAndSlider {
                    id: brightnessSlider
                    width: parent.width
                    label: "Brightness"
                    // Fully dark is not a brightness anyone wants to be stuck
                    // at, so the legacy app started its slider at 10 as well.
                    from: 10

                    value: pageRoot.brightness
                    Connections {
                        target: pageRoot
                        function onBrightnessChanged() {
                            if (!brightnessSlider.pressed)
                                brightnessSlider.value = pageRoot.brightness;
                        }
                    }

                    onMoved: (newBrightness) => pageRoot.applyBrightness(newBrightness)
                    onReleased: (newBrightness) => pageRoot.applyBrightness(newBrightness)
                }

                HorizontalSeparator {
                    width: parent.width
                }

                LabelAndSwitch {
                    id: autoDimSwitch
                    label: "Auto Dim"

                    checked: pageRoot.autoDim
                    Connections {
                        target: pageRoot
                        function onAutoDimChanged() {
                            autoDimSwitch.checked = pageRoot.autoDim;
                        }
                    }
                    onToggled: pageRoot.setAutoDim(checked)
                }
            }
        }

        ExplanationText {
            text: "With Auto Dim on, the ambient light sensor pulls the " +
                  "backlight down in the dark and lets it back up in daylight."
        }

        GroupBox {
            width: parent.width

            title: "Screen"

            Column {
                width: parent.width

                LabelAndSelector {
                    id: displayTimeoutSelector
                    width: parent.width
                    label: "Turn off After"
                    model: pageRoot.displayTimeoutLabels

                    currentIndex: pageRoot._indexOf(pageRoot.displayTimeouts,
                                                    pageRoot.displayTimeout, 0)
                    Connections {
                        target: pageRoot
                        function onDisplayTimeoutChanged() {
                            displayTimeoutSelector.currentIndex =
                                pageRoot._indexOf(pageRoot.displayTimeouts,
                                                  pageRoot.displayTimeout, 0);
                        }
                    }
                    onActivated: (index) => pageRoot.setDisplayTimeout(pageRoot.displayTimeouts[index])
                }

                HorizontalSeparator {
                    width: parent.width
                }

                LabelAndSwitch {
                    id: rotationLockSwitch
                    label: "Rotation Lock"

                    checked: pageRoot.rotationLocked
                    Connections {
                        target: pageRoot
                        function onRotationLockAngleChanged() {
                            rotationLockSwitch.checked = pageRoot.rotationLocked;
                        }
                    }
                    onToggled: pageRoot.setRotationLocked(checked)
                }
            }
        }

        ExplanationText {
            text: "Rotation Lock keeps the screen at the orientation it is " +
                  "in rather than following the device. The same switch is in " +
                  "the menu at the top right of the screen."
        }

        GroupBox {
            width: parent.width
            visible: pageRoot.tapToWakeSupported || pageRoot.glanceSupported

            title: "Screen Off"

            Column {
                width: parent.width

                LabelAndSwitch {
                    id: tapToWakeSwitch
                    objectName: "tapToWakeSwitch"
                    visible: pageRoot.tapToWakeSupported
                    label: "Double Tap to Wake"

                    checked: pageRoot.tapToWake
                    Connections {
                        target: pageRoot
                        function onTapToWakeChanged() {
                            tapToWakeSwitch.checked = pageRoot.tapToWake;
                        }
                    }
                    onToggled: pageRoot.setTapToWake(checked)
                }

                HorizontalSeparator {
                    width: parent.width
                    visible: pageRoot.tapToWakeSupported && pageRoot.glanceSupported
                }

                LabelAndSwitch {
                    id: glanceSwitch
                    objectName: "glanceSwitch"
                    visible: pageRoot.glanceSupported
                    label: "Glance"

                    checked: pageRoot.glance
                    Connections {
                        target: pageRoot
                        function onGlanceChanged() {
                            glanceSwitch.checked = pageRoot.glance;
                        }
                    }
                    onToggled: pageRoot.setGlance(checked)
                }

                HorizontalSeparator {
                    width: parent.width
                    visible: pageRoot.glanceTimeoutShown
                }

                LabelAndSelector {
                    id: glanceTimeoutSelector
                    objectName: "glanceTimeoutSelector"
                    width: parent.width
                    visible: pageRoot.glanceTimeoutShown
                    enabled: pageRoot.glanceTimeoutShown
                    label: "Glance Timeout"
                    model: pageRoot.glanceTimeoutLabels
                    values: pageRoot.glanceTimeouts
                    value: pageRoot.glanceTimeout

                    onChosen: (seconds) => pageRoot.setGlanceTimeout(seconds)
                }
            }
        }

        // Empty, and so hidden, where neither is offered
        ExplanationText {
            text: pageRoot.screenOffExplanation
        }

        GroupBox {
            width: parent.width
            visible: pageRoot.einkAvailable

            title: "E Ink"

            Column {
                width: parent.width

                LabelAndSelector {
                    id: einkModeSelector
                    width: parent.width
                    label: "Refresh Speed"
                    model: pageRoot.einkModeLabels

                    currentIndex: pageRoot.einkModeIndex
                    Connections {
                        target: pageRoot
                        function onEinkModeIndexChanged() {
                            einkModeSelector.currentIndex = pageRoot.einkModeIndex;
                        }
                    }
                    onActivated: (index) => pageRoot.setEinkMode(pageRoot.einkModes[index].id)
                }

                HorizontalSeparator {
                    width: parent.width
                }

                Button {
                    text: "Refresh Screen Now"
                    LuneOSButton.mainColor: LuneOSButton.secondaryColor
                    onClicked: pageRoot.refreshEink()
                }
            }
        }

        ExplanationText {
            visible: pageRoot.einkAvailable
            text: pageRoot.einkModeDescription + " Refresh Screen Now clears " +
                  "the ghosting left behind by earlier screens."
        }

        GroupBox {
            width: parent.width

            Column {
                width: parent.width

                Button {
                    text: "Accessibility settings"
                    LuneOSButton.mainColor: LuneOSButton.secondaryColor
                    onClicked: pageRoot.openAccessibilitySettings()
                }
            }
        }

        ExplanationText {
            text: "Text and interface size are set there."
        }
    }

    /*
     * Bindings with LuneOS settings
     */
    function retrieveProperties() {

        // com.palm.display posts maximumBrightness to subscribers now, so follow
        // it rather than reading it once. The old assumption - that the shell's
        // device menu is the only other thing that moves these and does not run
        // at the same time as this page - does not hold: the system menu pulls
        // down over this page, and the ALS moves brightness on its own.
        //
        // timeout has no notifier yet, so it still only arrives in the first
        // reply. _handleGetDisplayProperties checks each field before using it,
        // so a push carrying only maximumBrightness is handled correctly.
        //
        // The Screen Off properties ride on the same subscription: the display
        // manager posts tapToWake, glance and glanceTimeout as they change, and
        // glanceSupported when the compositor turns the glance down, each in a
        // push of its own. One that does not know them leaves them out of the
        // reply, and the rows stay hidden.
        luna.subscribe("luna://com.palm.display/control/getProperty",
                       JSON.stringify({"properties": ["timeout", "maximumBrightness",
                                                      "tapToWakeSupported", "tapToWake",
                                                      "glanceSupported", "glance",
                                                      "glanceTimeout"],
                                       "subscribe": true}),
                       _handleGetDisplayProperties, _handleGetError);
    }

    function _handleGetPreferences(response) {
        if (response.hasOwnProperty("enableALS"))
            pageRoot.autoDim = response.enableALS;
        // Only a number is an angle. Anything else (a false from an older
        // store) is not locked: the int took it as 0, and the switch showed
        // a lock the shell does not keep.
        if (response.hasOwnProperty("rotationLock"))
            pageRoot.rotationLockAngle = typeof response.rotationLock === "number"
                    ? response.rotationLock : pageRoot.rotationUnlocked;
    }

    function _handleGetDisplayProperties(message) {
        if (!message || !message.payload)
            return;

        var response = JSON.parse(message.payload);
        if (response.hasOwnProperty("timeout"))
            pageRoot.displayTimeout = response.timeout;
        if (response.hasOwnProperty("maximumBrightness"))
            pageRoot.brightness = response.maximumBrightness;

        var reported = pageRoot._reportedDisplay;
        ["tapToWakeSupported", "tapToWake", "glanceSupported", "glance"].forEach(function (key) {
            if (response.hasOwnProperty(key))
                reported[key] = response[key] === true;
        });
        if (typeof response.glanceTimeout === "number" && response.glanceTimeout >= 0)
            reported.glanceTimeout = response.glanceTimeout;
        pageRoot._reportedDisplay = reported;

        for (var key in reported) {
            if (response.hasOwnProperty(key))
                pageRoot[key] = reported[key];
        }
    }

    // Push changes to LuneOS
    // SystemPreferences refuses to write before the first read, so a default
    // set from the page's own state cannot overwrite the user's setting
    function _setPreference(key, value) {
        prefs.set(key, value);
    }

    function _setDisplayProperty(key, value) {
        var params = {};
        params[key] = value;
        luna.call("luna://com.palm.display/control/setProperty", JSON.stringify(params),
                  _handleSetSuccess, _handleSetError);
    }

    // setProperty for a row that puts itself back when the display manager
    // turns the change down - which it answers with returnValue false, not as
    // a failed call - to the value it last reported.
    function _setDisplayPropertyOrRestore(key, value) {
        pageRoot[key] = value;
        var params = {};
        params[key] = value;
        luna.call("luna://com.palm.display/control/setProperty", JSON.stringify(params),
                  function (message) {
                      var response = message && message.payload ? JSON.parse(message.payload) : {};
                      if (response.returnValue !== true) {
                          pageRoot._restoreDisplayProperty(key);
                          pageRoot._handleSetError(JSON.stringify(response));
                      }
                  },
                  function (message) {
                      pageRoot._restoreDisplayProperty(key);
                      pageRoot._handleSetError(message);
                  });
    }

    function _restoreDisplayProperty(key) {
        if (pageRoot._reportedDisplay.hasOwnProperty(key))
            pageRoot[key] = pageRoot._reportedDisplay[key];
    }

    function setTapToWake(on) {
        _setDisplayPropertyOrRestore("tapToWake", on);
    }

    function setGlance(on) {
        _setDisplayPropertyOrRestore("glance", on);
    }

    function setGlanceTimeout(seconds) {
        _setDisplayPropertyOrRestore("glanceTimeout", seconds);
    }

    function applyBrightness(value) {
        pageRoot.brightness = value;
        _setDisplayProperty("maximumBrightness", Math.round(value));
    }

    function setDisplayTimeout(seconds) {
        pageRoot.displayTimeout = seconds;
        _setDisplayProperty("timeout", seconds);
    }

    function setAutoDim(on) {
        pageRoot.autoDim = on;
        _setPreference("enableALS", on);
    }

    function setRotationLocked(locked) {
        // 0 rather than a guessed orientation: see the file header - the shell
        // freezes at whatever is on screen and only reads this as a yes or no.
        pageRoot.rotationLockAngle = locked ? 0 : pageRoot.rotationUnlocked;
        _setPreference("rotationLock", pageRoot.rotationLockAngle);
    }

    /*
     * E Ink. A failed subscribe is the normal answer on every non-E Ink device
     * - there is no service to reach - so it is not logged as an error: the
     * group simply stays hidden.
     */
    function subscribeEink() {
        luna.subscribe("luna://org.webosports.service.eink/getStatus",
                       JSON.stringify({"subscribe": true}),
                       _handleEinkStatus, _handleEinkUnavailable);
    }

    function _handleEinkStatus(message) {
        if (!message || !message.payload)
            return;

        var response = JSON.parse(message.payload);
        if (!response.returnValue) {
            _handleEinkUnavailable(message);
            return;
        }

        if (response.hasOwnProperty("modes"))
            pageRoot.einkModes = response.modes;
        if (response.hasOwnProperty("mode"))
            pageRoot.einkMode = response.mode;
        pageRoot.einkAvailable = response.available === true;
    }

    function _handleEinkUnavailable(message) {
        pageRoot.einkAvailable = false;
    }

    function setEinkMode(id) {
        pageRoot.einkMode = id;
        luna.call("luna://org.webosports.service.eink/setMode",
                  JSON.stringify({"mode": id}),
                  _handleSetSuccess, _handleSetError);
    }

    function refreshEink() {
        luna.call("luna://org.webosports.service.eink/refresh", "{}",
                  _handleSetSuccess, _handleSetError);
    }

    // Each settings category is its own launchable application on the device.
    function openAccessibilitySettings() {
        launcher.launch("org.webosports.app.settings.accessibility", null, undefined, _handleSetError);
    }
}
