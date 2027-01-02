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

// Theme specific properties
import QtQuick.Controls.LuneOS 2.0
// Units & font sizes
import LunaNext.Common 0.1

import "../Common"
import LuneOS.Forms 1.0
import LuneOS.System 1.0

/*
 * Text Assist, after the webOS 3.0.5 app of the same name
 * (com.palm.app.textassist).
 *
 * Same shape as the original: a Text Correction group of switches, a button
 * into the user dictionary, and an Input Method group underneath.
 *
 * What moved, and why:
 *  - the switches were x_palm_textinput (spellChecking / grammarChecking /
 *    shortcutChecking). LuneOS's keyboard is the Ubuntu Touch one, and it
 *    reads a "keyboard" preference object instead, with its own
 *    autoCapitalization, autoCorrection, spellChecking and predictiveText.
 *    Those are the switches here, so each one moves something the keyboard
 *    actually reads. Predictive Text and Spell Checking are new rows: the
 *    keyboard has them and nothing on the device could turn them on.
 *  - "Double Space For Period" was a webOS virtual keyboard behaviour
 *    (spaces2period). LuneOS's own keys do not have it; the Pre Keyboard does,
 *    so it is back as one of the Pre Keyboard's switches.
 *  - the correction alert selector (System Sound / Vibrate / Mute) is gone
 *    with the com.palm.audio TextEntryCorrectionHapticPolicy it set. Key
 *    press feedback lives on the Sounds & Ringtones page, and on a phone
 *    also here as the Pre Keyboard's Sound on Keys, beside Vibrate on Keys
 *    as the Android Pre Keyboard has them: the same keyPressFeedback.
 *  - the Input Method group offered other input methods to switch between.
 *    There is one keyboard on LuneOS, so the group holds what that keyboard
 *    can actually be told: its layout and its size.
 *
 * The user dictionary is stored in db8 under this app's own kinds - that is
 * what this page and its popup read and write, and it is also, now, what
 * the keyboard itself reads: webos-keyboard's SpellChecker
 * (plugins/westernsupport/spellchecker.cpp) and presage's Db8Predictor
 * (meta-webos-ports' presage recipe) both hold a standing db8 subscription
 * of their own on org.webosports.app.settings.dictionary:1 rather than
 * reading a file this page would otherwise have to keep in sync. db8 is the
 * only place a word gets added or removed, by any of the three - this page,
 * the keyboard's own long-press "add to dictionary", or a db8 restore
 * (which always ends in a reboot on this platform, so the standing
 * subscriptions above just pick the restored list back up).
 */
