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

import LunaNext.Common 0.1
import LuneOS.Forms 1.0

import "SettingsModel.js" as SettingsModel
import "SettingsIndex.js" as SettingsIndex

/*
 * The unified Settings app: one launcher icon for all the settings pages.
 *
 * It is a GenericCategoryWindow running under its own appId, which is not a
 * category, so it starts with no page and the header "Settings". A full-screen
 * list fills the window below the header and names every category
 * (SettingsModel.js), grouped by section; picking one sets appId, the list
 * hides, and GenericCategoryWindow's own loader shows that page full-screen,
 * exactly as the matching per-category app would. The back gesture (delivered
 * as Escape) brings the list back, as going back does anywhere on webOS - there
 * is no in-header Back button. A full-screen list (rather than a side drawer) keeps the app
 * legible on small, square screens such as the Q25's 720x720, and it is drawn
 * in the same light settings style (Colors) as the pages themselves, not the
 * dark media-list look.
 *
 * A magnifier in the header's top-right opens a search field. It searches not
 * just the category names but the individual settings inside the pages
 * (SettingsIndex.js, generated from the page sources): a result names the
 * setting and the page it is on ("Wi-Fi MAC Address - Device Info"), and
 * opening it jumps that page straight to the setting (BasePage.scrollToItem).
 *
 * The separate per-category apps stay the default. This app is shown in their
 * place only when the shell's "unifiedSettingsApp" tweak is on; the shell is
 * what flips the launch points' visibility, so there is nothing to read here.
 */
