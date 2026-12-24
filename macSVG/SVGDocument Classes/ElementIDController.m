//
//  ElementIDController.m
//  macSVG
//

#import "ElementIDController.h"
#import <ctype.h>
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MCPDocumentEditor.h"

typedef NS_ENUM(NSInteger, ElementIDScope)
{
    ElementIDScopeSelected = 0,
    ElementIDScopeSelectedAndChildren = 1,
    ElementIDScopeAll = 2
};

typedef NS_ENUM(NSInteger, ElementIDAction)
{
    ElementIDActionAssignMissing = 0,
    ElementIDActionFixDuplicates = 1,
    ElementIDActionReplaceAll = 2
};

@interface ElementIDController ()

@property (strong) NSPanel * sheetPanel;
@property (strong) NSPopUpButton * scopePopUp;
@property (strong) NSPopUpButton * actionPopUp;
@property (strong) NSTextField * prefixField;
@property (strong) NSTextField * statusField;
@property (strong) NSButton * applyButton;
@property (weak) MacSVGDocumentWindowController * windowController;

@end

@implementation ElementIDController

// Sheets in progress, so that a controller lives until its sheet closes
static NSMutableSet * activeControllers = nil;

#pragma mark - id functions

static void collectElements(NSXMLElement * element, NSMutableArray * result)
{
    [result addObject:element];
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            collectElements((NSXMLElement *)child, result);
        }
    }
}

static NSString * idOfElement(NSXMLElement * element)
{
    return [element attributeForName:@"id"].stringValue ?: @"";
}

// a name made of letters and digits, to put in front of a number
static NSString * baseNameForElement(NSXMLElement * element, NSString * prefix)
{
    NSString * base = prefix;
    if (base.length == 0)
    {
        base = element.localName ?: element.name;
    }
    return base;
}

static void setIDOfElement(NSXMLElement * element, NSString * newID)
{
    NSXMLNode * idNode = [element attributeForName:@"id"];
    if (idNode != nil)
    {
        idNode.stringValue = newID;
    }
    else
    {
        [element addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:newID]];
    }
}

// the next unused id for a base name, remembering it in used
static NSString * nextUniqueID(NSString * base, NSMutableSet * used)
{
    for (NSUInteger n = 1; ; n++)
    {
        NSString * candidate = [NSString stringWithFormat:@"%@%lu", base, (unsigned long)n];
        if ([used containsObject:candidate] == NO)
        {
            [used addObject:candidate];
            return candidate;
        }
    }
}

// all elements of the document in document order
- (NSArray *)allElements
{
    return [self allElementsOfDocument:self.windowController.document];
}

- (NSArray *)allElementsOfDocument:(MacSVGDocument *)document
{
    NSMutableArray * all = [NSMutableArray array];
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    if (root != nil)
    {
        collectElements(root, all);
    }
    return all;
}

- (NSArray *)selectedElements
{
    NSMutableArray * selected = [NSMutableArray array];
    SelectedElementsManager * manager = self.windowController.svgXMLDOMSelectionManager.selectedElementsManager;
    for (NSUInteger i = 0; i < manager.selectedElementsCount; i++)
    {
        NSXMLElement * element = [manager xmlElementAtIndex:i];
        if ((element != nil) && ([selected indexOfObjectIdenticalTo:element] == NSNotFound))
        {
            [selected addObject:element];
        }
    }
    return selected;
}

- (NSArray *)elementsInScope:(ElementIDScope)scope
{
    if (scope == ElementIDScopeAll)
    {
        return [self allElements];
    }

    NSMutableArray * result = [NSMutableArray array];
    for (NSXMLElement * element in [self selectedElements])
    {
        if (scope == ElementIDScopeSelectedAndChildren)
        {
            NSMutableArray * tree = [NSMutableArray array];
            collectElements(element, tree);
            for (NSXMLElement * member in tree)
            {
                if ([result indexOfObjectIdenticalTo:member] == NSNotFound)
                {
                    [result addObject:member];
                }
            }
        }
        else if ([result indexOfObjectIdenticalTo:element] == NSNotFound)
        {
            [result addObject:element];
        }
    }
    return result;
}

// elements whose id is already held by an earlier element in the document
- (NSHashTable *)laterDuplicatesInAll:(NSArray *)all
{
    NSHashTable * duplicates = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    NSMutableSet * seen = [NSMutableSet set];
    for (NSXMLElement * element in all)
    {
        NSString * identifier = idOfElement(element);
        if (identifier.length > 0)
        {
            if ([seen containsObject:identifier])
            {
                [duplicates addObject:element];
            }
            [seen addObject:identifier];
        }
    }
    return duplicates;
}

