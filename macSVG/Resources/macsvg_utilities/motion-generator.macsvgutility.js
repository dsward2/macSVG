// Motion Generator: particles, lines that draw themselves, waves, and gears that mesh, all as SMIL animation without scripts.

macsvgUtility({
    name: 'Motion Generator',
    description: 'Adds something that moves: bubbles, snow, stars or dust; waves; or a train of gears that mesh. Or lets the selected shapes draw ' +
        'themselves, line by line. The animation repeats without a jump and needs no script, so it also plays as a picture in a web page. ' +
        'Particles and waves can be inside the selected shapes. Sizes are in percent.',
    usesSelection: true,
    selectionLabel: 'Use the selected shapes',
    preview: true,
    previewPlays: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Particles', options: ['Particles', 'Self-drawing lines', 'Waves', 'Gears']},

        {name: 'what', label: 'Particles', type: 'choice', default: 'Rising bubbles', options: ['Rising bubbles', 'Falling snow', 'Twinkling stars', 'Drifting dust'], showIf: {kind: 'Particles'}},
        {name: 'count', label: 'Number', type: 'number', default: 60, min: 1, max: 500, slider: [5, 300, 5], showIf: {kind: 'Particles'}},
        {name: 'size', label: 'Size (percent)', type: 'number', default: 3, min: 0.05, max: 50, slider: [0.2, 15, 0.1], showIf: {kind: 'Particles'}},
        {name: 'sway', label: 'Sway (percent)', type: 'number', default: 4, min: 0, max: 50, slider: [0, 20, 0.5], showIf: {kind: 'Particles', what: ['Rising bubbles', 'Falling snow', 'Drifting dust']}},
        {name: 'seed', label: 'Seed', type: 'number', default: 1, slider: [1, 100, 1], showIf: {kind: 'Particles'}},
        {name: 'paints', label: 'Colors', type: 'string', default: '#60a5fa, #93c5fd, #22d3ee', showIf: {kind: 'Particles'}},

        {name: 'order', label: 'The shapes draw', type: 'choice', default: 'One after another', options: ['One after another', 'All together'], showIf: {kind: 'Self-drawing lines'}},
        {name: 'draw', label: 'Drawing takes (seconds)', type: 'number', default: 4, min: 0.1, max: 600, slider: [0.5, 20, 0.5], showIf: {kind: 'Self-drawing lines'}},
        {name: 'rest', label: 'Then stays (seconds)', type: 'number', default: 2, min: 0, max: 600, slider: [0, 10, 0.5], showIf: {kind: 'Self-drawing lines'}},
        {name: 'fills', label: 'Then the color fills in', type: 'boolean', default: true, showIf: {kind: 'Self-drawing lines'}},
        {name: 'again', label: 'Repeat', type: 'boolean', default: true, showIf: {kind: 'Self-drawing lines'}},

        {name: 'layers', label: 'Layers', type: 'number', default: 3, min: 1, max: 8, slider: [1, 8, 1], showIf: {kind: 'Waves'}},
        {name: 'waves', label: 'Waves side by side', type: 'number', default: 2, min: 1, max: 20, slider: [1, 10, 1], showIf: {kind: 'Waves'}},
        {name: 'level', label: 'Water level (percent)', type: 'number', default: 45, min: 0, max: 100, slider: [5, 95, 1], showIf: {kind: 'Waves'}},
        {name: 'high', label: 'Height of waves (percent)', type: 'number', default: 8, min: 0, max: 50, slider: [0, 30, 1], showIf: {kind: 'Waves'}},
        {name: 'both', label: 'In both directions', type: 'boolean', default: true, showIf: {kind: 'Waves'}},
        {name: 'far', label: 'Color at the back', type: 'string', default: '#7dd3fc', showIf: {kind: 'Waves'}},
        {name: 'near', label: 'Color in front', type: 'string', default: '#0369a1', showIf: {kind: 'Waves'}},

        {name: 'teeth', label: 'Teeth of each gear', type: 'string', default: '24, 12, 16, 36', showIf: {kind: 'Gears'}},
        {name: 'turn', label: 'First gear turns in (seconds)', type: 'number', default: 12, min: 0.5, max: 3600, slider: [1, 60, 1], showIf: {kind: 'Gears'}},
        {name: 'holes', label: 'Holes', type: 'boolean', default: true, showIf: {kind: 'Gears'}},
        {name: 'metals', label: 'Colors', type: 'string', default: '#64748b, #d97706, #0f766e, #b91c1c', showIf: {kind: 'Gears'}},
        {name: 'margin', label: 'Margin (percent)', type: 'number', default: 5, min: 0, max: 45, slider: [0, 30, 1], showIf: {kind: 'Gears'}},

        {name: 'loop', label: 'Repeats after (seconds)', type: 'number', default: 12, min: 0.5, max: 600, slider: [2, 60, 1], showIf: {kind: ['Particles', 'Waves']}}
    ],

    examples: [
        {title: 'Rising bubbles'},
        {title: 'Falling snow', parameters: {what: 'Falling snow', paints: '#94a3b8', count: 100, size: 2}},
        {title: 'Twinkling stars', parameters: {what: 'Twinkling stars', paints: '#f59e0b, #fcd34d', count: 100, size: 2}},
        {title: 'Self-drawing lines', parameters: {kind: 'Self-drawing lines'},
         drawing: '<path id="heart" d="M100 138 C15 78 38 15 72 15 C90 15 100 30 100 42 C100 30 110 15 128 15 C162 15 185 78 100 138Z" fill="#fca5a5" stroke="#b91c1c" stroke-width="3"/>'},
        {title: 'Waves', parameters: {kind: 'Waves'}},
        {title: 'Gears', parameters: {kind: 'Gears'}}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind, TURN = 2 * Math.PI;

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = {
            'Particles': [['count', 'Number', 1, 500, true], ['size', 'Size', 0.05, 50], ['sway', 'Sway', 0, 50], ['seed', 'Seed', -1e9, 1e9], ['loop', 'Repeats after', 0.5, 600]],
            'Self-drawing lines': [['draw', 'Drawing takes', 0.1, 600], ['rest', 'Then stays', 0, 600]],
            'Waves': [['layers', 'Layers', 1, 8, true], ['waves', 'Waves side by side', 1, 20, true], ['level', 'Water level', 0, 100], ['high', 'Height of waves', 0, 50], ['loop', 'Repeats after', 0.5, 600]],
            'Gears': [['turn', 'First gear turns in', 0.5, 3600], ['margin', 'Margin', 0, 45]]
        }[kind].filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var colors = (kind === 'Particles' ? String(p.paints) : kind === 'Gears' ? String(p.metals) : kind === 'Waves' ? p.far + ',' + p.near : '')
            .split(/,(?![^(]*\))/).map(function (color) { return color.trim(); }).filter(Boolean);       // not inside rgb(...)
        var notColor = colors.filter(function (color) { return color === 'none' || !macsvg.isColor(color); })[0];
        if (notColor !== undefined) {
            return {message: '"' + notColor + '" is not a color.'};
        }
        if (kind !== 'Self-drawing lines' && colors.length < (kind === 'Waves' ? 2 : 1)) {
            return {message: kind === 'Waves' ? 'Enter both colors.' : 'Enter at least one color.'};
        }

        // ---- the area: the page, or the box around the selected shapes

        var page = macsvg.pageBox(), changes = [], add = [], used = {}, shapes = [], clip = '';
        if (context.selectedIds.length > 0) {
            shapes = macsvg.elementsInScope(context.selectedIds).filter(function (element) {
                return /^(rect|circle|ellipse|polygon|polyline|line|path|text)$/.test(element.localName) && element.getScreenCTM && !element.closest('defs, clipPath, mask, pattern, marker, symbol');
            });
            var box = shapes.length ? macsvg.contentBounds(context.svg, {onlyIds: shapes.map(macsvg.targetOf)}) : null;
            if (!box || (kind !== 'Self-drawing lines' && (!(box.width > 0) || !(box.height > 0)))) {
                return {message: 'The selection has no shape that can be used.'};
            }
            page = [box.x, box.y, box.width, box.height];
        }
        var x0 = page[0], y0 = page[1], width = page[2], height = page[3], side = Math.min(width, height) || Math.max(width, height);
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5;
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function s(value) {     // seconds, shares and angles
            return String(Number(value.toFixed(4)) || 0);
        }
        function at(x, y) {
            return n(x) + ',' + n(y);
        }
        var state = Math.round(Number(kind === 'Particles' ? p.seed : 1) * 1000) ^ 0x51f15e37;
        function random() {         // from 0 to 1, always the same for the same seed
            state = (state + 0x6d2b79f5) | 0;
            var t = Math.imul(state ^ (state >>> 15), 1 | state);
            t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
            return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
        }

        if (kind === 'Self-drawing lines') {
            return lines();
        }
        var note, name = {'Particles': 'particles', 'Waves': 'waves', 'Gears': 'gears'}[kind], inside = (kind === 'Particles') ? particles() : (kind === 'Waves') ? waves() : gears();
        if (typeof inside !== 'string') {
            return inside;
        }
        if (kind !== 'Gears') {     // nothing outside of the shapes, or of the page
            var clipId = macsvg.freeId(name + 'Clip', used);
            clip = '<defs><clipPath id="' + clipId + '">' + (shapes.length === 0 ? '<rect x="' + n(x0) + '" y="' + n(y0) + '" width="' + n(width) + '" height="' + n(height) + '"/>' : shapes.map(function (shape) {
                var id = shape.getAttribute('id');
                if (!id) {
                    id = macsvg.freeId(shape.localName, used);
                    changes.push({target: macsvg.targetOf(shape), set: {id: id}});
                }
                var m = macsvg.parentToRoot(shape);
                var isPlain = !m || Math.abs(m.a - 1) + Math.abs(m.b) + Math.abs(m.c) + Math.abs(m.d - 1) < 1e-6 && Math.abs(m.e) + Math.abs(m.f) < 1e-6;
                return '<use href="#' + macsvg.escapeAttribute(id) + '"' + (isPlain ? '' : ' transform="matrix(' + [m.a, m.b, m.c, m.d, m.e, m.f].map(function (value) {
                    return String(Number(value.toFixed(6)));
                }).join(' ') + ')"') + '/>';
            }).join('')) + '</clipPath></defs>';
            inside = '<g clip-path="url(#' + clipId + ')">' + inside + '</g>';
        }
        var id = macsvg.freeId(name, used);
        return {
            add: [{parent: 'root', svg: '<g id="' + id + '">' + clip + inside + '</g>'}],
            changes: changes,
            message: 'Added ' + id + ' with ' + note
        };

        function animate(name, values, seconds, begin, more) {
            return '<animate attributeName="' + name + '" values="' + values.join(';') + '" dur="' + s(seconds) + 's"' + (begin ? ' begin="-' + s(begin) + 's"' : '') + ' repeatCount="indefinite"' + (more || '') + '/>';
        }
        function soft(steps) {      // slow at the ends of each step, as in a swing
            var splines = [];
            for (var k = 0; k < steps; k++) {
                splines.push('.37 0 .63 1');
            }
            return ' calcMode="spline" keySplines="' + splines.join(';') + '" keyTimes="' + splines.concat(1).map(function (one, k) { return s(k / steps); }).join(';') + '"';
        }

        // ---- particles; every one repeats a whole number of times in the loop

        function particles() {
            var loop = Number(p.loop), out = '', what = p.what, sway = side * p.sway / 100;
            for (var i = 0; i < p.count; i++) {
                var depth = random(), r = side * p.size / 200 * (0.35 + 0.65 * depth), x = x0 + width * random(), y = y0 + height * random(), strength = 0.35 + 0.55 * random();
                var color = macsvg.escapeAttribute(colors[Math.floor(random() * colors.length)]), moves = '', phase = random();
                if (what === 'Rising bubbles' || what === 'Falling snow') {     // the larger ones are closer, and faster
                    var times = 1 + Math.floor(depth * 2.999), long = loop / times, up = (what === 'Rising bubbles'), from = up ? y0 + height + r : y0 - r, to = up ? y0 - r : y0 + height + r;
                    phase = (y - from) / (to - from);
                    moves = animate('cy', [n(from), n(to)], long, phase * long);
                    if (sway > 0) {
                        var wide = sway * (0.4 + 0.6 * random()), swing = loop / Math.max(1, Math.round(loop / (3 + 3 * random())));
                        moves += animate('cx', [n(x - wide), n(x + wide), n(x - wide)], swing, random() * swing, soft(2));
                    }
                    if (up) {
                        moves += animate('opacity', [0, s(strength), s(strength), 0], long, phase * long, ' keyTimes="0;0.1;0.8;1"');
                    }
                } else if (what === 'Twinkling stars') {
                    var blink = loop / Math.max(1, Math.round(loop / (1.5 + 3.5 * random())));
                    moves = animate('opacity', [s(strength * 0.15), s(Math.min(1, strength * 1.15)), s(strength * 0.15)], blink, phase * blink, soft(2));
                } else {            // around in a loop of its own, and a little brighter and darker
                    var one = loop / (1 + Math.floor(random() * 2)), two = loop / (1 + Math.floor(random() * 3)), reach = Math.max(sway, r) * (0.5 + random());
                    moves = (sway > 0 ? animate('cx', [n(x - reach), n(x + reach), n(x - reach)], one, phase * one, soft(2)) + animate('cy', [n(y - reach), n(y + reach), n(y - reach)], two, random() * two, soft(2)) : '') +
                        animate('opacity', [s(strength * 0.4), s(strength), s(strength * 0.4)], two, random() * two, soft(2));
                }
                out += '<circle cx="' + n(x) + '" cy="' + n(y) + '" r="' + n(r) + '" fill="' + color + '" opacity="' + s(strength) + '">' + moves + '</circle>';
            }
            note = p.count + ' particles. The animation repeats every ' + s(loop) + ' seconds.';
            return out;
        }

        // ---- waves

        function waves() {
            var layers = Number(p.layers), loop = Number(p.loop), high = height * p.high / 200, out = '', ramp = colors.slice(0, 2).map(parts);
            for (var k = 0; k < layers; k++) {
                // each layer has waves of its own length, and moves on by whole waves
                var share = layers > 1 ? k / (layers - 1) : 1, long = width / p.waves * (1 - 0.13 * k), y = y0 + height * (1 - p.level / 100) + high * (0.9 * k + 1) * (layers > 1 ? 1 : 0), q = long / 4;
                var back = Boolean(p.both) && k % 2 === 1, start = x0 - long * (1 + (k * 0.37) % 1), pieces = Math.ceil((width + 3 * long) / q), lift = high * (1 - 0.1 * k);
                var d = 'M' + at(start, y), c = lift * TURN / 4 / 3;        // quarters of a sine curve
                for (var i = 0; i < pieces; i++) {
                    var x = start + i * q, now = [0, -1, 0, 1][i % 4], next = [-1, 0, 1, 0][i % 4], slopeNow = [-1, 0, 1, 0][i % 4], slopeNext = [0, 1, 0, -1][i % 4];
                    d += ' C' + at(x + q / 3, y + now * lift + slopeNow * c) + ' ' + at(x + q * 2 / 3, y + next * lift - slopeNext * c) + ' ' + at(x + q, y + next * lift);
                }
                var steps = 1 + k % 3, color = '#' + [0, 1, 2].map(function (j) {
                    var value = Math.round(ramp[0][j] + (ramp[1][j] - ramp[0][j]) * share);
                    return (value < 16 ? '0' : '') + value.toString(16);
                }).join('');
                out += '<path id="' + macsvg.freeId('wave', used) + '" d="' + d + ' V' + n(Math.max(y0 + height, y + lift)) + ' H' + n(start) + ' Z" fill="' + color + '" fill-opacity="' + (k === layers - 1 ? 0.9 : 0.7) + '">' +
                    '<animateTransform attributeName="transform" type="translate" from="' + '0 0" to="' + n(back ? -long : long) + ' 0" dur="' + s(loop / steps) + 's" repeatCount="indefinite"/></path>';
            }
            note = layers + ' layer' + (layers === 1 ? '' : 's') + '. The animation repeats every ' + s(loop) + ' seconds.';
            return out;
        }
        function parts(text) {      // the red, green and blue of any color
            var probe = document.createElementNS('http://www.w3.org/2000/svg', 'g');
            probe.setAttribute('style', 'color:' + text);
            context.svg.appendChild(probe);
            var match = /rgba?\(([\d.]+), ([\d.]+), ([\d.]+)/.exec(window.getComputedStyle(probe).color);
            context.svg.removeChild(probe);
            return match ? match.slice(1).map(Number) : [128, 128, 128];
        }

        // ---- gears with involute teeth, all of the same size, so that any two of them fit

        function gears() {
            var words = String(p.teeth).split(/[\s,;]+/).filter(Boolean), teeth = words.map(Number), k, i;
            if (teeth.length < 1 || teeth.length > 12 || teeth.some(function (count) { return !(count >= 8 && count <= 200) || count !== Math.round(count); })) {
                return {message: 'Enter 1 to 12 whole numbers from 8 to 200: the teeth of each gear, such as 24, 12, 16.'};
            }
            // in units of the size of a tooth, where the radius of a gear is half the number of its teeth
            var wheels = [{x: 0, y: 0, r: teeth[0] / 2, phase: 0}], room = [width, height];
            for (k = 1; k < teeth.length; k++) {
                var last = wheels[k - 1], r = teeth[k] / 2, best = null;
                for (i = 0; i < 72; i++) {          // the place that keeps the whole train as large as possible
                    var angle = i * TURN / 72 + 0.02, spot = {x: last.x + (last.r + r) * Math.cos(angle), y: last.y + (last.r + r) * Math.sin(angle), r: r};
                    if (wheels.slice(0, -1).some(function (w) { return Math.hypot(w.x - spot.x, w.y - spot.y) < w.r + r + 3; })) {
                        continue;
                    }
                    var b = boxOf(wheels.concat([spot])), need = Math.max((b[2] - b[0]) / room[0], (b[3] - b[1]) / room[1]) + 1e-4 * ((b[2] - b[0]) / room[0] + (b[3] - b[1]) / room[1]);
                    if (!best || need < best.need - 1e-12) {
                        best = spot;
                        best.need = need;
                        best.angle = angle;
                    }
                }
                if (!best) {
                    return {message: 'There is no place for gear ' + (k + 1) + ' beside the others. Change the order, or the number of teeth.'};
                }
                // a tooth of one gear comes into a gap of the other
                var before = last.r * 2, past = (best.angle - last.phase) / (TURN / before);
                best.phase = best.angle + Math.PI + (past + 0.5) * TURN / teeth[k];
                wheels.push(best);
            }
            var all = boxOf(wheels), margin = Math.min(width, height) * p.margin / 100;
            var scale = Math.min((width - 2 * margin) / (all[2] - all[0]), (height - 2 * margin) / (all[3] - all[1]));
            var dx = x0 + width / 2 - (all[0] + all[2]) / 2 * scale, dy = y0 + height / 2 - (all[1] + all[3]) / 2 * scale, out = '';
            wheels.forEach(function (wheel, k) {
                var x = dx + wheel.x * scale, y = dy + wheel.y * scale, place = ' ' + at(x, y), first = ((wheel.phase % TURN) * 360 / TURN + 360) % 360, way = k % 2 ? -360 : 360;
                // the first tooth is at the right; the group around it turns it to its place
                out += '<g id="' + macsvg.freeId('gear', used) + '" transform="rotate(' + s(first) + place + ')"><path d="' + gear(teeth[k], x, y, scale) + '" fill="' + macsvg.escapeAttribute(colors[k % colors.length]) + '" fill-rule="evenodd"/>' +
                    '<animateTransform attributeName="transform" type="rotate" from="' + s(first) + place + '" to="' + s(first + way) + place + '" dur="' + s(p.turn * teeth[k] / teeth[0]) + 's" repeatCount="indefinite"/></g>';
            });
            var together = teeth.reduce(function (a, b) { return a * b / divisor(a, b); });
            note = teeth.length + ' gear' + (teeth.length === 1 ? '' : 's') + '. The animation repeats every ' + s(together * p.turn / teeth[0]) + ' seconds.';
            return out;
        }
        function divisor(a, b) {
            return b ? divisor(b, a % b) : a;
        }
        function boxOf(wheels) {
            return [0, 1, 2, 3].map(function (j) {
                return Math[j < 2 ? 'min' : 'max'].apply(null, wheels.map(function (w) { return (j % 2 ? w.y : w.x) + (j < 2 ? -1 : 1) * (w.r + 1); }));
            });
        }
        function gear(count, x, y, scale) {
            var pitch = count / 2, base = pitch * Math.cos(Math.PI / 9), tip = pitch + 0.95, root = pitch - 1.2, half = Math.PI / count / 2 * 0.96, flank = [], d = '', i;
            function involute(r) {          // how far the side of a tooth has come around at a radius
                var a = Math.acos(Math.min(1, base / r));
                return Math.tan(a) - a;
            }
            var low = Math.max(root, base);
            for (i = 0; i <= 4; i++) {
                var r = low + (tip - low) * i / 4;
                flank.push([r, Math.max(0.01 / count, half + involute(pitch) - involute(r))]);
            }
            if (root < base) {
                flank.unshift([root, flank[0][1] * base / root * 1.04]);        // a little wider at the bottom
            }
            function spot(r, angle) {
                return at(x + r * scale * Math.cos(angle), y + r * scale * Math.sin(angle));
            }
            for (i = 0; i < count; i++) {
                var middle = i * TURN / count;
                flank.forEach(function (q, k) {
                    d += (i === 0 && k === 0 ? 'M' : 'L') + spot(q[0], middle - q[1]);
                });
                flank.slice().reverse().forEach(function (q) {
                    d += 'L' + spot(q[0], middle + q[1]);
                });
            }
            d += 'Z';
            function hole(r, far, angle) {
                var cx = x + far * scale * Math.cos(angle), cy = y + far * scale * Math.sin(angle), R = n(r * scale);
                d += 'M' + at(cx + r * scale, cy) + 'A' + R + ',' + R + ' 0 1 1 ' + at(cx - r * scale, cy) + 'A' + R + ',' + R + ' 0 1 1 ' + at(cx + r * scale, cy) + 'Z';
            }
            var hub = Math.max(0.8, pitch * 0.13);
            hole(hub, 0, 0);
            if (p.holes) {
                var outer = root - Math.max(0.8, pitch * 0.1), inner = hub + Math.max(0.6, pitch * 0.09), number = count < 20 ? 4 : count < 40 ? 5 : 6;
                var size = Math.min((outer - inner) / 2, (outer + inner) / 2 * Math.sin(Math.PI / number) * 0.82);
                for (i = 0; size > 0.3 && i < number; i++) {
                    hole(size, (outer + inner) / 2, (i + 0.5) * TURN / number);
                }
            }
            return d;
        }

        // ---- lines that draw themselves: a dash as long as the line moves in

        function lines() {
            if (shapes.length === 0) {
                return {message: 'Select the shapes that should draw themselves.'};
            }
            var texts = 0, busy = 0, dashed = 0, items = [], total = 0;
            shapes.forEach(function (shape) {
                if (shape.localName === 'text' || !shape.getTotalLength) {
                    texts++;
                    return;
                }
                if (Array.prototype.some.call(shape.children, function (child) { return /^animate/.test(child.localName) && /^(stroke-dash|fill-opacity)/.test(child.getAttribute('attributeName')); })) {
                    busy++;
                    return;
                }
                var style = window.getComputedStyle(shape), length = shape.getTotalLength();
                if (style.strokeDasharray && style.strokeDasharray !== 'none') {
                    dashed++;
                    return;
                }
                if (length > 0) {
                    items.push({shape: shape, length: length, style: style});
                    total += length;
                }
            });
            var left = (texts ? ' Texts cannot do this; convert them to paths first.' : '') + (dashed ? ' Left out ' + dashed + ' with dashes of their own.' : '') +
                (busy ? ' Left out ' + busy + ' that already ' + (busy === 1 ? 'does' : 'do') + '.' : '');
            if (items.length === 0) {
                return {message: 'Nothing in the selection can draw itself.' + left};
            }
            var draw = Number(p.draw), fade = p.fills ? Math.min(1, draw * 0.25) : 0, loop = draw + fade + Number(p.rest), done = 0, isOne = (p.order === 'One after another');
            items.forEach(function (item) {
                var shape = item.shape, target = macsvg.targetOf(shape), set = {}, length = Number((item.length * 1.002).toPrecision(6));
                var start = isOne ? done / total * draw : 0, end = isOne ? (done + item.length) / total * draw : draw, inside = '';
                done += item.length;
                if (item.style.stroke === 'none' || !(parseFloat(item.style.strokeWidth) > 0)) {      // only a filled shape: a thin line in its color
                    var color = /^(none|url)/.test(item.style.fill) ? '#333333' : item.style.fill, m = macsvg.parentToRoot(shape), zoom = m ? Math.sqrt(Math.abs(m.a * m.d - m.b * m.c)) || 1 : 1;
                    set.stroke = color;
                    set['stroke-width'] = String(Number((side * 0.01 / zoom).toPrecision(3)));
                    if (shape.getAttribute('style')) {
                        set.style = shape.getAttribute('style').split(';').filter(function (rule) { return rule.trim() && !/^\s*stroke(-width)?\s*:/.test(rule); }).join(';');
                    }
                }
                // the gap is as long as the dash; a little more than the length hides round ends before the start
                var hidden = Number((length * 1.05).toPrecision(6)), more = ' dur="' + s(loop) + 's"' + (p.again ? ' repeatCount="indefinite"' : ' fill="freeze"') + '/>';
                function timed(name, off, on, from, to) {
                    var values = [off, off, on, on], times = [0, from / loop, to / loop, 1], keep = [true, from > 0, true, to < loop - 1e-9];
                    return '<animate attributeName="' + name + '" values="' + values.filter(function (v, k) { return keep[k]; }).join(';') + '" keyTimes="' +
                        times.filter(function (v, k) { return keep[k]; }).map(function (v) { return s(v); }).join(';') + '"' + more;
                }
                // without dashes again when it is finished, so that the ends of a closed shape join
                inside = timed('stroke-dashoffset', hidden, 0, start, end) + '<animate attributeName="stroke-dasharray" calcMode="discrete" values="' + length + ' ' +
                    Number((length * 1.2).toPrecision(6)) + ';0" keyTimes="0;' + s(Math.min(1, end / loop)) + '"' + more;
                var opacity = parseFloat(item.style.fillOpacity);
                if (p.fills && item.style.fill !== 'none' && opacity > 0) {
                    inside += timed('fill-opacity', 0, s(opacity), draw, draw + fade);
                }
                if (set.stroke) {
                    changes.push({target: target, set: set});
                }
                add.push({parent: target, svg: inside});
            });
            return {
                changes: changes, add: add,
                message: items.length + ' shape' + (items.length === 1 ? ' draws itself' : 's draw themselves') + (p.again ? '. The animation repeats every ' + s(loop) + ' seconds.' : ' once, in ' + s(loop) + ' seconds.') + left
            };
        }
    }
});
