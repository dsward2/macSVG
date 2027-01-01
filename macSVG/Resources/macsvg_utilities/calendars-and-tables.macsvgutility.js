// Calendars and Tables: a month, a whole year, or a table with rows and columns.

macsvgUtility({
    name: 'Calendars and Tables',
    description: 'Adds the calendar of a month or a year, or a table, as large as the page or the selected shape. Mark days like this: ' +
        '1, 14, 24-26, or with a note: 14: Party. In a year, write the month first: 7/4, 12/24-12/26. In a table, commas separate the columns and ' +
        'semicolons the rows; without any text it stays empty. Sizes are in percent.',
    usesSelection: true,
    selectionLabel: 'As large as the selected shape',
    preview: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'Month', options: ['Month', 'Year', 'Table']},

        {name: 'month', label: 'Month', type: 'number', default: new Date().getMonth() + 1, min: 1, max: 12, slider: [1, 12, 1], showIf: {kind: 'Month'}},
        {name: 'year', label: 'Year', type: 'number', default: new Date().getFullYear(), min: 1600, max: 9999, showIf: {kind: ['Month', 'Year']}},
        {name: 'monday', label: 'Weeks start on Monday', type: 'boolean', default: false, showIf: {kind: ['Month', 'Year']}},
        {name: 'weeks', label: 'Week numbers', type: 'boolean', default: false, showIf: {kind: ['Month', 'Year']}},
        {name: 'boxes', label: 'A box for each day', type: 'boolean', default: true, showIf: {kind: 'Month'}},
        {name: 'others', label: 'Days of the other months', type: 'boolean', default: false, showIf: {kind: 'Month'}},
        {name: 'abreast', label: 'Months side by side', type: 'number', default: 4, min: 1, max: 12, slider: [1, 12, 1], showIf: {kind: 'Year'}},
        {name: 'marked', label: 'Marked days', type: 'string', default: '', showIf: {kind: ['Month', 'Year']}},
        {name: 'language', label: 'Language (en, de, fr, es\u2026)', type: 'string', default: 'en', showIf: {kind: ['Month', 'Year']}},

        {name: 'cells', label: 'Cells', type: 'string', default: 'Planet, Moons, Day (hours); Earth, 1, 24; Mars, 2, 24.6; Jupiter, 95, 9.9', showIf: {kind: 'Table'}},
        {name: 'rows', label: 'At least so many rows', type: 'number', default: 4, min: 1, max: 200, slider: [1, 30, 1], showIf: {kind: 'Table'}},
        {name: 'columns', label: 'At least so many columns', type: 'number', default: 3, min: 1, max: 50, slider: [1, 15, 1], showIf: {kind: 'Table'}},
        {name: 'heading', label: 'The first row is a heading', type: 'boolean', default: true, showIf: {kind: 'Table'}},
        {name: 'stripes', label: 'Stripes', type: 'boolean', default: true, showIf: {kind: 'Table'}},
        {name: 'lines', label: 'Lines', type: 'choice', default: 'Between rows', options: ['All', 'Between rows', 'None'], showIf: {kind: 'Table'}},
        {name: 'even', label: 'Columns of the same width', type: 'boolean', default: false, showIf: {kind: 'Table'}},
        {name: 'fills', label: 'Fill the whole height', type: 'boolean', default: false, showIf: {kind: 'Table'}},
        {name: 'size', label: 'Text size (percent)', type: 'number', default: 5, min: 0.5, max: 20, slider: [1, 12, 0.25], showIf: {kind: 'Table'}},

        {name: 'margin', label: 'Margin (percent)', type: 'number', default: 5, min: 0, max: 45, slider: [0, 30, 1]},
        {name: 'accent', label: 'Color of the heading', type: 'color', default: '#1d4ed8'},
        {name: 'ink', label: 'Text color', type: 'color', default: '#1f2937'},
        {name: 'weekend', label: 'Color of weekends', type: 'color', default: '#dc2626', showIf: {kind: ['Month', 'Year']}},
        {name: 'mark', label: 'Color of marked days', type: 'color', default: '#fde68a', showIf: {kind: ['Month', 'Year']}},
        {name: 'line', label: 'Line color', type: 'color', default: '#cbd5e1', showIf: {kind: ['Month', 'Table']}},
        {name: 'background', label: 'Background (or none)', type: 'color', none: true, default: 'none'},
        {name: 'font', label: 'Font', type: 'string', default: 'Helvetica, Arial, sans-serif'}
    ],

    examples: [
        {title: 'Month'},
        {title: 'Marked days and week numbers', parameters: {month: 12, marked: '6, 14: Party, 24-26: Holidays', weeks: true, monday: true}},
        {title: 'Month in German', parameters: {month: 3, language: 'de', monday: true, boxes: false}},
        {title: 'Year', parameters: {kind: 'Year', marked: '1/1, 7/4, 12/25'}, size: [300, 225]},
        {title: 'Table', parameters: {kind: 'Table'}},
        {title: 'Table with all lines', parameters: {kind: 'Table', lines: 'All', stripes: false, even: true}}
    ],

    run: function (context) {
        var p = context.parameters, kind = p.kind, isTable = (kind === 'Table'), DAY = 86400000;

        // ---- checks, which the sheet does not do

        // name, label, smallest and largest value, and whether it must be a whole number
        var wrong = [['margin', 'Margin', 0, 45]].concat(isTable ? [['rows', 'The number of rows', 1, 200, true], ['columns', 'The number of columns', 1, 50, true], ['size', 'Text size', 0.5, 20]] :
            [['year', 'Year', 1600, 9999, true]], kind === 'Month' ? [['month', 'Month', 1, 12, true]] : [], kind === 'Year' ? [['abreast', 'Months side by side', 1, 12, true]] : []).filter(function (limit) {
            var value = Number(p[limit[0]]);
            return !(value >= limit[2] && value <= limit[3]) || (limit[4] && value !== Math.round(value));
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a ' + (wrong[4] ? 'whole ' : '') + 'number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var paints = {};
        var notColor = ['accent', 'ink', 'background'].concat(isTable ? ['line'] : ['weekend', 'mark'], kind === 'Month' ? ['line'] : []).filter(function (name) {
            paints[name] = String(p[name]).trim() || (name === 'background' ? 'none' : '');
            return !macsvg.isColor(paints[name]);
        })[0];
        if (notColor) {
            return {message: '"' + paints[notColor] + '" is not a color.'};
        }

        // ---- the area: the page, or the box around the selected shape

        var box = macsvg.pageBox();
        if (context.selectedIds.length > 0) {
            var bounds = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
            if (!bounds || !(bounds.width > 0) || !(bounds.height > 0)) {
                return {message: 'The selection has no size that this could take.'};
            }
            box = [bounds.x, bounds.y, bounds.width, bounds.height];
        }
        var side = Math.min(box[2], box[3]), margin = side * p.margin / 100, x0 = box[0] + margin, y0 = box[1] + margin, width = box[2] - 2 * margin, height = box[3] - 2 * margin;
        var digits = (side >= 200) ? 2 : (side >= 20) ? 3 : 5, used = {}, groups = {}, order = [], shapes = '', lines = '', thin = side / 500, note;
        function n(value) {
            return String(Number(value.toFixed(digits)) || 0);
        }
        function rect(x, y, w, h, color, more) {
            return '<rect x="' + n(x) + '" y="' + n(y) + '" width="' + n(w) + '" height="' + n(h) + '" fill="' + macsvg.escapeAttribute(color) + '"' + (more || '') + '/>';
        }

        // the width of a text as it will be drawn, measured at 100 pixels
        var probe = document.createElementNS('http://www.w3.org/2000/svg', 'text'), widths = {};
        probe.setAttribute('style', 'font-size:100px;font-weight:normal;font-style:normal;letter-spacing:0;visibility:hidden');
        probe.style.fontFamily = p.font;
        context.svg.appendChild(probe);
        function widthOf(text, size, isBold) {
            var key = (isBold ? 'b' : 'n') + text;
            if (!widths.hasOwnProperty(key)) {
                probe.style.fontWeight = isBold ? 'bold' : 'normal';
                probe.textContent = text;
                widths[key] = probe.getComputedTextLength();
            }
            return widths[key] * size / 100;
        }
        function shortened(text, room, size, isBold) {
            if (widthOf(text, size, isBold) <= room) {
                return text;
            }
            while (text.length > 1 && widthOf(text + '\u2026', size, isBold) > room) {
                text = text.slice(0, -1);
            }
            return text.trim() + '\u2026';
        }
        // texts of one kind go into one group; y is the middle of the letters
        function write(name, text, x, y, size, color, anchor, isBold) {
            if (!groups[name]) {
                groups[name] = {start: '<g id="' + macsvg.freeId(name, used) + '" fill="' + macsvg.escapeAttribute(color) + '" font-size="' + n(size) + '"' + (isBold ? ' font-weight="bold"' : '') +
                    (anchor === 'middle' ? ' text-anchor="middle"' : '') + '>', inside: '', anchor: anchor};
                order.push(name);
            }
            groups[name].inside += '<text x="' + n(x) + '" y="' + n(y + size * 0.355) + '"' + (anchor !== groups[name].anchor ? ' text-anchor="' + anchor + '"' : anchor === 'end' ? ' text-anchor="end"' : '') + '>' +
                String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;') + '</text>';
        }

        var failed = isTable ? table() : calendar();
        context.svg.removeChild(probe);
        if (failed) {
            return failed;
        }
        var id = macsvg.freeId(isTable ? 'table' : 'calendar', used);
        return {
            add: [{parent: 'root', svg: '<g id="' + id + '" font-family="' + macsvg.escapeAttribute(p.font) + '">' +
                (paints.background === 'none' ? '' : rect(box[0], box[1], box[2], box[3], paints.background)) + shapes +
                (lines && '<path id="' + macsvg.freeId(isTable ? 'tableLines' : 'calendarLines', used) + '" d="' + lines.trim() + '" fill="none" stroke="' + macsvg.escapeAttribute(paints.line) +
                    '" stroke-width="' + n(thin) + '" stroke-linecap="square"/>') +
                order.map(function (name) { return groups[name].start + groups[name].inside + '</g>'; }).join('') + '</g>'}],
            message: 'Added ' + id + ' with ' + note + '.'
        };

        // ---- calendar

        function calendar() {
            var year = Number(p.year), names, weekdays = [], marks = {}, bad, language = String(p.language).trim() || 'en', i;
            function named(options, time) {
                options.timeZone = 'UTC';
                options.calendar = 'gregory';
                return new Intl.DateTimeFormat(language, options).format(new Date(time));
            }
            try {
                names = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12].map(function (month) { return named({month: 'long'}, Date.UTC(2023, month - 1, 15)); });
                for (i = 0; i < 7; i++) {       // 1 January 2023 was a Sunday
                    weekdays.push([named({weekday: 'short'}, Date.UTC(2023, 0, 1 + i)), named({weekday: 'narrow'}, Date.UTC(2023, 0, 1 + i))]);
                }
            } catch (error) {
                return {message: '"' + language + '" is not a language. Write a short form such as en, de, fr, es or ja.'};
            }
            names = names.map(function (name) { return name.charAt(0).toLocaleUpperCase() + name.slice(1); });

            // marked days: 4, 24-26, 7/4 or 12/24-12/26, each with a note behind a colon; a comma in a note belongs to it if no day follows
            function dayOf(text, month) {
                var match = /^(?:(\d{1,2})\/)?(\d{1,2})$/.exec(text.trim());
                month = match && match[1] ? Number(match[1]) : month;
                if (!match || !month || month > 12 || !(match[2] >= 1) || match[2] > new Date(Date.UTC(year, month, 0)).getUTCDate()) {
                    return null;
                }
                return Date.UTC(year, month - 1, Number(match[2]));
            }
            String(p.marked).split(/[,;](?=\s*\d[\d\/\-\u2013\s]*(?:[:,;]|$))/).forEach(function (part) {
                var colon = part.indexOf(':'), days = (colon < 0 ? part : part.slice(0, colon)).trim(), ends = days.split(/[\-\u2013]/);
                if (days === '') {
                    return;
                }
                var from = dayOf(ends[0], kind === 'Month' ? Number(p.month) : 0), to = (ends.length > 1) ? dayOf(ends[1], from === null ? 0 : new Date(from).getUTCMonth() + 1) : from;
                if (from === null || to === null || to < from || ends.length > 2) {
                    bad = bad || days;
                    return;
                }
                for (var day = from; day <= to; day += DAY) {
                    marks[day] = (colon < 0 ? '' : part.slice(colon + 1).trim());
                }
            });
            if (bad) {
                return {message: '"' + bad + '" is not a day of ' + (kind === 'Month' ? names[p.month - 1] + ' ' + year + '. Write days like 14 or 24-26.' : year + '. Write days like 7/4 or 12/24-12/26.')};
            }

            if (kind === 'Month') {
                var title = names[p.month - 1] + ' ' + year, size = Math.min(height * 0.085, width * 0.075);
                size = Math.min(size, size * width / widthOf(title, size, true));
                write('calendarTitle', title, x0 + width / 2, y0 + size * 0.55, size, paints.accent, 'middle', true);
                month(Number(p.month), x0, y0 + size * 1.45, width, height - size * 1.45, Boolean(p.boxes), Boolean(p.others), 0);
                note = title;
                return null;
            }
            var across = Number(p.abreast), down = Math.ceil(12 / across), head = Math.min(height * 0.07, width * 0.07);
            write('calendarTitle', year, x0 + width / 2, y0 + head * 0.55, head, paints.accent, 'middle', true);
            var wide = width / (across + (across - 1) * 0.14), top = y0 + head * 1.5, room = height - head * 1.5, high = room / (down + (down - 1) * 0.14);
            var name = Math.min(high * 0.11, wide * 0.11), widest = Math.max.apply(null, names.map(function (text) { return widthOf(text, name, true); }));
            name *= Math.min(1, wide / widest);
            for (i = 0; i < 12; i++) {
                var x = x0 + (i % across) * wide * 1.14, y = top + Math.floor(i / across) * high * 1.14;
                write('calendarMonths', names[i], x + wide / 2, y + name * 0.55, name, paints.accent, 'middle', true);
                month(i + 1, x, y + name * 1.35, wide, high - name * 1.35, false, false, 6);
            }
            note = 'the year ' + year;
            return null;

            function month(number, x, y, w, h, hasBoxes, hasOthers, leastRows) {
                var first = Date.UTC(year, number - 1, 1), last = Date.UTC(year, number, 0), lead = (new Date(first).getUTCDay() + (p.monday ? 6 : 0)) % 7;
                var rows = Math.max(leastRows, Math.ceil((lead + (last - first) / DAY + 1) / 7)), side = p.weeks ? 0.6 : 0, cw = w / (7 + side), ch = h / (rows + 0.55);
                var left = x + side * cw, top = y + ch * 0.55, size = Math.min(cw * 0.5, ch * (hasBoxes ? 0.3 : 0.58)), small = hasBoxes || kind === 'Month' ? Math.min(ch * 0.3, cw * 0.36) : Math.min(ch * 0.46, cw * 0.4), c, r;
                if (hasBoxes) {
                    size = Math.min(size, cw * 0.3);
                }
                var isShort = weekdays.every(function (names) { return widthOf(names[0], small) < cw * 0.95; });
                for (c = 0; c < 7; c++) {
                    var weekday = (c + (p.monday ? 1 : 0)) % 7;
                    write('calendarWeekdays', weekdays[weekday][isShort ? 0 : 1], left + (c + 0.5) * cw, y + ch * 0.27, small, paints.ink, 'middle', true);
                }
                for (r = 0; r < rows; r++) {
                    for (c = 0; c < 7; c++) {
                        var day = first + (r * 7 + c - lead) * DAY, isIn = (day >= first && day <= last), date = new Date(day), cx = left + c * cw, cy = top + r * ch;
                        if (!isIn && !hasOthers) {
                            continue;
                        }
                        var isMarked = isIn && marks.hasOwnProperty(day);
                        if (isMarked) {
                            var d = Math.min(cw, ch) * 0.94;
                            shapes += hasBoxes ? rect(cx, cy, cw, ch, paints.mark) : '<circle cx="' + n(cx + cw / 2) + '" cy="' + n(cy + ch / 2) + '" r="' + n(d / 2) + '" fill="' + macsvg.escapeAttribute(paints.mark) + '"/>';
                        }
                        var isWeekend = (date.getUTCDay() % 6 === 0), group = !isIn ? 'calendarOtherDays' : isWeekend ? 'calendarWeekends' : 'calendarDays';
                        var color = isWeekend && isIn ? paints.weekend : paints.ink;
                        if (hasBoxes) {
                            write(group, date.getUTCDate(), cx + size * 0.35, cy + size * 0.7, size, color, 'start');
                        } else {
                            write(group, date.getUTCDate(), cx + cw / 2, cy + ch / 2, size, color, 'middle');
                        }
                        if (isMarked && marks[day] && kind === 'Month') {
                            var tiny = hasBoxes ? size * 0.62 : Math.min(size * 0.45, ch * 0.2), space = hasBoxes ? cw - size * 0.5 : cw * 0.95;
                            var words = marks[day].split(/\s+/), text = '', row = 0, most = hasBoxes ? Math.max(1, Math.floor((ch - size * 1.3) / tiny / 1.15)) : 1;
                            while (words.length && row < most) {
                                text = words.shift();
                                while (words.length && (row === most - 1 || widthOf(text + ' ' + words[0], tiny) <= space)) {
                                    text += ' ' + words.shift();
                                }
                                write('calendarNotes', shortened(text, space, tiny), hasBoxes ? cx + size * 0.35 : cx + cw / 2,
                                    hasBoxes ? cy + size * 1.3 + tiny * (0.5 + row * 1.15) : cy + ch - tiny * 0.35, tiny, paints.ink, hasBoxes ? 'start' : 'middle');
                                row++;
                            }
                        }
                    }
                    var start = first + (r * 7 - lead) * DAY;
                    if (p.weeks && start <= last) {     // the week of the Thursday in this row, counted from the one with the first Thursday of a year
                        var thursday = start + (p.monday ? 3 : 4) * DAY, week = Math.floor((thursday - Date.UTC(new Date(thursday).getUTCFullYear(), 0, 1)) / DAY / 7) + 1;
                        write('calendarWeeks', week, x + side * cw / 2, hasBoxes ? top + r * ch + size * 0.7 : top + (r + 0.5) * ch, Math.min(size * 0.7, cw * 0.3), paints.accent, 'middle');
                    }
                }
                if (hasBoxes) {
                    for (r = 0; r <= rows; r++) {
                        lines += 'M' + n(left) + ',' + n(top + r * ch) + ' H' + n(left + 7 * cw) + ' ';
                    }
                    for (c = 0; c <= 7; c++) {
                        lines += 'M' + n(left + c * cw) + ',' + n(top) + ' V' + n(top + rows * ch) + ' ';
                    }
                }
                if (groups.calendarOtherDays) {
                    groups.calendarOtherDays.start = groups.calendarOtherDays.start.replace(/( fill-opacity="0.4")?>$/, ' fill-opacity="0.4">');
                }
            }
        }

        // ---- table

        function table() {
            var text = String(p.cells), isPasted = /\t/.test(text);       // from a spreadsheet
            var cells = text.trim() === '' ? [] : text.split(isPasted ? /\r?\n/ : /[;\n]/).map(function (row) {
                return row.split(isPasted ? '\t' : ',').map(function (cell) { return cell.trim(); });
            });
            while (cells.length && cells[cells.length - 1].join('') === '') {
                cells.pop();
            }
            var rows = Math.max(cells.length, Number(p.rows)), columns = Math.max.apply(null, [Number(p.columns)].concat(cells.map(function (row) { return row.length; }))), r, c;
            if (rows > 200 || columns > 50) {
                return {message: 'A table can have up to 200 rows and 50 columns; this one has ' + rows + ' and ' + columns + '.'};
            }
            var size = side * p.size / 100, high = p.fills ? height / rows : size * 2.1, pad = size * 0.6, shrunk = false;
            if (high * rows > height * 1.0001) {
                high = height / rows;
            }
            if (size > high * 0.75) {
                size = high * 0.75;
                pad = size * 0.6;
                shrunk = true;
            }
            function cell(r, c) {
                return (cells[r] && cells[r][c]) || '';
            }
            // as wide as their texts, and the rest shared; or narrower where there is not enough room
            var wide = [], isNumber = [], first = p.heading ? 1 : 0, total = 0, cut = 0;
            for (c = 0; c < columns; c++) {
                var most = size * 1.5, filled = 0, numbers = 0;
                for (r = 0; r < rows; r++) {
                    most = Math.max(most, widthOf(cell(r, c), size, r < first) + 2 * pad);
                    if (r >= first && cell(r, c)) {
                        filled++;
                        numbers += /^[\-\u2212+]?[$\u20ac\u00a3]?\s?\d[\d.'\u2019\s]*\s?[%\u20ac]?$/.test(cell(r, c)) ? 1 : 0;
                    }
                }
                isNumber.push(filled > 0 && numbers === filled);
                wide.push(p.even ? 1 : most);
                total += wide[c];
            }
            if (p.even || total <= width) {
                var more = p.even ? 0 : (width - total) / columns;
                wide = wide.map(function (one) { return p.even ? width / columns : one + more; });
            } else {        // only the widest ones give way
                var limit = width, rest = wide.slice().sort(function (a, b) { return a - b; }), room = width;
                for (c = 0; c < columns; c++) {
                    if (rest[c] * (columns - c) >= room) {
                        limit = room / (columns - c);
                        break;
                    }
                    room -= rest[c];
                }
                wide = wide.map(function (one) { return Math.min(one, limit); });
            }
            var top = y0 + (height - high * rows) / 2, x = x0;
            if (p.heading) {
                shapes += rect(x0, top, width, high, paints.accent, ' id="' + macsvg.freeId('tableHeading', used) + '"');
            }
            if (p.stripes) {
                for (r = first + 1; r < rows; r += 2) {
                    shapes += rect(x0, top + r * high, width, high, paints.accent, ' fill-opacity="0.08"');
                }
            }
            var headColor = onColor(paints.accent);
            for (c = 0; c < columns; c++) {
                for (r = 0; r < rows; r++) {
                    var full = cell(r, c), isHead = r < first;
                    if (full) {
                        var shown = shortened(full, wide[c] - 2 * pad + size * 0.01, size, isHead);
                        cut += (shown === full) ? 0 : 1;
                        write(isHead ? 'tableHeadings' : 'tableCells', shown, isNumber[c] ? x + wide[c] - pad : x + pad, top + (r + 0.5) * high, size, isHead ? headColor : paints.ink,
                            isNumber[c] ? 'end' : 'start', isHead);
                    }
                }
                x += wide[c];
                if (p.lines === 'All' && c < columns - 1) {
                    lines += 'M' + n(x) + ',' + n(top) + ' V' + n(top + rows * high) + ' ';
                }
            }
            if (p.lines !== 'None') {
                for (r = (p.lines === 'All' ? 0 : 1); r <= rows - (p.lines === 'All' ? 0 : 1); r++) {
                    lines += 'M' + n(x0) + ',' + n(top + r * high) + ' H' + n(x0 + width) + ' ';
                }
                if (p.lines === 'All') {
                    lines += 'M' + n(x0) + ',' + n(top) + ' V' + n(top + rows * high) + ' M' + n(x0 + width) + ',' + n(top) + ' V' + n(top + rows * high);
                }
            }
            note = rows + ' row' + (rows === 1 ? '' : 's') + ' and ' + columns + ' column' + (columns === 1 ? '' : 's') + (shrunk ? '; the text is smaller, to fit the height' : '') +
                (cut ? '; ' + cut + ' text' + (cut === 1 ? ' was' : 's were') + ' too long and had to be shortened' : '');
            return null;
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
    }
});
