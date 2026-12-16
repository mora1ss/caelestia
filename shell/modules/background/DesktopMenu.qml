pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.effects
import qs.services

Item {
    id: root

    property bool open
    property point at

    signal chosen(entryId: string)

    function popup(x: real, y: real): void {
        root.at = Qt.point(x, y);
        root.open = true;
    }

    visible: menu.opacity > 0

    MouseArea {
        anchors.fill: parent
        enabled: root.open
        acceptedButtons: Qt.AllButtons
        onPressed: root.open = false
    }

    StyledRect {
        id: menu

        x: Math.max(Tokens.padding.small, Math.min(root.at.x, root.width - width - Tokens.padding.small))
        y: Math.max(Tokens.padding.small, Math.min(root.at.y, root.height - height - Tokens.padding.small))
        implicitWidth: Math.max(220, column.implicitWidth + Tokens.padding.extraSmall * 2)
        implicitHeight: column.implicitHeight + Tokens.padding.extraSmall * 2
        width: implicitWidth
        height: implicitHeight
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainerLow
        enabled: root.open
        opacity: root.open ? 1 : 0
        transformOrigin: Item.TopLeft
        scale: root.open ? 1 : 0.92

        Behavior on opacity {
            Anim { type: Anim.FastEffects }
        }
        Behavior on scale {
            Anim { type: Anim.FastSpatial }
        }

        Elevation {
            anchors.fill: parent
            z: -1
            radius: parent.radius
            level: 2
        }

        ColumnLayout {
            id: column

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall
            spacing: 0

            Entry {
                entryId: "editDesktop"
                icon: "edit"
                label: Tr.tr("Edit desktop")
            }
            Entry {
                entryId: "addWidgets"
                icon: "widgets"
                label: Tr.tr("Add widgets")
            }
            Entry {
                entryId: "wallpaper"
                icon: "wallpaper"
                label: Tr.tr("Change wallpaper")
            }
        }
    }

    component Entry: Item {
        id: entry

        required property string entryId
        required property string icon
        required property string label

        implicitWidth: row.implicitWidth + Tokens.padding.medium * 2
        implicitHeight: row.implicitHeight + Tokens.padding.small * 2

        StateLayer {
            radius: Tokens.rounding.medium
            onClicked: {
                root.open = false;
                root.chosen(entry.entryId);
            }
        }

        RowLayout {
            id: row

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Tokens.padding.medium
            anchors.rightMargin: Tokens.padding.medium
            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: entry.icon
                color: Colours.palette.m3onSurfaceVariant
            }

            StyledText {
                Layout.fillWidth: true
                text: entry.label
                font: Tokens.font.body.medium
            }
        }
    }
}
