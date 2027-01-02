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

// 2.12 for TapHandler, which the network rows need - see the delegate
import QtQuick 2.12
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

// Theme specific properties
import QtQuick.Controls.LuneOS 2.0

import "../Common"

// Units & font sizes
import LunaNext.Common 0.1
// Connman
import Connman 0.2
import LuneOS.Forms 1.0

import "WiFiSecurity.js" as WiFiSecurity
import "WiFiOrder.js" as WiFiOrder

BasePage {
    id: wifiPageId

    TechnologyModel {
        id: wifiModel
        objectName: "wifiTechnologyModel"
        name: "wifi"
    }

    /*
     * What the list shows: wifiModel's networks in WiFiOrder's order, which
     * a scan does not change. Kept in step by moves, so a row's delegate
     * survives a reorder, and not changed at all while a finger is on a
     * row: a hold opens the network that was under the finger.
     */
    ListModel {
        id: orderedNetworks
        objectName: "orderedNetworks"
    }
    property bool rowHeld: false
    onRowHeldChanged: if (!rowHeld) reorderNetworks()

    function reorderNetworks() {
        Qt.callLater(_applyNetworkOrder);
    }

    function _applyNetworkOrder() {
        if (rowHeld)
            return;
        var current = [], all = [];
        for (var i = 0; i < orderedNetworks.count; ++i)
            current.push(orderedNetworks.get(i).service);
        for (var k = 0; k < wifiModel.count; ++k)
            all.push(wifiModel.get(k));
        var steps = WiFiOrder.plan(current, WiFiOrder.sorted(all));
        for (var s = 0; s < steps.length; ++s) {
            var step = steps[s];
            if (step.op === "insert")
                orderedNetworks.insert(step.index, { "service": step.item });
            else if (step.op === "move")
                orderedNetworks.move(step.from, step.to, 1);
            else
                orderedNetworks.remove(step.index, step.count);
        }
    }

    Connections {
        target: wifiModel
        function onCountChanged() { wifiPageId.reorderNetworks(); }
        function onRowsInserted() { wifiPageId.reorderNetworks(); }
        function onRowsRemoved() { wifiPageId.reorderNetworks(); }
        function onModelReset() { wifiPageId.reorderNetworks(); }
    }

    Component.onCompleted: {
        retrieveProperties();
        reorderNetworks();
    }

    pageActionHeaderComponent: Component {
        Switch {
            id: wifiPowerSwitch

            Connections {
                target: wifiModel
                function onPoweredChanged () {
                    wifiPowerSwitch.checked=wifiModel.powered;
                }
            }
            checked: wifiModel.powered
            onCheckedChanged: wifiModel.powered=checked;
        }
    }

    ColumnLayout {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: Units.gu(1)
        // The page margin, and on a wide screen the width of a phone's
        // column in the middle, as SettingsPageContent gives the other pages
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - Units.gu(2), Units.gu(56))
        spacing: Units.gu(1)

        /* GroupBoxes look good! */
        GroupBox {
            Layout.fillWidth: true
            Layout.fillHeight: true

            title: "Choose a network"
            ColumnLayout {
                anchors.fill: parent

                ListView {
                    objectName: "wifiList"
                    // Rows: the group leaves only its edge above and below
                    readonly property bool isFormRow: true
                    Layout.fillWidth: true
                    // Out to the group's edges, as the list clips; the rows
                    // pad themselves
                    Layout.leftMargin: -Units.enyoPx(10)
                    Layout.rightMargin: -Units.enyoPx(10)
                    Layout.fillHeight: true
                    clip: true

                    model: orderedNetworks

                    delegate: ItemDelegate {
                        id: networkRow
                        objectName: hasService ? "wifiRow:" + delegateService.name : "wifiRow"
                        property NetworkService delegateService: model.service
                        // A network's place in the order: when it changes
                        // (joined, saved, forgotten), the list is reordered
                        readonly property string orderKey: hasService
                            ? WiFiOrder.group(delegateService) + "\n" + delegateService.name : ""
                        onOrderKeyChanged: wifiPageId.reorderNetworks()
                        // modelData goes null while the list rebuilds its rows
                        readonly property bool hasService: !!delegateService
                        // What connman is doing with it, or why it failed
                        readonly property string status: hasService
                            ? WiFiSecurity.rowStatus(delegateService.state, delegateService.error,
                                                     delegateService.connecting)
                            : ""
                        readonly property bool failed: hasService && delegateService.state === "failure"

                        // From the list, not the parent: a row on its way
                        // out has none
                        width: ListView.view ? ListView.view.width : 0
                        height: Units.enyoPx(54)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Units.enyoPx(10)
                            anchors.rightMargin: Units.enyoPx(10)

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Label {
                                    text: networkRow.hasService ? delegateService.name : ""
                                    font.bold: networkRow.hasService && delegateService.connected
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                    font.pixelSize: FontUtils.sizeToPixels("medium")
                                }
                                // What the network is secured with, as in
                                // its info popup: WPA2-Personal, Open...
                                // While connecting, or after it failed,
                                // what is happening instead.
                                Label {
                                    objectName: "wifiSecurityLabel"
                                    text: networkRow.status !== "" ? networkRow.status
                                          : networkRow.hasService
                                            ? WiFiSecurity.securityName(delegateService.securityType,
                                                                        delegateService.keyManagement)
                                            : ""
                                    color: networkRow.failed ? Colors.error : Colors.text
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                    font.pixelSize: FontUtils.sizeToPixels("small")
                                }
                            }
                            BusyIndicator {
                                objectName: "wifiConnectingIndicator"
                                running: networkRow.hasService && delegateService.connecting
                                visible: running
                                Layout.preferredHeight: Units.gu(3.2)
                                Layout.preferredWidth: Units.gu(3.2)
                            }
                            Image {
                                source: "../images/wifi/checkmark.png"
                                visible: networkRow.hasService && delegateService.connected

                                fillMode: Image.PreserveAspectFit
                                verticalAlignment: Image.AlignVCenter
                                horizontalAlignment: Image.AlignHCenter
                                Layout.preferredHeight: Units.gu(3.2)
                                Layout.preferredWidth: Units.gu(3.2)
                            }
                            Image {
                                source: "../images/secure-icon.png"
                                visible: networkRow.hasService
                                         && delegateService.securityType !== NetworkService.SecurityNone

                                fillMode: Image.PreserveAspectFit
                                verticalAlignment: Image.AlignVCenter
                                horizontalAlignment: Image.AlignHCenter
                                Layout.preferredHeight: Units.gu(3.2)
                                Layout.preferredWidth: Units.gu(1.5)
                            }
                            Image {
                                source: "../images/wifi/signal-icon-"
                                        + Math.floor((networkRow.hasService ? delegateService.strength : 0) / 25)
                                        + ".png"

                                fillMode: Image.PreserveAspectFit
                                verticalAlignment: Image.AlignVCenter
                                horizontalAlignment: Image.AlignHCenter
                                Layout.preferredHeight: Units.gu(3.2)
                                Layout.preferredWidth: Units.gu(3.2)
                            }
                        }
                        /*
                         * A Connect that connman refused or that failed. Not
                         * answering this is how the page went silent when
                         * connman still held an earlier attempt: every tap got
                         * InProgress and nothing at all happened on screen.
                         */
                        Connections {
                            target: delegateService
                            function onConnectRequestFailed(error) {
                                wifiPageId.connectFailed(delegateService, error);
                            }
                        }

                        // Show a separator between items
                        HorizontalSeparator {
                            anchors.bottom: parent.bottom
                            width: parent.width
                        }

                        /*
                         * A TapHandler and not a MouseArea, because this row
                         * lives in a ListView.
                         *
                         * MouseArea.pressAndHold does not survive being inside a
                         * Flickable: the list filters its children's mouse
                         * events, and the first move takes the grab away and
                         * cancels the hold timer with it. Measured with a
                         * synthesised press: perfectly still, the hold fires;
                         * four pixels of movement during it, and it never does -
                         * and four pixels is less than the ten pixel drag
                         * threshold, so the list does not even scroll. A finger
                         * planted on glass reports no movement, which is why
                         * this worked on a device and not with a mouse.
                         *
                         * A pointer handler is built to share a press with a
                         * Flickable rather than lose it, so the hold survives
                         * the drift and a real drag still scrolls the list.
                         */
                        TapHandler {
                            id: networkTap

                            // Set once the hold has fired, so the release that
                            // follows does not also toggle the connection - what
                            // MouseArea used to do for free by suppressing
                            // clicked() after pressAndHold().
                            property bool heldOpen: false

                            longPressThreshold: 0.8

                            onPressedChanged: {
                                if (pressed)
                                    networkTap.heldOpen = false;
                                wifiPageId.rowHeld = pressed;
                            }

                            onLongPressed: {
                                networkTap.heldOpen = true;
                                networkInfoPopup.service = delegateService;
                                networkInfoPopup.open();
                            }

                            onTapped: {
                                if (networkTap.heldOpen)
                                    return;

                                if(delegateService.connected) {
                                    delegateService.requestDisconnect();
                                }
                                else if(delegateService.connecting) {
                                    // Another Connect would only be refused
                                    // with InProgress: offer to stop instead.
                                    connectProblemPopup.showBusy(delegateService);
                                }
                                else {
                                    wifiPageId.connectTo(delegateService);
                                }
                            }
                        }
                    }

                    ScrollIndicator.vertical: ScrollIndicator { }
                }

                // A network that is not in the list - it hides its name, or
                // is not in range yet - or one to set up by hand. The same
                // icon box and gap as Scan QR code below, so the two labels
                // start at the same x.
                ItemDelegate {
                    id: joinOtherRow
                    objectName: "wifiJoinOtherRow"
                    Layout.fillWidth: true
                    // The height the row had when it was only a label, so
                    // the list keeps its room on a phone
                    Layout.preferredHeight: Units.gu(3.2)
                    leftPadding: 0
                    topPadding: 0
                    bottomPadding: 0
                    text: "Join Network"
                    onClicked: joinPopup.openAdd()

                    contentItem: RowLayout {
                        spacing: Units.gu(1)

                        Image {
                            source: "../images/icon-new.png"

                            Layout.preferredHeight: Units.gu(3.2)
                            Layout.preferredWidth: Units.gu(3.2)

                            fillMode: Image.PreserveAspectCrop
                            verticalAlignment: Image.AlignTop
                        }
                        Label {
                            Layout.fillWidth: true
                            text: joinOtherRow.text
                        }
                    }
                }

                // Join from the QR code another phone shows to share its
                // network, or the one on a router - see WiFiQrSupport.
                ItemDelegate {
                    id: scanQrRow
                    objectName: "wifiScanQrRow"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Units.gu(4.4)
                    leftPadding: 0
                    text: "Scan QR code"
                    onClicked: wifiQr.startScan()

                    contentItem: RowLayout {
                        spacing: Units.gu(1)

                        // A QR code's three finder squares, in the box the
                        // "+" of Join Network has, so both labels line up.
                        Item {
                            Layout.preferredHeight: Units.gu(3.2)
                            Layout.preferredWidth: Units.gu(3.2)

                            // icon-new.png's "+" fills the middle 22 of its 32
                            // pixels; draw the glyph the same size.
                            Item {
                                anchors.centerIn: parent
                                width: Math.round(parent.width * 22 / 32)
                                height: width

                                Repeater {
                                    model: [Qt.point(0, 0), Qt.point(1, 0), Qt.point(0, 1)]
                                    Rectangle {
                                        readonly property real side: parent.width * 0.4
                                        x: modelData.x * (parent.width - side)
                                        y: modelData.y * (parent.height - side)
                                        width: side
                                        height: side
                                        color: "transparent"
                                        border.width: Math.max(1, Math.round(side / 6))
                                        border.color: scanQrRow.palette.text

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: parent.side / 3
                                            height: width
                                            color: scanQrRow.palette.text
                                        }
                                    }
                                }
                                Rectangle {
                                    x: parent.width * 0.62
                                    y: parent.height * 0.62
                                    width: parent.width * 0.38
                                    height: width
                                    color: scanQrRow.palette.text
                                    opacity: 0.6
                                }
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            text: scanQrRow.text
                        }
                    }
                }
            }
        }

        // Press-and-hold is worth saying out loud: there is nothing on the
        // row itself to suggest a network has a details page behind it. On
        // a short screen - the Q25's square - the list has the room instead,
        // as AppPage does with its explanation line.
        ExplanationText {
            Layout.fillWidth: true
            visible: wifiPageId.Window.height >= Units.gu(60)
            text: "Your device automatically connects to known networks. "
                  + "Touch and hold a network to see its details."
        }
    }

    UserAgent {
        id: connmanUserAgent
        // Named parameters: Qt 6 warns on injected ones, and drops them in Qt 7.
        onUserInputRequested: function (servicePath, fields) {
            // A network joined from a QR code: the code has the answer.
            if (wifiQr.answerUserInput(servicePath, fields))
                return;

            // Find out the name of this servicePath
            var serviceName = "";
            for(var i=0; i<wifiModel.count; ++i) {
                var networkService = wifiModel.get(i);
                if(networkService.path === servicePath) {
                    serviceName = networkService.name;
                    break;
                }
            }

            popupLoader.setSource(Qt.resolvedUrl("WiFiProvidePassphrasePopup.qml"),
                                  {"agent": connmanUserAgent, "serviceName": serviceName, "requestedFields": fields});
        }
        // connman can cancel a pending request out from under the popup -
        // the network went out of range, or another client answered it
        // first. Left unhandled, the popup keeps showing a prompt the agent
        // has already discarded; submitting it then would silently do
        // nothing (UserAgent::sendUserReply() just warns and returns when
        // there is no request left to answer), which is exactly what
        // "entered a password and nothing happened" looks like from here.
        onUserInputCanceled: popupLoader.source = ""
    }

    WiFiNetworkInfoPopup {
        id: networkInfoPopup
        objectName: "networkInfoPopup"
        // For the dBm reading and the channel width, which connman has no
        // way to report - see the popup for why.
        luna: wifiPageId.luna
        // Nothing to keep once it is off screen, and holding the service
        // would keep this pinned to a network the list may have dropped.
        onClosed: service = null
        onShareRequested: (service) => wifiQr.share(service)
    }

    WiFiQrSupport {
        id: wifiQr
        objectName: "wifiQr"
        anchors.fill: parent
        wifiModel: wifiModel
        agent: connmanUserAgent
        luna: wifiPageId.luna
    }

    WiFiJoinNetworkPopup {
        id: joinPopup
        objectName: "joinPopup"
        luna: wifiPageId.luna
    }

    /*
     * Join a network from the list. connman asks connmanUserAgent for a
     * password it does not have; an 802.1X network it has no settings for it
     * does not join at all ("EAP type has not been found"), so that one is
     * set up through the Wi-Fi service, as Add network does.
     */
    function connectTo(service) {
        if (service.securityType === NetworkService.SecurityIEEE802 && !service.saved) {
            joinPopup.openEnterprise(service.name);
            return;
        }
        service.requestConnect();
    }

    WiFiConnectProblemPopup {
        id: connectProblemPopup
        objectName: "connectProblemPopup"
    }

    /*
     * Called with the D-Bus error's message; the error's name is in
     * lastConnectError, except for InProgress, which libconnman-qt reports
     * with an empty lastConnectError ("somebody has already asked").
     */
    function connectFailed(service, message) {
        var errorName = service.lastConnectError;
        if (errorName === "" || errorName === "net.connman.Error.InProgress") {
            connectProblemPopup.showBusy(service);
            return;
        }
        var text = connectProblemPopup.failureText(errorName, service.error, message);
        if (text !== "")
            connectProblemPopup.showFailure(service, text);
    }

    Loader {
        id: popupLoader
        objectName: "wifiPopupLoader"
        anchors.fill: parent

        onItemChanged: {
            if(item && item.onClosed) {
                item.onClosed.connect(function() {
                    // ensure the component is unlaaded
                    if(!item.visible) popupLoader.source = "";
                });
            }
        }
    }

    function retrieveProperties() {
        // nothing special to retrieve here
    }

    /*
     * Launched for one network from the status bar's Wi-Fi menu.
     *
     * A tap there on a network that wants a passphrase: the menu does not
     * connect to it itself, because connman asks the agent of whoever called
     * Connect and the menu has no field to type into. This page connects
     * instead, so connman asks connmanUserAgent above and the passphrase
     * popup comes up.
     *
     * A hold there ("view": "details"): the network's details, as a hold on
     * its row here shows them.
     *
     * "wifiQrCode": the text of a Wi-Fi QR code another app read (the Camera
     * app, say), to join the network it describes.
     */
    function handleLaunchParams(params) {
        var code = params.wifiQrCode !== undefined ? params.wifiQrCode
                 : (params.params ? params.params.wifiQrCode : undefined);
        if (typeof code === "string" && code !== "") {
            wifiQr.joinCode(code);
            return;
        }
        var target = params.target || (params.params ? params.params.target : undefined);
        if (!target || typeof target.servicePath !== "string" || target.servicePath === "")
            return;
        joinTarget.servicePath = target.servicePath;
        joinTarget.view = target.view === "details" ? "details" : "";
        joinTarget.giveUp.restart();
        joinTarget.tryJoin();
    }

    QtObject {
        id: joinTarget
        objectName: "joinTarget"

        property string servicePath: ""
        // "details" to show the network rather than connect to it
        property string view: ""

        function find() {
            for (var i = 0; i < wifiModel.count; ++i) {
                var service = wifiModel.get(i);
                if (service && service.path === servicePath)
                    return service;
            }
            return null;
        }

        function clear() {
            servicePath = "";
            view = "";
            serviceWatch.target = null;
            giveUp.stop();
        }

        function tryJoin() {
            if (servicePath === "")
                return;
            // On a first launch the list may not have the network yet:
            // wifiModel's countChanged comes back here.
            var service = find();
            if (!service)
                return;
            if (view === "details") {
                clear();
                networkInfoPopup.service = service;
                networkInfoPopup.open();
                return;
            }
            // A connect the menu began for a saved network is still being
            // unwound after it cancelled connman's request; another Connect
            // now would only get InProgress.
            if (service.connecting) {
                serviceWatch.target = service;
                return;
            }
            clear();
            if (!service.connected)
                wifiPageId.connectTo(service);
        }

        property Connections listWatch: Connections {
            target: wifiModel
            function onCountChanged() { joinTarget.tryJoin(); }
        }

        property Connections serviceWatch: Connections {
            target: null
            ignoreUnknownSignals: true
            function onConnectingChanged() { joinTarget.tryJoin(); }
        }

        // The network went out of range, or Wi-Fi is off: the list is there
        // for the user to pick from.
        property Timer giveUp: Timer {
            interval: 15000
            onTriggered: joinTarget.clear()
        }
    }
}
