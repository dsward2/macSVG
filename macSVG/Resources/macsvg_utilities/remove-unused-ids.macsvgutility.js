// Remove Unused IDs: deletes id attributes that nothing in the document refers to.

macsvgUtility({
    name: 'Remove Unused IDs',
    description: 'Deletes the id attributes of the selected elements, or of the whole document, that no ' +
        'url(#id), href, style rule or animation timing refers to. Scripts are not checked, since they ' +
        'are not available to utilities, so documents with scripts are skipped unless you allow them.',
    usesSelection: true,
    preview: true,
    parameters: [
        {name: 'allowScripts', label: 'Allow documents that have scripts', type: 'boolean', default: false}
    ],

    examples: [
        {title: 'Ids that nothing uses', show: 'code',
         drawing: '<defs><linearGradient id="glow"><stop offset="0" stop-color="#fde68a"/><stop offset="1" stop-color="#f97316"/></linearGradient></defs><rect id="rect1234" width="90" height="60" fill="url(#glow)"/><circle id="circle77" cx="140" cy="60" r="30"/>'}
    ],

    run: function (context) {
        if (context.hasScripts && !context.parameters.allowScripts) {
            return {message: 'This document has scripts, which may use ids. Tick "Allow documents that have ' +
                'scripts" to remove the unused ids anyway.'};
        }

        // every id that is mentioned in an attribute value or in a style element
        var referenced = {};
        function noteReferences(text) {
            var pattern = /#([^\s)"';,#]+)/g;
            var match;
            while ((match = pattern.exec(text)) !== null) {
                referenced[match[1]] = true;
            }
        }
        function noteTimingReferences(text) {
            var pattern = /([A-Za-z_][\w\-:]*)\./g;
            var match;
            while ((match = pattern.exec(text)) !== null) {
                referenced[match[1]] = true;
            }
        }

        macsvg.allElements().forEach(function (element) {
            Array.prototype.forEach.call(element.attributes, function (attribute) {
                if (attribute.name === 'id' || attribute.name === 'macsvgid') {
                    return;
                }
                noteReferences(attribute.value);
                if (attribute.name === 'begin' || attribute.name === 'end') {
                    noteTimingReferences(attribute.value);
                }
            });
            if (element.localName === 'style') {
                noteReferences(element.textContent);
            }
        });

        var changes = [];
        macsvg.elementsInScope(context.selectedIds).forEach(function (element) {
            var id = element.getAttribute('id');
            if (id !== null && !referenced[id]) {
                changes.push({target: macsvg.targetOf(element), remove: ['id']});
            }
        });

        if (changes.length === 0) {
            return {message: 'Every id is in use.'};
        }
        return {changes: changes, message: changes.length + ' unused id' + (changes.length === 1 ? '' : 's') +
            ' removed.'};
    }
});
