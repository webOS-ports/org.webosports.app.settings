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

/*
 * Keeps the QR scanner's camera focused on the code.
 *
 * The camera comes up in the HAL's continuous focus, which is made for a
 * scene and leaves a code held a hand's width away blurred; zbar reads
 * nothing from that. So while the scanner runs, a lens that can focus is put
 * in "auto" focus ("macro" if it has no "auto") and focused on the middle of
 * the frame - where the aim guide is - straight away and every couple of
 * seconds after, the way barcode scanners on Android do it. The middle is
 * the middle in the sensor's frame too, however it is turned, so no mapping
 * from the view is needed. A tap on the preview focuses again at once. A lens
 * with only continuous or fixed focus is left to the HAL. When the scanner
 * stops, the camera gets back the focus mode it had.
 *
 * Kept apart from EsimQrScanner, which needs QtMultimedia and LuneOS.Camera,
 * so that it can be tested against a stand-in for the camera.
 */
QtObject {
    id: focusRoot

    // LuneOS.Camera's DroidCameraFactory, or a stand-in for it
    property var camera: null
    // The scanner's preview is running
    property bool active: false
    // DroidCameraFactory.FocusRunning: a pass is on, don't start another
    property int focusRunning: 1
    property int interval: 2500

    readonly property bool ready: active && camera !== null && camera !== undefined
                                  && camera.controlsReady === true
    // The focus mode set here, while it is; "" when the HAL has its own
    property string focusMode: ""
    property string _modeBefore: ""

    property Timer _timer: Timer {
        interval: focusRoot.interval
        repeat: true
        running: focusRoot.focusMode !== ""
        onTriggered: focusRoot.focusNow()
    }

    function _wantedMode() {
        var modes = camera.supportedFocusModes || [];
        if (modes.indexOf("auto") >= 0)
            return "auto";
        if (modes.indexOf("macro") >= 0)
            return "macro";
        return "";
    }

    function focusNow() {
        if (focusMode === "" || !ready || camera.focusStatus === focusRunning)
            return;
        camera.focusAt(0.5, 0.5);
    }

    function _start() {
        var mode = _wantedMode();

        if (mode === "")
            return;
        _modeBefore = camera.focusMode;
        camera.focusMode = mode;
        focusMode = mode;
        focusNow();
    }

    function _stop() {
        if (focusMode === "")
            return;
        focusMode = "";
        if (camera)
            camera.focusMode = _modeBefore;
    }

    onReadyChanged: {
        if (ready)
            _start();
        else
            _stop();
    }

    Component.onDestruction: _stop()
}
