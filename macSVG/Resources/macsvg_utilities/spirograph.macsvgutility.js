// Spirograph: draws the path of a pen on a small circle rolling inside or outside a fixed circle.

macsvgUtility({
    name: 'Spirograph',
    description: 'Adds a path drawn like a spirograph: a pen on a small gear rolling inside (hypotrochoid) or ' +
        'outside (epitrochoid) a fixed ring. The shape depends on the ratio of the two radii and on how far ' +
        'the pen is from the gear\u2019s center. Whole-number radii with no common factor, such as 105 and 44, ' +
        'make the most petals. The path is scaled to fit the document, centered, and added to the end of it.',
    usesSelection: false,
    preview: true,
    parameters: [
        {name: 'kind', label: 'Gear rolls', type: 'choice', options: ['inside the ring', 'outside the ring'],
            default: 'inside the ring'},
        {name: 'ringRadius', label: 'Ring radius (R)', type: 'number', default: 105, min: 1,
            slider: [10, 200, 1]},
        {name: 'gearRadius', label: 'Gear radius (r)', type: 'number', default: 44, min: 1,
            slider: [1, 150, 1]},
        {name: 'penOffset', label: 'Pen distance (d)', type: 'number', default: 60, min: 0,
            slider: [0, 200, 1]},
        {name: 'fit', label: 'Fit to document (percent)', type: 'number', default: 90, min: 1, max: 100,
            slider: [10, 100, 1]},
        {name: 'stroke', label: 'Stroke color', type: 'string', default: '#8a2be2'},
        {name: 'strokeWidth', label: 'Stroke width', type: 'number', default: 1, min: 0,
            slider: [0, 10, 0.25]}
    ],

    examples: [
        {title: 'Inside the ring', parameters: {strokeWidth: 0.6}},
        {title: 'Outside the ring', parameters: {kind: 'outside the ring', ringRadius: 96, gearRadius: 36, penOffset: 50, stroke: '#e4572e', strokeWidth: 0.6}},
        {title: 'A simple flower', parameters: {ringRadius: 100, gearRadius: 40, penOffset: 70, stroke: '#0f766e', strokeWidth: 1.5}}
    ],

    run: function (context) {
        var p = context.parameters;
        var R = Number(p.ringRadius), r = Number(p.gearRadius), d = Number(p.penOffset);
        if (!(R > 0) || !(r > 0) || !(d >= 0)) {
            return {message: 'The ring and gear radii must be greater than zero, and the pen distance cannot be negative.'};
        }
        var inside = (p.kind !== 'outside the ring');
        if (inside && r >= R) {
            return {message: 'For a gear inside the ring, the gear radius must be smaller than the ring radius.'};
        }

        // the curve closes after r / gcd(R, r) turns of the ring; radii are compared to 0.01
        function gcd(a, b) { return b ? gcd(b, a % b) : a; }
        var scale = 100;
        var turns = Math.round(r * scale) / gcd(Math.round(R * scale), Math.round(r * scale));
        turns = Math.min(turns, 250);

        var sum = inside ? (R - r) : (R + r);
        var ratio = sum / r;

        // The path is made of curves, at least 12 for each period of the fastest part of the motion, and at most
        // about 20000 in all. Each petal gets a whole number of them, so that a sharp tip is at the end of a curve.
        var petals = turns * R / r;
        var curvesPerPetal = Math.ceil(12 * Math.max(1, ratio) * r / R - 1e-9);
        var count = Math.max(8, Math.round(petals * curvesPerPetal));
        if (count > 20000) {
            count = Math.max(1, Math.floor(20000 / petals)) * petals;
            count = Math.max(8, Math.min(20000, Math.round(count)));
        }

        // the place of the pen, and its velocity times a third of the time of one curve, which gives the control points
        var step = 2 * Math.PI * turns / count;
        var sign = inside ? 1 : -1;
        var points = [];
        for (var i = 0; i <= count; i++) {
            var t = step * i;
            points.push({
                x: sum * Math.cos(t) + sign * d * Math.cos(ratio * t),
                y: sum * Math.sin(t) - d * Math.sin(ratio * t),
                dx: (-sum * Math.sin(t) - sign * d * ratio * Math.sin(ratio * t)) * step / 3,
                dy: (sum * Math.cos(t) - d * ratio * Math.cos(ratio * t)) * step / 3
            });
        }
        var maxRadius = sum + d;

        // the size and center of the document, in user units
        var svg = context.svg;
        var box = (svg.getAttribute('viewBox') || '').trim().split(/[\s,]+/).map(Number);
        var cx, cy, half;
        if (box.length === 4 && box[2] > 0 && box[3] > 0) {
            cx = box[0] + box[2] / 2;
            cy = box[1] + box[3] / 2;
            half = Math.min(box[2], box[3]) / 2;
        } else {
            var w = macsvg.parseLength(svg.getAttribute('width'));
            var h = macsvg.parseLength(svg.getAttribute('height'));
            var width = (w && w.unit !== '%') ? w.value : 400;
            var height = (h && h.unit !== '%') ? h.value : 400;
            cx = width / 2;
            cy = height / 2;
            half = Math.min(width, height) / 2;
        }
        var factor = (half * Math.max(1, Math.min(100, Number(p.fit) || 90)) / 100) / maxRadius;

        function place(x, y) {
            return (cx + x * factor).toFixed(2) + ',' + (cy + y * factor).toFixed(2);
        }

        // S mirrors the control point before it, so only the first curve needs both of its own
        var data = points.map(function (point, index) {
            var end = place(point.x, point.y);
            if (index === 0) {
                return 'M' + end + ' C' + place(point.x + point.dx, point.y + point.dy);
            }
            return (index === 1 ? '' : 'S') + place(point.x - point.dx, point.y - point.dy) + ' ' + end;
        }).join(' ') + ' Z';

        function attribute(text) {
            return String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
        }
        var path = '<path d="' + data + '" fill="none" stroke="' + attribute(p.stroke || '#000000') +
            '" stroke-width="' + attribute(Number(p.strokeWidth) >= 0 ? p.strokeWidth : 1) +
            '" stroke-linejoin="round"/>';

        // how many there are of each path command; each one has its own letter in the data
        var counts = [['M', 'Moveto'], ['C', 'Cubic Curveto'], ['S', 'Smooth Cubic Curveto'], ['Z', 'Close Path']]
            .map(function (command) {
                return (data.split(command[0]).length - 1) + ' ' + command[1];
            }).join(', ');

        return {add: [{parent: 'root', svg: path}],
            message: 'Added a spirograph path with ' + turns + ' turn' + (turns === 1 ? '' : 's') + ' and ' +
                points.length + ' points.\nPath commands: ' + counts + '.'};
    }
});
