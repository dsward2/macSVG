// Crop to Contents: sets the viewBox, width and height of the document to the bounds of its drawing.

macsvgUtility({
    name: 'Crop to Contents',
    description: 'Sets the viewBox, width and height of the document to the bounds of its drawing, ' +
        'including stroke widths. Elements keep their coordinates and the width and height keep the ' +
        "document's scale. A background rectangle that fills the document counts as part of the drawing.",
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'margin', label: 'Margin (user units)', type: 'number', default: 0, min: 0,
            slider: [0, 100, 1]}
    ],

    examples: [
        {title: 'Close around the drawing',
         drawing: '<circle cx="85" cy="65" r="25" fill="#e15759"/><rect x="100" y="70" width="45" height="30" fill="#4e79a7"/>'},
        {title: 'With a margin', parameters: {margin: 12},
         drawing: '<circle cx="85" cy="65" r="25" fill="#e15759"/><rect x="100" y="70" width="45" height="30" fill="#4e79a7"/>'}
    ],

    run: function (context) {
        var svg = context.svg;
        var bounds = macsvg.contentBounds(svg, {onlyIds: context.selectedIds});
        if (!bounds) {
            return {message: 'The document has no visible shapes, text or images to measure.'};
        }

        var margin = Math.max(0, Number(context.parameters.margin) || 0);
        var x = bounds.x - margin;
        var y = bounds.y - margin;
        var width = bounds.width + 2 * margin;
        var height = bounds.height + 2 * margin;

        // keep the scale between the width and height attributes and the user units
        var oldWidth = macsvg.parseLength(svg.getAttribute('width'));
        var oldHeight = macsvg.parseLength(svg.getAttribute('height'));
        var oldBox = (svg.getAttribute('viewBox') || '').trim().split(/[\s,]+/).map(Number);
        var hasOldBox = oldBox.length === 4 && oldBox[2] > 0 && oldBox[3] > 0;
        var isPercent = (oldWidth && oldWidth.unit === '%') || (oldHeight && oldHeight.unit === '%');

        var scaleX = (hasOldBox && oldWidth && !isPercent) ? oldWidth.value / oldBox[2] : 1;
        var scaleY = (hasOldBox && oldHeight && !isPercent) ? oldHeight.value / oldBox[3] : 1;

        var set = {viewBox: [x, y, width, height].map(macsvg.formatNumber).join(' ')};
        if (oldWidth && !isPercent) {
            set.width = macsvg.formatNumber(width * scaleX) + oldWidth.unit;
        }
        if (oldHeight && !isPercent) {
            set.height = macsvg.formatNumber(height * scaleY) + oldHeight.unit;
        }
        return {changes: [{target: 'root', set: set}], message: 'The drawing area is now ' +
            macsvg.formatNumber(width) + ' by ' + macsvg.formatNumber(height) + ' user units.'};
    }
});
