// Transform Around Center: scales, rotates or flips the selection about its center.

macsvgUtility({
    name: 'Transform Around Center',
    description: 'Scales, rotates and optionally flips the selected elements about the center of their combined ' +
        'bounds. With nothing selected it transforms the whole drawing. Each element gets a transform ' +
        'attribute, so the shapes themselves are not rewritten.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'scale', label: 'Scale (percent)', type: 'number', default: 100, min: 1, slider: [10, 300, 5]},
        {name: 'rotate', label: 'Rotate (degrees)', type: 'number', default: 0, slider: [-180, 180, 1]},
        {name: 'flip', label: 'Flip', type: 'choice', default: 'none',
            options: ['none', 'left to right', 'top to bottom']}
    ],

    run: function (context) {
        var scale = Number(context.parameters.scale) / 100;
        var angle = Number(context.parameters.rotate) || 0;
        var flip = context.parameters.flip;
        if (!(scale > 0)) {
            return {message: 'The scale must be greater than zero.'};
        }
        if (scale === 1 && angle === 0 && flip === 'none') {
            return {message: 'Nothing to do: the scale is 100%, the rotation is 0 and there is no flip.'};
        }
        var targets = macsvg.topLevelTargets(context.selectedIds);
        var box = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
        if (targets.length === 0 || !box) {
            return {message: 'There is nothing to transform.'};
        }
        var cx = box.x + box.width / 2;
        var cy = box.y + box.height / 2;
        var sx = scale * (flip === 'left to right' ? -1 : 1);
        var sy = scale * (flip === 'top to bottom' ? -1 : 1);
        var f = macsvg.formatNumber;

        var changes = targets.map(function (element) {
            var c = macsvg.pointInParent(element, cx, cy);
            var text = 'translate(' + f(c.x) + ' ' + f(c.y) + ')';
            if (angle !== 0) {
                text += ' rotate(' + f(angle) + ')';
            }
            text += ' scale(' + f(sx) + (sx === sy ? '' : ' ' + f(sy)) + ') translate(' + f(-c.x) + ' ' + f(-c.y) + ')';
            return {target: macsvg.targetOf(element), set: {transform: macsvg.prependTransform(element, text)}};
        });
        return {changes: changes, message: 'Transformed ' + changes.length + ' element' + (changes.length === 1 ? '' : 's') + '.'};
    }
});
