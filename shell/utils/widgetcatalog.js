.pragma library

// Minimal widget catalog for desktop widgets.
var widgets = [
    {
        id: "resources",
        name: "System resources",
        icon: "monitoring",
        description: "CPU, RAM and temperature",
        w: 5,
        h: 4,
        type: "tiles"
    },
    {
        id: "github",
        name: "GitHub",
        icon: "code",
        description: "Contribution activity",
        w: 4,
        h: 3,
        type: "month"
    },
    {
        id: "clockDisplay",
        name: "Clock (Display)",
        icon: "schedule",
        description: "Digital clock (Titan One)",
        w: 4,
        h: 5,
        minW: 3,
        minH: 3,
        maxW: 8,
        maxH: 10,
        type: "display"
    }
];

function byId(id) {
    for (var i = 0; i < widgets.length; i++) {
        if (widgets[i].id === id)
            return widgets[i];
    }
    return null;
}

function defaultWidth(id, type) {
    var w = byId(id);
    return w ? w.w : 4;
}

function defaultHeight(id, type) {
    var w = byId(id);
    return w ? w.h : 3;
}
