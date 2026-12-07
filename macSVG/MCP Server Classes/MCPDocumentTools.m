//
//  MCPDocumentTools.m
//  macSVG
//

#import "MCPDocumentTools.h"
#import "MCPSnapshotRenderer.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "XMLOutlineController.h"

static const NSUInteger kMaxOutlineLines = 500;
static const NSUInteger kMaxSourceCharacters = 45000;     // clients limit the size of tool results
static const NSUInteger kLongAttributeValue = 300;

@interface MCPDocumentTools ()
@property (strong) NSMapTable * handles;        // MacSVGDocument (weak) -> handle string
@property (strong) MCPSnapshotRenderer * renderer;
@property (assign) NSUInteger lastHandleNumber;
@property (strong) NSMutableDictionary * elementHandles;     // macsvgid -> short element handle
@property (strong) NSMutableDictionary * macsvgids;          // element handle -> macsvgid
@end

@implementation MCPDocumentTools

- (instancetype)init
{
    self = [super init];
    if (self)
    {
        _handles = [NSMapTable weakToStrongObjectsMapTable];
        _renderer = [[MCPSnapshotRenderer alloc] init];
        _elementHandles = [NSMutableDictionary dictionary];
        _macsvgids = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSArray *)toolDefinitions
{
    NSDictionary * readOnly = @{@"readOnlyHint": @YES, @"openWorldHint": @NO};

    NSDictionary * documentProperty = @{@"type": @"string", @"description": @"Handle from list_documents"};

    return @[
        @{@"name": @"list_documents",
          @"description": @"List the SVG documents open in macSVG, frontmost first, with their handles and canvas sizes.",
          @"inputSchema": @{@"type": @"object", @"properties": @{}},
          @"annotations": readOnly},
        @{@"name": @"get_outline",
          @"description": @"List a document's element tree, one element per line: handle, tag, #id, shortened attributes and text. "
                  @"Use the handles with the other tools.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"element": @{@"type": @"string", @"description": @"Start at this element instead of the root"},
                      @"max_depth": @{@"type": @"integer", @"minimum": @0, @"description": @"Levels below the start to include"},
                      @"skip": @{@"type": @"integer", @"minimum": @0, @"description": @"Lines to skip, to continue a long outline"}},
                  @"required": @[@"document"]},
          @"annotations": readOnly},
        @{@"name": @"get_elements",
          @"description": @"Get the SVG source of chosen elements, or of the whole document. Embedded image data is always "
                  @"omitted, and long values are shortened unless full_values is true.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"elements": @{@"type": @"array", @"items": @{@"type": @"string"},
                              @"description": @"Element handles from get_outline or get_selection. Omit for the whole document."},
                      @"full_values": @{@"type": @"boolean", @"description": @"Do not shorten long values such as path data"}},
                  @"required": @[@"document"]},
          @"annotations": readOnly},
        @{@"name": @"get_selection",
          @"description": @"List the elements the user currently has selected in a document.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{@"document": documentProperty},
                  @"required": @[@"document"]},
          @"annotations": readOnly},
        @{@"name": @"render_preview",
          @"description": @"Render an open SVG document to a PNG image on a white background, so you can see it.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"element": @{@"type": @"string", @"description": @"Show only this element and its children, where it sits on the canvas"},
                      @"max_dimension": @{@"type": @"integer", @"minimum": @64, @"maximum": @2048,
                              @"description": @"Longest side of the image in pixels (default 1024)"}},
                  @"required": @[@"document"]},
          @"annotations": readOnly}];
}

- (BOOL)hasToolNamed:(NSString *)name
{
    return [[self.toolDefinitions valueForKey:@"name"] containsObject:name];
}

- (NSArray *)textContent:(NSString *)text
{
    return @[@{@"type": @"text", @"text": text}];
}

