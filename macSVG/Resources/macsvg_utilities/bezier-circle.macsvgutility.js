// Bezier Circle: draws a circle as a path of cubic curves, whose points can be edited.

macsvgUtility({
    name: 'Bezier Circle',
    description: 'Adds a circle made of curves. Unlike a circle element, it is a path, so you can move its points one by one ' +
        'or animate its shape. Four segments give an accurate circle; use more to have more points to edit. The path starts ' +
        'at the bottom and runs counterclockwise.',
    usesSelection: true,
    selectionLabel: 'Add to the group of the selected element',
    preview: true,
    parameters: [
        {name: 'centerX', label: 'Center X', type: 'number', default: 100, slider: [0, 1000, 1]},
        {name: 'centerY', label: 'Center Y', type: 'number', default: 100, slider: [0, 1000, 1]},
        {name: 'radius', label: 'Radius', type: 'number', default: 50, min: 0, slider: [1, 500, 1]},
        {name: 'segments', label: 'Segments', type: 'number', default: 4, min: 2, max: 360, slider: [2, 24, 1]},
        {name: 'stroke', label: 'Stroke color', type: 'color', none: true, default: 'black'},
        {name: 'strokeWidth', label: 'Stroke width', type: 'number', default: 3, min: 0, slider: [0, 20, 0.5]},
        {name: 'fill', label: 'Fill color', type: 'color', none: true, default: 'none'}
    ],

    examples: [
        {title: 'Four segments, the usual circle', parameters: {centerY: 75}},
        {title: 'Three segments', parameters: {centerY: 75, segments: 3, fill: '#dbeafe', stroke: '#1d4ed8'}},
        {title: 'From a selected circle', show: 'code',
         drawing: '<circle id="c" cx="100" cy="75" r="55" fill="#fde68a" stroke="#b45309" stroke-width="4"/>'}
    ],

    run: function (context) {
        var p = context.parameters;
        var cx = Number(p.centerX) || 0, cy = Number(p.centerY) || 0, r = Number(p.radius);
        var count = Math.round(Number(p.segments));
        if (!(r > 0)) {
            return {message: 'The radius must be greater than zero.'};
        }
        if (!(count >= 2 && count <= 360)) {
            return {message: 'Use 2 to 360 segments.'};
        }
        var colors = [p.stroke, p.fill];
        for (var c = 0; c < colors.length; c++) {
            if (!macsvg.isColor(colors[c])) {
                return {message: '"' + colors[c] + '" is not a color.'};
            }
        }

        // the control points are this far from the ends of each curve, along the tangent
        var step = 2 * Math.PI / count;
        var handle = 4 / 3 * Math.tan(step / 4);
        function place(x, y) {
            return [cx + r * x, cy + r * y].map(function (value) {
                return String(Number(value.toFixed(4)) || 0);
            }).join(',');
        }
        var data = 'M' + place(0, 1);
        for (var i = 0; i < count; i++) {
            var a = i * step, b = (i + 1) * step;
            data += ' C' + place(Math.sin(a) + handle * Math.cos(a), Math.cos(a) - handle * Math.sin(a)) +
                ' ' + place(Math.sin(b) - handle * Math.cos(b), Math.cos(b) + handle * Math.sin(b)) +
                ' ' + ((i === count - 1) ? place(0, 1) : place(Math.sin(b), Math.cos(b)));
        }

        return {
            add: [{parent: macsvg.groupOf(context.selectedIds), svg: '<path id="' + macsvg.freeId('bezierCirclePath') +
                '" d="' + data + ' Z" fill="' + macsvg.escapeAttribute(p.fill) + '" stroke="' + macsvg.escapeAttribute(p.stroke) +
                '" stroke-width="' + Math.max(0, Number(p.strokeWidth) || 0) + '"/>'}],
            message: 'Added a circle of ' + count + ' curves.' +
                (count < 4 ? ' With fewer than four, it is not quite round.' : '')
        };
    }
});
