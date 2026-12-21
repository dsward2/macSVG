// Convert Shapes to Paths: replaces rectangles, circles, ellipses, lines, polylines and polygons with paths.

macsvgUtility({
    name: 'Convert Shapes to Paths',
    description: 'Replaces the rect, circle, ellipse, line, polyline and polygon elements of the selection (or of ' +
        'the whole document) with path elements that draw the same shape, so they can be edited point by point ' +
        'or combined. The new path keeps the element\u2019s place, id, style, transform and other attributes. ' +
        'Shapes with an animation of their size or position (cx, r, width, points and so on) are left alone, ' +
        'because the animation would no longer work.',
    usesSelection: true,
    parameters: [
        {name: 'decimals', label: 'Decimals', type: 'number', default: 3, min: 0, max: 6}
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

        function pathData(element) {
            var name = element.localName;
            if (name === 'rect') {
                var x = element.x.baseVal.value, y = element.y.baseVal.value;
                var w = element.width.baseVal.value, h = element.height.baseVal.value;
                if (!(w > 0) || !(h > 0)) {
                    return null;
                }
                var hasRx = element.hasAttribute('rx') && element.rx.baseVal.value >= 0;
                var hasRy = element.hasAttribute('ry') && element.ry.baseVal.value >= 0;
                var rx = hasRx ? element.rx.baseVal.value : (hasRy ? element.ry.baseVal.value : 0);
                var ry = hasRy ? element.ry.baseVal.value : rx;
                rx = Math.min(rx, w / 2);
                ry = Math.min(ry, h / 2);
                if (rx === 0 || ry === 0) {
                    return 'M' + n(x) + ' ' + n(y) + 'H' + n(x + w) + 'V' + n(y + h) + 'H' + n(x) + 'Z';
                }
                return 'M' + n(x + rx) + ' ' + n(y) + 'H' + n(x + w - rx) +
                    'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x + w) + ' ' + n(y + ry) + 'V' + n(y + h - ry) +
                    'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x + w - rx) + ' ' + n(y + h) + 'H' + n(x + rx) +
                    'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x) + ' ' + n(y + h - ry) + 'V' + n(y + ry) +
                    'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x + rx) + ' ' + n(y) + 'Z';
            }
            if (name === 'circle' || name === 'ellipse') {
                var cx = element.cx.baseVal.value, cy = element.cy.baseVal.value;
                var radiusX = (name === 'circle') ? element.r.baseVal.value : element.rx.baseVal.value;
                var radiusY = (name === 'circle') ? radiusX : element.ry.baseVal.value;
                if (!(radiusX > 0) || !(radiusY > 0)) {
                    return null;
                }
                return 'M' + n(cx - radiusX) + ' ' + n(cy) +
                    'A' + n(radiusX) + ' ' + n(radiusY) + ' 0 1 0 ' + n(cx + radiusX) + ' ' + n(cy) +
                    'A' + n(radiusX) + ' ' + n(radiusY) + ' 0 1 0 ' + n(cx - radiusX) + ' ' + n(cy) + 'Z';
            }
            if (name === 'line') {
                return 'M' + n(element.x1.baseVal.value) + ' ' + n(element.y1.baseVal.value) +
                    'L' + n(element.x2.baseVal.value) + ' ' + n(element.y2.baseVal.value);
            }
            var points = element.points;
            if (!points || points.numberOfItems < 2) {
                return null;
            }
            var d = '';
            for (var i = 0; i < points.numberOfItems; i++) {
                var p = points.getItem(i);
                d += ((i === 0) ? 'M' : 'L') + n(p.x) + ' ' + n(p.y);
            }
            return (name === 'polygon') ? d + 'Z' : d;
        }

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
                d = pathData(element);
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
