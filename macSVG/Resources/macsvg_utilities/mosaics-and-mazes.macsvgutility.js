// Mosaics and Mazes: sunflower spirals, Voronoi cells, triangle mosaics, and mazes in a rectangle or a circle.

macsvgUtility({
    name: 'Mosaics and Mazes',
    description: 'Fills the page, or the selected shapes, with seeds in the spiral of a sunflower, with Voronoi cells like those of a ' +
        'leaf, or with a mosaic of triangles. Or draws a maze with exactly one way through it. Each seed number gives another picture, ' +
        'and the same one always gives the same. Sizes are in percent.',
    usesSelection: true,
    selectionLabel: 'Inside the selected shapes',
    preview: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Sunflower', options: ['Sunflower', 'Cells', 'Triangles', 'Maze']},

        {name: 'seeds', label: 'Number of seeds', type: 'number', default: 500, min: 1, max: 3000, slider: [20, 2000, 10], showIf: {kind: 'Sunflower'}},
        {name: 'shape', label: 'Shape', type: 'choice', default: 'Circles', options: ['Circles', 'Diamonds', 'Petals'], showIf: {kind: 'Sunflower'}},
        {name: 'seedSize', label: 'Size of a seed (percent)', type: 'number', default: 85, min: 1, slider: [10, 200, 5], showIf: {kind: 'Sunflower'}},
        {name: 'grows', label: 'Larger toward the edge', type: 'boolean', default: true, showIf: {kind: 'Sunflower'}},
        {name: 'step', label: 'Turn per seed (degrees)', type: 'number', default: 137.508, slider: [90, 180, 0.1], showIf: {kind: 'Sunflower'}},

        {name: 'cells', label: 'Number of cells', type: 'number', default: 120, min: 2, max: 2000, slider: [5, 800, 5], showIf: {kind: 'Cells'}},
        {name: 'points', label: 'Number of points', type: 'number', default: 120, min: 1, max: 1000, slider: [5, 600, 5], showIf: {kind: 'Triangles'}},
        {name: 'even', label: 'Even (percent)', type: 'number', default: 40, min: 0, max: 100, slider: [0, 100, 5], showIf: {kind: ['Cells', 'Triangles']}},
        {name: 'gap', label: 'Gap (percent of a cell)', type: 'number', default: 8, min: 0, max: 90, slider: [0, 50, 1], showIf: {kind: 'Cells'}},
        {name: 'round', label: 'Round corners (percent)', type: 'number', default: 40, min: 0, max: 100, slider: [0, 100, 5], showIf: {kind: 'Cells'}},

        {name: 'form', label: 'Shape', type: 'choice', default: 'Rectangle', options: ['Rectangle', 'Circle'], showIf: {kind: 'Maze'}},
        {name: 'across', label: 'Cells across', type: 'number', default: 20, min: 2, max: 100, slider: [4, 60, 1], showIf: {kind: 'Maze'}},
        {name: 'style', label: 'Ways', type: 'choice', default: 'Long and winding', options: ['Long and winding', 'Many short dead ends'],
            showIf: {kind: 'Maze'}},
        {name: 'wall', label: 'Wall thickness (percent)', type: 'number', default: 15, min: 0.1, max: 95, slider: [2, 60, 1], showIf: {kind: 'Maze'}},
        {name: 'wallColor', label: 'Wall color', type: 'string', default: '#1f2937', showIf: {kind: 'Maze'}},
        {name: 'solved', label: 'Show the way through', type: 'boolean', default: false, showIf: {kind: 'Maze'}},
        {name: 'wayColor', label: 'Color of the way', type: 'string', default: '#e4572e', showIf: {solved: true, kind: 'Maze'}},

        {name: 'seed', label: 'Seed', type: 'number', default: 1, slider: [1, 100, 1], showIf: {kind: ['Cells', 'Triangles', 'Maze']}},
        {name: 'margin', label: 'Margin (percent)', type: 'number', default: 0, min: 0, max: 49, slider: [0, 40, 1], showIf: {kind: ['Cells', 'Triangles']}},
        {name: 'space', label: 'Margin (percent)', type: 'number', default: 5, min: 0, max: 49, slider: [0, 40, 1], showIf: {kind: ['Sunflower', 'Maze']}},

        {name: 'first', label: 'First color', type: 'string', default: '#fde68a', showIf: {kind: ['Sunflower', 'Cells', 'Triangles']}},
        {name: 'middle', label: 'Middle color (or none)', type: 'string', default: '#f97316', showIf: {kind: ['Sunflower', 'Cells', 'Triangles']}},
        {name: 'last', label: 'Last color', type: 'string', default: '#6b2d8f', showIf: {kind: ['Sunflower', 'Cells', 'Triangles']}},
        {name: 'flow', label: 'Colors go', type: 'choice', default: 'From the center',
            options: ['From the center', 'Left to right', 'Top to bottom', 'Diagonally', 'At random'], showIf: {kind: ['Sunflower', 'Cells', 'Triangles']}},
        {name: 'vary', label: 'Vary the colors (percent)', type: 'number', default: 25, min: 0, max: 100, slider: [0, 100, 5],
            showIf: {kind: ['Sunflower', 'Cells', 'Triangles']}}
    ],

    examples: [
        {title: 'Sunflower'},
        {title: 'Petals, dark outside', parameters: {shape: 'Petals', seeds: 300, seedSize: 130}},
        {title: 'Cells', parameters: {kind: 'Cells'}},
        {title: 'Triangles', parameters: {kind: 'Triangles', flow: 'Diagonally'}},
        {title: 'Maze with its way out', parameters: {kind: 'Maze', solved: true}},
        {title: 'Round maze', parameters: {kind: 'Maze', form: 'Circle', across: 16}},
        {title: 'Cells in a shape', parameters: {kind: 'Cells', cells: 90},
         drawing: '<path id="heart" d="M100 138 C15 78 38 15 72 15 C90 15 100 30 100 42 C100 30 110 15 128 15 C162 15 185 78 100 138Z" fill="#e5e7eb" stroke="#9ca3af" stroke-width="3"/>'}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind, isMaze = (kind === 'Maze');

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = {
            'Sunflower': [['seeds', 'Number of seeds', 1, 3000, true], ['seedSize', 'Size of a seed', 1, 1000], ['step', 'Turn per seed', -1e6, 1e6]],
            'Cells': [['cells', 'Number of cells', 2, 2000, true], ['even', 'Even', 0, 100], ['gap', 'Gap', 0, 90], ['round', 'Round corners', 0, 100]],
            'Triangles': [['points', 'Number of points', 1, 1000, true], ['even', 'Even', 0, 100]],
            'Maze': [['across', 'Cells across', 2, 100, true], ['wall', 'Wall thickness', 0.1, 95]]
        }[kind].concat(kind === 'Sunflower' ? [] : [['seed', 'Seed', -1e9, 1e9]], isMaze ? [] : [['vary', 'Vary the colors', 0, 100]],
            [(kind === 'Sunflower' || isMaze) ? ['space', 'Margin', 0, 49] : ['margin', 'Margin', 0, 49]]).filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var names = isMaze ? ['wallColor'].concat(p.solved ? ['wayColor'] : []) : ['first', 'last'];
        var middle = String(p.middle).trim(), hasMiddle = !isMaze && middle !== '' && middle !== 'none';
        var colors = names.map(function (name) { return String(p[name]).trim(); });
        var wrongColor = colors.concat(hasMiddle ? [middle] : []).filter(function (text) { return text === 'none' || !macsvg.isColor(text); })[0];
        if (wrongColor !== undefined) {
            return {message: '"' + wrongColor + '" is not a color.'};
        }

        // ---- the area: the page, or the box around the selected shapes, which then cut off what is outside of them

        var page = macsvg.pageBox(), changes = [], used = {}, clip = '', shapes = [];
        if (context.selectedIds.length > 0) {
            shapes = macsvg.elementsInScope(context.selectedIds).filter(function (element) {
                return /^(rect|circle|ellipse|polygon|polyline|path|text)$/.test(element.localName) && element.getScreenCTM &&
                    !element.closest('defs, clipPath, mask, pattern, marker, symbol');
            });
            var box = shapes.length ? macsvg.contentBounds(context.svg, {onlyIds: shapes.map(macsvg.targetOf)}) : null;
            if (!box || !(box.width > 0) || !(box.height > 0)) {
                return {message: 'The selection has no shape that can be filled.'};
            }
            page = [box.x, box.y, box.width, box.height];
        }
        var margin = Math.min(page[2], page[3]) * ((kind === 'Sunflower' || isMaze) ? p.space : p.margin) / 100;
        var x0 = page[0] + margin, y0 = page[1] + margin, width = page[2] - 2 * margin, height = page[3] - 2 * margin, side = Math.min(width, height);
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5;
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function at(q) {
            return n(q[0]) + ',' + n(q[1]);
        }

        var state = Math.round((kind === 'Sunflower' ? 1 : Number(p.seed)) * 1000) ^ 0x3c6ef372;
        function random() {         // from 0 to 1, always the same for the same seed
            state = (state + 0x6d2b79f5) | 0;
            var t = Math.imul(state ^ (state >>> 15), 1 | state);
            t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
            return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
        }

        var inside, note, name = {'Sunflower': 'sunflower', 'Cells': 'cells', 'Triangles': 'triangles', 'Maze': 'maze'}[kind];
        if (isMaze) {
            inside = maze();
        } else {
            var ramp = [colors[0]].concat(hasMiddle ? [middle] : [], colors[1]).map(parts);
            inside = (kind === 'Sunflower') ? sunflower() : (kind === 'Cells') ? cells() : triangles();
        }

        if (shapes.length > 0 && !isMaze) {     // a maze only takes the size of the shapes, since cut walls would open it
            var clipId = macsvg.freeId(name + 'Clip', used);
            clip = '<defs><clipPath id="' + clipId + '">' + shapes.map(function (shape) {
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
            }).join('') + '</clipPath></defs>';
            inside = '<g clip-path="url(#' + clipId + ')">' + inside + '</g>';
        }
        var id = macsvg.freeId(name);
        return {
            add: [{parent: 'root', svg: '<g id="' + id + '">' + clip + inside + '</g>'}],
            changes: changes,
            message: 'Added ' + id + ' with ' + note + '.'
        };

        // ---- colors

        function parts(text) {      // the red, green and blue of any color
            var probe = document.createElementNS('http://www.w3.org/2000/svg', 'g');
            probe.setAttribute('style', 'color:' + text);
            context.svg.appendChild(probe);
            var match = /rgba?\(([\d.]+), ([\d.]+), ([\d.]+)/.exec(window.getComputedStyle(probe).color);
            context.svg.removeChild(probe);
            return match ? match.slice(1).map(Number) : [128, 128, 128];
        }
        // the color at a place: how far along the colors it is, and a little lighter or darker
        function colorAt(q) {
            var u = (q[0] - x0) / width, v = (q[1] - y0) / height, share;
            if (p.flow === 'Left to right') {
                share = u;
            } else if (p.flow === 'Top to bottom') {
                share = v;
            } else if (p.flow === 'Diagonally') {
                share = (u + v) / 2;
            } else if (p.flow === 'At random') {
                share = random();
            } else {
                share = (kind === 'Sunflower') ? Math.hypot(q[0] - x0 - width / 2, q[1] - y0 - height / 2) / (side / 2) :
                    Math.hypot(u - 0.5, v - 0.5) / Math.SQRT1_2;
            }
            share = Math.max(0, Math.min(1, share + (random() - 0.5) * 0.3 * p.vary / 100));
            var place = share * (ramp.length - 1), k = Math.min(ramp.length - 2, Math.floor(place)), light = (random() - 0.5) * 0.6 * p.vary / 100;
            return '#' + [0, 1, 2].map(function (j) {
                var value = ramp[k][j] + (ramp[k + 1][j] - ramp[k][j]) * (place - k);
                value = Math.round(light > 0 ? value + (255 - value) * light : value * (1 + light));
                return (value < 16 ? '0' : '') + value.toString(16);
            }).join('');
        }

        // ---- sunflower

        function sunflower() {
            var radius = side / 2, cx = x0 + width / 2, cy = y0 + height / 2, out = [], count = Number(p.seeds);
            if (shapes.length > 0) {        // all of the shapes, also in the corners
                radius = Math.hypot(width, height) / 2;
            }
            // the seeds keep inside the circle with their whole size
            var each = 0.886 / Math.sqrt(count) * p.seedSize / 100, reach = (shapes.length > 0) ? radius : radius / (1 + each);
            for (var i = 0; i < count; i++) {
                var share = Math.sqrt((i + 0.5) / count), turn = i * p.step * Math.PI / 180;
                var q = [cx + reach * share * Math.sin(turn), cy - reach * share * Math.cos(turn)], r = reach * each * (p.grows ? 0.35 + 0.65 * share : 1);
                var fill = ' fill="' + colorAt(q) + '"';
                if (p.shape === 'Circles') {
                    out.push('<circle cx="' + n(q[0]) + '" cy="' + n(q[1]) + '" r="' + n(r) + '"' + fill + '/>');
                    continue;
                }
                var along = [Math.sin(turn) * r, -Math.cos(turn) * r], aside = [-along[1] * 0.62, along[0] * 0.62];
                var ends = [[along[0] * 1.3, along[1] * 1.3], aside, [-along[0] * 1.3, -along[1] * 1.3], [-aside[0], -aside[1]]].map(function (d, k) {
                    var more = (p.shape === 'Petals' && k % 2) ? 2 : 1;
                    return at([q[0] + d[0] * more, q[1] + d[1] * more]);
                });
                out.push('<path d="M' + ends[0] + (p.shape === 'Petals' ? ' Q' + ends[1] + ' ' + ends[2] + ' Q' + ends[3] + ' ' + ends[0] : ' L' + ends.slice(1).join(' ')) +
                    ' Z"' + fill + '/>');
            }
            note = count + ' seeds';
            return out.join('');
        }

        // ---- points, and the cell around each one

        // points at random; each round of moving them to the middle of their cells makes them more even
        function scatter(count, rounds) {
            var points = [];
            for (var i = 0; i < count; i++) {
                points.push([x0 + random() * width, y0 + random() * height]);
            }
            for (var round = 0; round < rounds; round++) {
                points = voronoi(points, 0).map(function (cell, k) {
                    var area = 0, x = 0, y = 0;
                    for (var j = 0; j < cell.length; j++) {
                        var a = cell[j], b = cell[(j + 1) % cell.length], cross = (a[0] - x0) * (b[1] - y0) - (b[0] - x0) * (a[1] - y0);
                        area += cross;
                        x += (a[0] + b[0] - 2 * x0) * cross;
                        y += (a[1] + b[1] - 2 * y0) * cross;
                    }
                    return Math.abs(area) > 1e-12 ? [x0 + x / (3 * area), y0 + y / (3 * area)] : points[k];
                });
            }
            return points;
        }

        // the part of the area that is closest to each point, made smaller by half of the gap on every side
        function voronoi(points, gap) {
            var size = Math.sqrt(width * height / points.length) * 1.3, columns = Math.ceil(width / size) + 1, rows = Math.ceil(height / size) + 1, grid = {};
            points.forEach(function (q, i) {
                var key = Math.floor((q[1] - y0) / size) * columns + Math.floor((q[0] - x0) / size);
                (grid[key] = grid[key] || []).push(i);
            });
            return points.map(function (q, i) {
                var h = gap / 2, cell = [[x0 + h, y0 + h], [x0 + width - h, y0 + h], [x0 + width - h, y0 + height - h], [x0 + h, y0 + height - h]];
                var column = Math.floor((q[0] - x0) / size), row = Math.floor((q[1] - y0) / size);
                for (var ring = 0; ring <= Math.max(columns, rows) && cell.length; ring++) {
                    var far = Math.max.apply(null, cell.map(function (c) { return Math.hypot(c[0] - q[0], c[1] - q[1]); }));
                    if ((ring - 1) * size > 2 * far + gap) {        // no point out there can cut off anything more
                        break;
                    }
                    for (var r = Math.max(0, row - ring); r <= Math.min(rows - 1, row + ring); r++) {
                        var isEdge = Math.abs(r - row) === ring;
                        for (var c = column - ring; c <= column + ring; c += (isEdge || ring === 0) ? 1 : 2 * ring) {
                            (c >= 0 && c < columns && grid[r * columns + c] || []).forEach(cut);
                        }
                    }
                }
                return cell;

                function cut(k) {       // keeps what is closer to q than to the other point
                    var o = points[k], dx = o[0] - q[0], dy = o[1] - q[1], distance = Math.hypot(dx, dy);
                    if (k === i || distance < 1e-9 * side) {
                        return;
                    }
                    var limit = (o[0] * o[0] + o[1] * o[1] - q[0] * q[0] - q[1] * q[1]) / 2 / distance - h, next = [];
                    for (var j = 0; j < cell.length; j++) {
                        var a = cell[j], b = cell[(j + 1) % cell.length];
                        var da = (a[0] * dx + a[1] * dy) / distance - limit, db = (b[0] * dx + b[1] * dy) / distance - limit;
                        if (da <= 0) {
                            next.push(a);
                        }
                        if ((da < 0 && db > 0) || (da > 0 && db < 0)) {
                            next.push([a[0] + (b[0] - a[0]) * da / (da - db), a[1] + (b[1] - a[1]) * da / (da - db)]);
                        }
                    }
                    cell = next;
                }
            });
        }

        function cells() {
            var points = scatter(Number(p.cells), Math.round(p.even / 12)), gap = Math.sqrt(width * height / p.cells) * p.gap / 100, corner = p.round / 200;
            var drawn = 0, thin = n(side * 0.001);
            var out = voronoi(points, gap).map(function (cell, i) {
                if (cell.length < 3) {
                    return '';
                }
                drawn++;
                var d;
                if (corner > 0) {
                    d = cell.map(function (q, k) {
                        var a = cell[(k + cell.length - 1) % cell.length], b = cell[(k + 1) % cell.length];
                        return (k ? ' L' : 'M') + at([q[0] + (a[0] - q[0]) * corner, q[1] + (a[1] - q[1]) * corner]) + ' Q' + at(q) + ' ' +
                            at([q[0] + (b[0] - q[0]) * corner, q[1] + (b[1] - q[1]) * corner]);
                    }).join('') + ' Z';
                } else {
                    d = 'M' + cell.map(at).join(' ') + ' Z';
                }
                var color = colorAt(points[i]);
                // without a gap, a line of the same color closes the hairlines between the cells
                return '<path d="' + d + '" fill="' + color + '"' + (gap === 0 && corner === 0 ? ' stroke="' + color + '" stroke-width="' + thin + '"' : '') + '/>';
            }).join('');
            note = drawn + ' cells';
            return out;
        }

        // ---- triangles between points (Delaunay)

        function triangles() {
            var count = Number(p.points), step = Math.sqrt(width * height / count), points = scatter(count, Math.round(p.even / 12)), i, j;
            points = points.filter(function (q) {       // not close to the edge, which has points of its own
                return Math.min(q[0] - x0, x0 + width - q[0], q[1] - y0, y0 + height - q[1]) > Math.min(step * 0.3, side * 0.1);
            });
            var wide = Math.max(1, Math.round(width / step)), tall = Math.max(1, Math.round(height / step)), loose = 0.5 * (1 - p.even / 100);
            function onEdge(k, pieces) {
                return (k + (k ? (random() - 0.5) * loose : 0)) / pieces;
            }
            for (i = 0; i < wide; i++) {
                points.push([x0 + width * onEdge(i, wide), y0], [x0 + width * (1 - onEdge(i, wide)), y0 + height]);
            }
            for (i = 0; i < tall; i++) {
                points.push([x0 + width, y0 + height * onEdge(i, tall)], [x0, y0 + height * (1 - onEdge(i, tall))]);
            }
            // in units of the area, with three far points around everything
            var big = Math.max(width, height), all = points.map(function (q) { return [(q[0] - x0) / big, (q[1] - y0) / big]; });
            var total = all.length, list = [circled(total, total + 1, total + 2, all.push([-3000, -3000], [3000, -3000], [0, 3000]))];
            function circled(a, b, c) {         // a triangle with the circle through its corners
                var A = all[a], bx = all[b][0] - A[0], by = all[b][1] - A[1], cx = all[c][0] - A[0], cy = all[c][1] - A[1], d = 2 * (bx * cy - by * cx);
                var x = (cy * (bx * bx + by * by) - by * (cx * cx + cy * cy)) / d, y = (bx * (cx * cx + cy * cy) - cx * (bx * bx + by * by)) / d;
                return {k: [a, b, c], x: A[0] + x, y: A[1] + y, r: x * x + y * y, flat: Math.abs(d) < 1e-14};
            }
            for (i = 0; i < total; i++) {
                var edges = {}, kept = [], q = all[i];
                for (j = 0; j < list.length; j++) {
                    var t = list[j], dx = q[0] - t.x, dy = q[1] - t.y;
                    if (t.flat || dx * dx + dy * dy < t.r * (1 - 1e-12)) {
                        [[0, 1], [1, 2], [2, 0]].forEach(function (pair) {
                            var a = t.k[pair[0]], b = t.k[pair[1]];
                            if (edges[b + ' ' + a]) {
                                delete edges[b + ' ' + a];
                            } else {
                                edges[a + ' ' + b] = [a, b];
                            }
                        });
                    } else {
                        kept.push(t);
                    }
                }
                list = kept;
                Object.keys(edges).forEach(function (key) {
                    list.push(circled(edges[key][0], edges[key][1], i));
                });
            }
            var thin = n(side * 0.001), drawn = 0;
            var out = list.map(function (t) {
                if (t.flat || Math.max(t.k[0], t.k[1], t.k[2]) >= total) {
                    return '';
                }
                var three = t.k.map(function (k) { return points[k]; });
                var color = colorAt([(three[0][0] + three[1][0] + three[2][0]) / 3, (three[0][1] + three[1][1] + three[2][1]) / 3]);
                drawn++;
                // a line of the same color closes the hairlines between the triangles
                return '<path d="M' + three.map(at).join(' ') + ' Z" fill="' + color + '" stroke="' + color + '" stroke-width="' + thin + '"/>';
            }).join('');
            note = drawn + ' triangles';
            return '<g stroke-linejoin="round">' + out + '</g>';
        }

        // ---- maze

        function maze() {
            var doors = [], count = 0, size, start, goal, i;        // doors: [cell, cell, wall], a wall that may be opened
            var isRound = (p.form === 'Circle'), spots = [], walls;
            if (isRound) {
                roundCells();
            } else {
                squareCells();
            }
            var around = [];
            for (i = 0; i < count; i++) {
                around.push([]);
            }
            doors.forEach(function (door, k) {
                around[door[0]].push([door[1], k]);
                around[door[1]].push([door[0], k]);
            });

            // from a cell in the maze to one that is not in it yet, until all are: this leaves exactly one way between any two
            var seen = [], open = {}, from = [], active = [start], isLong = (p.style === 'Long and winding');
            seen[start] = true;
            while (active.length) {
                var place = isLong ? active.length - 1 : Math.floor(random() * active.length), cell = active[place];
                var free = around[cell].filter(function (other) { return !seen[other[0]]; });
                if (free.length === 0) {
                    active.splice(place, 1);
                    continue;
                }
                var next = free[Math.floor(random() * free.length)];
                seen[next[0]] = true;
                open[next[1]] = true;
                from[next[0]] = cell;
                active.push(next[0]);
            }
            var way = [goal];
            while (way[way.length - 1] !== start) {
                way.push(from[way[way.length - 1]]);
            }
            note = count + ' cells; the way through passes ' + way.length + ' of them';

            var thick = size * p.wall / 100;
            var out = '<path id="' + macsvg.freeId('mazeWalls', used) + '" d="' + walls(open) + '" fill="none" stroke="' + macsvg.escapeAttribute(colors[0]) +
                '" stroke-width="' + n(thick) + '" stroke-linecap="' + (isRound ? 'round' : 'square') + '"/>';
            if (p.solved) {
                out += '<path id="' + macsvg.freeId('mazeWay', used) + '" d="' + trail(way.reverse()) + '" fill="none" stroke="' +
                    macsvg.escapeAttribute(colors[1]) + '" stroke-width="' + n((size - thick) * 0.35) + '" stroke-linecap="round" stroke-linejoin="round"/>';
            }
            return out;

            function squareCells() {
                size = width / p.across;
                var columns = Number(p.across), rows = Math.max(1, Math.round(height / size));
                if (rows > 200) {
                    rows = 200;
                }
                size = Math.min(size, height / rows);
                var left = x0 + (width - columns * size) / 2, top = y0 + (height - rows * size) / 2, r, c;
                count = columns * rows;
                start = 0;
                goal = count - 1;
                var down = {}, across = {};     // the number of the door to the right of a cell, and below it
                for (r = 0; r < rows; r++) {
                    for (c = 0; c < columns; c++) {
                        spots.push([left + (c + 0.5) * size, top + (r + 0.5) * size]);
                        if (c < columns - 1) {
                            across[r * columns + c] = doors.push([r * columns + c, r * columns + c + 1]) - 1;
                        }
                        if (r < rows - 1) {
                            down[r * columns + c] = doors.push([r * columns + c, (r + 1) * columns + c]) - 1;
                        }
                    }
                }
                spots.before = [spots[0][0], spots[0][1] - size * 0.5];
                spots.after = [spots[goal][0], spots[goal][1] + size * 0.5];
                walls = function (open) {       // walls in one line become one piece
                    var d = [], line, c, r, isWall, begin;
                    for (line = 0; line <= rows; line++) {
                        begin = -1;
                        for (c = 0; c <= columns; c++) {
                            isWall = c < columns && (line === 0 ? c !== 0 : line === rows ? c !== columns - 1 : !open[down[(line - 1) * columns + c]]);
                            if (isWall && begin < 0) {
                                begin = c;
                            } else if (!isWall && begin >= 0) {
                                d.push('M' + at([left + begin * size, top + line * size]) + ' H' + n(left + c * size));
                                begin = -1;
                            }
                        }
                    }
                    for (line = 0; line <= columns; line++) {
                        begin = -1;
                        for (r = 0; r <= rows; r++) {
                            isWall = r < rows && (line === 0 || line === columns || !open[across[r * columns + line - 1]]);
                            if (isWall && begin < 0) {
                                begin = r;
                            } else if (!isWall && begin >= 0) {
                                d.push('M' + at([left + line * size, top + begin * size]) + ' V' + n(top + r * size));
                                begin = -1;
                            }
                        }
                    }
                    return d.join(' ');
                };
            }

            // rings around a cell in the middle; a ring has twice as many cells where they would get too wide
            function roundCells() {
                var rings = Math.max(2, Math.round(p.across / 2)), cx = x0 + width / 2, cy = y0 + height / 2, r, c;
                size = side / 2 / rings;
                var sizes = [1], first = [0], inner = {}, beside = {};
                count = 1;
                spots.push([cx, cy, 0, 0]);
                for (r = 1; r < rings; r++) {
                    var before = sizes[r - 1], ratio = Math.max(1, Math.round(2 * Math.PI * r / before));
                    sizes.push(r === 1 ? 6 : before * Math.min(2, ratio));
                    first.push(count);
                    for (c = 0; c < sizes[r]; c++) {
                        var angle = (c + 0.5) / sizes[r] * 2 * Math.PI;
                        spots.push([cx + (r + 0.5) * size * Math.sin(angle), cy - (r + 0.5) * size * Math.cos(angle), r, angle]);
                        inner[count + c] = doors.push([count + c, first[r - 1] + Math.floor(c * sizes[r - 1] / sizes[r])]) - 1;
                        beside[count + c] = doors.push([count + c, count + (c + 1) % sizes[r]]) - 1;      // clockwise
                    }
                    count += sizes[r];
                }
                start = first[rings - 1];       // from the outside at the top into the middle
                goal = 0;
                var half = spots[start][3];
                spots.before = [cx + rings * size * Math.sin(half), cy - rings * size * Math.cos(half)];
                function on(radius, angle) {
                    return at([cx + radius * Math.sin(angle), cy - radius * Math.cos(angle)]);
                }
                walls = function (open) {
                    var d = [];
                    for (var r = 1; r <= rings; r++) {
                        var pieces = sizes[Math.min(r, rings - 1)], radius = r * size, isWall = [], c;
                        for (c = 0; c < pieces; c++) {
                            isWall.push(r === rings ? c !== 0 : !open[inner[first[r] + c]]);
                        }
                        var gap = isWall.indexOf(false);
                        if (gap < 0) {
                            gap = 0;
                        }
                        var begin = -1;
                        for (var k = 1; k <= pieces; k++) {     // around once, starting behind an opening
                            c = (gap + k) % pieces;
                            if (isWall[c] && begin < 0) {
                                begin = gap + k;
                            }
                            if (begin >= 0 && (!isWall[c] || k === pieces)) {
                                var end = gap + k + (isWall[c] ? 1 : 0), one = 2 * Math.PI / pieces;
                                var middle = (begin + end) / 2;     // in two arcs, so that a long one goes the right way
                                d.push('M' + on(radius, begin * one) + ' A' + at([radius, radius]) + ' 0 0 1 ' + on(radius, middle * one) + ' A' +
                                    at([radius, radius]) + ' 0 0 1 ' + on(radius, end * one));
                                begin = -1;
                            }
                        }
                        if (r < rings) {
                            for (c = 0; c < pieces; c++) {
                                if (!open[beside[first[r] + c]]) {
                                    var angle = (c + 1) / pieces * 2 * Math.PI;
                                    d.push('M' + on(radius, angle) + ' L' + on(radius + size, angle));
                                }
                            }
                        }
                    }
                    return d.join(' ');
                };
            }

            // the way through: straight from cell to cell, or along the rings
            function trail(way) {
                var d = 'M' + at(spots.before) + ' L' + at(spots[way[0]]);
                for (var k = 1; k < way.length; k++) {
                    var a = spots[way[k - 1]], b = spots[way[k]];
                    if (!isRound) {
                        d += ' L' + at(b);
                        continue;
                    }
                    var cx = x0 + width / 2, cy = y0 + height / 2;
                    if (a[2] === b[2]) {
                        d += arc(a[2], a[3], b[3]) + at(b);
                    } else if (Math.min(a[2], b[2]) === 0) {
                        d += ' L' + at(b);
                    } else {        // straight out or in at the angle of the cell farther out, where the opening is
                        var angle = (a[2] > b[2]) ? a[3] : b[3], ring = Math.min(a[2], b[2]) + 0.5;
                        var corner = at([cx + ring * size * Math.sin(angle), cy - ring * size * Math.cos(angle)]);
                        d += (a[2] > b[2]) ? ' L' + corner + arc(b[2], angle, b[3]) + at(b) : arc(a[2], a[3], angle) + corner + ' L' + at(b);
                    }
                }
                return d + (spots.after ? ' L' + at(spots.after) : '');
            }
            function arc(ring, from, to) {
                var turn = ((to - from) % (2 * Math.PI) + 3 * Math.PI) % (2 * Math.PI) - Math.PI, radius = (ring + 0.5) * size;
                return ' A' + at([radius, radius]) + ' 0 0 ' + (turn > 0 ? 1 : 0) + ' ';
            }
        }
    }
});
