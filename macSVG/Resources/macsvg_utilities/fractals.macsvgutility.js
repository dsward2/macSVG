// Fractals: Koch snowflakes, the dragon curve, the Hilbert curve, Sierpinski's triangle and carpet, and branching trees.

macsvgUtility({
    name: 'Fractals',
    description: 'Draws a fractal, a shape made of smaller copies of itself: a Koch snowflake, a dragon or Hilbert curve, a Sierpinski ' +
        'triangle or carpet, or a branching tree. Each step adds finer detail and makes the path several times longer. The result is ' +
        'fitted to the page; sizes and places are in percent of it.',
    usesSelection: false,
    preview: true,
    parameters: [
        {name: 'kind', label: 'Fractal', type: 'choice', default: 'Koch snowflake',
            options: ['Koch snowflake', 'Dragon curve', 'Hilbert curve', 'Sierpinski triangle', 'Sierpinski carpet', 'Tree']},

        {name: 'kochSteps', label: 'Steps', type: 'number', default: 4, min: 0, max: 7, slider: [0, 7, 1], showIf: {kind: 'Koch snowflake'}},
        {name: 'start', label: 'Starts as', type: 'choice', default: 'Triangle', options: ['Triangle', 'Square', 'Hexagon', 'Line'],
            showIf: {kind: 'Koch snowflake'}},
        {name: 'side', label: 'Points go', type: 'choice', default: 'Outward', options: ['Outward', 'Inward'], showIf: {kind: 'Koch snowflake'}},
        {name: 'dragonSteps', label: 'Steps', type: 'number', default: 10, min: 0, max: 14, slider: [0, 14, 1], showIf: {kind: 'Dragon curve'}},
        {name: 'hilbertSteps', label: 'Steps', type: 'number', default: 4, min: 1, max: 7, slider: [1, 7, 1], showIf: {kind: 'Hilbert curve'}},
        {name: 'round', label: 'Round corners (percent)', type: 'number', default: 50, min: 0, max: 100, slider: [0, 100, 5],
            showIf: {kind: ['Dragon curve', 'Hilbert curve']}},
        {name: 'triangleSteps', label: 'Steps', type: 'number', default: 5, min: 0, max: 8, slider: [0, 8, 1], showIf: {kind: 'Sierpinski triangle'}},
        {name: 'carpetSteps', label: 'Steps', type: 'number', default: 3, min: 0, max: 4, slider: [0, 4, 1], showIf: {kind: 'Sierpinski carpet'}},

        {name: 'treeSteps', label: 'Steps', type: 'number', default: 8, min: 1, max: 14, slider: [1, 12, 1], showIf: {kind: 'Tree'}},
        {name: 'branches', label: 'Branches at each fork', type: 'number', default: 2, min: 1, max: 5, slider: [1, 5, 1], showIf: {kind: 'Tree'}},
        {name: 'spread', label: 'Spread of a fork (degrees)', type: 'number', default: 50, slider: [0, 180, 1], showIf: {kind: 'Tree'}},
        {name: 'shrink', label: 'Next branch length (percent)', type: 'number', default: 78, min: 10, max: 120, slider: [40, 95, 1],
            showIf: {kind: 'Tree'}},
        {name: 'trunk', label: 'Trunk width (percent)', type: 'number', default: 14, min: 0.1, slider: [1, 50, 1], showIf: {kind: 'Tree'}},
        {name: 'irregular', label: 'Irregular (percent)', type: 'number', default: 30, min: 0, max: 100, slider: [0, 100, 5], showIf: {kind: 'Tree'}},
        {name: 'seed', label: 'Seed', type: 'number', default: 1, slider: [1, 100, 1], showIf: {kind: 'Tree'}},
        {name: 'leaf', label: 'Leaf size (percent)', type: 'number', default: 160, min: 0, slider: [0, 300, 10], showIf: {kind: 'Tree'}},

        {name: 'size', label: 'Size (percent)', type: 'number', default: 85, min: 0.1, slider: [5, 150, 1]},
        {name: 'turn', label: 'Turn (degrees)', type: 'number', default: 0, slider: [-180, 180, 1]},
        {name: 'centerX', label: 'Center x (percent)', type: 'number', default: 50, slider: [0, 100, 1]},
        {name: 'centerY', label: 'Center y (percent)', type: 'number', default: 50, slider: [0, 100, 1]},

        {name: 'fill', label: 'Fill color (or none)', type: 'string', default: '#cfe6f7',
            showIf: {kind: ['Koch snowflake', 'Sierpinski triangle', 'Sierpinski carpet']}},
        {name: 'line', label: 'Line color (or none)', type: 'string', default: '#1f5fa8',
            showIf: {kind: ['Koch snowflake', 'Dragon curve', 'Hilbert curve', 'Sierpinski triangle', 'Sierpinski carpet']}},
        {name: 'lineWidth', label: 'Line width (percent)', type: 'number', default: 0.3, min: 0, slider: [0, 5, 0.1],
            showIf: {kind: ['Koch snowflake', 'Dragon curve', 'Hilbert curve', 'Sierpinski triangle', 'Sierpinski carpet']}},
        {name: 'trunkColor', label: 'Trunk color', type: 'string', default: '#5b3a21', showIf: {kind: 'Tree'}},
        {name: 'twigColor', label: 'Twig color', type: 'string', default: '#7a8f3a', showIf: {kind: 'Tree'}},
        {name: 'leafColor', label: 'Leaf color', type: 'string', default: '#4f9a3c', showIf: {kind: 'Tree'}}
    ],

    examples: [
        {title: 'Koch snowflake'},
        {title: 'Koch, from a square', parameters: {start: 'Square', kochSteps: 3, fill: '#fde68a', line: '#b45309'}},
        {title: 'Dragon curve', parameters: {kind: 'Dragon curve', lineWidth: 0.6}},
        {title: 'Hilbert curve', parameters: {kind: 'Hilbert curve', lineWidth: 0.8}},
        {title: 'Sierpinski triangle', parameters: {kind: 'Sierpinski triangle', line: 'none', fill: '#1f5fa8'}},
        {title: 'Sierpinski carpet', parameters: {kind: 'Sierpinski carpet', line: 'none', fill: '#8a2be2', turn: 15}},
        {title: 'Tree', parameters: {kind: 'Tree'}},
        {title: 'Regular tree without leaves', parameters: {kind: 'Tree', irregular: 0, leaf: 0, treeSteps: 9}}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind, isTree = (kind === 'Tree'), isCurve = (kind === 'Dragon curve' || kind === 'Hilbert curve');
        var LIMIT = 20000;

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = {
            'Koch snowflake': [['kochSteps', 'Steps', 0, 7, true]],
            'Dragon curve': [['dragonSteps', 'Steps', 0, 14, true], ['round', 'Round corners', 0, 100]],
            'Hilbert curve': [['hilbertSteps', 'Steps', 1, 7, true], ['round', 'Round corners', 0, 100]],
            'Sierpinski triangle': [['triangleSteps', 'Steps', 0, 8, true]],
            'Sierpinski carpet': [['carpetSteps', 'Steps', 0, 4, true]],
            'Tree': [['treeSteps', 'Steps', 1, 14, true], ['branches', 'Branches at each fork', 1, 5, true], ['spread', 'Spread of a fork', -360, 360],
                ['shrink', 'Next branch length', 10, 120], ['trunk', 'Trunk width', 0.1, 1000], ['irregular', 'Irregular', 0, 100],
                ['seed', 'Seed', -1e9, 1e9], ['leaf', 'Leaf size', 0, 10000]]
        }[kind].concat(isTree ? [] : [['lineWidth', 'Line width', 0, 100]], [['size', 'Size', 0.1, 10000], ['turn', 'Turn', -1e6, 1e6],
            ['centerX', 'Center x', -1000, 1000], ['centerY', 'Center y', -1000, 1000]]).filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var colors = (isTree ? ['trunkColor', 'twigColor', 'leafColor'] : isCurve ? ['line'] : ['fill', 'line']).map(function (name) {
            return String(p[name]).trim() || 'none';
        });
        var wrongColor = colors.filter(function (text) { return text !== 'none' && !macsvg.isColor(text); })[0];
        if (wrongColor !== undefined) {
            return {message: '"' + wrongColor + '" is not a color.'};
        }

        // ---- the points, y is down; lines: lists of points, each [closed, point, point, ...]

        var lines = [], branches = [], leaves = [], note;
        if (kind === 'Koch snowflake') {
            koch();
        } else if (kind === 'Dragon curve') {
            dragon();
        } else if (kind === 'Hilbert curve') {
            hilbert();
        } else if (kind === 'Sierpinski triangle') {
            var height = Math.sqrt(3) / 2;
            triangle([0, 0], 1, p.triangleSteps);
            note = lines.length + ' triangles';
        } else if (kind === 'Sierpinski carpet') {
            square(0, 0, 1, p.carpetSteps);
            note = lines.length + ' squares';
        } else {
            var count = 0;
            for (var level = 0; level <= p.treeSteps; level++) {
                count += Math.pow(p.branches, level);
            }
            if (count > LIMIT) {
                return {message: 'That would be ' + count + ' branches. Use fewer steps or fewer branches at each fork, for at most ' + LIMIT + '.'};
            }
            tree();
            note = count + ' branches';
        }

        function koch() {
            var corners = {'Triangle': 3, 'Square': 4, 'Hexagon': 6}[p.start], points = [], i;
            if (corners) {
                for (i = 0; i < corners; i++) {
                    var angle = 2 * Math.PI * (i + (corners === 4 ? 0.5 : 0)) / corners;
                    points.push([Math.sin(angle), -Math.cos(angle)]);
                }
                points.push(points[0]);
            } else {
                points = [[-1, 0], [1, 0]];
            }
            var way = (p.side === 'Outward') ? 1 : -1, height = way * Math.sqrt(3) / 6;
            for (var step = 0; step < p.kochSteps; step++) {
                var next = [points[0]];
                for (i = 1; i < points.length; i++) {
                    var a = points[i - 1], b = points[i], dx = b[0] - a[0], dy = b[1] - a[1];
                    next.push([a[0] + dx / 3, a[1] + dy / 3], [a[0] + dx / 2 + dy * height, a[1] + dy / 2 - dx * height],
                        [a[0] + 2 * dx / 3, a[1] + 2 * dy / 3], b);
                }
                points = next;
            }
            note = (points.length - 1) + ' lines';
            if (corners) {
                points.pop();
            }
            lines.push([!!corners].concat(points));
        }

        function dragon() {     // the turns of a strip of paper that is folded in half again and again
            var x = 0, y = 0, dx = 1, dy = 0, points = [[0, 0]], count = Math.pow(2, p.dragonSteps);
            for (var i = 1; i <= count; i++) {
                x += dx;
                y += dy;
                points.push([x, y]);
                var isRight = (((i & -i) << 1) & i) !== 0, oldX = dx;
                dx = isRight ? -dy : dy;
                dy = isRight ? oldX : -oldX;
            }
            lines.push([false].concat(points));
            note = count + ' lines';
        }

        function hilbert() {
            var side = Math.pow(2, p.hilbertSteps), points = [];
            for (var i = 0; i < side * side; i++) {
                var x = 0, y = 0, t = i;
                for (var s = 1; s < side; s *= 2) {
                    var rx = 1 & (t / 2), ry = 1 & (t ^ rx);
                    if (ry === 0) {
                        if (rx === 1) {
                            x = s - 1 - x;
                            y = s - 1 - y;
                        }
                        var swap = x;
                        x = y;
                        y = swap;
                    }
                    x += s * rx;
                    y += s * ry;
                    t = Math.floor(t / 4);
                }
                points.push([x, y]);
            }
            lines.push([false].concat(points));
            note = (points.length - 1) + ' lines';
        }

        function triangle(top, side, steps) {
            if (steps === 0) {
                lines.push([true, top, [top[0] + side / 2, top[1] + side * height], [top[0] - side / 2, top[1] + side * height]]);
                return;
            }
            triangle(top, side / 2, steps - 1);
            triangle([top[0] + side / 4, top[1] + side / 2 * height], side / 2, steps - 1);
            triangle([top[0] - side / 4, top[1] + side / 2 * height], side / 2, steps - 1);
        }

        function square(x, y, side, steps) {
            if (steps === 0) {
                lines.push([true, [x, y], [x + side, y], [x + side, y + side], [x, y + side]]);
                return;
            }
            for (var i = 0; i < 9; i++) {
                if (i !== 4) {
                    square(x + side / 3 * (i % 3), y + side / 3 * Math.floor(i / 3), side / 3, steps - 1);
                }
            }
        }

        function tree() {
            var state = Math.round(p.seed * 1000) ^ 0x5bd1e995, wild = p.irregular / 100;
            function random() {     // from -1 to 1, always the same for the same seed
                state = (state + 0x6d2b79f5) | 0;
                var t = Math.imul(state ^ (state >>> 15), 1 | state);
                t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
                return ((t ^ (t >>> 14)) >>> 0) / 2147483648 - 1;
            }
            function grow(from, angle, length, level) {
                var to = [from[0] + length * Math.sin(angle), from[1] - length * Math.cos(angle)];
                (branches[level] = branches[level] || []).push([from, to]);
                if (level === p.treeSteps) {
                    leaves.push([to, angle]);
                    return;
                }
                for (var i = 0; i < p.branches; i++) {
                    var place = (p.branches === 1) ? 0 : i / (p.branches - 1) - 0.5;
                    grow(to, angle + (p.spread * place + random() * wild * 30) * Math.PI / 180,
                        length * p.shrink / 100 * (1 + random() * wild * 0.4), level + 1);
                }
            }
            grow([0, 0], 0, 1, 0);
        }

        // ---- turned and fitted to the page

        var turn = p.turn * Math.PI / 180, cos = Math.cos(turn), sin = Math.sin(turn), bounds = [Infinity, Infinity, -Infinity, -Infinity];
        function turned(q) {
            return [q[0] * cos - q[1] * sin, q[0] * sin + q[1] * cos];
        }
        function include(q) {
            q = turned(q);
            bounds = [Math.min(bounds[0], q[0]), Math.min(bounds[1], q[1]), Math.max(bounds[2], q[0]), Math.max(bounds[3], q[1])];
        }
        lines.forEach(function (line) { line.slice(1).forEach(include); });
        branches.forEach(function (list) { list.forEach(function (branch) { branch.forEach(include); }); });
        var page = macsvg.pageBox(), side = Math.min(page[2], page[3]), width = bounds[2] - bounds[0], tall = bounds[3] - bounds[1];
        var scale = p.size / 100 * Math.min(width > 1e-9 ? page[2] / width : Infinity, tall > 1e-9 ? page[3] / tall : Infinity);
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5;
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function at(q) {
            q = turned(q);
            return n(page[0] + page[2] * p.centerX / 100 + (q[0] - (bounds[0] + bounds[2]) / 2) * scale) + ',' +
                n(page[1] + page[3] * p.centerY / 100 + (q[1] - (bounds[1] + bounds[3]) / 2) * scale);
        }
        function between(a, b, share) {
            return [a[0] + (b[0] - a[0]) * share, a[1] + (b[1] - a[1]) * share];
        }

        // ---- the elements

        var id = macsvg.freeId({'Koch snowflake': 'snowflake', 'Dragon curve': 'dragonCurve', 'Hilbert curve': 'hilbertCurve',
            'Sierpinski triangle': 'sierpinskiTriangle', 'Sierpinski carpet': 'sierpinskiCarpet', 'Tree': 'tree'}[kind]), element;
        if (isTree) {
            var trunk = parts(colors[0]), twig = parts(colors[1]), steps = Number(p.treeSteps);
            // the size of a leaf follows the twigs, but leaves of a tree with many steps do not get too small to see
            var leafLength = scale * Math.max(Math.pow(p.shrink / 100, steps), 0.12) * 0.5 * p.leaf / 100;
            element = '<g id="' + id + '" fill="none" stroke-linecap="round">' + branches.map(function (list, level) {
                return '<path d="' + list.map(function (branch) { return 'M' + at(branch[0]) + ' L' + at(branch[1]); }).join(' ') + '" stroke="' +
                    macsvg.escapeAttribute(mixed(steps ? level / steps : 0)) + '" stroke-width="' +
                    n(scale * p.trunk / 100 * Math.pow(Math.min(0.9, p.shrink / 100) * 0.88, level)) + '"/>';
            }).join('') + (p.leaf > 0 && colors[2] !== 'none' ? '<path d="' + leaves.map(function (leaf) {
                var u = [Math.sin(leaf[1]) * leafLength / scale, -Math.cos(leaf[1]) * leafLength / scale], q = leaf[0];
                function spot(along, aside) {
                    return at([q[0] + u[0] * along - u[1] * aside, q[1] + u[1] * along + u[0] * aside]);
                }
                return 'M' + at(q) + ' Q' + spot(0.45, 0.6) + ' ' + spot(1, 0) + ' Q' + spot(0.45, -0.6) + ' ' + at(q) + ' Z';
            }).join(' ') + '" fill="' + macsvg.escapeAttribute(colors[2]) + '"/>' : '') + '</g>';
        } else {
            var corner = p.round / 200;
            var d = lines.map(function (line) {
                var points = line.slice(1);
                if (!isCurve || corner === 0) {
                    return 'M' + points.map(at).join(' ') + (line[0] ? ' Z' : '');
                }
                return 'M' + at(points[0]) + points.slice(1, -1).map(function (q, i) {
                    return ' L' + at(between(q, points[i], corner)) + ' Q' + at(q) + ' ' + at(between(q, points[i + 2], corner));
                }).join('') + ' L' + at(points[points.length - 1]);
            }).join(' ');
            element = '<path id="' + id + '" d="' + d + '" fill="' + macsvg.escapeAttribute(isCurve || p.start === 'Line' && kind === 'Koch snowflake' ?
                'none' : colors[0]) + '" stroke="' + macsvg.escapeAttribute(colors[colors.length - 1]) + '" stroke-width="' + n(side * p.lineWidth / 100) +
                '" stroke-linejoin="' + (isCurve ? 'round' : 'miter') + '"' + (isCurve ? ' stroke-linecap="round"' : '') + '/>';
        }
        return {
            add: [{parent: 'root', svg: element}],
            message: 'Added ' + id + ' with ' + note + ' (' + Math.ceil(element.length / 1024) + ' KB).'
        };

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
        function mixed(share) {
            if (share === 0 || share === 1 || !trunk || !twig) {
                return (share === 0) ? colors[0] : colors[1];
            }
            return '#' + trunk.map(function (value, j) {
                var one = Math.round(value + (twig[j] - value) * share);
                return (one < 16 ? '0' : '') + one.toString(16);
            }).join('');
        }
    }
});
