// Combine Shapes: unites, subtracts or intersects the areas of the selected shapes.

macsvgUtility({
    name: 'Combine Shapes',
    description: 'Makes one path from the areas of the selected shapes. Unite joins them. Subtract cuts all the others ' +
        'out of the lowest one. Intersect keeps the area they all share, and Exclude the area without the overlaps. The ' +
        'lowest shape keeps its place, id and look, and the others are deleted. Only filled areas count, not the width ' +
        'of strokes. Text and images cannot be combined. Animated shapes, and shapes that another element refers to, ' +
        'are left alone.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'operation', label: 'Operation', type: 'choice', default: 'Unite',
            options: ['Unite', 'Subtract', 'Intersect', 'Exclude']},
        {name: 'decimals', label: 'Decimals', type: 'number', default: 3, min: 0, max: 6, slider: [0, 6, 1]}
    ],

    examples: [
        {title: 'Unite', parameters: {operation: 'Unite'},
         drawing: '<rect x="25" y="25" width="95" height="75" fill="#4e79a7"/><circle cx="125" cy="90" r="45" fill="#f28e2b"/>'},
        {title: 'Subtract', parameters: {operation: 'Subtract'},
         drawing: '<rect x="25" y="25" width="95" height="75" fill="#4e79a7"/><circle cx="125" cy="90" r="45" fill="#f28e2b"/>'},
        {title: 'Intersect', parameters: {operation: 'Intersect'},
         drawing: '<rect x="25" y="25" width="95" height="75" fill="#4e79a7"/><circle cx="125" cy="90" r="45" fill="#f28e2b"/>'},
        {title: 'Exclude', parameters: {operation: 'Exclude'},
         drawing: '<rect x="25" y="25" width="95" height="75" fill="#4e79a7"/><circle cx="125" cy="90" r="45" fill="#f28e2b"/>'}
    ],

    run: function (context) {
        if (context.selectedIds.length === 0) {
            return {message: 'Select the shapes to combine, or a group that contains them, and tick "Use only the ' +
                'selected elements".'};
        }
        var decimals = Math.max(0, Math.min(6, Math.round(Number(context.parameters.decimals))));
        if (isNaN(decimals)) {
            decimals = 3;
        }
        function n(value) {
            return String(Number(Number(value).toFixed(decimals)) || 0);
        }
        function exact(value) {
            return String(Number(value.toFixed(9)));
        }
        var SHAPES = {path: 1, rect: 1, circle: 1, ellipse: 1, polyline: 1, polygon: 1};
        var GEOMETRY = ['x', 'y', 'width', 'height', 'rx', 'ry', 'cx', 'cy', 'r', 'points', 'd', 'pathLength'];
        var referenced = macsvg.referencedIds();

        function isAnimated(element) {
            return Array.prototype.some.call(element.children, function (child) {
                return /^(animate|animateTransform|animateMotion|animateColor|set)$/.test(child.localName);
            });
        }
        // the definition around an element, and the animated groups: shapes with different ones do not stay together
        function surroundings(element) {
            var list = [];
            for (var node = element.parentNode; node && node.nodeType === 1; node = node.parentNode) {
                if (/^(defs|clipPath|mask|marker|pattern|symbol)$/.test(node.localName) || isAnimated(node)) {
                    list.push(node);
                }
            }
            return list;
        }

        var items = [];
        var skipped = {animated: 0, 'used by another element': 0, empty: 0, 'text, image or other': 0,
            'in a definition or an animated group': 0};
        var around = null;
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            var name = element.localName;
            if (!SHAPES[name]) {
                skipped['text, image or other'] += /^(text|image|use|foreignObject)$/.test(name) ? 1 : 0;
                return;
            }
            if (isAnimated(element)) {
                skipped.animated++;
                return;
            }
            if (referenced[element.getAttribute('id')]) {
                skipped['used by another element']++;
                return;
            }
            var d = (name === 'path') ? element.getAttribute('d') : macsvg.shapePathData(element, exact);
            var segments = macsvg.parsePath(d || '');
            var matrix = element.getScreenCTM();
            if (segments.length < 2 || !matrix || Math.abs(matrix.a * matrix.d - matrix.b * matrix.c) < 1e-12) {
                skipped.empty++;
                return;
            }
            var place = surroundings(element);
            around = around || place;
            if (place.length !== around.length || place.some(function (node, i) { return node !== around[i]; })) {
                skipped['in a definition or an animated group']++;
                return;
            }
            items.push({element: element, segments: segments, matrix: matrix,
                evenOdd: window.getComputedStyle(element).fillRule === 'evenodd'});
        });
        var note = Object.keys(skipped).filter(function (key) { return skipped[key] > 0; }).map(function (key) {
            return skipped[key] + ' ' + key;
        }).join(', ');
        note = note ? ' Left alone: ' + note + '.' : '';
        if (items.length < 2) {
            return {message: 'Select at least two shapes to combine.' + note};
        }

        var kept = items[0];
        var toKept = kept.matrix.inverse();
        var result = macsvg.combinePaths(context.parameters.operation.toLowerCase(), items.map(function (item, index) {
            return {evenOdd: item.evenOdd, segments: (index === 0) ? item.segments :
                macsvg.transformPath(item.segments, toKept.multiply(item.matrix))};
        }));
        if (result === null) {
            return {message: 'These shapes could not be combined.' + note};
        }
        if (result.length === 0) {
            return {message: 'Nothing would be left: ' + (context.parameters.operation === 'Intersect' ?
                'the shapes have no area that they all share.' : 'the shapes cancel each other out.') + note};
        }
        var data = result.map(function (segment) {
            return segment[0] + segment.slice(1).map(n).join(' ');
        }).join('');

        var output = {'delete': items.slice(1).map(function (item) { return macsvg.targetOf(item.element); })};
        var element = kept.element;
        if (element.localName === 'path') {
            var change = {target: macsvg.targetOf(element), set: {d: data}};
            if (element.hasAttribute('pathLength')) {
                change.remove = ['pathLength'];
            }
            output.changes = [change];
        } else {
            var path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
            path.setAttribute('d', data);
            Array.prototype.slice.call(element.attributes).forEach(function (attribute) {
                if (GEOMETRY.indexOf(attribute.name) < 0 && attribute.name !== 'macsvgid') {
                    path.setAttributeNS(attribute.namespaceURI, attribute.name, attribute.value);
                }
            });
            for (var child = element.firstChild; child; child = child.nextSibling) {
                path.appendChild(child.cloneNode(true));
            }
            output.replace = [{target: macsvg.targetOf(element), svg: new XMLSerializer().serializeToString(path)
                .replace(/\s+macsvgid="[^"]*"/g, '')
                .replace(/\s+xmlns="http:\/\/www\.w3\.org\/2000\/svg"/g, '')}];
        }
        output.message = 'Combined ' + items.length + ' shapes into one path.' + note +
            (context.hasScripts ? ' This drawing has scripts. Check that they do not use the deleted shapes.' : '');
        return output;
    }
});
