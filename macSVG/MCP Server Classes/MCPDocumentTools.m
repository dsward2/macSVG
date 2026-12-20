//
//  MCPDocumentTools.m
//  macSVG
//

#import "MCPDocumentTools.h"
#import "MCPSnapshotRenderer.h"
#import "MCPPreviewPanel.h"
#import "MCPDocumentEditor.h"
#import "AnimationLoopEstimator.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "XMLOutlineController.h"
#import "MacSVGAppDelegate.h"
#import "WebKitInterface.h"
#import "SVGWebKitController.h"
#import <WebKit/WebKit.h>

static const NSUInteger kMaxOutlineLines = 500;
static const NSUInteger kMaxSourceCharacters = 45000;     // clients limit the size of tool results
static const NSUInteger kLongAttributeValue = 300;
static const NSUInteger kMaxPreviewTimes = 6;
static NSString * const kResourcePrefix = @"macsvg://document/";

@interface MCPDocumentTools ()
@property (strong) MCPSnapshotRenderer * renderer;
@property (strong) NSMutableDictionary * elementHandles;     // macsvgid -> short element handle
@property (strong) NSMutableDictionary * macsvgids;          // element handle -> macsvgid
@end

@implementation MCPDocumentTools

- (instancetype)init
{
    self = [super init];
    if (self)
    {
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
          @"description": @"Render an open SVG document to a PNG image on a white background, so you can see it. "
                  @"Without time or times, an animated document is shown only as it is at time zero.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"element": @{@"type": @"string", @"description": @"Show only this element and its children, where it sits on the canvas"},
                      @"max_dimension": @{@"type": @"integer", @"minimum": @64, @"maximum": @2048,
                              @"description": @"Longest side of the image in pixels (default 1024, or 512 with several times)"},
                      @"time": @{@"type": @"number", @"minimum": @0,
                              @"description": @"Show the animation this many seconds after its start"},
                      @"times": @{@"type": @"array", @"items": @{@"type": @"number", @"minimum": @0}, @"minItems": @1,
                              @"maxItems": @6, @"description": @"Several times in seconds, one image for each"}},
                  @"required": @[@"document"]},
          @"annotations": readOnly},
        @{@"name": @"add_elements",
          @"description": @"Insert one or more SVG elements. Scripts, event handlers and links outside the document are "
                  @"refused. The user can undo the whole call in one step. Look at render_preview afterwards. "
                  @"When drawing in steps, send one call at a time and wait for its result, so that the user sees "
                  @"each part appear. On image elements, xlink:href=\"macsvg:sample-image\" inserts a sample picture.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"svg": @{@"type": @"string", @"description": @"Elements only, without an enclosing <svg>"},
                      @"parent": @{@"type": @"string", @"description": @"Element handle to insert into (default: the root)"},
                      @"position": @{@"type": @"integer", @"minimum": @0,
                              @"description": @"Index among the parent's child elements; later ones draw on top (default: the end)"}},
                  @"required": @[@"document", @"svg"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @NO, @"openWorldHint": @NO}},
        @{@"name": @"set_attributes",
          @"description": @"Change attributes or text of one element. Give null for an attribute to remove it. "
                  @"Changing an id does not update references to it.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"element": @{@"type": @"string"},
                      @"attributes": @{@"type": @"object", @"additionalProperties": @{@"type": @[@"string", @"null"]}},
                      @"text": @{@"type": @"string", @"description": @"New text content, for text, tspan, title, desc or style"}},
                  @"required": @[@"document", @"element"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @YES, @"openWorldHint": @NO}},
        @{@"name": @"replace_element",
          @"description": @"Replace an element and its children with one new SVG element. The id is kept if the new one has none. "
                  @"Use get_elements with full_values first, so that nothing is lost.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"element": @{@"type": @"string"},
                      @"svg": @{@"type": @"string"}},
                  @"required": @[@"document", @"element", @"svg"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @YES, @"openWorldHint": @NO}},
        @{@"name": @"delete_elements",
          @"description": @"Delete elements and their children.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"elements": @{@"type": @"array", @"items": @{@"type": @"string"}}},
                  @"required": @[@"document", @"elements"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @YES, @"openWorldHint": @NO}},
        @{@"name": @"set_animation_state",
          @"description": @"Play or stop a document's SMIL animation in its macSVG window, as the Animate checkbox does, "
                  @"so the user can watch. playing runs it, paused freezes it, off shows the drawing without animation "
                  @"for editing. Does not change the document. list_documents shows the current state.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"state": @{@"type": @"string", @"enum": @[@"playing", @"paused", @"off"]}},
                  @"required": @[@"document", @"state"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @NO, @"idempotentHint": @YES,
                  @"openWorldHint": @NO}},
        @{@"name": @"set_export_duration",
          @"description": @"Set how many seconds of the animation macSVG's video and animated GIF exports include. "
                  @"Saved in the document as one Undo step. For a seamless loop, give the length of one loop: a time "
                  @"in which every repeating animation completes whole cycles (for example 16 for cycles of 4, 8 and "
                  @"16 seconds). Give 0 to remove it, then exports use an estimate. list_documents shows the stored "
                  @"value and macSVG's estimate.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"seconds": @{@"type": @"number", @"minimum": @0, @"maximum": @3600,
                              @"description": @"Export length in seconds; 0 removes it"}},
                  @"required": @[@"document", @"seconds"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @NO, @"idempotentHint": @YES,
                  @"openWorldHint": @NO}},
        @{@"name": @"new_document",
          @"description": @"Open a new untitled SVG document, as File > New does. It may start with a background "
                  @"rectangle and a sample text element, which you can delete. Returns its handle and outline. "
                  @"When another document is open, give the width and height of its svg element (list_documents "
                  @"shows them), so that the new drawing has the same size.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"width": @{@"type": @"integer", @"minimum": @1, @"maximum": @10000,
                              @"description": @"Canvas width in pixels (default: the New dialog's, normally 480)"},
                      @"height": @{@"type": @"integer", @"minimum": @1, @"maximum": @10000,
                              @"description": @"Canvas height in pixels (default: the New dialog's, normally 360)"},
                      @"animation_library": @{@"type": @"string",
                              @"enum": @[@"none", @"SVG.js", @"GSAP", @"D3", @"Anime.js", @"Snap.svg"],
                              @"description": @"Optional. Link this JavaScript animation library (from the jsDelivr CDN) and add "
                                      @"a script, id animation-script, that animates the sample text as a starting point. "
                                      @"Default none. Not needed for SMIL animation (animate and animateTransform elements)."}}},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @NO, @"openWorldHint": @NO}},
        @{@"name": @"save_document",
          @"description": @"Ask the user to save a document. macSVG shows a confirmation, or the Save panel for a new "
                  @"document, and nothing is written unless the user agrees. Returns at once, before the user answers; "
                  @"list_documents shows unsaved_changes false after it is saved.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{@"document": documentProperty},
                  @"required": @[@"document"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @YES, @"openWorldHint": @NO}}];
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

