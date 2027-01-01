// QR Codes and Barcodes: QR codes for texts, web addresses and Wi-Fi networks; Code 128, Code 39, EAN and UPC barcodes.

macsvgUtility({
    name: 'QR Codes and Barcodes',
    description: 'Adds a QR code with a text, a web address or the access to a Wi-Fi network, or a barcode. EAN and UPC codes are for numbers ' +
        'that were assigned to a book or a product; the last digit is added if it is missing. Code 128 and Code 39 hold any short text. ' +
        'Try a finished code with a phone before you print it. Everyone who scans a Wi-Fi code can read its password.',
    usesSelection: true,
    selectionLabel: 'As large as the selected shape',
    preview: true,
    parameters: [
        {name: 'kind', label: 'Kind', type: 'choice', default: 'QR code', options: ['QR code', 'Code 128', 'Code 39', 'EAN-13', 'EAN-8', 'UPC-A']},

        {name: 'holds', label: 'Contents', type: 'choice', default: 'Text or web address', options: ['Text or web address', 'Wi-Fi network'], showIf: {kind: 'QR code'}},
        {name: 'text', label: 'Text or web address', type: 'string', default: 'https://macsvg.org', showIf: {kind: 'QR code', holds: 'Text or web address'}},
        {name: 'network', label: 'Name of the network', type: 'string', default: 'Guests', showIf: {kind: 'QR code', holds: 'Wi-Fi network'}},
        {name: 'password', label: 'Password (empty: none)', type: 'string', default: '', showIf: {kind: 'QR code', holds: 'Wi-Fi network'}},
        {name: 'level', label: 'Still readable with damage', type: 'choice', default: '15 percent', options: ['7 percent', '15 percent', '25 percent', '30 percent'],
            showIf: {kind: 'QR code'}},
        {name: 'look', label: 'Look', type: 'choice', default: 'Squares', options: ['Squares', 'Round corners', 'Dots'], showIf: {kind: 'QR code'}},
        {name: 'logo', label: 'Room for a logo (percent)', type: 'number', default: 0, min: 0, max: 40, slider: [0, 35, 1], showIf: {kind: 'QR code'}},

        {name: 'word', label: 'Text', type: 'string', default: 'macSVG 2.0', showIf: {kind: 'Code 128'}},
        {name: 'capitals', label: 'Text (A-Z, 0-9)', type: 'string', default: 'MACSVG-2', showIf: {kind: 'Code 39'}},
        {name: 'ean13', label: 'Number (12 or 13 digits)', type: 'string', default: '978-0-00-000000-2', showIf: {kind: 'EAN-13'}},
        {name: 'ean8', label: 'Number (7 or 8 digits)', type: 'string', default: '0000000', showIf: {kind: 'EAN-8'}},
        {name: 'upc', label: 'Number (11 or 12 digits)', type: 'string', default: '01234567890', showIf: {kind: 'UPC-A'}},
        {name: 'high', label: 'Height (percent of width)', type: 'number', default: 45, min: 5, max: 200, slider: [10, 100, 5], showIf: {kind: ['Code 128', 'Code 39', 'EAN-13', 'EAN-8', 'UPC-A']}},
        {name: 'written', label: 'Write the text below', type: 'boolean', default: true, showIf: {kind: ['Code 128', 'Code 39', 'EAN-13', 'EAN-8', 'UPC-A']}},
        {name: 'font', label: 'Font', type: 'string', default: 'Helvetica, Arial, sans-serif', showIf: {kind: ['Code 128', 'Code 39', 'EAN-13', 'EAN-8', 'UPC-A'], written: true}},

        {name: 'size', label: 'Size (percent)', type: 'number', default: 60, min: 1, max: 100, slider: [5, 100, 1]},
        {name: 'color', label: 'Color', type: 'color', alpha: false, default: '#000000'},
        {name: 'background', label: 'Background (or none)', type: 'color', none: true, default: '#ffffff'},
        {name: 'quiet', label: 'Empty border around it', type: 'boolean', default: true}
    ],

    examples: [
        {title: 'QR code for a web address', parameters: {size: 90}},
        {title: 'Dots, with room for a logo', parameters: {look: 'Dots', logo: 20, level: '30 percent', color: '#0f4a96', size: 90}},
        {title: 'Wi-Fi network', parameters: {holds: 'Wi-Fi network', network: 'Guests', password: 'welcome', look: 'Round corners', size: 90}},
        {title: 'Code 128', parameters: {kind: 'Code 128', size: 90}},
        {title: 'EAN-13', parameters: {kind: 'EAN-13', size: 90}},
        {title: 'UPC-A', parameters: {kind: 'UPC-A', size: 90}}
    ],

    run: function (context) {
        var p = context.parameters, isQR = (p.kind === 'QR code');

        // ---- checks, which the sheet does not do

        var wrong = [['size', 'Size', 1, 100]].concat(isQR ? [['logo', 'Room for a logo', 0, 40]] : [['high', 'Height', 5, 200]]).filter(function (limit) {
            return !(Number(p[limit[0]]) >= limit[2] && Number(p[limit[0]]) <= limit[3]);
        })[0];
        if (wrong) {
            return {message: wrong[1] + ' must be a number from ' + wrong[2] + ' to ' + wrong[3] + '.'};
        }
        var color = String(p.color).trim(), background = String(p.background).trim() || 'none';
        var notColor = [color, background].filter(function (text, i) { return !macsvg.isColor(text) || (i === 0 && text === 'none'); })[0];
        if (notColor !== undefined) {
            return {message: '"' + notColor + '" is not a color.'};
        }

        // ---- the code in units of its thinnest line: its size, the path data, and the texts

        var code = isQR ? qr() : barcode();
        if (code.message) {
            return code;
        }
        var box = macsvg.pageBox();
        if (context.selectedIds.length > 0) {
            var bounds = macsvg.contentBounds(context.svg, {onlyIds: context.selectedIds});
            if (!bounds || !(bounds.width > 0) || !(bounds.height > 0)) {
                return {message: 'The selection has no size that the code could take.'};
            }
            box = [bounds.x, bounds.y, bounds.width, bounds.height];
        }
        var scale = Math.min(box[2] / code.width, box[3] / code.height) * p.size / 100;
        function n(value) {
            return String(Number(value.toPrecision(7)));
        }
        var used = {}, id = macsvg.freeId(isQR ? 'qrCode' : 'barcode', used), paint = macsvg.escapeAttribute(color), hint = '';
        if (background !== 'none' && brightness(background) - brightness(color) < 0.4) {
            hint = ' Many readers need a dark color on a light background; this one may not be readable.';
        }
        return {
            add: [{parent: 'root', svg: '<g id="' + id + '" transform="translate(' + n(box[0] + (box[2] - code.width * scale) / 2) + ' ' +
                n(box[1] + (box[3] - code.height * scale) / 2) + ') scale(' + n(scale) + ')">' +
                (background === 'none' ? '' : '<rect width="' + n(code.width) + '" height="' + n(code.height) + '" fill="' + macsvg.escapeAttribute(background) + '"/>') +
                '<path id="' + macsvg.freeId(isQR ? 'qrSquares' : 'bars', used) + '" d="' + code.data + '" fill="' + paint + '"/>' +
                (code.texts ? '<g fill="' + paint + '" font-family="' + macsvg.escapeAttribute(p.font) + '" font-size="' + n(code.fontSize) + '" text-anchor="middle">' + code.texts + '</g>' : '') +
                '</g>'}],
            message: 'Added ' + id + ' with ' + code.note + '.' + hint
        };

        function brightness(text) {
            var probe = document.createElementNS('http://www.w3.org/2000/svg', 'g');
            probe.setAttribute('style', 'color:' + text);
            context.svg.appendChild(probe);
            var match = /rgba?\(([\d.]+), ([\d.]+), ([\d.]+)/.exec(window.getComputedStyle(probe).color);
            context.svg.removeChild(probe);
            return match ? (0.299 * match[1] + 0.587 * match[2] + 0.114 * match[3]) / 255 : 0;
        }
        function safe(text) {
            return String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
        }

        // ---- QR code (ISO/IEC 18004)

        function qr() {
            var text = String(p.text);
            if (p.holds === 'Wi-Fi network') {
                if (!p.network) {
                    return {message: 'Enter the name of the network.'};
                }
                var escaped = function (word) { return String(word).replace(/([\\;,:"])/g, '\\$1'); };
                text = 'WIFI:T:' + (p.password ? 'WPA;S:' + escaped(p.network) + ';P:' + escaped(p.password) : 'nopass;S:' + escaped(p.network)) + ';;';
            }
            if (text === '') {
                return {message: 'Enter a text or a web address.'};
            }
            var level = {'7 percent': 0, '15 percent': 1, '25 percent': 2, '30 percent': 3}[p.level];
            // for each level and version: correction bytes in a block, and the number of blocks
            var perBlock = [
                [7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
                [10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28],
                [13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, 28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
                [17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, 28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30]
            ][level];
            var blockCounts = [
                [1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25],
                [1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49],
                [1, 1, 2, 2, 4, 4, 6, 6, 8, 8, 8, 10, 12, 16, 12, 17, 16, 18, 21, 20, 23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62, 65, 68],
                [1, 1, 2, 4, 4, 4, 5, 6, 8, 8, 11, 11, 16, 16, 18, 16, 19, 21, 25, 25, 25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74, 77, 81]
            ][level];

            // the text as bits: only digits, only capitals and a few signs, or bytes
            var bits = [], signs = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:', i, j, mode, length;
            function put(value, count) {
                for (var k = count - 1; k >= 0; k--) {
                    bits.push((value >>> k) & 1);
                }
            }
            if (/^\d+$/.test(text)) {
                mode = 0;
                length = text.length;
                for (i = 0; i < length; i += 3) {
                    put(Number(text.substr(i, 3)), text.substr(i, 3).length * 3 + 1);
                }
            } else if (/^[0-9A-Z $%*+\-.\/:]+$/.test(text)) {
                mode = 1;
                length = text.length;
                for (i = 0; i < length; i += 2) {
                    if (i + 1 < length) {
                        put(signs.indexOf(text[i]) * 45 + signs.indexOf(text[i + 1]), 11);
                    } else {
                        put(signs.indexOf(text[i]), 6);
                    }
                }
            } else {
                mode = 2;
                var bytes;
                try {
                    bytes = unescape(encodeURIComponent(text));
                } catch (error) {
                    return {message: 'The text has a character that cannot be used.'};
                }
                length = bytes.length;
                for (i = 0; i < length; i++) {
                    put(bytes.charCodeAt(i), 8);
                }
            }
            var content = bits, version, capacity, all;
            for (version = 1; version <= 40; version++) {
                all = Math.floor(places(version) / 8);
                capacity = (all - perBlock[version - 1] * blockCounts[version - 1]) * 8;
                var counter = [[10, 9, 8], [12, 11, 16], [14, 13, 16]][version < 10 ? 0 : version < 27 ? 1 : 2][mode];
                if (4 + counter + content.length <= capacity) {
                    break;
                }
            }
            if (version > 40) {
                return {message: 'The text is too long for a QR code.' + (level > 0 ? ' Less room for damage leaves more for the text.' : '')};
            }
            bits = [];
            put([1, 2, 4][mode], 4);
            put(length, counter);
            bits = bits.concat(content);
            put(0, Math.min(4, capacity - bits.length));
            put(0, (8 - bits.length % 8) % 8);
            for (i = 0; bits.length < capacity; i++) {
                put(i % 2 ? 0x11 : 0xec, 8);
            }

            // blocks with Reed-Solomon correction, then mixed byte by byte
            var exp = [], log = [], value = 1;
            for (i = 0; i < 255; i++) {
                exp[i] = value;
                log[value] = i;
                value = (value << 1) ^ (value > 127 ? 0x11d : 0);
            }
            function times(a, b) {
                return a && b ? exp[(log[a] + log[b]) % 255] : 0;
            }
            var count = blockCounts[version - 1], extra = perBlock[version - 1], generator = [1];
            for (i = 0; i < extra; i++) {
                var next = generator.concat([0]);
                for (j = 0; j < generator.length; j++) {
                    next[j + 1] ^= times(generator[j], exp[i]);
                }
                generator = next;
            }
            var blocks = [], start = 0, short = Math.floor(all / count) - extra, longOnes = all % count;
            for (i = 0; i < count; i++) {
                var data = [], size = short + (i >= count - longOnes ? 1 : 0);
                for (j = 0; j < size; j++) {
                    data.push(parseInt(bits.slice((start + j) * 8, (start + j + 1) * 8).join(''), 2));
                }
                start += size;
                var rest = data.concat(generator.slice(1).map(function () { return 0; }));
                for (j = 0; j < size; j++) {
                    var factor = rest[j];
                    for (var k = 1; factor && k <= extra; k++) {
                        rest[j + k] ^= times(generator[k], factor);
                    }
                }
                blocks.push([data, rest.slice(size)]);
            }
            var mixed = [];
            [0, 1].forEach(function (part) {
                for (var j = 0; j < (part ? extra : short + 1); j++) {
                    blocks.forEach(function (block) {
                        if (j < block[part].length) {
                            mixed.push(block[part][j]);
                        }
                    });
                }
            });

            // the fixed parts of the picture
            var side = version * 4 + 17, grid = [], fixed = [], x, y;
            for (y = 0; y < side; y++) {
                grid.push(new Array(side).fill(0));
                fixed.push(new Array(side).fill(0));
            }
            function set(x, y, dark) {
                if (x >= 0 && y >= 0 && x < side && y < side) {
                    grid[y][x] = dark ? 1 : 0;
                    fixed[y][x] = 1;
                }
            }
            for (i = 0; i < side; i++) {
                set(6, i, i % 2 === 0);
                set(i, 6, i % 2 === 0);
            }
            [[3, 3], [side - 4, 3], [3, side - 4]].forEach(function (eye) {
                for (var dy = -4; dy <= 4; dy++) {
                    for (var dx = -4; dx <= 4; dx++) {
                        var ring = Math.max(Math.abs(dx), Math.abs(dy));
                        set(eye[0] + dx, eye[1] + dy, ring !== 2 && ring !== 4);
                    }
                }
            });
            var spots = alignment(version);
            spots.forEach(function (sx, a) {
                spots.forEach(function (sy, b) {
                    if ((a === 0 && b === 0) || (a === 0 && b === spots.length - 1) || (a === spots.length - 1 && b === 0)) {
                        return;
                    }
                    for (var dy = -2; dy <= 2; dy++) {
                        for (var dx = -2; dx <= 2; dx++) {
                            set(sx + dx, sy + dy, Math.max(Math.abs(dx), Math.abs(dy)) !== 1);
                        }
                    }
                });
            });
            function remainder(value, divisor, count) {
                var rest = value;
                for (var k = 0; k < count; k++) {
                    rest = (rest << 1) ^ ((rest >>> (count - 1)) * divisor);
                }
                return rest;
            }
            function format(mask) {
                var value = [1, 0, 3, 2][level] << 3 | mask, code = (value << 10 | remainder(value, 0x537, 10)) ^ 0x5412;
                function bit(k) {
                    return (code >>> k) & 1;
                }
                for (var k = 0; k < 15; k++) {
                    if (k < 8) {
                        set(8, k < 6 ? k : k + 1, bit(k));
                        set(side - 1 - k, 8, bit(k));
                    } else {
                        set(k === 8 ? 7 : 14 - k, 8, bit(k));
                        set(8, side - 15 + k, bit(k));
                    }
                }
                set(8, side - 8, 1);
            }
            format(0);
            if (version >= 7) {
                var number = version << 12 | remainder(version, 0x1f25, 12);
                for (i = 0; i < 18; i++) {
                    set(side - 11 + i % 3, Math.floor(i / 3), (number >>> i) & 1);
                    set(Math.floor(i / 3), side - 11 + i % 3, (number >>> i) & 1);
                }
            }

            // the bytes, in columns of two from the right, up and down
            var at = 0, up = true;
            for (var right = side - 1; right > 0; right -= 2) {
                if (right === 6) {
                    right = 5;
                }
                for (i = 0; i < side; i++) {
                    y = up ? side - 1 - i : i;
                    for (j = 0; j < 2; j++) {
                        x = right - j;
                        if (!fixed[y][x]) {
                            grid[y][x] = at < mixed.length * 8 ? (mixed[at >> 3] >>> (7 - at % 8)) & 1 : 0;
                            at++;
                        }
                    }
                }
                up = !up;
            }

            // the mask that leaves the fewest patterns that disturb a reader
            var masks = [
                function (x, y) { return (x + y) % 2; }, function (x, y) { return y % 2; }, function (x) { return x % 3; }, function (x, y) { return (x + y) % 3; },
                function (x, y) { return (Math.floor(x / 3) + Math.floor(y / 2)) % 2; }, function (x, y) { return x * y % 2 + x * y % 3; },
                function (x, y) { return (x * y % 2 + x * y % 3) % 2; }, function (x, y) { return ((x + y) % 2 + x * y % 3) % 2; }
            ];
            function turn(mask) {
                for (var y = 0; y < side; y++) {
                    for (var x = 0; x < side; x++) {
                        if (!fixed[y][x] && masks[mask](x, y) === 0) {
                            grid[y][x] ^= 1;
                        }
                    }
                }
            }
            var best = 0, least = Infinity;
            for (i = 0; i < 8; i++) {
                turn(i);
                format(i);
                var points = penalty();
                if (points < least) {
                    least = points;
                    best = i;
                }
                turn(i);
            }
            turn(best);
            format(best);

            function penalty() {
                var sum = 0, dark = 0;
                for (var way = 0; way < 2; way++) {
                    for (var y = 0; y < side; y++) {
                        var line = '';
                        for (var x = 0; x < side; x++) {
                            line += way ? grid[x][y] : grid[y][x];
                        }
                        (line.match(/0{5,}|1{5,}/g) || []).forEach(function (run) {
                            sum += run.length - 2;
                        });
                        for (x = line.indexOf('1011101'); x >= 0; x = line.indexOf('1011101', x + 1)) {
                            sum += (/^(0000)?$/.test(line.slice(Math.max(0, x - 4), x)) ? 40 : 0) + (/^(0000)?$/.test(line.slice(x + 7, x + 11)) ? 40 : 0);
                        }
                    }
                }
                for (y = 0; y < side; y++) {
                    for (x = 0; x < side; x++) {
                        dark += grid[y][x];
                        if (x && y && grid[y][x] === grid[y - 1][x] && grid[y][x] === grid[y][x - 1] && grid[y][x] === grid[y - 1][x - 1]) {
                            sum += 3;
                        }
                    }
                }
                return sum + Math.floor(Math.abs(dark / side / side - 0.5) * 20) * 10;
            }

            // the room for a logo; the correction has to replace what is missing
            var hole = Math.ceil(side * p.logo / 100);
            if (hole > 0) {
                hole += 1 - hole % 2;
                if (hole * hole / (side * side) > [0.07, 0.15, 0.25, 0.3][level] * 0.45) {
                    return {message: 'The room for the logo is too large for a code that stays readable with ' + p.level + ' damage.' +
                        (level < 3 ? ' Choose a higher percentage.' : ' Make it smaller.')};
                }
                for (y = (side - hole) / 2; y < (side + hole) / 2; y++) {
                    for (x = (side - hole) / 2; x < (side + hole) / 2; x++) {
                        grid[y][x] = 0;
                    }
                }
            }

            var border = p.quiet ? 4 : 0, d = '';
            if (p.look === 'Dots') {        // the three large squares and the small ones stay in one piece
                for (y = 0; y < side; y++) {
                    for (x = 0; x < side; x++) {
                        var isEye = (x < 7 && y < 7) || (x >= side - 7 && y < 7) || (x < 7 && y >= side - 7);
                        if (grid[y][x] && !isEye) {
                            d += 'M' + (x + border + 0.05) + ',' + (y + border + 0.5) + 'a.45,.45 0 0 1 .9,0a.45,.45 0 0 1 -.9,0Z';
                            grid[y][x] = 0;
                        }
                    }
                }
                d = d.replace(/\d+\.\d{3,}/g, function (text) { return String(Number(Number(text).toFixed(2))); });
            }
            return {
                width: side + 2 * border, height: side + 2 * border, data: outline(grid, side, border, p.look === 'Squares' ? 0 : 0.5) + d,
                note: side + ' by ' + side + ' squares for ' + text.length + ' character' + (text.length === 1 ? '' : 's')
            };
        }

        // how many squares a version has for data and correction
        function places(version) {
            var count = (16 * version + 128) * version + 64;
            if (version >= 2) {
                var spots = Math.floor(version / 7) + 2;
                count -= (25 * spots - 10) * spots - 55;
                count -= (version >= 7) ? 36 : 0;
            }
            return count;
        }
        function alignment(version) {
            if (version === 1) {
                return [];
            }
            var spots = Math.floor(version / 7) + 2, step = (version === 32) ? 26 : Math.ceil((version * 4 + 4) / (spots * 2 - 2)) * 2, list = [6];
            for (var k = spots - 2; k >= 0; k--) {
                list.push(version * 4 + 10 - k * step);
            }
            return list;
        }

        // the outlines of the dark areas, so that no hairlines show between the squares; r rounds the corners
        function outline(grid, side, border, r) {
            var edges = {}, data = [], steps = [[1, 0], [0, 1], [-1, 0], [0, -1]];
            function dark(x, y) {
                return x >= 0 && y >= 0 && x < side && y < side && grid[y][x];
            }
            for (var y = 0; y < side; y++) {
                for (var x = 0; x < side; x++) {
                    if (dark(x, y)) {       // clockwise around the square
                        [[x, y, !dark(x, y - 1)], [x + 1, y, !dark(x + 1, y)], [x + 1, y + 1, !dark(x, y + 1)], [x, y + 1, !dark(x - 1, y)]].forEach(function (e, way) {
                            if (e[2]) {
                                (edges[e[0] + ' ' + e[1]] = edges[e[0] + ' ' + e[1]] || {})[way] = true;
                            }
                        });
                    }
                }
            }
            Object.keys(edges).forEach(function (key) {
                Object.keys(edges[key]).forEach(function (first) {
                    if (!edges[key][first]) {
                        return;
                    }
                    var corner = key.split(' ').map(Number), way = Number(first), points = [];
                    while (edges[corner.join(' ')] && edges[corner.join(' ')][way]) {
                        edges[corner.join(' ')][way] = false;
                        var old = way;
                        corner = [corner[0] + steps[way][0], corner[1] + steps[way][1]];
                        var here = edges[corner.join(' ')];
                        way = [1, 0, 3].map(function (t) { return (old + t) % 4; }).filter(function (w) { return here[w]; })[0];
                        if (way === undefined) {        // around; the first corner is one only if the way turns there
                            way = Number(first);
                        }
                        if (way !== old) {
                            points.push([corner[0] + border, corner[1] + border, old, way]);
                        }
                        if (corner.join(' ') === key && way === Number(first)) {
                            break;
                        }
                    }
                    data.push(points.map(function (q, k) {
                        var into = steps[q[2]], out = steps[q[3]];
                        if (!r) {
                            return k === 0 ? 'M' + q[0] + ',' + q[1] : (q[2] % 2 ? 'V' + q[1] : 'H' + q[0]);
                        }
                        return (k ? 'L' : 'M') + (q[0] - into[0] * r) + ',' + (q[1] - into[1] * r) + 'A' + r + ',' + r + ' 0 0 ' +
                            ((q[3] - q[2] + 4) % 4 === 1 ? 1 : 0) + ' ' + (q[0] + out[0] * r) + ',' + (q[1] + out[1] * r);
                    }).join('') + 'Z');
                });
            });
            return data.join('');
        }

        // ---- barcodes

        function barcode() {
            var left = 10, right = 10, row, texts = '', isLong = null, text, note, size = 9.2, k;     // row: 1 for dark, 0 for light
            function digit(character, x) {
                return '<text x="' + x + '" y="@">' + safe(character) + '</text>';
            }
            if (p.kind === 'Code 128') {
                text = String(p.word);
                if (!/^[ -~]+$/.test(text) || text.length > 80) {
                    return {message: 'Code 128 holds 1 to 80 letters, digits and signs, without accents.'};
                }
                row = code128(text);
            } else if (p.kind === 'Code 39') {
                text = String(p.capitals).toUpperCase().trim();
                if (!/^[0-9A-Z \-.$\/+%]+$/.test(text) || text.length > 50) {
                    return {message: 'Code 39 holds 1 to 50 letters from A to Z, digits, spaces and the signs - . $ / + %.'};
                }
                row = code39('*' + text + '*');
            } else {
                var count = {'EAN-13': 13, 'EAN-8': 8, 'UPC-A': 12}[p.kind], number = String(p[{'EAN-13': 'ean13', 'EAN-8': 'ean8', 'UPC-A': 'upc'}[p.kind]]).replace(/[\s\-]/g, '');
                if (!/^\d+$/.test(number) || (number.length !== count && number.length !== count - 1)) {
                    return {message: p.kind + ' needs ' + (count - 1) + ' digits, or ' + count + ' with the check digit.'};
                }
                var sum = 0;
                for (k = 0; k < count - 1; k++) {       // 3 and 1 in turn, 3 for the last one
                    sum += Number(number[k]) * ((count - 2 - k) % 2 ? 1 : 3);
                }
                var check = String((10 - sum % 10) % 10);
                if (number.length === count && number[count - 1] !== check) {
                    return {message: 'The last digit of ' + number + ' does not fit; it would have to be ' + check + '. Check the number.'};
                }
                text = number.slice(0, count - 1) + check;
                row = ean(text);
                var end = row.length;
                left = (count === 13) ? 11 : (count === 12) ? 9 : 7;
                right = (count === 12) ? 9 : 7;
                isLong = function (x) {
                    return x < 3 || x >= end - 3 || Math.abs(x - (end - 1) / 2) <= 2 || (count === 12 && (x < 10 || x >= end - 10));
                };
                for (k = 0; k < count; k++) {
                    if (count === 8) {
                        texts += digit(text[k], left + 3 + 7 * k + (k > 3 ? 5 : 0) + 3.5);
                    } else {
                        var place = (count === 12) ? k + 1 : k;     // UPC-A is EAN-13 with a zero in front
                        texts += digit(text[k], place === 0 ? 5 : count === 12 && place === 1 ? 4.5 : count === 12 && place === 12 ? left + end + 4.5 :
                            left + 3 + 7 * (place - 1) + (place > 6 ? 5 : 0) + 3.5);
                    }
                }
            }
            if (!isLong) {
                texts = digit(text, left + row.length / 2);
                size = Math.max(6, row.length * 0.06);
            }
            if (!p.quiet) {     // digits beside the bars keep their place
                var keepLeft = p.written && (p.kind === 'EAN-13' || p.kind === 'UPC-A') ? left : 0, keepRight = p.written && p.kind === 'UPC-A' ? right : 0;
                texts = texts.replace(/x="([\d.]+)"/g, function (all, x) { return 'x="' + (Number(x) - left + keepLeft) + '"'; });
                left = keepLeft;
                right = keepRight;
            }
            var top = p.quiet ? 4 : 0, high = row.length * p.high / 100, more = (isLong && p.written) ? size * 0.5 : 0, width = left + row.length + right, d = '';
            for (var x = 0; x < row.length; x++) {
                if (row[x] === '1' && row[x - 1] !== '1') {
                    var to = x + 1;
                    while (row[to] === '1') {
                        to++;
                    }
                    d += 'M' + (left + x) + ',' + top + 'H' + (left + to) + 'V' + Number((top + high + (isLong && isLong(x) ? more : 0)).toFixed(3)) + 'H' + (left + x) + 'Z';
                }
            }
            return {
                width: width, height: top + high + (p.written ? size * 1.05 : 0) + top, data: d, fontSize: size,
                texts: p.written ? texts.replace(/@/g, function (all, at, whole) { return whole.slice(at - 3, at) === 'y="' ? String(Number((top + high + size * 0.9).toFixed(3))) : all; }) : '',
                note: 'the ' + (isLong ? 'number ' : 'text ') + text
            };
        }

        function widths(list) {         // dark and light in turn
            return list.split('').map(function (count, k) { return (k % 2 ? '0' : '1').repeat(Number(count)); }).join('');
        }
        function code128(text) {
            var table = ('212222 222122 222221 121223 121322 131222 122213 122312 132212 221213 221312 231212 112232 122132 122231 113222 123122 123221 223211 221132 221231 213212 ' +
                '223112 312131 311222 321122 321221 312212 322112 322211 212123 212321 232121 111323 131123 131321 112313 132113 132311 211313 231113 231311 112133 112331 ' +
                '132131 113123 113321 133121 313121 211331 231131 213113 213311 213131 311123 311321 331121 312113 312311 332111 314111 221411 431111 111224 111422 121124 ' +
                '121421 141122 141221 112214 112412 122114 122411 142112 142211 241211 221114 413111 241112 134111 111242 121142 121241 114212 124112 124211 411212 421112 ' +
                '421211 212141 214121 412121 111143 111341 131141 114113 114311 411113 411311 113141 114131 311141 411131 211412 211214 211232 2331112').split(' ');
            var codes = [], isPairs = null, at = 0;
            while (at < text.length) {
                var digits = /^\d*/.exec(text.slice(at))[0].length;
                // two digits in one sign, if there are enough of them
                var pairs = digits >= 2 && (isPairs || digits >= 6 || (digits >= 4 && (at === 0 || at + digits === text.length)) || (digits === 2 && text.length === 2));
                if (pairs && !isPairs && digits % 2 && at > 0) {
                    pairs = false;      // the first one alone
                }
                if (pairs !== isPairs) {
                    codes.push(isPairs === null ? (pairs ? 105 : 104) : (pairs ? 99 : 100));
                    isPairs = pairs;
                }
                codes.push(pairs ? Number(text.substr(at, 2)) : text.charCodeAt(at) - 32);
                at += pairs ? 2 : 1;
            }
            codes.push(codes.reduce(function (sum, code, k) { return sum + code * Math.max(1, k); }, 0) % 103, 106);
            return codes.map(function (code) { return widths(table[code]); }).join('');
        }
        function code39(text) {
            var signs = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. *$/+%';
            var table = ('000110100 100100001 001100001 101100000 000110001 100110000 001110000 000100101 100100100 001100100 100001001 001001001 101001000 000011001 100011000 ' +
                '001011000 000001101 100001100 001001100 000011100 100000011 001000011 101000010 000010011 100010010 001010010 000000111 100000110 001000110 000010110 ' +
                '110000001 011000001 111000000 010010001 110010000 011010000 010000101 110000100 011000100 010010100 010101000 010100010 010001010 000101010').split(' ');
            return text.split('').map(function (sign) {
                return widths(table[signs.indexOf(sign)].replace(/1/g, '3').replace(/0/g, '1'));
            }).join('0');
        }
        function ean(text) {
            var table = '0001101 0011001 0010011 0111101 0100011 0110001 0101111 0111011 0110111 0001011'.split(' ');
            function other(row) {
                return row.replace(/./g, function (bit) { return bit === '1' ? '0' : '1'; });
            }
            var order = 'LLLL', digits = text;
            if (text.length > 8) {
                digits = (text.length === 12) ? '0' + text : text;
                order = 'LLLLLL LLGLGG LLGGLG LLGGGL LGLLGG LGGLLG LGGGLL LGLGLG LGLGGL LGGLGL'.split(' ')[digits[0]];
                digits = digits.slice(1);
            }
            var half = digits.length / 2;
            return '101' + digits.slice(0, half).split('').map(function (d, k) {
                return order[k] === 'L' ? table[d] : other(table[d]).split('').reverse().join('');
            }).join('') + '01010' + digits.slice(half).split('').map(function (d) { return other(table[d]); }).join('') + '101';
        }
    }
});
