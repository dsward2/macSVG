// Loading Spinner: animated rings, spokes, dots, bars and pulsing rings that repeat without a visible seam.

macsvgUtility({
    name: 'Loading Spinner',
    description: 'Adds an animated spinner: a turning or stretching ring, spokes, dots, bars or pulsing rings. The size and place are ' +
        'in percent of the page. All parts repeat after one cycle, so that a video or GIF as long as one cycle repeats without a jump.',
    usesSelection: false,
    preview: true,
    previewPlays: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Ring',
            options: ['Ring', 'Stretching ring', 'Spokes', 'Circle of dots', 'Row of dots', 'Bars', 'Pulsing rings']},
        {name: 'size', label: 'Size (percent)', type: 'number', default: 40, min: 1, slider: [5, 100, 1]},
        {name: 'centerX', label: 'Center x (percent)', type: 'number', default: 50, slider: [0, 100, 1]},
        {name: 'centerY', label: 'Center y (percent)', type: 'number', default: 50, slider: [0, 100, 1]},
        {name: 'seconds', label: 'Seconds for one cycle', type: 'number', default: 1.2, min: 0.1, slider: [0.2, 6, 0.1]},
        {name: 'direction', label: 'Direction', type: 'choice', default: 'Clockwise', options: ['Clockwise', 'Counterclockwise'],
            showIf: {kind: ['Ring', 'Stretching ring', 'Spokes', 'Circle of dots']}},
        {name: 'arc', label: 'Length of the arc (percent)', type: 'number', default: 25, min: 1, max: 99, slider: [5, 95, 5],
            showIf: {kind: 'Ring'}},
        {name: 'count', label: 'Spokes or dots', type: 'number', default: 12, min: 3, max: 60, slider: [3, 24, 1],
            showIf: {kind: ['Spokes', 'Circle of dots']}},
        {name: 'rowCount', label: 'Dots, bars or rings', type: 'number', default: 3, min: 1, max: 30, slider: [1, 12, 1],
            showIf: {kind: ['Row of dots', 'Bars', 'Pulsing rings']}},
        {name: 'thickness', label: 'Thickness (percent)', type: 'number', default: 10, min: 0.1, max: 50, slider: [1, 40, 1],
            showIf: {kind: ['Ring', 'Stretching ring', 'Spokes', 'Circle of dots', 'Pulsing rings']}},
        {name: 'fade', label: 'Faintest opacity (percent)', type: 'number', default: 15, min: 0, max: 100, slider: [0, 100, 5],
            showIf: {kind: ['Spokes', 'Circle of dots']}},
        {name: 'round', label: 'Round ends', type: 'boolean', default: true,
            showIf: {kind: ['Ring', 'Stretching ring', 'Spokes', 'Bars']}},
        {name: 'color', label: 'Color', type: 'string', default: '#3478f6'},
        {name: 'track', label: 'Show the track', type: 'boolean', default: true, showIf: {kind: ['Ring', 'Stretching ring']}},
        {name: 'trackColor', label: 'Color of the track', type: 'string', default: '#e3e6ea',
            showIf: {kind: ['Ring', 'Stretching ring'], track: true}}
    ],

    examples: [
        {title: 'Ring', parameters: {size: 60}},
        {title: 'Stretching ring', parameters: {kind: 'Stretching ring', size: 60}},
        {title: 'Spokes', parameters: {kind: 'Spokes', size: 60}},
        {title: 'Circle of dots', parameters: {kind: 'Circle of dots', size: 60, thickness: 14, color: '#e4572e'}},
        {title: 'Row of dots', parameters: {kind: 'Row of dots', size: 60}},
        {title: 'Bars', parameters: {kind: 'Bars', size: 60, rowCount: 5, color: '#0f766e'}},
        {title: 'Pulsing rings', parameters: {kind: 'Pulsing rings', size: 60, thickness: 4, color: '#8a2be2'}}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind;
        var isRing = (kind === 'Ring' || kind === 'Stretching ring'), isCircle = (kind === 'Spokes' || kind === 'Circle of dots');

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = [['size', 'Size', 1, 10000], ['seconds', 'Seconds for one cycle', 0.1, 3600]].concat(
            kind === 'Ring' ? [['arc', 'Length of the arc', 1, 99]] : [],
            isCircle ? [['count', 'Spokes or dots', 3, 60, true], ['fade', 'Faintest opacity', 0, 100]] : [],
            isRing || isCircle ? [] : [['rowCount', 'Dots, bars or rings', 1, 30, true]],
            kind === 'Row of dots' || kind === 'Bars' ? [] : [['thickness', 'Thickness', 0.1, 50]]
        ).filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var color = String(p.color).trim(), trackColor = String(p.trackColor).trim(), hasTrack = isRing && p.track;
        var wrongColor = [color].concat(hasTrack ? [trackColor] : []).filter(function (text) { return !macsvg.isColor(text); })[0];
        if (wrongColor !== undefined) {
            return {message: '"' + wrongColor + '" is not a color.'};
        }

        // ---- measures: the spinner is drawn around 0,0 and its group is moved to its place

        var page = macsvg.pageBox(), size = Math.min(page[2], page[3]) * p.size / 100;
        var digits = (size >= 100) ? 2 : (size >= 10) ? 3 : 5;
        function n(value, places) {
            return String(Number(value.toFixed(places === undefined ? digits : places)) || 0);
        }
        var thick = size * p.thickness / 100, radius = (size - thick) / 2;
        var turn = (p.direction === 'Counterclockwise') ? -360 : 360;
        var timing = ' dur="' + n(Number(p.seconds), 4) + 's" repeatCount="indefinite"/>';
        var paint = ' fill="' + macsvg.escapeAttribute(color) + '"';
        var line = ' fill="none" stroke="' + macsvg.escapeAttribute(color) + '" stroke-width="' + n(thick) + '"' +
            (p.round && kind !== 'Pulsing rings' ? ' stroke-linecap="round"' : '');

        // An animation that goes through [time, value] points, with times from 0 to 1, and begins "phase" of a cycle later.
        // The values are turned around instead of using a begin time, so that everything moves from the first moment on.
        function animate(name, points, phase) {
            function valueAt(time) {
                for (var i = 1; i < points.length; i++) {
                    if (time <= points[i][0]) {
                        var a = points[i - 1], b = points[i];
                        return a[1] + (b[1] - a[1]) * (b[0] > a[0] ? (time - a[0]) / (b[0] - a[0]) : 1);
                    }
                }
            }
            var all = points;
            if (phase > 1e-9) {
                all = [[0, valueAt(1 - phase)]].concat(
                    points.filter(function (point) { return point[0] > 1 - phase + 1e-9; })
                        .map(function (point) { return [point[0] - 1 + phase, point[1]]; }),
                    points.filter(function (point) { return point[0] < 1 - phase - 1e-9; })
                        .map(function (point) { return [point[0] + phase, point[1]]; }),
                    [[1, valueAt(1 - phase)]]);
                all = all.filter(function (point, i) {      // where the cycle ends and begins with the same value
                    return i === 0 || point[0] !== all[i - 1][0] || point[1] !== all[i - 1][1];
                });
            }
            return '<animate attributeName="' + name + '" values="' + all.map(function (point) { return n(point[1], 4); }).join(';') +
                '" keyTimes="' + all.map(function (point) { return n(point[0], 4); }).join(';') + '"' + timing;
        }
        var rotation = '<animateTransform attributeName="transform" type="rotate" from="0" to="' + turn + '"' + timing;

        // one soft up and down between two values in the first part of the cycle, and a rest after it
        function swing(low, high, part) {
            var points = [];
            for (var i = 0; i <= 12; i++) {
                points.push([i / 12 * part, low + (high - low) * (1 - Math.cos(i / 6 * Math.PI)) / 2]);
            }
            return (part < 1) ? points.concat([[1, low]]) : points;
        }

        // ---- the parts

        var parts = [], count = isCircle ? p.count : p.rowCount, i;
        if (hasTrack) {
            parts.push('<circle r="' + n(radius) + '" fill="none" stroke="' + macsvg.escapeAttribute(trackColor) +
                '" stroke-width="' + n(thick) + '"/>');
        }
        if (kind === 'Ring') {
            var angle = p.arc / 100 * 2 * Math.PI;
            parts.push('<path d="M0,' + n(-radius) + ' A' + n(radius) + ',' + n(radius) + ' 0 ' + (p.arc > 50 ? 1 : 0) + ' 1 ' +
                n(radius * Math.sin(angle)) + ',' + n(-radius * Math.cos(angle)) + '"' + line + '>' + rotation + '</path>');
        } else if (kind === 'Stretching ring') {
            var around = 2 * Math.PI * radius;
            var dashes = [[0.01, 0], [0.7, 0.25], [0.01, 1]];       // length and start of the arc, in turns
            var eased = '" keyTimes="0;0.5;1" calcMode="spline" keySplines="0.4 0 0.2 1;0.4 0 0.2 1"' + timing;
            // going the other way is the mirror image, inside a group of its own, since the rotation sets the transform
            parts.push((turn < 0 ? '<g transform="scale(-1,1)">' : '') +
                '<circle r="' + n(radius) + '"' + line + ' stroke-dasharray="' + n(0.01 * around) + ' ' + n(around) + '">' +
                '<animate attributeName="stroke-dasharray" values="' + dashes.map(function (dash) {
                    return n(dash[0] * around) + ' ' + n(around);
                }).join(';') + eased +
                '<animate attributeName="stroke-dashoffset" values="' + dashes.map(function (dash) {
                    return n(-dash[1] * around);
                }).join(';') + eased +
                '<animateTransform attributeName="transform" type="rotate" from="-90" to="270"' + timing + '</circle>' +
                (turn < 0 ? '</g>' : ''));
        } else if (isCircle) {
            var faint = p.fade / 100, levels = [[0, faint], [0.06, 1], [1, faint]];
            for (i = 0; i < count; i++) {
                var place = i / count, phase = (turn > 0) ? place : (count - i) % count / count;
                var start = ' opacity="' + n(Number(/values="([^;]*)/.exec(animate('opacity', levels, phase))[1]), 4) + '">';
                var around360 = ' transform="rotate(' + n(place * 360, 3) + ')"';
                if (kind === 'Spokes') {
                    parts.push('<line y1="' + n(-size / 2 + thick / 2) + '" y2="' + n(-Math.min(size / 4, size / 2 - thick / 2)) + '"' +
                        around360 + line + start + animate('opacity', levels, phase) + '</line>');
                } else {
                    parts.push('<circle cy="' + n(-radius) + '" r="' + n(thick / 2) + '"' + around360 + paint + start +
                        animate('opacity', levels, phase) + '</circle>');
                }
            }
        } else if (kind === 'Pulsing rings') {
            for (i = 0; i < count; i++) {
                var widths = [[0, 0], [1, radius]], fades = [[0, 0], [0.1, 1], [1, 0]];
                parts.push('<circle r="' + n(radius * ((count - i) % count) / count) + '"' + line + '>' + animate('r', widths, i / count) +
                    animate('opacity', fades, i / count) + '</circle>');
            }
        } else {        // a row, as wide as the size, with gaps half as wide as its parts
            var width = size / (count * 1.5 - 0.5), isBars = (kind === 'Bars');
            for (i = 0; i < count; i++) {
                var x = -size / 2 + i * width * 1.5, later = i / (count + 1);
                if (isBars) {
                    var heights = swing(size * 0.3, size, 0.7);
                    parts.push('<rect x="' + n(x) + '" y="' + n(-size * 0.15) + '" width="' + n(width) + '" height="' + n(size * 0.3) + '"' +
                        (p.round ? ' rx="' + n(Math.min(width / 2, size * 0.15)) + '"' : '') + paint + '>' +
                        animate('height', heights, later) + animate('y', heights.map(function (point) {
                            return [point[0], -point[1] / 2];
                        }), later) + '</rect>');
                } else {
                    parts.push('<circle cx="' + n(x + width / 2) + '" cy="0" r="' + n(width / 2) + '"' + paint + '>' +
                        animate('cy', swing(0, -Math.max(width, size * 0.25), 0.6), later) + '</circle>');
                }
            }
        }

        var id = macsvg.freeId('spinner');
        return {
            add: [{parent: 'root', svg: '<g id="' + id + '" transform="translate(' +
                n(page[0] + page[2] * (Number(p.centerX) || 0) / 100) + ',' + n(page[1] + page[3] * (Number(p.centerY) || 0) / 100) + ')">' +
                parts.join('') + '</g>'}],
            message: 'Added ' + id + ', a group of ' + parts.length + (parts.length === 1 ? ' part' : ' parts') + '. It repeats every ' +
                n(Number(p.seconds), 4) + (Number(p.seconds) === 1 ? ' second.' : ' seconds.') + ' Turn on Animate in the timeline to see it move.'
        };
    }
});
