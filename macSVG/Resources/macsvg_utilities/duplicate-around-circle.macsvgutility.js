// Duplicate Around Circle: makes copies of the selected elements in a ring.

macsvgUtility({
    name: 'Duplicate Around Circle',
    description: 'Copies the selected elements around a circle, for example to make petals, spokes or the marks of a ' +
        'clock. The original stays where it is, and its position on the circle tells where the center is: at 0 ' +
        'degrees it is at the top, with the center below it. The copies follow clockwise. Select the elements first.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'count', label: 'Number, with the original', type: 'number', default: 8, min: 2, max: 360,
            slider: [2, 60, 1]},
        {name: 'radius', label: 'Radius', type: 'number', default: 100, min: 0, slider: [0, 400, 1]},
        {name: 'position', label: 'Original at (degrees)', type: 'number', default: 0, slider: [0, 360, 1]},
        {name: 'sweep', label: 'Fill (degrees)', type: 'number', default: 360, min: -360, max: 360,
            slider: [-360, 360, 5]},
        {name: 'turn', label: 'Turn the copies', type: 'boolean', default: true}
    ],

    examples: [
        {title: 'Eight petals', parameters: {radius: 32},
         drawing: '<ellipse cx="100" cy="40" rx="9" ry="20" fill="#e15759" opacity=".8"/>'},
        {title: 'Half a circle', parameters: {count: 7, radius: 60, sweep: 180, position: 270},
         drawing: '<rect x="30" y="98" width="24" height="12" fill="#4e79a7"/>'},
        {title: 'Copies stay upright', parameters: {count: 6, radius: 45, turn: false},
         drawing: '<path d="M90 42 L110 42 L100 22 Z" fill="#59a14f"/>'}
    ],

    run: function (context) {
        var p = context.parameters;
        var count = Math.max(2, Math.min(360, Math.round(Number(p.count) || 0)));
        var radius = Math.max(0, Number(p.radius) || 0);
        var position = (Number(p.position) || 0) * Math.PI / 180;
        var sweep = Math.max(-360, Math.min(360, Number(p.sweep) || 0));
        if (context.selectedIds.length === 0) {
            return {message: 'Select the elements to copy first.'};
        }
        if (sweep === 0) {
            return {message: 'With 0 degrees to fill, all copies would be in the same place.'};
        }
        var targets = macsvg.topLevelTargets(context.selectedIds);
        var box = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
        if (targets.length === 0 || !box) {
            return {message: 'The selected elements have no visible shapes to copy.'};
        }
        var x = box.x + box.width / 2, y = box.y + box.height / 2;
        var cx = x - radius * Math.sin(position), cy = y + radius * Math.cos(position);
        // around the whole circle the last copy is one step before the original; on an arc it is at the end
        var step = sweep / ((Math.abs(sweep) === 360) ? count : count - 1);

        // a rotation about the center, in the coordinates of the element's parent
        function rotation(element, angle) {
            var matrix = macsvg.parentToRoot(element);
            var size = matrix ? Math.sqrt(Math.abs(matrix.a * matrix.d - matrix.b * matrix.c)) : 1;
            if (!matrix || (Math.abs(matrix.a - matrix.d) < 1e-6 * size && Math.abs(matrix.b + matrix.c) < 1e-6 * size)) {
                var c = macsvg.pointInParent(element, cx, cy);
                return 'rotate(' + [angle, c.x, c.y].map(macsvg.formatNumber).join(' ') + ')';
            }
            var turn = context.svg.createSVGMatrix().translate(cx, cy).rotate(angle).translate(-cx, -cy);
            var m = matrix.inverse().multiply(turn).multiply(matrix);
            return 'matrix(' + [m.a, m.b, m.c, m.d].map(function (value) {
                return String(Number(value.toFixed(6)));
            }).concat([m.e, m.f].map(macsvg.formatNumber)).join(' ') + ')';
        }

        var serializer = new XMLSerializer();
        var add = [];
        for (var i = 1; i < count; i++) {
            var angle = i * step;
            var radians = position + angle * Math.PI / 180;
            targets.forEach(function (element) {
                var text;
                if (p.turn) {
                    text = rotation(element, angle);
                } else {
                    var offset = macsvg.offsetInParent(element, cx + radius * Math.sin(radians) - x,
                        cy - radius * Math.cos(radians) - y);
                    text = 'translate(' + macsvg.formatNumber(offset.x) + ' ' + macsvg.formatNumber(offset.y) + ')';
                }
                var copy = element.cloneNode(true);
                copy.setAttribute('transform', macsvg.prependTransform(element, text));
                var parent = element.parentNode;
                add.push({
                    parent: (parent === document.documentElement) ? 'root' : macsvg.targetOf(parent),
                    svg: serializer.serializeToString(copy)
                        .replace(/\s+macsvgid="[^"]*"/g, '')
                        .replace(/\s+xmlns="http:\/\/www\.w3\.org\/2000\/svg"/g, '')
                });
            });
        }
        if (!p.turn && radius === 0) {
            return {message: 'With a radius of 0 and no turning, all copies would be in the same place.'};
        }
        return {add: add, message: 'Added ' + add.length + ' cop' + (add.length === 1 ? 'y' : 'ies') + '.'};
    }
});
