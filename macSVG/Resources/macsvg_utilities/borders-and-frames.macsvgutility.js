// Borders and Frames: repeats a small drawing of the user's own or a ready-made one along the edges of the page, or draws a
// continuous border of waves, zigzags, scallops or Greek keys. Everything is fitted so that it meets at the corners.

macsvgUtility({
    name: 'Borders and Frames',
    description: 'Draws a border around the page from one design: your selected elements, repeated, or dots, hearts, leaves, waves, ' +
        'scallops, a Greek key and others. The distances are adjusted a little so that whole pieces fit on every side. Sizes are in ' +
        'percent of the page. Repeated pieces all show the first one, so that a change to it shows everywhere.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'design', label: 'Design', type: 'choice', default: 'Diamonds', options: ['Selected elements', 'Dots', 'Diamonds', 'Stars',
            'Hearts', 'Leaves', 'Flowers', 'Waves', 'Zigzag', 'Scallops', 'Battlement', 'Greek key', 'Lines']},
        {name: 'where', label: 'Where', type: 'choice', default: 'All around', options: ['All around', 'Top and bottom', 'Left and right']},
        {name: 'margin', label: 'Edge distance (percent)', type: 'number', default: 4, slider: [0, 30, 0.5]},
        {name: 'size', label: 'Width of the border (percent)', type: 'number', default: 7, min: 0.1, slider: [1, 30, 0.5]},
        {name: 'spacing', label: 'Space between (percent)', type: 'number', default: 40, min: -90, slider: [-50, 300, 5],
            showIf: {design: ['Selected elements', 'Dots', 'Diamonds', 'Stars', 'Hearts', 'Leaves', 'Flowers']}},
        {name: 'turn', label: 'Turn with the side', type: 'boolean', default: true,
            showIf: {design: ['Selected elements', 'Diamonds', 'Stars', 'Hearts', 'Leaves', 'Flowers']}},
        {name: 'corner', label: 'Corners', type: 'choice', default: 'Diagonal', options: ['Diagonal', 'Same as the sides', 'Empty'],
            showIf: {design: ['Selected elements', 'Dots', 'Diamonds', 'Stars', 'Hearts', 'Leaves', 'Flowers']}},
        {name: 'stretch', label: 'Length of one piece (percent)', type: 'number', default: 100, min: 10, slider: [30, 400, 5],
            showIf: {design: ['Waves', 'Zigzag', 'Battlement', 'Greek key']}},
        {name: 'lineWidth', label: 'Line width (percent)', type: 'number', default: 15, min: 0.1, slider: [1, 60, 1],
            showIf: {design: ['Waves', 'Zigzag', 'Scallops', 'Battlement', 'Greek key', 'Lines']}},
        {name: 'color', label: 'Color', type: 'string', default: '#1f5fa8',
            showIf: {design: ['Dots', 'Diamonds', 'Stars', 'Hearts', 'Leaves', 'Flowers', 'Waves', 'Zigzag', 'Scallops', 'Battlement', 'Greek key', 'Lines']}},
        {name: 'second', label: 'Color of every other one', type: 'string', default: '#f2b233',
            showIf: {design: ['Dots', 'Diamonds', 'Stars', 'Hearts', 'Leaves', 'Flowers']}},
        {name: 'edges', label: 'Thin lines on both sides', type: 'boolean', default: false,
            showIf: {design: ['Selected elements', 'Dots', 'Diamonds', 'Stars', 'Hearts', 'Leaves', 'Flowers', 'Waves', 'Zigzag', 'Scallops',
                'Battlement', 'Greek key']}},
        {name: 'edgeColor', label: 'Color of the thin lines', type: 'string', default: '#1f5fa8', showIf: {edges: true}}
    ],

    examples: [
        {title: 'Diamonds'},
        {title: 'Hearts', parameters: {design: 'Hearts', color: '#dc2626', second: '#fda4af'}},
        {title: 'Leaves', parameters: {design: 'Leaves', color: '#2f855a', second: '#9ae6b4'}},
        {title: 'Greek key with edges', parameters: {design: 'Greek key', edges: true, size: 9}},
        {title: 'Scallops, top and bottom', parameters: {design: 'Scallops', where: 'Top and bottom'}},
        {title: 'Waves', parameters: {design: 'Waves'}},
        {title: 'Your own design', parameters: {design: 'Selected elements', size: 14},
         drawing: '<g id="leaf"><path d="M100 20 C78 45 82 70 100 88 C118 70 122 45 100 20Z" fill="#8e44ad"/><circle cx="100" cy="60" r="7" fill="#f39c12"/></g>'}
    ],

    run: function (context) {
        var p = context.parameters, design = p.design, isOwn = (design === 'Selected elements');
        // width of a piece compared with the width of the border, and how long one piece of a continuous border is
        var PIECES = {'Dots': 1, 'Diamonds': 0.7, 'Stars': 1, 'Hearts': 1, 'Leaves': 0.6, 'Flowers': 1};
        var LENGTHS = {'Waves': 2.5, 'Zigzag': 1.2, 'Battlement': 1.4, 'Greek key': 1.2};
        var isRepeated = isOwn || !!PIECES[design], hasEdges = p.edges && design !== 'Lines';

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value
        var wrong = [['margin', 'Edge distance', -100, 100], ['size', 'Width of the border', 0.1, 100]].concat(
            isRepeated ? [['spacing', 'Space between', -90, 10000]] : [['lineWidth', 'Line width', 0.1, 1000]],
            LENGTHS[design] ? [['stretch', 'Length of one piece', 10, 10000]] : []).filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]);
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var color = String(p.color).trim(), second = String(p.second).trim() || color, edgeColor = String(p.edgeColor).trim();
        var wrongColor = [].concat(isOwn ? [] : [color], isRepeated && !isOwn ? [second] : [], hasEdges ? [edgeColor] : []).filter(function (text) {
            return !macsvg.isColor(text);
        })[0];
        if (wrongColor !== undefined) {
            return {message: '"' + wrongColor + '" is not a color.'};
        }

        // ---- measures, in the units of the page

        var page = macsvg.pageBox(), side = Math.min(page[2], page[3]), size = side * p.size / 100;
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5;
        function n(value, places) {
            return String(Number(value.toFixed(places === undefined ? digits : places)) || 0);
        }
        function at(x, y) {
            return n(x) + ',' + n(y);
        }
        function quoted(name, value) {
            return ' ' + name + '="' + macsvg.escapeAttribute(value) + '"';
        }
        // the page made smaller on all sides: [left, top, right, bottom]
        function inset(distance) {
            return [page[0] + distance, page[1] + distance, page[0] + page[2] - distance, page[1] + page[3] - distance];
        }
        var margin = side * p.margin / 100, whole = inset(margin + size);
        if (whole[2] - whole[0] < size || whole[3] - whole[1] < size) {
            return {message: 'The border does not fit on the page. Make it narrower or move it closer to the edge.'};
        }
        // the sides in use, clockwise: 0 top, 1 right, 2 bottom, 3 left
        var isClosed = (p.where === 'All around'), sides = isClosed ? [0, 1, 2, 3] : (p.where === 'Top and bottom') ? [0, 2] : [1, 3];
        function lengthOf(s, box) {
            return (s % 2) ? box[3] - box[1] : box[2] - box[0];
        }
        // the point at a distance along a side, clockwise, and outward from it
        function point(s, box, along, out) {
            return [[box[0] + along, box[1] - out], [box[2] + out, box[1] + along], [box[2] - along, box[3] + out],
                [box[0] - out, box[3] - along]][s];
        }

        // ---- the border

        var out = '', note, count = 0, remove = [], parent = null, before, own = null;
        if (isOwn) {
            own = ownElements();
            if (own.message) {
                return own;
            }
        }
        if (isRepeated) {
            repeat();
            if (count > 2000) {
                return {message: 'That would be ' + count + ' pieces. Make them larger or the space between them wider, for at most 2000.'};
            }
            note = count + ' pieces.';
        } else if (design === 'Lines') {
            var thick = Math.min(size, size * p.lineWidth / 100 * 2.5), thin = thick / 3;
            out = frame(margin + thick / 2, thick, color) + frame(margin + size - thin / 2, thin, color);
            note = 'a wide and a narrow line.';
        } else {
            continuous();
            note = count + ' pieces.';
        }
        if (hasEdges) {
            var line = size * 0.06;
            out += frame(margin - size * 0.15, line, edgeColor) + frame(margin + size * 1.15, line, edgeColor);
        }
        if (own && own.back) {
            out = '<g transform="' + own.back + '">' + out + '</g>';
        }
        var id = macsvg.freeId('border');
        return {
            add: [{parent: parent || 'root', before: before, svg: '<g id="' + id + '">' + out + '</g>'}],
            delete: remove,
            message: 'Added ' + id + ' with ' + note + (isOwn ? ' Your elements are in ' + own.tile + '; what you change there shows everywhere.' : '')
        };

        // lines along the sides at a distance from the edge of the page
        function frame(distance, width, paint) {
            var box = inset(distance), attributes = quoted('stroke', paint) + ' stroke-width="' + n(width) + '"';
            if (isClosed) {
                return '<rect x="' + n(box[0]) + '" y="' + n(box[1]) + '" width="' + n(box[2] - box[0]) + '" height="' + n(box[3] - box[1]) +
                    '" fill="none"' + attributes + '/>';
            }
            var middle = inset(margin + size / 2), outward = margin + size / 2 - distance;     // so that all lines have the same length
            return '<path d="' + sides.map(function (s) {
                var from = point(s, middle, 0, outward), to = point(s, middle, lengthOf(s, middle), outward);
                return 'M' + at(from[0], from[1]) + ' L' + at(to[0], to[1]);
            }).join(' ') + '" fill="none"' + attributes + '/>';
        }

        // pieces with their middles on a rectangle in the middle of the border
        function repeat() {
            var box = inset(margin + size / 2), across = size * (isOwn ? own.width / own.height : PIECES[design]);
            var alternates = !isOwn && second !== color, turns = p.turn && design !== 'Dots', places = [];
            if (!turns) {       // wide pieces at the left and right reach as close to the edge as the others
                box[0] += (across - size) / 2;
                box[2] -= (across - size) / 2;
            }
            sides.forEach(function (s) {
                // how much of the side a piece and a corner take
                var width = (turns || s % 2 === 0) ? across : size, end = turns ? Math.max(across, size) : width;
                var length = lengthOf(s, box), wanted = across * p.spacing / 100;
                if (!turns) {
                    wanted = Math.min(across, size) * p.spacing / 100;
                }
                var fits = Math.max(0, Math.round((length - end - wanted) / (width + wanted)));
                if (alternates && fits % 2 === 0) {     // so that the corners are all alike
                    fits += (fits > 0 && (length - end - wanted) / (width + wanted) < fits) ? -1 : 1;
                }
                var gap = (length - end - fits * width) / (fits + 1);
                var hasCorner = (p.corner !== 'Empty');
                if (hasCorner) {
                    corner(s, 0, -45);
                }
                for (var i = 0; i < fits; i++) {
                    place(s, end / 2 + gap + width / 2 + i * (width + gap), 0, i % 2 === 0);
                }
                if (hasCorner && !isClosed) {
                    corner(s, length, 45);
                }
            });
            count = places.length;

            // the pieces themselves, one for each color, and the others as copies of them
            var tiles = {}, used = {};
            // the user's own elements stay upright if there is a piece at the top that is not in a corner
            if (isOwn) {
                var upright = places.findIndex(function (item) { return item.angle === 0; });
                places.unshift(places.splice(Math.max(0, upright), 1)[0]);
            }
            out = places.map(function (item) {
                var transform = 'translate(' + at(item.at[0], item.at[1]) + ')' + (item.angle ? ' rotate(' + item.angle + ')' : '');
                var key = (item.isSecond && alternates) ? 'second' : 'first';
                if (tiles[key]) {
                    return '<use href="#' + tiles[key] + '" transform="' + transform + '"/>';
                }
                tiles[key] = macsvg.freeId('borderPiece', used);
                if (isOwn) {
                    own.tile = tiles[key];
                }
                return '<g transform="' + transform + '"><g id="' + tiles[key] + '">' +
                    (isOwn ? own.content(size / own.height) : piece(key === 'second' ? second : color)) + '</g></g>';
            }).join('');

            function corner(s, along, diagonal) {
                place(s, along, (p.corner === 'Diagonal') ? diagonal : 0, false);
            }
            function place(s, along, diagonal, isSecond) {
                places.push({at: point(s, box, along, 0), angle: turns ? (s * 90 + diagonal + 360) % 360 : 0, isSecond: isSecond});
            }
        }

        // a ready-made piece around 0,0, as high as the border is wide
        function piece(paint) {
            var fill = quoted('fill', paint), h = size / 2;
            function scaled(text) {      // path data for a size of 1
                return text.replace(/-?[\d.]+/g, function (number) { return n(number * size); });
            }
            if (design === 'Dots') {
                return '<circle r="' + n(h) + '"' + fill + '/>';
            }
            if (design === 'Diamonds') {
                return '<polygon points="' + [at(0, -h), at(0.7 * h, 0), at(0, h), at(-0.7 * h, 0)].join(' ') + '"' + fill + '/>';
            }
            if (design === 'Hearts') {
                return '<path d="' + scaled('M0 0.46 C-0.72 -0.02 -0.5 -0.46 -0.24 -0.46 C-0.1 -0.46 0 -0.36 0 -0.24 C0 -0.36 0.1 -0.46 0.24 -0.46 C0.5 -0.46 0.72 -0.02 0 0.46 Z') +
                    '"' + fill + '/>';
            }
            if (design === 'Leaves') {
                return '<path d="' + scaled('M0 0.5 C-0.42 0.2 -0.34 -0.22 0 -0.5 C0.34 -0.22 0.42 0.2 0 0.5 Z') + '"' + fill + '/>' +
                    '<path d="' + scaled('M0 0.5 L0 -0.2') + '" fill="none" stroke="#ffffff" stroke-opacity="0.6" stroke-width="' + n(size * 0.04) + '"/>';
            }
            var all = [], i;
            if (design === 'Stars') {
                for (i = 0; i < 10; i++) {
                    var r = h * (i % 2 ? 0.42 : 1);
                    all.push(at(r * Math.sin(i * Math.PI / 5), -r * Math.cos(i * Math.PI / 5)));
                }
                return '<polygon points="' + all.join(' ') + '"' + fill + '/>';
            }
            for (i = 0; i < 6; i++) {
                all.push('<circle cx="' + n(0.58 * h * Math.sin(i * Math.PI / 3)) + '" cy="' + n(-0.58 * h * Math.cos(i * Math.PI / 3)) +
                    '" r="' + n(0.38 * h) + '"' + fill + '/>');
            }
            return all.join('') + '<circle r="' + n(0.3 * h) + '" fill="#ffffff"/>';
        }

        // one path along all sides
        function continuous() {
            var stroke = size * p.lineWidth / 100, height = Math.max(size - stroke, size * 0.05);
            // waves and zigzags go to both sides of their line, the others stand on it
            var isMiddle = (design === 'Waves' || design === 'Zigzag'), isScallops = (design === 'Scallops');
            var box = inset(isMiddle ? margin + size / 2 : margin + size - stroke / 2), data = '', hooks = '';
            function cornerTo(s, end) {     // the corner where side s begins
                var outer = point(s, inset(margin + size / 2 - height / 2), 0, 0);
                return (design === 'Waves') ? ' Q' + at(outer[0], outer[1]) + ' ' + end : ' L' + end;
            }
            sides.forEach(function (s, order) {
                var length = lengthOf(s, box), one = isScallops ? 2 * height : size * LENGTHS[design] * p.stretch / 100;
                var pieces = Math.max(1, Math.round(length / one)), step = length / pieces;
                function to(u, v) {      // u in pieces, v from 0 to 1
                    var q = point(s, box, u * step, v * height);
                    return at(q[0], q[1]);
                }
                if (isMiddle && isClosed) {
                    // from one outer point to the last one, and around the corner to the first one of the next side
                    pieces = Math.max(1, Math.round(length / one - 0.5));
                    step = length / (pieces + 0.5);
                    data += (order === 0) ? ' M' + to(0.25, 0.5) : cornerTo(s, to(0.25, 0.5));
                    for (var j = 0.25; j < pieces; j++) {
                        data += (design === 'Waves') ? ' C' + [to(j + 0.18, 0.5), to(j + 0.32, -0.5), to(j + 0.5, -0.5)].join(' ') +
                            ' C' + [to(j + 0.68, -0.5), to(j + 0.82, 0.5), to(j + 1, 0.5)].join(' ') : ' L' + to(j + 0.5, -0.5) + ' L' + to(j + 1, 0.5);
                    }
                    count += pieces;
                    if (order === 3) {
                        var top = lengthOf(0, box), next = point(0, box, top / (Math.max(1, Math.round(top / one - 0.5)) + 0.5) / 4, height / 2);
                        data += cornerTo(0, at(next[0], next[1]));
                    }
                    return;
                }
                count += pieces;
                var opens = !isClosed || order === 0;
                if (isScallops) {
                    // around a corner goes most of an ellipse with its middle in the corner
                    var other = lengthOf((s + 3) % 4, box);
                    var before = other / Math.max(1, Math.round(other / one));
                    data += !isClosed ? ' M' + to(0, 0) : opens ? ' M' + to(0.5, 0) :
                        ' A' + (s % 2 ? at(before / 2, step / 2) : at(step / 2, before / 2)) + ' 0 1 1 ' + to(0.5, 0);
                    for (var k = 1; k < pieces + (isClosed ? 0 : 1); k++) {
                        data += ' A' + at(step / 2, step / 2) + ' 0 0 1 ' + to(k + (isClosed ? 0.5 : 0), 0);
                    }
                    return;
                }
                data += opens ? ' M' + to(0, 0) : '';
                for (var i = 0; i < pieces; i++) {
                    if (design === 'Waves') {
                        data += ' C' + to(i + 0.18, 0.6667) + ' ' + to(i + 0.32, 0.6667) + ' ' + to(i + 0.5, 0) + ' C' + to(i + 0.68, -0.6667) + ' ' +
                            to(i + 0.82, -0.6667) + ' ' + to(i + 1, 0);
                    } else if (design === 'Zigzag') {
                        data += ' L' + to(i + 0.25, 0.5) + ' L' + to(i + 0.75, -0.5) + (i === pieces - 1 ? ' L' + to(i + 1, 0) : '');
                    } else if (design === 'Battlement') {
                        data += ' L' + [to(i + 0.25, 0), to(i + 0.25, 1), to(i + 0.75, 1), to(i + 0.75, 0)].join(' L') + (i === pieces - 1 ? ' L' + to(i + 1, 0) : '');
                    } else {
                        hooks += ' M' + [to(i + 0.1, 0), to(i + 0.1, 1), to(i + 0.86, 1), to(i + 0.86, 0.32), to(i + 0.42, 0.32), to(i + 0.42, 0.66),
                            to(i + 0.6, 0.66)].join(' L');
                        data += (i === pieces - 1) ? ' L' + to(i + 1, 0) : '';
                    }
                }
            });
            if (isScallops && isClosed) {       // the last corner, where the border began
                var start = point(0, box, 0, 0), stepX = lengthOf(0, box), stepY = lengthOf(3, box);
                stepX /= Math.max(1, Math.round(stepX / (2 * height)));
                stepY /= Math.max(1, Math.round(stepY / (2 * height)));
                data += ' A' + at(stepX / 2, stepY / 2) + ' 0 1 1 ' + at(start[0] + stepX / 2, start[1]);
            }
            out = '<path d="' + (data + (isClosed ? ' Z' : '') + hooks).trim() + '" fill="none"' + quoted('stroke', color) + ' stroke-width="' +
                n(stroke) + '" stroke-linejoin="' + (design === 'Waves' || isScallops ? 'round' : 'miter') + '"' +
                (design === 'Greek key' ? ' stroke-linecap="square"' : '') + '/>';
        }

        // the selected elements, for use as a piece; if they share a parent, the border goes there, so that they inherit the same style
        function ownElements() {
            var box = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
            var targets = context.selectedIds.length ? macsvg.topLevelTargets(context.selectedIds).filter(function (element) {
                return element.getScreenCTM && !element.closest('defs, clipPath, mask, pattern, marker, symbol');
            }) : [];
            if (targets.length === 0 || !box || !(box.width > 0) || !(box.height > 0)) {
                return {message: 'Select the elements to repeat first, or choose another design.'};
            }
            var together = targets.every(function (element) { return element.parentNode === targets[0].parentNode; });
            var toRoot = together ? macsvg.parentToRoot(targets[0]) : null, serializer = new XMLSerializer();
            function matrixText(m) {
                return 'matrix(' + [m.a, m.b, m.c, m.d].map(function (value) { return n(value, 6); }).concat([n(m.e), n(m.f)]).join(' ') + ')';
            }
            function isIdentity(m) {
                return !m || Math.abs(m.a - 1) + Math.abs(m.b) + Math.abs(m.c) + Math.abs(m.d - 1) < 1e-6 && Math.abs(m.e) + Math.abs(m.f) < 1e-6 * side;
            }
            var text = targets.map(function (element) {
                var one = serializer.serializeToString(element).replace(/\s+macsvgid="[^"]*"/g, '')
                    .replace(/\s+xmlns="http:\/\/www\.w3\.org\/2000\/svg"/g, '');
                var matrix = together ? toRoot : macsvg.parentToRoot(element);
                return isIdentity(matrix) ? one : '<g transform="' + matrixText(matrix) + '">' + one + '</g>';
            }).join('');
            remove = targets.map(macsvg.targetOf);
            if (together) {
                parent = macsvg.targetOf(targets[0].parentNode);
                before = remove[remove.length - 1];
            }
            return {width: box.width, height: box.height, back: isIdentity(toRoot) ? '' : matrixText(toRoot.inverse()), content: function (scale) {
                return '<g transform="scale(' + n(scale, 6) + ') translate(' + at(-box.x - box.width / 2, -box.y - box.height / 2) + ')">' + text + '</g>';
            }};
        }
    }
});
