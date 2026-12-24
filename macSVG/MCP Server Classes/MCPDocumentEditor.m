//
//  MCPDocumentEditor.m
//  macSVG
//

#import "MCPDocumentEditor.h"
#import "ScriptNetworkPolicy.h"
#import "MCPSVGSanitizer.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "DOMMouseEventsController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "XMLOutlineController.h"
#import "NSOutlineView_Extensions.h"
#import "AnimationLoopEstimator.h"
#import "macSVG-Swift.h"

static NSString * const kSVGNamespace = @"http://www.w3.org/2000/svg";
static NSString * const kXLinkNamespace = @"http://www.w3.org/1999/xlink";

@implementation MCPDocumentEditor

+ (NSString *)busyReasonForDocument:(MacSVGDocument *)document
{
    MacSVGDocumentWindowController * windowController = document.macSVGDocumentWindowController;

    if (windowController.window == nil)
    {
        return @"The document has no window.";
    }
    if (NSApp.modalWindow != nil || windowController.window.attachedSheet != nil)
    {
        return @"A dialog is open in macSVG. Ask the user to close it, then try again.";
    }
    if (windowController.currentToolMode == toolModePlugin)
    {
        return @"The user is using a plug-in tool. Ask them to finish, then try again.";
    }
    if (windowController.svgWebKitController.domMouseEventsController.mouseMode == MOUSE_DRAGGING)
    {
        return @"The user is dragging in the document. Try again in a moment.";
    }
    return nil;
}

#pragma mark - applying changes

+ (NSArray *)macsvgidsOfElements:(NSArray *)nodes
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSXMLNode * node in nodes)
    {
        if (node.kind == NSXMLElementKind)
        {
            NSString * macsvgid = [(NSXMLElement *)node attributeForName:@"macsvgid"].stringValue;
            if (macsvgid != nil)
            {
                [result addObject:macsvgid];
            }
        }
    }
    return result;
}

// Requests do not arrive as events, so the undo manager's per-event group would stay open
// and one Undo would take back several calls. This gives each call a group of its own.
+ (void)makeUndoGroupInDocument:(MacSVGDocument *)document block:(void (^)(void))block
{
    NSUndoManager * undoManager = document.macSVGDocumentWindowController.window.undoManager;
    BOOL groupsByEvent = undoManager.groupsByEvent;
    if (groupsByEvent && undoManager.groupingLevel == 1)
    {
        [undoManager endUndoGrouping];
    }
    undoManager.groupsByEvent = NO;
    [undoManager beginUndoGrouping];
    block();
    [undoManager endUndoGrouping];
    undoManager.groupsByEvent = groupsByEvent;
}

+ (NSString *)changeDocument:(MacSVGDocument *)document actionName:(NSString *)actionName
        commands:(MacSVGEditCommandList * (^)(NSError ** error))makeCommands
{
    // end any path or shape editing in progress, as Undo does
    [document.macSVGDocumentWindowController beginArrowToolMode];

    NSError * error = nil;
    MacSVGEditCommandList * commands = makeCommands(&error);
    if (commands != nil && commands.isEmpty)
    {
        return nil;
    }

    MacSVGEditCommandList * inverse = commands ? [document applyEditCommands:commands error:&error] : nil;
    if (inverse == nil)
    {
        NSLog(@"%@ failed: %@", actionName, error);
        return @"The change is not possible in this document.";
    }
    [self makeUndoGroupInDocument:document block:^{
        [document addUndoStepWithInverse:inverse actionName:actionName];
    }];
    return nil;
}

+ (NSString *)changeDocument:(MacSVGDocument *)document actionName:(NSString *)actionName
        inCopy:(void (^)(MacSVGDocument * copy))change
{
    return [self changeDocument:document actionName:actionName commands:^(NSError ** error) {
        MacSVGDocument * copy = [[MacSVGDocument alloc] init];
        copy.macSVGPluginCallbacks = nil;       // it keeps the document alive
        copy.svgXmlDocument = [document.svgXmlDocument copy];
        change(copy);
        return [[MacSVGEditCommandList alloc] initWithElement:document.svgXmlDocument.rootElement shownAs:nil
                changedTo:copy.svgXmlDocument.rootElement error:error];
    }];
}

