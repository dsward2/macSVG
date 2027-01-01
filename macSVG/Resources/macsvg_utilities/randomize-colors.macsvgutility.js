// Randomize Colors: gives shapes new random fill and/or stroke colors.

macsvgUtility({
    name: 'Randomize Colors',
    description: 'Gives each selected shape (or every shape, with nothing selected) a random fill and/or stroke ' +
        'color. Shapes whose fill or stroke is "none" keep it. The same seed always gives the same colors, ' +
        'so change the seed to try another palette. Saturation and lightness keep the colors in a pleasant range.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'apply', label: 'Change', type: 'choice', default: 'fill', options: ['fill', 'stroke', 'fill and stroke']},
        {name: 'saturation', label: 'Saturation (percent)', type: 'number', default: 70, min: 0, max: 100,
            slider: [0, 100, 1]},
        {name: 'lightness', label: 'Lightness (percent)', type: 'number', default: 55, min: 0, max: 100,
            slider: [0, 100, 1]},
        {name: 'seed', label: 'Seed', type: 'number', default: 1, slider: [1, 100, 1]}
    ],

    examples: [
        {title: 'Fills',
         drawing: '<circle cx="28" cy="30" r="17" fill="#bbbbbb"/><circle cx="76" cy="30" r="17" fill="#bbbbbb"/><circle cx="124" cy="30" r="17" fill="#bbbbbb"/><circle cx="172" cy="30" r="17" fill="#bbbbbb"/><circle cx="28" cy="75" r="17" fill="#bbbbbb"/><circle cx="76" cy="75" r="17" fill="#bbbbbb"/><circle cx="124" cy="75" r="17" fill="#bbbbbb"/><circle cx="172" cy="75" r="17" fill="#bbbbbb"/><circle cx="28" cy="120" r="17" fill="#bbbbbb"/><circle cx="76" cy="120" r="17" fill="#bbbbbb"/><circle cx="124" cy="120" r="17" fill="#bbbbbb"/><circle cx="172" cy="120" r="17" fill="#bbbbbb"/>'},
        {title: 'Soft outlines', parameters: {apply: 'stroke', saturation: 45, lightness: 65, seed: 3},
         drawing: '<rect x="15" y="20" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/><rect x="61" y="20" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/><rect x="107" y="20" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/><rect x="153" y="20" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/><rect x="15" y="85" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/><rect x="61" y="85" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/><rect x="107" y="85" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/><rect x="153" y="85" width="32" height="40" fill="none" stroke="#999999" stroke-width="6"/>'}
    ],

    run: function (context) {
        var p = context.parameters;
        var saturation = Math.max(0, Math.min(100, Number(p.saturation)));
        var lightness = Math.max(0, Math.min(100, Number(p.lightness)));
        var state = (Math.floor(Number(p.seed) || 0) * 2654435761 + 12345) >>> 0;
        function random() {   // small repeatable generator (mulberry32)
            state = (state + 0x6D2B79F5) >>> 0;
            var t = state;
            t = Math.imul(t ^ (t >>> 15), t | 1);
            t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
            return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
        }
        function randomColor() {
            return 'hsl(' + Math.floor(random() * 360) + ', ' + Math.round(saturation) + '%, ' + Math.round(lightness) + '%)';
        }
        var shapes = {path: 1, rect: 1, circle: 1, ellipse: 1, line: 1, polyline: 1, polygon: 1, text: 1};
        var doFill = (p.apply !== 'stroke');
        var doStroke = (p.apply !== 'fill');

        var changes = [];
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            if (!shapes[element.localName]) {
                return;
            }
            var computed = window.getComputedStyle(element);
            var set = {};
            [['fill', doFill], ['stroke', doStroke]].forEach(function (pair) {
                var property = pair[0];
                if (!pair[1] || computed.getPropertyValue(property) === 'none' ||
                        (property === 'stroke' && element.localName === 'line' && !computed.getPropertyValue(property))) {
                    return;
                }
                var color = randomColor();
                if (element.style.getPropertyValue(property)) {   // an inline style would override the attribute
                    element.style.setProperty(property, color);
                    set.style = element.getAttribute('style');
                } else {
                    set[property] = color;
                }
            });
            if (Object.keys(set).length > 0) {
                changes.push({target: macsvg.targetOf(element), set: set});
            }
        });
        if (changes.length === 0) {
            return {message: 'No shapes with a fill or stroke were found.'};
        }
        return {changes: changes, message: 'Recolored ' + changes.length + ' shape' + (changes.length === 1 ? '' : 's') + '.'};
    }
});
