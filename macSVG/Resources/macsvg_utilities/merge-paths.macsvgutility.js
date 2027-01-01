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
    preview: true,
    parameters: [
        {name: 'holes', label: 'Cut holes where the paths overlap', type: 'boolean', default: false},
        {name: 'decimals', label: 'Decimals', type: 'number', default: 3, min: 0, max: 6, slider: [0, 6, 1]}
    ],

    examples: [
        {title: 'Two paths become one', show: 'code',
         drawing: '<path d="M20 20 L80 20 L50 70 Z" fill="#4e79a7"/><path d="M110 20 L170 20 L140 70 Z" fill="#4e79a7"/>'},
        {title: 'Inner paths cut holes', parameters: {holes: true},
         drawing: '<path d="M30 20 L170 20 L170 130 L30 130 Z" fill="#4e79a7"/><path d="M70 50 L130 50 L130 100 L70 100 Z" fill="#f28e2b"/>'}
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

        function text(segments) {
            return segments.map(function (segment) {
                return segment[0] + segment.slice(1).map(n).join(' ');
            }).join('');
        }

        var referenced = macsvg.referencedIds();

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
            var segments = macsvg.parsePath(element.getAttribute('d') || '');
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
            data += text(macsvg.transformPath(item.segments, kept.matrix.inverse().multiply(item.matrix)));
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