// value is nil to remove the attribute
+ (MacSVGEditCommandList *)commandsForElement:(NSXMLElement *)element attribute:(NSString *)name value:(NSString *)value
{
    NSString * old = [element attributeForName:name].stringValue;
    if (old == value || [old isEqualToString:value])
    {
        return [[MacSVGEditCommandList alloc] initWithLists:@[]];
    }
    return [[MacSVGEditCommandList alloc] initWithElement:element attribute:name value:value];
}

+ (NSString *)setExportSeconds:(double)seconds document:(MacSVGDocument *)document
{
    return [self changeDocument:document actionName:@"Set Export Length" commands:^(NSError ** error) {
        return [self commandsForElement:document.svgXmlDocument.rootElement attribute:kExportDurationAttribute
                value:(seconds > 0) ? [AnimationLoopEstimator stringForSeconds:seconds] : nil];
    }];
}

// Runs a change that has already been checked, as one Undo step, and refreshes the window. For Undo, it keeps
// a copy of the whole document: new code should use the methods above.
+ (void)changeDocument:(MacSVGDocument *)document actionName:(NSString *)actionName block:(void (^)(void))change
{
    MacSVGDocumentWindowController * windowController = document.macSVGDocumentWindowController;
    SVGXMLDOMSelectionManager * selectionManager = windowController.svgXMLDOMSelectionManager;
    XMLOutlineView * outlineView = windowController.xmlOutlineController.xmlOutlineView;
    NSUndoManager * undoManager = windowController.window.undoManager;

    // end any path or shape editing in progress, as Undo does
    [windowController beginArrowToolMode];

    NSMutableArray * selected = [NSMutableArray array];
    SelectedElementsManager * selectedElements = selectionManager.selectedElementsManager;
    for (NSUInteger i = 0; i < selectedElements.selectedElementsCount; i++)
    {
        NSXMLElement * element = [selectedElements xmlElementAtIndex:i];
        if (element != nil)
        {
            [selected addObject:element];
        }
    }
    NSArray * selectedIds = [self macsvgidsOfElements:selected];

    NSMutableArray * expanded = [NSMutableArray array];
    for (NSInteger row = 0; row < outlineView.numberOfRows; row++)
    {
        id item = [outlineView itemAtRow:row];
        // After a change, isItemExpanded: can say NO for an element whose content changed even though its
        // children are showing, so look at the rows too
        BOOL showsChildren = (row + 1 < outlineView.numberOfRows) &&
                ([outlineView levelForRow:row + 1] > [outlineView levelForRow:row]);
        if (showsChildren || [outlineView isItemExpanded:item])
        {
            [expanded addObject:item];
        }
    }

    [selectionManager setSelectedXMLElements:@[]];

    [self makeUndoGroupInDocument:document block:^{
        [document pushUndoRedoDocumentChanges];
        [undoManager setActionName:actionName];
    }];

    change();

    [windowController reloadAllViews];

    for (id item in expanded)
    {
        [outlineView expandItem:item];
    }

    NSMutableArray * stillThere = [NSMutableArray array];
    for (NSString * macsvgid in selectedIds)
    {
        NSXMLElement * element = [document xmlElementForMacsvgid:macsvgid];
        if (element != nil)
        {
            [stillThere addObject:element];
        }
    }
    [outlineView setSelectedItems:stillThere];
    [selectionManager setSelectedXMLElements:stillThere];
    [windowController updateSelections];
}

#pragma mark - checking and preparing new SVG