// Shared by every instance, so that a handle and a resource URI keep naming the same
// document when the server is restarted from Settings
- (NSString *)handleForDocument:(MacSVGDocument *)document
{
    static NSMapTable * handles;        // MacSVGDocument (weak) -> handle string
    static NSUInteger lastHandleNumber;
    if (handles == nil)
    {
        handles = [NSMapTable weakToStrongObjectsMapTable];
    }

    NSString * handle = [handles objectForKey:document];
    if (handle == nil)
    {
        handle = [NSString stringWithFormat:@"doc%lu", (unsigned long)++lastHandleNumber];
        [handles setObject:handle forKey:document];
    }
    return handle;
}

#pragma mark - resources

- (NSString *)mimeTypeOfDocument:(MacSVGDocument *)document
{
    return [document.svgXmlDocument.rootElement.localName isEqualToString:@"svg"]
            ? @"image/svg+xml" : @"application/xhtml+xml";
}

- (NSArray *)resources
{
    NSMutableArray * resources = [NSMutableArray array];
    for (MacSVGDocument * document in [self openDocuments])
    {
        NSSize size = [MCPSnapshotRenderer canvasSizeForRootElement:document.svgXmlDocument.rootElement];
        [resources addObject:@{
                @"uri": [kResourcePrefix stringByAppendingString:[self handleForDocument:document]],
                @"name": document.displayName ?: @"",
                @"description": [NSString stringWithFormat:@"Source of an open document, %g x %g. Long values and "
                        @"embedded data are omitted.", size.width, size.height],
                @"mimeType": [self mimeTypeOfDocument:document]}];
    }
    return resources;
}

