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
 * Wi-Fi security for the Wi-Fi pages, as plain functions so they can be
 * tested without a page: what a network's security is called, what the
 * enterprise form sends com.webos.service.wifi/connect, and how a proxy is
 * put to connman.
 *
 * NetworkService.securityType values, from libconnman-qt.
 */
var SecurityNone = 1;
var SecurityWEP = 2;
var SecurityPSK = 3;
var SecurityIEEE802 = 4;
// Sailfish's connman reports these; LuneOS's says psk and KeyManagement
var SecurityPSKSAE = 5;
var SecuritySAE = 6;

function _has(list, names) {
    for (var i = 0; i < names.length; ++i) {
        if (list.indexOf(names[i]) >= 0)
            return true;
    }
    return false;
}

/*
 * The name other systems give a network's security. keyManagement is
 * connman's KeyManagement (the AKMs its access points offer, LuneOS's
 * connman only); without it psk and 802.1X networks get the names that fit
 * all of WPA, WPA2 and WPA3.
 */
function securityName(securityType, keyManagement) {
    var km = keyManagement || [];
    var sae = _has(km, ["sae", "ft-sae", "sae-ext-key", "ft-sae-ext-key"]);
    var psk = _has(km, ["wpa-psk", "wpa-psk-sha256", "wpa-ft-psk"]);
    var eap = _has(km, ["wpa-eap", "wpa-ft-eap"]);
    var eap256 = _has(km, ["wpa-eap-sha256"]);
    var suiteB = _has(km, ["wpa-eap-suite-b-192"]);

    switch (securityType) {
    case SecurityNone:
        return _has(km, ["owe", "owe-transition"]) ? "Enhanced Open" : "Open";
    case SecurityWEP:
        return "WEP";
    case SecurityPSKSAE:
        return "WPA2/WPA3-Personal";
    case SecuritySAE:
        return "WPA3-Personal";
    case SecurityPSK:
        if (sae && psk)
            return "WPA2/WPA3-Personal";
        if (sae)
            return "WPA3-Personal";
        if (psk)
            return "WPA2-Personal";
        return "WPA/WPA2/WPA3-Personal";
    case SecurityIEEE802:
        if (suiteB && !eap && !eap256)
            return "WPA3-Enterprise 192-bit";
        if (eap256 && !eap)
            return "WPA3-Enterprise";
        if (eap256)
            return "WPA2/WPA3-Enterprise";
        if (eap)
            return "WPA2-Enterprise";
        return "WPA/WPA2/WPA3-Enterprise";
    default:
        return "";
    }
}

/* --- the enterprise (802.1X) form -------------------------------------- */

var eapMethods = [
    { "value": "peap", "text": "PEAP" },
    { "value": "ttls", "text": "TTLS" },
    { "value": "tls", "text": "TLS" },
    { "value": "pwd", "text": "PWD" }
];

/* Inner methods per EAP method, the first is the default. */
function phase2Methods(eap) {
    switch (eap) {
    case "peap":
        return [ { "value": "MSCHAPV2", "text": "MSCHAPV2" },
                 { "value": "GTC", "text": "GTC" } ];
    case "ttls":
        return [ { "value": "PAP", "text": "PAP" },
                 { "value": "MSCHAP", "text": "MSCHAP" },
                 { "value": "MSCHAPV2", "text": "MSCHAPV2" },
                 { "value": "GTC", "text": "GTC" } ];
    default:
        return [];
    }
}

/*
 * How the server's certificate is checked. There is deliberately no "do not
 * check": Android dropped it too, as it gives the password to anyone who
 * puts up an access point with the network's name.
 */
var caModes = [
    { "value": "system", "text": "Use system certificates" },
    { "value": "file", "text": "Choose a certificate file" }
];

// No "Do not verify": the server's certificate status is always asked for.
// "request" still joins a server that does not send one, but not one whose
// certificate is revoked.
var ocspModes = [
    { "value": "request", "text": "Request certificate status" },
    { "value": "require", "text": "Require certificate status" },
    { "value": "require-all", "text": "Require all certificate statuses" }
];

function usesPassword(eap) {
    return eap === "peap" || eap === "ttls" || eap === "pwd";
}

function usesCertificates(eap) {
    // EAP-PWD authenticates both ends with the password alone.
    return eap !== "pwd";
}

function _trim(text) {
    return (text || "").trim();
}

/*
 * What is missing before the form can be sent, as a sentence, or "" when
 * nothing is. form: { eap, phase2, caMode, caFile, domain, ocsp, identity,
 * anonymousIdentity, password, clientCert, clientKey, keyPassphrase }.
 */