- (NSArray *)openDocuments
{
    NSMutableArray * documents = [NSMutableArray array];

    for (NSDocument * document in NSApp.orderedDocuments)
    {
        if ([document isMemberOfClass:[MacSVGDocument class]])
        {
            [documents addObject:document];
        }
    }

    // minimized or hidden documents are not in the window order
    for (NSDocument * document in [NSDocumentController sharedDocumentController].documents)
    {
        if ([document isMemberOfClass:[MacSVGDocument class]] && ![documents containsObject:document])
        {
            [documents addObject:document];
        }
    }

    return documents;
}

- (NSString *)handleForDocument:(MacSVGDocument *)document
{
    NSString * handle = [self.handles objectForKey:document];
    if (handle == nil)
    {
        handle = [NSString stringWithFormat:@"doc%lu", (unsigned long)++self.lastHandleNumber];
        [self.handles setObject:handle forKey:document];
    }
    return handle;
}

#pragma mark - elements

// Short handles stand in for the long macsvgid strings, and stay valid through undo
- (NSString *)handleForElement:(NSXMLElement *)element
{
    NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
    if (macsvgid == nil)
    {
        return @"-";
    }
    NSString * handle = self.elementHandles[macsvgid];
    if (handle == nil)
    {
        handle = [NSString stringWithFormat:@"e%lu", (unsigned long)self.elementHandles.count + 1];
        self.elementHandles[macsvgid] = handle;
        self.macsvgids[handle] = macsvgid;
    }
    return handle;
}

- (NSXMLElement *)findMacsvgid:(NSString *)macsvgid under:(NSXMLElement *)element
{
    if ([[element attributeForName:@"macsvgid"].stringValue isEqualToString:macsvgid])
    {
        return element;
    }
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            NSXMLElement * found = [self findMacsvgid:macsvgid under:(NSXMLElement *)child];
            if (found != nil)
            {
                return found;
            }
        }
    }
    return nil;
}

- (NSXMLElement *)elementForHandle:(NSString *)handle under:(NSXMLElement *)root
{
    NSString * macsvgid = self.macsvgids[handle];
    return macsvgid ? [self findMacsvgid:macsvgid under:root] : nil;
}

- (NSString *)unknownElementMessage:(id)handle
{
    return [NSString stringWithFormat:@"This document has no element %@. Call get_outline.", handle];
}

- (NSString *)shortened:(NSString *)value to:(NSUInteger)length
{
    if (value.length <= length)
    {
        return value;
    }
    NSRange range = [value rangeOfComposedCharacterSequenceAtIndex:length];
    return [NSString stringWithFormat:@"%@…[%lu more characters]", [value substringToIndex:range.location],
            (unsigned long)(value.length - range.location)];
}

- (NSString *)singleLine:(NSString *)value
{
    NSMutableArray * words = [[value componentsSeparatedByCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]] mutableCopy];
    [words removeObject:@""];
    return [words componentsJoinedByString:@" "];
}

- (NSString *)lineForElement:(NSXMLElement *)element
{
    NSMutableString * line = [NSMutableString stringWithFormat:@"%@ %@", [self handleForElement:element], element.name];

    NSString * identifier = [element attributeForName:@"id"].stringValue;
    if (identifier.length)
    {
        [line appendFormat:@" #%@", identifier];
    }

    for (NSXMLNode * attribute in element.attributes)
    {
        if (![attribute.name isEqualToString:@"id"] && ![attribute.name isEqualToString:@"macsvgid"])
        {
            NSString * value = [attribute.stringValue hasPrefix:@"data:"] ? @"data:[embedded data omitted]"
                    : [self shortened:[self singleLine:attribute.stringValue] to:60];
            [line appendFormat:@" %@=\"%@\"", attribute.name, value];
        }
    }

    NSMutableString * text = [NSMutableString string];
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLTextKind)
        {
            [text appendString:child.stringValue ?: @""];
        }
    }
    NSString * singleLineText = [self singleLine:text];
    if (singleLineText.length)
    {
        [line appendFormat:@" text: %@", [self shortened:singleLineText to:80]];
    }

    return line;
}

