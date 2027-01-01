// macSVG utility helpers. This file is loaded in front of every utility, in the hidden web view that
// runs it, and defines the global object "macsvg". It is not a utility itself.
//
// A utility reads the document, here a copy of it with its scripts removed, and returns a list of
// changes. macSVG applies the changes to the real document as one Undo step.

var macsvg = (function () {
    'use strict';

    // elements that are never drawn directly, or whose children are not part of the drawing
    var NOT_DRAWN = {defs: 1, clipPath: 1, mask: 1, pattern: 1, marker: 1, symbol: 1, linearGradient: 1,
        radialGradient: 1, filter: 1, style: 1, script: 1, title: 1, desc: 1, metadata: 1};

    // elements that have a box of their own
    var HAS_BOX = {path: 1, rect: 1, circle: 1, ellipse: 1, line: 1, polyline: 1, polygon: 1,
        text: 1, image: 1, use: 1, foreignObject: 1};

    // "12.5" -> "12.5", 12.50001 -> "12.5", at most 3 decimals and no trailing zeros
    function formatNumber(value) {
        var text = Number(value).toFixed(3);
        if (text.indexOf('.') >= 0) {
            text = text.replace(/0+$/, '').replace(/\.$/, '');
        }
        return (text === '-0') ? '0' : text;
    }

    // whether the text can be used as a fill or stroke, such as red, #36c, none or url(#gradient)
    function isColor(text) {
        var style = document.createElementNS('http://www.w3.org/2000/svg', 'path').style;
        style.setProperty('fill', String(text).trim());
        return style.getPropertyValue('fill') !== '';
    }

    // The red, green, blue and alpha of any color, each from 0 to 255; null for none or a gradient
    function colorParts(text) {
        var probe = document.createElementNS('http://www.w3.org/2000/svg', 'path');
        probe.style.setProperty('fill', String(text).trim());
        if (probe.style.getPropertyValue('fill') === '') {
            return null;
        }
        document.documentElement.appendChild(probe);
        var match = /^rgba?\(([\d.]+), ([\d.]+), ([\d.]+)(?:, ([\d.]+))?\)$/.exec(window.getComputedStyle(probe).fill);
        document.documentElement.removeChild(probe);
        return match ? [Number(match[1]), Number(match[2]), Number(match[3]),
            (match[4] === undefined) ? 255 : Math.round(Number(match[4]) * 255)] : null;
    }

    // '#rrggbb' from such a list, or '#rrggbbaa' if the alpha is less than 255
    function colorFromParts(parts) {
        var count = (parts.length > 3 && Math.round(parts[3]) < 255) ? 4 : 3;
        return '#' + parts.slice(0, count).map(function (value) {
            var whole = Math.max(0, Math.min(255, Math.round(value)));
            return (whole < 16 ? '0' : '') + whole.toString(16);
        }).join('');
    }

    // The color between two lists: share 0 is the first, 1 the second
    function mixColors(first, second, share) {
        return colorFromParts(first.map(function (value, i) {
            return value + (second[i] - value) * share;
        }));
    }

    // Writes see-through colors as older programs know them: fill="#ff000080" becomes fill="#ff0000" fill-opacity="0.502".
    // For use on the text of new elements. Where the opacity would reach other elements inside, the color stays as it is.
    function splitAlpha(text) {
        if (/="#[0-9a-f]{8}"/i.test(text) === false) {
            return text;
        }
        var parsed = new DOMParser().parseFromString('<svg xmlns="http://www.w3.org/2000/svg" ' +
            'xmlns:xlink="http://www.w3.org/1999/xlink">' + text + '</svg>', 'image/svg+xml');
        var elements = Array.prototype.slice.call(parsed.documentElement.getElementsByTagName('*')), index = -1;
        var tag = /<(?:!--[\s\S]*?--|!\[CDATA\[[\s\S]*?\]\]|[A-Za-z_][\w:.-]*(?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*\s*\/?)>/g;
        if (parsed.getElementsByTagName('parsererror').length > 0 ||
                (text.match(tag) || []).filter(function (one) { return one[1] !== '!'; }).length !== elements.length) {
            return text;
        }
        return text.replace(tag, function (one) {
            if (one[1] === '!') {
                return one;
            }
            index += 1;
            var element = elements[index];
            return one.replace(/(\s)(fill|stroke|stop-color|flood-color)="(#[0-9a-f]{6})([0-9a-f]{2})"/gi, function (all, space, name, color, alpha) {
                var opacity = name.replace('-color', '') + '-opacity', isInherited = (name === 'fill' || name === 'stroke');
                if (element.hasAttribute(opacity) || element.hasAttribute('style') || element.querySelector('[style], [attributeName="' + name + '"], [attributeName="' + opacity + '"]') ||
                        (isInherited && element.querySelector('[' + name + '], [' + opacity + ']'))) {
                    return all;
                }
                for (var up = element.parentNode; isInherited && up && up.getAttribute; up = up.parentNode) {
                    if (up.hasAttribute(opacity) || up.hasAttribute('style')) {
                        return all;
                    }
                }
                return space + name + '="' + color + '" ' + opacity + '="' + formatNumber(parseInt(alpha, 16) / 255) + '"';
            });
        });
    }

    // text for use inside the double quotes of an attribute
    function escapeAttribute(text) {
        return String(text).trim().replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
    }

    // An id that the document does not have: prefix and the first free number. For several new elements, pass the same
    // object as used each time, so that they get different ids.
    function freeId(prefix, used) {
        var number = 1;
        while (document.getElementById(prefix + number) || (used && used[prefix + number])) {
            number++;
        }
        if (used) {
            used[prefix + number] = true;
        }
        return prefix + number;
    }

    // The page in user units, as [x, y, width, height]: the viewBox, or the size of the document
    function pageBox() {
        var svg = document.documentElement;
        var box = (svg.getAttribute('viewBox') || '').trim().split(/[\s,]+/).map(Number);
        if (box.length !== 4 || !(box[2] > 0) || !(box[3] > 0)) {
            box = [0, 0, svg.width.baseVal.value, svg.height.baseVal.value];
        }
        return (box[2] > 0 && box[3] > 0) ? box : [0, 0, 400, 400];
    }

    // Fills shapes, or the page if ids is empty, with a new pattern or gradient: its id, its SVG, and a prefix for the id of
    // the rectangle behind the drawing. Returns {changes, add} for the result of a utility, or null if the selection has
    // nothing to fill.
    function fillWith(ids, paintId, paint, backgroundPrefix) {
        var svg = document.documentElement, changes = [], add = [], fill = 'url(#' + paintId + ')';
        var canBeFilled = {path: 1, rect: 1, circle: 1, ellipse: 1, polyline: 1, polygon: 1, text: 1};
        elementsInScope(ids).forEach(function (element) {
            if (ids.length === 0 || !canBeFilled[element.localName] ||
                    element.closest('defs, pattern, clipPath, mask, marker, symbol')) {
                return;
            }
            // in a selected group, lines without a fill stay as they are
            if (ids.indexOf(element.getAttribute('macsvgid')) < 0 && window.getComputedStyle(element).fill === 'none') {
                return;
            }
            var set = {};
            element.setAttribute('fill', fill);
            if (window.getComputedStyle(element).fill.indexOf(paintId) >= 0) {
                set.fill = fill;
            } else {        // a style is stronger than the attribute
                element.style.setProperty('fill', fill);
                set.style = element.getAttribute('style');
            }
            changes.push({target: targetOf(element), set: set});
        });
        if (ids.length > 0 && changes.length === 0) {
            return null;
        }
        var firstDrawn = topLevelTargets([])[0], before = firstDrawn ? targetOf(firstDrawn) : undefined;
        var defs = Array.prototype.filter.call(svg.children, function (element) { return element.localName === 'defs'; })[0];
        add.push(defs ? {parent: targetOf(defs), svg: paint} : {parent: 'root', svg: '<defs>' + paint + '</defs>', before: before});
        if (ids.length === 0) {
            var box = pageBox().map(function (value) { return String(Number(value.toFixed(4)) || 0); });
            add.push({parent: 'root', before: before, svg: '<rect id="' + freeId(backgroundPrefix) + '" x="' + box[0] + '" y="' + box[1] +
                '" width="' + box[2] + '" height="' + box[3] + '" fill="' + fill + '"/>'});
        }
        return {changes: changes, add: add};
    }

    // Where to add a new element: the selected group, or the closest group around the first selected element, as the
    // parent of an entry of add; 'root' if there is none.
    function groupOf(ids) {
        var node = allElements().filter(function (element) {
            return ids && ids.indexOf(element.getAttribute('macsvgid')) >= 0;
        })[0];
        while (node && node.nodeType === 1 && node !== document.documentElement) {
            if (node.localName === 'g' || node.localName === 'svg') {
                return targetOf(node);
            }
            node = node.parentNode;
        }
        return 'root';
    }

    // splits "120px" into {value: 120, unit: "px"}; null if there is no number
    function parseLength(text) {
        var match = /^\s*(-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?)\s*([a-z%]*)\s*$/i.exec(text || '');
        return match ? {value: parseFloat(match[1]), unit: match[2]} : null;
    }

    // the macsvgid that identifies an element in the change list; "root" for the svg element
    function targetOf(element) {
        return (element === document.documentElement) ? 'root' : element.getAttribute('macsvgid');
    }

    // every element of the document in document order, starting with the root
    function allElements() {
        return Array.prototype.slice.call(document.getElementsByTagName('*'));
    }

    // the elements with the given macsvgids and everything inside them; all elements if ids is empty
    function elementsInScope(ids) {
        if (!ids || ids.length === 0) {
            return allElements();
        }
        return allElements().filter(function (element) {
            for (var node = element; node && node.nodeType === 1; node = node.parentNode) {
                if (ids.indexOf(node.getAttribute('macsvgid')) >= 0) {
                    return true;
                }
            }
            return false;
        });
    }

    // The bounds of the visible shapes, text and images in the user units of the root element,
    // including half of each stroke width: {x, y, width, height}, or null if there is nothing to measure.
    // options.onlyIds limits the measurement to the elements with those macsvgids and their children.
    function contentBounds(svg, options) {
        var onlyIds = (options && options.onlyIds) || [];
        var limited = onlyIds.length > 0;
        var screenMatrix = svg.getScreenCTM();
        if (!screenMatrix) {
            return null;
        }
        var inverse = screenMatrix.inverse();
        var minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;

        function addPoint(matrix, x, y) {
            var px = matrix.a * x + matrix.c * y + matrix.e;
            var py = matrix.b * x + matrix.d * y + matrix.f;
            minX = Math.min(minX, px);
            maxX = Math.max(maxX, px);
            minY = Math.min(minY, py);
            maxY = Math.max(maxY, py);
        }

        function visit(element, selected) {
            if (element.nodeType !== 1) {
                return;
            }
            var name = element.localName;
            if (NOT_DRAWN[name]) {
                return;
            }
            var style = window.getComputedStyle(element);
            if (style.display === 'none') {
                return;
            }
            if (!selected && limited && onlyIds.indexOf(element.getAttribute('macsvgid')) >= 0) {
                selected = true;
            }
            if (HAS_BOX[name] && (selected || !limited) && element !== svg) {
                var box = null;
                try {
                    box = element.getBBox();
                } catch (error) {
                    box = null;
                }
                var elementMatrix = element.getScreenCTM();
                if (box && elementMatrix && (box.width > 0 || box.height > 0 || name === 'line' || name === 'path')) {
                    var half = 0;
                    if (style.stroke !== 'none' && name !== 'image' && name !== 'text') {
                        half = (parseFloat(style.strokeWidth) || 0) / 2;
                    }
                    var matrix = inverse.multiply(elementMatrix);
                    addPoint(matrix, box.x - half, box.y - half);
                    addPoint(matrix, box.x + box.width + half, box.y - half);
                    addPoint(matrix, box.x - half, box.y + box.height + half);
                    addPoint(matrix, box.x + box.width + half, box.y + box.height + half);
                }
            }
            if (name !== 'use' && name !== 'foreignObject') {
                for (var child = element.firstChild; child; child = child.nextSibling) {
                    visit(child, selected);
                }
            }
        }

        visit(svg, false);
        if (minX === Infinity) {
            return null;
        }
        return {x: minX, y: minY, width: maxX - minX, height: maxY - minY};
    }

    // The elements to move, scale or copy: the selected elements that are not inside another selected
    // element, or, with no selection, the drawn children of the root element.
    function topLevelTargets(ids) {
        if (ids && ids.length > 0) {
            var chosen = allElements().filter(function (element) {
                return ids.indexOf(element.getAttribute('macsvgid')) >= 0 && element !== document.documentElement;
            });
            return chosen.filter(function (element) {
                for (var node = element.parentNode; node && node.nodeType === 1; node = node.parentNode) {
                    if (chosen.indexOf(node) >= 0) {
                        return false;
                    }
                }
                return true;
            });
        }
        return Array.prototype.filter.call(document.documentElement.children, function (element) {
            return !NOT_DRAWN[element.localName];
        });
    }

    // the matrix that converts the coordinates inside element's parent to root user units
    function parentToRoot(element) {
        var svg = document.documentElement;
        var parentMatrix = element.parentNode.getScreenCTM ? element.parentNode.getScreenCTM() : null;
        var rootMatrix = svg.getScreenCTM();
        if (!parentMatrix || !rootMatrix) {
            return null;
        }
        return rootMatrix.inverse().multiply(parentMatrix);
    }

    // a root-units offset (dx, dy) as an offset in the coordinates of element's parent
    function offsetInParent(element, dx, dy) {
        var matrix = parentToRoot(element);
        if (!matrix) {
            return {x: dx, y: dy};
        }
        var inverse = matrix.inverse();
        return {x: inverse.a * dx + inverse.c * dy, y: inverse.b * dx + inverse.d * dy};
    }

    // a root-units point as a point in the coordinates of element's parent
    function pointInParent(element, x, y) {
        var matrix = parentToRoot(element);
        if (!matrix) {
            return {x: x, y: y};
        }
        var inverse = matrix.inverse();
        return {x: inverse.a * x + inverse.c * y + inverse.e, y: inverse.b * x + inverse.d * y + inverse.f};
    }

    // puts a transform in front of the element's own transform attribute, so it is applied last
    function prependTransform(element, text) {
        var old = element.getAttribute('transform');
        return old ? (text + ' ' + old) : text;
    }

    // The path data as absolute M, L, C, Q, A and Z segments: [['M', x, y], ...]. Like a browser, it stops
    // at the first error and keeps what came before.
    function parsePath(d) {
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

    // an elliptical arc from x1, y1, a segment as from parsePath, as cubic curves (SVG 1.1, appendix F.6)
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

    function transformPath(segments, m) {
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

    // ids that something refers to: url(#id), href, a style rule, or animation timing
    function referencedIds() {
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
        return referenced;
    }

    // the path data of a rect, circle, ellipse, line, polyline or polygon; null if it has no size. n turns a
    // number into text.
    function shapePathData(element, n) {
        var name = element.localName;
        if (name === 'rect') {
            var x = element.x.baseVal.value, y = element.y.baseVal.value;
            var w = element.width.baseVal.value, h = element.height.baseVal.value;
            if (!(w > 0) || !(h > 0)) {
                return null;
            }
            var hasRx = element.hasAttribute('rx') && element.rx.baseVal.value >= 0;
            var hasRy = element.hasAttribute('ry') && element.ry.baseVal.value >= 0;
            var rx = hasRx ? element.rx.baseVal.value : (hasRy ? element.ry.baseVal.value : 0);
            var ry = hasRy ? element.ry.baseVal.value : rx;
            rx = Math.min(rx, w / 2);
            ry = Math.min(ry, h / 2);
            if (rx === 0 || ry === 0) {
                return 'M' + n(x) + ' ' + n(y) + 'H' + n(x + w) + 'V' + n(y + h) + 'H' + n(x) + 'Z';
            }
            return 'M' + n(x + rx) + ' ' + n(y) + 'H' + n(x + w - rx) +
                'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x + w) + ' ' + n(y + ry) + 'V' + n(y + h - ry) +
                'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x + w - rx) + ' ' + n(y + h) + 'H' + n(x + rx) +
                'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x) + ' ' + n(y + h - ry) + 'V' + n(y + ry) +
                'A' + n(rx) + ' ' + n(ry) + ' 0 0 1 ' + n(x + rx) + ' ' + n(y) + 'Z';
        }
        if (name === 'circle' || name === 'ellipse') {
            var cx = element.cx.baseVal.value, cy = element.cy.baseVal.value;
            var radiusX = (name === 'circle') ? element.r.baseVal.value : element.rx.baseVal.value;
            var radiusY = (name === 'circle') ? radiusX : element.ry.baseVal.value;
            if (!(radiusX > 0) || !(radiusY > 0)) {
                return null;
            }
            return 'M' + n(cx - radiusX) + ' ' + n(cy) +
                'A' + n(radiusX) + ' ' + n(radiusY) + ' 0 1 0 ' + n(cx + radiusX) + ' ' + n(cy) +
                'A' + n(radiusX) + ' ' + n(radiusY) + ' 0 1 0 ' + n(cx - radiusX) + ' ' + n(cy) + 'Z';
        }
        if (name === 'line') {
            return 'M' + n(element.x1.baseVal.value) + ' ' + n(element.y1.baseVal.value) +
                'L' + n(element.x2.baseVal.value) + ' ' + n(element.y2.baseVal.value);
        }
        var points = element.points;
        if (!points || points.numberOfItems < 2) {
            return null;
        }
        var d = '';
        for (var i = 0; i < points.numberOfItems; i++) {
            var p = points.getItem(i);
            d += ((i === 0) ? 'M' : 'L') + n(p.x) + ' ' + n(p.y);
        }
        return (name === 'polygon') ? d + 'Z' : d;
    }

    // Combines shapes as filled areas: operation is 'unite', 'subtract' (the others from the first), 'intersect' or
    // 'exclude'. shapes is an array of {segments, evenOdd}, with segments as from parsePath. Returns the segments
    // of the result, an empty array if nothing is left, or null if it could not be made. macOS does the work.
    function combinePaths(operation, shapes) {
        return __macsvgCombinePaths(operation, shapes.map(function (shape) {
            var x = 0, y = 0, segments = [];
            shape.segments.forEach(function (segment) {
                segments = segments.concat((segment[0] === 'A') ? arcToCurves(x, y, segment) : [segment]);
                if (segment[0] !== 'Z') {
                    x = segment[segment.length - 2];
                    y = segment[segment.length - 1];
                }
            });
            return {segments: segments, evenOdd: !!shape.evenOdd};
        })) || null;
    }

    return {
        parsePath: parsePath,
        pageBox: pageBox,
        fillWith: fillWith,
        transformPath: transformPath,
        arcToCurves: arcToCurves,
        shapePathData: shapePathData,
        combinePaths: combinePaths,
        referencedIds: referencedIds,
        parentToRoot: parentToRoot,
        topLevelTargets: topLevelTargets,
        offsetInParent: offsetInParent,
        pointInParent: pointInParent,
        prependTransform: prependTransform,
        formatNumber: formatNumber,
        isColor: isColor,
        colorParts: colorParts,
        colorFromParts: colorFromParts,
        mixColors: mixColors,
        splitAlpha: splitAlpha,
        escapeAttribute: escapeAttribute,
        freeId: freeId,
        groupOf: groupOf,
        parseLength: parseLength,
        targetOf: targetOf,
        allElements: allElements,
        elementsInScope: elementsInScope,
        contentBounds: contentBounds
    };
}());
