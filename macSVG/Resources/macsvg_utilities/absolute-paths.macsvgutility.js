// Convert Paths to Absolute Coordinates: rewrites relative path commands, such as l and c, as absolute ones.

macsvgUtility({
    name: 'Convert Paths to Absolute Coordinates',
    description: 'Path commands in lower case give positions relative to the point before. This rewrites them in upper case, ' +
        'with positions in the drawing, which are easier to read and edit. The kind of each command stays the same, and so ' +
        'does the shape. It changes the paths in the selection, or in the whole document.',
    usesSelection: true,
    preview: true,
    parameters: [],

    run: function (context) {
        var COUNT = {M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0};
        // which numbers are an x or a y; the others, such as the radii of an arc, stay as they are
        var AXES = {M: 'xy', L: 'xy', H: 'x', V: 'y', C: 'xyxyxy', S: 'xyxy', Q: 'xyxy', T: 'xy', A: '.....xy', Z: ''};

        // the data with absolute commands, or null if it has an error
        function absolute(d) {
            var rest = d.replace(/^\s+/, '');
            var x = 0, y = 0, startX = 0, startY = 0, command = '';
            var out = [];
            while (rest !== '') {
                var hasLetter = /^[MLHVCSQTAZ]/i.test(rest);
                if (hasLetter) {
                    command = rest.charAt(0);
                    rest = rest.slice(1);
                } else if (command === '' || /z/i.test(command)) {
                    return null;
                }
                var type = command.toUpperCase();
                var relative = (command !== type);
                if (out.length === 0 && type !== 'M') {
                    return null;
                }
                var words = [];
                for (var i = 0; i < COUNT[type]; i++) {
                    var isFlag = (type === 'A' && (i === 3 || i === 4));
                    var match = (isFlag ? /^[\s,]*([01])/ :
                        /^[\s,]*([-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)/).exec(rest);
                    if (!match) {
                        return null;
                    }
                    rest = rest.slice(match[0].length);
                    words.push(match[1]);
                }
                rest = rest.replace(/^[\s,]+/, '');

                var axes = AXES[type];
                var endX = x, endY = y;
                words = words.map(function (word, index) {
                    var axis = axes.charAt(index);
                    var value = parseFloat(word);
                    if (relative && axis !== '.') {
                        value += (axis === 'x') ? x : y;
                        word = String(Number(value.toFixed(6)) || 0);
                    }
                    if (axis === 'x') { endX = value; }
                    if (axis === 'y') { endY = value; }
                    return word;
                });
                x = endX;
                y = endY;
                if (type === 'M') {
                    startX = x;
                    startY = y;
                } else if (type === 'Z') {
                    x = startX;
                    y = startY;
                }
                var text = '';
                if (type === 'A') {
                    text = words[0] + ',' + words[1] + ' ' + words[2] + ' ' + words[3] + ',' + words[4] + ' ' +
                        words[5] + ',' + words[6];
                } else {
                    words.forEach(function (word, index) {
                        text += (index === 0 ? '' : (index % 2 === 1 ? ',' : ' ')) + word;
                    });
                }
                out.push(type + text);
                if (type === 'M') {
                    command = relative ? 'l' : 'L';     // more numbers after a moveto are lines
                }
            }
            return out.join(' ');
        }

        var changes = [], already = 0, unreadable = 0;
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            var d = (element.localName === 'path') ? element.getAttribute('d') : null;
            if (!d || d.trim() === '' || d.trim() === 'none') {
                return;
            }
            var data = absolute(d);
            if (data === null) {
                unreadable++;
            } else if (!/[mlhvcsqta]/.test(d)) {
                already++;
            } else {
                changes.push({target: macsvg.targetOf(element), set: {d: data}});
            }
        });

        function paths(count) {
            return count + ' path' + (count === 1 ? '' : 's');
        }
        var message = (changes.length > 0) ? 'Converted ' + paths(changes.length) + '.' :
            (already + unreadable > 0) ? 'There are no relative paths to convert.' : 'There are no paths to convert.';
        if (already > 0 && changes.length > 0) {
            message += ' ' + paths(already) + (already === 1 ? ' was' : ' were') + ' absolute already.';
        }
        if (unreadable > 0) {
            message += ' Left alone: ' + paths(unreadable) + ' with an error in the data.';
        }
        return {changes: changes, message: message};
    }
});
