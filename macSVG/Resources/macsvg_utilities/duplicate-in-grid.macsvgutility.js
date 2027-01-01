// Duplicate in Grid: makes copies of the selected elements in rows and columns.

macsvgUtility({
    name: 'Duplicate in Grid',
    description: 'Copies the selected elements into a grid of columns and rows. The spacing is the gap between ' +
        'copies, measured from the edges of the selection, so the copies do not overlap when the gap is zero ' +
        'or more. The original stays in the first cell. Select the elements first.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'columns', label: 'Columns', type: 'number', default: 3, min: 1, max: 50,
            slider: [1, 20, 1]},
        {name: 'rows', label: 'Rows', type: 'number', default: 3, min: 1, max: 50,
            slider: [1, 20, 1]},
        {name: 'gapX', label: 'Horizontal gap', type: 'number', default: 10, slider: [0, 100, 1]},
        {name: 'gapY', label: 'Vertical gap', type: 'number', default: 10, slider: [0, 100, 1]}
    ],

    examples: [
        {title: 'Three by three',
         drawing: '<rect x="20" y="15" width="40" height="30" rx="5" fill="#4e79a7"/>'},
        {title: 'Five columns, close together', parameters: {columns: 5, rows: 2, gapX: 2, gapY: 8},
         drawing: '<circle cx="35" cy="45" r="15" fill="#f28e2b"/>'}
    ],

    run: function (context) {
        var columns = Math.max(1, Math.min(50, Math.round(Number(context.parameters.columns))));
        var rows = Math.max(1, Math.min(50, Math.round(Number(context.parameters.rows))));
        var gapX = Number(context.parameters.gapX) || 0;
        var gapY = Number(context.parameters.gapY) || 0;
        if (context.selectedIds.length === 0) {
            return {message: 'Select the elements to copy first.'};
        }
        if (columns * rows === 1) {
            return {message: 'One column and one row would make no copies.'};
        }
        var targets = macsvg.topLevelTargets(context.selectedIds);
        var box = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
        if (targets.length === 0 || !box) {
            return {message: 'The selected elements have no visible shapes to copy.'};
        }
        var stepX = box.width + gapX;
        var stepY = box.height + gapY;
        var serializer = new XMLSerializer();
        var add = [];
        for (var row = 0; row < rows; row++) {
            for (var column = 0; column < columns; column++) {
                if (row === 0 && column === 0) {
                    continue;
                }
                targets.forEach(function (element) {
                    var p = macsvg.offsetInParent(element, column * stepX, row * stepY);
                    var copy = element.cloneNode(true);
                    copy.setAttribute('transform', macsvg.prependTransform(element,
                        'translate(' + macsvg.formatNumber(p.x) + ' ' + macsvg.formatNumber(p.y) + ')'));
                    var text = serializer.serializeToString(copy)
                        .replace(/\s+macsvgid="[^"]*"/g, '')
                        .replace(/\s+xmlns="http:\/\/www\.w3\.org\/2000\/svg"/g, '');
                    var parent = element.parentNode;
                    add.push({parent: (parent === document.documentElement) ? 'root' : macsvg.targetOf(parent), svg: text});
                });
            }
        }
        return {add: add, message: 'Added ' + add.length + ' cop' + (add.length === 1 ? 'y' : 'ies') + '.'};
    }
});