- (void)addOutlineOfElement:(NSXMLElement *)element depth:(NSInteger)depth maxDepth:(NSInteger)maxDepth
        lines:(NSMutableArray *)lines
{
    NSString * indent = [@"" stringByPaddingToLength:MIN(depth, 20) * 2 withString:@" " startingAtIndex:0];
    [lines addObject:[indent stringByAppendingString:[self lineForElement:element]]];

    if (depth >= maxDepth)
    {
        return;
    }

    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [self addOutlineOfElement:(NSXMLElement *)child depth:depth + 1 maxDepth:maxDepth lines:lines];
        }
    }
}

- (void)prepareElementForSource:(NSXMLElement *)element fullValues:(BOOL)fullValues
{
    [element removeAttributeForName:@"macsvgid"];

    if (!fullValues)
    {
        for (NSXMLNode * attribute in element.attributes)
        {
            // data URIs are replaced afterwards, as a whole
            if ([attribute.stringValue rangeOfString:@"data:"].location == NSNotFound)
            {
                attribute.stringValue = [self shortened:attribute.stringValue to:kLongAttributeValue];
            }
        }
    }

    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [self prepareElementForSource:(NSXMLElement *)child fullValues:fullValues];
        }
    }
}

- (NSString *)sourceOfElement:(NSXMLElement *)element fullValues:(BOOL)fullValues
{
    NSXMLElement * copy = [element copy];
    [self prepareElementForSource:copy fullValues:fullValues];

    NSString * source = [copy XMLStringWithOptions:NSXMLNodePreserveCDATA];

    NSRegularExpression * embeddedData = [NSRegularExpression
            regularExpressionWithPattern:@"(data:[^,\"'()<>]{0,100};base64,)[A-Za-z0-9+/=\\s&#;]{80,}"
            options:0 error:NULL];
    return [embeddedData stringByReplacingMatchesInString:source options:0
            range:NSMakeRange(0, source.length) withTemplate:@"$1[embedded data omitted]"];
}

- (NSArray *)selectedElementsInDocument:(MacSVGDocument *)document
{
    MacSVGDocumentWindowController * windowController = document.macSVGDocumentWindowController;
    SelectedElementsManager * manager = windowController.svgXMLDOMSelectionManager.selectedElementsManager;
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    NSMutableArray * result = [NSMutableArray array];

    NSMutableArray * candidates = [NSMutableArray array];
    for (NSUInteger i = 0; i < manager.selectedElementsCount; i++)
    {
        NSXMLElement * element = [manager xmlElementAtIndex:i];
        if (element != nil)
        {
            [candidates addObject:element];
        }
    }
    if (candidates.count == 0)
    {
        [candidates addObjectsFromArray:[windowController.xmlOutlineController selectedNodes]];
    }

    for (NSXMLNode * node in candidates)
    {
        // skip nodes that are no longer in the document, for example after undo
        NSString * macsvgid = (node.kind == NSXMLElementKind)
                ? [(NSXMLElement *)node attributeForName:@"macsvgid"].stringValue : nil;
        NSXMLElement * current = macsvgid ? [self findMacsvgid:macsvgid under:root] : nil;
        if (current != nil && ![result containsObject:current])
        {
            [result addObject:current];
        }
    }
    return result;
}