GenericCategoryWindow {
    id: settingsApp

    readonly property string rootAppId: "org.webosports.app.settings"
    // true until a category is picked (and again after Back)
    readonly property bool onCategoryList: appId === rootAppId

    // The desktop harness (src/qml/main.qml) sets this to list the Testing
    // page too; the shipped app leaves it false.
    property bool includeDev: false

    // Where the per-category apps are installed; the tests set their own.
    property string applicationsDir: "file:///usr/palm/applications/"

    // The search field is open, and what has been typed into it. An empty
    // query lists every category (grouped by section); a query lists the
    // matching categories and the matching individual settings instead
    // (_fillModel). true while a query is in effect, for the delegates.
    property bool searching: false
    property string searchText: ""
    readonly property bool hasQuery: searchText.trim() !== ""

    appId: rootAppId
    // Falls back to the settings icon while the list is showing.
    categoryIcon: onCategoryList ? "images/icons/icon-settings.png"
                                 : (categories[appId] ? categories[appId].icon : "")

    property alias _categoryModel: categoryModel   // for the tests
    property alias _categoryList: categoryListPanel // for the tests
    property alias _searchField: searchField        // for the tests

    // Each row is either a category (subtitle "", target "", grouped by its
    // section) or a single setting found inside a page (title the setting,
    // subtitle its page, target the label the page scrolls to). categoryAppId
    // and categorySection keep their names for the tests.
    ListModel { id: categoryModel }

    // Does a category match the query? Its name or its section, case-folded.
    function _categoryMatches(c, q) {
        return c.title.toLowerCase().indexOf(q) !== -1
            || c.section.toLowerCase().indexOf(q) !== -1;
    }

    function _appendRow(c, title, subtitle, target) {
        categoryModel.append({
            "title": title,
            "subtitle": subtitle,
            "categorySection": c.section,
            "categoryAppId": c.appId,
            "iconPath": c.icon,
            "target": target
        });
    }

    // appId -> the text of its appinfo.json, "" if there is none. Packages do
    // not come and go while Settings is open, so each is read once and not
    // again for every letter typed into the search.
    property var _appinfoCache: ({})
    onApplicationsDirChanged: _appinfoCache = ({})

    // A plain file read, so the answer is there before the list is drawn.
    // file:// reads need QML_XHR_ALLOW_FILE_READ, which webos-initscripts'
    // webos-global.conf sets for every service and app; without it nothing
    // can be read, and everything is listed.
    function _readAppinfo(id) {
        if (_appinfoCache.hasOwnProperty(id))
            return _appinfoCache[id];
        var text = "";
        var req = new XMLHttpRequest();
        try {
            req.open("GET", applicationsDir + id + "/appinfo.json", false);
            req.send();
            text = req.responseText || "";
        } catch (e) {
            text = "";
        }
        _appinfoCache[id] = text;
        return text;
    }

    // Whether the app of a category is on this device.
    function _isInstalled(id) {
        return _readAppinfo(id) !== "";
    }

    // Whether an optional category is offered here: its app is installed, and
    // the device has not hidden it ("visible": false, as luneos-device-config
    // does to Buttons where there are no keys to set up).
    function _isOffered(id) {
        var text = _readAppinfo(id);
        if (text === "")
            return false;
        try {
            return JSON.parse(text).visible !== false;
        } catch (e) {
            return true;
        }
    }

    function _shippedCategories() {
        // Not installed itself (the desktop harness): nothing to go by, so
        // everything is listed. Only asked whether it is there: its own
        // appinfo.json is "visible": false until the tweak shows it.
        return SettingsModel.drawerCategories(settingsApp.includeDev,
                                              _isInstalled(rootAppId) ? _isOffered : null);
    }

    function _fillModel() {
        categoryModel.clear();
        var rows = _shippedCategories();
        var q = searchText.toLowerCase().trim();

        if (q === "") {
            // No query: every category, named for itself, grouped by section.
            for (var i = 0; i < rows.length; i++)
                _appendRow(rows[i], rows[i].title, "", "");
            return;
        }

        // A query: the categories whose own name/section matches, first...
        var byId = {};
        for (var j = 0; j < rows.length; j++) {
            byId[rows[j].appId] = rows[j];
            if (_categoryMatches(rows[j], q))
                _appendRow(rows[j], rows[j].title, rows[j].section, "");
        }
        // ...then each individual setting whose label matches, named for the
        // setting and the page it lives on. A page absent from the shipped
        // list (dev) has no row to open, so it is skipped.
        var hits = SettingsIndex.search(q);
        for (var k = 0; k < hits.length; k++) {
            var c = byId[hits[k].appId];
            if (c)
                _appendRow(c, hits[k].label, "in " + c.title, hits[k].label);
        }
    }

    // Open a result: a setting (target set) jumps its page to that setting; a
    // category (target "") just opens the page.
    function openResult(appId, target) {
        if (target && target !== "")
            _pendingLaunchParams = { "target": { "item": target } };
        settingsApp.appId = appId;
    }

    function showCategoryList() {
        searching = false;   // clears searchText, which refills the model
        appId = rootAppId;
    }

    onSearchTextChanged: _fillModel()
    onSearchingChanged: {
        if (searching) {
            Qt.callLater(function() { searchField.forceActiveFocus(); });
        } else {
            searchField.text = "";   // keep the field in step
            searchText = "";         // -> _fillModel(), the full list
        }
    }

    Component.onCompleted: _fillModel()

    // The shell's back gesture (and the hardware Back key) reach the app as
    // Escape. On a page that returns to the list; on the list it is left
    // unhandled, so the gesture closes the app as usual. There is no in-header
    // Back button: going back is the gesture, as elsewhere on webOS.
    //
    // A plain window Shortcut, as the Camera app uses for the same gesture on
    // this runtime; the application-wide context did not fire here.
    Shortcut {
        sequence: "Esc"
        enabled: !settingsApp.onCategoryList
        onActivated: settingsApp.showCategoryList()
    }

    // The magnifier, top-right in the header beside the "Settings" title. The
    // header's own action area is left to the pages, so this sits over the
    // header as an overlay, shown only while the list is up.
    IconToolButton {
        id: searchButton
        objectName: "searchButton"
        visible: settingsApp.onCategoryList
        z: 200
        // The light header, so the plain treatment: just a shade while held.
        appearance: "plain"
        imageFolder: Qt.resolvedUrl("images/")
        image: "icon-search"
        anchors.right: parent.right
        anchors.rightMargin: Units.gu(0.5)
        y: (settingsApp._categoryHeader.height - height) / 2

        onClicked: settingsApp.searching = !settingsApp.searching
    }

    // The category list: fills the window below the header while onCategoryList,
    // and hides so GenericCategoryWindow's page loader shows once a page is up.
    // Light, settings-style, to match the pages (Colors), not a dark list.
    Rectangle {
        id: categoryListPanel
        visible: settingsApp.onCategoryList
        z: 100
        color: Colors.pageBackground
        x: 0
        y: settingsApp._categoryHeader.height
        width: settingsApp.width
        height: settingsApp.height - settingsApp._categoryHeader.height

        // The search field, shown above the list while searching.
        Item {
            id: searchBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: settingsApp.searching ? Units.gu(7) : 0
            visible: settingsApp.searching
            clip: true

            FormTextField {
                id: searchField
                anchors.fill: parent
                anchors.margins: Units.gu(1)
                placeholderText: "Search settings"
                inputMethodHints: Qt.ImhNoPredictiveText
                onTextChanged: settingsApp.searchText = text
            }
        }

        ListView {
            id: categoryList
            anchors.top: searchBar.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            clip: true
            model: categoryModel
            currentIndex: -1

            delegate: ItemDelegate {
                id: catRow
                width: categoryList.width
                height: Units.gu(7)
                padding: 0

                onClicked: settingsApp.openResult(model.categoryAppId, model.target)

                background: Rectangle {
                    color: catRow.down ? "#c2c2c2" : "transparent"
                    HorizontalSeparator {
                        anchors.bottom: parent.bottom
                        width: parent.width
                    }
                }
                contentItem: Item {
                    Image {
                        id: rowIcon
                        anchors.left: parent.left
                        anchors.leftMargin: Units.gu(1.5)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Units.gu(5)
                        height: width
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(Math.ceil(width), Math.ceil(height))
                        source: Qt.resolvedUrl(model.iconPath)
                    }
                    Column {
                        anchors.left: rowIcon.right
                        anchors.leftMargin: Units.gu(1.5)
                        anchors.right: parent.right
                        anchors.rightMargin: Units.gu(1.5)
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            text: model.title
                            color: Colors.text
                            elide: Text.ElideRight
                            font.pixelSize: FontUtils.sizeToPixels("medium")
                        }
                        // The page a found setting lives on ("in Device Info").
                        Label {
                            width: parent.width
                            visible: model.subtitle !== ""
                            text: model.subtitle
                            color: Colors.secondaryText
                            elide: Text.ElideRight
                            font.pixelSize: FontUtils.sizeToPixels("small")
                        }
                    }
                }
            }

            // While a query is in effect the rows are results, not a sectioned
            // catalogue, so the section headers step aside.
            section.property: settingsApp.hasQuery ? "" : "categorySection"
            section.criteria: ViewSection.FullString
            section.delegate: Item {
                width: categoryList.width
                height: Units.gu(4)
                Rectangle { anchors.fill: parent; color: "#c6c6c6" }
                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: Units.gu(1.5)
                    anchors.verticalCenter: parent.verticalCenter
                    text: section
                    color: Colors.secondaryText
                    font.pixelSize: FontUtils.sizeToPixels("small")
                    font.weight: Font.Bold
                }
                HorizontalSeparator {
                    anchors.bottom: parent.bottom
                    width: parent.width
                }
            }

            // Nothing matched the search.
            Label {
                anchors.centerIn: parent
                visible: categoryList.count === 0
                text: "No settings match “" + settingsApp.searchText + "”"
                color: Colors.secondaryText
                font.pixelSize: FontUtils.sizeToPixels("medium")
            }

            ScrollIndicator.vertical: ScrollIndicator {}
        }
    }
}