- (NSDictionary *)resourceContentsForURI:(NSString *)uri
{
    for (MacSVGDocument * document in [self openDocuments])
    {
        if ([uri isEqualToString:[kResourcePrefix stringByAppendingString:[self handleForDocument:document]]])
        {
            NSString * source = [self sourceOfElement:document.svgXmlDocument.rootElement fullValues:NO];
            return @{@"uri": uri, @"mimeType": [self mimeTypeOfDocument:document],
                    @"text": [self limitedSource:source
                            note:@"\n<!-- cut off: %lu characters in all. Use get_outline and get_elements. -->"]};
        }
    }
    return nil;
}

// cuts source that is too long for a client, and says so
- (NSString *)limitedSource:(NSString *)source note:(NSString *)noteFormat
{
    if (source.length <= kMaxSourceCharacters)
    {
        return source;
    }
    NSRange last = [source rangeOfComposedCharacterSequenceAtIndex:kMaxSourceCharacters];
    return [[source substringToIndex:last.location] stringByAppendingString:
            [noteFormat stringByReplacingOccurrencesOfString:@"%lu"
                    withString:[NSString stringWithFormat:@"%lu", (unsigned long)source.length]]];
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
            options:NSXMLNodePreserveCDATA | NSXMLNodePreserveWhitespace error:NULL];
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

#pragma mark - the app

// nil, or why a tool that changes things may not run
// the stored export length and the estimate, for list_documents
- (NSDictionary *)exportDurationInfoOfDocument:(MacSVGDocument *)document
{
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    double stored = [AnimationLoopEstimator storedExportSecondsForRootElement:root];
    AnimationLoopEstimate * estimate = [AnimationLoopEstimator estimateForRootElement:root];
    NSMutableDictionary * info = [NSMutableDictionary dictionary];
    info[@"stored_seconds"] = (stored > 0) ? @(stored) : [NSNull null];
    if (estimate.seconds > 0)
    {
        info[@"estimated_seconds"] = @(estimate.seconds);
        info[@"estimate_is_seamless_loop"] = @(estimate.seamless);
        info[@"estimate_note"] = estimate.explanation;
    }
    return info;
}

- (void)setExportDurationOfDocument:(MacSVGDocument *)document arguments:(NSDictionary *)arguments
        completion:(void (^)(NSArray * content, BOOL isError))completion
{
    NSString * refusal = [self editingRefusal];
    if (refusal != nil)
    {
        completion([self textContent:refusal], YES);
        return;
    }
    NSString * busy = [MCPDocumentEditor busyReasonForDocument:document];
    if (busy != nil)
    {
        completion([self textContent:busy], YES);
        return;
    }
    NSNumber * secondsNumber = [arguments[@"seconds"] isKindOfClass:[NSNumber class]] ? arguments[@"seconds"] : nil;
    if (secondsNumber == nil || secondsNumber.doubleValue < 0 || secondsNumber.doubleValue > 3600)
    {
        completion([self textContent:@"seconds must be a number from 0 to 3600."], YES);
        return;
    }
    double seconds = secondsNumber.doubleValue;
    [MCPDocumentEditor changeDocument:document actionName:@"Set Export Length" block:^{
        [AnimationLoopEstimator setStoredExportSeconds:seconds onRootElement:document.svgXmlDocument.rootElement];
    }];
    completion([self textContent:(seconds > 0) ?
            [NSString stringWithFormat:@"Export length set to %@ seconds.", [AnimationLoopEstimator stringForSeconds:seconds]] :
            @"Export length removed. Exports will use an estimate."], NO);
}

- (NSString *)editingRefusal
{
    if (![[NSUserDefaults standardUserDefaults] boolForKey:@"MCPServerAllowEditing"])
    {
        return @"Changing documents is turned off. The user can turn on \"Allow AI apps to change documents\" in "
                @"macSVG's settings.";
    }
    return nil;
}

