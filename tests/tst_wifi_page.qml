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
import QtQuick.Controls.LuneOS
import QtTest
import LuneOS.Forms 1.0 as Forms
import Connman 0.2

import "../src/qml/Connectivity"

/*
 * The Wi-Fi page when a connect does not work, against luneos-components'
 * Connman stand-in (one with connectRequestFailed and a requestDisconnect
 * that disconnects, from its fix-wifi-connect-inprogress change on).
 * Run with tests/run-tests.sh.
 */
Item {
    id: root
    width: 480
    height: 800

    // What the category window gives its pages.
    property string appId: "org.webosports.app.settings"
    property Component actionHeaderComponent

    Component {
        id: pageComponent
        WiFiPage { anchors.fill: parent }
    }

    SignalSpy {
        id: disconnectSpy
        signalName: "serviceDisconnectionStarted"
    }
    SignalSpy {
        id: connectSpy
        signalName: "serviceConnectionStarted"
    }

    TestCase {
        name: "WiFiPage"
        when: windowShown

        property var page: null

        function init() {
            // A name the page cannot resolve leaves a binding unset, as an
            // unqualified palette did on the device
            failOnWarning(/ReferenceError/);
            page = createTemporaryObject(pageComponent, root);
            verify(page !== null, "the page did not load");
            disconnectSpy.clear();
            connectSpy.clear();
        }

        function list() {
            var l = findChild(page, "wifiList");
            verify(l !== null);
            tryVerify(function() { return l.count >= 3; }, 2000);
            // The delegates come with the list's first layout.
            tryVerify(function() { return l.itemAtIndex(2) !== null; }, 2000);
            return l;
        }

        // The networks in the list, top to bottom.
        function rowNames() {
            var l = list(), out = [];
            for (var i = 0; i < l.count; ++i) {
                var item = l.itemAtIndex(i);
                out.push(item && item.delegateService ? item.delegateService.name : "");
            }
            return out;
        }

        function rowOf(name) {
            var l = list();
            for (var i = 0; i < l.count; ++i) {
                var item = l.itemAtIndex(i);
                if (item && item.delegateService && item.delegateService.name === name)
                    return item;
            }
            fail("no row for " + name);
        }

        function serviceNamed(name) {
            var model = findChild(page, "wifiTechnologyModel");
            for (var i = 0; i < model.count; ++i)
                if (model.get(i).name === name)
                    return model.get(i);
            return null;
        }

        // The row of a network that is not connected ("Someone else's wifi").
        function row() {
            var item = rowOf("Someone else's wifi");
            verify(!item.delegateService.connected);
            item.delegateService.connecting = false;
            item.delegateService.lastConnectError = "";
            item.delegateService.error = "";
            disconnectSpy.target = item.delegateService;
            connectSpy.target = item.delegateService;
            return item;
        }

        function popup() {
            var p = findChild(page, "connectProblemPopup");
            verify(p !== null);
            return p;
        }

        function popupChild(name) {
            var c = findChild(popup().contentItem, name);
            verify(c !== null, name);
            return c;
        }

        // While connman works on a network its row has a spinner and says
        // what is going on; a failure says why, in the error colour; then
        // the row goes back to the network's security.
        // In use first, then saved, then the rest, each by name.
        function test_listOrder() {
            compare(rowNames(), ["My Own Wifi", "OpenBar Wifi", "Someone else's wifi"]);
        }

        // A scan moves strengths, and connman's order with them: the list
        // stays as it is.
        function test_scanDoesNotReorder() {
            var before = rowNames();
            var first = rowOf("OpenBar Wifi");
            serviceNamed("OpenBar Wifi").strength = 5;
            serviceNamed("Someone else's wifi").strength = 99;
            findChild(page, "wifiTechnologyModel").move(2, 1, 1);
            wait(50);
            compare(rowNames(), before);
            compare(rowOf("OpenBar Wifi"), first, "the row was rebuilt");
        }

        // Networks that go away, as all do when Wi-Fi is turned off, take
        // their rows with them, and a row on its way out does not read the
        // size of a parent it no longer has.
        function test_goneNetworksLeaveQuietly() {
            failOnWarning(/TypeError/);
            var l = list();
            findChild(page, "wifiTechnologyModel").powered = false;
            tryCompare(l, "count", 0, 1000);
            wait(50);
        }

        // A network that is joined goes up among the networks in use.
        function test_joinedNetworkMovesUp() {
            var row = rowOf("Someone else's wifi");
            serviceNamed("Someone else's wifi").state = "association";
            tryVerify(function () {
                return rowNames().join("|") === "My Own Wifi|Someone else's wifi|OpenBar Wifi";
            }, 1000);
            compare(rowOf("Someone else's wifi"), row, "moved, not rebuilt");
        }

        // While a finger is on a row nothing moves: the hold opens the
        // network that was under it, however the networks changed. Then
        // the list catches up.
        function test_holdKeepsRowsStill() {
            var held = rowOf("Someone else's wifi");
            var x = held.width / 2, y = held.height / 2;
            mousePress(held, x, y);
            // Saved meanwhile, it would go above OpenBar Wifi
            serviceNamed("Someone else's wifi").saved = true;
            wait(100);
            compare(rowNames(), ["My Own Wifi", "OpenBar Wifi", "Someone else's wifi"],
                    "the rows moved under the finger");
            var info = findChild(page, "networkInfoPopup");
            tryCompare(info, "opened", true, 2000);
            compare(info.service.name, "Someone else's wifi");
            mouseRelease(held, x, y);
            tryVerify(function () {
                return rowNames().join("|") === "My Own Wifi|Someone else's wifi|OpenBar Wifi";
            }, 1000);
            info.close();
        }

        function test_rowShowsWhatIsHappening() {
            var item = row();
            var line = findChild(item, "wifiSecurityLabel");
            var spinner = findChild(item, "wifiConnectingIndicator");
            verify(line !== null && spinner !== null);
            var security = line.text;
            verify(security !== "");
            verify(!spinner.visible);
            // LuneOS.Forms Colors.text: a colour the device's Qt can resolve
            verify(Qt.colorEqual(line.color, Forms.Colors.text), "security in the text colour");

            item.delegateService.connecting = true;
            item.delegateService.state = "association";
            tryCompare(line, "text", "Connecting\u2026");
            verify(spinner.running && spinner.visible);

            item.delegateService.state = "configuration";
            tryCompare(line, "text", "Getting an IP address\u2026");

            item.delegateService.connecting = false;
            item.delegateService.error = "certificate-failed";
            item.delegateService.state = "failure";
            tryCompare(line, "text", "Server certificate not trusted");
            verify(!spinner.visible);
            verify(Qt.colorEqual(line.color, "#be0003"), "failure in the error colour");

            item.delegateService.error = "";
            item.delegateService.state = "idle";
            tryCompare(line, "text", security);
            verify(Qt.colorEqual(line.color, Forms.Colors.text), "back in the text colour");
        }

        // connman refused the Connect with InProgress: the page says so and
        // offers to stop, and stopping disconnects the service.
        function test_inProgressOffersToStop() {
            var item = row();
            item.delegateService.lastConnectError = "";     // InProgress, as libconnman-qt has it
            item.delegateService.connectRequestFailed("In progress");
            tryCompare(popup(), "opened", true, 2000);
            verify(popup().busy);
            verify(popupChild("connectProblemText").text.indexOf("earlier attempt") >= 0);
            var stop = popupChild("connectProblemStop");
            verify(stop.visible);
            // The popup sits in the window's overlay; a press is what
            // clicked() stands for.
            stop.clicked();
            compare(disconnectSpy.count, 1, "Stop connecting did not disconnect");
            tryCompare(popup(), "opened", false, 2000);
        }

        // webOS: stopping destroys nothing, so it is the primary dark grey
        // button, not red; the way out (Keep waiting) left of it.
        function test_stopIsNotRedAndKeepWaitingIsLeft() {
            var item = row();
            item.delegateService.connectRequestFailed("In progress");
            tryCompare(popup(), "opened", true, 2000);
            var stop = popupChild("connectProblemStop");
            var wait = popupChild("connectProblemDismiss");
            compare(stop.LuneOSButton.mainColor, stop.LuneOSButton.grayColor);
            verify(stop.LuneOSButton.mainColor !== stop.LuneOSButton.negativeColor);
            tryVerify(function() { return wait.width > 0 && wait.mapToItem(null, 0, 0).x < stop.mapToItem(null, 0, 0).x; }, 2000, "Keep waiting left of Stop connecting");
            wait.clicked();
            tryCompare(popup(), "opened", false, 2000);
        }

        function test_keepWaitingLeavesItAlone() {
            var item = row();
            item.delegateService.connectRequestFailed("In progress");
            tryCompare(popup(), "opened", true, 2000);
            popupChild("connectProblemDismiss").clicked();
            tryCompare(popup(), "opened", false, 2000);
            compare(disconnectSpy.count, 0);
        }

        // A tap on a network that is still connecting does not send another
        // Connect (it would only get InProgress); it offers to stop.
        function test_tapWhileConnectingOffersToStop() {
            var item = row();
            item.delegateService.connecting = true;
            mouseClick(item);
            tryCompare(popup(), "opened", true, 2000);
            verify(popup().busy);
            compare(connectSpy.count, 0, "a second Connect was sent");
            compare(item.delegateService.connected, false);
        }

        function test_tapOnAnIdleNetworkConnects() {
            var item = row();
            mouseClick(item);
            compare(connectSpy.count, 1, "no Connect was sent");
            wait(50);
            verify(!popup().opened);
        }

        // Any other failure is put into words, without a Stop button.
        function test_timeoutIsReported() {
            var item = row();
            item.delegateService.lastConnectError = "net.connman.Error.OperationTimeout";
            item.delegateService.connectRequestFailed("Operation timeout");
            tryCompare(popup(), "opened", true, 2000);
            verify(!popup().busy);
            verify(!popupChild("connectProblemStop").visible);
            verify(popupChild("connectProblemText").text.indexOf("took too long") >= 0);
        }

        function test_failureUsesTheServiceError() {
            var item = row();
            item.delegateService.error = "invalid-key";
            item.delegateService.lastConnectError = "net.connman.Error.Failed";
            item.delegateService.connectRequestFailed("Input/output error");
            tryCompare(popup(), "opened", true, 2000);
            verify(popupChild("connectProblemText").text.indexOf("passphrase was not accepted") >= 0);
        }

        function test_unknownFailureKeepsTheMessage() {
            var item = row();
            item.delegateService.lastConnectError = "net.connman.Error.Failed";
            item.delegateService.connectRequestFailed("Input/output error");
            tryCompare(popup(), "opened", true, 2000);
            verify(popupChild("connectProblemText").text.indexOf("Input/output error") >= 0);
        }

        // Launched by the status bar's Wi-Fi menu for one network: the page
        // connects to it, so connman asks this page's agent for the passphrase.
        function test_launchTargetConnects() {
            var item = row();
            page.handleLaunchParams({"target": {"servicePath": item.delegateService.path}});
            compare(connectSpy.count, 1, "the launch target was not connected");
        }

        // The same, one "params" down, as a relaunch can carry it.
        function test_launchTargetNestedConnects() {
            var item = row();
            page.handleLaunchParams({"params": {"target": {"servicePath": item.delegateService.path}}});
            compare(connectSpy.count, 1);
        }

        // connman is still unwinding an attempt: no Connect until it is done,
        // or it would only be refused with InProgress.
        function test_launchTargetWaitsWhileConnecting() {
            var item = row();
            item.delegateService.connecting = true;
            page.handleLaunchParams({"target": {"servicePath": item.delegateService.path}});
            wait(50);
            compare(connectSpy.count, 0, "connected while connman was still busy");
            item.delegateService.connecting = false;
            compare(connectSpy.count, 1, "did not connect once connman was done");
        }

        // Held in the status bar's menu: the details, and no Connect.
        function test_launchDetailsShowsTheNetwork() {
            var item = row();
            var info = findChild(page, "networkInfoPopup");
            verify(info !== null);
            page.handleLaunchParams({"target": {"servicePath": item.delegateService.path, "view": "details"}});
            tryCompare(info, "opened", true, 2000);
            compare(info.service, item.delegateService);
            compare(connectSpy.count, 0, "showing the details connected");
            info.close();
            tryCompare(info, "opened", false, 2000);
        }

        // Details do not wait for connman: a network mid-connect has them too.
        function test_launchDetailsWhileConnecting() {
            var item = row();
            item.delegateService.connecting = true;
            var info = findChild(page, "networkInfoPopup");
            page.handleLaunchParams({"target": {"servicePath": item.delegateService.path, "view": "details"}});
            tryCompare(info, "opened", true, 2000);
            compare(connectSpy.count, 0);
            info.close();
            tryCompare(info, "opened", false, 2000);
        }

        function test_launchWithoutTargetDoesNothing() {
            var item = row();
            page.handleLaunchParams({});
            page.handleLaunchParams({"target": {}});
            page.handleLaunchParams({"target": {"servicePath": "/net/connman/service/not_here"}});
            wait(50);
            compare(connectSpy.count, 0);
        }

        // Through the window, as qml-runner hands the launch over.
        function test_windowDeliversLaunchTarget() {
            var item = row();
            var path = item.delegateService.path;
            var component = Qt.createComponent(Qt.resolvedUrl("../src/qml/GenericCategoryWindow.qml"));
            verify(component.status !== Component.Error, component.errorString());
            var window = createTemporaryObject(component, null, {
                appId: "org.webosports.app.settings.wifi",
                launchParams: JSON.stringify({"target": {"servicePath": path}})
            });
            verify(window !== null);
            // The window's own page and model, not this test's.
            tryVerify(function() { return window._categoryLoader.status === Loader.Ready; }, 5000);
            var join = findChild(window._categoryLoader.item, "joinTarget");
            verify(join !== null);
            tryCompare(join, "servicePath", "", 3000);
            var model = findChild(window._categoryLoader.item, "wifiTechnologyModel");
            var service = null;
            for (var i = 0; i < model.count; ++i)
                if (model.get(i).path === path)
                    service = model.get(i);
            verify(service !== null);
            verify(service.connecting || service.connected, "the window's page did not connect");
            compare(window.launchParams, "", "the launch was not consumed");
        }

        // A launch that comes before its page has loaded waits for it.
        function test_windowKeepsLaunchForPageLoadedLater() {
            var item = row();
            var path = item.delegateService.path;
            var component = Qt.createComponent(Qt.resolvedUrl("../src/qml/GenericCategoryWindow.qml"));
            verify(component.status !== Component.Error, component.errorString());
            // The example page has no handleLaunchParams: the launch is kept.
            var window = createTemporaryObject(component, null, {
                appId: "org.webosports.app.settings.example",
                launchParams: JSON.stringify({"target": {"servicePath": path}})
            });
            verify(window !== null);
            verify(window._pendingLaunchParams !== null, "the launch was not kept for the page");
            window.appId = "org.webosports.app.settings.wifi";
            tryVerify(function() {
                return window._categoryLoader.status === Loader.Ready
                    && findChild(window._categoryLoader.item, "joinTarget") !== null;
            }, 5000);
            compare(window._pendingLaunchParams, null, "the loaded page was not given the launch");
        }

        // Cancelling the passphrase prompt, or stopping the attempt, is the
        // user's own doing: nothing to report.
        function test_userCancelIsNotReported() {
            var item = row();
            item.delegateService.lastConnectError = "net.connman.Error.OperationAborted";
            item.delegateService.connectRequestFailed("Operation aborted");
            wait(100);
            verify(!popup().opened);
        }
    }
}
