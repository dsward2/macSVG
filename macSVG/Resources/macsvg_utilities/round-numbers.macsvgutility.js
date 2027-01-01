// Round Numbers: shortens the numbers in path data, coordinates, sizes and transforms.

macsvgUtility({
    name: 'Round Numbers',
    description: 'Rounds the numbers in path data (d), points, transform, viewBox and the position, size and ' +
        'stroke attributes of the selected elements, or of the whole document, to a number of decimals. ' +
        'This makes files smaller, and it can slightly change shapes, so check the result.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'decimals', label: 'Decimals', type: 'number', default: 2, min: 0, max: 6, slider: [0, 6, 1]}
    ],

    examples: [
        {title: 'Two decimals', show: 'code',
         drawing: '<path d="M20.123456 30.98765 L80.55555 31.00001 C90.424242 60.77777 50.1 90.98989 20.123456 70.5"/><circle cx="140.33333" cy="60.66667" r="29.999999"/>'},
        {title: 'Whole numbers', parameters: {decimals: 0}, show: 'code',
         drawing: '<path d="M20.123456 30.98765 L80.55555 31.00001 L50.1 90.98989 Z"/>'}
    ],

    run: function (context) {
        var decimals = Math.max(0, Math.min(6, Math.round(Number(context.parameters.decimals))));
        if (isNaN(decimals)) {
            decimals = 2;
        }
        var names = ['d', 'points', 'transform', 'viewBox', 'x', 'y', 'width', 'height', 'cx', 'cy', 'r', 'rx',
            'ry', 'x1', 'y1', 'x2', 'y2', 'stroke-width', 'stroke-dasharray', 'stroke-dashoffset', 'offset'];
        var numberPattern = /-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/gi;

        function round(text) {
            var number = parseFloat(text);
            var value = number.toFixed(decimals);
            if (value.indexOf('.') >= 0) {
                value = value.replace(/0+$/, '').replace(/\.$/, '');
            }
            if (value === '-0') {
                value = '0';
            }
            // .5 is not made longer
            return (Number(value) === number && text.length <= value.length) ? text : value;
        }

        // Numbers can follow each other without a space, as in 1.6.7 or 10-.2. They get one if they would run together
        // after rounding. In an arc, the two flags are single digits that need no space after them, as in a5 5 0 01.5.5.
        function roundAll(text, isArc) {
            var result = '';
            var end = 0;            // of the number before, in text
            var previous = null;    // that number, rounded; null after a flag
            var match;
            numberPattern.lastIndex = 0;
            for (var index = 0; (match = numberPattern.exec(text)) !== null; index++) {
                var isFlag = isArc && (index % 7 === 3 || index % 7 === 4);
                var value = isFlag ? match[0].charAt(0) : round(match[0]);
                var between = text.slice(end, match.index);
                if (between === '' && previous !== null &&
                        (/^\d/.test(value) || (value.charAt(0) === '.' && previous.indexOf('.') < 0))) {
                    between = ' ';
                }
                result += between + value;
                end = match.index + (isFlag ? 1 : match[0].length);
                numberPattern.lastIndex = end;
                previous = isFlag ? null : value;
            }
            return result + text.slice(end);
        }

        function roundPathData(text) {
            return text.replace(/([a-df-z])([^a-df-z]*)/gi, function (all, command, numbers) {
                return command + roundAll(numbers, command === 'A' || command === 'a');
            });
        }

        var changes = [];
        var changedValues = 0;
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            var set = {};
            names.forEach(function (name) {
                var old = element.getAttribute(name);
                if (old === null) {
                    return;
                }
                var rounded = (name === 'd') ? roundPathData(old) : roundAll(old, false);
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
        return {changes: changes, message: 'Rounded ' + changedValues + ' attribute' + (changedValues === 1 ? '' : 's') +
            ' in ' + changes.length + ' element' + (changes.length === 1 ? '' : 's') + '.'};
    }
});