- (DOMElement *)svgDOMElementOfDocument:(MacSVGDocument *)document
{
    WebView * webView = (WebView *)document.macSVGDocumentWindowController.svgWebKitController.svgWebView;
    DOMNodeList * elements = [webView.mainFrame.DOMDocument
            getElementsByTagNameNS:@"http://www.w3.org/2000/svg" localName:@"svg"];
    return elements.length ? (DOMElement *)[elements item:0] : nil;
}

- (WebKitInterface *)webKitInterface
{
    return [(MacSVGAppDelegate *)NSApp.delegate webKitInterface];
}

- (NSString *)animationStateOfDocument:(MacSVGDocument *)document
{
    if (document.macSVGDocumentWindowController.enableAnimationCheckbox.state != NSControlStateValueOn)
    {
        return @"off";
    }
    DOMElement * svgElement = [self svgDOMElementOfDocument:document];
    return (svgElement != nil && [[self webKitInterface] animationsPausedForSvgElement:svgElement])
            ? @"paused" : @"playing";
}

// The window's web view loads in the background; runs the block when it has, or after five seconds
- (void)afterLoadingDocument:(MacSVGDocument *)document triesLeft:(NSUInteger)triesLeft then:(void (^)(void))block
{
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SVGWebKitController * controller = document.macSVGDocumentWindowController.svgWebKitController;
        if (triesLeft > 0 && (controller.mainFrameIsLoading || [self svgDOMElementOfDocument:document] == nil))
        {
            [self afterLoadingDocument:document triesLeft:triesLeft - 1 then:block];
        }
        else
        {
            block();
        }
    });
}

- (void)setPlayButtonShowsPause:(BOOL)showsPause document:(MacSVGDocument *)document
{
    document.macSVGDocumentWindowController.pausePlayAnimationButton.image =
            [MacSVGDocumentWindowController playPauseButtonImageShowingPause:showsPause];
}

- (void)setAnimationState:(NSString *)state document:(MacSVGDocument *)document
        completion:(void (^)(NSArray * content, BOOL isError))completion
{
    if (![@[@"playing", @"paused", @"off"] containsObject:state])
    {
        completion([self textContent:@"Give state as playing, paused or off."], YES);
        return;
    }

    NSString * busy = [MCPDocumentEditor busyReasonForDocument:document];
    if (busy != nil)
    {
        completion([self textContent:busy], YES);
        return;
    }

    MacSVGDocumentWindowController * windowController = document.macSVGDocumentWindowController;
    BOOL wanted = ![state isEqualToString:@"off"];
    BOOL checked = (windowController.enableAnimationCheckbox.state == NSControlStateValueOn);

    void (^finish)(void) = ^{
        DOMElement * svgElement = [self svgDOMElementOfDocument:document];
        if (wanted && svgElement != nil)
        {
            BOOL pause = [state isEqualToString:@"paused"];
            if (pause)
            {
                [[self webKitInterface] pauseAnimationsForSvgElement:svgElement];
            }
            else
            {
                [[self webKitInterface] unpauseAnimationsForSvgElement:svgElement];
            }
            [self setPlayButtonShowsPause:!pause document:document];
        }
        completion([self textContent:[@"Animation is " stringByAppendingString:
                [self animationStateOfDocument:document]]], NO);
    };

    if (wanted == checked)
    {
        finish();
        return;
    }

    windowController.enableAnimationCheckbox.state = wanted ? NSControlStateValueOn : NSControlStateValueOff;
    [windowController enableAnimationCheckboxAction:nil];
    [self afterLoadingDocument:document triesLeft:25 then:finish];
}

// a canvas size argument, 0 if absent, or -1 if it is not usable
- (NSInteger)canvasArgument:(id)value
{
    if (value == nil)
    {
        return 0;
    }
    if (![value isKindOfClass:[NSNumber class]] || [value doubleValue] < 1 || [value doubleValue] > 10000)
    {
        return -1;
    }
    return [value integerValue];
}

