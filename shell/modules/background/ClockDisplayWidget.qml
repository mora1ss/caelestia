import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    readonly property string family: "Titan One"
    readonly property date now: new Date()
    readonly property string hh: Qt.formatTime(now, "HH")
    readonly property string mm: Qt.formatTime(now, "mm")

    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }

    Column {
        anchors.centerIn: parent
        spacing: -Math.round(root.height * 0.05)

        Text {
            text: root.hh
            color: Colours.palette.m3primary
            font.family: root.family
            font.pixelSize: Math.max(32, Math.round(root.height * 0.38))
            font.bold: true
            renderType: Text.QtRendering
        }
        Text {
            text: root.mm
            color: Colours.palette.m3onSurface
            font.family: root.family
            font.pixelSize: Math.max(32, Math.round(root.height * 0.38))
            font.bold: true
            renderType: Text.QtRendering
        }
    }
}