// parses a fragment into detached elements, or returns why it cannot be used
+ (NSString *)parseSVG:(NSString *)svg into:(NSMutableArray *)elements
{
    NSString * wrapped = [NSString stringWithFormat:@"<svg xmlns=\"%@\" xmlns:xlink=\"%@\">%@</svg>",
            kSVGNamespace, kXLinkNamespace, svg];
    NSError * error = nil;
    NSXMLDocument * parsed = [[NSXMLDocument alloc] initWithXMLString:wrapped
            options:NSXMLNodePreserveCDATA | NSXMLNodeLoadExternalEntitiesNever error:&error];
    if (parsed == nil)
    {
        return [NSString stringWithFormat:@"The SVG is not well-formed XML: %@", error.localizedDescription];
    }

    NSXMLElement * wrapper = parsed.rootElement;
    for (NSXMLNode * child in wrapper.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [elements addObject:child];
        }
        else if (child.kind != NSXMLCommentKind)
        {
            return @"Give SVG elements only, with no loose text or declarations.";
        }
    }
    if (elements.count == 0)
    {
        return @"The SVG contains no elements.";
    }

    for (NSXMLElement * element in elements)
    {
        if (elements.count == 1 && [element.name isEqualToString:@"svg"])
        {
            return @"Give the elements to insert, without an enclosing <svg> element.";
        }
        [self expandSampleImagesIn:element];
        NSString * problem = [MCPSVGSanitizer problemWithElement:element];
        if (problem != nil)
        {
            return problem;
        }
    }
    for (NSXMLElement * element in elements)
    {
        [element detach];
    }
    return nil;
}

+ (void)collectElements:(NSXMLElement *)element into:(NSMutableArray *)all
{
    [all addObject:element];
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [self collectElements:(NSXMLElement *)child into:all];
        }
    }
}

