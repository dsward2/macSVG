// Convert Shapes to Paths: replaces rectangles, circles, ellipses, lines, polylines and polygons with paths.

macsvgUtility({
    name: 'Convert Shapes to Paths',
    description: 'Replaces the rect, circle, ellipse, line, polyline and polygon elements of the selection (or of ' +
        'the whole document) with path elements that draw the same shape, so they can be edited point by point ' +
        'or combined. The new path keeps the element\u2019s place, id, style, transform and other attributes. ' +
        'Shapes with an animation of their size or position (cx, r, width, points and so on) are left alone, ' +
        'because the animation would no longer work.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'decimals', label: 'Decimals', type: 'number', default: 3, min: 0, max: 6, slider: [0, 6, 1]}
    ],

    examples: [
        {title: 'A rectangle and a circle', show: 'code',
         drawing: '<rect x="20" y="20" width="60" height="40" rx="8" fill="#4e79a7"/><circle cx="140" cy="60" r="30" fill="#f28e2b"/>'},
        {title: 'A polygon and a line', show: 'code',
         drawing: '<polygon points="20,120 60,40 100,120" fill="#59a14f"/><line x1="120" y1="40" x2="180" y2="120" stroke="#333"/>'}
    ],

    run: function (context) {
        var decimals = Math.max(0, Math.min(6, Math.round(Number(context.parameters.decimals))));
        if (isNaN(decimals)) {
            decimals = 3;
        }
        function n(value) {
            var text = Number(value).toFixed(decimals);
            if (text.indexOf('.') >= 0) {
                text = text.replace(/0+$/, '').replace(/\.$/, '');
            }
            return (text === '-0') ? '0' : text;
        }
        var GEOMETRY = ['x', 'y', 'width', 'height', 'rx', 'ry', 'cx', 'cy', 'r', 'x1', 'y1', 'x2', 'y2', 'points'];
        var SHAPES = {rect: 1, circle: 1, ellipse: 1, line: 1, polyline: 1, polygon: 1};

        function animatesGeometry(element) {
            for (var child = element.firstElementChild; child; child = child.nextElementSibling) {
                var attributeName = child.getAttribute('attributeName');
                if (attributeName && GEOMETRY.indexOf(attributeName) >= 0) {
                    return true;
                }
            }
            return false;
        }

        var ns = 'http://www.w3.org/2000/svg';
        var serializer = new XMLSerializer();
        var replace = [];
        var skipped = 0;
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            if (!SHAPES[element.localName]) {
                return;
            }
            var d = null;
            try {
                d = macsvg.shapePathData(element, n);
            } catch (error) {
                d = null;
            }
            if (d === null || animatesGeometry(element)) {
                skipped++;
                return;
            }
            var path = document.createElementNS(ns, 'path');
            path.setAttribute('d', d);
            Array.prototype.slice.call(element.attributes).forEach(function (attribute) {
                if (GEOMETRY.indexOf(attribute.name) < 0 && attribute.name !== 'macsvgid' && attribute.name !== 'd') {
                    path.setAttribute(attribute.name, attribute.value);
                }
            });
            for (var child = element.firstChild; child; child = child.nextSibling) {
                path.appendChild(child.cloneNode(true));
            }
            var text = serializer.serializeToString(path)
                .replace(/\s+macsvgid="[^"]*"/g, '')
                .replace(/\s+xmlns="http:\/\/www\.w3\.org\/2000\/svg"/g, '');
            replace.push({target: macsvg.targetOf(element), svg: text});
        });

        if (replace.length === 0) {
            return {message: skipped > 0 ? 'No shapes could be converted (' + skipped + ' skipped).' :
                'There are no rectangles, circles, ellipses, lines, polylines or polygons to convert.'};
        }
        return {replace: replace, message: 'Converted ' + replace.length + ' shape' + (replace.length === 1 ? '' : 's') +
            ' to paths.' + (skipped > 0 ? ' Skipped ' + skipped + ' (empty, or animated size or position).' : '')};
    }
});
