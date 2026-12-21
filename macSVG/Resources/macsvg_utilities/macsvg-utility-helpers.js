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

    return {
        topLevelTargets: topLevelTargets,
        offsetInParent: offsetInParent,
        pointInParent: pointInParent,
        prependTransform: prependTransform,
        formatNumber: formatNumber,
        parseLength: parseLength,
        targetOf: targetOf,
        allElements: allElements,
        elementsInScope: elementsInScope,
        contentBounds: contentBounds
    };
}());