// A copy of the document in which everything but the element, its ancestors and definitions is hidden
- (NSString *)svgString:(MacSVGDocument *)document showingOnly:(NSXMLElement *)element
{
    NSXMLDocument * copy = [[NSXMLDocument alloc] initWithData:document.svgXmlDocument.XMLData
            options:NSXMLNodePreserveCDATA error:NULL];
    NSXMLElement * current = [self findMacsvgid:[element attributeForName:@"macsvgid"].stringValue
            under:copy.rootElement];

    NSSet * definitions = [NSSet setWithArray:@[@"defs", @"style", @"linearGradient", @"radialGradient",
            @"pattern", @"marker", @"clipPath", @"mask", @"filter", @"symbol"]];

    while (current.parent.kind == NSXMLElementKind)
    {
        NSXMLElement * parent = (NSXMLElement *)current.parent;
        for (NSXMLNode * child in parent.children)
        {
            if (child != current && child.kind == NSXMLElementKind && ![definitions containsObject:child.localName])
            {
                // hidden rather than removed, so references to it still work
                NSXMLElement * sibling = (NSXMLElement *)child;
                NSString * style = [sibling attributeForName:@"style"].stringValue ?: @"";
                [sibling removeAttributeForName:@"style"];
                [sibling addAttribute:[NSXMLNode attributeWithName:@"style"
                        stringValue:[style stringByAppendingString:@";display:none !important"]]];
            }
        }
        current = parent;
    }

    return [copy XMLStringWithOptions:NSXMLNodePreserveCDATA];
}

#pragma mark - tools

