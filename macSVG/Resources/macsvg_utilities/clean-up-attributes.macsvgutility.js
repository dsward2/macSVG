// Clean Up Attributes: deletes attributes that make no difference to the drawing.

macsvgUtility({
    name: 'Clean Up Attributes',
    description: 'Deletes empty attributes, and attributes that only repeat what SVG does by itself, such as ' +
        'fill-opacity="1", so the file is smaller and easier to read. The drawing looks the same. An attribute stays ' +
        'if a group, a style rule, an animation or a use element could make it matter. Scripts are not checked, so ' +
        'drawings with scripts are skipped unless you allow them.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'empty', label: 'Empty attributes', type: 'boolean', default: true},
        {name: 'defaults', label: 'Attributes that repeat a default', type: 'boolean', default: true},
        {name: 'zeros', label: 'Positions that are 0 (x, y, cx, ...)', type: 'boolean', default: false},
        {name: 'allowScripts', label: 'Allow drawings that have scripts', type: 'boolean', default: false}
    ],

    examples: [
        {title: 'Empty and default attributes', show: 'code',
         drawing: '<rect x="20" y="20" width="60" height="40" fill="#4e79a7" stroke="none" opacity="1" class=""/><circle cx="140" cy="60" r="30" fill="#f28e2b" fill-opacity="1" style=""/>'},
        {title: 'Zeros as well', parameters: {zeros: true}, show: 'code',
         drawing: '<rect x="0" y="0" width="60" height="40" rx="0" fill="#4e79a7"/><circle cx="0" cy="60" r="30" fill="#f28e2b"/>'}
    ],

    run: function (context) {
        var p = context.parameters;
        if (context.hasScripts && !p.allowScripts) {
            return {message: 'This drawing has scripts, which may use the attributes. Tick "Allow drawings that have ' +
                'scripts" to clean up anyway.'};
        }
        // children get these from the elements around them
        var INHERITED = {
            'fill': /^(black|#000|#000000|rgb\(0, ?0, ?0\))$/i, 'fill-opacity': /^1(\.0+)?$/, 'fill-rule': /^nonzero$/,
            'stroke': /^none$/, 'stroke-width': /^1(\.0+)?(px)?$/, 'stroke-opacity': /^1(\.0+)?$/,
            'stroke-linecap': /^butt$/, 'stroke-linejoin': /^miter$/, 'stroke-miterlimit': /^4(\.0+)?$/,
            'stroke-dasharray': /^none$/, 'stroke-dashoffset': /^0(\.0+)?(px)?$/, 'clip-rule': /^nonzero$/,
            'visibility': /^visible$/, 'font-style': /^normal$/, 'font-variant': /^normal$/,
            'font-weight': /^(normal|400)$/, 'text-anchor': /^start$/, 'letter-spacing': /^(normal|0)$/,
            'word-spacing': /^(normal|0)$/, 'marker-start': /^none$/, 'marker-mid': /^none$/, 'marker-end': /^none$/,
            'shape-rendering': /^auto$/, 'text-rendering': /^auto$/, 'image-rendering': /^auto$/
        };
        var OWN = {
            'opacity': /^1(\.0+)?$/, 'stop-opacity': /^1(\.0+)?$/, 'flood-opacity': /^1(\.0+)?$/, 'clip-path': /^none$/,
            'mask': /^none$/, 'filter': /^none$/, 'text-decoration': /^none$/, 'vector-effect': /^none$/
        };
        var ZEROS = {rect: ['x', 'y'], image: ['x', 'y'], use: ['x', 'y'], foreignObject: ['x', 'y'],
            circle: ['cx', 'cy'], ellipse: ['cx', 'cy'], line: ['x1', 'y1', 'x2', 'y2']};
        var EMPTY = {'class': 1, style: 1, id: 1, transform: 1};

        // names that the style rules mention may matter in ways that cannot be seen here
        var css = '';
        macsvg.allElements().forEach(function (element) {
            if (element.localName === 'style') {
                css += element.textContent + '\n';
            }
        });
        var unknownStyles = /@import/i.test(css);
        for (var node = document.firstChild; node; node = node.nextSibling) {
            unknownStyles = unknownStyles || (node.nodeType === 7 && node.target === 'xml-stylesheet');
        }
        function inStyleRules(name) {
            var family = name.replace(/^(font|marker)-.*$/, '$1');     // font: ... also sets font-weight
            return unknownStyles || new RegExp('(^|[^\\w-])(' + name + '|' + family + '|all)(?![\\w-])').test(css);
        }

        var referenced = macsvg.referencedIds();
        // a use element gives its own fill, stroke and so on to what it shows
        function isShownElsewhere(element) {
            for (var node = element; node && node !== document.documentElement; node = node.parentNode) {
                if (referenced[node.getAttribute('id')] ||
                        /^(defs|symbol|marker|pattern|mask|clipPath)$/.test(node.localName)) {
                    return true;
                }
            }
            return false;
        }
        function animates(element, name) {
            return Array.prototype.some.call(element.children, function (child) {
                return child.getAttribute('attributeName') === name;
            });
        }
        function setAround(element, name) {
            var family = name.replace(/-.*$/, '');
            for (var node = element.parentNode; node && node.nodeType === 1; node = node.parentNode) {
                if (node.hasAttribute(name) || node.style.getPropertyValue(name) || animates(node, name) ||
                        ((family === 'font' || family === 'marker') && node.hasAttribute(family))) {
                    return true;
                }
            }
            return false;
        }

        var count = 0;
        var changes = [];
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            if (element === document.documentElement ||
                    /^(animate|animateTransform|animateMotion|animateColor|set|mpath)$/.test(element.localName)) {
                return;
            }
            var zeros = ZEROS[element.localName] || [];
            var remove = [];
            Array.prototype.slice.call(element.attributes).forEach(function (attribute) {
                var name = attribute.name, value = attribute.value.trim();
                if (value === '') {
                    if (p.empty && (EMPTY[name] || INHERITED[name] || OWN[name]) && css.indexOf('[') < 0 && !unknownStyles) {
                        remove.push(name);
                    }
                    return;
                }
                if (p.zeros && zeros.indexOf(name) >= 0 && /^[-+]?0(\.0+)?(px)?$/.test(value) && css.indexOf('[') < 0 &&
                        !inStyleRules(name)) {
                    remove.push(name);
                    return;
                }
                if (!p.defaults || animates(element, name)) {
                    return;
                }
                if (OWN[name] && OWN[name].test(value) && !inStyleRules(name)) {
                    remove.push(name);
                } else if (INHERITED[name] && INHERITED[name].test(value) && !inStyleRules(name) &&
                        !setAround(element, name) && !isShownElsewhere(element)) {
                    // the final test: the browser must agree that it makes no difference
                    var before = window.getComputedStyle(element).getPropertyValue(name);
                    element.removeAttribute(name);
                    var same = (window.getComputedStyle(element).getPropertyValue(name) === before);
                    element.setAttribute(name, attribute.value);
                    if (same) {
                        remove.push(name);
                    }
                }
            });
            if (remove.length > 0) {
                count += remove.length;
                changes.push({target: macsvg.targetOf(element), remove: remove});
            }
        });
        if (count === 0) {
            return {message: 'There are no attributes to delete.'};
        }
        return {changes: changes, message: 'Deleted ' + count + ' attribute' + (count === 1 ? '' : 's') + ' from ' +
            changes.length + ' element' + (changes.length === 1 ? '' : 's') + '.'};
    }
});
