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

import "../src/qml/Connectivity"

/*
 * EsimQrFocus: while the eSIM QR scanner runs, a camera that can focus is
 * put in auto (or macro) focus and focused on the middle of the frame, then
 * again every interval; a camera with only continuous or fixed focus is left
 * alone, and the focus mode it had comes back when the scanner stops. Against
 * a stand-in for LuneOS.Camera's DroidCameraFactory.
 * Run with tests/run-tests.sh.
 */
Item {
    id: root

    Component {
        id: cameraComponent
        QtObject {
            property bool controlsReady: false
            property var supportedFocusModes: ["auto", "macro", "continuous", "infinity"]
            property string focusMode: "continuous"
            property int focusStatus: 0     // FocusIdle
            property var points: []
            function focusAt(x, y) { points.push([x, y]); }
        }
    }

    Component {
        id: focusComponent
        EsimQrFocus { interval: 200 }
    }

    TestCase {
        name: "EsimQrFocus"

        property var camera
        property var qrFocus

        function init() {
            camera = createTemporaryObject(cameraComponent, root);
            qrFocus = createTemporaryObject(focusComponent, root, {"camera": camera});
        }

        function test_autoFocusWhileScanning() {
            qrFocus.active = true;
            compare(camera.points.length, 0, "focused before the camera's controls were up");
            camera.controlsReady = true;
            compare(camera.focusMode, "auto");
            compare(camera.points.length, 1, "no focus pass when scanning started");
            compare(camera.points[0], [0.5, 0.5]);
            tryVerify(function () { return camera.points.length >= 3; }, 2000,
                      "no focus pass after the first");

            qrFocus.active = false;
            compare(camera.focusMode, "continuous", "the camera's focus mode was not given back");
            var n = camera.points.length;
            wait(500);
            compare(camera.points.length, n, "still focusing after the scanner stopped");
        }

        function test_macroWithoutAuto() {
            camera.supportedFocusModes = ["macro", "continuous"];
            camera.controlsReady = true;
            qrFocus.active = true;
            compare(camera.focusMode, "macro");
            compare(camera.points.length, 1);
        }

        function test_leftToTheHal_data() {
            return [
                { tag: "continuous only", modes: ["continuous"] },
                { tag: "fixed lens", modes: ["fixed"] },
                { tag: "nothing listed", modes: [] },
            ];
        }
        function test_leftToTheHal(data) {
            camera.supportedFocusModes = data.modes;
            camera.controlsReady = true;
            qrFocus.active = true;
            wait(500);
            compare(camera.focusMode, "continuous");
            compare(camera.points.length, 0);
            qrFocus.focusNow();
            compare(camera.points.length, 0, "a tap focused a camera left to the HAL");
        }

        // A pass still running is not cut short by the next
        function test_noPassOverAPass() {
            camera.controlsReady = true;
            qrFocus.active = true;
            compare(camera.points.length, 1);
            camera.focusStatus = qrFocus.focusRunning;
            wait(500);
            qrFocus.focusNow();
            compare(camera.points.length, 1);
            camera.focusStatus = 0;
            qrFocus.focusNow();
            compare(camera.points.length, 2, "a tap did not focus");
        }

        function test_givenBackWhenDestroyed() {
            camera.controlsReady = true;
            qrFocus.active = true;
            compare(camera.focusMode, "auto");
            qrFocus.destroy();
            wait(0);
            compare(camera.focusMode, "continuous");
        }

        function test_noCamera() {
            var f = createTemporaryObject(focusComponent, root, {"camera": null});
            f.active = true;
            f.focusNow();
            compare(f.focusMode, "");
        }
    }
}
