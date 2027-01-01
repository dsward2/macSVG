// Align and Distribute: lines up the selected elements, or spaces them evenly.

macsvgUtility({
    name: 'Align and Distribute',
    description: 'Aligns the selected elements to the left, right, top, bottom or center of the group, or spaces ' +
        'them evenly across or down. Select two or more elements first (three or more to distribute). Each ' +
        'element is moved with a transform, so the shapes themselves are not rewritten.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'action', label: 'Action', type: 'choice', default: 'Align left edges',
            options: ['Align left edges', 'Center horizontally', 'Align right edges', 'Align top edges',
                'Center vertically', 'Align bottom edges', 'Distribute horizontally', 'Distribute vertically']}
    ],

    examples: [
        {title: 'Align left edges',
         drawing: '<rect id="a" x="20" y="20" width="40" height="30" fill="#4e79a7"/><circle id="b" cx="110" cy="62" r="24" fill="#f28e2b"/><rect id="c" x="145" y="98" width="38" height="34" fill="#59a14f"/>'},
        {title: 'Center vertically', parameters: {action: 'Center vertically'},
         drawing: '<rect id="a" x="20" y="20" width="40" height="30" fill="#4e79a7"/><circle id="b" cx="110" cy="62" r="24" fill="#f28e2b"/><rect id="c" x="145" y="98" width="38" height="34" fill="#59a14f"/>'},
        {title: 'Distribute horizontally', parameters: {action: 'Distribute horizontally'},
         drawing: '<rect x="10" y="55" width="30" height="40" fill="#4e79a7"/><rect x="48" y="55" width="30" height="40" fill="#f28e2b"/><rect x="95" y="55" width="30" height="40" fill="#59a14f"/><rect x="160" y="55" width="30" height="40" fill="#e15759"/>'}
    ],

    run: function (context) {
        var targets = macsvg.topLevelTargets(context.selectedIds);
        if (context.selectedIds.length === 0 || targets.length < 2) {
            return {message: 'Select two or more elements first.'};
        }
        var items = [];
        targets.forEach(function (element) {
            var box = macsvg.contentBounds(context.svg, {onlyIds: [element.getAttribute('macsvgid')]});
            if (box) {
                items.push({element: element, box: box});
            }
        });
        if (items.length < 2) {
            return {message: 'The selected elements have no visible shapes to align.'};
        }
        var action = context.parameters.action;
        var left = Infinity, right = -Infinity, top = Infinity, bottom = -Infinity;
        items.forEach(function (item) {
            left = Math.min(left, item.box.x);
            right = Math.max(right, item.box.x + item.box.width);
            top = Math.min(top, item.box.y);
            bottom = Math.max(bottom, item.box.y + item.box.height);
        });

        var offsets = items.map(function () { return {dx: 0, dy: 0}; });
        var horizontal = (action === 'Distribute horizontally');
        if (horizontal || action === 'Distribute vertically') {
            if (items.length < 3) {
                return {message: 'Select three or more elements to distribute them.'};
            }
            var order = items.map(function (item, index) { return index; });
            order.sort(function (a, b) {
                return horizontal ? (items[a].box.x - items[b].box.x) : (items[a].box.y - items[b].box.y);
            });
            var total = 0;
            items.forEach(function (item) { total += horizontal ? item.box.width : item.box.height; });
            var gap = ((horizontal ? (right - left) : (bottom - top)) - total) / (items.length - 1);
            var position = horizontal ? left : top;
            order.forEach(function (index) {
                var box = items[index].box;
                if (horizontal) {
                    offsets[index].dx = position - box.x;
                    position += box.width + gap;
                } else {
                    offsets[index].dy = position - box.y;
                    position += box.height + gap;
                }
            });
        } else {
            items.forEach(function (item, index) {
                var box = item.box;
                if (action === 'Align left edges') { offsets[index].dx = left - box.x; }
                else if (action === 'Align right edges') { offsets[index].dx = right - (box.x + box.width); }
                else if (action === 'Center horizontally') { offsets[index].dx = (left + right) / 2 - (box.x + box.width / 2); }
                else if (action === 'Align top edges') { offsets[index].dy = top - box.y; }
                else if (action === 'Align bottom edges') { offsets[index].dy = bottom - (box.y + box.height); }
                else if (action === 'Center vertically') { offsets[index].dy = (top + bottom) / 2 - (box.y + box.height / 2); }
            });
        }

        var changes = [];
        items.forEach(function (item, index) {
            var o = offsets[index];
            if (Math.abs(o.dx) < 0.0005 && Math.abs(o.dy) < 0.0005) {
                return;
            }
            var p = macsvg.offsetInParent(item.element, o.dx, o.dy);
            changes.push({target: macsvg.targetOf(item.element), set: {
                transform: macsvg.prependTransform(item.element,
                    'translate(' + macsvg.formatNumber(p.x) + ' ' + macsvg.formatNumber(p.y) + ')')}});
        });
        if (changes.length === 0) {
            return {message: 'The elements are already in place.'};
        }
        return {changes: changes, message: 'Moved ' + changes.length + ' element' + (changes.length === 1 ? '' : 's') + '.'};
    }
});
