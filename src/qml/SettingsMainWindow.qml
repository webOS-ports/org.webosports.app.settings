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
import LuneOS.Components 1.0

import "SettingsModel.js" as SettingsModel

/*
 * The unified Settings app: one launcher icon for all the settings pages.
 *
 * It is a GenericCategoryWindow running under its own appId, which is not a
 * category, so it starts with no page and the header "Settings". A left-edge
 * drawer lists every category (SettingsModel.js), grouped by section; picking
 * one sets appId, and GenericCategoryWindow's own loader shows that page
 * exactly as the matching per-category app would. The header's Back key brings
 * the list back.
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

    appId: rootAppId
    // Falls back to the settings icon while the list is showing.
    categoryIcon: onCategoryList ? "images/icons/icon-applications.png"
                                 : (categories[appId] ? categories[appId].icon : "")

    property alias _categoryModel: categoryModel   // for the tests
    property alias _categoryDrawer: categoryDrawer  // for the tests

    ListModel { id: categoryModel }

    function _fillModel() {
        categoryModel.clear();
        var rows = SettingsModel.drawerCategories(settingsApp.includeDev);
        for (var i = 0; i < rows.length; i++) {
            var c = rows[i];
            categoryModel.append({
                "title": c.title,
                "categorySection": c.section,
                "categoryAppId": c.appId,
                "iconPath": c.icon
            });
        }
    }

    function showCategoryList() {
        appId = rootAppId;
        categoryDrawer.open();
    }

    Component.onCompleted: {
        _fillModel();
        // The header's Back key, only once a page is showing.
        _categoryHeader.showBack = Qt.binding(function() { return !settingsApp.onCategoryList; });
        categoryDrawer.open();
    }

    Connections {
        target: settingsApp._categoryHeader
        function onBackClicked() { settingsApp.showCategoryList(); }
    }

    Drawer {
        id: categoryDrawer
        edge: Qt.LeftEdge
        // Sits below the header so "Settings" stays visible above the list.
        y: settingsApp._categoryHeader.height
        height: settingsApp.height - settingsApp._categoryHeader.height
        width: Math.min(Units.gu(34), settingsApp.width * 0.85)
        // Stay out of the bottom gesture area's way, like the pages do.
        dragMargin: Units.gu(2)
        // On the category list there is no page behind it to go back to, so it
        // cannot be swiped away; once a page is up it can.
        closePolicy: settingsApp.onCategoryList
                     ? Popup.NoAutoClose
                     : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)

        background: Rectangle { color: "#2d2d2d" }

        ListView {
            id: categoryList
            anchors.fill: parent
            clip: true
            model: categoryModel
            currentIndex: -1

            delegate: IconListRow {
                width: categoryList.width
                title: model.title
                iconSource: Qt.resolvedUrl(model.iconPath)
                selected: model.categoryAppId === settingsApp.appId
                onClicked: {
                    settingsApp.appId = model.categoryAppId;
                    categoryDrawer.close();
                }
            }

            section.property: "categorySection"
            section.criteria: ViewSection.FullString
            section.delegate: Item {
                width: categoryList.width
                height: Units.gu(4)
                Rectangle { anchors.fill: parent; color: "#1f1f1f" }
                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: Units.gu(1.5)
                    anchors.verticalCenter: parent.verticalCenter
                    text: section
                    color: "#9a9a9a"
                    font.pixelSize: FontUtils.sizeToPixels("small")
                    font.weight: Font.Bold
                }
            }

            ScrollIndicator.vertical: ScrollIndicator {}
        }
    }
}
