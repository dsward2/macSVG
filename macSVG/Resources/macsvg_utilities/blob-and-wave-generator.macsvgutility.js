// Blob and Wave Generator: organic blobs, waves along an edge of the page, and clouds.

macsvgUtility({
    name: 'Blob and Wave Generator',
    description: 'Adds a blob, a wave along one edge of the page, or a cloud, for backgrounds and dividers. Sizes and places are in ' +
        'percent of the page. Each seed gives another shape, and the same seed always gives the same one. The ends of a wave meet, ' +
        'so that it can be repeated side by side.',
    usesSelection: false,
    preview: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Blob', options: ['Blob', 'Wave', 'Cloud']},

        {name: 'waveShape', label: 'Shape', type: 'choice', default: 'Regular', options: ['Regular', 'Irregular', 'Zigzag'],
            showIf: {kind: 'Wave'}},
        {name: 'edge', label: 'Edge of the page', type: 'choice', default: 'Bottom', options: ['Bottom', 'Top', 'Left', 'Right'],
            showIf: {kind: 'Wave'}},
        {name: 'waveCount', label: 'Waves', type: 'number', default: 2, min: 1, max: 100, slider: [1, 20, 1], showIf: {kind: 'Wave'}},
        {name: 'waveHeight', label: 'Wave height (percent)', type: 'number', default: 12, min: 0, slider: [0, 50, 1],
            showIf: {kind: 'Wave'}},
        {name: 'depth', label: 'Depth (percent)', type: 'number', default: 40, min: 0, max: 100, slider: [0, 100, 1],
            showIf: {kind: 'Wave'}},

        {name: 'width', label: 'Width (percent)', type: 'number', default: 60, min: 1, slider: [5, 150, 1],
            showIf: {kind: ['Blob', 'Cloud']}},
        {name: 'height', label: 'Height (percent)', type: 'number', default: 50, min: 1, slider: [5, 150, 1],
            showIf: {kind: 'Blob'}},
        {name: 'cloudHeight', label: 'Height (percent)', type: 'number', default: 30, min: 1, slider: [5, 150, 1],
            showIf: {kind: 'Cloud'}},
        {name: 'centerX', label: 'Center x (percent)', type: 'number', default: 50, slider: [0, 100, 1],
            showIf: {kind: ['Blob', 'Cloud']}},
        {name: 'centerY', label: 'Center y (percent)', type: 'number', default: 50, slider: [0, 100, 1],
            showIf: {kind: ['Blob', 'Cloud']}},
        {name: 'points', label: 'Points', type: 'number', default: 7, min: 3, max: 100, slider: [3, 20, 1], showIf: {kind: 'Blob'}},
        {name: 'bumps', label: 'Bumps', type: 'number', default: 6, min: 3, max: 100, slider: [3, 20, 1], showIf: {kind: 'Cloud'}},
        {name: 'irregularity', label: 'Irregularity (percent)', type: 'number', default: 50, min: 0, max: 100, slider: [0, 100, 1],
            showIf: {kind: ['Blob', 'Cloud']}},
        {name: 'flat', label: 'Flat bottom', type: 'boolean', default: true, showIf: {kind: 'Cloud'}},
        {name: 'seed', label: 'Seed', type: 'number', default: 1, slider: [1, 100, 1]},

        {name: 'layers', label: 'Layers', type: 'number', default: 3, min: 1, max: 20, slider: [1, 10, 1],
            showIf: {kind: ['Blob', 'Wave']}},
        {name: 'color', label: 'Color', type: 'string', default: '#4e79a7'},
        {name: 'backColor', label: 'Color of the back layer', type: 'string', default: '#c6dbef', showIf: {kind: ['Blob', 'Wave']}},
        {name: 'opacity', label: 'Opacity (percent)', type: 'number', default: 100, min: 0, max: 100, slider: [0, 100, 5]},
        {name: 'outline', label: 'Outline', type: 'boolean', default: false},
        {name: 'lineColor', label: 'Outline color', type: 'string', default: '#1f3b57', showIf: {outline: true}},
        {name: 'lineWidth', label: 'Outline width', type: 'number', default: 2, min: 0, slider: [0, 20, 0.5], showIf: {outline: true}},
        {name: 'behind', label: 'Place behind the drawing', type: 'boolean', default: false}
    ],

    examples: [
        {title: 'Blob'},
        {title: 'Blob, more irregular', parameters: {irregularity: 90, points: 10, seed: 4, color: '#e4572e', backColor: '#fde68a'}},
        {title: 'Wave', parameters: {kind: 'Wave'}},
        {title: 'Zigzag at the top', parameters: {kind: 'Wave', waveShape: 'Zigzag', edge: 'Top', waveCount: 5}},
        {title: 'Cloud', parameters: {kind: 'Cloud'}},
        {title: 'One outline', parameters: {layers: 1, outline: true, color: '#dbeafe'}}
    ],

    run: function (context) {
        var p = context.parameters, svg = context.svg, kind = p.kind;
        var isWave = (kind === 'Wave'), isCloud = (kind === 'Cloud');

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var limits = (isWave ? [['waveCount', 'Waves', 1, 100, true], ['waveHeight', 'Wave height', 0, 1000],
            ['depth', 'Depth', 0, 100]] : [['width', 'Width', 1, 10000], [isCloud ? 'cloudHeight' : 'height', 'Height', 1, 10000],
            isCloud ? ['bumps', 'Bumps', 3, 100, true] : ['points', 'Points', 3, 100, true], ['irregularity', 'Irregularity', 0, 100]])
            .concat(isCloud ? [] : [['layers', 'Layers', 1, 20, true]], [['opacity', 'Opacity', 0, 100]],
                p.outline ? [['lineWidth', 'Outline width', 0, 100000]] : []);
        var wrong = limits.filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var color = String(p.color).trim(), backColor = String(p.backColor).trim() || color, lineColor = String(p.lineColor).trim();
        var wrongColor = [color].concat(isCloud ? [] : [backColor], p.outline ? [lineColor] : []).filter(function (text) {
            return !macsvg.isColor(text);
        })[0];
        if (wrongColor !== undefined) {
            return {message: '"' + wrongColor + '" is not a color.'};
        }

        // ---- the page

        var page = macsvg.pageBox();
        var smallerSide = Math.min(page[2], page[3]);
        var digits = (smallerSide >= 200) ? 2 : (smallerSide >= 20) ? 3 : 5;       // a small page needs more of them
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function pair(point) {
            return n(point[0]) + ',' + n(point[1]);
        }

        var state = (Math.floor(Number(p.seed) || 0) * 2654435761 + 12345) >>> 0;
        function random() {     // small repeatable generator (mulberry32)
            state = (state + 0x6D2B79F5) >>> 0;
            var t = state;
            t = Math.imul(t ^ (t >>> 15), t | 1);
            t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
            return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
        }

        // moves and scales segments, such as ['C', [x, y], [x, y], [x, y]], so that what they draw fills the box exactly
        function fitted(segments, x, y, width, height) {
            var probe = document.createElementNS('http://www.w3.org/2000/svg', 'path');
            probe.setAttribute('d', segments.map(text).join(' '));
            svg.appendChild(probe);
            var box = probe.getBBox(), scaleX = width / box.width, scaleY = height / box.height;
            svg.removeChild(probe);
            return segments.map(function (segment) {
                return segment.map(function (part, index) {
                    if (index === 0) {
                        return part;
                    }
                    return (segment[0] === 'A' && index === 1) ? [part[0] * scaleX, part[1] * scaleY] :
                        [x + (part[0] - box.x) * scaleX, y + (part[1] - box.y) * scaleY];
                });
            });

            function text(segment) {
                return segment[0] + segment.slice(1).map(function (part, index) {
                    return part.join(',') + (segment[0] === 'A' && index === 0 ? ' 0 0 1' : '');
                }).join(' ');
            }
        }
        function dataOf(segments) {
            return segments.map(function (segment) {
                return segment[0] + segment.slice(1).map(function (part, index) {
                    return pair(part) + (segment[0] === 'A' && index === 0 ? ' 0 0 1' : '');
                }).join(' ');
            }).join(' ') + ' Z';
        }

        // ---- shapes, each as path data

        // A smooth closed curve. At each point it runs parallel to the line between the points beside it. The length of the
        // handles is such that points on a circle give a circle.
        function blob(size) {
            var count = p.points, irregularity = p.irregularity / 100, points = [], turn = random() * 2 * Math.PI;
            for (var i = 0; i < count; i++) {
                var angle = turn + (i + irregularity * 0.5 * (random() - 0.5)) * 2 * Math.PI / count;
                var radius = 1 - irregularity * 0.65 * random();
                points.push([radius * Math.cos(angle), radius * Math.sin(angle)]);
            }
            var handle = 2 / 3 * Math.tan(Math.PI / (2 * count)) / Math.sin(Math.PI / count);
            var tangents = points.map(function (point, i) {
                var before = points[(i + count - 1) % count], after = points[(i + 1) % count];
                var dx = after[0] - before[0], dy = after[1] - before[1], length = Math.hypot(dx, dy) || 1;
                return [dx / length, dy / length];
            });
            var segments = [['M', points[0]]];
            for (i = 0; i < count; i++) {
                var next = (i + 1) % count, a = points[i], b = points[next];
                var reach = Math.hypot(b[0] - a[0], b[1] - a[1]) * handle;
                segments.push(['C', [a[0] + tangents[i][0] * reach, a[1] + tangents[i][1] * reach],
                    [b[0] - tangents[next][0] * reach, b[1] - tangents[next][1] * reach], b]);
            }
            return dataOf(boxed(segments, size));
        }

        // Arcs between points on an ellipse, or on its upper half if the bottom is flat. The ellipse has the proportions of
        // the cloud, and the distances are measured along it, so that the bumps are round.
        function cloud() {
            var irregularity = p.irregularity / 100, steps = [], sum = 0;
            for (var i = 0; i < p.bumps; i++) {
                steps.push(1 + irregularity * 1.4 * (random() - 0.5));
                sum += steps[i];
            }
            var tall = p.cloudHeight / p.width * (p.flat ? 2 : 1);
            var turn = p.flat ? Math.PI : random() * 2 * Math.PI, whole = p.flat ? Math.PI : 2 * Math.PI;
            function pointAt(angle) {
                return [Math.cos(turn + angle), tall * Math.sin(turn + angle)];
            }
            function distance(a, b) {
                return Math.hypot(b[0] - a[0], b[1] - a[1]);
            }
            var lengths = [0];      // along the ellipse up to each of 720 places
            for (i = 1; i <= 720; i++) {
                lengths.push(lengths[i - 1] + distance(pointAt((i - 1) / 720 * whole), pointAt(i / 720 * whole)));
            }
            var at = 0, place = 0, points = [pointAt(0)];
            steps.forEach(function (step) {
                at += step / sum * lengths[720];
                while (place < 719 && lengths[place + 1] < at) {
                    place++;
                }
                var part = (at - lengths[place]) / (lengths[place + 1] - lengths[place]);
                points.push(pointAt((place + Math.min(1, part)) / 720 * whole));
            });
            if (p.flat) {       // the first and last bump are half circles that end on the bottom
                points[0] = [points[1][0], 0];
                points[p.bumps] = [points[p.bumps - 1][0], 0];
            }
            var segments = [['M', points[0]]];
            for (i = 1; i < points.length; i++) {
                // the others are a little flatter than half a circle
                var radius = distance(points[i - 1], points[i]) * ((p.flat && (i === 1 || i === p.bumps)) ? 0.5 : 0.54);
                segments.push(['A', [radius, radius], points[i]]);
            }
            return dataOf(boxed(segments, 1));
        }

        function boxed(segments, size) {
            var width = smallerSide * p.width / 100 * size, height = smallerSide * (isCloud ? p.cloudHeight : p.height) / 100 * size;
            return fitted(segments, page[0] + page[2] * (Number(p.centerX) || 0) / 100 - width / 2,
                page[1] + page[3] * (Number(p.centerY) || 0) / 100 - height / 2, width, height);
        }

        // A wave along the edge. u is the distance along the edge, and v the distance from it.
        function wave(depth) {
            var sideways = (p.edge === 'Left' || p.edge === 'Right');
            var length = sideways ? page[3] : page[2], across = sideways ? page[2] : page[3];
            var count = 2 * p.waveCount, half = length / count, middle = across * depth / 100, size = across * p.waveHeight / 200;
            var isZigzag = (p.waveShape === 'Zigzag'), isIrregular = (p.waveShape === 'Irregular');

            function place(u, v) {
                return pair((p.edge === 'Top') ? [page[0] + u, page[1] + v] : (p.edge === 'Left') ? [page[0] + v, page[1] + u] :
                    (p.edge === 'Right') ? [page[0] + page[2] - v, page[1] + u] : [page[0] + u, page[1] + page[3] - v]);
            }

            // the tops and bottoms by turns, over the whole length; the next ones are the same again
            var turns = [];
            for (var i = 0; i < count; i++) {
                turns.push([(i + (isIrregular ? 0.5 * (random() - 0.5) : 0)) * half,
                    (i % 2 === 0 ? 1 : -1) * size * (isIrregular ? 0.25 + 0.75 * random() : 1)]);
            }
            var start = random() * length;      // where in the wave the page begins
            function turnAt(index) {
                var round = Math.floor(index / count), turn = turns[index - round * count];
                return [turn[0] + round * length - start, turn[1]];
            }

            // curves from before the page to after it, cut off at its ends
            var curves = [], bend = isZigzag ? 1 / 3 : 0.3642;
            for (i = -2; i < 2 * count + 2; i++) {
                var a = turnAt(i), b = turnAt(i + 1), reach = (b[0] - a[0]) * bend;
                var curve = [a, [a[0] + reach, isZigzag ? a[1] + (b[1] - a[1]) / 3 : a[1]],
                    [b[0] - reach, isZigzag ? b[1] - (b[1] - a[1]) / 3 : b[1]], b];
                if (b[0] > length * 1e-9 && a[0] < length * (1 - 1e-9)) {
                    curve = (a[0] < 0) ? split(curve, 0)[1] : curve;
                    curves.push((b[0] > length) ? split(curve, length)[0] : curve);
                }
            }

            var data = 'M' + place(0, 0);
            if (middle + curves[0][0][1] !== 0) {
                data += ' L' + place(0, middle + curves[0][0][1]);
            }
            curves.forEach(function (curve) {
                data += isZigzag ? ' L' + place(curve[3][0], middle + curve[3][1]) : ' C' + curve.slice(1).map(function (point) {
                    return place(point[0], middle + point[1]);
                }).join(' ');
            });
            return data + ' L' + place(length, 0) + ' Z';
        }

        // the two parts of a curve that always goes to the right, on both sides of u
        function split(curve, u) {
            var low = 0, high = 1, parts;
            for (var i = 0; i < 50; i++) {
                var t = (low + high) / 2;
                parts = splitAt(curve, t);
                if (parts[0][3][0] < u) {
                    low = t;
                } else {
                    high = t;
                }
            }
            parts[0][3][0] = parts[1][0][0] = u;
            return parts;
        }
        function splitAt(c, t) {
            function between(a, b) {
                return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
            }
            var ab = between(c[0], c[1]), bc = between(c[1], c[2]), cd = between(c[2], c[3]);
            var abc = between(ab, bc), bcd = between(bc, cd), middle = between(abc, bcd);
            return [[c[0], ab, abc, middle], [middle.slice(), bcd, cd, c[3]]];
        }

        // ---- colors

        function parts(text) {      // red, green and blue, or null, as for none or a gradient
            var probe = document.createElementNS('http://www.w3.org/2000/svg', 'path');
            probe.setAttribute('fill', 'black');
            probe.style.setProperty('fill', text);
            svg.appendChild(probe);
            var match = /^rgb\((\d+), (\d+), (\d+)\)$/.exec(window.getComputedStyle(probe).fill);
            svg.removeChild(probe);
            return match ? match.slice(1).map(Number) : null;
        }
        var layers = isCloud ? 1 : p.layers, front = parts(color), back = parts(backColor);
        function colorOf(layer) {       // 0 is the front layer
            if (layer === 0) {
                return color;
            }
            if (layer === layers - 1 || !front || !back) {
                return backColor;
            }
            return '#' + front.map(function (value, i) {
                var mixed = Math.round(value + (back[i] - value) * layer / (layers - 1));
                return (mixed < 16 ? '0' : '') + mixed.toString(16);
            }).join('');
        }

        // ---- the elements, from the back layer to the front

        var common = (p.opacity < 100 ? ' opacity="' + n(p.opacity / 100) + '"' : '') +
            (p.outline ? ' stroke="' + macsvg.escapeAttribute(lineColor) + '" stroke-width="' + macsvg.formatNumber(Number(p.lineWidth)) +
                '" stroke-linejoin="round"' : '');
        var shapes = [], commands = 0;
        for (var layer = layers - 1; layer >= 0; layer--) {
            var d = isWave ? wave(p.depth * (layer + 1) / layers) : isCloud ? cloud() : blob((layer + 1) / layers);
            commands += d.replace(/[^A-Z]/g, '').length;
            shapes.push(' d="' + d + '" fill="' + macsvg.escapeAttribute(colorOf(layer)) + '"' + common + '/>');
        }
        var id = macsvg.freeId(kind.toLowerCase());
        var element = (layers === 1) ? '<path id="' + id + '"' + shapes[0] :
            '<g id="' + id + '">' + shapes.map(function (shape) { return '<path' + shape; }).join('') + '</g>';

        var firstDrawn = p.behind ? macsvg.topLevelTargets([])[0] : null;
        return {
            add: [{parent: 'root', svg: element, before: firstDrawn ? macsvg.targetOf(firstDrawn) : undefined}],
            message: 'Added ' + id + (layers > 1 ? ', a group of ' + layers + ' paths' : '') + ' with ' + commands + ' path commands.'
        };
    }
});