- (void)newDocumentWithArguments:(NSDictionary *)arguments
        completion:(void (^)(NSArray * content, BOOL isError))completion
{
    NSString * refusal = [self editingRefusal];
    if (refusal == nil && NSApp.modalWindow != nil)
    {
        refusal = @"A dialog is open in macSVG. Ask the user to close it, then try again.";
    }
    NSInteger width = [self canvasArgument:arguments[@"width"]];
    NSInteger height = [self canvasArgument:arguments[@"height"]];
    if (refusal == nil && (width < 0 || height < 0))
    {
        refusal = @"Give width and height as numbers from 1 to 10000.";
    }
    if (refusal != nil)
    {
        completion([self textContent:refusal], YES);
        return;
    }

    // a new document takes its size from the New dialog's fields
    MacSVGAppDelegate * appDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    NSTextField * widthField = appDelegate.widthTextField;
    NSTextField * heightField = appDelegate.heightTextField;
    NSString * oldWidth = widthField.stringValue;
    NSString * oldHeight = heightField.stringValue;
    if (width > 0)
    {
        widthField.integerValue = width;
    }
    if (height > 0)
    {
        heightField.integerValue = height;
    }

    // the animation library, by its short name, as the New dialog's Animation library menu offers
    NSString * libraryName = nil;
    NSString * libraryArgument = [arguments[@"animation_library"] isKindOfClass:[NSString class]] ? arguments[@"animation_library"] : nil;
    if (libraryArgument.length > 0 && [libraryArgument caseInsensitiveCompare:@"none"] != NSOrderedSame)
    {
        for (NSDictionary * library in [appDelegate starterLibraries])
        {
            if ([library[@"name"] rangeOfString:libraryArgument options:NSCaseInsensitiveSearch | NSAnchoredSearch].location != NSNotFound)
            {
                libraryName = library[@"name"];
                break;
            }
        }
        if (libraryName == nil)
        {
            widthField.stringValue = oldWidth;
            heightField.stringValue = oldHeight;
            completion([self textContent:@"animation_library must be none, SVG.js, GSAP, D3, Anime.js or Snap.svg."], YES);
            return;
        }
    }

    appDelegate.svgDocumentPrototypeName = @"Untitled";
    appDelegate.svgDocumentPrototypeExtension = @"svg";
    appDelegate.starterLibraryName = libraryName;
    NSError * error = nil;
    id opened = [[NSDocumentController sharedDocumentController] openUntitledDocumentAndDisplay:YES error:&error];
    appDelegate.starterLibraryName = nil;

    widthField.stringValue = oldWidth;
    heightField.stringValue = oldHeight;

    if (![opened isKindOfClass:[MacSVGDocument class]])
    {
        completion([self textContent:error.localizedDescription ?: @"A new document could not be opened."], YES);
        return;
    }

    MacSVGDocument * document = opened;
    [self afterLoadingDocument:document triesLeft:25 then:^{
        NSMutableArray * lines = [NSMutableArray array];
        [self addOutlineOfElement:document.svgXmlDocument.rootElement depth:0 maxDepth:3 lines:lines];
        completion([self textContent:[NSString stringWithFormat:@"Opened %@ (%@).\n%@",
                [self handleForDocument:document], document.displayName,
                [lines componentsJoinedByString:@"\n"]]], NO);
    }];
}

- (void)saveDocument:(MacSVGDocument *)document completion:(void (^)(NSArray * content, BOOL isError))completion
{
    NSString * refusal = [self editingRefusal] ?: [MCPDocumentEditor busyReasonForDocument:document];
    if (refusal == nil && [document.storageKind isEqualToString:@"network"])
    {
        refusal = @"This document was opened over a network connection. Ask the user to save it.";
    }
    if (refusal != nil)
    {
        completion([self textContent:refusal], YES);
        return;
    }

    NSWindow * window = document.macSVGDocumentWindowController.window;

    if (document.fileURL == nil)
    {
        // the Save panel is the user's chance to choose a place, or to cancel
        [NSApp requestUserAttention:NSInformationalRequest];
        dispatch_async(dispatch_get_main_queue(), ^{
            [document saveDocumentWithDelegate:nil didSaveSelector:NULL contextInfo:NULL];
        });
        completion([self textContent:@"The Save panel is open in macSVG. The user chooses where to save, or cancels."], NO);
        return;
    }

    if (!document.documentEdited)
    {
        completion([self textContent:@"There are no unsaved changes."], NO);
        return;
    }

    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = [NSString stringWithFormat:@"Save changes to “%@”?", document.displayName];
    alert.informativeText = @"An AI app is asking to save this document. Saving replaces the file.";
    [alert addButtonWithTitle:@"Save"];
    [alert addButtonWithTitle:@"Don’t Save Now"];
    [NSApp requestUserAttention:NSInformationalRequest];
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response) {
        if (response == NSAlertFirstButtonReturn)
        {
            [alert.window orderOut:nil];
            [document saveDocumentWithDelegate:nil didSaveSelector:NULL contextInfo:NULL];
        }
    }];
    completion([self textContent:@"macSVG is asking the user whether to save the file."], NO);
}

