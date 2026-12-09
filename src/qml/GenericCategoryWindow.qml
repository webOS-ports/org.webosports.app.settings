/*
 * (c) 2017 Christophe Chapuis <chris.chapuis@gmail.com>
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

import LunaNext.Common 0.1
import Eos.Window 0.1
import LuneOS.Forms 1.0
import LuneOS.System 1.0

import "SettingsModel.js" as SettingsModel

WebOSWindow {
    id: settingsCategoryAppWindow
    // The Print Manager starts out of sight: a print job starts it headless
    // ({"runHeadless": true}) to tell how the printing goes, and it shows
    // its queue only when launched otherwise or its dashboard is tapped.
    // qml-runner hands the launch over only once the window is made.
    visible: appId !== printManagerId

    readonly property string printManagerId: "org.webosports.app.settings.printmanager"
    readonly property bool isPrintManager: appId === printManagerId
    // Its card closed while jobs print, it stays to follow them
    keepAlive: isPrintManager

    width: Settings.displayWidth
    height: Settings.displayHeight

    // The appId -> page map, shared with the unified app's drawer so the two
    // lists cannot drift apart (src/qml/SettingsModel.js).
    readonly property var categories: SettingsModel.categoryMap()

    // The unified app runs with its own appId (org.webosports.app.settings),
    // which is not a category: until one is picked it shows no page and the
    // header reads "Settings". A per-category app's appId is always a key.
    property string categoryFile: categories[appId] ? categories[appId].source : ""
    property string categoryIcon: categories[appId] ? categories[appId].icon : ""
    property string categoryTitle: categories[appId] ? categories[appId].title : "Settings"

    property Loader _categoryLoader: categoryLoader  // useful for the tests
    property alias _categoryHeader: categoryHeader   // the unified app's Back

    Rectangle {
        z: -1
        anchors.fill: parent
        color: Colors.pageBackground
    }

    AppHeader {
        id: categoryHeader
        title: settingsCategoryAppWindow.categoryTitle
        icon: Qt.resolvedUrl(settingsCategoryAppWindow.categoryIcon)

        height: Units.gu(10.0)
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        // A title that does not fit the header at its usual size takes the
        // header's smaller one, rather than being cut off ("Sounds &
        // Ringto...") on a phone; the short ones keep the large title.
        compact: _titleLabel !== null && titleMetrics.advanceWidth > _titleLabel.width

        // The header's title, for the room it has: what is left between the
        // icon and the page's action, which only the header knows.
        property Item _titleLabel: null
        Component.onCompleted: {
            for (var i = 0; i < contentChildren.length; i++) {
                var child = contentChildren[i];
                if (child.text === title && child.elide !== undefined)
                    _titleLabel = child;
            }
        }
    }

    // The title at the header's large size: its own font follows compact,
    // so it cannot say whether the large one would fit.
    TextMetrics {
        id: titleMetrics
        text: settingsCategoryAppWindow.categoryTitle
        font.family: categoryHeader._titleLabel ? categoryHeader._titleLabel.font.family : ""
        font.pixelSize: FontUtils.sizeToPixels("large")
        font.weight: Font.Bold
    }

    Loader {
        id: categoryLoader
        anchors.top: categoryHeader.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        source: categoryFile

        property alias actionHeaderComponent: categoryHeader.actionComponent
        onActionHeaderComponentChanged: console.log("actionHeaderComponent="+actionHeaderComponent);

        onLoaded: settingsCategoryAppWindow._deliverLaunchParams()
    }

    /*
     * What a launch asks the page to do. The status bar's Wi-Fi menu opens
     * the Wi-Fi page with {"target": {"servicePath": ...}} for a network that
     * wants a passphrase, and with "view": "details" in the target for one
     * held there. A page that acts on its launches implements
     * handleLaunchParams(params); the parameters wait here for the page, since
     * on a first launch they arrive before it has loaded. Relaunches of a
     * running app come through LaunchParams too.
     */
    property var _pendingLaunchParams: null

    function _deliverLaunchParams() {
        var page = categoryLoader.item;
        if (!_pendingLaunchParams || !page || typeof page.handleLaunchParams !== "function")
            return;
        var params = _pendingLaunchParams;
        _pendingLaunchParams = null;
        page.handleLaunchParams(params);
    }

    Component.onCompleted: if (isPrintManager) Qt.callLater(_showUnlessHeadless)

    function _showUnlessHeadless() {
        if (launch.params.runHeadless !== true)
            visible = true;
    }

    // How the printing goes, for the Print Manager (General/PrintMonitor.qml)
    Loader {
        id: printMonitorLoader
        active: settingsCategoryAppWindow.isPrintManager
        source: "General/PrintMonitor.qml"
        onLoaded: {
            item.appId = settingsCategoryAppWindow.appId;
            item.start();
        }
        Connections {
            target: printMonitorLoader.item
            ignoreUnknownSignals: true
            function onOpenQueue() { settingsCategoryAppWindow.visible = true; }
        }
    }
    property alias _printMonitor: printMonitorLoader.item  // for the tests

    // Headless and nothing left to tell: the Print Manager goes, as the next
    // job starts it again. Not before it has heard of a job, unless none
    // comes at all.
    Timer {
        id: printManagerQuit
        interval: printMonitorLoader.item && printMonitorLoader.item.heardOfAJob ? 5000 : 120000
        running: settingsCategoryAppWindow.isPrintManager && !settingsCategoryAppWindow.visible
                 && !!printMonitorLoader.item && printMonitorLoader.item.idle
        onTriggered: settingsCategoryAppWindow.quitWhenIdle()
    }
    // Qt.quit(), which a test replaces
    property var quitWhenIdle: function() { Qt.quit(); }

    LaunchParams {
        id: launch
        window: settingsCategoryAppWindow
        onLaunched: function(params) {
            if (launch.isCommand(params))
                return;
            settingsCategoryAppWindow._pendingLaunchParams = params;
            settingsCategoryAppWindow._deliverLaunchParams();
        }
    }
}
