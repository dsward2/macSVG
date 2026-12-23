// Merge Paths: combines the selected paths into one path element and deletes the others.

macsvgUtility({
    name: 'Merge Paths',
    description: 'Combines the selected paths into one path that draws them all, for example to join the parts of a ' +
        'symbol or to cut a hole. The lowest path in the drawing is kept, with its id, colors and other attributes, ' +
        'and the others are deleted. Paths in different groups or with different transforms stay where they are ' +
        'drawn. Use Convert Shapes to Paths first for rectangles, circles and other shapes. Animated paths, and ' +
        'paths that another element refers to, are left alone. When you cut holes, a place where two holes overlap ' +
        'is filled again.',
    usesSelection: true,
    parameters: [
        {name: 'holes', label: 'Cut holes where the paths overlap', type: 'boolean', default: false},
        {name: 'decimals', label: 'Decimals', type: 'number', default: 3, min: 0, max: 6}
    ],

    run: function (context) {
        if (context.selectedIds.length === 0) {
            return {message: 'Select the paths to merge, or a group that contains them, and tick "Use only the ' +
                'selected elements".'};
        }
        var decimals = Math.max(0, Math.min(6, Math.round(Number(context.parameters.decimals))));
        if (isNaN(decimals)) {
            decimals = 3;
        }
        function n(value) {
            var text = Number(value).toFixed(decimals);
            if (text.indexOf('.') >= 0) {
                text = text.replace(/0+$/, '').replace(/\.$/, '');
            }
            return (/^-0$/.test(text)) ? '0' : text;
        }

        // The path data as absolute M, L, C, Q, A and Z segments: [['M', x, y], ...]. Like a browser, it stops
        // at the first error and keeps what came before.
        function parse(d) {
            var COUNT = {M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0};
            var position = 0;
            var out = [];
            var x = 0, y = 0, startX = 0, startY = 0;      // the current point, and the start of the subpath
            var controlX = 0, controlY = 0, last = '';     // for S and T

            function skip() {
                while (position < d.length && /[\s,]/.test(d.charAt(position))) {
                    position++;
                }
            }
            function number(isFlag) {
                skip();
                var match = (isFlag ? /^[01]/ : /^[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/).exec(d.substr(position, 64));
                if (!match) {
                    return null;
                }
                position += match[0].length;
                return parseFloat(match[0]);
            }

            skip();
            var command = '';
            while (position < d.length) {
                var letter = d.charAt(position);
                if (/[MLHVCSQTAZ]/i.test(letter)) {
                    command = letter;
                    position++;
                } else if (command === '' || command.toUpperCase() === 'Z') {
                    break;
                }
                var type = command.toUpperCase();
                if (out.length === 0 && type !== 'M') {
                    break;
                }
                var relative = (command !== type);
                var v = [];
                for (var i = 0; i < COUNT[type]; i++) {
                    var value = number(type === 'A' && (i === 3 || i === 4));
                    if (value === null) {
                        return out;
                    }
                    v.push(value);
                }
                if (relative) {
                    if (type === 'H') {
                        v[0] += x;
                    } else if (type === 'V') {
                        v[0] += y;
                    } else if (type === 'A') {
                        v[5] += x;
                        v[6] += y;
                    } else {
                        for (i = 0; i < v.length; i += 2) {
                            v[i] += x;
                            v[i + 1] += y;
                        }
                    }
                }
                if (last === 'Z' && type !== 'M' && type !== 'Z') {
                    out.push(['M', x, y]);                 // a new subpath that starts where the last one did
                }
                if (type === 'M') {
                    out.push(['M', v[0], v[1]]);
                    startX = v[0];
                    startY = v[1];
                    command = relative ? 'l' : 'L';        // more numbers after a moveto are lines
                } else if (type === 'L') {
                    out.push(['L', v[0], v[1]]);
                } else if (type === 'H') {
                    v = [v[0], y];
                    out.push(['L', v[0], y]);
                } else if (type === 'V') {
                    v = [x, v[0]];
                    out.push(['L', x, v[1]]);
                } else if (type === 'C') {
                    out.push(['C'].concat(v));
                    controlX = v[2];
                    controlY = v[3];
                } else if (type === 'S') {
                    var smooth = (last === 'C' || last === 'S');
                    out.push(['C', smooth ? 2 * x - controlX : x, smooth ? 2 * y - controlY : y].concat(v));
                    controlX = v[0];
                    controlY = v[1];
                } else if (type === 'Q') {
                    out.push(['Q'].concat(v));
                    controlX = v[0];
                    controlY = v[1];
                } else if (type === 'T') {
                    var follows = (last === 'Q' || last === 'T');
                    controlX = follows ? 2 * x - controlX : x;
                    controlY = follows ? 2 * y - controlY : y;
                    out.push(['Q', controlX, controlY].concat(v));
                } else if (type === 'A') {
                    if (v[0] === 0 || v[1] === 0) {
                        out.push(['L', v[5], v[6]]);
                    } else if (v[5] !== x || v[6] !== y) {
                        out.push(['A', Math.abs(v[0]), Math.abs(v[1])].concat(v.slice(2)));
                    }
                } else {
                    out.push(['Z']);
                }
                if (type === 'Z') {
                    x = startX;
                    y = startY;
                } else {
                    x = v[v.length - 2];
                    y = v[v.length - 1];
                }
                last = type;
                skip();
            }
            return out;
        }

        // an elliptical arc as cubic curves, for transforms that an arc cannot follow (SVG 1.1, appendix F.6)
        function arcToCurves(x1, y1, arc) {
            var rx = arc[1], ry = arc[2], phi = arc[3] * Math.PI / 180, x2 = arc[6], y2 = arc[7];
            var cos = Math.cos(phi), sin = Math.sin(phi);
            var px = (cos * (x1 - x2) + sin * (y1 - y2)) / 2, py = (-sin * (x1 - x2) + cos * (y1 - y2)) / 2;
            var tooSmall = px * px / (rx * rx) + py * py / (ry * ry);
            if (tooSmall > 1) {
                rx *= Math.sqrt(tooSmall);
                ry *= Math.sqrt(tooSmall);
            }
            var bottom = rx * rx * py * py + ry * ry * px * px;
            var factor = Math.sqrt(Math.max(0, (rx * rx * ry * ry - bottom) / bottom)) * (arc[4] === arc[5] ? -1 : 1);
            var qx = factor * rx * py / ry, qy = -factor * ry * px / rx;
            var cx = cos * qx - sin * qy + (x1 + x2) / 2, cy = sin * qx + cos * qy + (y1 + y2) / 2;
            var from = Math.atan2((py - qy) / ry, (px - qx) / rx), to = Math.atan2((-py - qy) / ry, (-px - qx) / rx);
            var sweep = to - from;
            if (arc[5] && sweep < 0) {
                sweep += 2 * Math.PI;
            } else if (!arc[5] && sweep > 0) {
                sweep -= 2 * Math.PI;
            }
            var pieces = Math.max(1, Math.ceil(Math.abs(sweep) / (Math.PI / 2) - 1e-9));
            var step = sweep / pieces, k = 4 / 3 * Math.tan(step / 4);
            function point(ex, ey) {
                return [cx + rx * ex * cos - ry * ey * sin, cy + rx * ex * sin + ry * ey * cos];
            }
            var out = [];
            for (var i = 0; i < pieces; i++) {
                var a = from + i * step, b = a + step;
                out.push(['C'].concat(point(Math.cos(a) - k * Math.sin(a), Math.sin(a) + k * Math.cos(a)),
                    point(Math.cos(b) + k * Math.sin(b), Math.sin(b) - k * Math.cos(b)),
                    (i === pieces - 1) ? [x2, y2] : point(Math.cos(b), Math.sin(b))));
            }
            return out;
        }

        function transformed(segments, m) {
            var scale = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
            // turned, moved or scaled evenly, but not mirrored or skewed: an arc stays an arc
            var even = Math.abs(m.a - m.d) < 1e-6 * scale && Math.abs(m.b + m.c) < 1e-6 * scale;
            var angle = Math.atan2(m.b, m.a) * 180 / Math.PI;
            var out = [];
            var x = 0, y = 0, startX = 0, startY = 0;
            segments.forEach(function (segment) {
                var parts = (segment[0] === 'A' && !even) ? arcToCurves(x, y, segment) : [segment];
                parts.forEach(function (part) {
                    var result = [part[0]];
                    var first = 1;
                    if (part[0] === 'A') {
                        result.push(part[1] * scale, part[2] * scale, part[3] + angle, part[4], part[5]);
                        first = 6;
                    }
                    for (var i = first; i < part.length; i += 2) {
                        result.push(m.a * part[i] + m.c * part[i + 1] + m.e, m.b * part[i] + m.d * part[i + 1] + m.f);
                    }
                    out.push(result);
                });
                if (segment[0] === 'Z') {
                    x = startX;
                    y = startY;
                } else {
                    x = segment[segment.length - 2];
                    y = segment[segment.length - 1];
                    if (segment[0] === 'M') {
                        startX = x;
                        startY = y;
                    }
                }
            });
            return out;
        }

        function text(segments) {
            return segments.map(function (segment) {
                return segment[0] + segment.slice(1).map(n).join(' ');
            }).join('');
        }

        // ids that something refers to: url(#id), href, a style rule, or animation timing
        var referenced = {};
        macsvg.allElements().forEach(function (element) {
            var texts = (element.localName === 'style') ? [element.textContent] : [];
            Array.prototype.forEach.call(element.attributes, function (attribute) {
                if (attribute.name !== 'id' && attribute.name !== 'macsvgid') {
                    texts.push(attribute.value);
                    if (attribute.name === 'begin' || attribute.name === 'end') {
                        attribute.value.replace(/([A-Za-z_][\w\-:]*)\./g, function (all, id) {
                            referenced[id] = true;
                        });
                    } else if (/^aria-(labelledby|describedby)$/.test(attribute.name)) {
                        attribute.value.split(/\s+/).forEach(function (id) {
                            referenced[id] = true;
                        });
                    }
                }
            });
            texts.forEach(function (value) {
                value.replace(/#([^\s)"';,#.:>+~\[{]+)/g, function (all, id) {
                    referenced[id] = true;
                });
            });
        });

        var ANIMATION = {animate: 1, animateTransform: 1, animateMotion: 1, animateColor: 1, set: 1};
        function isAnimated(element) {
            return Array.prototype.some.call(element.children, function (child) {
                return ANIMATION[child.localName];
            });
        }
        // paths with different animated groups around them would move apart
        function animatedAncestors(element) {
            var list = [];
            for (var node = element.parentNode; node && node.nodeType === 1; node = node.parentNode) {
                if (isAnimated(node)) {
                    list.push(node);
                }
            }
            return list;
        }
        function sameList(a, b) {
            return a.length === b.length && a.every(function (item, index) { return item === b[index]; });
        }

        // what the path looks like, with the effects of the groups around it
        function look(element, matrix) {
            var style = window.getComputedStyle(element);
            var parts = [style.fill, style.stroke, style.fillOpacity, style.strokeOpacity, style.display, style.visibility];
            if (style.stroke !== 'none') {
                var scale = Math.sqrt(Math.abs(matrix.a * matrix.d - matrix.b * matrix.c));
                parts.push(((parseFloat(style.strokeWidth) || 0) * scale).toFixed(2));
            }
            for (var node = element; node && node.nodeType === 1; node = node.parentNode) {
                var effects = window.getComputedStyle(node);
                ['opacity', 'filter', 'mask', 'clip-path', '-webkit-clip-path'].forEach(function (name) {
                    var value = effects.getPropertyValue(name);
                    if (value && value !== 'none' && value !== '1') {
                        parts.push(name + ':' + value);
                    }
                });
            }
            return parts.join('|');
        }

        // Only paths that are drawn in the same place and move together can be merged: sort the paths into sets
        // and take the largest one, or the first of them.
        var sets = [];
        var animated = 0, inUse = 0, unusable = 0, elsewhere = 0;
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            if (element.localName !== 'path') {
                return;
            }
            if (isAnimated(element)) {
                animated++;
                return;
            }
            var id = element.getAttribute('id');
            if (id && referenced[id]) {
                inUse++;
                return;
            }
            var segments = parse(element.getAttribute('d') || '');
            var matrix = element.getScreenCTM();
            if (segments.length === 0 || !matrix || Math.abs(matrix.a * matrix.d - matrix.b * matrix.c) < 1e-12) {
                unusable++;
                return;
            }
            // clip paths, markers and other definitions have coordinates of their own
            var container = null;
            for (var node = element.parentNode; node && node.nodeType === 1 && !container; node = node.parentNode) {
                if (/^(defs|clipPath|mask|marker|pattern|symbol)$/.test(node.localName)) {
                    container = node;
                }
            }
            var movers = animatedAncestors(element);
            var item = {element: element, segments: segments, matrix: matrix};
            for (var i = 0; i < sets.length; i++) {
                if (sets[i].container === container && sameList(sets[i].movers, movers)) {
                    sets[i].items.push(item);
                    return;
                }
            }
            sets.push({container: container, movers: movers, items: [item]});
        });

        var items = [];
        sets.forEach(function (set) {
            if (set.items.length > items.length) {
                items = set.items;
            }
        });
        sets.forEach(function (set) {
            elsewhere += (set.items === items) ? 0 : set.items.length;
        });

        var kept = items[0];
        var data = '';
        var different = false;
        var removed = items.slice(1).map(function (item) {
            data += text(transformed(item.segments, kept.matrix.inverse().multiply(item.matrix)));
            different = different || look(item.element, item.matrix) !== look(kept.element, kept.matrix);
            return macsvg.targetOf(item.element);
        });

        var skipped = [];
        if (animated > 0) {
            skipped.push(animated + ' animated');
        }
        if (inUse > 0) {
            skipped.push(inUse + ' used by another element');
        }
        if (unusable > 0) {
            skipped.push(unusable + ' empty');
        }
        if (elsewhere > 0) {
            skipped.push(elsewhere + ' in a definition or an animated group');
        }
        var note = (skipped.length > 0) ? ' Left alone: ' + skipped.join(', ') + '.' : '';
        if (removed.length === 0) {
            return {message: 'There are no two paths to merge in the selection.' + note +
                (note === '' ? ' Convert Shapes to Paths turns other shapes into paths.' : '')};
        }

        var change = {target: macsvg.targetOf(kept.element), set: {d: text(kept.segments) + data}};
        if (context.parameters.holes) {
            if (kept.element.style.getPropertyValue('fill-rule') !== '') {
                kept.element.style.setProperty('fill-rule', 'evenodd');
                change.set.style = kept.element.getAttribute('style');
            } else {
                change.set['fill-rule'] = 'evenodd';
            }
        }
        return {changes: [change], 'delete': removed, message: 'Merged ' + (removed.length + 1) + ' paths into one.' +
            (different ? ' They looked different; the result has the look of the lowest one.' : '') + note +
            (context.hasScripts ? ' This drawing has scripts. Check that they do not use the deleted paths.' : '')};
    }
});