// Changes the id attributes of the elements in scope, as one Undo step.  Returns how many were changed.
- (NSUInteger)applyAction:(ElementIDAction)action toElements:(NSArray *)scoped prefix:(NSString *)prefix
        actionName:(NSString *)actionName
{
    __block NSUInteger count = 0;
    NSString * problem = [MCPDocumentEditor changeDocument:self.windowController.document actionName:actionName
            inCopy:^NSString *(MacSVGDocument * copy) {
        count = [self applyAction:action toElements:[copy xmlElementsWithSameMacsvgids:scoped] prefix:prefix document:copy];
        return nil;
    }];
    if (problem != nil)
    {
        NSBeep();
        return 0;
    }
    return count;
}

- (NSUInteger)applyAction:(ElementIDAction)action toElements:(NSArray *)scoped prefix:(NSString *)prefix
        document:(MacSVGDocument *)document
{
    NSArray * all = [self allElementsOfDocument:document];
    NSHashTable * laterDuplicates = [self laterDuplicatesInAll:all];

    // ids that must not be reused: everything in the document, minus those about to be replaced
    NSMutableSet * used = [NSMutableSet set];
    for (NSXMLElement * element in all)
    {
        NSString * identifier = idOfElement(element);
        if (identifier.length > 0)
        {
            [used addObject:identifier];
        }
    }

    NSMutableArray * targets = [NSMutableArray array];
    for (NSXMLElement * element in scoped)
    {
        BOOL missing = (idOfElement(element).length == 0);
        switch (action)
        {
            case ElementIDActionAssignMissing:
                if (missing) [targets addObject:element];
                break;
            case ElementIDActionFixDuplicates:
                if ([laterDuplicates containsObject:element]) [targets addObject:element];
                break;
            case ElementIDActionReplaceAll:
                [targets addObject:element];
                break;
        }
    }

    NSMutableDictionary * renamed = [NSMutableDictionary dictionary];   // old id -> new id
    if (action == ElementIDActionReplaceAll)
    {
        // the old ids are free to reuse, once everything has been renamed
        for (NSXMLElement * element in targets)
        {
            NSString * old = idOfElement(element);
            if (old.length > 0)
            {
                [used removeObject:old];
            }
        }
        // keep ids held by elements that stay as they are
        for (NSXMLElement * element in all)
        {
            if ([targets indexOfObjectIdenticalTo:element] == NSNotFound)
            {
                NSString * identifier = idOfElement(element);
                if (identifier.length > 0)
                {
                    [used addObject:identifier];
                }
            }
        }
    }

    for (NSXMLElement * element in targets)
    {
        NSString * old = idOfElement(element);
        NSString * newID = nextUniqueID(baseNameForElement(element, prefix), used);
        setIDOfElement(element, newID);
        if ((old.length > 0) && (action == ElementIDActionReplaceAll) && (renamed[old] == nil))
        {
            renamed[old] = newID;
        }
    }

    if (renamed.count > 0)
    {
        [self updateReferencesForRenamedIDs:renamed inElements:all];
    }

    return targets.count;
}

// Points url(#old), href="#old" and begin/end="old.end" at the new ids, in one pass so that
// an id handed on to another element is not renamed twice
- (void)updateReferencesForRenamedIDs:(NSDictionary *)renamed inElements:(NSArray *)all
{
    NSRegularExpression * urlExpression = [NSRegularExpression regularExpressionWithPattern:
            @"url\\(\\s*(['\"]?)#([^)\\s'\"]+)" options:0 error:NULL];
    NSRegularExpression * syncExpression = [NSRegularExpression regularExpressionWithPattern:
            @"(^|;)(\\s*)([^\\s;.+\\-][^\\s;.+]*)\\.(begin|end|click|mouse|focus|repeat)" options:0 error:NULL];

    for (NSXMLElement * element in all)
    {
        for (NSXMLNode * attribute in element.attributes)
        {
            NSString * name = attribute.name;
            if ([name isEqualToString:@"id"] || [name isEqualToString:@"macsvgid"])
            {
                continue;
            }

            NSString * value = attribute.stringValue;
            if (value.length == 0)
            {
                continue;
            }
            NSString * updated = value;

            // reference through a link
            if ([name isEqualToString:@"href"] || [name isEqualToString:@"xlink:href"])
            {
                NSString * trimmed = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                if ([trimmed hasPrefix:@"#"] && (renamed[[trimmed substringFromIndex:1]] != nil))
                {
                    updated = [@"#" stringByAppendingString:renamed[[trimmed substringFromIndex:1]]];
                }
            }

            // url(#id) in any attribute or style
            if ([updated containsString:@"url("])
            {
                NSMutableString * work = [updated mutableCopy];
                NSArray * matches = [urlExpression matchesInString:work options:0 range:NSMakeRange(0, work.length)];
                for (NSTextCheckingResult * match in [matches reverseObjectEnumerator])
                {
                    NSRange idRange = [match rangeAtIndex:2];
                    NSString * replacement = renamed[[work substringWithRange:idRange]];
                    if (replacement != nil)
                    {
                        [work replaceCharactersInRange:idRange withString:replacement];
                    }
                }
                updated = work;
            }

            // animation timing that refers to another element
            if (([name isEqualToString:@"begin"] || [name isEqualToString:@"end"]) && [updated containsString:@"."])
            {
                NSMutableString * work = [updated mutableCopy];
                NSArray * matches = [syncExpression matchesInString:work options:0 range:NSMakeRange(0, work.length)];
                for (NSTextCheckingResult * match in [matches reverseObjectEnumerator])
                {
                    NSRange idRange = [match rangeAtIndex:3];
                    NSString * replacement = renamed[[work substringWithRange:idRange]];
                    if (replacement != nil)
                    {
                        [work replaceCharactersInRange:idRange withString:replacement];
                    }
                }
                updated = work;
            }

            if ([updated isEqualToString:value] == NO)
            {
                attribute.stringValue = updated;
            }
        }
    }
}

