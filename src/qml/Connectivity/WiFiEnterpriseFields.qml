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
import QtQuick.Layouts 1.3

// Theme specific properties
import QtQuick.Controls.LuneOS 2.0
// Units & font sizes
import LunaNext.Common 0.1
import LuneOS.Forms 1.0

import "WiFiSecurity.js" as WiFiSecurity

/*
 * The fields of an 802.1X (WPA-Enterprise) network, in the order Android's
 * dialog has them: EAP method, phase 2, CA certificate, its domain, online
 * certificate status, user certificate, identity, anonymous identity and
 * password. Shared by the join popup of a network in the list and Add
 * network.
 *
 * Certificates are files picked from /media/internal/downloads, as the VPN
 * profiles pick theirs; wpa_supplicant reads them from there.
 */
Column {
    id: fields

    // The form as WiFiSecurity.enterpriseSecurity takes it
    readonly property var form: ({
        "eap": eapBox.currentValue,
        "phase2": phase2Box.currentValue,
        "caMode": caBox.currentValue,
        "caFile": caFile,
        "domain": domainField.text,
        "ocsp": ocspBox.currentValue,
        "identity": identityField.text,
        "anonymousIdentity": anonymousField.text,
        "password": passwordField.text,
        "clientCert": clientCert,
        "clientKey": clientKey,
        "keyPassphrase": keyPassField.text
    })
    readonly property string problem: WiFiSecurity.enterpriseProblem(form)

    property string caFile: ""
    property string clientCert: ""
    // A key of its own, for a certificate without one in its file
    property string clientKey: ""
    readonly property bool clientCertIsBundle: /\.(p12|pfx)$/i.test(clientCert)

    readonly property string eap: eapBox.currentValue || ""

    spacing: Units.gu(1)

    function clear() {
        eapBox.currentIndex = 0;
        phase2Box.currentIndex = 0;
        caBox.currentIndex = 0;
        ocspBox.currentIndex = 0;
        caFile = "";
        clientCert = "";
        clientKey = "";
        domainField.text = "";
        identityField.text = "";
        anonymousField.text = "";
        passwordField.text = "";
        keyPassField.text = "";
    }

    function _pick(hint, filters, done) {
        pickerLoader.setSource(Qt.resolvedUrl("../Common/FilePickerPopup.qml"),
                               { "nameFilters": filters, "hint": hint });
        pickerLoader.item.fileSelected.connect(done);
        pickerLoader.item.open();
    }

    function _fileName(path) {
        return path === "" ? "" : path.substring(path.lastIndexOf("/") + 1);
    }

    Label { text: "EAP method"; font.pixelSize: FontUtils.sizeToPixels("small") }
    ComboBox {
        id: eapBox
        objectName: "eapMethod"
        width: parent.width
        textRole: "text"
        valueRole: "value"
        model: WiFiSecurity.eapMethods
    }

    Label {
        visible: phase2Box.visible
        text: "Phase 2 authentication"
        font.pixelSize: FontUtils.sizeToPixels("small")
    }
    ComboBox {
        id: phase2Box
        objectName: "phase2"
        width: parent.width
        visible: count > 0
        textRole: "text"
        valueRole: "value"
        model: WiFiSecurity.phase2Methods(fields.eap)
    }

    Label {
        visible: caBox.visible
        text: "CA certificate"
        font.pixelSize: FontUtils.sizeToPixels("small")
    }
    ComboBox {
        id: caBox
        objectName: "caMode"
        width: parent.width
        visible: WiFiSecurity.usesCertificates(fields.eap)
        textRole: "text"
        valueRole: "value"
        model: WiFiSecurity.caModes
    }
    RowLayout {
        width: parent.width
        visible: caBox.visible && caBox.currentValue === "file"
        Label {
            Layout.fillWidth: true
            elide: Text.ElideMiddle
            text: fields.caFile !== "" ? fields._fileName(fields.caFile) : "No file chosen"
            color: fields.caFile !== "" ? Colors.text : Colors.secondaryText
        }
        Button {
            text: "Choose..."
            LuneOSButton.mainColor: LuneOSButton.secondaryColor
            onClicked: fields._pick("CA certificate", ["*.pem", "*.crt", "*.cer", "*.der"],
                                    function (path) { fields.caFile = path; })
        }
    }
    FormTextField {
        id: domainField
        objectName: "domain"
        width: parent.width
        visible: caBox.visible
        placeholderText: caBox.currentValue === "system" ? "Domain (required)" : "Domain (optional)"
        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhUrlCharactersOnly
    }

    Label {
        visible: ocspBox.visible
        text: "Online certificate status"
        font.pixelSize: FontUtils.sizeToPixels("small")
    }
    ComboBox {
        id: ocspBox
        objectName: "ocsp"
        width: parent.width
        visible: caBox.visible
        textRole: "text"
        valueRole: "value"
        model: WiFiSecurity.ocspModes
    }

    Label {
        visible: fields.eap === "tls"
        text: "User certificate"
        font.pixelSize: FontUtils.sizeToPixels("small")
    }
    RowLayout {
        width: parent.width
        visible: fields.eap === "tls"
        Label {
            Layout.fillWidth: true
            elide: Text.ElideMiddle
            text: fields.clientCert !== "" ? fields._fileName(fields.clientCert) : "No file chosen"
            color: fields.clientCert !== "" ? Colors.text : Colors.secondaryText
        }
        Button {
            text: "Choose..."
            LuneOSButton.mainColor: LuneOSButton.secondaryColor
            // A PKCS#12 file holds the key too; a .pem may as well.
            onClicked: fields._pick("User certificate", ["*.p12", "*.pfx", "*.pem"],
                                    function (path) {
                                        fields.clientCert = path;
                                        if (fields.clientCertIsBundle)
                                            fields.clientKey = "";
                                    })
        }
    }

    // A .p12 holds the key; a .pem may, or come with a .key file.
    Label {
        visible: keyRow.visible
        text: "Private key"
        font.pixelSize: FontUtils.sizeToPixels("small")
    }
    RowLayout {
        id: keyRow
        objectName: "privateKeyRow"
        width: parent.width
        visible: fields.eap === "tls" && fields.clientCert !== "" && !fields.clientCertIsBundle
        Label {
            Layout.fillWidth: true
            elide: Text.ElideMiddle
            text: fields.clientKey !== "" ? fields._fileName(fields.clientKey)
                                          : "In the certificate's file"
            color: fields.clientKey !== "" ? Colors.text : Colors.secondaryText
        }
        Button {
            text: "Choose..."
            LuneOSButton.mainColor: LuneOSButton.secondaryColor
            onClicked: fields._pick("Private key", ["*.key", "*.pem", "*.der"],
                                    function (path) { fields.clientKey = path; })
        }
    }
    FormTextField {
        id: keyPassField
        objectName: "keyPassphrase"
        width: parent.width
        visible: fields.eap === "tls"
        placeholderText: "Certificate password (if any)"
        echoMode: TextInput.Password
        revealable: true
        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
    }

    FormTextField {
        id: identityField
        objectName: "identity"
        width: parent.width
        placeholderText: "Identity"
        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhPreferLowercase
    }
    FormTextField {
        id: anonymousField
        objectName: "anonymousIdentity"
        width: parent.width
        visible: phase2Box.visible
        placeholderText: "Anonymous identity (optional)"
        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhPreferLowercase
    }
    FormTextField {
        id: passwordField
        objectName: "password"
        width: parent.width
        visible: WiFiSecurity.usesPassword(fields.eap)
        placeholderText: "Password"
        echoMode: TextInput.Password
        revealable: true
        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
    }

    Loader {
        id: pickerLoader
        width: 0
        height: 0
    }
}
