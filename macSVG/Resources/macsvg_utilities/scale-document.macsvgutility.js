// Scale Document: makes the whole drawing and its canvas larger or smaller.

macsvgUtility({
    name: 'Scale Document',
    description: 'Makes the whole drawing larger or smaller, together with its canvas. "The size it is shown at" ' +
        'changes only the width and height of the svg element, so all coordinates stay as they are. "The coordinates ' +
        'too" also scales the viewBox, and gives each element at the top level a scale transform. Both look the same.',
    usesSelection: false,
    preview: true,
    parameters: [
        {name: 'percent', label: 'Scale (percent)', type: 'number', default: 200, min: 1, slider: [10, 400, 5]},
        {name: 'width', label: 'New width (0: percent)', type: 'number', default: 0, min: 0},
        {name: 'what', label: 'Change', type: 'choice', default: 'the size it is shown at',
            options: ['the size it is shown at', 'the coordinates too']}
    ],

    examples: [
        {title: 'Twice the size',
         drawing: '<rect id="a" x="20" y="20" width="40" height="30" fill="#4e79a7"/><circle id="b" cx="110" cy="62" r="24" fill="#f28e2b"/><rect id="c" x="145" y="98" width="38" height="34" fill="#59a14f"/>'},
        {title: 'Half the size, with the coordinates', parameters: {percent: 50, what: 'the coordinates too'},
         drawing: '<rect id="a" x="20" y="20" width="40" height="30" fill="#4e79a7"/><circle id="b" cx="110" cy="62" r="24" fill="#f28e2b"/><rect id="c" x="145" y="98" width="38" height="34" fill="#59a14f"/>'}
    ],

    run: function (context) {
        var svg = context.svg;
        var p = context.parameters;
        var n = macsvg.formatNumber;
        var box = (svg.getAttribute('viewBox') || '').trim().split(/[\s,]+/).map(Number);
        var hasBox = (box.length === 4 && box.every(isFinite) && box[2] > 0 && box[3] > 0);
        // a width in percent, or none, follows the window that shows the drawing
        function fixedLength(name) {
            var length = macsvg.parseLength(svg.getAttribute(name));
            return (length && length.unit !== '%' && length.value > 0) ? length : null;
        }
        var width = fixedLength('width'), height = fixedLength('height');
        if (!hasBox) {
            if (!width || !height || !/^(px)?$/.test(width.unit) || !/^(px)?$/.test(height.unit)) {
                return {message: 'The svg element has no viewBox, and no width and height in pixels, so the size of the ' +
                    'drawing is not known. Crop to Contents sets them.'};
            }
            box = [0, 0, width.value, height.value];
        }
        var from = width || {value: box[2], unit: ''};
        var scale = Number(p.width) > 0 ? Number(p.width) / from.value : Number(p.percent) / 100;
        if (!(scale > 0) || !isFinite(scale)) {
            return {message: 'The scale must be greater than zero.'};
        }
        if (Math.abs(scale - 1) < 1e-9) {
            return {message: 'Nothing to do: the drawing already has this size.'};
        }
        var to = height || {value: from.value * box[3] / box[2], unit: from.unit};
        var set = {width: n(from.value * scale) + from.unit, height: n(to.value * scale) + to.unit,
            viewBox: box.map(n).join(' ')};
        var changes = [{target: 'root', set: set}];

        if (p.what === 'the coordinates too') {
            var targets = macsvg.topLevelTargets([]);
            // these would replace the new transform, or work outside of it
            var movers = macsvg.allElements().filter(function (element) {
                return element.localName === 'animateTransform' || element.localName === 'animateMotion';
            }).map(function (element) {
                var link = element.getAttribute('href') || element.getAttributeNS('http://www.w3.org/1999/xlink', 'href');
                return link ? document.getElementById(link.replace(/^#/, '')) : element.parentNode;
            });
            var moving = targets.filter(function (element) {
                var style = window.getComputedStyle(element);
                return movers.indexOf(element) >= 0 || element.style.getPropertyValue('transform') ||
                    (style.transform && style.transform !== 'none' && !element.hasAttribute('transform')) ||
                    (style.animationName && style.animationName !== 'none');
            });
            if (moving.length > 0) {
                return {message: 'The coordinates cannot be scaled, because ' + (moving.length === 1 ?
                    'an element at the top level has a transform that is animated or set in its style. Put it in a group' :
                    moving.length + ' elements at the top level have transforms that are animated or set in their style. ' +
                    'Put them in a group') + ' first, or change only the size the drawing is shown at.'};
            }
            set.viewBox = box.map(function (value) { return n(value * scale); }).join(' ');

            // percentages of the canvas would grow twice, so they become numbers
            var LENGTHS = ['x', 'y', 'width', 'height', 'cx', 'cy', 'r', 'rx', 'ry', 'x1', 'y1', 'x2', 'y2'];
            var numbers = {};
            macsvg.allElements().forEach(function (element) {
                if (element === svg) {
                    return;
                }
                for (var node = element; node !== svg; node = node.parentNode) {
                    if (/^(filter|pattern|mask|marker|symbol|linearGradient|radialGradient|clipPath)$/.test(node.localName) ||
                            (node !== element && node.localName === 'svg')) {
                        return;
                    }
                }
                LENGTHS.forEach(function (name) {
                    if (/%\s*$/.test(element.getAttribute(name) || '') && element[name] && element[name].baseVal) {
                        var id = macsvg.targetOf(element);
                        numbers[id] = numbers[id] || {};
                        numbers[id][name] = n(element[name].baseVal.value);
                    }
                });
            });
            targets.forEach(function (element) {
                var id = macsvg.targetOf(element);
                numbers[id] = numbers[id] || {};
                if (element.localName === 'svg') {
                    // web browsers do not all follow a transform here, so its frame is scaled, and its viewBox does the rest
                    ['x', 'y', 'width', 'height'].forEach(function (name) {
                        numbers[id][name] = n(element[name].baseVal.value * scale);
                    });
                    if (!element.hasAttribute('viewBox')) {
                        numbers[id].viewBox = '0 0 ' + n(element.width.baseVal.value) + ' ' + n(element.height.baseVal.value);
                    }
                    return;
                }
                numbers[id].transform = macsvg.prependTransform(element, 'scale(' + Number(scale.toFixed(6)) + ')');
            });
            Object.keys(numbers).forEach(function (id) {
                changes.push({target: id, set: numbers[id]});
            });
        }
        return {changes: changes, message: 'The drawing is now ' + set.width + ' by ' + set.height + '.' +
            (context.hasScripts && p.what === 'the coordinates too' ?
                ' It has scripts. Check that they still work with the new coordinates.' : '')};
    }
});
