// Spirograph: draws the path of a pen on a small circle rolling inside or outside a fixed circle.

macsvgUtility({
    name: 'Spirograph',
    description: 'Adds a path drawn like a spirograph: a pen on a small gear rolling inside (hypotrochoid) or ' +
        'outside (epitrochoid) a fixed ring. The shape depends on the ratio of the two radii and on how far ' +
        'the pen is from the gear\u2019s center. Whole-number radii with no common factor, such as 105 and 44, ' +
        'make the most petals. The path is scaled to fit the document, centered, and added to the end of it.',
    usesSelection: false,
    parameters: [
        {name: 'kind', label: 'Gear rolls', type: 'choice', options: ['inside the ring', 'outside the ring'],
            default: 'inside the ring'},
        {name: 'ringRadius', label: 'Ring radius (R)', type: 'number', default: 105, min: 1},
        {name: 'gearRadius', label: 'Gear radius (r)', type: 'number', default: 44, min: 1},
        {name: 'penOffset', label: 'Pen distance (d)', type: 'number', default: 60, min: 0},
        {name: 'fit', label: 'Fit to document (percent)', type: 'number', default: 90, min: 1, max: 100},
        {name: 'stroke', label: 'Stroke color', type: 'string', default: '#8a2be2'},
        {name: 'strokeWidth', label: 'Stroke width', type: 'number', default: 1, min: 0}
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

        // 40 points for each period of the fastest part of the motion, at most 20000 points in all
        var pointsPerTurn = 40 * Math.max(1, ratio);
        var count = Math.max(8, Math.min(20000, Math.round(turns * pointsPerTurn)));

        var points = [];
        var maxRadius = 0;
        for (var i = 0; i <= count; i++) {
            var t = 2 * Math.PI * turns * i / count;
            var x, y;
            if (inside) {
                x = sum * Math.cos(t) + d * Math.cos(ratio * t);
                y = sum * Math.sin(t) - d * Math.sin(ratio * t);
            } else {
                x = sum * Math.cos(t) - d * Math.cos(ratio * t);
                y = sum * Math.sin(t) - d * Math.sin(ratio * t);
            }
            points.push([x, y]);
            maxRadius = Math.max(maxRadius, Math.sqrt(x * x + y * y));
        }
        if (!(maxRadius > 0)) {
            return {message: 'The path has no size.'};
        }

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

        var data = points.map(function (point, index) {
            var px = (cx + point[0] * factor).toFixed(2);
            var py = (cy + point[1] * factor).toFixed(2);
            return (index === 0 ? 'M' : 'L') + px + ',' + py;
        }).join(' ') + ' Z';

        function attribute(text) {
            return String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
        }
        var path = '<path d="' + data + '" fill="none" stroke="' + attribute(p.stroke || '#000000') +
            '" stroke-width="' + attribute(Number(p.strokeWidth) >= 0 ? p.strokeWidth : 1) +
            '" stroke-linejoin="round"/>';

        return {add: [{parent: 'root', svg: path}],
            message: 'Added a spirograph path with ' + turns + ' turn' + (turns === 1 ? '' : 's') + ' and ' +
                points.length + ' points.'};
    }
});