function enterpriseProblem(form) {
    var eap = form.eap;

    if (["peap", "ttls", "tls", "pwd"].indexOf(eap) < 0)
        return "Choose an EAP method.";
    if (_trim(form.identity) === "")
        return "Enter an identity.";
    if (usesPassword(eap) && (form.password || "") === "")
        return "Enter the password.";
    if (eap === "tls" && _trim(form.clientCert) === "")
        return "Choose a user certificate.";
    if (usesCertificates(eap)) {
        if (form.caMode === "file" && _trim(form.caFile) === "")
            return "Choose the CA certificate.";
        // Without a domain anybody with a certificate from any public CA
        // could pose as the network, so Android requires one too.
        if (form.caMode === "system" && _trim(form.domain) === "")
            return "Enter the domain of the network's server.";
    }
    return "";
}

function _ocspMode(mode) {
    for (var i = 0; i < ocspModes.length; ++i) {
        if (ocspModes[i].value === mode)
            return mode;
    }
    return ocspModes[0].value;
}

/* enterpriseSecurity for com.webos.service.wifi/connect */
function enterpriseSecurity(form) {
    var eap = form.eap;
    var out = { "eapType": eap, "identity": _trim(form.identity) };

    if (usesPassword(eap))
        out.passphrase = form.password;

    var phase2 = phase2Methods(eap);
    if (phase2.length > 0) {
        var inner = form.phase2;
        var known = false;
        for (var i = 0; i < phase2.length; ++i) {
            if (phase2[i].value === inner)
                known = true;
        }
        out.phase2 = known ? inner : phase2[0].value;
        if (_trim(form.anonymousIdentity) !== "")
            out.anonymousIdentity = _trim(form.anonymousIdentity);
    }

    if (usesCertificates(eap)) {
        if (form.caMode === "file")
            out.caCertFile = _trim(form.caFile);
        else
            out.useSystemCertificates = true;
        if (_trim(form.domain) !== "")
            out.domainSuffixMatch = _trim(form.domain);
        out.ocsp = _ocspMode(form.ocsp);
    }

    if (eap === "tls") {
        out.clientCertFile = _trim(form.clientCert);
        if (_trim(form.clientKey) !== "")
            out.privateKeyFile = _trim(form.clientKey);
        if ((form.keyPassphrase || "") !== "")
            out.privateKeyPassphrase = form.keyPassphrase;
    }

    return out;
}

/* --- Add network --------------------------------------------------------- */

/*
 * What Add network offers, and what each is to the adapter's connect:
 * securityType, and which form it needs. Enhanced Open is an open network
 * to connman, which joins it with OWE where the access point offers it.
 */
var addNetworkSecurities = [
    { "value": "none", "text": "None", "securityType": "none" },
    { "value": "owe", "text": "Enhanced Open", "securityType": "none" },
    { "value": "wep", "text": "WEP", "securityType": "wep" },
    { "value": "psk", "text": "WPA/WPA2/WPA3-Personal", "securityType": "psk" },
    { "value": "ieee8021x", "text": "WPA/WPA2/WPA3-Enterprise", "securityType": "ieee8021x" }
];

function addNetworkSecurityType(value) {
    for (var i = 0; i < addNetworkSecurities.length; ++i) {
        if (addNetworkSecurities[i].value === value)
            return addNetworkSecurities[i].securityType;
    }
    return "";
}

/* An SSID is at most 32 bytes, of UTF-8 when it is text. */
function utf8Length(text) {
    var n = 0;
    for (var i = 0; i < text.length; ++i) {
        var c = text.charCodeAt(i);
        if (c < 0x80)
            n += 1;
        else if (c < 0x800)
            n += 2;
        else if (c >= 0xd800 && c <= 0xdbff && i + 1 < text.length) {
            n += 4;   // a surrogate pair is one code point
            ++i;
        } else
            n += 3;
    }
    return n;
}

/* What a WPA passphrase or WEP key has to be, "" when it is fine. */
function passkeyProblem(security, passkey) {
    var key = passkey || "";
    if (security === "psk") {
        if (/^[0-9a-fA-F]{64}$/.test(key))
            return "";
        if (key.length < 8 || key.length > 63)
            return "The password has 8 to 63 characters.";
        return "";
    }
    if (security === "wep") {
        if ([5, 13].indexOf(key.length) >= 0)
            return "";
        if ([10, 26].indexOf(key.length) >= 0 && /^[0-9a-fA-F]+$/.test(key))
            return "";
        return "A WEP key has 5 or 13 characters, or 10 or 26 hex digits.";
    }
    return "";
}

/*
 * The connect request for a network added by hand. hidden: whether the
 * network does not broadcast its name (wasCreatedWithJoinOther). It is
 * stored, so it is joined when it comes into range.
 */
