pragma ComponentBehavior: Bound

import "../../utils/widgetcatalog.js" as Catalog
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

Item {
    id: root

    required property var screenState
    required property Item widgetsHost

    visible: opacity > 0
    opacity: screenState?.desktopAddMode ? 1 : 0

    Behavior on opacity { Anim { type: Anim.FastEffects } }

    StyledRect {
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 40)
        implicitHeight: col.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainerLow

        ColumnLayout {
            id: col
            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Add widgets")
                    font: Tokens.font.title.medium
                    color: Colours.palette.m3onSurface
                }
                StyledText {
                    text: Tr.tr("Click to add, then drag to place")
                    font: Tokens.font.label.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            Repeater {
                model: Catalog.widgets

                delegate: StyledRect {
                    id: item
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: row.implicitHeight + Tokens.padding.medium * 2
                    radius: Tokens.rounding.medium
                    color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.8)

                    StateLayer {
                        radius: item.radius
                        onClicked: {
                            root.widgetsHost.addWidget(item.modelData.id);
                            root.screenState.desktopAddMode = false;
                        }
                    }

                    RowLayout {
                        id: row
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Tokens.padding.medium
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: item.modelData.icon
                            color: Colours.palette.m3primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText { text: item.modelData.name; font: Tokens.font.body.medium; color: Colours.palette.m3onSurface }
                            StyledText { text: item.modelData.description; font: Tokens.font.label.small; color: Colours.palette.m3onSurfaceVariant }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                StyledRect {
                    implicitWidth: doneText.implicitWidth + Tokens.padding.large * 2
                    implicitHeight: doneText.implicitHeight + Tokens.padding.small * 2
                    radius: Tokens.rounding.full
                    color: Colours.palette.m3primaryContainer
                    StateLayer {
                        radius: parent.radius
                        onClicked: {
                            root.screenState.desktopAddMode = false;
                            root.screenState.desktopEditMode = false;
                        }
                    }
                    StyledText {
                        id: doneText
                        anchors.centerIn: parent
                        text: Tr.tr("Done")
                        color: Colours.palette.m3onPrimaryContainer
                        font: Tokens.font.label.large
                    }
                }
            }
        }
    }
}