#pragma mark - editing

- (void)editDocument:(MacSVGDocument *)document element:(NSXMLElement *)element tool:(NSString *)name
        arguments:(NSDictionary *)arguments completion:(void (^)(NSArray * content, BOOL isError))completion
{
    NSString * refusal = [self editingRefusal];
    if (refusal != nil)
    {
        completion([self textContent:refusal], YES);
        return;
    }

    NSString * busy = [MCPDocumentEditor busyReasonForDocument:document];
    if (busy != nil)
    {
        completion([self textContent:busy], YES);
        return;
    }

    NSXMLElement * root = document.svgXmlDocument.rootElement;
    NSString * svg = [arguments[@"svg"] isKindOfClass:[NSString class]] ? arguments[@"svg"] : nil;
    NSMutableArray * added = [NSMutableArray array];
    NSMutableArray * notes = [NSMutableArray array];
    NSString * problem = nil;
    NSString * summary = nil;

    if ([name isEqualToString:@"add_elements"])
    {
        NSXMLElement * parent = root;
        if ([arguments[@"parent"] isKindOfClass:[NSString class]])
        {
            parent = [self elementForHandle:arguments[@"parent"] under:root];
        }
        NSNumber * position = [arguments[@"position"] isKindOfClass:[NSNumber class]] ? arguments[@"position"] : nil;
        if (parent == nil)
        {
            problem = [self unknownElementMessage:arguments[@"parent"]];
        }
        else if (svg == nil)
        {
            problem = @"Give the SVG to insert.";
        }
        else
        {
            problem = [MCPDocumentEditor addSVG:svg toParent:parent atPosition:position document:document
                    added:added notes:notes];
        }
        summary = @"Added:";
    }
    else if ([name isEqualToString:@"set_attributes"])
    {
        NSDictionary * attributes = [arguments[@"attributes"] isKindOfClass:[NSDictionary class]] ? arguments[@"attributes"] : @{};
        NSString * text = [arguments[@"text"] isKindOfClass:[NSString class]] ? arguments[@"text"] : nil;
        problem = element ? [MCPDocumentEditor setAttributes:attributes text:text onElement:element document:document]
                : @"Give the element to change.";
        if (problem == nil)
        {
            [added addObject:element];
        }
        summary = @"Changed:";
    }
    else if ([name isEqualToString:@"replace_element"])
    {
        problem = (element && svg) ? [MCPDocumentEditor replaceElement:element withSVG:svg document:document
                added:added notes:notes] : @"Give the element and the replacement SVG.";
        summary = @"Replaced with:";
    }
    else
    {
        NSArray * handles = [arguments[@"elements"] isKindOfClass:[NSArray class]] ? arguments[@"elements"] : @[];
        NSMutableArray * elements = [NSMutableArray array];
        for (id handle in handles)
        {
            NSXMLElement * found = [handle isKindOfClass:[NSString class]] ? [self elementForHandle:handle under:root] : nil;
            if (found == nil)
            {
                problem = [self unknownElementMessage:handle];
                break;
            }
            [elements addObject:found];
        }
        if (problem == nil)
        {
            problem = [MCPDocumentEditor deleteElements:elements document:document];
        }
        summary = [NSString stringWithFormat:@"Deleted %lu element(s).", (unsigned long)elements.count];
    }

    if (problem != nil)
    {
        completion([self textContent:[@"Nothing was changed. " stringByAppendingString:problem]], YES);
        return;
    }

    NSMutableArray * lines = [NSMutableArray arrayWithObject:summary];
    for (NSXMLElement * changed in added)
    {
        [lines addObject:[self lineForElement:changed]];
    }
    [lines addObjectsFromArray:notes];
    completion([self textContent:[lines componentsJoinedByString:@"\n"]], NO);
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
                    @"unsaved_changes": document.documentEdited ? @YES : @NO,
                    @"has_file": document.fileURL ? @YES : @NO,
                    @"animation": [self animationStateOfDocument:document],
                    @"export_duration": [self exportDurationInfoOfDocument:document]}];
        }
        NSData * data = [NSJSONSerialization dataWithJSONObject:@{@"documents": list}
                options:NSJSONWritingPrettyPrinted error:NULL];
        completion([self textContent:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]], NO);
        return;
    }

    if ([name isEqualToString:@"new_document"])
    {
        [self newDocumentWithArguments:arguments completion:completion];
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

    if ([name isEqualToString:@"set_animation_state"])
    {
        [self setAnimationState:arguments[@"state"] document:target completion:completion];
        return;
    }

    if ([name isEqualToString:@"set_export_duration"])
    {
        [self setExportDurationOfDocument:target arguments:arguments completion:completion];
        return;
    }

    if ([name isEqualToString:@"save_document"])
    {
        [self saveDocument:target completion:completion];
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
        completion([self textContent:[self limitedSource:source
                note:@"\n(cut off: %lu characters in all. Ask for fewer elements.)"]], NO);
        return;
    }

    if ([@[@"add_elements", @"set_attributes", @"replace_element", @"delete_elements"] containsObject:name])
    {
        [self editDocument:target element:element tool:name arguments:arguments completion:completion];
        return;
    }

    // render_preview
    NSArray * times = nil;
    if (arguments[@"times"] != nil || arguments[@"time"] != nil)
    {
        id given = arguments[@"times"] ?: @[arguments[@"time"]];
        BOOL valid = [given isKindOfClass:[NSArray class]] && [given count] >= 1 && [given count] <= kMaxPreviewTimes;
        for (id time in valid ? given : @[])
        {
            valid = valid && [time isKindOfClass:[NSNumber class]] && [time doubleValue] >= 0 && [time doubleValue] <= 1e6;
        }
        if (!valid)
        {
            completion([self textContent:@"Give time as a number of seconds, zero or more, or times as a list "
                    @"of one to six of them."], YES);
            return;
        }
        times = given;
    }

    NSNumber * maxNumber = arguments[@"max_dimension"];
    NSInteger maxDimension = [maxNumber isKindOfClass:[NSNumber class]] ? maxNumber.integerValue
            : (times.count > 1 ? 512 : 1024);
    maxDimension = MAX(64, MIN(2048, maxDimension));

    NSString * svgString = element ? [self svgString:target showingOnly:element]
            : [target filteredSvgXmlDocumentStringWithOptions:NSXMLNodePreserveCDATA];

    [self.renderer renderSVGString:svgString maxDimension:maxDimension times:times
            completion:^(NSArray * images, NSSize pixelSize, NSString * errorMessage) {
        if (images == nil)
        {
            completion([self textContent:errorMessage ?: @"The preview could not be rendered."], YES);
            return;
        }
        // optional "Claude's view" panel: a copy of what the AI app is about to see
        [[MCPPreviewPanel sharedPanel] showPNGImages:images times:times documentName:target.displayName
                pixelSize:pixelSize];

        NSMutableArray * content = [NSMutableArray array];
        for (NSUInteger i = 0; i < images.count; i++)
        {
            if (times != nil)
            {
                [content addObject:@{@"type": @"text",
                        @"text": [NSString stringWithFormat:@"At %g s:", [times[i] doubleValue]]}];
            }
            [content addObject:@{@"type": @"image", @"mimeType": @"image/png",
                    @"data": [images[i] base64EncodedStringWithOptions:0]}];
        }
        [content addObject:@{@"type": @"text", @"text": [NSString stringWithFormat:@"%.0f x %.0f pixels",
                pixelSize.width, pixelSize.height]}];
        completion(content, NO);
    }];
}

@end
