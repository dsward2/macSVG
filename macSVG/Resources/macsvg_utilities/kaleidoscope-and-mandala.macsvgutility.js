// Kaleidoscope and Mandala: repeats the user's own drawing around a center. The first part holds the elements themselves and
// the others are <use> elements, so that every later change to the elements shows in all parts.

macsvgUtility({
    name: 'Kaleidoscope and Mandala',
    description: 'Repeats the selected elements, or the whole drawing, around a center. Kaleidoscope cuts a wedge out of them and ' +
        'mirrors it again and again. Mandala turns whole copies, in one or more rings. The first part keeps your elements and the ' +
        'others only show it, so that you can go on drawing there and all parts follow.',
    usesSelection: true,
    preview: true,
    previewPlays: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Kaleidoscope', options: ['Kaleidoscope', 'Mandala']},
        {name: 'mirrors', label: 'Pairs of wedges', type: 'number', default: 6, min: 2, max: 60, slider: [2, 24, 1],
            showIf: {kind: 'Kaleidoscope'}},
        {name: 'aim', label: 'Place of the drawing', type: 'choice', default: 'In the wedge', options: ['In the wedge', 'Where it is now'],
            showIf: {kind: 'Kaleidoscope'}},
        {name: 'depth', label: 'Distance (percent)', type: 'number', default: 28, min: 0, slider: [0, 60, 1],
            showIf: {kind: 'Kaleidoscope', aim: 'In the wedge'}},
        {name: 'tilt', label: 'Turn the drawing (degrees)', type: 'number', default: 0, slider: [0, 360, 1],
            showIf: {kind: 'Kaleidoscope', aim: 'In the wedge'}},
        {name: 'angle', label: 'Wedge direction (degrees)', type: 'number', default: 0, slider: [0, 360, 1],
            showIf: {kind: 'Kaleidoscope', aim: 'Where it is now'}},
        {name: 'edge', label: 'Edge', type: 'choice', default: 'Circle', options: ['Circle', 'Whole page'], showIf: {kind: 'Kaleidoscope'}},
        {name: 'radius', label: 'Radius (percent)', type: 'number', default: 50, min: 1, slider: [5, 100, 1],
            showIf: {kind: 'Kaleidoscope', edge: 'Circle'}},

        {name: 'copies', label: 'Copies in a ring', type: 'number', default: 12, min: 2, max: 120, slider: [2, 36, 1], showIf: {kind: 'Mandala'}},
        {name: 'mirror', label: 'Mirror', type: 'choice', default: 'No', options: ['No', 'Every other copy', 'Each copy on itself'],
            showIf: {kind: 'Mandala'}},
        {name: 'place', label: 'Place of the drawing', type: 'choice', default: 'Above the center',
            options: ['Above the center', 'Where it is now'], showIf: {kind: 'Mandala'}},
        {name: 'distance', label: 'Ring distance (percent)', type: 'number', default: 30, min: 0, slider: [0, 60, 1],
            showIf: {kind: 'Mandala', place: 'Above the center'}},
        {name: 'rings', label: 'Rings', type: 'number', default: 1, min: 1, max: 20, slider: [1, 8, 1], showIf: {kind: 'Mandala'}},
        {name: 'nextRing', label: 'Size of the next ring (percent)', type: 'number', default: 60, min: 1, max: 1000, slider: [10, 200, 5],
            showIf: {kind: 'Mandala'}},
        {name: 'stagger', label: 'Turn every other ring by half a step', type: 'boolean', default: true, showIf: {kind: 'Mandala'}},

        {name: 'centerX', label: 'Center x (percent)', type: 'number', default: 50, slider: [0, 100, 1]},
        {name: 'centerY', label: 'Center y (percent)', type: 'number', default: 50, slider: [0, 100, 1]},
        {name: 'animated', label: 'Turn slowly', type: 'boolean', default: false},
        {name: 'seconds', label: 'Seconds for one turn', type: 'number', default: 20, min: 0.1, slider: [1, 120, 1], showIf: {animated: true}}
    ],

    examples: [
        {title: 'Kaleidoscope',
         drawing: '<rect width="200" height="150" fill="#fff6df"/><circle cx="100" cy="35" r="20" fill="#e4572e"/><rect x="112" y="16" width="34" height="10" rx="3" transform="rotate(25 129 21)" fill="#2e86ab"/><path d="M84 68 L100 50 L116 68 L108 82 L92 82 Z" fill="#59a14f"/>'},
        {title: 'Ten mirrors, whole page', parameters: {mirrors: 10, edge: 'Whole page'},
         drawing: '<rect width="200" height="150" fill="#fff6df"/><circle cx="100" cy="35" r="20" fill="#e4572e"/><rect x="112" y="16" width="34" height="10" rx="3" transform="rotate(25 129 21)" fill="#2e86ab"/><path d="M84 68 L100 50 L116 68 L108 82 L92 82 Z" fill="#59a14f"/>'},
        {title: 'Turning kaleidoscope', parameters: {animated: true, seconds: 12},
         drawing: '<rect width="200" height="150" fill="#fff6df"/><circle cx="100" cy="35" r="20" fill="#e4572e"/><rect x="112" y="16" width="34" height="10" rx="3" transform="rotate(25 129 21)" fill="#2e86ab"/><path d="M84 68 L100 50 L116 68 L108 82 L92 82 Z" fill="#59a14f"/>'},
        {title: 'Mandala', parameters: {kind: 'Mandala'},
         drawing: '<g id="leaf"><path d="M100 20 C78 45 82 70 100 88 C118 70 122 45 100 20Z" fill="#8e44ad"/><circle cx="100" cy="60" r="7" fill="#f39c12"/></g>'},
        {title: 'Mandala with three rings', parameters: {kind: 'Mandala', rings: 3},
         drawing: '<g id="leaf"><path d="M100 20 C78 45 82 70 100 88 C118 70 122 45 100 20Z" fill="#8e44ad"/><circle cx="100" cy="60" r="7" fill="#f39c12"/></g>'}
    ],

    run: function (context) {
        var p = context.parameters, isMandala = (p.kind === 'Mandala');

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = (isMandala ? [['copies', 'Copies in a ring', 2, 120, true], ['rings', 'Rings', 1, 20, true],
            ['nextRing', 'Size of the next ring', 1, 1000]].concat(p.place === 'Above the center' ? [['distance', 'Ring distance', 0, 10000]] : []) :
            [['mirrors', 'Pairs of wedges', 2, 60, true]].concat(p.aim === 'In the wedge' ? [['depth', 'Distance', 0, 10000]] : []).concat(p.edge === 'Circle' ? [['radius', 'Radius', 1, 10000]] : []))
            .concat(p.animated ? [['seconds', 'Seconds for one turn', 0.1, 36000]] : []).filter(function (limit) {
                var value = Number(p[limit[0]]);
                return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
            })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }

        var box = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
        var targets = macsvg.topLevelTargets(context.selectedIds).filter(function (element) {
            return element.getScreenCTM && !element.closest('defs, clipPath, mask, pattern, marker, symbol');
        });
        if (targets.length === 0 || !box) {
            return {message: context.selectedIds.length ? 'The selected elements have no visible shapes.' : 'Draw something first, or select elements.'};
        }

        // ---- measures, in the units of the page

        var page = macsvg.pageBox(), side = Math.min(page[2], page[3]);
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5;
        function n(value, places) {
            return String(Number(value.toFixed(places === undefined ? digits : places)) || 0);
        }
        function matrixText(m) {
            return 'matrix(' + [m.a, m.b, m.c, m.d].map(function (value) { return n(value, 6); }).concat([n(m.e), n(m.f)]).join(' ') + ')';
        }
        function isIdentity(m) {
            return !m || Math.abs(m.a - 1) + Math.abs(m.b) + Math.abs(m.c) + Math.abs(m.d - 1) < 1e-6 && Math.abs(m.e) + Math.abs(m.f) < 1e-6 * side;
        }
        var cx = page[0] + page[2] * (Number(p.centerX) || 0) / 100, cy = page[1] + page[3] * (Number(p.centerY) || 0) / 100;
        var center = n(cx) + ' ' + n(cy);
        var middleX = box.x + box.width / 2, middleY = box.y + box.height / 2;

        function turned(angle) {
            angle = (angle % 360 + 360) % 360;
            return (angle < 1e-6 || angle > 360 - 1e-6) ? '' : 'rotate(' + n(angle, 4) + ' ' + center + ')';
        }
        // in the line through the center with this direction, clockwise from the top
        function mirrored(angle) {
            var a = 2 * angle * Math.PI / 180, cos = Math.cos(a), sin = Math.sin(a);
            return matrixText({a: -cos, b: -sin, c: -sin, d: cos, e: cx + cos * cx + sin * cy, f: cy + sin * cx - cos * cy});
        }
        function joined(list) {
            return list.filter(Boolean).join(' ');
        }

        // ---- the elements themselves; if they share a parent, the new group goes there, so that they inherit the same style

        var serializer = new XMLSerializer(), parent = targets[0].parentNode;
        var together = targets.every(function (element) { return element.parentNode === parent; });
        var toRoot = together ? macsvg.parentToRoot(targets[0]) : null;
        var texts = targets.map(function (element) {
            var text = serializer.serializeToString(element).replace(/\s+macsvgid="[^"]*"/g, '')
                .replace(/\s+xmlns="http:\/\/www\.w3\.org\/2000\/svg"/g, '');
            var matrix = macsvg.parentToRoot(element);
            return isIdentity(matrix) ? text : '<g transform="' + matrixText(matrix) + '">' + text + '</g>';
        });
        var content = texts.join('');

        // ---- the first part, and the transforms of the others

        var name = isMandala ? 'mandala' : 'kaleidoscope', id = macsvg.freeId(name), tile = macsvg.freeId(name + 'Tile');
        var turning = p.animated ? '<animateTransform attributeName="transform" type="rotate" from="0 ' + center + '" to="360 ' + center +
            '" dur="' + n(Number(p.seconds), 3) + 's" repeatCount="indefinite"/>' : '';
        var first, others = [], i, parts, hint = '';
        if (isMandala) {
            if (p.place === 'Above the center') {
                content = '<g transform="translate(' + n(cx - middleX) + ' ' + n(cy - side * p.distance / 100 - middleY) + ')">' + content + '</g>';
                middleX = cx;
                middleY = cy - side * p.distance / 100;
            }
            var own = Math.hypot(middleX - cx, middleY - cy) < 1e-6 * side ? 0 : Math.atan2(middleX - cx, cy - middleY) * 180 / Math.PI;
            first = '<g id="' + tile + '">' + content + '</g>';
            parts = p.rings * p.copies * (p.mirror === 'Each copy on itself' ? 2 : 1);
            if (parts > 1000) {
                return {message: 'That would be ' + parts + ' copies. Use fewer rings or fewer copies, at most 1000 in all.'};
            }
            for (var ring = 0; ring < p.rings; ring++) {
                var size = Math.pow(p.nextRing / 100, ring), step = 360 / p.copies;
                var scaled = (Math.abs(size - 1) < 1e-9) ? '' : matrixText({a: size, b: 0, c: 0, d: size, e: cx - size * cx, f: cy - size * cy});
                for (i = 0; i < p.copies; i++) {
                    var turn = turned(i * step + (p.stagger && ring % 2 ? step / 2 : 0));
                    var both = (p.mirror === 'Each copy on itself'), flip = (p.mirror === 'Every other copy' && i % 2 === 1);
                    (both ? [false, true] : [flip]).forEach(function (isMirrored) {
                        others.push(joined([scaled, turn, isMirrored ? mirrored(own) : '']));
                    });
                }
            }
            others.shift();         // that is the first part
        } else {
            var isMoved = (p.aim === 'In the wedge'), wedge = 180 / p.mirrors, direction = isMoved ? 0 : Number(p.angle) || 0;
            // the farthest corner of the page, for a wedge that reaches over it
            var far = Math.hypot(Math.max(cx - page[0], page[0] + page[2] - cx), Math.max(cy - page[1], page[1] + page[3] - cy));
            var radius = (p.edge === 'Circle') ? side * p.radius / 100 : far * 1.01;
            // both sides are moved outward a little, so that no thin lines show between the wedges
            var extra = side * 0.0015;
            var sides = [-1, 1].map(function (s) {
                var a = (direction + s * wedge / 2) * Math.PI / 180, dx = s * extra * Math.cos(a), dy = s * extra * Math.sin(a);
                return {start: n(cx + dx) + ' ' + n(cy + dy), end: n(cx + dx + radius * Math.sin(a)) + ' ' + n(cy + dy - radius * Math.cos(a))};
            });
            var clip = macsvg.freeId('kaleidoscopeWedge');
            if (isMoved) {
                moveIntoWedge();
            } else if (turning) {
                content = '<g>' + content + turning + '</g>';
            }
            if (!isMoved && !p.animated && !isInWedge(boxesOf(targets), 0, 0)) {
                hint = ' The wedge does not reach your drawing: change its direction or the radius, or choose In the wedge.';
            }
            first = '<defs><clipPath id="' + clip + '"><path d="M' + sides[0].start + ' L' + sides[0].end + ' A' + n(radius) + ' ' + n(radius) + ' 0 0 1 ' +
                sides[1].end + ' L' + sides[1].start + ' Z"/></clipPath></defs><g id="' + tile + '" clip-path="url(#' + clip + ')">' +
                '<g style="isolation:isolate">' +
                content + '</g></g>';     // as one layer, or the shapes at the back shine through along the edges
            parts = 2 * p.mirrors;
            for (i = 1; i < parts; i++) {
                others.push(joined([turned(i * wedge), (i % 2) ? mirrored(direction) : '']));
            }
        }

        var inside = first + others.map(function (transform) {
            return '<use href="#' + tile + '"' + (transform ? ' transform="' + transform + '"' : '') + '/>';
        }).join('') + (isMandala ? turning : '');
        if (!isIdentity(toRoot)) {      // back to the units of the parent
            // the animation replaces the transform of the group that it is in, so it needs one of its own
            inside = '<g transform="' + matrixText(toRoot.inverse()) + '">' + (isMandala && turning ? '<g>' + inside + '</g>' : inside) + '</g>';
        }
        var last = targets[targets.length - 1];
        return result();

        // The drawing goes to the middle of the wedge, except what covers the page, such as a background, which stays.
        function moveIntoWedge() {
            var edge = side * 0.01, stays = targets.map(function (element) {
                var own = macsvg.contentBounds(context.svg, {onlyIds: [element.getAttribute('macsvgid')]});
                return !own || (own.x <= page[0] + edge && own.y <= page[1] + edge && own.x + own.width >= page[0] + page[2] - edge &&
                    own.y + own.height >= page[1] + page[3] - edge);
            });
            var moved = targets.filter(function (element, k) { return !stays[k]; });
            // with Whole page what stays must reach from the center to the corners of the page, also where the wedge looks
            var above = cy - page[1], grow = (p.edge !== 'Circle' && above > side * 0.05) ? Math.max(1, radius / above * 1.03) : 1;
            function grown(text) {
                return (grow === 1) ? text : '<g transform="' + matrixText({a: grow, b: 0, c: 0, d: grow, e: cx - grow * cx, f: cy - grow * cy}) + '">' + text + '</g>';
            }
            var bounds = moved.length ? macsvg.contentBounds(context.svg, {onlyIds: moved.map(macsvg.targetOf)}) : null;
            if (!bounds) {          // a full page: another part of it shows when it is turned
                content = (Number(p.tilt) ? '<g transform="rotate(' + n(Number(p.tilt), 4) + ' ' + center + ')">' : '<g>') +
                    (turning ? '<g>' + grown(content) + turning + '</g>' : grown(content)) + '</g>';
                return;
            }
            var x = bounds.x + bounds.width / 2, y = bounds.y + bounds.height / 2;
            var boxes = boxesOf(moved), target = cy - side * p.depth / 100;
            if (!isInWedge(boxes, cx - x, target - y)) {        // a gap is in the middle: take the closest element
                var nearest = boxes.map(function (b) { return [b.x + b.width / 2, b.y + b.height / 2]; }).sort(function (a, b) {
                    return Math.hypot(a[0] - x, a[1] - y) - Math.hypot(b[0] - x, b[1] - y);
                })[0];
                x = nearest[0];
                y = nearest[1];
            }
            var own = n(x) + ' ' + n(y);
            var place = 'translate(' + n(cx - x) + ' ' + n(target - y) + ')' +
                (Number(p.tilt) ? ' rotate(' + n(Number(p.tilt), 4) + ' ' + own + ')' : '');
            // it turns around its own middle, so that it stays in the wedge
            var turnsHere = turning.split('0 ' + center).join('0 ' + own);
            content = '';
            for (var k = 0; k < targets.length; k++) {
                if (stays[k]) {
                    content += grown(texts[k]);
                    continue;
                }
                var run = '';
                for (; k < targets.length && !stays[k]; k++) {
                    run += texts[k];
                }
                k--;
                content += '<g transform="' + place + '">' + (turning ? '<g>' + run + turnsHere + '</g>' : run) + '</g>';
            }
        }

        // whether a part of the drawing may show: a point of the wedge is inside the box around an element
        function isInWedge(boxes, dx, dy) {
            for (var ring = 0; ring <= 40; ring++) {
                for (var ray = -6; ray <= 6; ray++) {
                    var a = (direction + wedge / 2 * ray / 6) * Math.PI / 180;
                    var x = cx + radius * ring / 40 * Math.sin(a) - dx, y = cy - radius * ring / 40 * Math.cos(a) - dy;
                    if (boxes.some(function (b) { return x >= b.x && x <= b.x + b.width && y >= b.y && y <= b.y + b.height; })) {
                        return true;
                    }
                }
            }
            return false;
        }

        function boxesOf(elements) {
            return elements.map(function (element) {
                return macsvg.contentBounds(context.svg, {onlyIds: [element.getAttribute('macsvgid')]});
            }).filter(Boolean);
        }

        function result() { return {
            add: [{parent: together ? macsvg.targetOf(parent) : 'root', before: together ? macsvg.targetOf(last) : undefined,
                svg: '<g id="' + id + '">' + inside + '</g>'}],
            delete: targets.map(macsvg.targetOf),
            message: 'Made ' + id + ' with ' + parts + ' parts. Your elements are in ' + tile + '; what you change there shows in all parts.' +
                hint + (p.animated ? ' Turn on Animate in the timeline to see it turn.' : '')
        }; }
    }
});