+ (NSUInteger)assignMissingIDsToElements:(NSArray<NSXMLElement *> *)elements
        windowController:(MacSVGDocumentWindowController *)windowController
{
    MacSVGDocument * document = windowController.document;
    if ((document == nil) || (elements.count == 0))
    {
        return 0;
    }

    ElementIDController * controller = [[ElementIDController alloc] init];
    controller.windowController = windowController;

    return [controller applyAction:ElementIDActionAssignMissing toElements:elements prefix:@"" actionName:@"Assign ID"];
}

#pragma mark - sheet

- (NSTextField *)labelWithText:(NSString *)text
{
    NSTextField * label = [NSTextField labelWithString:text];
    label.alignment = NSTextAlignmentRight;
    return label;
}

- (void)buildSheet
{
    self.scopePopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.scopePopUp addItemsWithTitles:@[@"Selected elements",
            @"Selected elements and everything inside them",
            @"All elements in the document"]];
    self.scopePopUp.target = self;
    self.scopePopUp.action = @selector(optionsChanged:);

    self.actionPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.actionPopUp addItemsWithTitles:@[@"Assign ids to elements that have none",
            @"Rename duplicate ids (the first one keeps its id)",
            @"Replace every id with a new one (updates references)"]];
    self.actionPopUp.target = self;
    self.actionPopUp.action = @selector(optionsChanged:);

    self.prefixField = [NSTextField textFieldWithString:@""];
    self.prefixField.placeholderString = @"Blank: use the element name, such as rect1";
    [self.prefixField.widthAnchor constraintEqualToConstant:300].active = YES;

    self.statusField = [NSTextField wrappingLabelWithString:@""];
    self.statusField.textColor = NSColor.secondaryLabelColor;
    [self.statusField.widthAnchor constraintEqualToConstant:420].active = YES;

    NSGridView * grid = [NSGridView gridViewWithViews:@[
        @[[self labelWithText:@"Apply to:"], self.scopePopUp],
        @[[self labelWithText:@"Action:"], self.actionPopUp],
        @[[self labelWithText:@"Name prefix:"], self.prefixField],
    ]];
    grid.rowSpacing = 10;
    grid.columnSpacing = 8;

    NSButton * cancel = [NSButton buttonWithTitle:@"Cancel" target:self action:@selector(cancelAction:)];
    cancel.keyEquivalent = @"\033";
    self.applyButton = [NSButton buttonWithTitle:@"Apply" target:self action:@selector(applyButtonAction:)];
    self.applyButton.keyEquivalent = @"\r";

    NSView * spacer = [[NSView alloc] initWithFrame:NSZeroRect];
    [spacer setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView * buttons = [NSStackView stackViewWithViews:@[spacer, cancel, self.applyButton]];
    buttons.spacing = 12;

    NSTextField * title = [NSTextField labelWithString:@"Element ID Tools"];
    title.font = [NSFont boldSystemFontOfSize:15];

    NSStackView * stack = [NSStackView stackViewWithViews:@[title, grid, self.statusField, buttons]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 14;
    stack.edgeInsets = NSEdgeInsetsMake(20, 20, 20, 20);
    [stack setCustomSpacing:18 afterView:self.statusField];
    // keep the buttons row as wide as the sheet's content, so Apply sits at the right margin
    [buttons.trailingAnchor constraintEqualToAnchor:stack.trailingAnchor constant:-20].active = YES;
    [buttons.widthAnchor constraintGreaterThanOrEqualToAnchor:grid.widthAnchor].active = YES;

    self.sheetPanel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 480, 260)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    self.sheetPanel.contentView = stack;
    [self.sheetPanel setContentSize:stack.fittingSize];
}

