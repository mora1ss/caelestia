pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property int entryIndex
    property bool editMode: false
    property bool held: false
    property string title: ""
    property string icon: ""

    default property alias content: contentItem.data

    signal pressStarted(real x, real y)
    signal dragMoved(real x, real y)
    signal dragReleased()

    StyledRect {
        anchors.fill: parent
        radius: Tokens.rounding.large
        color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.72)
        border.width: root.editMode ? 1 : 0
        border.color: Qt.alpha(Colours.palette.m3primary, 0.6)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small
                visible: root.title !== ""

                MaterialIcon {
                    visible: root.icon !== ""
                    text: root.icon
                    color: Colours.palette.m3onSurfaceVariant
                    font.pointSize: Tokens.font.label.medium.pointSize
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.title
                    font: Tokens.font.label.large
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }
            }

            Item {
                id: contentItem
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.editMode
        hoverEnabled: true
        cursorShape: root.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => {
            root.pressStarted(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (pressed)
                root.dragMoved(mouse.x, mouse.y);
        }
        onReleased: root.dragReleased()
        onCanceled: root.dragReleased()
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.rounding.large
        visible: root.editMode
        color: "transparent"
        border.width: root.held ? 2 : 1
        border.color: root.held ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3outline, 0.5)
    }
}
