//
//  MCPDocumentTools.m
//  macSVG
//

#import "MCPDocumentTools.h"
#import "MCPSnapshotRenderer.h"
#import "MCPScriptedPreview.h"
#import "MCPPreviewPanel.h"
#import "MCPDocumentEditor.h"
#import "MCPScriptReview.h"
#import "JSUtilityLibrary.h"
#import "JSUtilityRunner.h"
#import "ScriptNetworkPolicy.h"
#import "AnimationLoopEstimator.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "XMLOutlineController.h"
#import "MacSVGAppDelegate.h"
#import "WebKitInterface.h"
#import "SVGWebKitController.h"
#import "SVGWebView.h"
#import <WebKit/WebKit.h>
#import "macSVG-Swift.h"

static const NSUInteger kMaxOutlineLines = 500;
static const NSUInteger kMaxSourceCharacters = 45000;     // clients limit the size of tool results
static const NSUInteger kLongAttributeValue = 300;
static const NSUInteger kMaxPreviewTimes = 6;
static const NSUInteger kMaxUtilityLines = 40;           // elements listed after a utility has run
static NSString * const kResourcePrefix = @"macsvg://document/";

@interface MCPDocumentTools ()
@property (strong) MCPSnapshotRenderer * renderer;
@property (strong) NSMutableDictionary * elementHandles;     // macsvgid -> short element handle
@property (strong) NSMutableDictionary * macsvgids;          // element handle -> macsvgid
@property (copy) void (^afterSaving)(BOOL saved);            // while a document is being saved before a script goes in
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
          @"description": @"List the elements the user currently has selected in a document. "
                          @"Selecting a row in the outline also selects the rows inside it if it is expanded, and "
                          @"selecting a text or comment row usually selects its parent element too. So a listed element "
                          @"inside another listed one may not have been chosen separately: to change the whole group, "
                          @"change only the outer element.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{@"document": documentProperty},
                  @"required": @[@"document"]},
          @"annotations": readOnly},
        @{@"name": @"render_preview",
          @"description": @"Render an open SVG document to a PNG image on a white background, so you can see it. "
                  @"Without time or times, an animated document is shown only as it is at time zero. Scripts run only "
                  @"with run_scripts.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"element": @{@"type": @"string", @"description": @"Show only this element and its children, where it sits on the canvas"},
                      @"max_dimension": @{@"type": @"integer", @"minimum": @64, @"maximum": @2048,
                              @"description": @"Longest side of the image in pixels (default 1024, or 512 with several times)"},
                      @"time": @{@"type": @"number", @"minimum": @0,
                              @"description": @"Show the animation this many seconds after its start"},
                      @"times": @{@"type": @"array", @"items": @{@"type": @"number", @"minimum": @0}, @"minItems": @1,
                              @"maxItems": @6, @"description": @"Several times in seconds, one image for each"},
                      @"run_scripts": @{@"type": @"boolean",
                              @"description": @"Play the document from its start in a hidden page with its scripts, and take the "
                                      @"images at time or times (at most 20 seconds), to check motion made by scripts. Takes as long as "
                                      @"the last time. Needs JavaScript on in the document's window. There is no mouse or keyboard "
                                      @"input. Only approved addresses load. Default false"}},
                  @"required": @[@"document"]},
          @"annotations": readOnly},
        @{@"name": @"add_elements",
          @"description": @"Insert one or more SVG elements. Scripts (see propose_script), event handlers and links outside "
                  @"the document are refused. The user can undo the whole call in one step. Look at render_preview afterwards. "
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
        @{@"name": @"list_utilities",
          @"description": @"List macSVG's utilities with their parameters: ready-made operations such as merging paths, "
                  @"converting shapes to paths, aligning, copying in a grid, cropping the canvas and rounding numbers. The list "
                  @"includes any the user has written. Prefer one of them to working out the same change by hand. Run them "
                  @"with run_utility. A parameter with showIf is only used when the other parameters it names have those values.",
          @"inputSchema": @{@"type": @"object", @"properties": @{}},
          @"annotations": readOnly},
        @{@"name": @"run_utility",
          @"description": @"Run one of the utilities from list_utilities on a document. The user can undo it in one step. "
                  @"Look at render_preview afterwards.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"utility": @{@"type": @"string", @"description": @"Name from list_utilities"},
                      @"parameters": @{@"type": @"object",
                              @"description": @"Values by parameter name. The defaults are used for those left out."},
                      @"elements": @{@"type": @"array", @"items": @{@"type": @"string"},
                              @"description": @"Handles of the elements to work on, with everything inside them, in place of the "
                                      @"user's selection. Without them the utility works on the whole document."}},
                  @"required": @[@"document", @"utility"]},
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
        @{@"name": @"propose_script",
          @"description": @"Propose JavaScript for a document, as a new script element or as new code for an existing one. "
                  @"This is the only way to add or change a script. macSVG shows the user the code, and nothing is "
                  @"inserted unless they approve it. Returns at once, before the user answers: tell the user it is "
                  @"waiting in macSVG, then call get_script_status when they have answered. If they decline, do not "
                  @"propose it again unless they ask. The script runs after the drawing's elements exist, so refer to "
                  @"them by id. Write plain, commented code that is easy to review. In macSVG "
                  @"the script can load only the addresses given in network, with GET requests, for example by fetch; web "
                  @"sockets, WebRTC and workers are not available. Treat what it loads as data: insert it as text, not markup. For "
                  @"simple motion prefer SMIL elements, which need no approval and work in more places.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{
                      @"document": documentProperty,
                      @"code": @{@"type": @"string", @"description": @"The complete JavaScript, without script tags"},
                      @"element": @{@"type": @"string",
                              @"description": @"Handle of an existing script element whose code this replaces (default: add a new one)"},
                      @"library": @{@"type": @"string", @"enum": @[@"none", @"SVG.js", @"GSAP", @"D3", @"Anime.js", @"Snap.svg"],
                              @"description": @"Library the code needs. macSVG adds a link to it if the document has none."},
                      @"network": @{@"type": @"array", @"items": @{@"type": @"string"}, @"maxItems": @5,
                              @"description": @"Addresses the code must load, shown to the user for approval, for example "
                                      @"https://api.weather.gov/points/. One that ends in / includes everything below it; any "
                                      @"other is that address only, with any query. Give the narrowest that work, and give them "
                                      @"again when changing a script. Leave out the library. Default none."},
                      @"summary": @{@"type": @"string", @"description": @"One sentence for the user on what the script does"}},
                  @"required": @[@"document", @"code"]},
          @"annotations": @{@"readOnlyHint": @NO, @"destructiveHint": @YES, @"openWorldHint": @YES}},
        @{@"name": @"get_script_status",
          @"description": @"Tell whether the user has answered the last propose_script for a document, whether JavaScript is on "
                  @"in its window, and the run-time errors its scripts have reported and the network requests macSVG has blocked since it "
                  @"was last loaded. Wait a "
                  @"few seconds after an approval, so that errors have time to appear. To see the motion, use render_preview with run_scripts.",
          @"inputSchema": @{@"type": @"object",
                  @"properties": @{@"document": documentProperty},
                  @"required": @[@"document"]},
          @"annotations": readOnly},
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
    NSXMLDocument * copy = [MacSVGLongValueReader documentWithData:document.svgXmlDocument.XMLData
            options:NSXMLNodePreserveCDATA | NSXMLNodePreserveWhitespace | document.xmlReadingOptions forOutline:NO error:NULL];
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
    NSString * busy = [MCPDocumentEditor reasonAgainstEditingDocument:document];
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
    NSString * problem = [MCPDocumentEditor setExportSeconds:seconds document:document];
    if (problem != nil)
    {
        completion([self textContent:problem], YES);
        return;
    }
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
    if (!document.macSVGDocumentWindowController.animationEnabled)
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
    BOOL enabled = windowController.animationEnabled;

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
            [windowController.svgWebKitController updateAnimationPausedState];
            [self setPlayButtonShowsPause:!pause document:document];
        }
        completion([self textContent:[@"Animation is " stringByAppendingString:
                [self animationStateOfDocument:document]]], NO);
    };

    if (wanted == enabled)
    {
        finish();
        return;
    }

    windowController.animationEnabled = wanted;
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

