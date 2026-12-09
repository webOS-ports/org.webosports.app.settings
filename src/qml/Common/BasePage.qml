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

// Units
import LunaNext.Common 0.1
// LS2 access
import LuneOS.Service 1.0
import LuneOS.System 1.0
import LuneOS.Forms 1.0

/*
 * A settings category page: LuneOS.Forms' AppPage (the grey gradient, the
 * explanation line) with what the category window and the pages share - the
 * header action handed to the window's loader, the page's LunaService, and
 * an AppLauncher for opening another category, each of which is its own
 * application.
 */
AppPage {
    id: basePage

    // this is exposed by the page loader
    Component.onCompleted: actionHeaderComponent=pageActionHeaderComponent;
    property Component pageActionHeaderComponent

    // Convenience LS2 services & functions
    property LunaService luna: LunaService {
        name: appId
    }

    property AppLauncher launcher: AppLauncher {
        clientName: appId
    }

    function _handleGetError(message) {
        console.warn("ERROR: Failed to get setting: " + message);
    }
    function _handleSetSuccess(message) {
    }
    function _handleSetError(message) {
        console.warn("ERROR: Failed to set setting: " + message);
    }

    /*
     * The unified app's deep search opens a page here and asks it to go to the
     * exact setting that matched, by its label (the key SettingsIndex.js holds
     * and GenericCategoryWindow delivers as {target:{item:"..."}}). A page with
     * its own handleLaunchParams (Wi-Fi) overrides this; the rest get it for
     * free, since every setting on a SettingsPageContent carries that label.
     */
    // The setting the page was last asked to jump to (for the tests).
    property string searchTarget: ""

    function handleLaunchParams(params) {
        if (params && params.target && params.target.item) {
            searchTarget = params.target.item;
            Qt.callLater(function() { basePage.scrollToItem(params.target.item); });
        }
    }

    // Bring the row (or group) whose label/title is `label` into view and flash
    // it. Best effort: does nothing if the page has no scrolling content or no
    // such label (so a page with a bespoke layout still simply opens). The
    // scroll glides rather than jumping, and the flash follows the item.
    property Item _flashItem: null

    function scrollToItem(label) {
        var flick = _findFlickable(basePage);
        var item = _findByLabel(basePage, label);
        if (!item)
            return;
        _flashItem = item;
        if (flick && flick.contentHeight > flick.height) {
            var y = item.mapToItem(flick.contentItem, 0, 0).y;
            var target = y - (flick.height - item.height) / 2;
            var maxY = Math.max(0, flick.contentHeight - flick.height);
            target = Math.max(0, Math.min(target, maxY));
            if (Math.abs(target - flick.contentY) > 1) {
                scrollAnim.target = flick;
                scrollAnim.to = target;
                scrollAnim.restart();   // onStopped -> _flash()
                return;
            }
        }
        _flash();   // already in view: flash straight away
    }

    function _flash() {
        var item = _flashItem;
        if (!item)
            return;
        var r = item.mapToItem(basePage, 0, 0);
        highlight.x = r.x;
        highlight.y = r.y;
        highlight.width = item.width;
        highlight.height = item.height;
        flashAnim.restart();
    }

    // The first scrolling content under `node` (a SettingsPageContent), if any.
    function _findFlickable(node) {
        return _search(node, function(n) {
            return n.contentHeight !== undefined && n.contentY !== undefined
                && n.flickableDirection !== undefined;
        });
    }

    // The first item under `node` whose label (a row) or title (a group) equals
    // `label`, case-folded.
    function _findByLabel(node, label) {
        var want = ("" + label).toLowerCase();
        return _search(node, function(n) {
            var l = n.label;
            if (l !== undefined && ("" + l).toLowerCase() === want)
                return true;
            var t = n.title;
            return t !== undefined && ("" + t).toLowerCase() === want;
        });
    }

    // Depth-first search of the visual tree (children, then contentItem).
    function _search(node, pred) {
        if (!node)
            return null;
        var kids = node.children;
        if (kids) {
            for (var i = 0; i < kids.length; i++) {
                var k = kids[i];
                if (pred(k))
                    return k;
                var r = _search(k, pred);
                if (r)
                    return r;
            }
        }
        var ci = node.contentItem;
        if (ci && ci !== node) {
            if (pred(ci))
                return ci;
            var r2 = _search(ci, pred);
            if (r2)
                return r2;
        }
        return null;
    }

    // Glides the page to the setting before it flashes, so the jump reads as a
    // scroll rather than a teleport.
    NumberAnimation {
        id: scrollAnim
        property: "contentY"
        duration: 320
        easing.type: Easing.InOutCubic
        onStopped: basePage._flash()
    }

    // A highlight over the setting the search jumped to: a soft fill in the
    // app's own selected-item blue (#2a7fd4, as WallpaperPickerPopup marks the
    // chosen wallpaper), no outline - a webOS row is highlighted by a fill, not
    // a border. It rises quickly, holds, then fades, leaving the row readable.
    Rectangle {
        id: highlight
        z: 1000
        visible: opacity > 0
        opacity: 0
        radius: Units.gu(0.8)
        color: "#552a7fd4"              // the selected blue, ~33% fill

        SequentialAnimation {
            id: flashAnim
            NumberAnimation { target: highlight; property: "opacity"; from: 0.0; to: 1.0; duration: 160; easing.type: Easing.OutQuad }
            PauseAnimation { duration: 450 }
            NumberAnimation { target: highlight; property: "opacity"; to: 0.0; duration: 650; easing.type: Easing.InQuad }
        }
    }
}
