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

    property real cpu: 0
    property real ram: 0
    property real temp: 0
    property real lastCpuIdle: 0
    property real lastCpuTotal: 0

    Process {
        id: statProc
        command: ["sh", "-c", "head -n1 /proc/stat; awk '/MemTotal/{t=$2}/MemAvailable/{a=$2} END{if(t>0) printf \"MEM %.4f\\n\", (t-a)/t}' /proc/meminfo; for z in /sys/class/thermal/thermal_zone*/temp; do [ -r \"$z\" ] && head -n1 \"$z\" && break; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                for (const line of lines) {
                    if (line.startsWith("cpu ")) {
                        const parts = line.trim().split(/\s+/).slice(1).map(n => parseFloat(n));
                        const idle = (parts[3] ?? 0) + (parts[4] ?? 0);
                        const total = parts.reduce((a, b) => a + b, 0);
                        const dt = total - root.lastCpuTotal;
                        const di = idle - root.lastCpuIdle;
                        if (dt > 0 && root.lastCpuTotal > 0)
                            root.cpu = Math.max(0, Math.min(1, 1 - di / dt));
                        root.lastCpuTotal = total;
                        root.lastCpuIdle = idle;
                    } else if (line.startsWith("MEM ")) {
                        root.ram = parseFloat(line.split(" ")[1]) || 0;
                    } else if (/^\d+$/.test(line.trim())) {
                        const v = parseFloat(line.trim());
                        root.temp = v > 1000 ? v / 1000 : v;
                    }
                }
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: statProc.running = true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.small
        spacing: Tokens.spacing.small

        StyledText {
            text: Tr.tr("System")
            font: Tokens.font.label.large
            color: Colours.palette.m3onSurface
        }

        Repeater {
            model: [
                { label: "CPU", value: root.cpu, text: `${Math.round(root.cpu * 100)}%`, color: Colours.palette.m3primary },
                { label: "RAM", value: root.ram, text: `${Math.round(root.ram * 100)}%`, color: Colours.palette.m3secondary },
                { label: "Temp", value: Math.min(1, root.temp / 100), text: root.temp > 0 ? `${Math.round(root.temp)}°C` : "--", color: Colours.palette.m3tertiary }
            ]

            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    StyledText { text: modelData.label; font: Tokens.font.label.small; color: Colours.palette.m3onSurfaceVariant }
                    Item { Layout.fillWidth: true }
                    StyledText { text: modelData.text; font: Tokens.font.label.small; color: Colours.palette.m3onSurface }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    radius: 4
                    color: Qt.alpha(modelData.color, 0.2)
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, modelData.value))
                        height: parent.height
                        radius: 4
                        color: modelData.color
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