// "macsvg:sample-image" stands for the bundled sample picture as embedded data, so
// that an AI app does not have to write out the base64 text
+ (NSString *)sampleImageDataURI
{
    NSURL * url = [[NSBundle mainBundle] URLForResource:@"Mona_Lisa,_by_Leonardo_da_Vinci,_from_C2RMF_retouched"
            withExtension:@"jpg"];
    NSData * data = [NSData dataWithContentsOfURL:url];
    NSString * type = @"jpeg";

    if ([[[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageSource"] isEqualToString:@"png"])
    {
        NSBitmapImageRep * bitmap = [NSBitmapImageRep imageRepWithData:data];
        data = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        type = @"png";
    }

    return data.length ? [NSString stringWithFormat:@"data:image/%@;base64,%@", type,
            [data base64EncodedStringWithOptions:0]] : nil;
}

+ (BOOL)isSampleImageValue:(id)value forAttribute:(NSString *)name elementName:(NSString *)elementName
{
    return [value isEqual:@"macsvg:sample-image"] && [@[@"image", @"feImage"] containsObject:elementName]
            && [@[@"href", @"xlink:href"] containsObject:name];
}

+ (void)expandSampleImagesIn:(NSXMLElement *)element
{
    for (NSXMLNode * attribute in element.attributes)
    {
        if ([self isSampleImageValue:attribute.stringValue forAttribute:attribute.name elementName:element.name])
        {
            NSString * dataURI = [self sampleImageDataURI];
            if (dataURI != nil)
            {
                attribute.stringValue = dataURI;
            }
        }
    }
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [self expandSampleImagesIn:(NSXMLElement *)child];
        }
    }
}

// Renames ids already used by the document, and follows the renaming in references among the new elements
+ (void)renameCollidingIds:(NSArray *)newElements document:(MacSVGDocument *)document
        ignoring:(NSXMLElement *)replaced notes:(NSMutableArray *)notes
{
    NSMutableArray * existing = [NSMutableArray array];
    [self collectElements:document.svgXmlDocument.rootElement into:existing];
    if (replaced != nil)
    {
        NSMutableArray * leaving = [NSMutableArray array];
        [self collectElements:replaced into:leaving];
        for (NSXMLElement * element in leaving)
        {
            [existing removeObjectIdenticalTo:element];
        }
    }

    NSMutableSet * used = [NSMutableSet set];
    for (NSXMLElement * element in existing)
    {
        NSString * identifier = [element attributeForName:@"id"].stringValue;
        if (identifier != nil)
        {
            [used addObject:identifier];
        }
    }

    NSMutableArray * all = [NSMutableArray array];
    for (NSXMLElement * element in newElements)
    {
        [self collectElements:element into:all];
    }

    NSSet * existingIds = [used copy];
    NSMutableSet * incoming = [NSMutableSet set];
    for (NSXMLElement * element in all)
    {
        NSString * identifier = [element attributeForName:@"id"].stringValue;
        if (identifier != nil)
        {
            [incoming addObject:identifier];
        }
    }

    NSMutableDictionary * renamed = [NSMutableDictionary dictionary];
    for (NSXMLElement * element in all)
    {
        NSXMLNode * idNode = [element attributeForName:@"id"];
        NSString * identifier = idNode.stringValue;
        if (identifier == nil)
        {
            continue;
        }
        NSString * unique = identifier;
        for (NSUInteger n = 2; [used containsObject:unique]
                || (![unique isEqualToString:identifier] && [incoming containsObject:unique]); n++)
        {
            unique = [NSString stringWithFormat:@"%@_%lu", identifier, (unsigned long)n];
        }
        if (![unique isEqualToString:identifier])
        {
            idNode.stringValue = unique;
            // an id repeated only within the new SVG keeps its references on the first one
            if ([existingIds containsObject:identifier])
            {
                renamed[identifier] = unique;
            }
            [notes addObject:[NSString stringWithFormat:@"id \"%@\" was already in use, so it became \"%@\".",
                    identifier, unique]];
        }
        [used addObject:unique];
    }

    for (NSString * oldId in renamed)
    {
        NSString * escapedId = [NSRegularExpression escapedPatternForString:oldId];
        NSString * newTemplate = [NSRegularExpression escapedTemplateForString:renamed[oldId]];

        // animation timing such as begin="name.end;other.begin+1s"
        NSRegularExpression * timing = [NSRegularExpression regularExpressionWithPattern:
                [NSString stringWithFormat:@"(^|;)(\\s*)%@\\.", escapedId] options:0 error:NULL];
        // "#name" before a "{" is a selector; inside a declaration it could be a colour
        NSRegularExpression * selectors = [NSRegularExpression regularExpressionWithPattern:
                [NSString stringWithFormat:@"#%@(?![\\w-])(?=[^{};]*\\{)", escapedId] options:0 error:NULL];

        NSString * oldReference = [@"#" stringByAppendingString:oldId];
        NSString * newReference = [@"#" stringByAppendingString:renamed[oldId]];
        NSString * pattern = [NSString stringWithFormat:@"url\\(\\s*([\"']?)%@([\"']?)\\s*\\)",
                [NSRegularExpression escapedPatternForString:oldReference]];
        NSRegularExpression * urls = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
        NSString * replacement = [NSString stringWithFormat:@"url($1%@$2)",
                [NSRegularExpression escapedTemplateForString:newReference]];

        for (NSXMLElement * element in all)
        {
            for (NSXMLNode * attribute in element.attributes)
            {
                NSString * value = attribute.stringValue;
                if ([attribute.name isEqualToString:@"begin"] || [attribute.name isEqualToString:@"end"])
                {
                    attribute.stringValue = [timing stringByReplacingMatchesInString:value options:0
                            range:NSMakeRange(0, value.length)
                            withTemplate:[NSString stringWithFormat:@"$1$2%@.", newTemplate]];
                }
                else if ([attribute.name hasSuffix:@"href"] && [value isEqualToString:oldReference])
                {
                    attribute.stringValue = newReference;
                }
                else if ([value rangeOfString:@"url("].location != NSNotFound)
                {
                    attribute.stringValue = [urls stringByReplacingMatchesInString:value options:0
                            range:NSMakeRange(0, value.length) withTemplate:replacement];
                }
            }
            if ([element.name isEqualToString:@"style"])
            {
                NSString * css = element.stringValue;
                css = [urls stringByReplacingMatchesInString:css options:0
                        range:NSMakeRange(0, css.length) withTemplate:replacement];
                element.stringValue = [selectors stringByReplacingMatchesInString:css options:0
                        range:NSMakeRange(0, css.length)
                        withTemplate:[@"#" stringByAppendingString:newTemplate]];
            }
        }
    }
}

// Gives new elements that are not in the document yet their macsvgids, and an id if they have none
+ (void)prepareNewElements:(NSArray<NSXMLElement *> *)newElements document:(MacSVGDocument *)document
{
    NSMutableArray * all = [NSMutableArray array];
    for (NSXMLElement * element in newElements)
    {
        [self collectElements:element into:all];
    }
    NSMutableArray<NSString *> * ids = [NSMutableArray array];
    for (NSXMLElement * element in all)
    {
        NSString * identifier = [element attributeForName:@"id"].stringValue;
        if (identifier != nil)
        {
            [ids addObject:identifier];
        }
    }
    for (NSXMLElement * element in newElements)
    {
        [document assignNewMacsvgidsForNode:element];
        if ([element attributeForName:@"id"] == nil)
        {
            NSString * identifier = [document uniqueIDForElementTagName:element.name pendingIDs:ids];
            [element addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:identifier]];
            [ids addObject:identifier];
        }
    }
}

// Declares the xlink prefix if the new XML uses it: otherwise, the document would not be well-formed
+ (MacSVGEditCommandList *)commandsForXLinkInXML:(NSString *)xml document:(MacSVGDocument *)document
{
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    if ([xml rangeOfString:@"xlink:"].location == NSNotFound || [root namespaceForPrefix:@"xlink"] != nil)
    {
        return [[MacSVGEditCommandList alloc] initWithLists:@[]];
    }
    return [[MacSVGEditCommandList alloc] initWithElement:root attribute:@"xmlns:xlink" value:kXLinkNamespace];
}

+ (NSString *)XMLOfElements:(NSArray<NSXMLElement *> *)elements
{
    return [[elements valueForKey:@"XMLString"] componentsJoinedByString:@""];
}

// The document has copies of new elements after a change. This adds those to the array.
+ (void)addElementsWithSameMacsvgids:(NSArray<NSXMLElement *> *)elements ofDocument:(MacSVGDocument *)document
        to:(NSMutableArray *)added
{
    for (NSXMLElement * element in elements)
    {
        NSXMLElement * found = [document xmlElementForMacsvgid:[element attributeForName:@"macsvgid"].stringValue];
        if (found != nil)
        {
            [added addObject:found];
        }
    }
}

// call after the new elements are in the document
+ (void)assignIdentifiers:(NSArray *)newElements document:(MacSVGDocument *)document
{
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    for (NSXMLElement * element in newElements)
    {
        [document assignNewMacsvgidsForNode:element];
        [document assignElementIDIfUnassigned:element];

        // a document without the xlink prefix would otherwise not be well-formed
        if ([element.XMLString rangeOfString:@"xlink:"].location != NSNotFound
                && [root namespaceForPrefix:@"xlink"] == nil)
        {
            [root addNamespace:[NSXMLNode namespaceWithName:@"xlink" stringValue:kXLinkNamespace]];
        }
    }
}

+ (BOOL)canContainElements:(NSXMLElement *)element
{
    return [MCPSVGSanitizer isAllowedElementName:element.name] && ![element.name isEqualToString:@"style"];
}

// characters that XML cannot hold, which would leave a file that cannot be opened again
+ (BOOL)hasControlCharacters:(NSString *)value
{
    NSMutableCharacterSet * forbidden = [NSMutableCharacterSet characterSetWithRange:NSMakeRange(0, 0x20)];
    [forbidden removeCharactersInString:@"\t\n\r"];
    [forbidden addCharactersInRange:NSMakeRange(0xfffe, 2)];
    return [value rangeOfCharacterFromSet:forbidden].location != NSNotFound;
}

#pragma mark - the changes

+ (NSString *)addSVG:(NSString *)svg toParent:(NSXMLElement *)parent atPosition:(NSNumber *)position
        document:(MacSVGDocument *)document added:(NSMutableArray *)added notes:(NSMutableArray *)notes
{
    if (![self canContainElements:parent])
    {
        return [NSString stringWithFormat:@"Elements cannot be added inside <%@>.", parent.name];
    }
    NSMutableArray * elements = [NSMutableArray array];
    NSString * problem = [self parseSVG:svg into:elements];
    if (problem != nil)
    {
        return problem;
    }
    [self renameCollidingIds:elements document:document ignoring:nil notes:notes];

    [self prepareNewElements:elements document:document];

    problem = [self changeDocument:document actionName:@"AI Add Elements" commands:^MacSVGEditCommandList *(NSError ** error) {
        // position counts element children only
        NSUInteger index = parent.childCount;
        if (position != nil)
        {
            NSInteger wanted = MAX(0, position.integerValue);
            NSInteger seen = 0;
            for (NSUInteger i = 0; i < parent.childCount; i++)
            {
                if ([parent childAtIndex:i].kind == NSXMLElementKind && seen++ == wanted)
                {
                    index = i;
                    break;
                }
            }
        }
        MacSVGEditCommandList * insertion = [[MacSVGEditCommandList alloc] initWithNewElements:elements parent:parent
                index:index error:error];
        return insertion ? [[MacSVGEditCommandList alloc] initWithLists:
                @[[self commandsForXLinkInXML:[self XMLOfElements:elements] document:document], insertion]] : nil;
    }];

    [self addElementsWithSameMacsvgids:(problem == nil) ? elements : @[] ofDocument:document to:added];
    return problem;
}

+ (NSString *)insertSVG:(NSString *)svg intoParent:(NSXMLElement *)parent document:(MacSVGDocument *)document
{
    if (![self canContainElements:parent])
    {
        return [NSString stringWithFormat:@"Elements cannot be added inside <%@>.", parent.name];
    }
    NSMutableArray * elements = [NSMutableArray array];
    NSString * problem = [self parseSVG:svg into:elements];
    if (problem != nil)
    {
        return problem;
    }
    [self renameCollidingIds:elements document:document ignoring:nil notes:[NSMutableArray array]];
    for (NSXMLElement * element in elements)
    {
        [parent addChild:element];
        [self assignIdentifiers:@[element] document:document];
    }
    return nil;
}

// Parses the element that will take the place of another one, or returns why it cannot be used
+ (NSString *)parseReplacement:(NSString *)svg ofElement:(NSXMLElement *)element document:(MacSVGDocument *)document
        into:(NSMutableArray *)elements notes:(NSMutableArray *)notes
{
    if (element == document.svgXmlDocument.rootElement)
    {
        return @"The root element cannot be replaced.";
    }
    NSString * problem = [self parseSVG:svg into:elements];
    if (problem != nil)
    {
        return problem;
    }
    if (elements.count != 1)
    {
        return @"Give exactly one element as the replacement.";
    }
    NSXMLElement * replacement = elements.firstObject;

    // keep the old id, so that references to the element keep working
    NSString * oldId = [element attributeForName:@"id"].stringValue;
    if ([replacement attributeForName:@"id"] == nil && oldId != nil)
    {
        [replacement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:oldId]];
    }
    [self renameCollidingIds:elements document:document ignoring:element notes:notes];
    return nil;
}

