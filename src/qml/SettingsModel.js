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
 * The one list of settings categories, shared by both ways the app is shipped:
 *
 *  - As separate per-category apps (the default): each org.webosports.app.-
 *    settings.<category> runs GenericCategoryWindow, which looks its own appId
 *    up in categoryMap() and shows that single page.
 *
 *  - As one unified app (org.webosports.app.settings, enabled through the
 *    "unifiedSettingsApp" tweak): SettingsMainWindow lists every category here,
 *    grouped by section and in this order, and opens the one that is picked.
 *
 * Keep each new entry in its section, in alphabetical order by title, and give
 * it a matching appinfo.<category>.json in data/ and a line in data/-
 * CMakeLists.txt. "dev" marks a category that belongs only to the desktop test
 * harness (src/qml/main.qml), not to the shipped unified drawer. "optional"
 * marks one that only some devices have the hardware for. Its app is either a
 * package of its own, left out of the image elsewhere (PACKAGES in meta-webos-
 * ports' org.webosports.app.settings-qml.bb: keep the two lists in step), or,
 * as Buttons, hidden by luneos-device-config ("visible": false).
 */
var categories = [
    // Connectivity
    { appId: "org.webosports.app.settings.bluetooth",       section: "Connectivity", title: "Bluetooth",           source: "Connectivity/BluetoothPage.qml",       icon: "images/icons/icon-bluetooth.png" },
    { appId: "org.webosports.app.settings.cellbroadcast",   section: "Connectivity", title: "Emergency Broadcast", source: "Connectivity/CellBroadcastPage.qml",    icon: "images/icons/icon-cellbroadcast.png", optional: true },
    { appId: "org.webosports.app.settings.esim",            section: "Connectivity", title: "eSIM",                source: "Connectivity/EsimPage.qml",            icon: "images/icons/icon-esim.png", optional: true },
    { appId: "org.webosports.app.settings.networksettings", section: "Connectivity", title: "Network Settings",    source: "Connectivity/NetworkSettingsPage.qml", icon: "images/icons/icon-networksettings.png", optional: true },
    { appId: "org.webosports.app.settings.nfc",             section: "Connectivity", title: "NFC",                 source: "Connectivity/NfcPage.qml",             icon: "images/icons/icon-nfc.png", optional: true },
    { appId: "org.webosports.app.settings.tethering",       section: "Connectivity", title: "Tethering",           source: "Connectivity/TetheringPage.qml",       icon: "images/icons/icon-tethering.png" },
    { appId: "org.webosports.app.settings.usb",             section: "Connectivity", title: "USB",                 source: "Connectivity/UsbPage.qml",             icon: "images/icons/icon-usb.png" },
    { appId: "org.webosports.app.settings.vpn",             section: "Connectivity", title: "VPN",                 source: "Connectivity/VPNPage.qml",             icon: "images/icons/icon-vpn.png" },
    { appId: "org.webosports.app.settings.wifi",            section: "Connectivity", title: "Wi-Fi",               source: "Connectivity/WiFiPage.qml",            icon: "images/icons/icon-wifi.png" },

    // General
    { appId: "org.webosports.app.settings.accessibility",         section: "General", title: "Accessibility",       source: "General/AccessibilityPage.qml",     icon: "images/icons/icon-accessibility.png" },
    { appId: "org.webosports.app.settings.appearance",            section: "General", title: "Appearance",          source: "General/AppearancePage.qml",        icon: "images/icons/icon-appearance.png" },
    { appId: "org.webosports.app.settings.applications",          section: "General", title: "Applications",        source: "General/ApplicationsPage.qml",      icon: "images/icons/icon-applications.png" },
    { appId: "org.webosports.app.settings.battery",               section: "General", title: "Battery",             source: "General/BatteryPage.qml",           icon: "images/icons/icon-battery.png" },
    { appId: "org.webosports.app.settings.buttons",               section: "General", title: "Buttons",             source: "General/ButtonsPage.qml",           icon: "images/icons/icon-buttons.png", optional: true },
    { appId: "org.webosports.app.settings.certificate",           section: "General", title: "Certificate Manager", source: "General/CertificatePage.qml",       icon: "images/icons/icon-certificate.png" },
    { appId: "org.webosports.app.settings.circlesearch",          section: "General", title: "Circle Search",       source: "General/CircleSearchPage.qml",      icon: "images/icons/icon-circlesearch.png" },
    { appId: "org.webosports.app.settings.dateandtime",           section: "General", title: "Date & Time",         source: "General/DateAndTimePage.qml",       icon: "images/icons/icon-dateandtime.png" },
    { appId: "org.webosports.app.settings.devmodeswitcher",       section: "General", title: "Developer Mode",      source: "General/DeveloperOptionsPage.qml",  icon: "images/icons/icon-devmodeswitcher.png" },
    { appId: "org.webosports.app.settings.deviceinfo",            section: "General", title: "Device Info",         source: "General/DeviceInfoPage.qml",        icon: "images/icons/icon-deviceinfo.png" },
    { appId: "org.webosports.app.settings.display",               section: "General", title: "Display",             source: "General/DisplayPage.qml",           icon: "images/icons/icon-display.png" },
    { appId: "org.webosports.app.settings.encryption",            section: "General", title: "Encryption",          source: "General/EncryptionPage.qml",        icon: "images/icons/icon-encryption.png" },
    { appId: "org.webosports.app.settings.exhibitionpreferences", section: "General", title: "Exhibition",          source: "General/ExhibitionPage.qml",        icon: "images/icons/icon-exhibitionpreferences.png" },
    { appId: "org.webosports.app.settings.faceunlock",            section: "General", title: "Face Unlock",         source: "General/FaceUnlockPage.qml",        icon: "images/icons/icon-faceunlock.png", optional: true },
    { appId: "org.webosports.app.settings.fingerprint",           section: "General", title: "Fingerprint",         source: "General/FingerprintPage.qml",       icon: "images/icons/icon-fingerprint.png", optional: true },
    { appId: "org.webosports.app.settings.help",                  section: "General", title: "Help (placeholder)",  source: "General/HelpPage.qml",              icon: "images/icons/icon-help.png" },
    { appId: "org.webosports.app.settings.searchpreferences",     section: "General", title: "Just Type",           source: "General/SearchPreferencesPage.qml", icon: "images/icons/icon-searchpreferences.png" },
    { appId: "org.webosports.app.settings.location",              section: "General", title: "Location Services",   source: "General/LocationPage.qml",          icon: "images/icons/icon-location.png" },
    { appId: "org.webosports.app.settings.notifications",         section: "General", title: "Notifications",       source: "General/NotificationsPage.qml",     icon: "images/icons/icon-notifications.png" },
    { appId: "org.webosports.app.settings.printmanager",          section: "General", title: "Print Manager",       source: "General/PrintManagerPage.qml",      icon: "images/icons/icon-printmanager.png" },
    { appId: "org.webosports.app.settings.languagepicker",        section: "General", title: "Regional Settings",   source: "General/LanguagePickerPage.qml",    icon: "images/icons/icon-languagepicker.png" },
    { appId: "org.webosports.app.settings.screenlock",            section: "General", title: "Screen & Lock",       source: "General/ScreenLockPage.qml",        icon: "images/icons/icon-screenlock.png" },
    { appId: "org.webosports.app.settings.soundsandalerts",       section: "General", title: "Sounds & Ringtones",  source: "General/SoundsAndAlertsPage.qml",   icon: "images/icons/icon-soundsandalerts.png" },
    { appId: "org.webosports.app.settings.storage",               section: "General", title: "Storage",             source: "General/StoragePage.qml",           icon: "images/icons/icon-storage.png" },
    { appId: "org.webosports.app.settings.updates",               section: "General", title: "System Updates",      source: "General/UpdatePage.qml",            icon: "images/icons/icon-updates.png" },
    { appId: "org.webosports.app.settings.textassist",            section: "General", title: "Text Assist",         source: "General/TextAssistPage.qml",        icon: "images/icons/icon-textassist.png" },

    // Testing: desktop harness only, never in the shipped unified drawer
    { appId: "org.webosports.app.settings.example",               section: "Testing", title: "Settings Example",    source: "Testing/ExamplePage.qml",           icon: "Testing/test-category.png", dev: true }
];

/*
 * The appId -> { source, icon, title } map GenericCategoryWindow resolves a
 * running app against. Built from the list above so the two never drift apart.
 */
function categoryMap() {
    var map = {};
    for (var i = 0; i < categories.length; i++) {
        var c = categories[i];
        map[c.appId] = { "source": c.source, "icon": c.icon, "title": c.title };
    }
    return map;
}

/*
 * The categories the unified drawer shows, in order. The desktop harness passes
 * includeDev = true to see the Testing page as well. isOffered(appId), if
 * given, is asked about the optional ones: a device without NFC has no NFC app,
 * and should not be offered its page here either.
 */
function drawerCategories(includeDev, isOffered) {
    var rows = [];
    for (var i = 0; i < categories.length; i++) {
        var c = categories[i];
        if (c.dev === true && includeDev !== true)
            continue;
        if (c.optional === true && isOffered && !isOffered(c.appId))
            continue;
        rows.push(c);
    }
    return rows;
}
