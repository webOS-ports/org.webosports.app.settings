macro(install_symlink filepath sympath)
    install(CODE "execute_process(COMMAND ${CMAKE_COMMAND} -E create_symlink ${filepath} \$ENV{DESTDIR}/${sympath})")
    install(CODE "message(\"-- Created symlink: ${sympath} -> ${filepath}\")")
endmacro(install_symlink)

# For each category, install the appinfo and the LS2 json files
foreach(CATEGORY
  accessibility
  appearance
  applications
  battery
  bluetooth
  buttons
  cellbroadcast
  certificate
  circlesearch
  dateandtime
  deviceinfo
  devmodeswitcher
  display
  encryption
  esim
  exhibitionpreferences
  faceunlock
  fingerprint
  help
  languagepicker
  location
  networksettings
  nfc
  notifications
  printmanager
  screenlock
  searchpreferences
  soundsandalerts
  storage
  tethering
  textassist
  updates
  usb
  vpn
  wifi)
  # for a new category, just add the name up there.
  # it will correspond to the app name suffix put after org.webosports.app.settings.

    # install the appinfo.json for this category
    set(APPINFO_JSON_${CATEGORY} appinfo.${CATEGORY}.json)
    install(FILES ${APPINFO_JSON_${CATEGORY}}
            DESTINATION ${WEBOS_INSTALL_WEBOS_APPLICATIONSDIR}/org.webosports.app.settings.${CATEGORY}
            RENAME appinfo.json)

    install_symlink(${APP_DIR}/qml ${WEBOS_INSTALL_WEBOS_APPLICATIONSDIR}/org.webosports.app.settings.${CATEGORY}/qml)
endforeach()

# The unified Settings app (org.webosports.app.settings): one launcher icon for
# every page, shown in place of the separate per-category apps above when the
# shell's "unifiedSettingsApp" tweak is on. It is installed hidden
# (visible:false in its appinfo.json); the separate apps stay the default, and
# the shell is what flips the launch points' visibility between the two sets.
install(FILES appinfo.json
        DESTINATION ${WEBOS_INSTALL_WEBOS_APPLICATIONSDIR}/org.webosports.app.settings)
install_symlink(${APP_DIR}/qml ${WEBOS_INSTALL_WEBOS_APPLICATIONSDIR}/org.webosports.app.settings/qml)

add_custom_target(AppInfoFiles SOURCES ${APPINFO_JSON_ALL})