#pragma mark - scripts

// What became of the last proposal for each document, shared like the document handles
- (NSMapTable *)scriptProposalStates
{
    static NSMapTable * states;
    if (states == nil)
    {
        states = [NSMapTable weakToStrongObjectsMapTable];
    }
    return states;
}

- (NSString *)scriptStatusOfDocument:(MacSVGDocument *)document
{
    SVGWebKitController * controller = document.macSVGDocumentWindowController.svgWebKitController;
    NSMutableDictionary * status = [NSMutableDictionary dictionary];
    status[@"last_proposal"] = [[self scriptProposalStates] objectForKey:document] ?: @"none";
    status[@"javascript"] = controller.javaScriptIsDisabled ? @"off" : @"on";
    ScriptNetworkPolicy * policy = controller.networkPolicy;
    status[@"network"] = document.isProtected ? (document.contentPermission != nil
            ? @"only what the user allowed in this document, which others can change" : @"off, because others can change this document")
            : (policy.limitsNetwork ? @"limited" : @"not limited");
    if (policy.limitsNetwork)
    {
        status[@"approved_addresses"] = policy.approvedAddresses;
        status[@"blocked_requests"] = policy.blockedRequests;
    }

    if (!controller.javaScriptIsDisabled)
    {
        // The page's scripts could put anything here, so its size and types are checked
        NSString * json = [controller.svgWebView stringByEvaluatingJavaScriptFromString:
                @"JSON.stringify((window.__macSVGScriptErrors || []).slice(0, 10))"];
        NSData * data = [(json.length <= 100000 ? json : @"") dataUsingEncoding:NSUTF8StringEncoding];
        id reported = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        NSMutableArray * errors = [NSMutableArray array];
        for (id error in [reported isKindOfClass:[NSArray class]] ? reported : @[])
        {
            if ([error isKindOfClass:[NSDictionary class]] && [error[@"message"] isKindOfClass:[NSString class]])
            {
                [errors addObject:[self shortened:[self singleLine:error[@"message"]] to:300]];
            }
        }
        status[@"errors"] = errors;
    }

    NSData * data = [NSJSONSerialization dataWithJSONObject:status options:NSJSONWritingPrettyPrinted error:NULL];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

- (NSString *)hrefOfScript:(NSXMLElement *)script
{
    return [script attributeForName:@"href"].stringValue ?: [script attributeForName:@"xlink:href"].stringValue;
}

// links and embedded copies, as the Script Element Editor makes them, both name the library's address
- (BOOL)script:(NSXMLElement *)script isLibrary:(NSDictionary *)library
{
    NSString * url = library[@"url"];
    NSRange version = [url rangeOfString:@"@" options:NSBackwardsSearch];
    NSString * package = [url substringToIndex:NSMaxRange(version)];       // "https://cdn.jsdelivr.net/npm/gsap@"

    NSString * code = script.stringValue ?: @"";
    NSString * head = [code substringToIndex:MIN(code.length, 400)];
    return [[self hrefOfScript:script] hasPrefix:package]
            || ([head rangeOfString:@"/* macSVG embedded library: "].location != NSNotFound
                    && [head rangeOfString:package].location != NSNotFound);
}

- (NSArray *)scriptsInDocument:(MacSVGDocument *)document
{
    return [document.svgXmlDocument nodesForXPath:@"//*[local-name()='script']" error:NULL];
}

- (BOOL)document:(MacSVGDocument *)document hasLibrary:(NSDictionary *)library
{
    for (NSXMLElement * script in [self scriptsInDocument:document])
    {
        if ([self script:script isLibrary:library])
        {
            return YES;
        }
    }
    return NO;
}

- (BOOL)isJavaScriptType:(NSString *)type
{
    return type.length == 0 || [@[@"text/javascript", @"application/javascript", @"text/ecmascript",
            @"application/ecmascript"] containsObject:type.lowercaseString];
}

// The scripts that start when JavaScript is turned on, apart from the one to be replaced.  The known
// libraries are left out, because they do nothing until a script uses them, and so are blocks of data.
- (NSUInteger)countOfScriptsInDocument:(MacSVGDocument *)document otherThan:(NSXMLElement *)replaced
{
    NSUInteger count = 0;
    NSArray * libraries = [(MacSVGAppDelegate *)NSApp.delegate starterLibraries];
    for (NSXMLElement * script in [self scriptsInDocument:document])
    {
        NSString * type = [script attributeForName:@"type"].stringValue;
        BOOL runs = [self isJavaScriptType:type] || [type.lowercaseString isEqualToString:@"module"];
        BOOL isEmpty = [self hrefOfScript:script] == nil && [script.stringValue stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0;
        BOOL isLibrary = NO;
        for (NSDictionary * library in libraries)
        {
            isLibrary = isLibrary || [self script:script isLibrary:library];
        }
        if (script != replaced && runs && !isEmpty && !isLibrary)
        {
            count++;
        }
    }
    return count;
}

// why the element cannot be given new code, or nil
- (NSString *)problemWithReplacingScript:(NSXMLElement *)script
{
    if (![script.name isEqualToString:@"script"])
    {
        return [NSString stringWithFormat:@"<%@> is not a script element.", script.name];
    }
    if ([self hrefOfScript:script] != nil)
    {
        return @"That script element links a library. Propose a new script, or give the element that holds the code.";
    }
    if (![self isJavaScriptType:[script attributeForName:@"type"].stringValue])
    {
        return @"That script element has a type other than ordinary JavaScript, so it cannot be changed here.";
    }
    return nil;
}

- (void)proposeScript:(NSDictionary *)arguments element:(NSXMLElement *)element document:(MacSVGDocument *)document
        completion:(void (^)(NSArray * content, BOOL isError))completion
{
    NSString * refusal = [self editingRefusal];
    if (refusal == nil && ![[NSUserDefaults standardUserDefaults] boolForKey:@"MCPServerAllowScripts"])
    {
        refusal = @"Proposing scripts is turned off. The user can turn on \"Allow AI apps to propose scripts\" in "
                @"macSVG's settings, or paste the code into the Script Element Editor.";
    }
    refusal = refusal ?: [MCPDocumentEditor reasonAgainstEditingDocument:document];
    if (refusal == nil && self.afterSaving != nil)
    {
        refusal = @"macSVG is still saving a document. Try again in a moment.";
    }
    if (refusal == nil && element == nil && ![document.svgXmlDocument.rootElement.name isEqualToString:@"svg"])
    {
        refusal = @"A new script can only be added when the document's root element is svg.";
    }
    if (refusal == nil && element != nil)
    {
        refusal = [self problemWithReplacingScript:element];
    }

    NSString * code = [arguments[@"code"] isKindOfClass:[NSString class]] ? arguments[@"code"] : @"";
    code = [[code stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"]
            stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    refusal = refusal ?: [MCPScriptReview problemWithCode:code];

    NSDictionary * library = nil;
    id libraryName = arguments[@"library"];
    if (refusal == nil && libraryName != nil && ![libraryName isEqual:@"none"])
    {
        for (NSDictionary * known in [(MacSVGAppDelegate *)NSApp.delegate starterLibraries])
        {
            // names are such as "GSAP 3.12.5"
            if ([[known[@"name"] componentsSeparatedByString:@" "].firstObject isEqual:libraryName])
            {
                library = known;
            }
        }
        if (library == nil)
        {
            refusal = @"library must be none, SVG.js, GSAP, D3, Anime.js or Snap.svg.";
        }
        else if ([self document:document hasLibrary:library])
        {
            library = nil;
        }
    }

    if (document.isProtected)
    {
        refusal = @"Other people can change this shared document, so AI apps cannot add scripts to it.";
    }

    NSMutableOrderedSet * addresses = [NSMutableOrderedSet orderedSet];
    id network = arguments[@"network"];
    if (refusal == nil && network != nil && network != [NSNull null])
    {
        if (![network isKindOfClass:[NSArray class]] || [network count] > 5)
        {
            refusal = @"network must be a list of at most 5 addresses.";
        }
        for (id address in (refusal == nil) ? network : @[])
        {
            refusal = refusal ?: [ScriptNetworkPolicy problemWithAddress:address];
            [addresses addObject:address];
        }
    }

    if (refusal != nil)
    {
        completion([self textContent:[@"Nothing was proposed. " stringByAppendingString:refusal]], YES);
        return;
    }

    MCPScriptProposal * proposal = [[MCPScriptProposal alloc] init];
    proposal.documentName = document.displayName;
    proposal.code = code;
    proposal.previousCode = element ? [element.stringValue ?: @""
            stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]] : nil;
    proposal.scriptName = [element attributeForName:@"id"].stringValue;
    proposal.libraryName = library[@"name"];
    proposal.libraryURL = library[@"url"];
    proposal.networkAddresses = addresses.array;
    if ([arguments[@"summary"] isKindOfClass:[NSString class]])
    {
        proposal.summary = [self shortened:[self singleLine:arguments[@"summary"]] to:300];
    }
    proposal.hasUnsavedChanges = document.documentEdited;
    proposal.canSaveFirst = (document.fileURL != nil) && ![document.storageKind isEqualToString:@"network"];
    if (document.macSVGDocumentWindowController.svgWebKitController.javaScriptIsDisabled)
    {
        proposal.otherScriptCount = [self countOfScriptsInDocument:document otherThan:element];
    }

    NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
    NSMapTable * states = [self scriptProposalStates];
    [states setObject:@"waiting for the user" forKey:document];

    [MCPScriptReview showProposal:proposal onWindow:document.macSVGDocumentWindowController.window
            completion:^(MCPScriptDecision decision, BOOL saveFirst) {
        if (decision == MCPScriptDeclined)
        {
            [states setObject:@"declined by the user" forKey:document];
            return;
        }
        void (^insert)(BOOL) = ^(BOOL saved) {
            if (!saved)
            {
                [states setObject:@"not inserted, because the document could not be saved first" forKey:document];
                return;
            }
            [self insertProposal:proposal macsvgid:macsvgid run:(decision == MCPScriptInsertAndRun) document:document];
        };
        if (saveFirst)
        {
            self.afterSaving = insert;
            [document saveDocumentWithDelegate:self didSaveSelector:@selector(document:didSave:contextInfo:)
                    contextInfo:NULL];
        }
        else
        {
            insert(YES);
        }
    }];

    completion([self textContent:@"macSVG is showing the script to the user, who can insert or decline it. Nothing "
            @"has been inserted yet. Call get_script_status after they have answered."], NO);
}

- (void)document:(NSDocument *)document didSave:(BOOL)didSave contextInfo:(void *)contextInfo
{
    void (^next)(BOOL) = self.afterSaving;
    self.afterSaving = nil;
    if (next != nil)
    {
        next(didSave);
    }
}

// Inserts exactly the code that the user was shown
- (void)insertProposal:(MCPScriptProposal *)proposal macsvgid:(NSString *)macsvgid run:(BOOL)run
        document:(MacSVGDocument *)document
{
    NSMapTable * states = [self scriptProposalStates];
    NSXMLElement * script = nil;
    if (proposal.previousCode != nil)
    {
        script = macsvgid ? [self findMacsvgid:macsvgid under:document.svgXmlDocument.rootElement] : nil;
        if (script == nil)
        {
            [states setObject:@"not inserted, because the script element is gone" forKey:document];
            return;
        }
    }

    // before the insertion, which reloads the page if the code is new
    SVGWebKitController * controller = document.macSVGDocumentWindowController.svgWebKitController;
    BOOL javaScriptWasDisabled = controller.javaScriptIsDisabled;
    if (run && controller.javaScriptIsDisabled)
    {
        [controller enableJavaScript];
        [controller configureWebKitMenu];
    }
    else if (!run && !controller.javaScriptIsDisabled)
    {
        [controller disableJavaScript];
        [controller configureWebKitMenu];
    }

    [ScriptNetworkPolicy approveCode:proposal.code addresses:proposal.networkAddresses
            documentName:proposal.documentName summary:proposal.summary];
    NSXMLElement * inserted = [MCPDocumentEditor insertApprovedCode:
            [NSString stringWithFormat:@"\n%@\n", proposal.code]
            libraryURL:proposal.libraryURL script:script document:document];
    if (inserted == nil)
    {
        [states setObject:@"approved, but the script could not be inserted in this document" forKey:document];
        return;
    }
    if (controller.javaScriptIsDisabled != javaScriptWasDisabled)
    {
        [controller reloadView];
    }
    [states setObject:[NSString stringWithFormat:@"%@ (script element %@)",
            run ? @"inserted, with JavaScript on" : @"inserted, with JavaScript turned off by the user",
            [self handleForElement:inserted]] forKey:document];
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

    NSString * busy = [MCPDocumentEditor reasonAgainstEditingDocument:document];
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

#pragma mark - utilities

- (NSString *)listOfUtilities
{
    NSMutableArray * list = [NSMutableArray array];
    NSMutableSet * names = [NSMutableSet set];
    for (NSDictionary * utility in [[JSUtilityLibrary sharedLibrary] utilities])
    {
        NSString * name = utility[@"name"];
        if (utility[@"error"] != nil || [names containsObject:name.lowercaseString])
        {
            continue;       // of two with the same name, run_utility finds the first
        }
        [names addObject:name.lowercaseString];

        NSMutableArray * parameters = [NSMutableArray array];
        for (NSDictionary * parameter in [self parametersOfUtility:utility])
        {
            NSMutableDictionary * entry = [NSMutableDictionary dictionary];
            for (NSString * key in @[@"name", @"label", @"type", @"options", @"default", @"min", @"max", @"showIf"])
            {
                entry[key] = parameter[key];
            }
            [parameters addObject:entry];
        }
        [list addObject:@{@"name": name,
                @"description": [utility[@"summary"] isKindOfClass:[NSString class]] ? utility[@"summary"] : @"",
                @"takes_elements": [utility[@"usesSelection"] boolValue] ? @YES : @NO,
                @"built_in": [utility[@"builtIn"] boolValue] ? @YES : @NO,
                @"parameters": parameters}];
    }
    NSData * data = [NSJSONSerialization dataWithJSONObject:@{@"utilities": list}
            options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:NULL];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

// a utility that the user wrote may have anything in its list of parameters
- (NSArray *)parametersOfUtility:(NSDictionary *)utility
{
    NSMutableArray * parameters = [NSMutableArray array];
    for (id parameter in [utility[@"parameters"] isKindOfClass:[NSArray class]] ? utility[@"parameters"] : @[])
    {
        if ([parameter isKindOfClass:[NSDictionary class]] && [parameter[@"name"] isKindOfClass:[NSString class]])
        {
            [parameters addObject:parameter];
        }
    }
    return parameters;
}

// The values for a utility, with its defaults for those not given. Returns nil and sets problem if one does not fit.
- (NSDictionary *)valuesForUtility:(NSDictionary *)utility given:(NSDictionary *)given problem:(NSString **)problem
{
    NSMutableDictionary * values = [NSMutableDictionary dictionary];
    NSArray * parameters = [self parametersOfUtility:utility];
    NSArray * names = [parameters valueForKey:@"name"];
    for (NSString * name in given)
    {
        if (![names containsObject:name])
        {
            *problem = [NSString stringWithFormat:@"There is no parameter \"%@\". %@", [self shortened:name to:60],
                    names.count ? [NSString stringWithFormat:@"This utility has: %@.", [names componentsJoinedByString:@", "]]
                            : @"This utility has none."];
            return nil;
        }
    }

    for (NSDictionary * parameter in parameters)
    {
        NSString * name = parameter[@"name"];
        NSString * type = [parameter[@"type"] isKindOfClass:[NSString class]] ? parameter[@"type"] : @"string";
        id value = given[name];
        if (value == nil)
        {
            values[name] = parameter[@"default"] ?: ([type isEqualToString:@"number"] ? @0 :
                    [type isEqualToString:@"boolean"] ? @NO : @"");
            continue;
        }

        BOOL isNumber = [value isKindOfClass:[NSNumber class]];
        BOOL isBoolean = isNumber && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
        if ([type isEqualToString:@"number"])
        {
            if (!isNumber || isBoolean)
            {
                *problem = [NSString stringWithFormat:@"The value of %@ must be a number.", name];
                return nil;
            }
            id minimum = parameter[@"min"];
            id maximum = parameter[@"max"];
            if (([minimum isKindOfClass:[NSNumber class]] && [value doubleValue] < [minimum doubleValue])
                    || ([maximum isKindOfClass:[NSNumber class]] && [value doubleValue] > [maximum doubleValue]))
            {
                *problem = [NSString stringWithFormat:@"The value of %@ is out of range. See list_utilities.", name];
                return nil;
            }
        }
        else if ([type isEqualToString:@"boolean"])
        {
            if (!isBoolean)
            {
                *problem = [NSString stringWithFormat:@"The value of %@ must be true or false.", name];
                return nil;
            }
        }
        else if (![value isKindOfClass:[NSString class]])
        {
            *problem = [NSString stringWithFormat:@"The value of %@ must be a string.", name];
            return nil;
        }
        else if ([type isEqualToString:@"choice"])
        {
            NSArray * options = [parameter[@"options"] isKindOfClass:[NSArray class]] ?
                    [parameter[@"options"] valueForKey:@"description"] : @[];
            if (![options containsObject:value])
            {
                *problem = [NSString stringWithFormat:@"The value of %@ must be one of: %@.", name,
                        [options componentsJoinedByString:@", "]];
                return nil;
            }
        }
        values[name] = value;
    }
    return values;
}

- (void)runUtilityWithArguments:(NSDictionary *)arguments document:(MacSVGDocument *)document
        completion:(void (^)(NSArray * content, BOOL isError))completion
{
    NSString * problem = [self editingRefusal] ?: [MCPDocumentEditor reasonAgainstEditingDocument:document];

    NSString * name = [arguments[@"utility"] isKindOfClass:[NSString class]] ? arguments[@"utility"] : @"";
    NSDictionary * utility = nil;
    NSDictionary * values = nil;
    NSMutableArray * macsvgids = [NSMutableArray array];
    if (problem == nil)
    {
        for (NSDictionary * candidate in [[JSUtilityLibrary sharedLibrary] utilities])
        {
            if (utility == nil && candidate[@"error"] == nil
                    && [candidate[@"name"] caseInsensitiveCompare:name] == NSOrderedSame)
            {
                utility = candidate;
            }
        }
        if (utility == nil)
        {
            problem = @"There is no utility with that name. Call list_utilities.";
        }
    }

    id given = arguments[@"parameters"];
    if (problem == nil && given != nil && ![given isKindOfClass:[NSDictionary class]])
    {
        problem = @"Give parameters as an object, with values by parameter name.";
    }
    if (problem == nil)
    {
        values = [self valuesForUtility:utility given:given ?: @{} problem:&problem];
    }

    id handles = arguments[@"elements"];
    if (problem == nil && handles != nil)
    {
        if (![handles isKindOfClass:[NSArray class]] || [handles count] == 0)
        {
            problem = @"Give elements as a list of handles, or leave it out for the whole document.";
        }
        else if (![utility[@"usesSelection"] boolValue])
        {
            problem = @"This utility works on the whole document. Leave out elements.";
        }
        else
        {
            for (id handle in handles)
            {
                NSXMLElement * element = [handle isKindOfClass:[NSString class]] ?
                        [self elementForHandle:handle under:document.svgXmlDocument.rootElement] : nil;
                NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
                if (macsvgid == nil)
                {
                    problem = [self unknownElementMessage:handle];
                    break;
                }
                [macsvgids addObject:macsvgid];
            }
        }
    }

    if (problem != nil)
    {
        completion([self textContent:[@"Nothing was changed. " stringByAppendingString:problem]], YES);
        return;
    }

    [JSUtilityRunner runUtility:utility forAIOnDocument:document parameters:values macsvgids:macsvgids
            completion:^(NSDictionary * result, NSString * error) {
        if (result == nil)
        {
            completion([self textContent:[NSString stringWithFormat:@"Nothing was changed. %@", error]], YES);
            return;
        }

        NSArray * changed = result[@"changed"];
        NSArray * added = result[@"added"];
        NSUInteger removed = [result[@"removed"] unsignedIntegerValue];
        NSMutableArray * lines = [NSMutableArray array];
        if ([result[@"message"] length] > 0)
        {
            [lines addObject:result[@"message"]];
        }
        if (changed.count + added.count + removed == 0)
        {
            [lines addObject:@"Nothing was changed."];
            if ([utility[@"usesSelection"] boolValue] && macsvgids.count == 0)
            {
                [lines addObject:@"To select elements for a utility, give their handles in elements."];
            }
        }
        NSUInteger left = kMaxUtilityLines;
        for (NSArray * part in @[@[@"Changed:", changed], @[@"Added:", added]])
        {
            NSArray * elements = part[1];
            if (elements.count > 0)
            {
                [lines addObject:part[0]];
                NSUInteger count = MIN(left, elements.count);
                for (NSXMLElement * element in [elements subarrayWithRange:NSMakeRange(0, count)])
                {
                    [lines addObject:[self lineForElement:element]];
                }
                if (count < elements.count)
                {
                    [lines addObject:[NSString stringWithFormat:@"(and %lu more: see get_outline)",
                            (unsigned long)(elements.count - count)]];
                }
                left -= count;
            }
        }
        if (removed > 0)
        {
            [lines addObject:[NSString stringWithFormat:@"Removed: %lu element(s). Their handles no longer work.",
                    (unsigned long)removed]];
        }
        completion([self textContent:[lines componentsJoinedByString:@"\n"]], NO);
    }];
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

    if ([name isEqualToString:@"list_utilities"])
    {
        completion([self textContent:[self listOfUtilities]], NO);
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

    if ([name isEqualToString:@"run_utility"])
    {
        [self runUtilityWithArguments:arguments document:target completion:completion];
        return;
    }

    if ([name isEqualToString:@"save_document"])
    {
        [self saveDocument:target completion:completion];
        return;
    }

    if ([name isEqualToString:@"get_script_status"])
    {
        completion([self textContent:[self scriptStatusOfDocument:target]], NO);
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

    if ([name isEqualToString:@"propose_script"])
    {
        [self proposeScript:arguments element:element document:target completion:completion];
        return;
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

    BOOL runScripts = [arguments[@"run_scripts"] isKindOfClass:[NSNumber class]] && [arguments[@"run_scripts"] boolValue];
    if (runScripts)
    {
        if (target.isProtected || target.macSVGDocumentWindowController.svgWebKitController.javaScriptIsDisabled)
        {
            completion([self textContent:target.isProtected
                    ? @"Other people can change this shared document, so AI apps cannot run the scripts in it."
                    : @"JavaScript is off in this document's window, so its scripts may not run. "
                    @"The user can turn it on with Enable JavaScript in macSVG's menus."], YES);
            return;
        }
        times = times ?: @[@0];
        if ([[times valueForKeyPath:@"@max.doubleValue"] doubleValue] > kMaxScriptedPreviewTime)
        {
            completion([self textContent:[NSString stringWithFormat:
                    @"With run_scripts, times can be at most %g seconds.", kMaxScriptedPreviewTime]], YES);
            return;
        }
    }

    NSNumber * maxNumber = arguments[@"max_dimension"];
    NSInteger maxDimension = [maxNumber isKindOfClass:[NSNumber class]] ? maxNumber.integerValue
            : (times.count > 1 ? 512 : 1024);
    maxDimension = MAX(64, MIN(2048, maxDimension));

    NSString * svgString = element ? [self svgString:target showingOnly:element]
            : [target filteredSvgXmlDocumentStringWithOptions:NSXMLNodePreserveCDATA];

    void (^showImages)(NSArray *, NSArray *, NSSize, NSArray *, NSString *) =
            ^(NSArray * images, NSArray * times, NSSize pixelSize, NSArray * notes, NSString * errorMessage) {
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
                        @"text": [NSString stringWithFormat:@"At %.4g s:", [times[i] doubleValue]]}];
            }
            [content addObject:@{@"type": @"image", @"mimeType": @"image/png",
                    @"data": [images[i] base64EncodedStringWithOptions:0]}];
        }
        [content addObject:@{@"type": @"text", @"text": [NSString stringWithFormat:@"%.0f x %.0f pixels",
                pixelSize.width, pixelSize.height]}];
        for (NSString * note in notes)
        {
            [content addObject:@{@"type": @"text", @"text": [self shortened:[self singleLine:note] to:300]}];
        }
        completion(content, NO);
    };

    if (runScripts)
    {
        [MCPScriptedPreview playSVGString:svgString maxDimension:maxDimension times:times completion:showImages];
    }
    else
    {
        [self.renderer renderSVGString:svgString maxDimension:maxDimension times:times
                completion:^(NSArray * images, NSSize pixelSize, NSString * errorMessage) {
            showImages(images, times, pixelSize, nil, errorMessage);
        }];
    }
}

@end