function addNetworkRequest(ssid, security, passkey, hidden, form) {
    var securityType = addNetworkSecurityType(security);
    var request = {
        "ssid": ssid,
        "wasCreatedWithJoinOther": hidden === true,
        "storeProfile": true
    };

    if (securityType === "wep" || securityType === "psk") {
        request.security = { "securityType": securityType,
                             "simpleSecurity": { "passKey": passkey } };
    } else if (securityType === "ieee8021x") {
        request.security = { "securityType": securityType,
                             "enterpriseSecurity": enterpriseSecurity(form) };
    }
    return request;
}

/* --- proxy ---------------------------------------------------------------- */

/*
 * connman's Proxy.Configuration as the form shows it: mode "none", "manual"
 * (host, port, bypass for Excludes) or "auto" (pacUrl, "" for WPAD).
 */
function proxyForm(config) {
    var c = config || {};
    var form = { "mode": "none", "host": "", "port": "", "bypass": "", "pacUrl": "" };

    if (c.Method === "manual") {
        form.mode = "manual";
        var server = (c.Servers && c.Servers.length > 0) ? String(c.Servers[0]) : "";
        // "[v6]:port", "host:port" or "host"
        var m = /^\[([^\]]+)\](?::(\d+))?$/.exec(server) || /^([^:]+)(?::(\d+))?$/.exec(server);
        if (m) {
            form.host = m[1];
            form.port = m[2] || "";
        } else {
            form.host = server;
        }
        form.bypass = (c.Excludes || []).join(", ");
    } else if (c.Method === "auto") {
        form.mode = "auto";
        form.pacUrl = c.URL || "";
    }
    return form;
}

function proxyProblem(form) {
    if (form.mode === "manual") {
        var host = _trim(form.host);
        if (host === "" || /[\s\/]/.test(host))
            return "Enter the proxy's host name.";
        var port = _trim(form.port);
        if (port !== "" && !(/^\d+$/.test(port) && +port >= 1 && +port <= 65535))
            return "The port is a number from 1 to 65535.";
    } else if (form.mode === "auto") {
        var url = _trim(form.pacUrl);
        if (url !== "" && !/^https?:\/\/\S+$/i.test(url))
            return "The PAC address is an http or https URL.";
    }
    return "";
}

function proxyConfig(form) {
    if (form.mode === "manual") {
        var host = _trim(form.host);
        if (host.indexOf(":") >= 0)
            host = "[" + host + "]";
        var port = _trim(form.port);
        var excludes = (form.bypass || "").split(/[\s,;]+/).filter(function (s) {
            return s !== "";
        });
        return { "Method": "manual",
                 "Servers": [ port !== "" ? host + ":" + port : host ],
                 "Excludes": excludes };
    }
    if (form.mode === "auto") {
        var url = _trim(form.pacUrl);
        return url !== "" ? { "Method": "auto", "URL": url } : { "Method": "auto" };
    }
    return { "Method": "direct" };
}

/* --- hotspot ---------------------------------------------------------------- */

var hotspotSecurities = [
    { "value": "wpa2", "text": "WPA2-Personal" },
    { "value": "wpa2-wpa3", "text": "WPA2/WPA3-Personal" },
    { "value": "wpa3", "text": "WPA3-Personal" }
];

/* The QR code security for a hotspot: WPA3 only is "SAE", else "WPA". */
function hotspotQrSecurity(tetheringSecurity) {
    return tetheringSecurity === "wpa3" ? "sae" : "psk";
}

/*
 * Why connman gave up on a network (its service's Error), in a few words
 * for the network's row.
 */
function failureReason(error) {
    switch (error) {
    case "invalid-key":
        return "Wrong password";
    case "auth-failed":
    case "login-failed":
        return "Sign-in not accepted";
    case "certificate-failed":
        return "Server certificate not trusted";
    case "dhcp-failed":
        return "No IP address from the network";
    case "out-of-range":
        return "Out of range";
    case "blocked":
        return "Blocked";
    case "online-check-failed":
        return "No internet access";
    }
    return "Could not connect";
}

/*
 * What a network's row says under its name while connman works on it, or
 * after it failed; "" when there is nothing to say (the row shows the
 * security then). connecting: libconnman-qt's, which is also true while a
 * Connect it sent has not been answered yet.
 */
function rowStatus(state, error, connecting) {
    switch (state) {
    case "association":
        return "Connecting\u2026";
    case "configuration":
        return "Getting an IP address\u2026";
    case "failure":
        return failureReason(error);
    }
    return connecting ? "Connecting\u2026" : "";
}