+ (NSString *)swapElement:(NSXMLElement *)element withSVG:(NSString *)svg document:(MacSVGDocument *)document
{
    NSMutableArray * elements = [NSMutableArray array];
    NSString * problem = [self parseReplacement:svg ofElement:element document:document into:elements notes:[NSMutableArray array]];
    if (problem != nil)
    {
        return problem;
    }
    NSXMLElement * parent = (NSXMLElement *)element.parent;
    NSUInteger index = element.index;
    [element detach];
    [parent insertChild:elements.firstObject atIndex:index];
    [self assignIdentifiers:elements document:document];
    return nil;
}

+ (NSString *)replaceElement:(NSXMLElement *)element withSVG:(NSString *)svg
        document:(MacSVGDocument *)document added:(NSMutableArray *)added notes:(NSMutableArray *)notes
{
    NSMutableArray * elements = [NSMutableArray array];
    NSString * problem = [self parseReplacement:svg ofElement:element document:document into:elements notes:notes];
    if (problem != nil)
    {
        return problem;
    }
    [self prepareNewElements:elements document:document];

    problem = [self changeDocument:document actionName:@"AI Replace Element" commands:^MacSVGEditCommandList *(NSError ** error) {
        MacSVGEditCommandList * replacement = [[MacSVGEditCommandList alloc] initWithElement:element
                replacedWith:elements.firstObject error:error];
        return replacement ? [[MacSVGEditCommandList alloc] initWithLists:
                @[[self commandsForXLinkInXML:[self XMLOfElements:elements] document:document], replacement]] : nil;
    }];

    [self addElementsWithSameMacsvgids:(problem == nil) ? elements : @[] ofDocument:document to:added];
    return problem;
}

