// Edit Multiple Elements: one operation on everything that is selected, such as rotate or reverse path.

macsvgUtility({
    name: 'Edit Multiple Elements',
    description: 'Does the same to every selected element, or to the whole drawing. Move, scale, rotate and flip are for all ' +
        'elements. The others are for paths, also those in a selected group. Mirror path adds a mirror image to the end of the ' +
        'path, so that the line continues.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'operation', label: 'Operation', type: 'choice', default: 'Move',
            options: ['Move', 'Scale', 'Rotate', 'Flip left to right', 'Flip top to bottom', 'Path to absolute', 'Path to relative',
                'Curves to cubic Bezier', 'Path to cubic Bezier', 'Reverse path', 'Mirror path sideways', 'Mirror path up or down']},

        {name: 'moveX', label: 'Move right', type: 'number', default: 0, slider: [-500, 500, 1], showIf: {operation: 'Move'}},
        {name: 'moveY', label: 'Move down', type: 'number', default: 0, slider: [-500, 500, 1], showIf: {operation: 'Move'}},

        {name: 'scaleX', label: 'Scale x (percent)', type: 'number', default: 100, min: 0.1, slider: [10, 300, 5],
            showIf: {operation: 'Scale'}},
        {name: 'proportional', label: 'Proportional x/y', type: 'boolean', default: true, showIf: {operation: 'Scale'}},
        {name: 'scaleY', label: 'Scale y (percent)', type: 'number', default: 100, min: 0.1, slider: [10, 300, 5],
            showIf: {operation: 'Scale', proportional: false}},

        {name: 'angle', label: 'Rotate (degrees)', type: 'number', default: 0, slider: [-180, 180, 1], showIf: {operation: 'Rotate'}},

        {name: 'center', label: 'Center', type: 'choice', default: 'Of each element',
            options: ['Of each element', 'Of all together', 'At a point'],
            showIf: {operation: ['Scale', 'Rotate', 'Flip left to right', 'Flip top to bottom']}},
        {name: 'centerX', label: 'Center x', type: 'number', default: 0, slider: [0, 1000, 1],
            showIf: {operation: ['Scale', 'Rotate', 'Flip left to right', 'Flip top to bottom'], center: 'At a point'}},
        {name: 'centerY', label: 'Center y', type: 'number', default: 0, slider: [0, 1000, 1],
            showIf: {operation: ['Scale', 'Rotate', 'Flip left to right', 'Flip top to bottom'], center: 'At a point'}},

        {name: 'method', label: 'Change', type: 'choice', default: 'Coordinates', options: ['Coordinates', 'Transform attribute'],
            showIf: {operation: ['Move', 'Scale', 'Rotate', 'Flip left to right', 'Flip top to bottom']}},
        {name: 'lineWidths', label: 'Scale line widths too', type: 'boolean', default: true,
            showIf: {operation: 'Scale', method: 'Coordinates'}},

        {name: 'arcs', label: 'Convert arcs too', type: 'boolean', default: false,
            showIf: {operation: ['Curves to cubic Bezier', 'Path to cubic Bezier']}}
    ],

    examples: [
        {title: 'Rotate each element', parameters: {operation: 'Rotate', angle: 30},
         drawing: '<rect id="a" x="20" y="20" width="40" height="30" fill="#4e79a7"/><circle id="b" cx="110" cy="62" r="24" fill="#f28e2b"/><rect id="c" x="145" y="98" width="38" height="34" fill="#59a14f"/>'},
        {title: 'Rotate all together', parameters: {operation: 'Rotate', angle: 30, center: 'Of all together'},
         drawing: '<rect x="60" y="30" width="40" height="30" fill="#4e79a7"/><circle cx="120" cy="62" r="20" fill="#f28e2b"/><rect x="75" y="80" width="38" height="34" fill="#59a14f"/>'},
        {title: 'Scale each element', parameters: {operation: 'Scale', scaleX: 60},
         drawing: '<rect id="a" x="20" y="20" width="40" height="30" fill="#4e79a7"/><circle id="b" cx="110" cy="62" r="24" fill="#f28e2b"/><rect id="c" x="145" y="98" width="38" height="34" fill="#59a14f"/>'},
        {title: 'Flip left to right', parameters: {operation: 'Flip left to right', center: 'Of all together'},
         drawing: '<path d="M40 110 L40 40 L90 110 Z" fill="#4e79a7"/><path d="M110 110 L110 65 L160 110 Z" fill="#f28e2b"/>'},
        {title: 'Path to relative', parameters: {operation: 'Path to relative'}, show: 'code',
         drawing: '<path d="M20 20 L80 20 L80 60 Z"/><path d="M100 20 C120 20 140 40 140 60"/>'}
    ],

    run: function (context) {
        var p = context.parameters, operation = p.operation, svg = context.svg;
        var changes = [];
        var leftAlone = {};         // reason: how many

        function leave(reason) {
            leftAlone[reason] = (leftAlone[reason] || 0) + 1;
        }
        function counted(count, name) {
            return count + ' ' + name + (count === 1 ? '' : 's');
        }
        function finish(done, nothing, note) {
            var message = (changes.length > 0) ? done : nothing;
            Object.keys(leftAlone).forEach(function (reason) {
                message += ' Left alone: ' + leftAlone[reason] + ' ' + reason + '.';
            });
            return {changes: changes, message: message + ((note && changes.length > 0) ? ' ' + note : '')};
        }
        function rounded(value) {
            return Number(value.toFixed(6)) || 0;
        }
        function n(value) {
            return String(rounded(value));
        }

        // ---- animations

        var animated = {};          // by id: the attributes that animations elsewhere change
        macsvg.allElements().forEach(function (element) {
            if (/^(animate|set|animateColor|animateTransform|animateMotion)$/.test(element.localName)) {
                var href = element.getAttribute('href') || element.getAttributeNS('http://www.w3.org/1999/xlink', 'href') || '';
                if (href.charAt(0) === '#') {
                    (animated[href.slice(1)] = animated[href.slice(1)] || []).push(animatedAttribute(element));
                }
            }
        });
        function animatedAttribute(animation) {
            return (/Transform|Motion/.test(animation.localName)) ? 'transform' : (animation.getAttribute('attributeName') || '');
        }
        // the names of the attributes of the element that are animated; transform also stands for motion
        function animatedAttributes(element) {
            var names = Object.prototype.hasOwnProperty.call(animated, element.id) ? animated[element.id].slice() : [];
            Array.prototype.forEach.call(element.children, function (child) {
                if (/^(animate|set|animateTransform|animateMotion)$/.test(child.localName) && !child.getAttribute('href') &&
                        !child.getAttributeNS('http://www.w3.org/1999/xlink', 'href')) {
                    names.push(animatedAttribute(child));
                }
            });
            return names;
        }

        // ---- path data

        var COUNT = {M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0};

        // The segments of the data, or null if it has an error. Each has its command in upper case, whether it is
        // relative, and its points in the coordinates of the path: start, c1 and c2 (the control points, also those that
        // S and T do not write) and end.
        function parse(d) {
            var rest = d.replace(/^\s+/, ''), command = '', out = [];
            var point = [0, 0], subpath = [0, 0], previous = null;
            while (rest !== '') {
                if (/^[MLHVCSQTAZ]/i.test(rest)) {
                    command = rest.charAt(0);
                    rest = rest.slice(1);
                } else if (command === '' || /z/i.test(command)) {
                    return null;
                }
                var type = command.toUpperCase(), v = [];
                if (out.length === 0 && type !== 'M') {
                    return null;
                }
                for (var i = 0; i < COUNT[type]; i++) {
                    var match = ((type === 'A' && (i === 3 || i === 4)) ? /^[\s,]*([01])/ :
                        /^[\s,]*([-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)/).exec(rest);
                    if (!match) {
                        return null;
                    }
                    rest = rest.slice(match[0].length);
                    v.push(parseFloat(match[1]));
                }
                rest = rest.replace(/^[\s,]+/, '');

                var relative = (command !== type), x = relative ? point[0] : 0, y = relative ? point[1] : 0;
                var segment = {command: type, relative: relative && out.length > 0, start: point, c1: null, c2: null};
                if (type === 'H') {
                    segment.end = [v[0] + x, point[1]];
                } else if (type === 'V') {
                    segment.end = [point[0], v[0] + y];
                } else if (type === 'Z') {
                    segment.end = subpath;
                } else {
                    segment.end = [v[v.length - 2] + x, v[v.length - 1] + y];
                }
                if (type === 'C') {
                    segment.c1 = [v[0] + x, v[1] + y];
                    segment.c2 = [v[2] + x, v[3] + y];
                } else if (type === 'S') {
                    segment.c1 = (previous && /[CS]/.test(previous.command)) ? opposite(previous.c2, point) : point;
                    segment.c2 = [v[0] + x, v[1] + y];
                } else if (type === 'Q') {
                    segment.c1 = [v[0] + x, v[1] + y];
                } else if (type === 'T') {
                    segment.c1 = (previous && /[QT]/.test(previous.command)) ? opposite(previous.c1, point) : point;
                } else if (type === 'A') {
                    segment.arc = [Math.abs(v[0]), Math.abs(v[1]), v[2], v[3], v[4]];
                } else if (type === 'M') {
                    subpath = segment.end;
                    command = relative ? 'l' : 'L';     // more numbers after a moveto are lines
                }
                out.push(segment);
                previous = segment;
                point = segment.end;
            }
            return out;
        }
        function opposite(control, point) {
            return [2 * point[0] - control[0], 2 * point[1] - control[1]];
        }

        // Path data of the segments. Relative numbers count from the point as it is written, so that rounding does not add up.
        function write(segments) {
            var at = [0, 0], subpath = [0, 0];
            return segments.map(function (segment, index) {
                var type = segment.command, relative = segment.relative && index > 0;
                if (type === 'Z') {
                    at = subpath;
                    return relative ? 'z' : 'Z';
                }
                function pair(point) {
                    return n(rounded(point[0]) - (relative ? at[0] : 0)) + ',' + n(rounded(point[1]) - (relative ? at[1] : 0));
                }
                var end = pair(segment.end), text = end;
                if (type === 'H') {
                    text = end.split(',')[0];
                } else if (type === 'V') {
                    text = end.split(',')[1];
                } else if (type === 'C') {
                    text = pair(segment.c1) + ' ' + pair(segment.c2) + ' ' + end;
                } else if (type === 'S') {
                    text = pair(segment.c2) + ' ' + end;
                } else if (type === 'Q') {
                    text = pair(segment.c1) + ' ' + end;
                } else if (type === 'A') {
                    text = n(segment.arc[0]) + ',' + n(segment.arc[1]) + ' ' + n(segment.arc[2]) + ' ' + segment.arc[3] + ',' +
                        segment.arc[4] + ' ' + end;
                }
                at = [rounded(segment.end[0]), rounded(segment.end[1])];
                if (type === 'M') {
                    subpath = at;
                }
                return (relative ? type.toLowerCase() : type) + text;
            }).join(' ');
        }

        function copyOf(segment, values) {
            return Object.assign({}, segment, values);
        }

        function toCubic(segments, includingLines) {
            var out = [];
            segments.forEach(function (segment) {
                var type = segment.command, start = segment.start, end = segment.end, c = segment.c1;
                function third(point) {
                    return [(point[0] + 2 * c[0]) / 3, (point[1] + 2 * c[1]) / 3];
                }
                if (type === 'S') {
                    out.push(copyOf(segment, {command: 'C', relative: false}));
                } else if (type === 'Q' || type === 'T') {
                    out.push(copyOf(segment, {command: 'C', relative: false, c1: third(start), c2: third(end)}));
                } else if (/[LHV]/.test(type) && includingLines) {
                    out.push(copyOf(segment, {command: 'C', relative: false, c1: end, c2: end}));
                } else if (type === 'A' && p.arcs) {
                    curvesOfArc(segment).forEach(function (curve) {
                        out.push(curve);
                    });
                } else {
                    out.push(copyOf(segment, {relative: false}));
                }
            });
            return out;
        }

        function curvesOfArc(segment) {
            var at = segment.start;
            var parts = (segment.arc[0] === 0 || segment.arc[1] === 0) ? [['C'].concat(at, segment.end, segment.end)] :
                (at[0] === segment.end[0] && at[1] === segment.end[1]) ? [] :
                macsvg.arcToCurves(at[0], at[1], ['A'].concat(segment.arc, segment.end));
            return parts.map(function (part, index) {
                var last = (index === parts.length - 1);
                var curve = {command: 'C', relative: false, start: at, c1: [part[1], part[2]], c2: [part[3], part[4]],
                    end: last ? segment.end : [part[5], part[6]]};
                at = curve.end;
                return curve;
            });
        }

        // the last subpath comes first, and S and T become C and Q, because the segment that they continue now follows
        function reverse(segments) {
            var out = [], last = segments.length - 1;
            while (last >= 0) {
                var closes = (segments[last].command === 'Z');
                if (closes) {
                    last--;
                }
                var first = last + 1;
                while (first > 0 && !/[MZ]/.test(segments[first - 1].command)) {
                    first--;
                }
                var start = (last >= 0) ? segments[last].end : [0, 0];
                out.push({command: 'M', relative: false, start: start, end: start});
                for (var i = last; i >= first; i--) {
                    var segment = segments[i], type = segment.command;
                    var turned = copyOf(segment, {relative: false, start: segment.end, end: segment.start,
                        command: (type === 'S') ? 'C' : (type === 'T') ? 'Q' : type});
                    if (turned.command === 'C') {
                        turned.c1 = segment.c2;
                        turned.c2 = segment.c1;
                    } else if (type === 'A') {
                        turned.arc = segment.arc.slice(0, 4).concat(1 - segment.arc[4]);
                    }
                    out.push(turned);
                }
                if (closes) {
                    out.push({command: 'Z', relative: false, start: start, end: start});
                }
                last = (first > 0 && segments[first - 1].command === 'M') ? first - 2 : first - 1;
            }
            return out;
        }

        // the path, and its mirror image about its last point, drawn backwards so that the line continues
        function mirror(segments, scaleX, scaleY) {
            var center = segments[segments.length - 1].end;
            var image = transformSegments(reverse(segments), {a: scaleX, b: 0, c: 0, d: scaleY,
                e: center[0] * (1 - scaleX), f: center[1] * (1 - scaleY)});
            if (segments[segments.length - 1].command !== 'Z') {
                image.shift();
            }
            return segments.concat(image);
        }

        function apply(m, point) {
            return [m.a * point[0] + m.c * point[1] + m.e, m.b * point[0] + m.d * point[1] + m.f];
        }

        // an ellipse stays an ellipse under any matrix: the new axes are those of the matrix times the old ellipse
        function transformArc(arc, m) {
            var turn = arc[2] * Math.PI / 180, cos = Math.cos(turn), sin = Math.sin(turn);
            var a = (m.a * cos + m.c * sin) * arc[0], b = (m.b * cos + m.d * sin) * arc[0];
            var c = (m.c * cos - m.a * sin) * arc[1], d = (m.d * cos - m.b * sin) * arc[1];
            var sweep = (m.a * m.d - m.b * m.c < 0) ? 1 - arc[4] : arc[4];
            if (Math.abs(a * c + b * d) < 1e-9 * (a * a + b * b + c * c + d * d)) {     // still at right angles
                return [Math.hypot(a, b), Math.hypot(c, d), degreesOf(a, b), arc[3], sweep];
            }
            var half = Math.atan2(2 * (a * c + b * d), a * a + b * b - c * c - d * d) / 2;
            var u = [a * Math.cos(half) + c * Math.sin(half), b * Math.cos(half) + d * Math.sin(half)];
            var v = [c * Math.cos(half) - a * Math.sin(half), d * Math.cos(half) - b * Math.sin(half)];
            return [Math.hypot(u[0], u[1]), Math.hypot(v[0], v[1]), degreesOf(u[0], u[1]), arc[3], sweep];
        }
        // half a turn more or less is the same ellipse
        function degreesOf(x, y) {
            var degrees = rounded(Math.atan2(y, x) * 180 / Math.PI);
            return (degrees > 90) ? degrees - 180 : (degrees <= -90) ? degrees + 180 : degrees;
        }

        // every command stays the same, except that H and V become L if the lines are turned
        function transformSegments(segments, m) {
            var straight = isZero(m.b) && isZero(m.c);
            return segments.map(function (segment) {
                var out = copyOf(segment, {start: apply(m, segment.start), end: apply(m, segment.end),
                    c1: segment.c1 && apply(m, segment.c1), c2: segment.c2 && apply(m, segment.c2)});
                if (segment.arc) {
                    out.arc = isMove(m) ? segment.arc : transformArc(segment.arc, m);
                }
                if (!straight && /[HV]/.test(segment.command)) {
                    out.command = 'L';
                }
                return out;
            });
        }

        // ---- operations on path data

        var PATHS = {
            'Path to absolute': ['Made absolute: ', function (segments) {
                return segments.map(function (segment) { return copyOf(segment, {relative: false}); });
            }],
            'Path to relative': ['Made relative: ', function (segments) {
                return segments.map(function (segment) { return copyOf(segment, {relative: true}); });
            }],
            'Curves to cubic Bezier': ['Converted the curves of ', function (segments) { return toCubic(segments, false); }],
            'Path to cubic Bezier': ['Converted ', function (segments) { return toCubic(segments, true); }],
            'Reverse path': ['Reversed ', reverse],
            'Mirror path sideways': ['Mirrored ', function (segments) { return mirror(segments, -1, 1); }],
            'Mirror path up or down': ['Mirrored ', function (segments) { return mirror(segments, 1, -1); }]
        };
        // whether a conversion has nothing to do, so that the text of the data can stay as it is
        function isConverted(segments) {
            return segments.every(function (segment, index) {
                var type = segment.command, curve = /[SQT]/.test(type) || (type === 'A' && p.arcs);
                return (operation === 'Path to relative') ? (segment.relative || index === 0) :
                    (operation === 'Path to absolute') ? !segment.relative :
                    !segment.relative && !curve && !(operation === 'Path to cubic Bezier' && /[LHV]/.test(type));
            });
        }

        if (PATHS[operation]) {
            var already = 0, isConversion = /^(Path|Curves) to/.test(operation);
            macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
                var d = (element.localName === 'path') ? (element.getAttribute('d') || '').trim() : '';
                if (d === '' || d === 'none') {
                    return;
                }
                var segments = parse(d);
                if (segments === null) {
                    leave('with an error in the path data');
                } else if (animatedAttributes(element).indexOf('d') >= 0) {
                    leave('with animated path data');
                } else if (isConversion && isConverted(segments)) {
                    already++;
                } else {
                    changes.push({target: macsvg.targetOf(element), set: {d: write(PATHS[operation][1](segments))}});
                }
            });
            return finish(PATHS[operation][0] + counted(changes.length, 'path') + '.' +
                    (already > 0 ? ' ' + counted(already, 'path') + ' already had that form.' : ''),
                already > 0 ? 'The paths have that form already.' : 'There are no paths to change.');
        }

        // ---- operations on all elements

        function isZero(value) {
            return Math.abs(value) < 1e-9;
        }
        function isMove(m) {
            return isZero(m.a - 1) && isZero(m.d - 1) && isZero(m.b) && isZero(m.c);
        }
        function isStraight(m) {
            return isZero(m.b) && isZero(m.c);
        }
        function isEven(m) {
            var size = Math.hypot(m.a, m.b);
            return isZero((m.a * m.c + m.b * m.d) / (size * size)) && isZero(Math.hypot(m.c, m.d) / size - 1);
        }
        function sizeOf(m) {
            return Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
        }
        // a matrix without the noise of the calculation, such as 1e-17 for 0
        function clean(m) {
            var out = {};
            ['a', 'b', 'c', 'd', 'e', 'f'].forEach(function (name) {
                out[name] = Number(m[name].toFixed(12)) || 0;
            });
            return out;
        }
        function matrix(a, b, c, d, e, f) {
            var m = svg.createSVGMatrix();
            m.a = a; m.b = b; m.c = c; m.d = d; m.e = e; m.f = f;
            return m;
        }

        // the operation as a matrix in the coordinates of the drawing
        var rad = (operation === 'Rotate') ? (Number(p.angle) || 0) * Math.PI / 180 : 0;
        var factorX = Number(p.scaleX) / 100, factorY = p.proportional ? factorX : Number(p.scaleY) / 100;
        if (operation === 'Scale' && !(factorX > 0 && factorY > 0)) {
            return {message: 'The scale must be greater than zero.'};
        }
        var linear = (operation === 'Scale') ? [factorX, 0, 0, factorY] :
            (operation === 'Rotate') ? [Math.cos(rad), Math.sin(rad), -Math.sin(rad), Math.cos(rad)] :
            (operation === 'Flip left to right') ? [-1, 0, 0, 1] : (operation === 'Flip top to bottom') ? [1, 0, 0, -1] : [1, 0, 0, 1];
        var moveX = (operation === 'Move') ? Number(p.moveX) || 0 : 0, moveY = (operation === 'Move') ? Number(p.moveY) || 0 : 0;
        if (linear.join() === '1,0,0,1' && moveX === 0 && moveY === 0) {
            return {message: {Move: 'Enter how far to move.', Scale: 'Enter a scale other than 100 percent.',
                Rotate: 'Enter an angle.'}[operation] || 'Choose an operation.'};
        }
        function aroundPoint(x, y) {
            return matrix(linear[0], linear[1], linear[2], linear[3], x - linear[0] * x - linear[2] * y + moveX,
                y - linear[1] * x - linear[3] * y + moveY);
        }

        var screen = svg.getScreenCTM();
        function toRoot(element) {
            var m = screen && element.getScreenCTM && element.getScreenCTM();
            return m ? screen.inverse().multiply(m) : null;
        }
        // the matrix of the operation in other coordinates
        function inside(whole, coordinates) {
            return clean(coordinates.inverse().multiply(whole).multiply(coordinates));
        }

        function ownStyle(element, name) {
            return element.style ? element.style.getPropertyValue(name) : '';
        }
        // Sets a property where the element has it: in its style, or as an attribute unless a style rule is stronger
        function setProperty(element, set, name, value) {
            if (!ownStyle(element, name)) {
                var before = window.getComputedStyle(element).getPropertyValue(name);
                element.setAttribute(name, value);
                if (window.getComputedStyle(element).getPropertyValue(name) !== before) {
                    set[name] = value;
                    return;
                }
            }
            element.style.setProperty(name, value + (name === 'font-size' ? 'px' : ''));
            set.style = element.getAttribute('style');
        }
        function scaleLines(element, set, factor) {
            var style = window.getComputedStyle(element);
            if (isZero(factor - 1) || style.stroke === 'none' || style.getPropertyValue('vector-effect') === 'non-scaling-stroke') {
                return;
            }
            setProperty(element, set, 'stroke-width', n(parseFloat(style.strokeWidth) * factor));
            var dashes = style.getPropertyValue('stroke-dasharray');
            if (dashes && dashes !== 'none' && dashes.indexOf('%') < 0) {
                setProperty(element, set, 'stroke-dasharray', dashes.split(/[\s,]+/).map(function (dash) {
                    return n(parseFloat(dash) * factor);
                }).join(' '));
                var offset = parseFloat(style.getPropertyValue('stroke-dashoffset')) || 0;
                if (offset !== 0) {
                    setProperty(element, set, 'stroke-dashoffset', n(offset * factor));
                }
            }
        }

        // gradientUnits or patternUnits, which can come from the gradient or pattern that this one refers to
        function unitsOf(server, name) {
            for (var i = 0; server && i < 10; i++) {
                if (server.hasAttribute(name)) {
                    return server.getAttribute(name);
                }
                var href = server.getAttribute('href') || server.getAttributeNS('http://www.w3.org/1999/xlink', 'href') || '';
                server = document.getElementById(href.slice(1));
            }
            return 'objectBoundingBox';
        }
        function isSet(style, name) {
            var value = style.getPropertyValue(name);
            return !!value && value !== 'none';
        }
        function hasOwnEffect(element) {
            var style = window.getComputedStyle(element);
            return ['clip-path', 'mask', 'filter', '-webkit-mask', '-webkit-mask-image', '-webkit-clip-path'].some(function (name) {
                return /url\(/.test(style.getPropertyValue(name));
            });
        }
        // whether new coordinates would leave something behind, such as a pattern that is fixed to the drawing
        function looksDifferent(element, m, whole) {
            if (hasOwnEffect(element)) {
                return true;
            }
            var style = window.getComputedStyle(element);
            // in a group that is scaled unevenly, a line is thicker one way than the other, and that must turn too
            if (isEven(whole) && !isEven(m) && isSet(style, 'stroke')) {
                return true;
            }
            var upright = isStraight(m) && m.a > 0 && m.d > 0;
            if (!isMove(m) && !(upright && isEven(m)) &&
                    (isSet(style, 'marker-start') || isSet(style, 'marker-mid') || isSet(style, 'marker-end'))) {
                return true;
            }
            return ['fill', 'stroke'].some(function (name) {
                var match = /url\(["']?[^#"')]*#([^"')]+)/.exec(style.getPropertyValue(name));
                if (!match) {
                    return false;
                }
                var server = document.getElementById(match[1]);
                if (!server) {
                    return false;
                }
                var isPattern = (server.localName === 'pattern');
                return unitsOf(server, isPattern ? 'patternUnits' : 'gradientUnits') !== 'objectBoundingBox' ||
                    (isPattern ? !isMove(m) : !upright);
            });
        }

        // The attributes of an element after the matrix, in the element's own coordinates; null if they cannot show it
        function newCoordinates(element, m) {
            var name = element.localName, set = {};
            function value(attribute) {
                return element[attribute].baseVal.value;
            }
            function put(attribute, number) {
                if (rounded(number) !== rounded(value(attribute))) {
                    set[attribute] = n(number);
                }
            }
            function putPoint(x, y) {
                var point = apply(m, [value(x), value(y)]);
                put(x, point[0]);
                put(y, point[1]);
            }
            function putBox() {
                var one = apply(m, [value('x'), value('y')]);
                var two = apply(m, [value('x') + value('width'), value('y') + value('height')]);
                put('x', Math.min(one[0], two[0]));
                put('y', Math.min(one[1], two[1]));
                if (!isMove(m)) {
                    put('width', Math.abs(two[0] - one[0]));
                    put('height', Math.abs(two[1] - one[1]));
                }
            }
            var upright = isStraight(m) && m.a > 0 && m.d > 0, dashed = isSet(window.getComputedStyle(element), 'stroke-dasharray');

            if (name === 'path') {
                var segments = parse((element.getAttribute('d') || '').trim());
                if (!segments || segments.length === 0) {
                    return null;
                }
                set.d = write(transformSegments(segments, m));
            } else if (name === 'polygon' || name === 'polyline') {
                var points = [];
                for (var i = 0; i < element.points.numberOfItems; i++) {
                    var point = element.points.getItem(i);
                    points.push(apply(m, [point.x, point.y]).map(n).join(','));
                }
                if (points.length === 0) {
                    return null;
                }
                set.points = points.join(' ');
            } else if (name === 'line') {
                putPoint('x1', 'y1');
                putPoint('x2', 'y2');
            } else if (name === 'circle') {
                if (!isEven(m) || (dashed && !upright)) {
                    return null;
                }
                putPoint('cx', 'cy');
                if (!isMove(m)) {
                    put('r', value('r') * sizeOf(m));
                }
            } else if (name === 'ellipse') {
                if (!isStraight(m) || (dashed && !upright)) {
                    return null;
                }
                putPoint('cx', 'cy');
                if (!isMove(m)) {
                    put('rx', value('rx') * Math.abs(m.a));
                    put('ry', value('ry') * Math.abs(m.d));
                }
            } else if (name === 'rect') {
                if (!isStraight(m) || (dashed && !upright)) {
                    return null;
                }
                putBox();
                var hasX = element.hasAttribute('rx'), hasY = element.hasAttribute('ry');
                if ((hasX || hasY) && !isMove(m)) {
                    var rx = value(hasX ? 'rx' : 'ry'), ry = value(hasY ? 'ry' : 'rx');
                    set.rx = n(rx * Math.abs(m.a));
                    set.ry = n(ry * Math.abs(m.d));
                }
            } else if (name === 'image') {
                if (!upright || !isEven(m) || !element.hasAttribute('width') || !element.hasAttribute('height')) {
                    if (!isMove(m)) {
                        return null;
                    }
                }
                putBox();
            } else if (name === 'use' || name === 'foreignObject' || name === 'svg') {
                if (!isMove(m)) {
                    return null;
                }
                putPoint('x', 'y');
            } else if (name === 'text') {
                return newTextCoordinates(element, m, set);
            } else {
                return null;
            }
            return [{element: element, set: set}];
        }

        // a text and its tspans; several x or y place letters one by one
        function newTextCoordinates(text, m, set) {
            var parts = Array.prototype.slice.call(text.getElementsByTagName('*'));
            var isSimple = parts.every(function (part) { return part.localName === 'tspan'; });
            var style = window.getComputedStyle(text);
            if (!isMove(m)) {
                var fixed = ['dx', 'dy', 'rotate', 'textLength'];
                isSimple = isSimple && isStraight(m) && isEven(m) && m.a > 0 && m.d > 0 && !fixed.some(function (name) {
                    return text.hasAttribute(name);
                }) && parts.every(function (part) {
                    return Array.prototype.every.call(part.attributes, function (attribute) {
                        return /^(x|y|id|macsvgid|fill|font-weight|font-style)$/.test(attribute.name);
                    });
                }) && ['letter-spacing', 'word-spacing'].every(function (name) {
                    return /^(normal|0|0px|)$/.test(style.getPropertyValue(name));
                });
            }
            if (!isSimple) {
                return null;
            }
            var out = [{element: text, set: set}];
            [text].concat(parts).forEach(function (part) {
                var partSet = (part === text) ? set : {};
                [['x', m.a, m.e], ['y', m.d, m.f]].forEach(function (axis) {
                    var list = part[axis[0]].baseVal, numbers = [];
                    for (var i = 0; i < list.numberOfItems; i++) {
                        numbers.push(n(list.getItem(i).value * axis[1] + axis[2]));
                    }
                    if (numbers.length > 0 && numbers.join(' ') !== part.getAttribute(axis[0])) {
                        partSet[axis[0]] = numbers.join(' ');
                    } else if (numbers.length === 0 && part === text && rounded(axis[2]) !== 0) {
                        partSet[axis[0]] = n(axis[2]);
                    }
                });
                if (part !== text && Object.keys(partSet).length > 0) {
                    out.push({element: part, set: partSet});
                }
            });
            if (!isMove(m)) {
                setProperty(text, set, 'font-size', n(parseFloat(style.fontSize) * m.a));
            }
            return out;
        }

        // the matrix as the shortest text
        function transformText(m) {
            if (isMove(m)) {
                return 'translate(' + n(m.e) + ' ' + n(m.f) + ')';
            }
            if (isStraight(m)) {
                return 'translate(' + n(m.e) + ' ' + n(m.f) + ') scale(' + n(m.a) + (isZero(m.a - m.d) ? '' : ' ' + n(m.d)) + ')';
            }
            if (isZero(m.a - m.d) && isZero(m.b + m.c) && isZero(m.a * m.a + m.b * m.b - 1)) {
                // the point that stays in place
                var bottom = 2 - 2 * m.a;
                var x = ((1 - m.a) * m.e - m.b * m.f) / bottom, y = (m.b * m.e + (1 - m.a) * m.f) / bottom;
                return 'rotate(' + n(Math.atan2(m.b, m.a) * 180 / Math.PI) + ' ' + n(x) + ' ' + n(y) + ')';
            }
            return 'matrix(' + [m.a, m.b, m.c, m.d, m.e, m.f].map(n).join(' ') + ')';
        }

        var withTransform = 0, wantsCoordinates = (p.method !== 'Transform attribute');
        var linesToo = (operation !== 'Scale' || !wantsCoordinates || p.lineWidths);

        function addTransform(element, whole) {
            var parent = (element.parentNode === svg) ? svg.createSVGMatrix() : toRoot(element.parentNode);
            if (!parent || animatedAttributes(element).indexOf('transform') >= 0) {
                leave('with an animated transform or motion');
                return false;
            }
            if (element.localName === 'svg') {
                leave('inner svg, which can only be moved');
                return false;
            }
            if (ownStyle(element, 'transform') || (!element.hasAttribute('transform') &&
                    isSet(window.getComputedStyle(element), 'transform'))) {
                leave('with a transform in its style');
                return false;
            }
            var set = {transform: macsvg.prependTransform(element, transformText(inside(whole, parent)))};
            if (!linesToo && element.localName !== 'g') {
                scaleLines(element, set, 1 / sizeOf(whole));
            }
            changes.push({target: macsvg.targetOf(element), set: set});
            withTransform++;
            return true;
        }

        var GROUPS = {g: 1, a: 1, 'switch': 1};
        var DRAWN = {path: 1, rect: 1, circle: 1, ellipse: 1, line: 1, polyline: 1, polygon: 1, text: 1, image: 1, use: 1,
            foreignObject: 1, svg: 1, g: 1, a: 1, 'switch': 1};

        // changes an element, or everything in a group; false if nothing could be changed
        function change(element, whole) {
            var own = toRoot(element);
            if (!wantsCoordinates || !own || isZero(own.a * own.d - own.b * own.c)) {
                return addTransform(element, whole);
            }
            if (GROUPS[element.localName]) {
                // what belongs to the group as a whole, or moves by itself, would not follow new coordinates
                var moves = [element].concat(Array.prototype.slice.call(element.getElementsByTagName('*'))).some(function (inner) {
                    return animatedAttributes(inner).length > 0 && animatedAttributes(inner).some(function (name) {
                        return !/^(fill|stroke|opacity|fill-opacity|stroke-opacity|visibility|display|color)$/.test(name);
                    });
                });
                if (moves || hasOwnEffect(element)) {
                    return addTransform(element, whole);
                }
                var done = false;
                Array.prototype.slice.call(element.children).forEach(function (child) {
                    if (DRAWN[child.localName] && change(child, whole)) {
                        done = true;
                    }
                });
                return done;
            }
            var m = inside(whole, own);
            var isAnimated = animatedAttributes(element).some(function (name) {
                return !/^(fill|stroke|opacity|fill-opacity|stroke-opacity|visibility|display|color)$/.test(name);
            });
            var parts = (isAnimated || looksDifferent(element, m, whole)) ? null : newCoordinates(element, m);
            if (!parts) {
                return addTransform(element, whole);
            }
            if (linesToo && operation === 'Scale') {
                scaleLines(element, parts[0].set, sizeOf(m));
            }
            parts.forEach(function (part) {
                if (Object.keys(part.set).length > 0) {
                    changes.push({target: macsvg.targetOf(part.element), set: part.set});
                }
            });
            return true;
        }

        var targets = macsvg.topLevelTargets(context.selectedIds).filter(function (element) {
            return DRAWN[element.localName] && !element.closest('defs, pattern, clipPath, mask, marker, symbol');
        });
        if (targets.length === 0) {
            return {message: 'There is nothing to change in the selection.'};
        }
        var middle = [Number(p.centerX) || 0, Number(p.centerY) || 0];
        if (p.center === 'Of all together') {
            var box = macsvg.contentBounds(svg, {onlyIds: context.selectedIds});
            if (!box) {
                return {message: 'There is nothing to change in the selection.'};
            }
            middle = [box.x + box.width / 2, box.y + box.height / 2];
        }
        // all the centers first, because changing one element could change what another shows, such as a use of it
        var wholes = targets.map(function (element) {
            if (operation === 'Move' || p.center !== 'Of each element') {
                return aroundPoint(middle[0], middle[1]);
            }
            var own = toRoot(element), bounds = null;
            try {
                bounds = element.getBBox();
            } catch (error) {
                bounds = null;
            }
            if (!own || !bounds || (bounds.width === 0 && bounds.height === 0)) {
                return null;
            }
            var point = apply(own, [bounds.x + bounds.width / 2, bounds.y + bounds.height / 2]);
            return aroundPoint(point[0], point[1]);
        });
        var count = 0;
        targets.forEach(function (element, index) {
            if (!wholes[index]) {
                leave('without a size');
            } else if (change(element, wholes[index])) {
                count++;
            }
        });

        var verb = {Move: 'Moved ', Scale: 'Scaled ', Rotate: 'Rotated '}[operation] || 'Flipped ';
        return finish(verb + counted(count, 'element') + '.', 'Nothing was changed.', (wantsCoordinates && withTransform > 0) ?
            'Coordinates alone would not do for ' + withTransform + ', which got a transform.' : '');
    }
});