- (void)callToolNamed:(NSString *)name arguments:(NSDictionary *)arguments
        completion:(void (^)(NSArray * content, BOOL isError))completion
{
    if ([name isEqualToString:@"list_documents"])
    {
        NSMutableArray * list = [NSMutableArray array];
        for (MacSVGDocument * document in [self openDocuments])
        {
            NSSize size = [MCPSnapshotRenderer canvasSizeForRootElement:document.svgXmlDocument.rootElement];
            [list addObject:@{@"document": [self handleForDocument:document],
                    @"name": document.displayName ?: @"",
                    @"width": @(size.width), @"height": @(size.height),
                    @"unsaved_changes": document.documentEdited ? @YES : @NO}];
        }
        NSData * data = [NSJSONSerialization dataWithJSONObject:@{@"documents": list}
                options:NSJSONWritingPrettyPrinted error:NULL];
        completion([self textContent:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]], NO);
        return;
    }

    // the other tools act on one document
    MacSVGDocument * target = nil;
    for (MacSVGDocument * document in [self openDocuments])
    {
        if ([[self handleForDocument:document] isEqual:arguments[@"document"]])
        {
            target = document;
        }
    }
    if (target == nil)
    {
        completion([self textContent:@"No open document has that handle. Call list_documents."], YES);
        return;
    }

    NSXMLElement * root = target.svgXmlDocument.rootElement;

    NSXMLElement * element = nil;
    if ([arguments[@"element"] isKindOfClass:[NSString class]])
    {
        element = [self elementForHandle:arguments[@"element"] under:root];
        if (element == nil)
        {
            completion([self textContent:[self unknownElementMessage:arguments[@"element"]]], YES);
            return;
        }
    }

    if ([name isEqualToString:@"get_outline"])
    {
        NSNumber * depthNumber = arguments[@"max_depth"];
        NSInteger maxDepth = [depthNumber isKindOfClass:[NSNumber class]] ? depthNumber.integerValue : NSIntegerMax;
        NSMutableArray * allLines = [NSMutableArray array];
        [self addOutlineOfElement:element ?: root depth:0 maxDepth:maxDepth lines:allLines];

        NSNumber * skipNumber = arguments[@"skip"];
        NSUInteger skip = [skipNumber isKindOfClass:[NSNumber class]] ? (NSUInteger)MAX(0, skipNumber.integerValue) : 0;
        NSUInteger next = MIN(skip, allLines.count);

        NSMutableArray * lines = [NSMutableArray array];
        NSUInteger characters = 0;
        while (next < allLines.count && lines.count < kMaxOutlineLines && characters < kMaxSourceCharacters)
        {
            NSString * line = allLines[next++];
            characters += line.length + 1;
            [lines addObject:line];
        }
        if (next < allLines.count)
        {
            [lines addObject:[NSString stringWithFormat:@"(%lu more lines: call again with skip %lu)",
                    (unsigned long)(allLines.count - next), (unsigned long)next]];
        }
        completion([self textContent:[lines componentsJoinedByString:@"\n"]], NO);
        return;
    }

    if ([name isEqualToString:@"get_selection"])
    {
        NSArray * selected = [self selectedElementsInDocument:target];
        NSMutableArray * lines = [NSMutableArray array];
        for (NSXMLElement * selectedElement in selected)
        {
            NSMutableArray * ancestors = [NSMutableArray array];
            for (NSXMLNode * node = selectedElement.parent; node.kind == NSXMLElementKind; node = node.parent)
            {
                NSXMLElement * ancestor = (NSXMLElement *)node;
                [ancestors insertObject:[NSString stringWithFormat:@"%@ %@",
                        [self handleForElement:ancestor], ancestor.name] atIndex:0];
            }
            [lines addObject:[NSString stringWithFormat:@"%@%@", [self lineForElement:selectedElement],
                    ancestors.count ? [NSString stringWithFormat:@"   (inside: %@)",
                            [ancestors componentsJoinedByString:@" > "]] : @""]];
        }
        completion([self textContent:lines.count ? [lines componentsJoinedByString:@"\n"] : @"Nothing is selected."], NO);
        return;
    }

    if ([name isEqualToString:@"get_elements"])
    {
        NSArray * handles = [arguments[@"elements"] isKindOfClass:[NSArray class]] ? arguments[@"elements"] : nil;
        NSMutableArray * elements = [NSMutableArray array];
        for (id handle in handles)
        {
            NSXMLElement * found = [handle isKindOfClass:[NSString class]] ? [self elementForHandle:handle under:root] : nil;
            if (found == nil)
            {
                completion([self textContent:[self unknownElementMessage:handle]], YES);
                return;
            }
            [elements addObject:found];
        }
        BOOL fullValues = [arguments[@"full_values"] isKindOfClass:[NSNumber class]] && [arguments[@"full_values"] boolValue];

        NSMutableString * source = [NSMutableString string];
        for (NSXMLElement * chosen in elements.count ? elements : @[root])
        {
            if (elements.count)
            {
                [source appendFormat:@"<!-- element %@ -->\n", [self handleForElement:chosen]];
            }
            [source appendFormat:@"%@\n", [self sourceOfElement:chosen fullValues:fullValues]];
        }
        if (source.length > kMaxSourceCharacters)
        {
            NSString * note = [NSString stringWithFormat:@"\n(cut off: %lu characters in all. Ask for fewer elements.)",
                    (unsigned long)source.length];
            NSRange last = [source rangeOfComposedCharacterSequenceAtIndex:kMaxSourceCharacters];
            [source deleteCharactersInRange:NSMakeRange(last.location, source.length - last.location)];
            [source appendString:note];
        }
        completion([self textContent:source], NO);
        return;
    }

    // render_preview
    NSNumber * maxNumber = arguments[@"max_dimension"];
    NSInteger maxDimension = [maxNumber isKindOfClass:[NSNumber class]] ? maxNumber.integerValue : 1024;
    maxDimension = MAX(64, MIN(2048, maxDimension));

    NSString * svgString = element ? [self svgString:target showingOnly:element]
            : [target filteredSvgXmlDocumentStringWithOptions:NSXMLNodePreserveCDATA];

    [self.renderer renderSVGString:svgString maxDimension:maxDimension
            completion:^(NSData * pngData, NSSize pixelSize, NSString * errorMessage) {
        if (pngData == nil)
        {
            completion([self textContent:errorMessage ?: @"The preview could not be rendered."], YES);
            return;
        }
        completion(@[
                @{@"type": @"image", @"mimeType": @"image/png", @"data": [pngData base64EncodedStringWithOptions:0]},
                @{@"type": @"text", @"text": [NSString stringWithFormat:@"%.0f x %.0f pixels",
                        pixelSize.width, pixelSize.height]}], NO);
    }];
}

@end