BasePage {
    id: pageRoot

    readonly property string wordsKind: "org.webosports.app.settings.dictionary:1"
    readonly property string shortcutsKind: "org.webosports.app.settings.shortcuts:1"

    property bool autoCapitalization: true
    property bool autoCorrection: true
    property bool spellChecking: true
    property bool predictiveText: true
    property string keyboardLayout: "LuneOS"
    property string keyboardSize: "M"
    //! The key click sound, stored as the keyboard's keyPressFeedback (the name the keyboard and Sounds & Alerts' Keyboard Clicks read). Off when unset, as the keyboard reads it.
    property bool keyPressSoundFeedback: false
    //! A physical keyboard's Shift: one tap capitalises the next letter. On when unset, as the keyboard reads it.
    property bool stickyShift: true

    /*
     * The physical keyboard, from com.webos.service.ime rather than the
     * systemservice preferences above. It is not a preference: whether one is
     * attached is a fact about the hardware, and the input method is what knows
     * it - see MImHwKeyboardTracker.
     */
    property bool hardwareKeyboardPresent: false
    property bool hardwareKeyboardSlider: false
    //! What the layout is taken to be, after everything has had its say.
    property string hardwareKeyboardLayout: ""
    //! What has been set here, as opposed to worked out. Empty means automatic.
    property string hardwareKeyboardLayoutOverride: ""
    property bool telephoneKeypadCounts: false
    property bool onScreenKeyboardForced: false

    /*
     * The layouts legacy named, from the com.palm.properties.KEYoBRD token that
     * luna-sysmgr-common's DeviceInfo.cpp mapped into
     * PalmSystem.deviceInfo.keyboardType - plus an Automatic entry, which is the
     * empty override and what almost every device should be on.
     */
    readonly property var hwLayoutValues: ["", "QWERTY", "QWERTZ", "AZERTY",
                                           "AZERTY_FR", "QWERTZ_DE"]

    /*
     * The first entry names what was worked out, so choosing Automatic does not
     * hide the answer - "Automatic (QWERTY)" says both what is in force and
     * where it came from. Empty or "Unknown" means nothing identified the
     * keyboard, which is the ordinary case for one plugged in over USB: its
     * layout lives in the compositor's xkb keymap and nothing here can see it.
     */
    readonly property var hwLayoutLabels: [
        pageRoot.hardwareKeyboardLayout !== ""
            && pageRoot.hardwareKeyboardLayout !== "Unknown"
            ? "Automatic (" + pageRoot.hardwareKeyboardLayout + ")"
            : "Automatic",
        "QWERTY", "QWERTZ", "AZERTY", "AZERTY (French)", "QWERTZ (German)"]

    // Kept whole: keyPressFeedback, enabledLanguages and activeLanguage in
    // here belong to other pages, and writing the object back without them
    // would wipe them.
    property var keyboardPrefs: ({})
    readonly property bool prefsLoaded: systemPrefs.loaded

    property var words: []
    property var shortcuts: []

    // The tablet layouts webos-keyboard accepts; a language with no file for
    // one falls back to the stock layout. The Pre look (orange or white) is
    // the phone's only, as its Style below, so it is not one of these.
    readonly property var layoutValues: ["LuneOS", "Dvorak", "Thumb"]

    /*
     * A phone gets the Pre Keyboard (webos-keyboard src/pre), a tablet keeps
     * the LuneOS keys. The keyboard decides that from the same setting
     * (its UI.formFactor), so this page and the keyboard always agree. On a
     * phone the Layout row would move nothing, so it goes and the Pre
     * Keyboard's own Style takes its place; Size is the Pre Keyboard's height
     * there (Extra small and Small are both its Small).
     */
    readonly property bool phone: !Settings.tabletUi

    /*
     * The Pre Keyboard's settings: the "pre" object inside the keyboard
     * preference, which the keyboard reads and also writes (the style and Hold
     * for More can be switched from the keys). Everything about words and
     * languages is LuneOS's own, set by the rows and pages it always was.
     */
    property var pre: ({})


    function preFlag(key, fallback) {
        return pageRoot.pre.hasOwnProperty(key) ? pageRoot.pre[key] === true : fallback;
    }
    //! The Pre Keyboard's deleted words, as [{ language, word }], by language then word.
    function preDeletedWords() {
        var out = [];
        var removed = pageRoot.pre.removed || {};
        var languages = Object.keys(removed).sort();
        for (var i = 0; i < languages.length; ++i) {
            var words = (removed[languages[i]] || []).slice().sort();
            for (var j = 0; j < words.length; ++j)
                out.push({ "language": languages[i], "word": words[j] });
        }
        return out;
    }

    //! A deleted word offered and corrected to again in [language].
    function putBackPreWord(language, word) {
        var removed = {};
        var had = pageRoot.pre.removed || {};
        for (var l in had) {
            var list = had[l].filter(function (w) { return !(l === language && w === word); });
            if (list.length > 0)
                removed[l] = list;
        }
        pageRoot.setPreSetting("removed", removed);
    }

    //! Vibrate on Keys' strength as an index: 0 Light, 1 Firmer (also when unset, as the keyboard has it), 2 Strong.
    function preLevel() {
        var level = pageRoot.pre.vibrateLevel;
        return typeof level === "number" ? Math.max(0, Math.min(2, Math.round(level) - 1)) : 1;
    }
    readonly property var sizeValues: ["XS", "S", "M", "L"]
    readonly property var sizeLabels: ["Extra small", "Small", "Medium", "Large"]

    Component.onCompleted: {
        retrieveKeyboardStatus();
        ensureDictionaryKinds();
    }

    function _indexOf(values, value, fallback) {
        var at = values.indexOf(value);
        return at >= 0 ? at : fallback;
    }

    SettingsPageContent {
        GroupBox {
            width: parent.width
            title: "Text Correction"

            Column {
                width: parent.width

                LabelAndSwitch {
                    id: autoCapSwitch
                    label: "Auto-Capitalization"

                    checked: pageRoot.autoCapitalization
                    Connections {
                        target: pageRoot
                        function onAutoCapitalizationChanged() {
                            autoCapSwitch.checked = pageRoot.autoCapitalization;
                        }
                    }
                    onToggled: pageRoot.setKeyboardPreference("autoCapitalization", checked)
                }

                HorizontalSeparator {
                    width: parent.width
                }

                LabelAndSwitch {
                    id: autoCorrectSwitch
                    label: "Auto-Correction"

                    checked: pageRoot.autoCorrection
                    Connections {
                        target: pageRoot
                        function onAutoCorrectionChanged() {
                            autoCorrectSwitch.checked = pageRoot.autoCorrection;
                        }
                    }
                    onToggled: pageRoot.setKeyboardPreference("autoCorrection", checked)
                }

                HorizontalSeparator {
                    width: parent.width
                }

                LabelAndSwitch {
                    id: spellCheckSwitch
                    label: "Spell Checking"

                    checked: pageRoot.spellChecking
                    Connections {
                        target: pageRoot
                        function onSpellCheckingChanged() {
                            spellCheckSwitch.checked = pageRoot.spellChecking;
                        }
                    }
                    onToggled: pageRoot.setKeyboardPreference("spellChecking", checked)
                }

                HorizontalSeparator {
                    width: parent.width
                }

                LabelAndSwitch {
                    id: predictiveSwitch
                    label: "Predictive Text"

                    checked: pageRoot.predictiveText
                    Connections {
                        target: pageRoot
                        function onPredictiveTextChanged() {
                            predictiveSwitch.checked = pageRoot.predictiveText;
                        }
                    }
                    onToggled: pageRoot.setKeyboardPreference("predictiveText", checked)
                }
            }
        }

        ExplanationText {
            text: "Auto-correction fixes a word as you finish it. Spell checking " +
                  "only underlines it. Predictive text offers the next word above " +
                  "the keyboard."
        }

        Button {
            width: parent.width
            text: "Edit User Dictionary"
            onClicked: dictionaryPopup.open()
        }

        GroupBox {
            width: parent.width
            title: "Keyboard"
            // Size is both keyboards': the Pre Keyboard's height on a phone.

            Column {
                width: parent.width

                // The layouts are the LuneOS keys'; a phone has the Pre Keyboard.
                LabelAndSelector {
                    id: layoutSelector
                    visible: !pageRoot.phone
                    width: parent.width
                    label: "Layout"
                    model: pageRoot.layoutValues

                    currentIndex: pageRoot._indexOf(pageRoot.layoutValues,
                                                    pageRoot.keyboardLayout, 0)
                    Connections {
                        target: pageRoot
                        function onKeyboardLayoutChanged() {
                            layoutSelector.currentIndex =
                                pageRoot._indexOf(pageRoot.layoutValues,
                                                  pageRoot.keyboardLayout, 0);
                        }
                    }
                    onActivated: (index) => pageRoot.setKeyboardPreference(
                                     "keyboardLayout", pageRoot.layoutValues[index])
                }

                HorizontalSeparator {
                    visible: !pageRoot.phone
                    width: parent.width
                }

                LabelAndSelector {
                    id: sizeSelector
                    width: parent.width
                    label: "Size"
                    model: pageRoot.sizeLabels

                    currentIndex: pageRoot._indexOf(pageRoot.sizeValues,
                                                    pageRoot.keyboardSize, 2)
                    Connections {
                        target: pageRoot
                        function onKeyboardSizeChanged() {
                            sizeSelector.currentIndex =
                                pageRoot._indexOf(pageRoot.sizeValues,
                                                  pageRoot.keyboardSize, 2);
                        }
                    }
                    onActivated: (index) => pageRoot.setKeyboardPreference(
                                     "keyboardSize", pageRoot.sizeValues[index])
                }
            }
        }


        /*
         * The Pre Keyboard: the settings it reads from the "pre" object.
         * Corrections, suggestions and key sounds are the Text Correction rows
         * above and the Sounds page, as for the LuneOS keys.
         */
        GroupBox {
            width: parent.width
            title: "Pre Keyboard"
            visible: pageRoot.phone

            Column {
                width: parent.width

                LabelAndSelector {
                    id: preStyleSelector
                    width: parent.width
                    label: "Style"
                    model: ["Orange", "White"]
                    currentIndex: pageRoot.pre.style === "white" ? 1 : 0
                    // Also switched from the keys (hold the globe): follow it.
                    Connections {
                        target: pageRoot
                        function onPreChanged() {
                            preStyleSelector.currentIndex = pageRoot.pre.style === "white" ? 1 : 0;
                        }
                    }
                    onActivated: (index) => pageRoot.setPreSetting("style", index === 1 ? "white" : "orange")
                }

                /*
                 * The digits in a row of their own above the letters (and the
                 * Sym page's in the same place); with it on, the digits printed
                 * on the letters may be left off.
                 */
                Repeater {
                    model: [
                        { key: "numberRow", label: "Number Row", on: false, shown: true },
                        { key: "hideKeyDigits", label: "Hide Digits on Letters", on: false, shown: false }
                    ]

                    delegate: Column {
                        width: parent.width
                        visible: modelData.shown || pageRoot.preFlag("numberRow", false)

                        HorizontalSeparator { width: parent.width }

                        LabelAndSwitch {
                            id: numberSwitch
                            label: modelData.label
                            checked: pageRoot.preFlag(modelData.key, modelData.on)
                            onToggled: pageRoot.setPreSetting(modelData.key, checked)
                            Connections {
                                target: pageRoot
                                function onPreChanged() {
                                    numberSwitch.checked = pageRoot.preFlag(modelData.key, modelData.on);
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: [
                        { key: "swipe", label: "Swipe to Type", on: true },
                        { key: "doubleSpacePeriod", label: "Double Space for Period", on: true },
                        { key: "emojiSuggestions", label: "Emoji Suggestions", on: false },
                        { key: "holdForMore", label: "Hold for More", on: false },
                        { key: "followShift", label: "Small Letters Until Shift", on: true },
                        { key: "vibrate", label: "Vibrate on Keys", on: true }
                    ]

                    delegate: Column {
                        width: parent.width

                        HorizontalSeparator { width: parent.width }

                        LabelAndSwitch {
                            id: preSwitch
                            label: modelData.label
                            checked: pageRoot.preFlag(modelData.key, modelData.on)
                            onToggled: pageRoot.setPreSetting(modelData.key, checked)
                            // Hold for More is also switched from the keys (hold the orange key).
                            Connections {
                                target: pageRoot
                                function onPreChanged() {
                                    preSwitch.checked = pageRoot.preFlag(modelData.key, modelData.on);
                                }
                            }
                        }
                    }
                }

                // How strong Vibrate on Keys is: a longer buzz for each step.
                Column {
                    width: parent.width
                    visible: pageRoot.preFlag("vibrate", true)

                    HorizontalSeparator { width: parent.width }

                    LabelAndSelector {
                        id: preVibrateSelector
                        width: parent.width
                        label: "Vibration Strength"
                        model: ["Light", "Firmer", "Strong"]
                        currentIndex: pageRoot.preLevel()
                        Connections {
                            target: pageRoot
                            function onPreChanged() { preVibrateSelector.currentIndex = pageRoot.preLevel(); }
                        }
                        onActivated: (index) => pageRoot.setPreSetting("vibrateLevel", index + 1)
                    }
                }

                /*
                 * A click as each key goes down: the keyboard's own setting
                 * (keyPressFeedback), shared with the LuneOS keys and with
                 * Sounds & Alerts' Keyboard Clicks, so either page turns it on.
                 */
                Column {
                    width: parent.width

                    HorizontalSeparator { width: parent.width }

                    LabelAndSwitch {
                        id: soundSwitch
                        objectName: "soundOnKeys"
                        label: "Sound on Keys"
                        checked: pageRoot.keyPressSoundFeedback
                        Connections {
                            target: pageRoot
                            function onKeyPressSoundFeedbackChanged() { soundSwitch.checked = pageRoot.keyPressSoundFeedback; }
                        }
                        onToggled: pageRoot.setKeyboardPreference("keyPressFeedback", checked)
                    }
                }

                /*
                 * Words of the dictionaries the owner deleted, by holding them
                 * in the bar ("Delete from dictionary?"): never offered or
                 * corrected to in that language. Put back, they are again.
                 */
                Column {
                    width: parent.width
                    visible: pageRoot.preDeletedWords().length > 0

                    HorizontalSeparator { width: parent.width }

                    Label {
                        width: parent.width
                        topPadding: Units.gu(1)
                        leftPadding: Units.gu(1)
                        text: "Deleted Words"
                        font.weight: Font.Bold
                    }

                    Repeater {
                        model: pageRoot.preDeletedWords()

                        delegate: Item {
                            width: parent.width
                            height: Units.enyoPx(44)

                            Label {
                                anchors.left: parent.left
                                anchors.leftMargin: Units.gu(1)
                                anchors.right: putBack.left
                                anchors.rightMargin: Units.gu(1)
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: modelData.word + "  (" + modelData.language + ")"
                            }

                            Button {
                                id: putBack
                                anchors.right: parent.right
                                anchors.rightMargin: Units.gu(1)
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Put Back"
                                onClicked: pageRoot.putBackPreWord(modelData.language, modelData.word)
                            }
                        }
                    }
                }
            }
        }

        ExplanationText {
            visible: pageRoot.phone
            text: "The Palm Pre's keyboard, key for key, on LuneOS's own words: the "
                  + "Text Correction switches and the user dictionary above apply to it. "
                  + "The bar above the keys offers words as you type; the middle one is "
                  + "what space types. Hold a word there to add it to the dictionary, or "
                  + "to delete one the dictionary knows; Deleted Words puts it back. "
                  + "Swipe to Type: draw a finger across a word's letters and lift; the "
                  + "word goes in, with the next likeliest beside it in the bar. A period "
                  + "brings its own space, and a comma or a period typed after a space goes "
                  + "against the word. "
                  + "Hold for More puts accents and extra symbols under a "
                  + "long press (hold the orange key to switch it). Small Letters Until "
                  + "Shift prints the keys in small letters, capitals only while Shift is "
                  + "on; off, they are always capitals, as on the Pre. Number and phone "
                  + "fields show only the keys they take. Hold the space bar and slide to "
                  + "move the cursor; hold it still and let go for the languages, or flick "
                  + "it left or right for the next one. Hold the globe on the Sym page to "
                  + "switch styles."
        }

        /*
         * Only where there is one. On a device with no physical keyboard every
         * row here would describe something that is not there, and the switch
         * would turn off a keyboard that is the only way to type.
         */
        GroupBox {
            width: parent.width
            title: "Hardware Keyboard"
            visible: pageRoot.hardwareKeyboardPresent

            Column {
                width: parent.width

                LabelAndSelector {
                    id: hwLayoutSelector
                    width: parent.width
                    label: "Layout"
                    model: pageRoot.hwLayoutLabels

                    currentIndex: pageRoot._indexOf(pageRoot.hwLayoutValues,
                                                    pageRoot.hardwareKeyboardLayoutOverride, 0)
                    Connections {
                        target: pageRoot
                        function onHardwareKeyboardLayoutOverrideChanged() {
                            hwLayoutSelector.currentIndex =
                                pageRoot._indexOf(pageRoot.hwLayoutValues,
                                                  pageRoot.hardwareKeyboardLayoutOverride, 0);
                        }
                    }
                    onActivated: (index) => pageRoot.setHardwareKeyboardLayout(
                                     pageRoot.hwLayoutValues[index])
                }

                HorizontalSeparator {
                    width: parent.width
                }

                /*
                 * Only worth offering where a keypad is what is attached. On a
                 * QWERTY this decides nothing, and it reads as a question about
                 * a keyboard the device does not have.
                 */
                LabelAndSwitch {
                    id: keypadCountsSwitch
                    label: "Type on the Keypad"
                    visible: pageRoot.hardwareKeyboardLayout === ""
                             || pageRoot.hardwareKeyboardLayout === "Unknown"

                    checked: pageRoot.telephoneKeypadCounts
                    Connections {
                        target: pageRoot
                        function onTelephoneKeypadCountsChanged() {
                            keypadCountsSwitch.checked = pageRoot.telephoneKeypadCounts;
                        }
                    }
                    onToggled: pageRoot.setTelephoneKeypadCounts(checked)
                }

                HorizontalSeparator {
                    width: parent.width
                    visible: keypadCountsSwitch.visible
                }

                LabelAndSwitch {
                    id: onScreenKeyboardSwitch
                    label: "On-Screen Keyboard"

                    checked: pageRoot.onScreenKeyboardForced
                    Connections {
                        target: pageRoot
                        function onOnScreenKeyboardForcedChanged() {
                            onScreenKeyboardSwitch.checked = pageRoot.onScreenKeyboardForced;
                        }
                    }
                    onToggled: pageRoot.setOnScreenKeyboardForced(checked)
                }

                HorizontalSeparator {
                    width: parent.width
                    visible: stickyShiftSwitch.visible
                }

                /*
                 * A keyboard's own Shift, so not where a keypad is all there
                 * is: the same test as Type on the Keypad, the other way round.
                 * This one is a preference - the keyboard reads stickyShift
                 * from the same object as the switches at the top.
                 */
                LabelAndSwitch {
                    id: stickyShiftSwitch
                    objectName: "stickyShiftSwitch"
                    label: "Sticky Shift"
                    visible: !keypadCountsSwitch.visible

                    checked: pageRoot.stickyShift
                    Connections {
                        target: pageRoot
                        function onStickyShiftChanged() {
                            stickyShiftSwitch.checked = pageRoot.stickyShift;
                        }
                    }
                    onToggled: pageRoot.setKeyboardPreference("stickyShift", checked)
                }
            }
        }

        ExplanationText {
            visible: keypadCountsSwitch.visible
            text: "A keypad has the digits and none of the letters. Turn this on to"
                  + " type words on it by pressing a key repeatedly; leave it off"
                  + " and the on-screen keyboard stays."
        }

        ExplanationText {
            visible: pageRoot.hardwareKeyboardPresent
            text: pageRoot.hardwareKeyboardSlider
                  ? "The on-screen keyboard stays out of the way while the keyboard"
                    + " is open. Turn it on to reach characters the keys do not have."
                  : "The on-screen keyboard stays out of the way while a physical"
                    + " keyboard is attached. Turn it on to reach characters the keys"
                    + " do not have. The suggestion strip is shown either way."
        }

        ExplanationText {
            visible: pageRoot.hardwareKeyboardPresent && stickyShiftSwitch.visible
            text: "With Sticky Shift, one press of Shift makes the next letter a"
                  + " capital. Shift twice is Caps Lock either way."
        }

        ExplanationText {
            text: "Which languages the keyboard offers is set under Regional Settings."
        }
    }

    DictionaryPopup {
        id: dictionaryPopup

        words: pageRoot.words
        shortcuts: pageRoot.shortcuts

        onAddWordRequested: (word) => pageRoot.addWord(word)
        onRemoveWordRequested: (id) => pageRoot.removeEntry(id)
        onAddShortcutRequested: (shortcut, substitution) =>
                                    pageRoot.addShortcut(shortcut, substitution)
        onRemoveShortcutRequested: (id) => pageRoot.removeEntry(id)
    }

    /*
     * Keyboard preferences
     */
    SystemPreferences {
        id: systemPrefs
        clientName: appId
        keys: ["keyboard"]
        onUpdated: (response) => pageRoot._handleGetPreferences(response)
    }

    function _handleGetPreferences(response) {
        if (!response.hasOwnProperty("keyboard"))
            return;

        var keyboardValue = response.keyboard;
        // Written as an object, but a JSON string is what the old apps left
        // behind, so take either.
        if (typeof keyboardValue === "string") {
            try {
                keyboardValue = JSON.parse(keyboardValue);
            } catch (e) {
                console.warn("Cannot parse the keyboard preferences: " + e);
                keyboardValue = {};
            }
        }

        pageRoot.keyboardPrefs = keyboardValue || {};

        if (pageRoot.keyboardPrefs.hasOwnProperty("autoCapitalization"))
            pageRoot.autoCapitalization = pageRoot.keyboardPrefs.autoCapitalization;
        if (pageRoot.keyboardPrefs.hasOwnProperty("autoCorrection"))
            pageRoot.autoCorrection = pageRoot.keyboardPrefs.autoCorrection;
        if (pageRoot.keyboardPrefs.hasOwnProperty("spellChecking"))
            pageRoot.spellChecking = pageRoot.keyboardPrefs.spellChecking;
        if (pageRoot.keyboardPrefs.hasOwnProperty("predictiveText"))
            pageRoot.predictiveText = pageRoot.keyboardPrefs.predictiveText;
        if (pageRoot.keyboardPrefs.hasOwnProperty("keyboardLayout"))
            pageRoot.keyboardLayout = pageRoot.keyboardPrefs.keyboardLayout;
        if (pageRoot.keyboardPrefs.hasOwnProperty("keyboardSize"))
            pageRoot.keyboardSize = pageRoot.keyboardPrefs.keyboardSize;
        pageRoot.keyPressSoundFeedback = pageRoot.keyboardPrefs.keyPressFeedback === true;
        pageRoot.stickyShift = pageRoot.keyboardPrefs.stickyShift !== false;
        pageRoot.pre = pageRoot.keyboardPrefs.pre || {};

    }

    function setKeyboardPreference(key, value) {
        if (!pageRoot.prefsLoaded) {
            console.log("Trying to set preferences before reading them first: ignoring.");
            return;
        }

        if (key === "autoCapitalization")
            pageRoot.autoCapitalization = value;
        else if (key === "autoCorrection")
            pageRoot.autoCorrection = value;
        else if (key === "spellChecking")
            pageRoot.spellChecking = value;
        else if (key === "predictiveText")
            pageRoot.predictiveText = value;
        else if (key === "keyboardLayout")
            pageRoot.keyboardLayout = value;
        else if (key === "keyboardSize")
            pageRoot.keyboardSize = value;
        else if (key === "keyPressFeedback")
            pageRoot.keyPressSoundFeedback = value;
        else if (key === "stickyShift")
            pageRoot.stickyShift = value;

        var prefs = {};
        for (var existing in pageRoot.keyboardPrefs)
            prefs[existing] = pageRoot.keyboardPrefs[existing];
        prefs[key] = value;
        pageRoot.keyboardPrefs = prefs;

        systemPrefs.set("keyboard", prefs);
    }

    /*
     * The Pre Keyboard's settings, in the "pre" object. Copied whole and written
     * back whole, as the keyboard object is: the keyboard keeps the recent
     * emoji in there too.
     */
    function setPreSetting(key, value) {
        var pre = {};
        for (var existing in pageRoot.pre)
            pre[existing] = pageRoot.pre[existing];
        pre[key] = value;
        pageRoot.pre = pre;
        pageRoot.setKeyboardPreference("pre", pre);
    }

    /*
     * The physical keyboard
     *
     * com.webos.service.ime is started on demand, so failing to reach it is
     * ordinary rather than broken - the group simply stays hidden, which is the
     * right answer for a device with no physical keyboard anyway.
     */
    function retrieveKeyboardStatus() {
        luna.subscribe("luna://com.webos.service.ime/getKeyboardStatus",
                       JSON.stringify({"subscribe": true}),
                       _handleKeyboardStatus, _handleKeyboardStatusError);
    }

    function _handleKeyboardStatus(message) {
        if (!message || !message.payload)
            return;

        var response = JSON.parse(message.payload);

        // A refused call arrives here rather than at the error handler, carrying
        // returnValue false - so it has to be read, or a denial looks like
        // silence and the group just never appears.
        if (!response.returnValue)
            return;

        if (response.hardwareKeyboard !== undefined) {
            pageRoot.hardwareKeyboardPresent = response.hardwareKeyboard.present === true;
            pageRoot.hardwareKeyboardSlider = response.hardwareKeyboard.slider === true;
            pageRoot.hardwareKeyboardLayout = response.hardwareKeyboard.layout !== undefined
                                              ? response.hardwareKeyboard.layout : "";
            pageRoot.hardwareKeyboardLayoutOverride =
                response.hardwareKeyboard.layoutOverride !== undefined
                    ? response.hardwareKeyboard.layoutOverride : "";
            pageRoot.telephoneKeypadCounts = response.hardwareKeyboard.keypadCounts === true;
        }

        if (response.onScreenKeyboardForced !== undefined)
            pageRoot.onScreenKeyboardForced = response.onScreenKeyboardForced === true;
    }

    function _handleKeyboardStatusError(message) {
        console.warn("Cannot reach the input method: " + message);
    }

    function setHardwareKeyboardLayout(layout) {
        luna.call("luna://com.webos.service.ime/setHardwareKeyboardLayout",
                  JSON.stringify({"layout": layout}),
                  _handleSetSuccess, _handleSetError);
    }

    function setTelephoneKeypadCounts(counts) {
        luna.call("luna://com.webos.service.ime/setTelephoneKeypadCounts",
                  JSON.stringify({"counts": counts}),
                  _handleSetSuccess, _handleSetError);
    }

    function setOnScreenKeyboardForced(forced) {
        // Not set locally first: the switch follows the subscription, so what it
        // shows is what the input method actually did rather than what was asked.
        luna.call("luna://com.webos.service.ime/setOnScreenKeyboardForced",
                  JSON.stringify({"forced": forced}),
                  _handleSetSuccess, _handleSetError);
    }

    /*
     * The user dictionary, in db8
     *
     * Two kinds of our own rather than one with a type field: they are
     * different shapes, and a shortcut has to be found by what you typed.
     */
    function ensureDictionaryKinds() {
        _putKind(wordsKind, [{"name": "word", "props": [{"name": "word"}]}],
                 function(message) { _grantWordsPermissions(); _loadWords(message); });
        _putKind(shortcutsKind, [{"name": "shortcut", "props": [{"name": "shortcut"}]}],
                 _loadShortcuts);
    }

    function _grantWordsPermissions() {
        // db8 kinds are owner-only by default (see putKind above) - Db8Predictor
        // (presage) and SpellChecker (webos-keyboard) read, and the keyboard
        // long-press add-to-dictionary also writes, this kind directly from
        // MaliitServer under their own LS2 identities. Without this grant every
        // com.palm.db call they make comes back permission denied even though
        // role.json already allows them onto the bus - that is a separate check.
        luna.call("luna://com.palm.db/putPermissions",
                  JSON.stringify({"permissions": [
                      {"type": "db.kind", "object": wordsKind,
                       "caller": "org.webosports.presage.dictionary",
                       "operations": {"read": "allow"}},
                      {"type": "db.kind", "object": wordsKind,
                       "caller": "org.webosports.keyboard.dictionary",
                       "operations": {"read": "allow", "create": "allow"}}
                  ]}),
                  function() {},
                  function(message) { console.log("putPermissions " + wordsKind + ": " + message); });
    }

    function _putKind(kind, indexes, onDone) {
        // "sync": true is what db8's own dump() filters on when the backup
        // service calls com.palm.db/internal/preBackup - the same flag
        // luna-next-cardshell's launcher kinds use (see BackupManager.cpp's
        // header comment in luna-sysmgr). The kind travels with the
        // database automatically; nothing else has to know this exists.
        luna.call("luna://com.palm.db/putKind",
                  JSON.stringify({"id": kind, "owner": appId, "indexes": indexes,
                                  "sync": true}),
                  onDone,
                  // Already registered is the usual answer here, and it is not
                  // a problem: read the list either way.
                  function(message) {
                      console.log("putKind " + kind + ": " + message);
                      onDone(null);
                  });
    }

    function _loadWords(message) {
        luna.call("luna://com.palm.db/find",
                  JSON.stringify({"query": {"from": pageRoot.wordsKind, "orderBy": "word"}}),
                  _handleWords, _handleGetError);
    }

    function _loadShortcuts(message) {
        luna.call("luna://com.palm.db/find",
                  JSON.stringify({"query": {"from": pageRoot.shortcutsKind,
                                            "orderBy": "shortcut"}}),
                  _handleShortcuts, _handleGetError);
    }

    function _handleWords(message) {
        if (!message || !message.payload)
            return;

        var response = JSON.parse(message.payload);
        pageRoot.words = response.results !== undefined ? response.results : [];
    }

    function _handleShortcuts(message) {
        if (!message || !message.payload)
            return;

        var response = JSON.parse(message.payload);
        pageRoot.shortcuts = response.results !== undefined ? response.results : [];
    }

    function addWord(word) {
        luna.call("luna://com.palm.db/put",
                  JSON.stringify({"objects": [{"_kind": pageRoot.wordsKind, "word": word}]}),
                  _loadWords, _handleSetError);
    }

    function addShortcut(shortcut, substitution) {
        luna.call("luna://com.palm.db/put",
                  JSON.stringify({"objects": [{"_kind": pageRoot.shortcutsKind,
                                               "shortcut": shortcut,
                                               "substitution": substitution}]}),
                  _loadShortcuts, _handleSetError);
    }

    function removeEntry(id) {
        luna.call("luna://com.palm.db/del", JSON.stringify({"ids": [id]}),
                  _handleEntryRemoved, _handleSetError);
    }

    function _handleEntryRemoved(message) {
        // Which list it came out of is not worth working out; both are short.
        _loadWords(message);
        _loadShortcuts(message);
    }
}
