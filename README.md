System Settings
===============

Summary
-------
QML based system settings application for the webOS ports project.

Description
-----------

Two ways it is shipped
----------------------

The settings pages are shipped in two shapes, from the one set of QML:

* **Separate apps (the default).** Every category - Wi-Fi, Bluetooth, eSIM and
  the rest - installs as its own app `org.webosports.app.settings.<category>`
  with its own launcher icon. Each runs `GenericCategoryWindow`, which looks its
  own appId up and shows that single page. This is how settings has always been
  reached, and nothing about it changes.

* **One unified app.** `org.webosports.app.settings` installs a single launcher
  icon that opens `SettingsMainWindow`: a left drawer listing every category,
  grouped by section, that opens the one you pick through the same
  `GenericCategoryWindow` loader, with a Back key in the header to return to the
  list. It installs hidden (`visible:false`); the shell shows it in place of the
  separate apps when the `unifiedSettingsApp` tweak (owner `luna-next-cardshell`)
  is on, by flipping the two sets' launch-point visibility. The app itself reads
  no tweak - the choice is the shell's to honour.

Both shapes share one list of categories, `src/qml/SettingsModel.js` (sections,
order, titles, icons and page sources), so the drawer and the per-app map can
never drift apart.

Usage
-----

Using QtCreator, you can start testing the application by opening "settingsapp.qmlproject".
It expects "luneos-components" to be checked out in the folder beside
org.webosports.app.settings: "modules" provides the LuneOS style, and "test/imports"
provides the desktop stand-ins for the LS2 services, so the pages show and keep real
values instead of failing every call.

On Qt 6 the style is named by its module URI rather than by a path, so set this in the
run environment:

```
QT_QUICK_CONTROLS_STYLE=QtQuick.Controls.LuneOS
```

From a terminal the whole thing is:

```
QT_QUICK_CONTROLS_STYLE=QtQuick.Controls.LuneOS qml \
    -I ../luneos-components/test/imports -I ../luneos-components/modules \
    src/qml/main.qml -- --profile=tp
```

The application opens with the category drawer showing; picking an entry switches to
that settings page. "--profile" chooses the device the run pretends to be, which is what
the pages lay themselves out for: "tp" for a TouchPad, "n5" or "gnex" for a phone,
"desktop" for a small window. Every page is meant to work on both, so it is worth trying
a page at a phone size as well as a tablet one.

Tests
-----

The QML tests run on the development machine, with no device: luneos-components'
"test/imports" stand in for the services. They need a built luneos-components checkout
(qmake6 && make at its top), beside this one or named by LUNEOS_COMPONENTS:

```
QT_QPA_PLATFORM=offscreen tests/run-tests.sh
```

The tests/tst_*.qml run once. tests/screens/tst_screens.qml opens every page the
category window knows, as the device does, once per device size in PROFILES - by
default "mindphone" (480x800), "q25" (720x720), "tp" (1024x768) and "radon" (720x1600,
with a notch and rounded corners). It checks that the header and the page are there,
have a size and sit inside the window, that the page does not scroll sideways, that the
header's title is not cut off, that no text runs to the edge of the screen and that on
the TouchPad the page is a column in the middle, and saves each page as build/test-output/ui/<profile>-<page>.png to look at. Pick the sizes
with, for example, `PROFILES="q25 radon" tests/run-tests.sh`; `PROFILES=` runs only the
tests that do not depend on the screen.

Services that are not there yet
-------------------------------

Some pages are written against services LuneOS does not have yet. They show a "Not
available on this device" notice rather than offering switches that go nowhere, and come
to life on their own once something answers. docs/missing-services.md lists which pages
those are and the exact contract each one expects, so the service can be written to fit.

Creating a new settings page
----------------------------

Let's suppose you want to add a new setting XXX, corresponding to the
new app org.webosports.app.settings.XXX

This is partially automated. Here are the remaining manual tasks:
* Create a dedicated XXX.qml file in the corresponding folder (General, Connectivity...)
* Eventually create a dedicated icon in images/icons
* Follow the best practices given in Testing/ExamplePage.qml
* Add an entry for it to the "categories" list in src/qml/SettingsModel.js, in
  its section and in alphabetical order by title (this feeds both the separate
  app's page map and the unified app's drawer)
* Create the dedicated appinfo.XXX.json file in data/
* Add XXX to the list of "CATEGORY" list in data/CMakeLists.txt

## Contributing

If you want to contribute you can just start with cloning the repository and make your
contributions. We're using a pull-request based development and utilizing github for the
management of those. All developers must provide their contributions as pull-request and
github and at least one of the core developers needs to approve the pull-request before it
can be merged.

Please refer to http://www.webos-ports.org/wiki/Communications for information about how to
contact the developers of this project.
