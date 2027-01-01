// Sky Background: a gradient from the sky down to the ground, for the page or for shapes.

macsvgUtility({
    name: 'Sky Background',
    description: 'Adds a background that goes from the sky at the top to the ground at the bottom. With nothing selected, it is a ' +
        'rectangle behind the drawing, as large as the page. Otherwise it fills each of the selected shapes. The colors can be ' +
        'changed later in the gradient editor.',
    usesSelection: true,
    selectionLabel: 'Fill the selected shapes, not the page',
    preview: true,
    parameters: [
        {name: 'sky', label: 'Sky', type: 'choice', default: 'Clear day',
            options: ['Clear day', 'Hazy day', 'Overcast', 'Storm', 'Sunrise', 'Sunset', 'Dusk', 'Night']},
        {name: 'ground', label: 'Ground', type: 'choice', default: 'Grass',
            options: ['None', 'Grass', 'Sand', 'Snow', 'Earth', 'Sea', 'Calm water']},
        {name: 'horizon', label: 'Horizon (percent)', type: 'number', default: 65, min: 1, max: 99, slider: [1, 99, 1],
            showIf: {ground: ['Grass', 'Sand', 'Snow', 'Earth', 'Sea', 'Calm water']}},
        {name: 'haze', label: 'Haze at the horizon (percent)', type: 'number', default: 0, min: 0, max: 100, slider: [0, 50, 1],
            showIf: {ground: ['Grass', 'Sand', 'Snow', 'Earth', 'Sea', 'Calm water']}},
        {name: 'light', label: 'Ground light (percent)', type: 'number', default: 100, min: 0, max: 100, slider: [0, 100, 5],
            showIf: {ground: ['Grass', 'Sand', 'Snow', 'Earth', 'Sea', 'Calm water']}}
    ],

    examples: [
        {title: 'Clear day'},
        {title: 'Sunset over the sea', parameters: {sky: 'Sunset', ground: 'Sea'}},
        {title: 'Dusk and calm water', parameters: {sky: 'Dusk', ground: 'Calm water', horizon: 55}},
        {title: 'Snow on an overcast day', parameters: {sky: 'Overcast', ground: 'Snow', haze: 40}},
        {title: 'Night', parameters: {sky: 'Night', ground: 'Earth', horizon: 80}},
        {title: 'Storm over sand', parameters: {sky: 'Storm', ground: 'Sand'}}
    ],

    run: function (context) {
        var p = context.parameters;
        // place from 0 to 1, and color
        var SKIES = {
            'Clear day': [[0, '#1e62b5'], [0.6, '#7db9ea'], [1, '#dff1fb']],
            'Hazy day': [[0, '#8fb4d3'], [0.6, '#c9dbe6'], [1, '#f3efe3']],
            'Overcast': [[0, '#7f8b97'], [0.6, '#aeb8c0'], [1, '#d9dee1']],
            'Storm': [[0, '#1f2730'], [0.6, '#4a5763'], [1, '#8d9a9f']],
            'Sunrise': [[0, '#4a6fa8'], [0.45, '#e6a7a0'], [0.75, '#fbc878'], [1, '#fff0c2']],
            'Sunset': [[0, '#2b2f6b'], [0.4, '#9a3f7c'], [0.7, '#f0703f'], [1, '#ffd16b']],
            'Dusk': [[0, '#141a3c'], [0.5, '#4b3f75'], [0.8, '#a8627e'], [1, '#e0a07f']],
            'Night': [[0, '#03061a'], [0.6, '#101d4a'], [1, '#2d4478']]
        };
        // how much light each sky gives the ground, if less than all
        var LIGHT = {'Overcast': 0.85, 'Storm': 0.65, 'Dusk': 0.5, 'Night': 0.2};
        // from the horizon down
        var GROUNDS = {
            'Grass': [[0, '#8cbf5a'], [0.4, '#5d9a41'], [1, '#2f6b2a']],
            'Sand': [[0, '#ecd29a'], [0.5, '#d9b574'], [1, '#b98a4a']],
            'Snow': [[0, '#f7fbff'], [0.5, '#e3edf7'], [1, '#b9cde2']],
            'Earth': [[0, '#a5805a'], [0.5, '#7c5a3a'], [1, '#4a3320']],
            'Sea': [[0, '#3f8fb5'], [0.4, '#1f6690'], [1, '#0b3558']]
        };
        var sky = SKIES[p.sky], hasGround = (p.ground !== 'None');
        if (!sky || (hasGround && p.ground !== 'Calm water' && !GROUNDS[p.ground])) {
            return {message: 'Choose a sky and a ground.'};
        }
        var wrong = hasGround && [['horizon', 'Horizon', 1, 99], ['haze', 'Haze', 0, 100], ['light', 'Ground light', 0, 100]]
            .filter(function (limit) {
                return !(Number(p[limit[0]]) >= limit[2] && Number(p[limit[0]]) <= limit[3]);
            })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }

        function mixed(from, to, amount) {
            return '#' + [1, 3, 5].map(function (i) {
                var a = parseInt(from.substr(i, 2), 16), b = parseInt(to.substr(i, 2), 16);
                return ('0' + Math.round(a + (b - a) * amount).toString(16)).slice(-2);
            }).join('');
        }

        var stops = sky;
        if (hasGround) {
            // calm water shows the sky upside down, a little darker and bluer
            var ground = (p.ground === 'Calm water') ? sky.slice().reverse().map(function (stop) {
                return [1 - stop[0], mixed(stop[1], '#0f3550', 0.35)];
            }) : GROUNDS[p.ground];
            var light = p.light / 100 * (p.ground === 'Calm water' ? 1 : LIGHT[p.sky] || 1);
            ground = ground.map(function (stop) {
                return [stop[0], mixed('#05070d', stop[1], 0.15 + 0.85 * light)];
            });
            // haze takes as much from the sky as from the ground, in proportion
            var horizon = p.horizon / 100, haze = p.haze / 200;
            var skyEnd = horizon * (1 - haze), groundStart = horizon + (1 - horizon) * haze;
            stops = sky.map(function (stop) {
                return [stop[0] * skyEnd, stop[1]];
            }).concat(ground.map(function (stop) {
                return [groundStart + stop[0] * (1 - groundStart), stop[1]];
            }));
        }

        var id = macsvg.freeId('skyGradient');
        var gradient = '<linearGradient id="' + id + '" x1="0%" y1="0%" x2="0%" y2="100%">' + stops.map(function (stop) {
            return '<stop offset="' + Number((stop[0] * 100).toFixed(2)) + '%" stop-color="' + stop[1] + '"/>';
        }).join('') + '</linearGradient>';
        var filled = macsvg.fillWith(context.selectedIds, id, gradient, 'skyBackground');
        if (!filled) {
            return {message: 'The selection has no shape or text to fill.'};
        }
        return {
            changes: filled.changes,
            add: filled.add,
            message: (context.selectedIds.length === 0 ? 'Filled the page' : 'Filled ' + filled.changes.length + ' element' +
                (filled.changes.length === 1 ? '' : 's')) + ' with the gradient ' + id + ', which has ' + stops.length + ' color stops.'
        };
    }
});