+ (NSString *)setAttributes:(NSDictionary *)attributes text:(NSString *)text onElement:(NSXMLElement *)element
        document:(MacSVGDocument *)document
{
    if (![MCPSVGSanitizer isAllowedElementName:element.name])
    {
        return [NSString stringWithFormat:@"<%@> elements cannot be changed.", element.name];
    }
    if (attributes.count == 0 && text == nil)
    {
        return @"Give attributes or text to change.";
    }

    // an animation already aimed at a link or a handler must not be given new values
    NSString * animated = [element attributeForName:@"attributeName"].stringValue.lowercaseString;
    if ([animated hasSuffix:@"href"] || [animated hasPrefix:@"on"])
    {
        return @"This animation changes a link or an event handler, so it cannot be edited. It can be deleted.";
    }
    if (text != nil && [self hasControlCharacters:text])
    {
        return @"The text contains control characters.";
    }

    NSMutableDictionary * expanded = [NSMutableDictionary dictionaryWithDictionary:attributes ?: @{}];
    for (NSString * name in attributes)
    {
        if ([self isSampleImageValue:attributes[name] forAttribute:name elementName:element.name])
        {
            expanded[name] = [self sampleImageDataURI] ?: attributes[name];
        }
    }
    attributes = expanded;

    for (NSString * name in attributes)
    {
        id value = attributes[name];
        if (value == [NSNull null])
        {
            if ([name isEqualToString:@"macsvgid"])
            {
                return @"The attribute macsvgid cannot be removed.";
            }
            continue;
        }
        if (![value isKindOfClass:[NSString class]])
        {
            return [NSString stringWithFormat:@"The value of %@ must be a string, or null to remove it.", name];
        }
        if ([self hasControlCharacters:value])
        {
            return [NSString stringWithFormat:@"The value of %@ contains control characters.", name];
        }
        NSString * problem = [MCPSVGSanitizer problemWithAttributeName:name value:value elementName:element.name];
        if (problem != nil)
        {
            return problem;
        }
        if ([name isEqualToString:@"id"])
        {
            NSMutableArray * all = [NSMutableArray array];
            [self collectElements:document.svgXmlDocument.rootElement into:all];
            for (NSXMLElement * other in all)
            {
                if (other != element && [[other attributeForName:@"id"].stringValue isEqualToString:value])
                {
                    return [NSString stringWithFormat:@"The id \"%@\" is already in use.", value];
                }
            }
        }
    }

    if (text != nil)
    {
        if (![@[@"text", @"tspan", @"textPath", @"title", @"desc", @"style"] containsObject:element.name])
        {
            return [NSString stringWithFormat:@"<%@> elements have no text to set.", element.name];
        }
        for (NSXMLNode * child in element.children)
        {
            if (child.kind == NSXMLElementKind)
            {
                return @"This element contains other elements. Set the text on one of them, or replace the element.";
            }
        }
        if ([element.name isEqualToString:@"style"])
        {
            NSString * problem = [MCPSVGSanitizer problemWithStyleText:text];
            if (problem != nil)
            {
                return problem;
            }
        }
    }

    return [self changeDocument:document actionName:@"AI Change Element" commands:^MacSVGEditCommandList *(NSError ** error) {
        NSMutableArray<MacSVGEditCommandList *> * lists = [NSMutableArray array];
        BOOL xlinkIsDeclared = NO;
        for (NSString * name in [attributes.allKeys sortedArrayUsingSelector:@selector(compare:)])
        {
            NSString * value = (attributes[name] == [NSNull null]) ? nil : attributes[name];
            if (value != nil && [name hasPrefix:@"xlink:"] && xlinkIsDeclared == NO)
            {
                [lists addObject:[self commandsForXLinkInXML:name document:document]];
                xlinkIsDeclared = YES;
            }
            [lists addObject:[self commandsForElement:element attribute:name value:value]];
        }
        if (text != nil && [element.stringValue isEqualToString:text] == NO)
        {
            NSXMLElement * changedElement = [element copy];
            changedElement.stringValue = text;
            MacSVGEditCommandList * change = [[MacSVGEditCommandList alloc] initWithElement:element shownAs:nil
                    changedTo:changedElement error:error];
            if (change == nil)
            {
                return nil;
            }
            [lists addObject:change];
        }
        return [[MacSVGEditCommandList alloc] initWithLists:lists];
    }];
}

