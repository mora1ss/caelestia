pragma ComponentBehavior: Bound

import "../../utils/widgetgrid.js" as WidgetGrid
import "../../utils/widgetcatalog.js" as Catalog
import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

Item {
    id: root

    required property var screenState

    readonly property bool editMode: screenState?.desktopEditMode ?? false
    readonly property var widgetConfig: GlobalConfig.background.desktopWidgets
    readonly property int gridCols: Math.max(1, Math.floor(width / WidgetGrid.unit))
    readonly property int gridRows: Math.max(1, Math.floor(height / WidgetGrid.unit))

    readonly property var placements: {
        const entries = widgetConfig.entries.values;
        for (const e of entries)
            void [e.enabled, e.col, e.row, e.type, e.w, e.h, e.id];
        const heights = entries.map(e => e.h > 0 ? e.h : Catalog.defaultHeight(e.id, e.type));
        const widths = entries.map(e => e.w > 0 ? e.w : Catalog.defaultWidth(e.id, e.type));
        const out = WidgetGrid.place(entries, gridCols, gridRows, 2, "top-left", heights, widths);
        out.forEach((p, i) => p.sized = entries[i].w > 0 || entries[i].h > 0);
        return out;
    }

    readonly property var shownEntries: placements.filter(p => p.enabled).map(p => ({
        widgetId: p.id,
        entryIndex: p.index,
        col: p.col,
        row: p.row,
        w: p.w,
        h: p.h,
        type: p.type
    }))

    property int heldIndex: -1
    property point pointer
    property point grab
    property int dropCol: -1
    property int dropRow: -1
    property bool dropValid: true

    function placementOf(index: int): var {
        return placements[index] ?? null;
    }

    function beginDrag(index: int, atX: real, atY: real): void {
        const p = placementOf(index);
        if (!p)
            return;
        grab = Qt.point(atX - p.col * WidgetGrid.unit, atY - p.row * WidgetGrid.unit);
        pointer = Qt.point(atX, atY);
        heldIndex = index;
        updateDrop();
    }

    function updateDrop(): void {
        const p = placementOf(heldIndex);
        if (!p)
            return;
        dropCol = Math.max(0, Math.min(gridCols - p.w, Math.round((pointer.x - grab.x) / WidgetGrid.unit)));
        dropRow = Math.max(0, Math.min(gridRows - p.h, Math.round((pointer.y - grab.y) / WidgetGrid.unit)));
        dropValid = !WidgetGrid.collides(placements, heldIndex, dropCol, dropRow, p.w, p.h);
    }

    function dragTo(atX: real, atY: real): void {
        if (heldIndex < 0)
            return;
        pointer = Qt.point(atX, atY);
        updateDrop();
    }

    function endDrag(): void {
        const index = heldIndex;
        if (index < 0)
            return;
        const col = dropCol;
        const row = dropRow;
        const valid = dropValid;
        heldIndex = -1;
        if (!valid)
            return;
        const entry = widgetConfig.entries.at(index);
        if (!entry)
            return;
        entry.col = col;
        entry.row = row;
    }

    function addWidget(widgetId: string): void {
        const meta = Catalog.byId(widgetId);
        if (!meta)
            return;
        const entries = widgetConfig.entries.values;
        const taken = entries.filter(e => e.enabled).map(e => ({
            col: e.col >= 0 ? e.col : 0,
            row: e.row >= 0 ? e.row : 0,
            w: e.w > 0 ? e.w : Catalog.defaultWidth(e.id, e.type),
            h: e.h > 0 ? e.h : Catalog.defaultHeight(e.id, e.type),
            index: 0,
            enabled: true
        }));
        // find first free slot
        let col = 0;
        let row = 0;
        const w = meta.w;
        const h = meta.h;
        let found = false;
        for (let r = 0; r < Math.max(1, gridRows - h + 1) && !found; r++) {
            for (let c = 0; c < Math.max(1, gridCols - w + 1) && !found; c++) {
                let collides = false;
                for (const t of taken) {
                    if (!(c + w <= t.col || t.col + t.w <= c || r + h <= t.row || t.row + t.h <= r)) {
                        collides = true;
                        break;
                    }
                }
                if (!collides) {
                    col = c; row = r; found = true;
                }
            }
        }
        widgetConfig.entries.insert({
            id: widgetId,
            enabled: true,
            col: col,
            row: row,
            w: w,
            h: h,
            type: meta.type || ""
        });
    }

    Repeater {
        model: root.shownEntries

        delegate: Item {
            id: slot

            required property var modelData
            readonly property int entryIndex: modelData.entryIndex
            readonly property var placement: root.placementOf(entryIndex) ?? modelData
            readonly property bool held: root.heldIndex === entryIndex

            x: held ? root.pointer.x - root.grab.x : placement.col * WidgetGrid.unit
            y: held ? root.pointer.y - root.grab.y : placement.row * WidgetGrid.unit
            width: placement.w * WidgetGrid.unit - WidgetGrid.gap
            height: placement.h * WidgetGrid.unit - WidgetGrid.gap
            z: held ? 100 : 1

            DesktopWidgetCard {
                anchors.fill: parent
                entryIndex: slot.entryIndex
                editMode: root.editMode
                held: slot.held
                widgetName: Catalog.byId(slot.modelData.widgetId)?.name ?? slot.modelData.widgetId

                onPressStarted: (mx, my) => root.beginDrag(slot.entryIndex, slot.x + mx, slot.y + my)
                onDragMoved: (mx, my) => root.dragTo(slot.x + mx, slot.y + my)
                onDragReleased: root.endDrag()
                onResizeStep: (dw, dh) => {
                    const entry = root.widgetConfig.entries.at(slot.entryIndex);
                    if (!entry) return;
                    const meta = Catalog.byId(slot.modelData.widgetId) || {};
                    const minW = meta.minW ?? 2; const maxW = meta.maxW ?? 12;
                    const minH = meta.minH ?? 2; const maxH = meta.maxH ?? 12;
                    const cw = entry.w > 0 ? entry.w : (meta.w ?? 4);
                    const ch = entry.h > 0 ? entry.h : (meta.h ?? 4);
                    if (dw !== 0) entry.w = Math.max(minW, Math.min(maxW, cw + dw));
                    if (dh !== 0) entry.h = Math.max(minH, Math.min(maxH, ch + dh));
                }

                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: {
                        switch (slot.modelData.widgetId) {
                        case "resources": return resourcesComp;
                        case "github": return githubComp;
                        case "clockDisplay": return clockComp;
                        default: return null;
                        }
                    }
                }
            }
        }
    }

    Component { id: resourcesComp; SystemResourcesWidget {} }
    Component { id: githubComp; GithubContributionsWidget {} }
    Component { id: clockComp; ClockDisplayWidget {} }

    // Simple edit mode bar
    StyledRect {
        visible: root.editMode
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: Tokens.padding.large
        radius: Tokens.rounding.full
        color: Colours.palette.m3surfaceContainerHigh
        implicitWidth: editRow.implicitWidth + Tokens.padding.large * 2
        implicitHeight: editRow.implicitHeight + Tokens.padding.medium * 2
        z: 500

        Row {
            id: editRow
            anchors.centerIn: parent
            spacing: Tokens.spacing.medium

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Tr.tr("Edit mode — drag to move, scroll to resize")
                color: Colours.palette.m3onSurface
                font: Tokens.font.label.medium
            }

            StyledRect {
                implicitWidth: doneLbl.implicitWidth + Tokens.padding.large * 2
                implicitHeight: doneLbl.implicitHeight + Tokens.padding.medium * 2
                radius: Tokens.rounding.full
                color: Colours.palette.m3primaryContainer

                StyledText {
                    id: doneLbl
                    anchors.centerIn: parent
                    text: Tr.tr("Done")
                    color: Colours.palette.m3onPrimaryContainer
                    font: Tokens.font.label.medium
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.screenState.desktopEditMode = false;
                        root.screenState.desktopAddMode = false;
                    }
                }
            }
        }
    }
}
