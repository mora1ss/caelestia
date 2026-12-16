import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

Item {
    id: root

    property var days: []
    property string error: ""

    function fetch(): void {
        const user = ((GlobalConfig.background.desktopWidgets.githubUser ?? "") + "").trim();
        if (!user) {
            error = Tr.tr("Set GitHub user in config");
            days = [];
            return;
        }
        proc.user = user;
        proc.running = true;
    }

    Component.onCompleted: fetch()

    Process {
        id: proc
        property string user: ""
        command: ["sh", "-c", `curl -fsSL --max-time 15 'https://github-contributions-api.jogruber.de/v4/${proc.user}?y=last' 2>/dev/null`]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const json = JSON.parse(text);
                    const contribs = json.contributions ?? [];
                    root.days = contribs.slice(-84).map(c => ({ date: c.date, count: c.count, level: c.level }));
                    root.error = root.days.length > 0 ? "" : Tr.tr("No data");
                } catch (e) {
                    root.error = Tr.tr("Could not load contributions");
                    root.days = [];
                }
            }
        }
        onExited: code => {
            if (code !== 0 && root.days.length === 0)
                root.error = Tr.tr("Could not load contributions");
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.small
        spacing: Tokens.spacing.small

        StyledText {
            text: Tr.tr("GitHub")
            font: Tokens.font.label.large
            color: Colours.palette.m3onSurface
        }

        StyledText {
            visible: root.error !== ""
            Layout.fillWidth: true
            text: root.error
            wrapMode: Text.WordWrap
            font: Tokens.font.label.small
            color: Colours.palette.m3onSurfaceVariant
        }

        Grid {
            visible: root.days.length > 0
            columns: 12
            spacing: 4
            Repeater {
                model: root.days
                delegate: Rectangle {
                    required property var modelData
                    width: 10; height: 10; radius: 2
                    color: {
                        const lvl = modelData.level ?? 0;
                        if (lvl <= 0) return Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.8);
                        if (lvl === 1) return Qt.alpha(Colours.palette.m3primary, 0.35);
                        if (lvl === 2) return Qt.alpha(Colours.palette.m3primary, 0.55);
                        if (lvl === 3) return Qt.alpha(Colours.palette.m3primary, 0.75);
                        return Colours.palette.m3primary;
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
