// Pattern Generator: fills shapes, or the whole page, with a repeating pattern.

macsvgUtility({
    name: 'Pattern Generator',
    description: 'Fills the selected shapes with a repeating pattern. With nothing selected, it adds a rectangle with the ' +
        'pattern behind the drawing, as large as the page. Use none as the background for a pattern that lets what is behind it ' +
        'show through.',
    usesSelection: true,
    selectionLabel: 'Fill the selected shapes, not the page',
    preview: true,
    parameters: [
        {name: 'kind', label: 'Pattern', type: 'choice', default: 'Dots',
            options: ['Dots', 'Stripes', 'Grid', 'Checkerboard', 'Bricks', 'Hexagons', 'Waves', 'Crosshatch']},

        {name: 'dotSpacing', label: 'Spacing', type: 'number', default: 20, min: 1, slider: [2, 100, 1], showIf: {kind: 'Dots'}},
        {name: 'dotSize', label: 'Dot diameter', type: 'number', default: 8, min: 0.1, slider: [1, 100, 1], showIf: {kind: 'Dots'}},
        {name: 'staggered', label: 'Move every other row half a space', type: 'boolean', default: false, showIf: {kind: 'Dots'}},

        {name: 'stripeWidth', label: 'Stripe width', type: 'number', default: 10, min: 0.1, slider: [1, 100, 1],
            showIf: {kind: 'Stripes'}},
        {name: 'stripeGap', label: 'Gap', type: 'number', default: 10, min: 0.1, slider: [1, 100, 1], showIf: {kind: 'Stripes'}},

        {name: 'cellWidth', label: 'Cell width', type: 'number', default: 20, min: 1, slider: [2, 100, 1], showIf: {kind: 'Grid'}},
        {name: 'cellHeight', label: 'Cell height', type: 'number', default: 20, min: 1, slider: [2, 100, 1], showIf: {kind: 'Grid'}},

        {name: 'squareSize', label: 'Square size', type: 'number', default: 20, min: 1, slider: [2, 100, 1],
            showIf: {kind: 'Checkerboard'}},

        {name: 'brickWidth', label: 'Brick width', type: 'number', default: 40, min: 1, slider: [2, 200, 1], showIf: {kind: 'Bricks'}},
        {name: 'brickHeight', label: 'Brick height', type: 'number', default: 16, min: 1, slider: [2, 100, 1],
            showIf: {kind: 'Bricks'}},
        {name: 'mortarWidth', label: 'Mortar width', type: 'number', default: 2, min: 0, slider: [0, 20, 0.5],
            showIf: {kind: 'Bricks'}},

        {name: 'hexagonSide', label: 'Side length', type: 'number', default: 12, min: 1, slider: [2, 100, 1],
            showIf: {kind: 'Hexagons'}},

        {name: 'waveShape', label: 'Shape', type: 'choice', default: 'Smooth', options: ['Smooth', 'Zigzag'], showIf: {kind: 'Waves'}},
        {name: 'waveLength', label: 'Wave length', type: 'number', default: 40, min: 1, slider: [4, 200, 1], showIf: {kind: 'Waves'}},
        {name: 'waveHeight', label: 'Wave height', type: 'number', default: 10, min: 0, slider: [0, 100, 1], showIf: {kind: 'Waves'}},
        {name: 'waveSpacing', label: 'Row spacing', type: 'number', default: 16, min: 1, slider: [2, 100, 1],
            showIf: {kind: 'Waves'}},

        {name: 'hatchSpacing', label: 'Spacing', type: 'number', default: 10, min: 1, slider: [2, 100, 1],
            showIf: {kind: 'Crosshatch'}},
        {name: 'hatchAngle', label: 'Line angle (degrees)', type: 'number', default: 45, min: 5, max: 85, slider: [5, 85, 1],
            showIf: {kind: 'Crosshatch'}},

        {name: 'lineWidth', label: 'Line width', type: 'number', default: 1, min: 0.1, slider: [0.5, 20, 0.5],
            showIf: {kind: ['Grid', 'Hexagons', 'Waves', 'Crosshatch']}},
        {name: 'brickColor', label: 'Brick color', type: 'string', default: '#b5533c', showIf: {kind: 'Bricks'}},
        {name: 'mortarColor', label: 'Mortar color', type: 'string', default: '#d9d2c5', showIf: {kind: 'Bricks'}},
        {name: 'color', label: 'Color', type: 'string', default: '#4e79a7',
            showIf: {kind: ['Dots', 'Stripes', 'Grid', 'Checkerboard', 'Hexagons', 'Waves', 'Crosshatch']}},
        {name: 'background', label: 'Background', type: 'string', default: 'white',
            showIf: {kind: ['Dots', 'Stripes', 'Grid', 'Checkerboard', 'Hexagons', 'Waves', 'Crosshatch']}},
        {name: 'rotation', label: 'Rotation (degrees)', type: 'number', default: 0, slider: [-90, 90, 5]}
    ],

    run: function (context) {
        var p = context.parameters;
        var kind = p.kind, lineWidth = Number(p.lineWidth);
        var isBricks = (kind === 'Bricks');
        var color = String(isBricks ? p.brickColor : p.color).trim();
        var background = String(isBricks ? p.mortarColor : p.background).trim() || 'none';

        function n(value) {
            return String(Number(value.toFixed(4)) || 0);
        }
        function problem(text) {
            return {message: text};
        }
        // the text of a number field that is not at least min, which the sheet does not check
        function tooSmall(names) {
            var wrong = names.filter(function (pair) { return !(Number(p[pair[0]]) >= pair[2]); })[0];
            return wrong ? wrong[1] + ' must be at least ' + wrong[2] + '.' : null;
        }

        var wrongColor = [color, background].filter(function (text) { return !macsvg.isColor(text); })[0];
        if (wrongColor !== undefined) {
            return problem('"' + wrongColor + '" is not a color.');
        }

        // The tile: its size, and the shapes in it. What crosses an edge is drawn again at the opposite edge, because
        // each tile is clipped.
        var width, height, shapes = '', counts = {};
        function count(name) {
            counts[name] = (counts[name] || 0) + 1;
        }
        function repeats(left, top, right, bottom, draw) {
            for (var i = Math.ceil(-right / width); left + i * width < width; i++) {
                for (var j = Math.ceil(-bottom / height); top + j * height < height; j++) {
                    if (right + i * width > 1e-6 && bottom + j * height > 1e-6 && left + i * width < width - 1e-6 &&
                            top + j * height < height - 1e-6) {
                        draw(i * width, j * height);
                    }
                }
            }
        }
        function rectangle(x, y, w, h) {
            repeats(x, y, x + w, y + h, function (dx, dy) {
                count('rectangle');
                shapes += '<rect x="' + n(x + dx) + '" y="' + n(y + dy) + '" width="' + n(w) + '" height="' + n(h) + '"/>';
            });
        }
        function circle(x, y, r) {
            repeats(x - r, y - r, x + r, y + r, function (dx, dy) {
                count('circle');
                shapes += '<circle cx="' + n(x + dx) + '" cy="' + n(y + dy) + '" r="' + n(r) + '"/>';
            });
        }
        // lines are [x1, y1, x2, y2], all in one path; round ends close the corners where they meet
        function lines(list) {
            var d = '';
            list.forEach(function (line) {
                var half = lineWidth / 2;
                repeats(Math.min(line[0], line[2]) - half, Math.min(line[1], line[3]) - half,
                    Math.max(line[0], line[2]) + half, Math.max(line[1], line[3]) + half, function (dx, dy) {
                        d += 'M' + n(line[0] + dx) + ',' + n(line[1] + dy) + ' L' + n(line[2] + dx) + ',' + n(line[3] + dy) + ' ';
                    });
            });
            path(d.trim());
        }
        function path(d) {
            count('path');
            shapes += '<path d="' + d + '"/>';
        }

        var wrong = null, stroked = false;
        if (kind === 'Dots') {
            wrong = tooSmall([['dotSpacing', 'Spacing', 1], ['dotSize', 'Dot diameter', 0.1]]);
            if (!wrong && p.dotSize > 2 * p.dotSpacing) {
                wrong = 'Dot diameter must be at most twice the spacing.';
            }
            if (!wrong) {
                width = height = p.dotSpacing;
                if (p.staggered) {
                    height = 2 * p.dotSpacing;
                    circle(width / 4, height / 4, p.dotSize / 2);
                    circle(width * 3 / 4, height * 3 / 4, p.dotSize / 2);
                } else {
                    circle(width / 2, height / 2, p.dotSize / 2);
                }
            }
        } else if (kind === 'Stripes') {
            wrong = tooSmall([['stripeWidth', 'Stripe width', 0.1], ['stripeGap', 'Gap', 0.1]]);
            if (!wrong) {
                width = height = p.stripeWidth + p.stripeGap;
                rectangle(0, 0, p.stripeWidth, height);
            }
        } else if (kind === 'Grid') {
            wrong = tooSmall([['cellWidth', 'Cell width', 1], ['cellHeight', 'Cell height', 1], ['lineWidth', 'Line width', 0.1]]);
            if (!wrong && lineWidth >= Math.min(p.cellWidth, p.cellHeight)) {
                wrong = 'Line width must be less than the size of a cell.';
            }
            if (!wrong) {
                width = p.cellWidth;
                height = p.cellHeight;
                // an L of whole lines at the edges, so that lines of whole numbers are sharp
                path('M0,0 H' + n(width) + ' V' + n(lineWidth) + ' H' + n(lineWidth) + ' V' + n(height) + ' H0 Z');
            }
        } else if (kind === 'Checkerboard') {
            wrong = tooSmall([['squareSize', 'Square size', 1]]);
            if (!wrong) {
                width = height = 2 * p.squareSize;
                rectangle(0, 0, p.squareSize, p.squareSize);
                rectangle(p.squareSize, p.squareSize, p.squareSize, p.squareSize);
            }
        } else if (isBricks) {
            wrong = tooSmall([['brickWidth', 'Brick width', 1], ['brickHeight', 'Brick height', 1], ['mortarWidth', 'Mortar width', 0]]);
            if (!wrong) {
                var row = p.brickHeight + p.mortarWidth;
                width = p.brickWidth + p.mortarWidth;
                height = 2 * row;
                rectangle(0, 0, p.brickWidth, p.brickHeight);
                rectangle(width / 2, row, p.brickWidth, p.brickHeight);
            }
        } else if (kind === 'Hexagons') {
            wrong = tooSmall([['hexagonSide', 'Side length', 1], ['lineWidth', 'Line width', 0.1]]);
            if (!wrong) {
                var side = p.hexagonSide;
                width = Math.sqrt(3) * side;
                height = 3 * side;
                stroked = true;
                lines([[0, side / 2, width / 2, 0], [width / 2, 0, width, side / 2], [0, side / 2, 0, side * 3 / 2],
                    [0, side * 3 / 2, width / 2, 2 * side], [width / 2, 2 * side, width, side * 3 / 2],
                    [width / 2, 2 * side, width / 2, 3 * side]]);
            }
        } else if (kind === 'Waves') {
            wrong = tooSmall([['waveLength', 'Wave length', 1], ['waveHeight', 'Wave height', 0], ['waveSpacing', 'Row spacing', 1],
                ['lineWidth', 'Line width', 0.1]]);
            if (!wrong && p.waveHeight + lineWidth > 20 * p.waveSpacing) {
                wrong = 'Wave height is too large for this row spacing.';
            }
            if (!wrong) {
                width = p.waveLength;
                height = p.waveSpacing;
                stroked = true;
                var half = width / 2, a = p.waveHeight / 2, data = '';
                // one and a half waves, from a quarter wave before the tile, so that its edges are not at the ends of the line
                var bend = 0.3642 * half;
                repeats(0, height / 2 - a - lineWidth / 2, width, height / 2 + a + lineWidth / 2, function (dx, dy) {
                    var y = height / 2 + dy;
                    data += 'M' + n(-half / 2) + ',' + n(y + a);
                    for (var i = 0; i < 3; i++) {
                        var from = half * (i - 0.5), up = (i % 2 === 0) ? -1 : 1;
                        data += (p.waveShape === 'Zigzag') ? ' L' + n(from + half) + ',' + n(y + up * a) :
                            ' C' + n(from + bend) + ',' + n(y - up * a) + ' ' + n(from + half - bend) + ',' + n(y + up * a) + ' ' +
                            n(from + half) + ',' + n(y + up * a);
                    }
                    data += ' ';
                });
                path(data.trim());
            }
        } else if (kind === 'Crosshatch') {
            wrong = tooSmall([['hatchSpacing', 'Spacing', 1], ['lineWidth', 'Line width', 0.1]]);
            if (!wrong && !(p.hatchAngle >= 5 && p.hatchAngle <= 85)) {
                wrong = 'Line angle must be from 5 to 85 degrees.';
            }
            if (!wrong) {
                // the lines are the diagonals of the tile
                var angle = p.hatchAngle * Math.PI / 180;
                width = p.hatchSpacing / Math.sin(angle);
                height = p.hatchSpacing / Math.cos(angle);
                stroked = true;
                lines([[0, 0, width, height], [0, height, width, 0]]);
            }
        } else {
            wrong = 'Choose a pattern.';
        }
        if (wrong) {
            return problem(wrong);
        }

        var id = macsvg.freeId(kind.toLowerCase() + 'Pattern');
        var paint = stroked ? 'fill="none" stroke="' + macsvg.escapeAttribute(color) + '" stroke-width="' + n(lineWidth) +
            '" stroke-linecap="round" stroke-linejoin="round"' : 'fill="' + macsvg.escapeAttribute(color) + '"';
        var turn = Number(p.rotation) || 0;
        var pattern = '<pattern id="' + id + '" patternUnits="userSpaceOnUse" width="' + n(width) + '" height="' + n(height) + '"' +
            (turn !== 0 ? ' patternTransform="rotate(' + n(turn) + ')"' : '') + '>' +
            (background === 'none' ? '' : '<rect width="' + n(width) + '" height="' + n(height) + '" fill="' +
                macsvg.escapeAttribute(background) + '"/>') +
            '<g ' + paint + '>' + shapes + '</g></pattern>';

        // the shapes to fill, or the page
        var svg = context.svg, changes = [], add = [], what;
        var firstDrawn = macsvg.topLevelTargets([])[0];
        var before = firstDrawn ? macsvg.targetOf(firstDrawn) : undefined;
        if (context.selectedIds.length > 0) {
            var canBeFilled = {path: 1, rect: 1, circle: 1, ellipse: 1, polyline: 1, polygon: 1, text: 1};
            macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
                if (!canBeFilled[element.localName] || element.closest('defs, pattern, clipPath, mask, marker, symbol')) {
                    return;
                }
                // in a selected group, lines without a fill stay as they are
                if (context.selectedIds.indexOf(element.getAttribute('macsvgid')) < 0 &&
                        window.getComputedStyle(element).fill === 'none') {
                    return;
                }
                var fill = 'url(#' + id + ')', set = {};
                element.setAttribute('fill', fill);
                if (window.getComputedStyle(element).fill.indexOf(id) >= 0) {
                    set.fill = fill;
                } else {        // a style is stronger than the attribute
                    element.style.setProperty('fill', fill);
                    set.style = element.getAttribute('style');
                }
                changes.push({target: macsvg.targetOf(element), set: set});
            });
            if (changes.length === 0) {
                return problem('The selection has no shape or text to fill.');
            }
            what = 'Filled ' + changes.length + ' element' + (changes.length === 1 ? '' : 's');
        } else {
            what = 'Filled the page';
        }

        var defs = Array.prototype.filter.call(svg.children, function (element) { return element.localName === 'defs'; })[0];
        if (defs) {
            add.push({parent: macsvg.targetOf(defs), svg: pattern});
        } else {
            add.push({parent: 'root', svg: '<defs>' + pattern + '</defs>', before: before});
        }
        if (context.selectedIds.length === 0) {
            var box = (svg.getAttribute('viewBox') || '').trim().split(/[\s,]+/).map(Number);
            if (box.length !== 4 || !(box[2] > 0) || !(box[3] > 0)) {
                box = [0, 0, svg.width.baseVal.value, svg.height.baseVal.value];
            }
            add.push({parent: 'root', before: before, svg: '<rect id="' + macsvg.freeId('patternBackground') + '" x="' + n(box[0]) +
                '" y="' + n(box[1]) + '" width="' + n(box[2]) + '" height="' + n(box[3]) + '" fill="url(#' + id + ')"/>'});
        }

        var parts = Object.keys(counts).map(function (name) {
            return counts[name] + ' ' + name + (counts[name] === 1 ? '' : 's');
        });
        return {
            changes: changes,
            add: add,
            message: what + ' with the pattern ' + id + '.\nTile: ' + macsvg.formatNumber(width) + ' \u00d7 ' +
                macsvg.formatNumber(height) + ', ' + parts.join(', ') + (background === 'none' ? '.' : ' and the background.')
        };
    }
});
