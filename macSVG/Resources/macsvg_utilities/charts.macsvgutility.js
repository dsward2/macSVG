// Charts: columns, bars, lines and areas from lists of values, with axis, grid, names and legend.

macsvgUtility({
    name: 'Charts',
    description: 'Adds a chart with columns, bars, lines or areas, as large as the page or the selected shape. Separate the values with commas, ' +
        'and several series with semicolons, each with its name and a colon in front if you like: North: 12, 15, 9; South: 8, 11, 14. ' +
        'Leave a place empty where a value is missing. In a web browser, a value shows when the pointer rests on it. Sizes are in percent.',
    usesSelection: true,
    selectionLabel: 'As large as the selected shape',
    preview: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Columns', options: ['Columns', 'Bars', 'Lines', 'Areas']},
        {name: 'values', label: 'Values', type: 'string', default: 'North: 42, 55, 38, 61, 70; South: 30, 34, 45, 52, 49'},
        {name: 'names', label: 'Names of the values', type: 'string', default: 'Jan, Feb, Mar, Apr, May'},
        {name: 'title', label: 'Title', type: 'string', default: ''},

        {name: 'stacked', label: 'On top of each other', type: 'boolean', default: false, showIf: {kind: ['Columns', 'Bars', 'Areas']}},
        {name: 'thick', label: 'Bar thickness (percent)', type: 'number', default: 65, min: 1, max: 100, slider: [10, 100, 5], showIf: {kind: ['Columns', 'Bars']}},
        {name: 'round', label: 'Round ends (percent)', type: 'number', default: 20, min: 0, max: 100, slider: [0, 100, 5], showIf: {kind: ['Columns', 'Bars']}},
        {name: 'smooth', label: 'Smooth', type: 'boolean', default: false, showIf: {kind: ['Lines', 'Areas']}},
        {name: 'dots', label: 'Dots', type: 'boolean', default: true, showIf: {kind: 'Lines'}},
        {name: 'zero', label: 'Axis starts at zero', type: 'boolean', default: true, showIf: {kind: 'Lines'}},

        {name: 'numbers', label: 'Show the values', type: 'boolean', default: false},
        {name: 'grid', label: 'Grid and axis', type: 'boolean', default: true},
        {name: 'legend', label: 'Legend', type: 'boolean', default: true},
        {name: 'margin', label: 'Margin (percent)', type: 'number', default: 6, min: 0, max: 40, slider: [0, 30, 1]},
        {name: 'size', label: 'Text size (percent)', type: 'number', default: 4, min: 0.5, max: 15, slider: [1, 10, 0.25]},
        {name: 'font', label: 'Font', type: 'string', default: 'Helvetica, Arial, sans-serif'},
        {name: 'textColor', label: 'Text color', type: 'color', default: '#4b5563'},
        {name: 'colors', label: 'Colors of the series', type: 'colors', default: '#257de0, #f47230, #00b894, #f2a600, #ee7fac, #008a17, #6a4ce2, #ec4647'},
        {name: 'background', label: 'Background (or none)', type: 'color', none: true, default: 'none'}
    ],

    examples: [
        {title: 'Columns'},
        {title: 'Stacked, with the values', parameters: {stacked: true, numbers: true}},
        {title: 'Bars', parameters: {kind: 'Bars', title: 'Two regions'}},
        {title: 'Lines', parameters: {kind: 'Lines', smooth: true}},
        {title: 'Areas', parameters: {kind: 'Areas', stacked: true}},
        {title: 'Below zero', parameters: {values: 'Profit: 12, -5, 8, -14, 20', numbers: true}}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind, isBar = (kind === 'Columns' || kind === 'Bars'), isFlat = (kind === 'Bars');
        var isStacked = Boolean(p.stacked) && kind !== 'Lines';

        // ---- checks, which the sheet does not do

        var wrong = [['margin', 'Margin', 0, 40], ['size', 'Text size', 0.5, 15]].concat(isBar ? [['thick', 'Bar thickness', 1, 100], ['round', 'Round ends', 0, 100]] : [])
            .filter(function (limit) { return !(Number(p[limit[0]]) >= limit[2] && Number(p[limit[0]]) <= limit[3]); })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var colors = String(p.colors).split(/,(?![^(]*\))/).map(function (color) { return color.trim(); }).filter(Boolean);     // not inside rgb(...)
        var textColor = String(p.textColor).trim(), background = String(p.background).trim() || 'none';
        var notColor = colors.concat([textColor, background]).filter(function (color) { return !macsvg.isColor(color); })[0];
        if (notColor !== undefined) {
            return {message: '"' + notColor + '" is not a color.'};
        }

        // ---- the values

        var unread = 0;
        var series = String(p.values).split(/[;\n]/).filter(function (part) { return part.trim() !== ''; }).map(function (part, i) {
            var colon = part.lastIndexOf(':'), list = part.slice(colon + 1).trim();
            return {
                name: (colon >= 0 && part.slice(0, colon).trim()) || 'Series ' + (i + 1),
                values: (list.indexOf(',') >= 0 ? list.split(',') : list.split(/\s+/)).map(function (word) {
                    word = word.trim();
                    var value = (word === '') ? NaN : Number(word);
                    if (isFinite(value)) {
                        return value;
                    }
                    unread += (word === '') ? 0 : 1;
                    return null;
                })
            };
        });
        var count = Math.max.apply(null, [0].concat(series.map(function (one) { return one.values.length; })));
        var every = [].concat.apply([], series.map(function (one) { return one.values; })).filter(function (value) { return value !== null; });
        if (every.length === 0) {
            return {message: 'Enter at least one number.'};
        }
        if (every.some(function (value) { return Math.abs(value) > 1e15; })) {
            return {message: 'The values must be smaller than 1000000000000000.'};
        }
        if (series.length > 12 || count > 400) {
            return {message: 'A chart can have up to 12 series with 400 values each.'};
        }
        if (colors.length < series.length) {
            return {message: 'There are ' + series.length + ' series, but only ' + colors.length + ' color' + (colors.length === 1 ? '' : 's') + '. Each series needs its own.'};
        }
        if (isStacked && kind === 'Areas' && every.some(function (value) { return value < 0; })) {
            return {message: 'Areas on top of each other cannot have values below zero.'};
        }
        var given = String(p.names).split(',').map(function (name) { return name.trim(); }), hasNames = given.some(Boolean), names = [];
        for (var i = 0; i < count; i++) {
            names.push(hasNames ? given[i] || '' : String(i + 1));
        }

        // ---- the area: the page, or the box around the selected shape

        var box = macsvg.pageBox();
        if (context.selectedIds.length > 0) {
            var bounds = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
            if (!bounds || !(bounds.width > 0) || !(bounds.height > 0)) {
                return {message: 'The selection has no size that the chart could take.'};
            }
            box = [bounds.x, bounds.y, bounds.width, bounds.height];
        }
        var side = Math.min(box[2], box[3]), f = side * p.size / 100, margin = side * p.margin / 100, thin = f / 16, gap = f / 8;
        var left = box[0] + margin, top = box[1] + margin, right = box[0] + box[2] - margin, bottom = box[1] + box[3] - margin;
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5, used = {}, texts = [];
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function at(x, y) {
            return n(x) + ',' + n(y);
        }
        function safe(text) {
            return String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
        }

        // the width of a text as it will be drawn, measured at 100 pixels
        var probe = document.createElementNS('http://www.w3.org/2000/svg', 'text'), widths = {};
        probe.setAttribute('style', 'font-size:100px;font-weight:normal;font-style:normal;letter-spacing:0;visibility:hidden');
        probe.style.fontFamily = p.font;
        context.svg.appendChild(probe);
        function widthOf(text, size) {
            if (!widths.hasOwnProperty(text)) {
                probe.textContent = text;
                widths[text] = probe.getComputedTextLength();
            }
            return widths[text] * (size || f) / 100;
        }
        function shortened(text, room) {
            if (widthOf(text) <= room) {
                return text;
            }
            while (text.length > 1 && widthOf(text + '\u2026') > room) {
                text = text.slice(0, -1);
            }
            return text.trim() + '\u2026';
        }
        function label(text, x, y, anchor, more) {
            return '<text x="' + n(x) + '" y="' + n(y) + '"' + (anchor === 'start' ? '' : ' text-anchor="' + anchor + '"') + (more || '') + '>' + safe(text) + '</text>';
        }

        // ---- the axis, with round numbers

        var low = Math.min.apply(null, every), high = Math.max.apply(null, every);
        if (isStacked) {
            low = high = 0;
            for (i = 0; i < count; i++) {
                var above = 0, below = 0;
                series.forEach(function (one) {
                    var value = one.values[i] || 0;
                    above += Math.max(0, value);
                    below += Math.min(0, value);
                });
                high = Math.max(high, above);
                low = Math.min(low, below);
            }
        }
        if (kind !== 'Lines' || p.zero) {
            low = Math.min(0, low);
            high = Math.max(0, high);
        }
        if (high - low <= Math.abs(high) * 1e-12) {
            high += Math.abs(high) * 0.1 || 1;
            low -= (low === 0) ? 0 : Math.abs(low) * 0.1;
        }
        var title = String(p.title).trim(), head = '';
        if (title) {
            var big = Math.min(f * 1.5, f * 1.5 * (right - left) / Math.max(widthOf(title, f * 1.5), 1e-9));
            head = label(title, left, top + big * 0.8, 'start', ' font-size="' + n(big) + '" font-weight="bold"');
            top += big * 1.6;
        }
        if (p.legend && series.length > 1) {
            var x = left, row = 0, marks = '';
            series.forEach(function (one, k) {
                var name = shortened(one.name, right - left - f * 1.2), width = f * 1.2 + widthOf(name);
                if (x > left && x + width > right) {
                    x = left;
                    row++;
                }
                var y = top + row * f * 1.5;
                marks += '<rect x="' + n(x) + '" y="' + n(y + f * 0.1) + '" width="' + n(f * 0.75) + '" height="' + n(f * 0.75) + '" rx="' + n(f * 0.15) +
                    '" fill="' + macsvg.escapeAttribute(colors[k]) + '"/>' + label(name, x + f * 1.1, y + f * 0.84, 'start');
                x += width + f * 1.2;
            });
            head += '<g id="' + macsvg.freeId('chartLegend', used) + '">' + marks + '</g>';
            top += (row + 1) * f * 1.5 + f * 0.7;
        }

        var room = isFlat ? right - left : bottom - top, step = niceStep((high - low) / Math.max(1, Math.min(8, Math.floor(room / f / (isFlat ? 5 : 2.6)))));
        low = Math.floor(low / step + 1e-9) * step;
        high = Math.ceil(high / step - 1e-9) * step;
        var ticks = [];
        for (i = 0; i <= Math.round((high - low) / step); i++) {
            ticks.push(low + i * step);
        }
        var largest = Math.max(Math.abs(low), Math.abs(high)), unit = [[1e12, 'T'], [1e9, 'B'], [1e6, 'M'], [1e3, 'K']].filter(function (u) {
            return largest >= 1e4 && largest >= u[0];
        })[0] || [1, ''];
        var tickDigits = Math.max(0, Math.min(15, -Math.floor(Math.log10(step / unit[0]) + 1e-9)));
        if (Math.abs(step / unit[0] * Math.pow(10, tickDigits) - Math.round(step / unit[0] * Math.pow(10, tickDigits))) > 1e-6) {
            tickDigits++;       // 2.5
        }
        var tickTexts = ticks.map(function (value) {
            return Math.abs(value) < step * 1e-6 ? '0' : commas((value / unit[0]).toFixed(tickDigits)) + unit[1];
        });

        // ---- room for the texts around the plot

        var tickWidth = p.grid ? Math.max.apply(null, tickTexts.map(function (text) { return widthOf(text); })) : 0;
        var nameWidth = Math.max.apply(null, names.map(function (name) { return widthOf(name); })), slant = false, nth = 1, nameRoom;
        var valueRoom = p.numbers ? Math.max.apply(null, every.map(function (value) { return widthOf(plain(value)); })) + f * 0.5 : 0;
        var isNegative = low < 0, under_ = 0;         // under_: room for the numbers under the columns
        if (isFlat) {
            nameRoom = Math.min(nameWidth, (right - left) * 0.35);
            left += nameRoom > 0 ? nameRoom + f * 0.6 : 0;
            right -= isStacked ? 0 : valueRoom;
            left += (!isStacked && isNegative) ? valueRoom : 0;
            right -= p.grid ? widthOf(tickTexts[tickTexts.length - 1]) / 2 : 0;
            bottom -= p.grid ? f * 1.6 : 0;
        } else {
            left += p.grid ? tickWidth + f * 0.6 : 0;
            top += p.grid ? f * 0.35 : 0;
            if (p.numbers && !(isStacked && isBar)) {
                top += f * 1.2;
                under_ = isNegative ? f * 1.2 : 0;
                bottom -= under_;
            }
            if (!isBar) {       // the first and the last name stand below the ends of the lines
                left = Math.max(left, box[0] + margin + widthOf(names[0]) / 2);
                right -= widthOf(names[count - 1]) / 2;
            }
            if (nameWidth > 0) {
                var slot = (right - left) / (isBar ? count : Math.max(1, count - 1));
                if (nameWidth + f * 0.5 <= slot || count === 1) {
                    bottom -= f * 1.6;
                } else if (slot >= f * 1.15 && hasNames) {
                    slant = true;
                    nameRoom = Math.min(nameWidth, (bottom - top) * 0.45);
                    bottom -= nameRoom * 0.643 + f * 1.3;
                } else {        // only some of the names
                    nth = Math.ceil((nameWidth + f * 0.5) / slot);
                    bottom -= f * 1.6;
                }
            }
        }
        if (!(right - left > f) || !(bottom - top > f)) {
            context.svg.removeChild(probe);
            return {message: 'There is no room left for the chart. Make the text or the margin smaller.'};
        }

        // a value in its direction, and the middle of each place in the other one
        function level(value) {
            var share = (value - low) / (high - low);
            return isFlat ? left + (right - left) * share : bottom - (bottom - top) * share;
        }
        var across = isFlat ? bottom - top : right - left, begin = isFlat ? top : left, band = across / (isBar ? count : Math.max(1, count - 1));
        function middle(i) {
            return isBar ? begin + (i + 0.5) * band : (count === 1) ? begin + across / 2 : begin + i * band;
        }
        var base = level(Math.max(low, Math.min(high, 0)));

        // ---- grid and names

        var lines = '', axis = '';
        if (p.grid) {
            ticks.forEach(function (value, k) {
                var v = level(value);
                lines += (isFlat ? 'M' + at(v, top) + ' V' + n(bottom) : 'M' + at(left, v) + ' H' + n(right)) + ' ';
                axis += isFlat ? label(tickTexts[k], v, bottom + f * 1.35, 'middle') : label(tickTexts[k], left - f * 0.6, v + f * 0.35, 'end');
            });
            var stroke = '" fill="none" stroke="' + macsvg.escapeAttribute(textColor) + '" stroke-width="';
            lines = '<path id="' + macsvg.freeId('chartGrid', used) + '" d="' + lines.trim() + stroke + n(thin) + '" stroke-opacity="0.2"/>';
        }
        names.forEach(function (name, k) {
            if (!name || k % nth) {
                return;
            }
            var m = middle(k);
            if (isFlat) {
                axis += label(shortened(name, nameRoom), left - f * 0.6 - ((!isStacked && isNegative) ? valueRoom : 0), m + f * 0.35, 'end');
            } else if (slant) {
                axis += label(shortened(name, nameRoom), m + f * 0.3, bottom + under_ + f * 1.1, 'end', ' transform="rotate(-40 ' + n(m + f * 0.3) + ' ' + n(bottom + under_ + f * 1.1) + ')"');
            } else {
                axis += label(name, m, bottom + under_ + f * 1.35, 'middle');
            }
        });

        // ---- the series

        var parts = [], placed = [], skipped = 0, sums = {};
        series.forEach(function (one, k) {
            var color = macsvg.escapeAttribute(colors[k]), inside = '';
            function tip(i) {
                return '<title>' + safe((series.length > 1 || !names[i] ? one.name + (names[i] ? ', ' : '') : '') + names[i] + ': ' + plain(one.values[i])) + '</title>';
            }
            if (isBar) {
                var full = band * p.thick / 100, space = isStacked ? 0 : Math.min(gap, full / series.length * 0.2);
                var wide = isStacked ? full : (full - space * (series.length - 1)) / series.length;
                one.values.forEach(function (value, i) {
                    if (value === null) {
                        return;
                    }
                    var start = middle(i) - full / 2 + (isStacked ? 0 : k * (wide + space)), from = 0, isEnd = true;
                    if (isStacked) {
                        var key = i + (value < 0 ? '-' : '+');
                        from = sums[key] || 0;
                        sums[key] = from + value;
                        isEnd = !series.slice(k + 1).some(function (other) { return other.values[i] && (other.values[i] < 0) === (value < 0); });
                    }
                    var a = level(from), b = level(from + value), length = Math.abs(b - a), sign = (b < a) ? -1 : 1;
                    if (from !== 0) {       // the gap between two parts
                        var cut = Math.min(gap, length / 2);
                        a += sign * cut;
                        length -= cut;
                    }
                    if (value !== 0) {
                        inside += '<path d="' + bar(start, wide, a, b, isEnd ? Math.min(wide / 2 * p.round / 100, length) : 0, sign) + '" fill="' + color + '">' + tip(i) + '</path>';
                    }
                    if (p.numbers) {
                        var text = plain(value), textWidth = widthOf(text);
                        if (isStacked) {
                            var fits = isFlat ? textWidth + f * 0.4 < length && wide > f : textWidth + f * 0.2 < wide && length > f * 1.2;
                            if (value !== 0) {
                                number(text, isFlat ? (a + b) / 2 : start + wide / 2, (isFlat ? start + wide / 2 : (a + b) / 2) + f * 0.35, 'middle', fits, onColor(colors[k]));
                            }
                        } else if (isFlat) {
                            number(text, b + (value < 0 ? -1 : 1) * f * 0.35, start + wide / 2 + f * 0.35, value < 0 ? 'end' : 'start', true);
                        } else {
                            number(text, start + wide / 2, value < 0 ? b + f * 1.05 : b - f * 0.35, 'middle', true);
                        }
                    }
                });
            } else {
                var runs = [], run = [], dots = '', heavy = f / 6;
                for (var i = 0; i < count; i++) {
                    var value = one.values[i] === undefined ? null : one.values[i], under = sums[i] || 0;
                    if (isStacked) {        // a missing one counts as zero, or the ones above would fall down
                        sums[i] = under + (value || 0);
                        run.push({x: middle(i), y: level(sums[i]), low: k ? Math.max(level(sums[i]), level(under) - gap) : base});
                    } else if (value === null) {
                        runs.push(run);
                        run = [];
                    } else {
                        run.push({x: middle(i), y: level(value), low: base});
                    }
                    if (value === null) {
                        continue;
                    }
                    var y = level(isStacked ? sums[i] : value), r = (kind === 'Lines' && p.dots) ? f / 3.4 : 0;
                    if (r) {
                        dots += '<circle cx="' + n(middle(i)) + '" cy="' + n(y) + '" r="' + n(Math.min(r, band / 2.5)) + '"' +
                            (background !== 'none' ? ' stroke="' + macsvg.escapeAttribute(background) + '" stroke-width="' + n(gap) + '"' : '') + '>' + tip(i) + '</circle>';
                    } else {        // nothing to see, but the value shows here
                        dots += '<circle cx="' + n(middle(i)) + '" cy="' + n(y) + '" r="' + n(Math.min(f / 2, band / 2)) + '" fill-opacity="0">' + tip(i) + '</circle>';
                    }
                    if (p.numbers) {
                        number(plain(value), middle(i), value < 0 ? y + f * 1.25 : y - f * 0.6, 'middle', true);
                    }
                }
                runs.concat([run]).forEach(function (points) {
                    if (points.length === 0) {
                        return;
                    }
                    var line = 'M' + at(points[0].x, points[0].y) + curve(points);
                    if (kind === 'Areas' && points.length > 1) {
                        var back = points.slice().reverse().map(function (q) { return {x: q.x, y: q.low}; });
                        var isLevel = back.every(function (q) { return q.y === back[0].y; });
                        inside += '<path d="' + line + ' L' + at(back[0].x, back[0].y) + (isLevel ? ' H' + n(back[back.length - 1].x) : curve(back)) + ' Z" fill="' + color +
                            (isStacked ? '' : '" fill-opacity="0.18') + '"/>';
                    }
                    if (!isStacked) {
                        inside += points.length > 1 ? '<path d="' + line + '" fill="none" stroke="' + color + '" stroke-width="' + n(heavy) +
                            '" stroke-linecap="round" stroke-linejoin="round"/>' :
                            (kind === 'Lines' && p.dots) ? '' : '<circle cx="' + n(points[0].x) + '" cy="' + n(points[0].y) + '" r="' + n(heavy) + '" fill="' + color + '"/>';
                    }
                });
                inside += '<g fill="' + color + '">' + dots + '</g>';
            }
            parts.push('<g id="' + macsvg.freeId('chartSeries', used) + '">' + inside + '</g>');
        });
        context.svg.removeChild(probe);

        var id = macsvg.freeId('chart', used), font = ' font-family="' + macsvg.escapeAttribute(p.font) + '" font-size="' + n(f) + '" fill="' + macsvg.escapeAttribute(textColor) + '"';
        var zeroLine = !p.grid ? '' : '<path id="' + macsvg.freeId('chartAxis', used) + '" d="' + (isFlat ? 'M' + at(base, top) + ' V' + n(bottom) : 'M' + at(left, base) + ' H' + n(right)) +
            '" fill="none" stroke="' + macsvg.escapeAttribute(textColor) + '" stroke-width="' + n(thin * 1.5) + '"/>';
        var message = 'Added ' + id + ' with ' + series.length + ' series and ' + every.length + ' value' + (every.length === 1 ? '' : 's') + '.' +
            (unread ? ' Left out ' + unread + ' that ' + (unread === 1 ? 'is not a number.' : 'are not numbers.') : '') +
            (hasNames && given.length !== count ? ' There are ' + given.length + ' names for ' + count + ' values.' : '') +
            (skipped ? ' ' + skipped + ' number' + (skipped === 1 ? ' has' : 's have') + ' no room.' : '');
        return {
            add: [{parent: 'root', svg: '<g id="' + id + '" role="img" aria-label="' + macsvg.escapeAttribute(title || kind.replace(/s$/, '') + ' chart') + '">' +
                (background === 'none' ? '' : '<rect x="' + n(box[0]) + '" y="' + n(box[1]) + '" width="' + n(box[2]) + '" height="' + n(box[3]) + '" fill="' +
                    macsvg.escapeAttribute(background) + '"/>') +
                lines + parts.join('') + zeroLine + '<g id="' + macsvg.freeId('chartText', used) + '"' + font + '>' + head + axis + texts.join('') + '</g></g>'}],
            message: message
        };

        // ---- helpers

        function niceStep(rough) {
            var power = Math.pow(10, Math.floor(Math.log10(rough)));
            return [1, 2, 2.5, 5, 10].filter(function (m) { return m * power >= rough * (1 - 1e-9); })[0] * power;
        }
        function commas(text) {
            var two = text.replace('-', '\u2212').split('.');
            return two[0].replace(/\B(?=(\d{3})+$)/g, ',') + (two[1] ? '.' + two[1] : '');
        }
        function plain(value) {
            return commas(Number(value.toPrecision(12)).toFixed(10).replace(/\.?0+$/, ''));
        }
        // writes a number, unless it has no room or would cover another one
        function number(text, x, y, anchor, fits, fill) {
            var w = widthOf(text), x1 = (anchor === 'middle') ? x - w / 2 : (anchor === 'end') ? x - w : x, mine = [x1, y - f * 0.75, x1 + w, y + f * 0.05];
            if (!fits || placed.some(function (b) { return mine[0] < b[2] && b[0] < mine[2] && mine[1] < b[3] && b[1] < mine[3]; })) {
                skipped++;
                return;
            }
            placed.push(mine);
            texts.push(label(text, x, y, anchor, fill ? ' fill="' + fill + '"' : ''));
        }
        function onColor(text) {        // white or near black, whichever can be read better
            probe.style.color = text;
            var match = /rgba?\(([\d.]+), ([\d.]+), ([\d.]+)/.exec(window.getComputedStyle(probe).color), light = 0;
            [0.2126, 0.7152, 0.0722].forEach(function (share, j) {
                var c = match ? match[j + 1] / 255 : 0;
                light += share * (c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4));
            });
            return (light > 0.36) ? '#111111' : '#ffffff';
        }
        // from a to b in the direction of the values, with round corners at b
        function bar(start, wide, a, b, r, sign) {
            var e = start + wide, c = b - sign * r, turn = (sign > 0) === isFlat ? 1 : 0;
            function q(along, aside) {
                return isFlat ? at(along, aside) : at(aside, along);
            }
            return 'M' + q(a, start) + ' L' + q(c, start) + (r > 0 ? ' A' + at(r, r) + ' 0 0 ' + turn + ' ' + q(b, start + r) + ' L' + q(b, e - r) +
                ' A' + at(r, r) + ' 0 0 ' + turn + ' ' + q(c, e) : ' L' + q(b, e)) + ' L' + q(a, e) + ' Z';
        }
        // from point to point, straight or in curves that never go beyond the values
        function curve(points) {
            var last = points.length - 1, slopes = [], turns = [], i;
            if (!p.smooth || last < 2) {
                return points.slice(1).map(function (q) { return ' L' + at(q.x, q.y); }).join('');
            }
            for (i = 0; i < last; i++) {
                slopes.push((points[i + 1].y - points[i].y) / (points[i + 1].x - points[i].x));
            }
            for (i = 0; i <= last; i++) {
                var s = slopes[Math.max(0, i - 1)], t = slopes[Math.min(last - 1, i)];
                turns.push(s * t <= 0 ? 0 : 2 * s * t / (s + t));
            }
            return slopes.map(function (slope, i) {
                var q = points[i], e = points[i + 1], third = (e.x - q.x) / 3;
                return ' C' + at(q.x + third, q.y + third * turns[i]) + ' ' + at(e.x - third, e.y - third * turns[i + 1]) + ' ' + at(e.x, e.y);
            }).join('');
        }
    }
});
