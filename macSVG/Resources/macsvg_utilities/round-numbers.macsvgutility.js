// Round Numbers: shortens the numbers in path data, coordinates, sizes and transforms.

macsvgUtility({
    name: 'Round Numbers',
    description: 'Rounds the numbers in path data (d), points, transform, viewBox and the position, size and ' +
        'stroke attributes of the selected elements, or of the whole document, to a number of decimals. ' +
        'This makes files smaller, and it can slightly change shapes, so check the result.',
    usesSelection: true,
    parameters: [
        {name: 'decimals', label: 'Decimals', type: 'number', default: 2, min: 0, max: 6}
    ],

    run: function (context) {
        var decimals = Math.max(0, Math.min(6, Math.round(Number(context.parameters.decimals))));
        if (isNaN(decimals)) {
            decimals = 2;
        }
        var names = ['d', 'points', 'transform', 'viewBox', 'x', 'y', 'width', 'height', 'cx', 'cy', 'r', 'rx',
            'ry', 'x1', 'y1', 'x2', 'y2', 'stroke-width', 'stroke-dasharray', 'stroke-dashoffset', 'offset'];
        var numberPattern = /-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/gi;

        var changes = [];
        var changedValues = 0;
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            var set = {};
            names.forEach(function (name) {
                var old = element.getAttribute(name);
                if (old === null) {
                    return;
                }
                var rounded = old.replace(numberPattern, function (text) {
                    var number = parseFloat(text);
                    var value = number.toFixed(decimals);
                    if (value.indexOf('.') >= 0) {
                        value = value.replace(/0+$/, '').replace(/\.$/, '');
                    }
                    return (value === '-0') ? '0' : value;
                });
                if (rounded !== old) {
                    set[name] = rounded;
                    changedValues++;
                }
            });
            if (Object.keys(set).length > 0) {
                changes.push({target: macsvg.targetOf(element), set: set});
            }
        });

        if (changes.length === 0) {
            return {message: 'No numbers needed rounding.'};
        }
        return {changes: changes};
    }
});
