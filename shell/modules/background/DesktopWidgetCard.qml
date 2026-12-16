pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property int entryIndex
    property bool editMode: false
    property bool held: false
    property string widgetName: ""

    default property alias content: contentItem.data

    signal pressStarted(real x, real y)
    signal dragMoved(real x, real y)
    signal dragReleased()
    signal resizeStep(int dw, int dh)

    StyledRect {
        anchors.fill: parent
        radius: Tokens.rounding.large
        color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.78)
        border.width: root.editMode ? 1 : 0
        border.color: Qt.alpha(Colours.palette.m3outline, 0.5)

        Item {
            id: contentItem
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
        }
    }

    // Edit overlay
    Rectangle {
        anchors.fill: parent
        radius: Tokens.rounding.large
        visible: root.editMode
        color: root.held ? Qt.alpha(Colours.palette.m3primary, 0.08) : "transparent"
        border.width: root.held ? 2 : 1
        border.color: root.held ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3primary, 0.35)

        StyledText {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: Tokens.padding.small
            visible: root.editMode
            text: root.widgetName
            font: Tokens.font.label.small
            color: Colours.palette.m3onSurfaceVariant
            z: 5
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.editMode
        hoverEnabled: true
        z: 10
        cursorShape: root.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => root.pressStarted(mouse.x, mouse.y)
        onPositionChanged: mouse => {
            if (pressed)
                root.dragMoved(mouse.x, mouse.y);
        }
        onReleased: root.dragReleased()
        onCanceled: root.dragReleased()
        onWheel: wheel => {
            const step = wheel.angleDelta.y > 0 ? 1 : -1;
            if (wheel.modifiers & Qt.ShiftModifier)
                root.resizeStep(step, 0);
            else
                root.resizeStep(0, step);
        }
    }
}
