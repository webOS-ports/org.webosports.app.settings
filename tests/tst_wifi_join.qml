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
import Connman 0.2

import "../src/qml/Connectivity"

/*
 * Joining a WPA-Enterprise network, adding one by hand, and a network's
 * proxy, against luneos-components' Connman stand-in and a fake
 * com.webos.service.wifi. Run with tests/run-tests.sh.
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
        id: connectSpy
        signalName: "serviceConnectionStarted"
    }

    QtObject {
        id: fakeLuna
        property var calls: []
        property var connectReply: ({ "returnValue": true })
        // Hold the connect reply back, as the adapter does until the
        // network is joined or refuses; answer() sends it.
        property bool holdReply: false
        property var held: null

        function call(uri, args, onReply, onError) {
            calls.push({ "uri": uri, "request": JSON.parse(args) });
            if (uri === "luna://com.webos.service.wifi/connect" && holdReply)
                held = onReply;
            else if (uri === "luna://com.webos.service.wifi/connect")
                onReply({ "payload": JSON.stringify(connectReply) });
            else
                onError("unrecognized call: " + uri);
        }

        function lastConnect() {
            for (var i = calls.length - 1; i >= 0; --i)
                if (calls[i].uri === "luna://com.webos.service.wifi/connect")
                    return calls[i].request;
            return null;
        }
    }

    TestCase {
        name: "WiFiJoin"
        when: windowShown

        property var page: null
        property var join: null

        function init() {
            // A name the page cannot resolve leaves a binding unset, as an
            // unqualified palette did on the device
            failOnWarning(/ReferenceError/);
            page = createTemporaryObject(pageComponent, root);
            verify(page !== null, "the page did not load");
            join = findChild(page, "joinPopup");
            verify(join !== null);
            join.luna = fakeLuna;
            fakeLuna.calls = [];
            fakeLuna.connectReply = { "returnValue": true };
            fakeLuna.holdReply = false;
            fakeLuna.held = null;
            connectSpy.clear();
        }

        function child(name) {
            var c = findChild(join.contentItem, name);
            verify(c !== null, name);
            return c;
        }

        // The row of a network that is not connected ("Someone else's wifi").
        function row() {
            var list = findChild(page, "wifiList");
            tryVerify(function() { return list.count >= 3 && list.itemAtIndex(2) !== null; }, 2000);
            var item = null;
            for (var i = 0; i < list.count && !item; ++i)
                if (list.itemAtIndex(i).delegateService.name === "Someone else's wifi")
                    item = list.itemAtIndex(i);
            verify(item !== null);
            item.delegateService.connecting = false;
            connectSpy.target = item.delegateService;
            return item;
        }

        // connman does not join an 802.1X network it has no settings for:
        // the tap asks for them instead of sending a Connect bound to fail.
        function test_enterpriseNetworkAsksForItsSettings() {
            var item = row();
            item.delegateService.securityType = NetworkService.SecurityIEEE802;
            item.delegateService.saved = false;
            mouseClick(item);
            tryCompare(join, "opened", true, 2000);
            compare(connectSpy.count, 0, "a Connect was sent");
            verify(!join.adding);
            compare(join.ssid, item.delegateService.name);
        }

        // Once it has them, it is joined like any other.
        function test_savedEnterpriseNetworkConnects() {
            var item = row();
            item.delegateService.securityType = NetworkService.SecurityIEEE802;
            item.delegateService.saved = true;
            mouseClick(item);
            compare(connectSpy.count, 1, "no Connect was sent");
            wait(50);
            verify(!join.opened);
        }

        function fillPeap() {
            var fields = child("enterpriseFields");
            findChild(fields, "identity").text = "alice@example.org";
            findChild(fields, "password").text = "s3cret";
            findChild(fields, "anonymousIdentity").text = "anonymous@example.org";
        }

        function test_peapIsSentToTheWifiService() {
            join.openEnterprise("Corp");
            tryCompare(join, "opened", true, 2000);
            var button = child("joinButton");
            fillPeap();
            // System certificates and no domain: not until there is one.
            verify(!button.enabled);
            findChild(child("enterpriseFields"), "domain").text = "radius.example.org";
            tryCompare(button, "enabled", true, 1000);
            button.clicked();
            compare(fakeLuna.lastConnect(), {
                "ssid": "Corp", "wasCreatedWithJoinOther": false, "storeProfile": true,
                "security": { "securityType": "ieee8021x", "enterpriseSecurity": {
                    "eapType": "peap", "identity": "alice@example.org",
                    "passphrase": "s3cret", "phase2": "MSCHAPV2",
                    "anonymousIdentity": "anonymous@example.org",
                    "useSystemCertificates": true,
                    "domainSuffixMatch": "radius.example.org",
                    "ocsp": "request" } } });
            tryCompare(join, "opened", false, 2000);
        }

        // TLS has no password field, and wants a user certificate.
        function test_tlsFields() {
            join.openEnterprise("Corp");
            tryCompare(join, "opened", true, 2000);
            var fields = child("enterpriseFields");
            findChild(fields, "eapMethod").currentIndex = 2;    // TLS
            compare(fields.eap, "tls");
            verify(!findChild(fields, "password").visible);
            verify(!findChild(fields, "phase2").visible);
            verify(findChild(fields, "keyPassphrase").visible);
            findChild(fields, "identity").text = "alice";
            findChild(fields, "domain").text = "radius.example.org";
            verify(!child("joinButton").enabled);
            fields.clientCert = "/media/internal/downloads/alice.p12";
            tryCompare(child("joinButton"), "enabled", true, 1000);
            // A PKCS#12 file has the key in it; a PEM may come with one apart.
            verify(!findChild(fields, "privateKeyRow").visible);
            fields.clientCert = "/media/internal/downloads/alice.pem";
            verify(findChild(fields, "privateKeyRow").visible);
            fields.clientKey = "/media/internal/downloads/alice.key";
            child("joinButton").clicked();
            var sent = fakeLuna.lastConnect().security.enterpriseSecurity;
            compare(sent.clientCertFile, "/media/internal/downloads/alice.pem");
            compare(sent.privateKeyFile, "/media/internal/downloads/alice.key");
        }

        function test_refusalIsShown() {
            fakeLuna.connectReply = { "returnValue": false, "errorCode": 3,
                                      "errorText": "Invalid parameters" };
            join.openEnterprise("Corp");
            tryCompare(join, "opened", true, 2000);
            fillPeap();
            findChild(child("enterpriseFields"), "domain").text = "radius.example.org";
            child("joinButton").clicked();
            verify(join.opened, "the popup closed on a refusal");
            verify(child("joinMessage").text.indexOf("Invalid parameters") >= 0);
        }

        // The form stays up while the network is joined: it shows that it
        // is, and then why it was refused.
        function test_joiningIsShown() {
            fakeLuna.holdReply = true;
            join.openEnterprise("Corp");
            tryCompare(join, "opened", true, 2000);
            var busy = child("joinBusy");
            var indicator = child("joinBusyIndicator");
            verify(!busy.visible);
            verify(!indicator.running);
            fillPeap();
            findChild(child("enterpriseFields"), "domain").text = "radius.example.org";
            child("joinButton").clicked();
            verify(fakeLuna.held !== null, "no connect was sent");
            verify(busy.visible, "nothing says the network is being joined");
            verify(indicator.running);
            verify(!child("joinMessage").visible);
            verify(!child("joinButton").enabled);
            fakeLuna.held({ "payload": JSON.stringify({ "returnValue": false, "errorCode": 11,
                "errorText": "The network did not accept the sign-in details" }) });
            verify(!busy.visible);
            verify(!indicator.running);
            verify(child("joinMessage").visible);
            verify(child("joinMessage").text.indexOf("did not accept") >= 0);
            verify(join.opened);
        }

        function test_addHiddenNetwork() {
            mouseClick(findChild(page, "wifiJoinOtherRow"));
            tryCompare(join, "opened", true, 2000);
            verify(join.adding);
            compare(join.security, "psk");
            child("ssid").text = "Attic";
            child("passkey").text = "short";
            verify(!child("joinButton").enabled, "a 5 character WPA password");
            child("passkey").text = "long enough";
            tryCompare(child("joinButton"), "enabled", true, 1000);

            // Not in range: saved for later, and that is not an error.
            fakeLuna.connectReply = { "returnValue": false, "errorCode": 102,
                                      "errorText": "Network not found" };
            child("joinButton").clicked();
            compare(fakeLuna.lastConnect(), {
                "ssid": "Attic", "wasCreatedWithJoinOther": true, "storeProfile": true,
                "security": { "securityType": "psk",
                              "simpleSecurity": { "passKey": "long enough" } } });
            tryCompare(join, "opened", false, 2000);
        }

        function test_addEnhancedOpenNetwork() {
            join.openAdd();
            tryCompare(join, "opened", true, 2000);
            child("ssid").text = "Cafe";
            child("hidden").checked = false;
            child("security").currentIndex = 1;    // Enhanced Open
            verify(!child("passkey").visible);
            verify(!child("enterpriseFields").visible);
            child("joinButton").clicked();
            compare(fakeLuna.lastConnect(), {
                "ssid": "Cafe", "wasCreatedWithJoinOther": false, "storeProfile": true });
        }

        function test_ssidIsAtMost32Bytes() {
            join.openAdd();
            tryCompare(join, "opened", true, 2000);
            child("security").currentIndex = 0;    // None
            child("ssid").text = "éééééééééé"
                               + "ééééééx";    // 33 bytes
            verify(!child("joinButton").enabled);
            child("ssid").text = child("ssid").text.slice(0, -1);
            tryCompare(child("joinButton"), "enabled", true, 1000);
        }

        // The proxy of the connected network ("My Own Wifi"), from its
        // details.
        function test_proxyIsSaved() {
            var info = findChild(page, "networkInfoPopup");
            var list = findChild(page, "wifiList");
            tryVerify(function() { return list.itemAtIndex(0) !== null; }, 2000);
            var service = list.itemAtIndex(0).delegateService;
            verify(service.connected);
            service.proxyConfig = { "Method": "direct" };
            info.service = service;
            info.open();
            tryCompare(info, "opened", true, 2000);
            var done = findChild(info.contentItem, "wifiInfoDoneButton");
            compare(done.text, "Done");

            info._setProxy("mode", "manual");
            verify(!done.enabled, "a manual proxy without a host");
            info._setProxy("host", "proxy.example.org");
            info._setProxy("port", "3128");
            info._setProxy("bypass", "localhost, .example.org");
            compare(done.text, "Save");
            verify(done.enabled);
            done.clicked();
            compare(service.proxyConfig, { "Method": "manual",
                                           "Servers": ["proxy.example.org:3128"],
                                           "Excludes": ["localhost", ".example.org"] });
        }

        // The list says what each network is secured with, under its name.
        function test_listShowsSecurity() {
            var item = row();
            var label = findChild(item, "wifiSecurityLabel");
            verify(label !== null);
            item.delegateService.securityType = NetworkService.SecurityNone;
            compare(label.text, "Open");
            item.delegateService.securityType = NetworkService.SecurityIEEE802;
            compare(label.text, "WPA/WPA2/WPA3-Enterprise");
            verify(label.visible);
        }
    }
}
