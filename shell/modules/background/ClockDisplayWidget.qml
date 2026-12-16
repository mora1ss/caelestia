import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    readonly property string family: "Titan One"
    property date now: new Date()
    readonly property string hh: Qt.formatTime(now, "HH")
    readonly property string mm: Qt.formatTime(now, "mm")

    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.now = new Date() }

    Column {
        anchors.centerIn: parent
        spacing: -Math.round(Math.min(root.width, root.height) * 0.08)

        Text {
            text: root.hh
            color: Colours.palette.m3primary
            font.family: root.family
            font.pixelSize: Math.max(36, Math.round(Math.min(root.width * 0.55, root.height * 0.42)))
            font.weight: Font.Black
            renderType: Text.QtRendering
        }
        Text {
            text: root.mm
            color: Colours.palette.m3onSurface
            font.family: root.family
            font.pixelSize: Math.max(36, Math.round(Math.min(root.width * 0.55, root.height * 0.42)))
            font.weight: Font.Black
            renderType: Text.QtRendering
        }
    }
}
