// Badges and Banners: starbursts, seals, shields, rosettes, ribbons and speech bubbles, and a template for Open Badges.

macsvgUtility({
    name: 'Badges and Banners',
    description: 'Adds a starburst, seal, shield, rosette, ribbon or speech bubble with text that is made to fit, or the picture of a ' +
        'digital badge (Open Badges) with text around a ring, a star to replace with your own icon, and a ribbon. Sizes and places are in ' +
        'percent of the page. Put | between the lines of a text.',
    usesSelection: false,
    preview: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Starburst',
            options: ['Starburst', 'Seal', 'Shield', 'Rosette', 'Ribbon', 'Speech bubble', 'Open Badge']},
        {name: 'text', label: 'Text', type: 'string', default: 'NEW'},
        {name: 'topText', label: 'Text at the top of the ring', type: 'string', default: 'YOUR ORGANIZATION', showIf: {kind: 'Open Badge'}},
        {name: 'bottomText', label: 'Text at the bottom of the ring', type: 'string', default: '2027', showIf: {kind: 'Open Badge'}},
        {name: 'outline', label: 'Edge', type: 'choice', default: 'Seal', options: ['Circle', 'Seal', 'Starburst', 'Hexagon'],
            showIf: {kind: 'Open Badge'}},
        {name: 'bubble', label: 'Shape', type: 'choice', default: 'Rounded', options: ['Rounded', 'Oval', 'Thought'],
            showIf: {kind: 'Speech bubble'}},
        {name: 'tail', label: 'Tail', type: 'choice', default: 'Bottom left',
            options: ['Bottom left', 'Bottom center', 'Bottom right', 'Top left', 'Top center', 'Top right'],
            showIf: {kind: 'Speech bubble'}},
        {name: 'size', label: 'Size (percent)', type: 'number', default: 60, min: 1, slider: [5, 100, 1],
            showIf: {kind: ['Starburst', 'Seal', 'Shield', 'Rosette']}},
        {name: 'width', label: 'Width (percent)', type: 'number', default: 80, min: 1, slider: [5, 150, 1],
            showIf: {kind: ['Ribbon', 'Speech bubble']}},
        {name: 'height', label: 'Height (percent)', type: 'number', default: 20, min: 1, slider: [2, 100, 1],
            showIf: {kind: ['Ribbon', 'Speech bubble']}},
        {name: 'centerX', label: 'Center x (percent)', type: 'number', default: 50, slider: [0, 100, 1],
            showIf: {kind: ['Starburst', 'Seal', 'Shield', 'Rosette', 'Ribbon', 'Speech bubble']}},
        {name: 'centerY', label: 'Center y (percent)', type: 'number', default: 50, slider: [0, 100, 1],
            showIf: {kind: ['Starburst', 'Seal', 'Shield', 'Rosette', 'Ribbon', 'Speech bubble']}},
        {name: 'points', label: 'Points or bumps', type: 'number', default: 24, min: 4, max: 200, slider: [5, 60, 1],
            showIf: {kind: ['Starburst', 'Seal', 'Rosette', 'Open Badge']}},
        {name: 'depth', label: 'Depth of the points (percent)', type: 'number', default: 15, min: 1, max: 90, slider: [1, 80, 1],
            showIf: {kind: 'Starburst'}},
        {name: 'curve', label: 'Bend (percent)', type: 'number', default: 0, min: -100, max: 100, slider: [-100, 100, 5],
            showIf: {kind: 'Ribbon'}},
        {name: 'color', label: 'Color', type: 'string', default: '#1f5fa8'},
        {name: 'accent', label: 'Second color', type: 'string', default: '#f2b233',
            showIf: {kind: ['Starburst', 'Seal', 'Shield', 'Rosette', 'Speech bubble', 'Open Badge']}},
        {name: 'squarePage', label: 'Make an empty page 600 x 600', type: 'boolean', default: true, showIf: {kind: 'Open Badge'}}
    ],

    examples: [
        {title: 'Starburst', parameters: {size: 90}},
        {title: 'Seal', parameters: {kind: 'Seal', text: 'OFFICIAL|SEAL', size: 90}},
        {title: 'Shield', parameters: {kind: 'Shield', text: 'SECURE', size: 90}},
        {title: 'Rosette', parameters: {kind: 'Rosette', text: '1st', size: 90}},
        {title: 'Ribbon with a bend', parameters: {kind: 'Ribbon', text: 'Grand Opening', curve: 60}},
        {title: 'Speech bubble', parameters: {kind: 'Speech bubble', text: 'Hello & welcome', height: 40}},
        {title: 'Thought', parameters: {kind: 'Speech bubble', bubble: 'Thought', text: 'Hmm...', tail: 'Top right', width: 60, height: 50}},
        {title: 'Open Badge', parameters: {kind: 'Open Badge', outline: 'Hexagon', text: 'SVG Artist'}, size: [150, 150]}
    ],

    run: function (context) {
        var p = context.parameters, svg = context.svg, kind = p.kind;
        var isBadge = (kind === 'Open Badge'), isWide = (kind === 'Ribbon' || kind === 'Speech bubble');
        var hasPoints = (kind === 'Starburst' || kind === 'Seal' || kind === 'Rosette' || (isBadge && /Seal|Starburst/.test(p.outline)));

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = [].concat(
            isWide ? [['width', 'Width', 1, 10000], ['height', 'Height', 1, 10000]] : isBadge ? [] : [['size', 'Size', 1, 10000]],
            hasPoints ? [['points', 'Points or bumps', 4, 200, true]] : [],
            kind === 'Starburst' ? [['depth', 'Depth of the points', 1, 90]] : [],
            kind === 'Ribbon' ? [['curve', 'Bend', -100, 100]] : []
        ).filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var color = String(p.color).trim(), accent = String(p.accent).trim();
        var wrongColor = [color].concat(kind === 'Ribbon' ? [] : [accent]).filter(function (text) { return !macsvg.isColor(text); })[0];
        if (wrongColor !== undefined) {
            return {message: '"' + wrongColor + '" is not a color.'};
        }

        // ---- the page; everything is drawn around 0,0 and the group is moved to its place

        var page = macsvg.pageBox(), changes = [], note = '';
        if (isBadge) {
            var isEmpty = (macsvg.topLevelTargets([]).length === 0);
            if (p.squarePage && isEmpty) {
                changes.push({target: 'root', set: {width: '600', height: '600', viewBox: '0 0 600 600'}});
                page = [0, 0, 600, 600];
                note = ' The page is now 600 x 600.';
            } else if (Math.abs(page[2] - page[3]) > 0.001 * page[2]) {
                note = ' Badge services want a square picture, and this page is not square.';
            }
        }
        var side = Math.min(page[2], page[3]);
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5;
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function at(x, y) {
            return n(x) + ',' + n(y);
        }
        function round(angle, radius) {     // clockwise from the top
            return at(radius * Math.sin(angle), -radius * Math.cos(angle));
        }
        function quoted(name, value) {
            return ' ' + name + '="' + macsvg.escapeAttribute(value) + '"';
        }

        // ---- colors

        function parts(text) {      // red, green and blue, or null, as for none
            var probe = document.createElementNS('http://www.w3.org/2000/svg', 'path');
            probe.style.setProperty('fill', text);
            svg.appendChild(probe);
            var match = /^rgb\((\d+), (\d+), (\d+)\)$/.exec(window.getComputedStyle(probe).fill);
            svg.removeChild(probe);
            return match ? match.slice(1).map(Number) : null;
        }
        function darker(text, amount) {
            var rgb = parts(text);
            return rgb ? '#' + rgb.map(function (value) {
                var mixed = Math.round(value * (1 - amount));
                return (mixed < 16 ? '0' : '') + mixed.toString(16);
            }).join('') : text;
        }
        function readableOn(text) {     // black or white
            var rgb = parts(text);
            return (rgb && 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2] < 150) ? '#ffffff' : '#1b1b1b';
        }

        // ---- text, as large as its place allows

        var FONT = ' font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-weight="bold" text-anchor="middle"';
        function widthOf(line) {        // at a font size of 1
            var probe = new DOMParser().parseFromString('<svg xmlns="http://www.w3.org/2000/svg"><text font-size="100"' + FONT + '>' +
                macsvg.escapeAttribute(line) + '</text></svg>', 'image/svg+xml').documentElement.firstChild;
            probe = svg.appendChild(document.importNode(probe, true));
            var width = probe.getComputedTextLength() / 100;
            svg.removeChild(probe);
            return width;
        }
        function lines(text) {
            return String(text === undefined ? '' : text).split('|').map(function (line) { return line.trim(); });
        }
        function fittedText(text, width, height, fill, y) {
            var all = lines(text);
            if (all.join('') === '') {
                return '';
            }
            var size = Math.min(width / Math.max.apply(null, all.map(widthOf)), height / (1.1 * all.length));
            var start = (y || 0) + 0.36 * size - 0.55 * size * (all.length - 1);
            return '<text font-size="' + n(size) + '"' + FONT + quoted('fill', fill) +
                (all.length === 1 ? ' y="' + n(start) + '">' + macsvg.escapeAttribute(all[0]) : '>' + all.map(function (line, i) {
                    return '<tspan x="0" y="' + n(start + 1.1 * size * i) + '">' + macsvg.escapeAttribute(line) + '</tspan>';
                }).join('')) + '</text>';
        }
        var used = {}, paths = [];
        function textOnPath(text, d, size, fill) {
            var pathId = macsvg.freeId('textPath', used);
            used[pathId] = true;
            paths.push('<path id="' + pathId + '" d="' + d + '"/>');
            return '<text font-size="' + n(size) + '"' + FONT + quoted('fill', fill) + '><textPath href="#' + pathId + '" startOffset="50%">' +
                macsvg.escapeAttribute(text) + '</textPath></text>';
        }

        // ---- shapes

        // the edge of a badge; every shape just reaches the radius
        function edge(shape, radius, depth, attributes) {
            var count = p.points, d = [], i;
            if (shape === 'Circle') {
                return '<circle r="' + n(radius) + '"' + attributes + '/>';
            }
            if (shape === 'Hexagon') {
                for (i = 0; i < 6; i++) {
                    d.push(round(i * Math.PI / 3, radius));
                }
            } else if (shape === 'Starburst') {
                for (i = 0; i < 2 * count; i++) {
                    d.push(round(i * Math.PI / count, radius * (i % 2 ? 1 - depth : 1)));
                }
            } else if (shape === 'Seal') {
                var inner = innerRadius(shape, radius, depth), bump = n(inner * Math.sin(Math.PI / count));
                for (i = 0; i < count; i++) {
                    d.push('A' + bump + ',' + bump + ' 0 0 1 ' + round((2 * i + 1) * Math.PI / count, inner));
                }
                return '<path d="M' + round(-Math.PI / count, inner) + ' ' + d.join(' ') + ' Z"' + attributes + '/>';
            } else {
                d = [[0, -1], [0.3, -0.8], [0.6, -0.76], [0.85, -0.76], [0.85, 0], [0.85, 0.55], [0.4, 0.85], [0, 1],
                    [-0.4, 0.85], [-0.85, 0.55], [-0.85, 0], [-0.85, -0.76], [-0.6, -0.76], [-0.3, -0.8], [0, -1]].map(function (point) {
                    return at(point[0] * radius, point[1] * radius);
                });
                return '<path d="M' + d[0] + ' C' + d.slice(1, 4).join(' ') + ' L' + d[4] + ' C' + d.slice(5, 11).join(' ') + ' L' + d[11] +
                    ' C' + d.slice(12).join(' ') + ' Z"' + attributes + '/>';
            }
            return '<polygon points="' + d.join(' ') + '"' + attributes + '/>';
        }
        // of the circle that fits inside
        function innerRadius(shape, radius, depth) {
            var step = Math.PI / p.points;
            return radius * (shape === 'Hexagon' ? Math.cos(Math.PI / 6) : shape === 'Starburst' ? 1 - depth :
                shape === 'Seal' ? 1 / (Math.cos(step) + Math.sin(step)) : 1);
        }

        // a band with folded ends; bend is how far its middle is above its ends
        function ribbon(width, height, bend, fill, text, y) {
            var band = 0.36 * width, fold = 0.28 * width, drop = 0.25 * height, half = height / 2, end = width / 2;
            var dark = darker(fill, 0.25), darkest = darker(fill, 0.5), out = '<g' + (y ? ' transform="translate(0,' + n(y) + ')"' : '') + '>';
            var atFold = -bend * (1 - fold * fold / band / band);
            [-1, 1].forEach(function (s) {
                out += '<polygon points="' + [at(s * fold, drop - half), at(s * end, drop - half), at(s * (end - 0.35 * height), drop),
                    at(s * end, drop + half), at(s * fold, drop + half)].join(' ') + '"' + quoted('fill', dark) + '/>' +
                    '<polygon points="' + [at(s * band, half), at(s * fold, half + atFold), at(s * fold, half + drop)].join(' ') + '"' +
                    quoted('fill', darkest) + '/>';
            });
            out += '<path d="M' + at(-band, -half) + (bend ? ' Q' + at(0, -half - 2 * bend) + ' ' + at(band, -half) : ' H' + n(band)) +
                ' V' + n(half) + (bend ? ' Q' + at(0, half - 2 * bend) + ' ' + at(-band, half) : ' H' + n(-band)) + ' Z"' +
                quoted('fill', fill) + '/>';
            var line = lines(text).join(' ').trim();
            if (line && bend) {
                var size = Math.min(1.85 * band / widthOf(line), 0.7 * height), low = 0.36 * size;
                out += textOnPath(line, 'M' + at(-band, low) + ' Q' + at(0, low - 2 * bend) + ' ' + at(band, low), size, readableOn(fill));
            } else {
                out += fittedText(line, 1.85 * band, 0.77 * height, readableOn(fill));
            }
            return out + '</g>';
        }

        function star(radius) {
            var d = [];
            for (var i = 0; i < 10; i++) {
                d.push(round(i * Math.PI / 5, radius * (i % 2 ? 0.4 : 1)));
            }
            return d.join(' ');
        }

        // ---- the drawing

        var out = '', id = macsvg.freeId({'Speech bubble': 'bubble', 'Open Badge': 'badge'}[kind] || kind.toLowerCase());
        var width = page[2] * p.width / 100, height = page[3] * p.height / 100;
        if (isBadge) {
            var whole = side * 0.48, room = innerRadius(p.outline, whole, 0.1) * 0.95, middle = room * 0.81;
            var ring = darker(color, 0.35), onRing = readableOn(ring);
            out = '<title>' + macsvg.escapeAttribute([lines(p.text).join(' '), p.topText, p.bottomText].filter(Boolean).join(', ')) + '</title>' +
                edge(p.outline, whole, 0.1, quoted('fill', color)) +
                '<circle r="' + n(room) + '"' + quoted('fill', ring) + quoted('stroke', accent) + ' stroke-width="' + n(room * 0.02) + '"/>' +
                '<circle r="' + n(room * 0.64) + '" fill="#ffffff"' + quoted('stroke', accent) + ' stroke-width="' + n(room * 0.02) + '"/>';
            [[String(p.topText).trim(), 1, 2.9], [String(p.bottomText).trim(), -1, 1.5]].forEach(function (text) {
                if (text[0]) {
                    var size = Math.min(room * 0.2, middle * text[2] / widthOf(text[0])), baseline = middle - text[1] * 0.36 * size;
                    // half a circle, clockwise over the top or the other way around under the bottom
                    out += textOnPath(text[0], 'M' + at(-baseline, 0) + ' A' + at(baseline, baseline) + ' 0 0 ' + (text[1] > 0 ? 1 : 0) + ' ' +
                        at(baseline, 0), size, onRing);
                }
            });
            out += '<polygon id="' + macsvg.freeId('badgeIcon') + '" points="' + star(room * 0.36) + '" transform="translate(0,' + n(-room * 0.16) + ')"' +
                quoted('fill', color) + '/>';
            if (lines(p.text).join('')) {
                out += ribbon(room * 2.04, room * 0.3, 0, accent, p.text, room * 0.36);
            }
        } else if (kind === 'Ribbon') {
            out = ribbon(width, height, height * p.curve / 100, color, p.text);
        } else if (kind === 'Speech bubble') {
            out = bubble(width / 2, height / 2);
        } else {
            var radius = side * p.size / 200, depth = p.depth / 100, shape = (kind === 'Rosette') ? 'Seal' : kind;
            if (kind === 'Rosette') {       // the whole rosette has the size, its tails included
                radius *= 0.72;
                [1, -1].forEach(function (s) {
                    out += '<polygon points="' + [[0.05, 0.3], [0.62, 0.3], [0.62, 1.75], [0.335, 1.5], [0.05, 1.75]].map(function (point) {
                        return at(s * point[0] * radius, point[1] * radius);
                    }).join(' ') + '" transform="rotate(' + (-12 * s) + ')"' + quoted('fill', darker(accent, 0.15)) + '/>';
                });
            }
            out += edge(shape, radius, depth, quoted('fill', color));
            var inside = innerRadius(shape, radius, depth);
            if (shape === 'Shield') {
                out += '<g transform="scale(0.88)">' + edge(shape, radius, 0, ' fill="none"' + quoted('stroke', accent) +
                    ' stroke-width="' + n(radius * 0.035) + '"') + '</g>' + fittedText(p.text, radius * 1.3, radius * 0.9, readableOn(color), -radius * 0.08);
            } else {
                out += '<circle r="' + n(inside * 0.88) + '"' + (kind === 'Rosette' ? quoted('fill', accent) : ' fill="none"' + quoted('stroke', accent) +
                    ' stroke-width="' + n(inside * 0.035) + '"') + '/>' +
                    fittedText(p.text, inside * 1.4, inside * 0.9, readableOn(kind === 'Rosette' ? accent : color));
            }
            if (kind === 'Rosette') {
                out = '<g transform="translate(0,' + n(-radius * 0.38) + ')">' + out + '</g>';
            }
        }

        // drawn with its tail at the bottom left and then turned over; the height is without the tail
        function bubble(a, b) {
            var place = p.tail.split(' '), flipX = (place[1] === 'right') ? -1 : 1, flipY = (place[0] === 'Top') ? -1 : 1;
            var sweep = (flipX * flipY > 0) ? 1 : 0, centered = (place[1] === 'center'), small = Math.min(a, b);
            var paint = quoted('fill', color) + quoted('stroke', accent) + ' stroke-width="' + n(small * 0.05) + '" stroke-linejoin="round"';
            function q(x, y) {
                return at(flipX * x, flipY * y);
            }
            function arc(rx, ry, x, y, large) {
                return ' A' + at(rx, ry) + ' 0 ' + (large ? 1 : 0) + ' ' + sweep + ' ' + q(x, y);
            }
            var d, extra = '', room = [1.7, 1.5];
            if (p.bubble === 'Rounded') {
                var r = small * 0.4, x1 = centered ? small * 0.25 : -a + r + Math.min(small * 0.9, 1.6 * (a - r));
                var x0 = centered ? -small * 0.25 : x1 - Math.min(small * 0.5, (a - r) * 0.8), tip = centered ? 0 : -a + r * 0.5;
                d = 'M' + q(-a + r, -b) + ' L' + q(a - r, -b) + arc(r, r, a, -b + r) + ' L' + q(a, b - r) + arc(r, r, a - r, b) + ' L' + q(x1, b) +
                    ' L' + q(tip, b + small * 0.7) + ' L' + q(x0, b) + ' L' + q(-a + r, b) + arc(r, r, -a, b - r) + ' L' + q(-a, -b + r) + arc(r, r, -a + r, -b) + ' Z';
            } else if (p.bubble === 'Oval') {
                var from = centered ? 1.45 : 1.85, to = centered ? 1.69 : 2.15;       // where the tail leaves the oval
                d = 'M' + q(a * Math.cos(to), b * Math.sin(to)) + arc(a, b, a * Math.cos(from), b * Math.sin(from), true) +
                    ' L' + q(centered ? 0 : -a * 0.7, b + small * 0.5) + ' Z';
                room = [1.35, 1.1];
            } else {
                var count = Math.max(8, Math.min(16, 2 * Math.round(3 + 2.5 * Math.max(a, b) / small))), points = [], total = 0, lengths = [0], i;
                var pa = a * 0.9, pb = b * 0.84;
                function on(angle) { return [pa * Math.cos(angle), pb * Math.sin(angle)]; }
                for (i = 1; i <= 360; i++) {
                    var u = on((i - 1) * Math.PI / 180), v = on(i * Math.PI / 180);
                    lengths.push(total += Math.hypot(v[0] - u[0], v[1] - u[1]));
                }
                for (i = 0; i < 360 && points.length < count; i++) {
                    if (lengths[i] >= points.length * total / count - 1e-9) {
                        points.push(on(i * Math.PI / 180));
                    }
                }
                d = 'M' + q(points[0][0], points[0][1]);
                points.forEach(function (point, i) {
                    var next = points[(i + 1) % points.length], bump = 0.54 * Math.hypot(next[0] - point[0], next[1] - point[1]);
                    d += arc(bump, bump, next[0], next[1]);
                });
                d += ' Z';
                [[0.5, 0.25, 0.16], [0.68, 0.58, 0.1]].forEach(function (dot) {
                    var x = flipX * (centered ? 0 : -a * dot[0]), y = flipY * (b + small * dot[1]);
                    extra += '<circle cx="' + n(x) + '" cy="' + n(y) + '" r="' + n(small * dot[2]) + '"' + paint + '/>';
                });
                room = [1.45, 1.15];
            }
            return '<path d="' + d + '"' + paint + '/>' + extra + fittedText(p.text, a * room[0], b * room[1] * 0.9, readableOn(color));
        }

        var x = isBadge ? page[0] + page[2] / 2 : page[0] + page[2] * (Number(p.centerX) || 0) / 100;
        var y = isBadge ? page[1] + page[3] / 2 : page[1] + page[3] * (Number(p.centerY) || 0) / 100;
        return {
            changes: changes,
            add: [{parent: 'root', svg: '<g id="' + id + '" transform="translate(' + at(x, y) + ')">' +
                (paths.length ? out.replace(/^(<title>.*?<\/title>)?/, '$1<defs>' + paths.join('') + '</defs>') : out) + '</g>'}],
            message: 'Added ' + id + '.' + note
        };
    }
});
