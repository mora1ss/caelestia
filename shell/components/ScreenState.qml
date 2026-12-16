import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property bool dashboard
    property bool utilities
    property bool sidebar

    // Text to put in the launcher's search field as it opens (e.g. wallpaper mode).
    // The launcher clears this as it takes it.
    property string launcherSearchRequest

    // Desktop widget editing
    property bool desktopEditMode
    property bool desktopAddMode

    // Dashboard state
    property int dashboardTab
    property date dashboardDate: new Date()
}
