// Scales and Dials: rulers in real sizes, graph paper, clock faces that can run, and gauges.

macsvgUtility({
    name: 'Scales and Dials',
    description: 'Adds a ruler, graph paper, a clock face or a gauge, as large as the page or the selected shape. Rulers and graph paper in ' +
        'centimeters or inches have their real size when the drawing is printed at 100 percent, with 96 pixels to an inch. ' +
        'The clock can run, starting at the time you set. Other sizes are in percent.',
    usesSelection: true,
    selectionLabel: 'As large as the selected shape',
    preview: true,
    previewPlays: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Ruler', options: ['Ruler', 'Graph paper', 'Clock', 'Gauge']},

        {name: 'unit', label: 'Unit', type: 'choice', default: 'Centimeters', options: ['Centimeters', 'Inches', 'Pixels'], showIf: {kind: 'Ruler'}},
        {name: 'fits', label: 'As long as there is room', type: 'boolean', default: true, showIf: {kind: 'Ruler'}},
        {name: 'length', label: 'Length (in the unit)', type: 'number', default: 10, min: 1, slider: [1, 30, 1], showIf: {kind: 'Ruler', fits: false}},
        {name: 'upright', label: 'Upright', type: 'boolean', default: false, showIf: {kind: 'Ruler'}},
        {name: 'high', label: 'Width of the ruler (percent)', type: 'number', default: 15, min: 1, max: 100, slider: [4, 50, 1], showIf: {kind: 'Ruler'}},

        {name: 'paper', label: 'Paper', type: 'choice', default: 'Squares', options: ['Squares', 'Dots', 'Triangles', 'Polar', 'Logarithmic'], showIf: {kind: 'Graph paper'}},
        {name: 'cell', label: 'Size of a square', type: 'choice', default: 'By number', options: ['By number', '1 mm', '5 mm', '1 cm', '1/10 inch', '1/4 inch'],
            showIf: {kind: 'Graph paper', paper: ['Squares', 'Dots', 'Triangles']}},
        {name: 'across', label: 'Squares across', type: 'number', default: 30, min: 1, max: 400, slider: [5, 100, 1],
            showIf: {kind: 'Graph paper', cell: 'By number', paper: ['Squares', 'Dots', 'Triangles']}},
        {name: 'heavy', label: 'Heavy line every', type: 'number', default: 5, min: 0, max: 100, slider: [0, 20, 1], showIf: {kind: 'Graph paper', paper: ['Squares', 'Dots', 'Triangles', 'Polar']}},
        {name: 'rings', label: 'Rings', type: 'number', default: 10, min: 1, max: 200, slider: [1, 50, 1], showIf: {kind: 'Graph paper', paper: 'Polar'}},
        {name: 'rays', label: 'Degrees between rays', type: 'number', default: 15, min: 1, max: 180, slider: [5, 90, 5], showIf: {kind: 'Graph paper', paper: 'Polar'}},
        {name: 'logX', label: 'Powers of 10 across', type: 'number', default: 3, min: 0, max: 20, slider: [0, 8, 1], showIf: {kind: 'Graph paper', paper: 'Logarithmic'}},
        {name: 'logY', label: 'Powers of 10 up (0: even)', type: 'number', default: 2, min: 0, max: 20, slider: [0, 8, 1], showIf: {kind: 'Graph paper', paper: 'Logarithmic'}},

        {name: 'time', label: 'Time', type: 'string', default: '10:08:36', showIf: {kind: 'Clock'}},
        {name: 'numerals', label: 'Numbers', type: 'choice', default: 'All', options: ['All', '12, 3, 6, 9', 'Roman', 'None'], showIf: {kind: 'Clock'}},
        {name: 'minutes', label: 'Minute marks', type: 'boolean', default: true, showIf: {kind: 'Clock'}},
        {name: 'second', label: 'Second hand', type: 'boolean', default: true, showIf: {kind: 'Clock'}},
        {name: 'runs', label: 'The clock runs', type: 'boolean', default: false, showIf: {kind: 'Clock'}},

        {name: 'value', label: 'Value', type: 'number', default: 64, slider: [0, 100, 1], showIf: {kind: 'Gauge'}},
        {name: 'from', label: 'Scale from', type: 'number', default: 0, showIf: {kind: 'Gauge'}},
        {name: 'to', label: 'Scale to', type: 'number', default: 100, showIf: {kind: 'Gauge'}},
        {name: 'label', label: 'Text below the value', type: 'string', default: 'km/h', showIf: {kind: 'Gauge'}},
        {name: 'look', label: 'Shows the value by', type: 'choice', default: 'Needle', options: ['Needle', 'Filled arc'], showIf: {kind: 'Gauge'}},
        {name: 'sweep', label: 'Opening (degrees)', type: 'number', default: 250, min: 30, max: 350, slider: [90, 330, 5], showIf: {kind: 'Gauge'}},
        {name: 'zones', label: 'Zones (up to: color)', type: 'colors', default: '60: #0aac23, 80: #fbb315, 100: #dc3c3d', showIf: {kind: 'Gauge', look: 'Needle'}},
        {name: 'marks', label: 'Numbers and marks', type: 'boolean', default: true, showIf: {kind: 'Gauge'}},
        {name: 'written', label: 'Write the value', type: 'boolean', default: true, showIf: {kind: 'Gauge'}},

        {name: 'margin', label: 'Margin (percent)', type: 'number', default: 5, min: 0, max: 45, slider: [0, 40, 1]},
        {name: 'line', label: 'Line color', type: 'color', default: '#5b9bd5', showIf: {kind: 'Graph paper'}},
        {name: 'thickness', label: 'Line thickness (percent)', type: 'number', default: 0.15, min: 0.01, max: 5, slider: [0.05, 1, 0.05], showIf: {kind: 'Graph paper'}},
        {name: 'ink', label: 'Color of marks and text', type: 'color', default: '#1f2937', showIf: {kind: ['Ruler', 'Clock', 'Gauge']}},
        {name: 'accent', label: 'Color of the pointer', type: 'color', default: '#dc3c3d', showIf: {kind: ['Clock', 'Gauge']}},
        {name: 'face', label: 'Background (or none)', type: 'color', none: true, default: '#ffffff'},
        {name: 'font', label: 'Font', type: 'string', default: 'Helvetica, Arial, sans-serif', showIf: {kind: ['Ruler', 'Clock', 'Gauge']}}
    ],

    examples: [
        {title: 'Ruler'},
        {title: 'Graph paper', parameters: {kind: 'Graph paper'}},
        {title: 'Polar paper', parameters: {kind: 'Graph paper', paper: 'Polar'}},
        {title: 'Clock', parameters: {kind: 'Clock'}},
        {title: 'Running clock, Roman numerals', parameters: {kind: 'Clock', numerals: 'Roman', runs: true, face: '#fef9e7'}},
        {title: 'Gauge', parameters: {kind: 'Gauge'}},
        {title: 'Filled arc', parameters: {kind: 'Gauge', look: 'Filled arc', accent: '#257de0', label: 'percent'}}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind, TURN = 2 * Math.PI;

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var limits = [['margin', 'Margin', 0, 45]], isPolar = (p.paper === 'Polar'), isLog = (p.paper === 'Logarithmic');
        if (kind === 'Ruler') {
            limits.push(['high', 'Width of the ruler', 1, 100]);
            if (!p.fits) {
                limits.push(['length', 'Length', 0.1, 100000]);
            }
        } else if (kind === 'Graph paper') {
            limits.push(['thickness', 'Line thickness', 0.01, 5]);
            limits = limits.concat(isLog ? [['logX', 'Powers of 10 across', 0, 20, true], ['logY', 'Powers of 10 up', 0, 20, true]] : [['heavy', 'Heavy line every', 0, 100, true]],
                isPolar ? [['rings', 'Rings', 1, 200, true], ['rays', 'Degrees between rays', 1, 180]] : [],
                !isPolar && !isLog && p.cell === 'By number' ? [['across', 'Squares across', 1, 400, true]] : []);
        } else if (kind === 'Gauge') {
            limits.push(['sweep', 'Opening', 30, 350], ['value', 'Value', -1e12, 1e12], ['from', 'Scale from', -1e12, 1e12], ['to', 'Scale to', -1e12, 1e12]);
        }
        var wrong = limits.filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var paints = {};
        var notColor = ['face'].concat(kind === 'Graph paper' ? ['line'] : ['ink'], kind === 'Clock' || kind === 'Gauge' ? ['accent'] : []).filter(function (name) {
            paints[name] = String(p[name]).trim() || (name === 'face' ? 'none' : '');
            return !macsvg.isColor(paints[name]);
        })[0];
        if (notColor) {
            return {message: '"' + paints[notColor] + '" is not a color.'};
        }
        function paint(name) {
            return macsvg.escapeAttribute(paints[name]);
        }

        // ---- the area: the page, or the box around the selected shape

        var box = macsvg.pageBox();
        if (context.selectedIds.length > 0) {
            var bounds = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
            if (!bounds || !(bounds.width > 0) || !(bounds.height > 0)) {
                return {message: 'The selection has no size that this could take.'};
            }
            box = [bounds.x, bounds.y, bounds.width, bounds.height];
        }
        var margin = Math.min(box[2], box[3]) * p.margin / 100, x0 = box[0] + margin, y0 = box[1] + margin, width = box[2] - 2 * margin, height = box[3] - 2 * margin;
        var side = Math.min(width, height), cx = x0 + width / 2, cy = y0 + height / 2, digits = (side >= 200) ? 3 : (side >= 20) ? 4 : 6, used = {}, note;
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function at(x, y) {
            return n(x) + ',' + n(y);
        }
        function polar(radius, angle) {         // clockwise from the top
            return at(cx + radius * Math.sin(angle), cy - radius * Math.cos(angle));
        }
        function safe(text) {
            return String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
        }
        function label(text, x, y, size, more) {        // with its middle at x and y
            return '<text x="' + n(x) + '" y="' + n(y + size * 0.355) + '"' + (more || '') + '>' + safe(text) + '</text>';
        }
        function texts(inside, size) {
            return inside && '<g fill="' + paint('ink') + '" font-family="' + macsvg.escapeAttribute(p.font) + '" font-size="' + n(size) + '" text-anchor="middle">' + inside + '</g>';
        }
        function lines(name, data, color, thick, more) {
            return data && '<path id="' + macsvg.freeId(name, used) + '" d="' + data + '" fill="none" stroke="' + color + '" stroke-width="' + n(thick) + '"' + (more || '') + '/>';
        }
        function niceStep(rough) {
            var power = Math.pow(10, Math.floor(Math.log10(rough)));
            return [1, 2, 5, 10].filter(function (m) { return m * power >= rough * (1 - 1e-9); })[0] * power;
        }
        function plain(value) {
            return String(Number(value.toPrecision(10))).replace('-', '\u2212');
        }

        // how many units of the drawing one pixel has: more than one if the page is shown smaller than its viewBox
        function pixel() {
            var svg = context.svg, view = macsvg.pageBox(), sizes = {px: 1, '': 1, 'in': 96, cm: 96 / 2.54, mm: 96 / 25.4, pt: 4 / 3, pc: 16, q: 96 / 101.6};
            return Math.max.apply(null, [['width', 2], ['height', 3]].map(function (one) {
                var length = macsvg.parseLength(svg.getAttribute(one[0])), size = length && sizes[length.unit.toLowerCase()];
                return size && length.value > 0 ? view[one[1]] / (length.value * size) : 0;
            })) || 1;
        }

        var inside = {'Ruler': ruler, 'Graph paper': paper, 'Clock': clock, 'Gauge': gauge}[kind]();
        if (typeof inside !== 'string') {
            return inside;
        }
        var id = macsvg.freeId({'Ruler': 'ruler', 'Graph paper': 'graphPaper', 'Clock': 'clock', 'Gauge': 'gauge'}[kind], used);
        return {
            add: [{parent: 'root', svg: '<g id="' + id + '">' + inside + '</g>'}],
            message: 'Added ' + id + ' with ' + note + '.'
        };

        // ---- ruler

        function ruler() {
            var one = pixel() * {'Centimeters': 96 / 2.54, 'Inches': 96, 'Pixels': 1}[p.unit], name = p.unit.toLowerCase();
            var along = p.upright ? height : width, wide = side * p.high / 100, size = wide * 0.3;
            // at the ends, room for half of the last number
            var edge = p.upright ? size * 0.75 : size * (0.35 + 0.3 * String(Math.floor(p.fits ? along / one : p.length)).length);
            var most = Math.max(0, along - 2 * edge) / one, major = 1, small = {'Centimeters': 10, 'Inches': 16, 'Pixels': 10}[p.unit], length;
            if (p.unit === 'Pixels') {
                major = Math.max(1, niceStep((p.fits ? most : p.length) / 12));
                small = (major === 1) ? 1 : 10;
            }
            length = p.fits ? Math.floor(most / major + 1e-9) * major : Number(p.length);
            if (!(length > 0)) {
                return {message: 'There is no room for a ruler in ' + name + '. Choose another unit, or a smaller margin.'};
            }
            if (length > most * 1.0001) {
                return {message: 'There is only room for ' + plain(Math.floor(most * 100) / 100) + ' ' + name + '.'};
            }
            if (length / major * small > 5000) {
                return {message: 'This ruler would have too many marks.'};
            }
            // thin out marks and numbers that would touch
            while (small > 1 && one * major / small < wide * 0.02) {
                small = (small === 10) ? 5 : (small === 5) ? 1 : small / 2;
            }
            var digitsOf = plain(length).length, every = 1;
            while (one * major * every < size * 0.62 * (p.upright ? 1.9 : digitsOf + 0.6)) {
                every = niceStep(every * 1.5);
            }
            var whole = one * length + 2 * edge, a = (p.upright ? cy : cx) - whole / 2, b = (p.upright ? cx : cy) - wide / 2, zero = a + edge;
            function spot(s, t) {       // along the ruler and across it
                return p.upright ? [b + t, s] : [s, b + t];
            }
            var data = '', numbers = '', total = Math.floor(length / major * small + 1e-9);
            for (var i = 0; i <= total; i++) {
                var s = zero + one * major * i / small, part = i % small, reach = 0.45;
                if (part) {
                    reach = (p.unit === 'Inches' && small > 2) ? [0.36, 0.28, 0.2, 0.14][Math.round(Math.log(small / divisor(part, small)) / Math.LN2) - 1] : (part * 2 === small) ? 0.32 : 0.2;
                }
                var q = spot(s, 0);
                data += (i ? ' M' : 'M') + at(q[0], q[1]) + (p.upright ? ' H' : ' V') + n((p.upright ? q[0] : q[1]) + wide * reach);
                if (part === 0 && (i / small) % every === 0) {
                    q = spot(s, wide * (p.upright ? 0.5 : 0.68));
                    // the last ones must not stand out of the ruler
                    if (p.upright) {
                        numbers += '<text x="' + n(q[0]) + '" y="' + n(q[1] + size * 0.355) + '" text-anchor="start">' + plain(i / small * major) + '</text>';
                    } else {
                        numbers += label(plain(i / small * major), q[0], q[1], size);
                    }
                }
            }
            var corner = spot(a, 0), thick = Math.min(wide * 0.016, one * major / small * 0.35);
            var shortName = {'Centimeters': 'cm', 'Inches': 'in', 'Pixels': 'px'}[p.unit], first = spot(zero + one * major * 0.5, wide * (p.upright ? 0.5 : 0.68));
            if (!p.upright && every === 1 && one * major > size * 3.2) {
                numbers += label(shortName, first[0], first[1], size, ' fill-opacity="0.6"');
            }
            note = length + ' ' + name;
            return '<rect x="' + n(corner[0]) + '" y="' + n(corner[1]) + '" width="' + n(p.upright ? wide : whole) + '" height="' + n(p.upright ? whole : wide) +
                '" rx="' + n(Math.min(edge, wide * 0.15) * 0.3) + '" fill="' + paint('face') + '" stroke="' + paint('ink') + '" stroke-width="' + n(wide * 0.016) + '"/>' +
                lines('rulerMarks', data, paint('ink'), thick) + texts(numbers, size);
        }
        function divisor(a, b) {
            return b ? divisor(b, a % b) : a;
        }

        // ---- graph paper

        function paper() {
            var thin = side * p.thickness / 100, light = [], strong = [], behind, i, j, heavy = Number(p.heavy);
            function put(k, data) {
                (heavy > 0 && k % heavy === 0 ? strong : light).push(data);
            }
            function finish(shape) {
                return (paints.face === 'none' ? '' : shape) + lines('graphLines', light.join(' '), paint('line'), thin, ' stroke-opacity="0.6"') +
                    lines('graphHeavyLines', strong.join(' '), paint('line'), thin * 2);
            }
            if (isPolar) {
                var radius = side / 2, count = Math.round(360 / p.rays), rings = Number(p.rings);
                if (Math.abs(count * p.rays - 360) > 1e-6) {
                    return {message: 'The degrees between rays must divide 360, such as 10, 15, 30 or 45.'};
                }
                for (i = 1; i <= rings; i++) {
                    var r = radius * i / rings;
                    put(i === rings ? 0 : i, 'M' + polar(r, 0) + ' A' + at(r, r) + ' 0 0 1 ' + polar(r, TURN / 2) + ' A' + at(r, r) + ' 0 0 1 ' + polar(r, 0) + ' Z');
                }
                for (i = 0; i < count; i++) {       // every ray in the first ring would be too dense
                    var main = (i * p.rays) % 90 < 1e-6;
                    (main && heavy > 0 ? strong : light).push('M' + polar(main || count <= 12 ? 0 : radius / rings, i * TURN / count) + ' L' + polar(radius, i * TURN / count));
                }
                note = rings + ' rings and ' + count + ' rays';
                return finish('<circle cx="' + n(cx) + '" cy="' + n(cy) + '" r="' + n(radius) + '" fill="' + paint('face') + '"/>');
            }
            if (isLog) {
                heavy = 1;
                [[Number(p.logX), true], [Number(p.logY), false]].forEach(function (axis) {
                    var powers = axis[0], isX = axis[1], size = isX ? width : height;
                    function line(share, isHeavy) {
                        (isHeavy ? strong : light).push(isX ? 'M' + at(x0 + size * share, y0) + ' V' + n(y0 + height) : 'M' + at(x0, y0 + size * (1 - share)) + ' H' + n(x0 + width));
                    }
                    if (powers === 0) {
                        for (i = 0; i <= 50; i++) {
                            line(i / 50, i % 5 === 0);
                        }
                        return;
                    }
                    for (i = 0; i < powers; i++) {
                        for (j = 1; j < 10; j++) {
                            line((i + Math.log10(j)) / powers, j === 1);
                        }
                    }
                    line(1, true);
                });
                note = [p.logX, p.logY].map(function (powers) { return Number(powers) ? powers + (Number(powers) === 1 ? ' power' : ' powers') + ' of 10' : 'an even scale'; }).join(' across and ') + ' up';
                return finish('<rect x="' + n(x0) + '" y="' + n(y0) + '" width="' + n(width) + '" height="' + n(height) + '" fill="' + paint('face') + '"/>');
            }

            var isTriangles = (p.paper === 'Triangles');
            var cell = (p.cell === 'By number') ? width / p.across : pixel() * 96 * {'1 mm': 1 / 25.4, '5 mm': 5 / 25.4, '1 cm': 1 / 2.54, '1/10 inch': 0.1, '1/4 inch': 0.25}[p.cell];
            var tall = isTriangles ? cell * Math.sqrt(3) / 2 : cell, columns = Math.floor(width / cell + 1e-9), rows = Math.floor(height / tall + 1e-9);
            if (isTriangles) {
                rows -= rows % 2;       // so that both edges look alike
            }
            if (columns < 1 || rows < 1) {
                return {message: 'There is no room for a square of this size.'};
            }
            if (columns > 1000 || rows > 1000 || (p.paper === 'Dots' && columns * rows > 20000)) {
                return {message: 'That would be ' + columns + ' by ' + rows + ' squares, which is too many.'};
            }
            var wide = columns * cell, high = rows * tall, left = cx - wide / 2, top = cy - high / 2;
            behind = '<rect x="' + n(left) + '" y="' + n(top) + '" width="' + n(wide) + '" height="' + n(high) + '" fill="' + paint('face') + '"/>';
            note = columns + ' by ' + rows + (isTriangles ? ' triangles' : p.paper === 'Dots' ? ' squares between dots' : ' squares');
            if (p.paper === 'Dots') {       // a line of no length with round ends is a dot
                for (i = 0; i <= columns; i++) {
                    for (j = 0; j <= rows; j++) {
                        (heavy > 0 && i % heavy === 0 && j % heavy === 0 ? strong : light).push('M' + at(left + i * cell, top + j * cell) + ' h0');
                    }
                }
                return (paints.face === 'none' ? '' : behind) + lines('graphDots', light.join(' '), paint('line'), Math.min(thin * 3, cell / 2), ' stroke-linecap="round"') +
                    lines('graphHeavyDots', strong.join(' '), paint('line'), Math.min(thin * 5.5, cell * 0.7), ' stroke-linecap="round"');
            }
            for (j = 0; j <= rows; j++) {
                put(j, 'M' + at(left, top + j * tall) + ' H' + n(left + wide));
            }
            if (!isTriangles) {
                for (i = 0; i <= columns; i++) {
                    put(i, 'M' + at(left + i * cell, top) + ' V' + n(top + high));
                }
                return finish(behind);
            }
            // slanted lines both ways, from edge to edge; i is where they start at the top, also left and right of the paper
            light.push('M' + at(left, top) + ' V' + n(top + high) + ' M' + at(left + wide, top) + ' V' + n(top + high));
            for (i = -rows / 2; i <= columns; i++) {
                var t0 = Math.max(0, -i * 2), t1 = Math.min(rows, (columns - i) * 2);       // in rows
                if (t1 > t0) {
                    put(i, 'M' + at(left + (i + t0 / 2) * cell, top + t0 * tall) + ' L' + at(left + (i + t1 / 2) * cell, top + t1 * tall));
                }
            }
            for (i = 0; i <= columns + rows / 2; i++) {
                t0 = Math.max(0, (i - columns) * 2);
                t1 = Math.min(rows, i * 2);
                if (t1 > t0) {
                    put(i, 'M' + at(left + (i - t0 / 2) * cell, top + t0 * tall) + ' L' + at(left + (i - t1 / 2) * cell, top + t1 * tall));
                }
            }
            return finish(behind);
        }

        // ---- clock

        function clock() {
            var match = /^\s*(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(am|pm)?\s*$/i.exec(p.time);
            if (!match || match[1] > 24 || match[2] > 59 || (match[3] || 0) > 59) {
                return {message: 'Write the time like 10:08 or 10:08:36.'};
            }
            var seconds = (match[1] % 12) * 3600 + match[2] * 60 + Number(match[3] || 0);
            var r = side / 2, rim = r * 0.05, R = r - rim, hours = '', small = '', numbers = '', size = R * (p.numerals === 'Roman' ? 0.17 : 0.19), i;
            for (i = 0; i < 60; i++) {
                var angle = i * TURN / 60, isHour = i % 5 === 0;
                if (isHour || p.minutes) {
                    var mark = 'M' + polar(R * 0.95, angle) + ' L' + polar(R * (isHour ? 0.85 : 0.91), angle) + ' ';
                    if (isHour) {
                        hours += mark;
                    } else {
                        small += mark;
                    }
                }
            }
            for (i = 1; i <= 12; i++) {
                if (p.numerals !== 'None' && (p.numerals !== '12, 3, 6, 9' || i % 3 === 0)) {
                    var text = (p.numerals === 'Roman') ? ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII'][i - 1] : String(i);
                    numbers += label(text, cx + R * 0.7 * Math.sin(i * TURN / 12), cy - R * 0.7 * Math.cos(i * TURN / 12), size);
                }
            }
            function hand(name, turn, long, back, thick, color, round) {
                var degrees = (seconds / turn % 1) * 360, middle = ' ' + n(cx) + ' ' + n(cy);
                var body = '<path d="M' + at(cx, cy + R * back) + ' V' + n(cy - R * long) + '" fill="none" stroke="' + color + '" stroke-width="' + n(R * thick) + '" stroke-linecap="round"/>' + (round || '');
                var first = String(Number(degrees.toFixed(4)));
                return '<g id="' + macsvg.freeId(name, used) + '" transform="rotate(' + first + middle + ')">' + body + (p.runs ?
                    '<animateTransform attributeName="transform" type="rotate" from="' + first + middle + '" to="' + String(Number((degrees + 360).toFixed(4))) + middle +
                    '" dur="' + turn + 's" repeatCount="indefinite"/>' : '') + '</g>';
            }
            note = 'the time ' + match[0].trim() + (p.runs ? ', running' : '');
            return '<circle cx="' + n(cx) + '" cy="' + n(cy) + '" r="' + n(r - rim / 2) + '" fill="' + paint('face') + '" stroke="' + paint('ink') + '" stroke-width="' + n(rim) + '"/>' +
                lines('clockMinutes', small.trim(), paint('ink'), R * 0.01) + lines('clockHours', hours.trim(), paint('ink'), R * 0.03) + texts(numbers, size) +
                hand('hourHand', 43200, 0.48, 0.1, 0.055, paint('ink')) + hand('minuteHand', 3600, 0.76, 0.12, 0.035, paint('ink')) +
                (p.second ? hand('secondHand', 60, 0.82, 0.2, 0.014, paint('accent')) : '') +
                '<circle cx="' + n(cx) + '" cy="' + n(cy) + '" r="' + n(R * 0.045) + '" fill="' + paint(p.second ? 'accent' : 'ink') + '"/>';
        }

        // ---- gauge

        function gauge() {
            var low = Number(p.from), high = Number(p.to), value = Number(p.value), zones = [], isNeedle = (p.look === 'Needle');
            if (!(high > low)) {
                return {message: 'The end of the scale must be larger than its start.'};
            }
            if (isNeedle) {
                var bad = String(p.zones).split(/,(?![^(]*\))/).filter(function (zone) { return zone.trim() !== ''; }).filter(function (zone) {
                    var colon = zone.indexOf(':'), end = (colon < 1) ? NaN : Number(zone.slice(0, colon)), color = zone.slice(colon + 1).trim();
                    zones.push([end, color]);
                    return !isFinite(end) || !macsvg.isColor(color);
                })[0];
                if (bad !== undefined) {
                    return {message: '"' + bad.trim() + '" is not a zone. Write them like 60: green, 100: red.'};
                }
                zones.sort(function (a, b) { return a[0] - b[0]; });
            }
            var sweep = p.sweep * Math.PI / 180, start = -sweep / 2;
            // as large as possible: the box around the arc and its center, which for a small opening is not as high as a circle
            var hub = p.written ? 0.5 : 0.12, half = Math.max(0.12, sweep >= Math.PI ? 1 : Math.sin(sweep / 2), p.written ? 0.35 : 0);
            var below = Math.max(hub, -Math.cos(sweep / 2)), r = Math.min(width / 2 / half, height / (1 + below));
            cy = y0 + (height - r * (1 + below)) / 2 + r;
            var thick = r * (isNeedle ? 0.07 : 0.16), middle = r - thick / 2;
            function angleOf(v) {
                return start + sweep * Math.max(0, Math.min(1, (v - low) / (high - low)));
            }
            function arc(a, b) {
                var half = (a + b) / 2;
                return 'M' + polar(middle, a) + ' A' + at(middle, middle) + ' 0 0 1 ' + polar(middle, half) + ' A' + at(middle, middle) + ' 0 0 1 ' + polar(middle, b);
            }
            // the background: the dial, and below its ends straight down to the text
            var out = (paints.face === 'none') ? '' : '<path d="M' + polar(r, start) + ' A' + at(r, r) + ' 0 0 1 ' + polar(r, 0) + ' A' + at(r, r) + ' 0 0 1 ' + polar(r, -start) +
                ' V' + n(cy + r * below) + ' H' + n(cx + r * Math.sin(start)) + ' Z" fill="' + paint('face') + '"/>';
            var ends = isNeedle ? '' : ' stroke-linecap="round"', cut = isNeedle ? 0 : thick / 2 / middle;       // round ends stay inside the scale
            out += lines('gaugeTrack', arc(start + cut, -start - cut), paint('ink'), thick, ends + ' stroke-opacity="0.15"');
            var last = low;
            zones.forEach(function (zone) {
                var end = Math.min(high, zone[0]);
                if (end > last) {
                    out += lines('gaugeZone', arc(angleOf(last), angleOf(end)), macsvg.escapeAttribute(zone[1]), thick);
                    last = end;
                }
            });
            if (!isNeedle && value > low) {
                out += lines('gaugeValue', arc(start + cut, Math.max(start + cut + 1e-4, angleOf(value) - cut)), paint('accent'), thick, ends);
            }
            var size = r * 0.1;
            if (p.marks) {
                var step = niceStep((high - low) / Math.max(2, Math.min(10, sweep * 2.3))), data = '', small = '', numbers = '', inner = r - thick - r * 0.02, k;
                var minor = step / 5, first = Math.ceil(low / minor - 1e-9), final = Math.floor(high / minor + 1e-9);
                for (k = first; k <= final; k++) {
                    var v = k * minor, angle = angleOf(v), isMajor = k % 5 === 0;
                    if (isMajor) {
                        data += 'M' + polar(inner, angle) + ' L' + polar(inner - r * 0.07, angle) + ' ';
                        var text = plain(Math.abs(v) < step * 1e-6 ? 0 : v), far = inner - r * 0.1 - size * (0.4 + 0.28 * text.length * Math.abs(Math.sin(angle)));
                        numbers += label(text, cx + far * Math.sin(angle), cy - far * Math.cos(angle), size);
                    } else {
                        small += 'M' + polar(inner, angle) + ' L' + polar(inner - r * 0.035, angle) + ' ';
                    }
                }
                out += lines('gaugeSmallMarks', small.trim(), paint('ink'), r * 0.007) + lines('gaugeMarks', data.trim(), paint('ink'), r * 0.016) + texts(numbers, size);
            }
            if (isNeedle) {
                var degrees = String(Number((angleOf(value) * 180 / Math.PI).toFixed(4)) || 0);
                out += '<g id="' + macsvg.freeId('gaugeNeedle', used) + '" transform="rotate(' + degrees + ' ' + n(cx) + ' ' + n(cy) + ')"><path d="M' + at(cx - r * 0.03, cy) + ' L' +
                    at(cx - r * 0.006, cy - r * (p.marks ? 0.6 : 0.84)) + ' H' + n(cx + r * 0.006) + ' L' + at(cx + r * 0.03, cy) + ' Z" fill="' + paint('accent') + '"/></g>' +
                    '<circle cx="' + n(cx) + '" cy="' + n(cy) + '" r="' + n(r * 0.065) + '" fill="' + paint('ink') + '"/>';
            }
            if (p.written) {
                var unit = String(p.label).trim(), big = r * (isNeedle ? 0.19 : 0.3), y = isNeedle ? cy + r * 0.22 : cy;
                out += texts(label(plain(value), cx, y, big, ' font-size="' + n(big) + '" font-weight="bold"') + (unit ? label(unit, cx, y + big * 0.55 + size * 0.75, size) : ''), size);
            }
            note = 'the value ' + plain(value) + (value < low || value > high ? ', which is outside of the scale' : '');
            return out;
        }
    }
});
