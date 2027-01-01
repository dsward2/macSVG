// Pie Chart: draws a pie or donut chart from a list of values.

macsvgUtility({
    name: 'Pie Chart',
    description: 'Adds a pie chart: a group with one path for each value. Separate the values with commas or spaces; ' +
        'zero, negative numbers and words are left out. The slices run clockwise from three o\u2019clock, or from the angle ' +
        'you set. Separate the colors with commas; they repeat if there are more slices than colors. A hole makes it a donut chart.',
    usesSelection: true,
    selectionLabel: 'Add to the group of the selected element',
    preview: true,
    parameters: [
        {name: 'values', label: 'Values', type: 'string', default: '40, 25, 20, 15'},
        {name: 'centerX', label: 'Center X', type: 'number', default: 100, slider: [0, 1000, 1]},
        {name: 'centerY', label: 'Center Y', type: 'number', default: 100, slider: [0, 1000, 1]},
        {name: 'radius', label: 'Radius', type: 'number', default: 50, min: 0, slider: [1, 500, 1]},
        {name: 'hole', label: 'Hole (percent)', type: 'number', default: 0, min: 0, max: 99, slider: [0, 95, 1]},
        {name: 'start', label: 'Start at (degrees)', type: 'number', default: 0, slider: [-180, 180, 5]},
        {name: 'colors', label: 'Colors', type: 'colors',
            default: '#4e79a7, #f28e2b, #59a14f, #e15759, #76b7b2, #edc948, #b07aa1, #9c755f'},
        {name: 'stroke', label: 'Outline color', type: 'color', none: true, default: 'black'},
        {name: 'strokeWidth', label: 'Outline width', type: 'number', default: 1, min: 0, slider: [0, 10, 0.25]}
    ],

    examples: [
        {title: 'Four values', parameters: {centerY: 75, radius: 60}},
        {title: 'Doughnut', parameters: {values: '30, 25, 20, 15, 10', centerY: 75, radius: 60, hole: 55, stroke: 'white', strokeWidth: 2}},
        {title: 'Two colors, turned', parameters: {values: '72, 28', centerY: 75, radius: 60, start: 90, colors: '#1d4ed8, #cbd5e1', stroke: 'none'}}
    ],

    run: function (context) {
        var p = context.parameters;
        var cx = Number(p.centerX) || 0, cy = Number(p.centerY) || 0, r = Number(p.radius);
        var words = String(p.values).split(/[\s,;]+/).filter(function (word) { return word !== ''; });
        var values = words.map(parseFloat).filter(function (value) { return value > 0 && isFinite(value); });
        var total = values.reduce(function (sum, value) { return sum + value; }, 0);
        if (values.length === 0) {
            return {message: 'Enter at least one number greater than zero.'};
        }
        if (!(r > 0)) {
            return {message: 'The radius must be greater than zero.'};
        }
        // not at the commas inside rgb(...)
        var colors = String(p.colors).split(/,(?![^(]*\))/).map(function (color) { return color.trim(); })
            .filter(function (color) { return color !== ''; });
        if (colors.length === 0) {
            return {message: 'Enter at least one color.'};
        }
        var wrong = colors.concat([p.stroke]).filter(function (color) { return !macsvg.isColor(color); });
        if (wrong.length > 0) {
            return {message: '"' + wrong[0] + '" is not a color.'};
        }
        var inner = r * Math.max(0, Math.min(99, Number(p.hole) || 0)) / 100;
        var start = (Number(p.start) || 0) * Math.PI / 180;

        function n(value) {
            return String(Number(value.toFixed(6)) || 0);
        }
        function point(radius, angle) {
            return n(cx + radius * Math.cos(angle)) + ',' + n(cy + radius * Math.sin(angle));
        }
        // An arc in halves if it is nearly a circle: one with the same start and end draws nothing
        function arc(radius, from, to) {
            var middle = (from + to) / 2;
            if (Math.abs(to - from) > 1.9 * Math.PI) {
                return arc(radius, from, middle) + ' ' + arc(radius, middle, to);
            }
            return 'A' + n(radius) + ',' + n(radius) + ' 0 ' + (Math.abs(to - from) > Math.PI ? 1 : 0) + ',' +
                (to > from ? 1 : 0) + ' ' + point(radius, to);
        }

        var used = {};
        var sum = 0;
        var slices = values.map(function (value, index) {
            var from = start + 2 * Math.PI * sum / total;
            sum += value;
            var to = start + 2 * Math.PI * ((index === values.length - 1) ? 1 : sum / total);
            var data;
            if (values.length === 1) {
                data = 'M' + point(r, from) + ' ' + arc(r, from, to) + ' Z' +
                    (inner > 0 ? ' M' + point(inner, to) + ' ' + arc(inner, to, from) + ' Z' : '');
            } else if (inner > 0) {
                data = 'M' + point(r, from) + ' ' + arc(r, from, to) + ' L' + point(inner, to) + ' ' +
                    arc(inner, to, from) + ' Z';
            } else {
                data = 'M' + n(cx) + ',' + n(cy) + ' L' + point(r, from) + ' ' + arc(r, from, to) + ' Z';
            }
            return '<path id="' + macsvg.freeId('chartSegment', used) + '" d="' + data + '" fill="' +
                macsvg.escapeAttribute(colors[index % colors.length]) + '" stroke="' + macsvg.escapeAttribute(p.stroke) +
                '" stroke-width="' + Math.max(0, Number(p.strokeWidth) || 0) + '"/>';
        });

        var left = words.length - values.length;
        return {
            add: [{parent: macsvg.groupOf(context.selectedIds),
                svg: '<g id="' + macsvg.freeId('pieChart', used) + '">' + slices.join('') + '</g>'}],
            message: 'Added a chart with ' + values.length + ' slice' + (values.length === 1 ? '' : 's') + '.' +
                (left > 0 ? ' Left out ' + left + ' that ' + (left === 1 ? 'is' : 'are') + ' not a number greater than zero.' : '')
        };
    }
});
