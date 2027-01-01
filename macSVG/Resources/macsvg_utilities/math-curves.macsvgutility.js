// Math Curves: Lissajous and rose curves, superformula shapes, spirals, a heart and the butterfly curve, as smooth Bezier paths.

macsvgUtility({
    name: 'Math Curves',
    description: 'Draws a famous curve as one smooth path: a Lissajous curve, a rose, a superformula shape, a spiral, a heart or a ' +
        'butterfly. With more than one copy, smaller and turned copies go inside the first one. Sizes and places are in percent of the page.',
    usesSelection: false,
    preview: true,
    parameters: [
        {name: 'kind', label: 'Curve', type: 'choice', default: 'Lissajous', options: ['Lissajous', 'Rose', 'Superformula', 'Spiral', 'Heart', 'Butterfly']},

        {name: 'across', label: 'Swings across', type: 'number', default: 3, min: 1, max: 60, slider: [1, 15, 1], showIf: {kind: 'Lissajous'}},
        {name: 'down', label: 'Swings up and down', type: 'number', default: 4, min: 1, max: 60, slider: [1, 15, 1], showIf: {kind: 'Lissajous'}},
        {name: 'phase', label: 'Phase (degrees)', type: 'number', default: 90, slider: [0, 180, 1], showIf: {kind: 'Lissajous'}},

        {name: 'petals', label: 'Petals (n)', type: 'number', default: 5, min: 1, max: 60, slider: [1, 20, 1], showIf: {kind: 'Rose'}},
        {name: 'divisor', label: 'Divided by (d)', type: 'number', default: 1, min: 1, max: 40, slider: [1, 12, 1], showIf: {kind: 'Rose'}},
        {name: 'offset', label: 'Open the middle (percent)', type: 'number', default: 0, min: 0, slider: [0, 300, 5], showIf: {kind: 'Rose'}},

        {name: 'shape', label: 'Shape', type: 'choice', default: 'Starfish', options: ['Starfish', 'Flower', 'Sun', 'Sparkle', 'Rounded triangle',
            'Rounded square', 'Burst', 'Needles', 'Own values'], showIf: {kind: 'Superformula'}},
        {name: 'm', label: 'Corners (m)', type: 'number', default: 6, min: 0, max: 60, slider: [0, 24, 1],
            showIf: {kind: 'Superformula', shape: 'Own values'}},
        {name: 'n1', label: 'n1', type: 'number', default: 1, min: 0.05, slider: [0.1, 20, 0.1], showIf: {kind: 'Superformula', shape: 'Own values'}},
        {name: 'n2', label: 'n2', type: 'number', default: 1.7, min: 0, slider: [0, 20, 0.1], showIf: {kind: 'Superformula', shape: 'Own values'}},
        {name: 'n3', label: 'n3', type: 'number', default: 1.7, min: 0, slider: [0, 20, 0.1], showIf: {kind: 'Superformula', shape: 'Own values'}},

        {name: 'spiral', label: 'Spiral', type: 'choice', default: 'Even', options: ['Even', 'Growing', 'Golden'], showIf: {kind: 'Spiral'}},
        {name: 'turns', label: 'Turns', type: 'number', default: 5, min: 0.1, max: 200, slider: [0.5, 20, 0.5], showIf: {kind: 'Spiral'}},
        {name: 'inner', label: 'Start (percent of the size)', type: 'number', default: 2, min: 0, max: 99, slider: [0, 90, 1],
            showIf: {kind: 'Spiral', spiral: ['Even', 'Growing']}},
        {name: 'direction', label: 'Direction', type: 'choice', default: 'Clockwise', options: ['Clockwise', 'Counterclockwise'], showIf: {kind: 'Spiral'}},

        {name: 'size', label: 'Size (percent)', type: 'number', default: 80, min: 0.1, slider: [5, 150, 1]},
        {name: 'squeeze', label: 'Height (percent of width)', type: 'number', default: 100, min: 1, slider: [10, 200, 5]},
        {name: 'turn', label: 'Turn (degrees)', type: 'number', default: 0, slider: [-180, 180, 1]},
        {name: 'centerX', label: 'Center x (percent)', type: 'number', default: 50, slider: [0, 100, 1]},
        {name: 'centerY', label: 'Center y (percent)', type: 'number', default: 50, slider: [0, 100, 1]},

        {name: 'copies', label: 'Copies', type: 'number', default: 1, min: 1, max: 100, slider: [1, 40, 1]},
        {name: 'lastSize', label: 'Last copy size (percent)', type: 'number', default: 20, min: 0.1, slider: [1, 200, 1]},
        {name: 'twist', label: 'Last copy turned (degrees)', type: 'number', default: 45, slider: [-360, 360, 1]},

        {name: 'color', label: 'Line color', type: 'string', default: '#1f5fa8'},
        {name: 'lastColor', label: 'Last copy line color', type: 'string', default: '#e4572e'},
        {name: 'lineWidth', label: 'Line width (percent)', type: 'number', default: 0.5, min: 0, slider: [0, 5, 0.1]},
        {name: 'fill', label: 'Fill color (or none)', type: 'string', default: 'none'}
    ],

    examples: [
        {title: 'Lissajous'},
        {title: 'Rose', parameters: {kind: 'Rose', petals: 7, divisor: 4}},
        {title: 'Starfish', parameters: {kind: 'Superformula', fill: '#f2b233'}},
        {title: 'Golden spiral', parameters: {kind: 'Spiral', spiral: 'Golden', turns: 3}},
        {title: 'Heart', parameters: {kind: 'Heart', fill: '#e4572e', color: '#8a1c0a'}},
        {title: 'Butterfly', parameters: {kind: 'Butterfly'}},
        {title: 'Twenty copies of a rose', parameters: {kind: 'Rose', petals: 3, copies: 20, twist: 90}}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind;
        // m, n1, n2, n3
        var SHAPES = {'Starfish': [5, 2, 7, 7], 'Flower': [8, 6, 8, 8], 'Sun': [16, 2, 0.9, 0.9], 'Sparkle': [8, 0.5, 0.5, 0.5], 'Rounded triangle': [3, 4.5, 10, 10],
            'Rounded square': [4, 12, 15, 15], 'Burst': [20, 9, 14, 14], 'Needles': [12, 0.3, 1.2, 1.2]};

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = ({
            'Lissajous': [['across', 'Swings across', 1, 60, true], ['down', 'Swings up and down', 1, 60, true], ['phase', 'Phase', -1e6, 1e6]],
            'Rose': [['petals', 'Petals', 1, 60, true], ['divisor', 'Divided by', 1, 40, true], ['offset', 'Open the middle', 0, 10000]],
            'Superformula': (p.shape !== 'Own values') ? [] : [['m', 'Corners', 0, 60, true], ['n1', 'n1', 0.05, 1000], ['n2', 'n2', 0, 1000], ['n3', 'n3', 0, 1000]],
            'Spiral': [['turns', 'Turns', 0.1, 200]].concat(p.spiral === 'Golden' ? [] : [['inner', 'Start', 0, 99]])
        }[kind] || []).concat([['size', 'Size', 0.1, 10000], ['squeeze', 'Height', 1, 10000], ['turn', 'Turn', -1e6, 1e6],
            ['centerX', 'Center x', -1000, 1000], ['centerY', 'Center y', -1000, 1000], ['copies', 'Copies', 1, 100, true],
            ['lastSize', 'Last copy size', 0.1, 10000], ['twist', 'Last copy turned', -1e6, 1e6], ['lineWidth', 'Line width', 0, 100]]).filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var color = String(p.color).trim(), lastColor = (p.copies > 1) ? String(p.lastColor).trim() : color, fill = String(p.fill).trim() || 'none';
        var wrongColor = [color, lastColor, fill].filter(function (text) { return text !== 'none' && !macsvg.isColor(text); })[0];
        if (wrongColor !== undefined) {
            return {message: '"' + wrongColor + '" is not a color.'};
        }

        // ---- the curve: f gives a point for each t, up is negative; ends are the values of t where the pieces of the path meet

        var f, ends = [], isClosed = true, isMiddled = false, isSharp = false, note, i;
        function gcd(a, b) {
            return b ? gcd(b, a % b) : a;
        }
        function evenly(from, to, pieces) {
            pieces = Math.ceil(pieces);
            for (var k = ends.length ? 1 : 0; k <= pieces; k++) {
                ends.push(from + (to - from) * k / pieces);
            }
        }
        function polar(r, angle) {       // clockwise from the top
            return [r * Math.sin(angle), -r * Math.cos(angle)];
        }
        if (kind === 'Lissajous') {
            var common = gcd(p.across, p.down), a = p.across / common, b = p.down / common, phase = p.phase * Math.PI / 180;
            f = function (t) { return [Math.sin(a * t + phase), -Math.sin(b * t)]; };
            evenly(0, 2 * Math.PI, 12 * Math.max(a, b));
            note = 'x = sin(' + a + 't + ' + macsvg.formatNumber(Number(p.phase)) + '\u00b0), y = sin(' + b + 't)';
        } else if (kind === 'Rose') {
            var shared = gcd(p.petals, p.divisor), top = p.petals / shared, bottom = p.divisor / shared, open = p.offset / 100;
            f = function (t) { return polar((Math.cos(top / bottom * t) + open) / (1 + open), t); };
            // an odd rose is complete after half the way
            var way = Math.PI * bottom * ((open === 0 && top * bottom % 2 === 1) ? 1 : 2);
            evenly(0, way, way / (2 * Math.PI) * (12 * top / bottom + 12));
            note = 'r = cos(' + top + (bottom > 1 ? '/' + bottom : '') + ' \u00d7 angle)' + (open ? ' + ' + macsvg.formatNumber(open) : '');
        } else if (kind === 'Superformula') {
            var values = SHAPES[p.shape] || [p.m, p.n1, p.n2, p.n3].map(Number), m = values[0];
            f = function (t) {
                var sum = Math.pow(Math.abs(Math.cos(m * t / 4)), values[2]) + Math.pow(Math.abs(Math.sin(m * t / 4)), values[3]);
                return polar(Math.pow(sum, -1 / values[1]), t);
            };
            isSharp = true;
            if (m === 0) {
                evenly(0, 2 * Math.PI, 16);
            } else {
                // corners are where the cosine or sine is 0 and in the middle between; the pieces are shorter toward them
                var rounds = (m % 2 && values[2] !== values[3]) ? 2 : 1, sections = 2 * m * rounds, each = Math.max(6, Math.ceil(48 / m));
                // exponents below 1 give needles at the corners, which need many short pieces
                var least = Math.min.apply(null, [1].concat(values.slice(2).filter(function (value) { return value > 0; })));
                var power = Math.min(12, 2 / least);
                if (least < 1) {
                    each = Math.max(each, Math.ceil(5 * power));
                }
                for (i = 0; i < sections; i++) {
                    for (var k = i ? 1 : 0; k <= each; k++) {
                        var w = k / each;
                        ends.push((i + (least === 1 ? (1 - Math.cos(Math.PI * w)) / 2 : (i % 2) ? 1 - Math.pow(1 - w, power) : Math.pow(w, power))) * Math.PI / m);
                    }
                }
            }
            note = 'm = ' + m + ', n1 = ' + values[1] + ', n2 = ' + values[2] + ', n3 = ' + values[3];
        } else if (kind === 'Spiral') {
            var total = p.turns * 2 * Math.PI, sign = (p.direction === 'Clockwise') ? 1 : -1, golden = Math.log((1 + Math.sqrt(5)) / 2) / (Math.PI / 2);
            var start = Math.max(p.inner / 100, p.spiral === 'Growing' ? 0.001 : 0), growth = (p.spiral === 'Golden') ? golden : -Math.log(start) / total;
            f = function (t) {
                return polar((p.spiral === 'Even') ? start + (1 - start) * t / total : Math.exp(growth * (t - total)), sign * t);
            };
            isClosed = false;
            evenly(0, total, Math.max(4, 12 * p.turns));
            note = macsvg.formatNumber(Number(p.turns)) + ' turns';
        } else if (kind === 'Heart') {
            f = function (t) {
                return [16 * Math.pow(Math.sin(t), 3), -(13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t))];
            };
            isMiddled = true;
            evenly(0, 2 * Math.PI, 48);
            note = 'x = 16 sin\u00b3 t, y = 13 cos t \u2212 5 cos 2t \u2212 2 cos 3t \u2212 cos 4t';
        } else {
            f = function (t) {
                return polar(Math.exp(Math.sin(t)) - 2 * Math.cos(4 * t) + Math.pow(Math.sin((2 * t - Math.PI) / 24), 5), t - Math.PI / 2);
            };
            isMiddled = true;
            evenly(0, 24 * Math.PI, 12 * 72);
            note = 'r = e^sin t \u2212 2 cos 4t + sin\u2075((2t \u2212 \u03c0) / 24)';
        }

        // one cubic Bezier curve from each end to the next: [control 1, control 2, end]
        var first = f(ends[0]), curves = [], bounds = [first[0], first[1], first[0], first[1]], farthest = Math.hypot(first[0], first[1]);
        for (i = 1; i < ends.length; i++) {
            var t0 = ends[i - 1], t1 = ends[i], step = t1 - t0, p0 = f(t0), p3 = f(t1), c1, c2;
            if (isSharp) {          // through two points between, which needs no slope
                var q1 = f(t0 + step / 3), q2 = f(t0 + step * 2 / 3);
                c1 = [0, 1].map(function (j) { return (-5 * p0[j] + 18 * q1[j] - 9 * q2[j] + 2 * p3[j]) / 6; });
                c2 = [0, 1].map(function (j) { return (2 * p0[j] - 9 * q1[j] + 18 * q2[j] - 5 * p3[j]) / 6; });
            } else {                // with the slope of the curve at both ends
                var h = step * 1e-4, before0 = f(t0 - h), after0 = f(t0 + h), before3 = f(t1 - h), after3 = f(t1 + h);
                c1 = [0, 1].map(function (j) { return p0[j] + (after0[j] - before0[j]) / (2 * h) * step / 3; });
                c2 = [0, 1].map(function (j) { return p3[j] - (after3[j] - before3[j]) / (2 * h) * step / 3; });
            }
            curves.push([c1, c2, p3]);
            [p3, f(t0 + step / 2)].forEach(function (q) {
                bounds = [Math.min(bounds[0], q[0]), Math.min(bounds[1], q[1]), Math.max(bounds[2], q[0]), Math.max(bounds[3], q[1])];
                farthest = Math.max(farthest, Math.hypot(q[0], q[1]));
            });
        }
        if (!isFinite(farthest) || !(farthest > 0)) {
            return {message: 'These values give no shape that can be drawn. Try a larger n1.'};
        }

        // ---- the copies

        var page = macsvg.pageBox(), side = Math.min(page[2], page[3]);
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5;
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        var cx = page[0] + page[2] * p.centerX / 100, cy = page[1] + page[3] * p.centerY / 100;
        var middle = isMiddled ? [(bounds[0] + bounds[2]) / 2, (bounds[1] + bounds[3]) / 2] : [0, 0];
        // Lissajous curves fill a square, and the others a circle
        var unit = (kind === 'Lissajous') ? 1 : isMiddled ? Math.max(bounds[2] - bounds[0], bounds[3] - bounds[1]) / 2 : farthest;
        var red = parts(color), last = parts(lastColor);
        function parts(text) {      // the red, green and blue of any color
            if (text === 'none') {
                return null;
            }
            var probe = document.createElementNS('http://www.w3.org/2000/svg', 'g');
            probe.setAttribute('style', 'color:' + text);
            context.svg.appendChild(probe);
            var match = /rgba?\(([\d.]+), ([\d.]+), ([\d.]+)\)/.exec(window.getComputedStyle(probe).color);
            context.svg.removeChild(probe);
            return match ? match.slice(1).map(Number) : null;
        }
        function colorOf(copy) {
            if (copy === 0 || !red || !last) {
                return (copy === 0) ? color : lastColor;
            }
            return (copy === p.copies - 1) ? lastColor : '#' + red.map(function (value, j) {
                var mixed = Math.round(value + (last[j] - value) * copy / (p.copies - 1));
                return (mixed < 16 ? '0' : '') + mixed.toString(16);
            }).join('');
        }
        var paths = [];
        for (var copy = 0; copy < p.copies; copy++) {
            var share = (p.copies > 1) ? copy / (p.copies - 1) : 0;
            var scale = side * p.size / 200 / unit * (1 + (p.lastSize / 100 - 1) * share);
            var angle = (Number(p.turn) + p.twist * share) * Math.PI / 180, cos = Math.cos(angle), sin = Math.sin(angle);
            var at = function (q) {
                var x = (q[0] - middle[0]) * scale, y = (q[1] - middle[1]) * scale * p.squeeze / 100;
                return n(cx + x * cos - y * sin) + ',' + n(cy + x * sin + y * cos);
            };
            var d = 'M' + at(first) + curves.map(function (curve) { return ' C' + curve.map(at).join(' '); }).join('') + (isClosed ? ' Z' : '');
            paths.push(' d="' + d + '" stroke="' + macsvg.escapeAttribute(colorOf(copy)) + '"');
        }
        var style = ' fill="' + macsvg.escapeAttribute(fill) + '"' + (fill === 'none' || kind === 'Superformula' ? '' : ' fill-rule="evenodd"') + ' stroke-width="' +
            n(side * p.lineWidth / 100) + '" stroke-linejoin="round"' + (isClosed ? '' : ' stroke-linecap="round"');
        var id = macsvg.freeId(kind.toLowerCase());
        return {
            add: [{parent: 'root', svg: (p.copies === 1) ? '<path id="' + id + '"' + paths[0] + style + '/>' :
                '<g id="' + id + '"' + style + '>' + paths.map(function (path) { return '<path' + path + '/>'; }).join('') + '</g>'}],
            message: 'Added ' + id + (p.copies > 1 ? ', a group of ' + p.copies + ' paths' : '') + ' with ' +
                p.copies * (curves.length + (isClosed ? 2 : 1)) + ' path commands: ' + note + '.'
        };
    }
});