// "]]>" cannot appear inside one CDATA section, so the code is split there
+ (void)setCode:(NSString *)code ofScript:(NSXMLElement *)script
{
    [script setChildren:nil];
    NSString * remaining = code;
    while (remaining.length > 0)
    {
        NSRange end = [remaining rangeOfString:@"]]>"];
        NSUInteger split = (end.location == NSNotFound) ? remaining.length : end.location + 2;
        NSXMLNode * section = [[NSXMLNode alloc] initWithKind:NSXMLTextKind options:NSXMLNodeIsCDATA];
        section.stringValue = [remaining substringToIndex:split];
        [script addChild:section];
        remaining = [remaining substringFromIndex:split];
    }
}

+ (NSXMLElement *)insertApprovedCode:(NSString *)code libraryURL:(NSString *)libraryURL
        script:(NSXMLElement *)script document:(MacSVGDocument *)document
{
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    NSXMLElement * target = script ? [script copy] : [NSXMLElement elementWithName:@"script"];
    [self setCode:code ofScript:target];
    [ScriptNetworkPolicy markScript:target];

    NSMutableArray<NSXMLElement *> * newElements = [NSMutableArray array];
    if (libraryURL != nil)
    {
        NSXMLElement * link = [NSXMLElement elementWithName:@"script"];
        [link addAttribute:[NSXMLNode attributeWithName:@"xlink:href" stringValue:libraryURL]];
        [newElements addObject:link];
    }
    if (script == nil)
    {
        [newElements addObject:target];
    }
    [self prepareNewElements:newElements document:document];

    NSString * problem = [self changeDocument:document actionName:script ? @"AI Change Script" : @"AI Add Script"
            commands:^MacSVGEditCommandList *(NSError ** error) {
        NSMutableArray<MacSVGEditCommandList *> * lists = [NSMutableArray array];
        if (libraryURL != nil)
        {
            [lists addObject:[self commandsForXLinkInXML:@"xlink:href" document:document]];
        }
        if (script != nil)
        {
            MacSVGEditCommandList * change = [[MacSVGEditCommandList alloc] initWithElement:script shownAs:nil
                    changedTo:target error:error];
            if (change == nil)
            {
                return nil;
            }
            [lists addObject:change];
        }
        MacSVGEditCommandList * insertion = [[MacSVGEditCommandList alloc] initWithNewElements:newElements
                parent:script ? (NSXMLElement *)script.parent : root index:script ? script.index : root.childCount error:error];
        if (insertion == nil)
        {
            return nil;
        }
        [lists addObject:insertion];
        return [[MacSVGEditCommandList alloc] initWithLists:lists];
    }];
    return problem ? nil : [document xmlElementForMacsvgid:[target attributeForName:@"macsvgid"].stringValue];
}

+ (NSString *)problemWithSettingAttribute:(NSString *)name value:(NSString *)value onElement:(NSXMLElement *)element
{
    NSString * animated = [element attributeForName:@"attributeName"].stringValue.lowercaseString;
    if ([animated hasSuffix:@"href"] || [animated hasPrefix:@"on"] || [element.localName isEqualToString:@"script"])
    {
        return [NSString stringWithFormat:@"<%@> elements like this one cannot be changed.", element.name];
    }
    if ([self hasControlCharacters:value])
    {
        return [NSString stringWithFormat:@"The value of %@ contains control characters.", name];
    }
    return [MCPSVGSanitizer problemWithAttributeName:name value:value elementName:element.name];
}

+ (NSString *)deleteElements:(NSArray *)elements document:(MacSVGDocument *)document
{
    if (elements.count == 0)
    {
        return @"No elements were given.";
    }
    if ([elements containsObject:document.svgXmlDocument.rootElement])
    {
        return @"The root element cannot be deleted.";
    }
    return [self changeDocument:document actionName:@"AI Delete Elements" commands:^(NSError ** error) {
        return [[MacSVGEditCommandList alloc] initWithRemovedNodes:elements error:error];
    }];
}

@end
