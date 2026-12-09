/*
 * (c) 2013 Simon Busch <morphis@gravedo.de>
 * (c) 2017 Christophe Chapuis <chris.chapuis@gmail.com>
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
 * The desktop test harness: the unified Settings app with its category drawer,
 * which is how every page is reached without a device. It is the same
 * SettingsMainWindow the unified app ships, with the Testing page added
 * (includeDev) and a plain window size, so a page can be tried at a phone or a
 * tablet size with "--profile".
 */
SettingsMainWindow {
    width: 400
    height: 800
    visible: true

    includeDev: true
}