- (ElementIDScope)currentScope
{
    return (ElementIDScope)self.scopePopUp.indexOfSelectedItem;
}

- (ElementIDAction)currentAction
{
    return (ElementIDAction)self.actionPopUp.indexOfSelectedItem;
}

- (void)optionsChanged:(id)sender
{
    // a prefix is used only when new ids are made up
    [self updateStatus];
}

- (void)updateStatus
{
    NSArray * all = [self allElements];
    NSHashTable * laterDuplicates = [self laterDuplicatesInAll:all];
    NSArray * scoped = [self elementsInScope:[self currentScope]];

    NSUInteger missing = 0;
    NSUInteger duplicates = 0;
    for (NSXMLElement * element in scoped)
    {
        if (idOfElement(element).length == 0) missing++;
        if ([laterDuplicates containsObject:element]) duplicates++;
    }

    NSUInteger changes = 0;
    switch ([self currentAction])
    {
        case ElementIDActionAssignMissing: changes = missing; break;
        case ElementIDActionFixDuplicates: changes = duplicates; break;
        case ElementIDActionReplaceAll: changes = scoped.count; break;
    }

    NSString * text = [NSString stringWithFormat:
            @"%lu element%@ in scope: %lu without an id, %lu with a duplicate id.\n%lu id%@ will be changed.",
            (unsigned long)scoped.count, (scoped.count == 1) ? @"" : @"s",
            (unsigned long)missing, (unsigned long)duplicates,
            (unsigned long)changes, (changes == 1) ? @"" : @"s"];
    if ((scoped.count == 0) && ([self currentScope] != ElementIDScopeAll))
    {
        text = @"No elements are selected. Select elements first, or choose all elements in the document.";
    }
    self.statusField.stringValue = text;
    self.applyButton.enabled = (changes > 0);
}

- (void)cancelAction:(id)sender
{
    [self.windowController.window endSheet:self.sheetPanel returnCode:NSModalResponseCancel];
}

- (void)applyButtonAction:(id)sender
{
    NSArray * scoped = [self elementsInScope:[self currentScope]];
    ElementIDAction action = [self currentAction];
    NSString * prefix = [self.prefixField.stringValue stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    // keep to characters that make a valid xml name
    NSMutableString * cleaned = [NSMutableString string];
    for (NSUInteger i = 0; i < prefix.length; i++)
    {
        unichar c = [prefix characterAtIndex:i];
        BOOL ok = isalnum(c) || (c == '_') || (c == '-') || (c == '.' && i > 0);
        [cleaned appendString:ok ? [NSString stringWithCharacters:&c length:1] : @"_"];
    }
    if ((cleaned.length > 0) && (isdigit([cleaned characterAtIndex:0]) || ([cleaned characterAtIndex:0] == '-')))
    {
        [cleaned insertString:@"_" atIndex:0];
    }

    NSString * actionName = @[@"Assign IDs", @"Rename Duplicate IDs", @"Replace IDs"][action];
    [self.windowController.window endSheet:self.sheetPanel returnCode:NSModalResponseOK];

    [self applyAction:action toElements:scoped prefix:cleaned actionName:actionName];
}

+ (void)showSheetForWindowController:(MacSVGDocumentWindowController *)windowController
{
    if ((windowController == nil) || (windowController.window == nil) || (windowController.document == nil))
    {
        NSBeep();
        return;
    }
    if (windowController.window.attachedSheet != nil)
    {
        NSBeep();
        return;
    }

    ElementIDController * controller = [[ElementIDController alloc] init];
    controller.windowController = windowController;
    [controller buildSheet];

    if ([controller selectedElements].count == 0)
    {
        [controller.scopePopUp selectItemAtIndex:ElementIDScopeAll];
    }
    [controller updateStatus];

    if (activeControllers == nil)
    {
        activeControllers = [NSMutableSet set];
    }
    [activeControllers addObject:controller];

    [windowController.window beginSheet:controller.sheetPanel completionHandler:^(NSModalResponse returnCode) {
        [controller.sheetPanel orderOut:nil];
        [activeControllers removeObject:controller];
    }];
}

@end
