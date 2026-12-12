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
import QtTest

import "../src/qml/Connectivity/WiFiSecurity.js" as WiFiSecurity

/*
 * What the Wi-Fi pages call a network's security, and what they send for an
 * enterprise network, a network added by hand and a proxy.
 * Run with tests/run-tests.sh.
 */
TestCase {
    name: "WiFiSecurity"

    function test_names_data() {
        return [
            { tag: "open", type: 1, km: [], name: "Open" },
            { tag: "open, old connman", type: 1, km: undefined, name: "Open" },
            { tag: "enhanced open", type: 1, km: ["owe"], name: "Enhanced Open" },
            { tag: "owe transition", type: 1, km: ["owe-transition"], name: "Enhanced Open" },
            { tag: "wep", type: 2, km: [], name: "WEP" },
            { tag: "wpa2", type: 3, km: ["wpa-psk"], name: "WPA2-Personal" },
            { tag: "wpa2/wpa3", type: 3, km: ["wpa-psk", "sae"], name: "WPA2/WPA3-Personal" },
            { tag: "wpa3", type: 3, km: ["sae"], name: "WPA3-Personal" },
            { tag: "wpa3 wi-fi 7", type: 3, km: ["sae-ext-key"], name: "WPA3-Personal" },
            { tag: "psk, old connman", type: 3, km: undefined, name: "WPA/WPA2/WPA3-Personal" },
            { tag: "sailfish psk-sae", type: 5, km: undefined, name: "WPA2/WPA3-Personal" },
            { tag: "wpa2-ent", type: 4, km: ["wpa-eap"], name: "WPA2-Enterprise" },
            { tag: "wpa2/3-ent", type: 4, km: ["wpa-eap", "wpa-eap-sha256"], name: "WPA2/WPA3-Enterprise" },
            { tag: "wpa3-ent", type: 4, km: ["wpa-eap-sha256"], name: "WPA3-Enterprise" },
            { tag: "192-bit", type: 4, km: ["wpa-eap-suite-b-192"], name: "WPA3-Enterprise 192-bit" },
            { tag: "ent, old connman", type: 4, km: undefined, name: "WPA/WPA2/WPA3-Enterprise" },
        ];
    }

    function test_names(data) {
        compare(WiFiSecurity.securityName(data.type, data.km), data.name);
    }

    function peapForm() {
        return { "eap": "peap", "phase2": "MSCHAPV2", "caMode": "system",
                 "caFile": "", "domain": " radius.example.org ", "ocsp": "request",
                 "identity": "alice@example.org", "anonymousIdentity": "anonymous@example.org",
                 "password": "s3cret", "clientCert": "", "clientKey": "", "keyPassphrase": "" };
    }

    function test_peap() {
        var form = peapForm();
        compare(WiFiSecurity.enterpriseProblem(form), "");
        compare(WiFiSecurity.enterpriseSecurity(form), {
            "eapType": "peap", "identity": "alice@example.org", "passphrase": "s3cret",
            "phase2": "MSCHAPV2", "anonymousIdentity": "anonymous@example.org",
            "useSystemCertificates": true, "domainSuffixMatch": "radius.example.org",
            "ocsp": "request" });
    }

    // There is no way to skip the certificate status check: anything else,
    // an old "none" included, asks for it.
    function test_ocsp_always_requested() {
        for (var i = 0; i < WiFiSecurity.ocspModes.length; ++i)
            verify(WiFiSecurity.ocspModes[i].value !== "none", "no Do not verify");
        compare(WiFiSecurity.ocspModes[0].value, "request");

        var form = peapForm();
        var modes = [["none", "request"], ["", "request"], [undefined, "request"],
                     ["require", "require"], ["require-all", "require-all"]];
        for (var j = 0; j < modes.length; ++j) {
            form.ocsp = modes[j][0];
            compare(WiFiSecurity.enterpriseSecurity(form).ocsp, modes[j][1], String(modes[j][0]));
        }

        form.eap = "pwd";
        verify(WiFiSecurity.enterpriseSecurity(form).ocsp === undefined, "pwd has no certificate");
    }

    function test_rowStatus_data() {
        return [
            { tag: "idle", state: "idle", error: "", connecting: false, text: "" },
            { tag: "connect sent", state: "idle", error: "", connecting: true, text: "Connecting\u2026" },
            { tag: "association", state: "association", error: "", connecting: true, text: "Connecting\u2026" },
            { tag: "configuration", state: "configuration", error: "", connecting: true,
              text: "Getting an IP address\u2026" },
            { tag: "ready", state: "ready", error: "", connecting: false, text: "" },
            { tag: "wrong psk", state: "failure", error: "invalid-key", connecting: false, text: "Wrong password" },
            { tag: "eap refused", state: "failure", error: "auth-failed", connecting: false,
              text: "Sign-in not accepted" },
            { tag: "certificate", state: "failure", error: "certificate-failed", connecting: false,
              text: "Server certificate not trusted" },
            { tag: "dhcp", state: "failure", error: "dhcp-failed", connecting: false,
              text: "No IP address from the network" },
            { tag: "unknown", state: "failure", error: "something-new", connecting: false,
              text: "Could not connect" },
        ];
    }

    function test_rowStatus(data) {
        compare(WiFiSecurity.rowStatus(data.state, data.error, data.connecting), data.text);
    }

    // System certificates without a domain would let any public CA's
    // customer pose as the network.
    function test_system_ca_needs_domain() {
        var form = peapForm();
        form.domain = "  ";
        verify(WiFiSecurity.enterpriseProblem(form) !== "");
        form.caMode = "file";
        form.caFile = "/media/internal/ca.pem";
        compare(WiFiSecurity.enterpriseProblem(form), "");
        var out = WiFiSecurity.enterpriseSecurity(form);
        compare(out.caCertFile, "/media/internal/ca.pem");
        verify(out.useSystemCertificates === undefined);
        verify(out.domainSuffixMatch === undefined);
    }

    function test_tls() {
        var form = peapForm();
        form.eap = "tls";
        form.password = "";
        verify(WiFiSecurity.enterpriseProblem(form) !== "", "a user certificate is needed");
        form.clientCert = "/media/internal/alice.p12";
        form.keyPassphrase = "pw";
        compare(WiFiSecurity.enterpriseProblem(form), "");
        var out = WiFiSecurity.enterpriseSecurity(form);
        compare(out.clientCertFile, "/media/internal/alice.p12");
        compare(out.privateKeyPassphrase, "pw");
        verify(out.passphrase === undefined);
        verify(out.phase2 === undefined);
        verify(out.anonymousIdentity === undefined);
    }

    function test_pwd() {
        var form = peapForm();
        form.eap = "pwd";
        form.domain = "";
        compare(WiFiSecurity.enterpriseProblem(form), "");
        compare(WiFiSecurity.enterpriseSecurity(form), {
            "eapType": "pwd", "identity": "alice@example.org", "passphrase": "s3cret" });
    }

    function test_phase2_falls_back_to_the_default() {
        var form = peapForm();
        form.eap = "ttls";
        form.phase2 = "MSCHAPV2";
        compare(WiFiSecurity.enterpriseSecurity(form).phase2, "MSCHAPV2");
        form.phase2 = "bogus";
        compare(WiFiSecurity.enterpriseSecurity(form).phase2, "PAP");
    }

    function test_add_network() {
        compare(WiFiSecurity.addNetworkRequest("home", "psk", "correct horse", false, null), {
            "ssid": "home", "wasCreatedWithJoinOther": false, "storeProfile": true,
            "security": { "securityType": "psk", "simpleSecurity": { "passKey": "correct horse" } } });
        compare(WiFiSecurity.addNetworkRequest("cafe", "owe", "", true, null), {
            "ssid": "cafe", "wasCreatedWithJoinOther": true, "storeProfile": true });
        var corp = WiFiSecurity.addNetworkRequest("corp", "ieee8021x", "", true, peapForm());
        compare(corp.security.securityType, "ieee8021x");
        compare(corp.security.enterpriseSecurity.eapType, "peap");
    }

    function test_passkeys() {
        compare(WiFiSecurity.passkeyProblem("psk", "12345678"), "");
        verify(WiFiSecurity.passkeyProblem("psk", "1234567") !== "");
        compare(WiFiSecurity.passkeyProblem("psk", new Array(65).join("a")), "");
        verify(WiFiSecurity.passkeyProblem("psk", new Array(65).join("g")) !== "");
        compare(WiFiSecurity.passkeyProblem("wep", "abcde"), "");
        compare(WiFiSecurity.passkeyProblem("wep", "0123456789"), "");
        verify(WiFiSecurity.passkeyProblem("wep", "abcdef") !== "");
        compare(WiFiSecurity.passkeyProblem("none", ""), "");
    }

    function test_proxy_round_trip_data() {
        return [
            { tag: "direct", config: { "Method": "direct" },
              form: { "mode": "none", "host": "", "port": "", "bypass": "", "pacUrl": "" } },
            { tag: "manual", config: { "Method": "manual", "Servers": ["proxy.example.org:3128"],
                                        "Excludes": ["localhost", "example.org"] },
              form: { "mode": "manual", "host": "proxy.example.org", "port": "3128",
                      "bypass": "localhost, example.org", "pacUrl": "" } },
            { tag: "manual v6", config: { "Method": "manual", "Servers": ["[fd00::1]:8080"],
                                           "Excludes": [] },
              form: { "mode": "manual", "host": "fd00::1", "port": "8080", "bypass": "", "pacUrl": "" } },
            { tag: "pac", config: { "Method": "auto", "URL": "http://wpad.example.org/proxy.pac" },
              form: { "mode": "auto", "host": "", "port": "", "bypass": "",
                      "pacUrl": "http://wpad.example.org/proxy.pac" } },
            { tag: "wpad", config: { "Method": "auto" },
              form: { "mode": "auto", "host": "", "port": "", "bypass": "", "pacUrl": "" } },
        ];
    }

    function test_proxy_round_trip(data) {
        var form = WiFiSecurity.proxyForm(data.config);
        compare(form, data.form);
        compare(WiFiSecurity.proxyProblem(form), "");
        compare(WiFiSecurity.proxyConfig(form), data.config);
    }

    function test_proxy_problems() {
        verify(WiFiSecurity.proxyProblem({ "mode": "manual", "host": "" }) !== "");
        verify(WiFiSecurity.proxyProblem({ "mode": "manual", "host": "a b" }) !== "");
        verify(WiFiSecurity.proxyProblem({ "mode": "manual", "host": "p", "port": "70000" }) !== "");
        verify(WiFiSecurity.proxyProblem({ "mode": "auto", "pacUrl": "file:///x.pac" }) !== "");
        compare(WiFiSecurity.proxyConfig({ "mode": "manual", "host": "p", "port": "",
                                           "bypass": " a,b ; c " }),
                { "Method": "manual", "Servers": ["p"], "Excludes": ["a", "b", "c"] });
    }

    function test_utf8_length() {
        compare(WiFiSecurity.utf8Length("cafe"), 4);
        compare(WiFiSecurity.utf8Length("caf\u00e9"), 5);
        compare(WiFiSecurity.utf8Length("\u20ac"), 3);
        compare(WiFiSecurity.utf8Length("\ud83d\udcf6"), 4);
    }

    function test_hotspot_qr() {
        compare(WiFiSecurity.hotspotQrSecurity("wpa3"), "sae");
        compare(WiFiSecurity.hotspotQrSecurity("wpa2-wpa3"), "psk");
        compare(WiFiSecurity.hotspotQrSecurity(""), "psk");
    }
}
