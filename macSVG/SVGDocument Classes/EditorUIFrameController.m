//
//  EditorUIFrameController.m
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "EditorUIFrameController.h"

#import "ValidAttributesController.h"
#import "AttributeEditorController.h"
#import "AttributeEditorPlugInController.h"
#import "TextEditorController.h"
#import "MacSVGAppDelegate.h"
#import "SVGDTDData.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "MacSVGPlugin/MacSVGPlugin.h"
#import "SelectedElementsManager.h"
#import "XMLAttributesTableView.h"
#import "macSVG-Swift.h"

#import <objc/message.h>

@interface EditorUIFrameController ()

@property(readwrite) BOOL isShowingChangesOfOthers;
@property(strong, readwrite) MacSVGTypingKeeper * typingKeeper;
@property(assign) BOOL typedValueWasChanged;
@property(copy) NSString * lostText;
@property(assign) BOOL isKeepingEditor;
@property(copy) void (^showSkippedEditors)(void);      // what would have replaced the kept editor

@end

@implementation EditorUIFrameController

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.elementName = NULL;
    self.attributeName = NULL;
    self.editorContext = NULL;
    self.editorPanelsArray = NULL;
    self.currentEditorKind = NULL;
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init 
{
    if ((self = [super init])) 
    {
        self.typingKeeper = [[MacSVGTypingKeeper alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(fieldDidEndEditing:)
                name:NSControlTextDidEndEditingNotification object:nil];
    }
    return self;
}

//==================================================================================
//	connectToObjects:
//==================================================================================

- (void)connectToObjects:(MacSVGDocumentObjects *)objects
{
    self.macSVGDocumentWindowController = objects.windowController;
    self.xmlAttributesTableController = objects.xmlAttributesTableController;
    self.elementEditorPlugInController = objects.elementEditorPlugInController;
    self.attributeEditorPlugInController = objects.attributeEditorPlugInController;
    self.attributeEditorController = objects.attributeEditorController;
    self.textEditorController = objects.textEditorController;
    self.validAttributesController = objects.validAttributesController;
}

//==================================================================================
//	connectToPane:
//==================================================================================

- (void)connectToPane:(MacSVGAttributesPaneController *)pane
{
    self.editorArea = pane.editorArea;
    __weak EditorUIFrameController * weakSelf = self;
    self.editorArea.editorWasChosen = ^{
        [weakSelf loadChosenEditor];
    };

    [self.elementEditorPlugInController connectToPane:pane];
    [self.attributeEditorPlugInController connectToPane:pane];
    [self.attributeEditorController connectToPane:pane];
    [self.textEditorController connectToPane:pane];
    [self.validAttributesController connectToPane:pane];

    self.currentEditorKind = @"main";

    self.editorPanelsArray = [NSMutableArray array];
    
    [self buildEditorPanelsArrayForContext:@"disable"];
}

//==================================================================================
//	currentPlugin
//==================================================================================

- (MacSVGPlugin *)currentPlugin
{
    MacSVGPlugin * currentPlugin = NULL;
    
    if (self.editorArea.isShowingEditor)
    {
        if ([_currentEditorKind isEqualToString:@"attribute"] == YES)
        {
            currentPlugin = self.attributeEditorPlugInController.currentPlugin;
        }
        else if ([_currentEditorKind isEqualToString:@"element"] == YES)
        {
            currentPlugin = self.elementEditorPlugInController.currentPlugin;
        }
    }

    return currentPlugin;
}

//==================================================================================
//	setElementEditorPlugInView
//==================================================================================

- (void)setElementEditorPlugInView:(NSString *)elementEditorPlugInName
{
    NSXMLElement * selectedXMLElement = NULL;
    
    selectedXMLElement = self.xmlAttributesTableController.xmlElementForAttributesTable;

    [self.editorArea selectItemWithTitle:elementEditorPlugInName];
    [self.elementEditorPlugInController loadElementEditorPlugIn:elementEditorPlugInName];

    [self.elementEditorPlugInController setEnabled:YES];
    [self.attributeEditorPlugInController setEnabled:NO];
    [self.attributeEditorController setEnabled:NO];
    [self.textEditorController setEnabled:NO];
    [self.validAttributesController setEnabled:NO];

    NSDisableScreenUpdates();

    NSScrollView * scrollView = self.elementEditorPlugInController.pluginHostScrollView;
    NSView * documentView = scrollView.documentView;
    NSView * contentView = scrollView.contentView;  // the NSClipView inside NSScrollView
    
    NSRect scrollViewFrame = scrollView.frame;
    NSRect scrollViewBounds = scrollView.bounds;
    NSRect documentViewFrame = documentView.frame;
    NSRect documentViewBounds = documentView.bounds;
    NSRect contentViewFrame = contentView.frame;
    NSRect contentViewBounds = contentView.bounds;
    
    #pragma unused(scrollViewFrame)
    #pragma unused(scrollViewBounds)
    #pragma unused(documentViewFrame)
    #pragma unused(documentViewBounds)
    #pragma unused(contentViewFrame)
    #pragma unused(contentViewBounds)
 
    //newScrollOrigin = NSMakePoint(0.0f, documentViewFrame.size.height);
 
    //[[scrollView documentView] scrollPoint:newScrollOrigin];

    [scrollView scrollPoint:NSZeroPoint];
    NSEnableScreenUpdates();

    [self.attributeEditorController reloadData];
    [self.textEditorController reloadData];
}

//==================================================================================
//	setAttributeEditorPlugInView
//==================================================================================

- (void)setAttributeEditorPlugInView:(NSString *)attributeEditorPlugInName
{
    NSXMLElement * selectedXMLElement = NULL;
    
    selectedXMLElement = self.xmlAttributesTableController.xmlElementForAttributesTable;

    [self.editorArea selectItemWithTitle:attributeEditorPlugInName];
    [self.attributeEditorPlugInController loadAttributeEditorPlugIn:attributeEditorPlugInName];

    [self.elementEditorPlugInController setEnabled:NO];
    [self.attributeEditorPlugInController setEnabled:YES];
    [self.attributeEditorController setEnabled:NO];
    [self.textEditorController setEnabled:NO];
    [self.validAttributesController setEnabled:NO];
    
    NSScrollView * scrollView = self.attributeEditorPlugInController.pluginHostScrollView;
    NSView * documentView = scrollView.documentView;
    NSView * contentView = scrollView.contentView;
    #pragma unused(documentView)
    #pragma unused(contentView)
    
    //newScrollOrigin = NSMakePoint(0.0f, documentViewFrame.size.height);
 
    //[[scrollView documentView] scrollPoint:newScrollOrigin];

    [self.attributeEditorController reloadData];
    [self.textEditorController reloadData];
}

//==================================================================================
//	setAttributeEditorView
//==================================================================================

- (void)setAttributeEditorView
{
    [self.elementEditorPlugInController setEnabled:NO];
    [self.attributeEditorPlugInController setEnabled:NO];
    [self.attributeEditorController setEnabled:YES];
    [self.textEditorController setEnabled:NO];
    [self.validAttributesController setEnabled:NO];
    
    [self.attributeEditorController reloadData];
}

//==================================================================================
//	setValidAttributesView
//==================================================================================

- (void)setValidAttributesView
{
    [self.elementEditorPlugInController setEnabled:NO];
    [self.attributeEditorPlugInController setEnabled:NO];
    [self.attributeEditorController setEnabled:NO];
    [self.textEditorController setEnabled:NO];
    [self.validAttributesController setEnabled:YES];    

    [self.attributeEditorController reloadData];
    [self.textEditorController reloadData];
}

//==================================================================================
//	setTextEditorView
//==================================================================================

- (void)setTextEditorView
{
    [self.elementEditorPlugInController setEnabled:NO];
    [self.attributeEditorPlugInController setEnabled:NO];
    [self.attributeEditorController setEnabled:NO];
    [self.textEditorController setEnabled:YES];
    [self.validAttributesController setEnabled:NO];
    
    [self.textEditorController reloadData];
    [self.attributeEditorController reloadData];
}

//==================================================================================
//	setEmptyView
//==================================================================================

- (void)setEmptyView
{
    [self.elementEditorPlugInController setEnabled:NO];
    [self.attributeEditorPlugInController setEnabled:NO];
    [self.attributeEditorController setEnabled:NO];
    [self.textEditorController setEnabled:NO];
    [self.validAttributesController setEnabled:NO];
    
    [self.textEditorController reloadData];
    [self.attributeEditorController reloadData];
}

//==================================================================================
//	reloadData
//==================================================================================

- (void)reloadData
{
}

//==================================================================================
//	showChangesOfOthers:
//==================================================================================

- (void)keepEditorDuringChanges:(NS_NOESCAPE void (^)(void))changes
{
    NSXMLElement * element = self.xmlAttributesTableController.xmlElementForAttributesTable;
    NSString * title = self.editorArea.titleOfSelectedItem;
    NSString * kind = self.currentEditorKind;
    NSString * attributeName = [self.editorContext isEqualToString:@"attribute"] ? self.attributeName : @"";
    if (self.isKeepingEditor || element == nil || title.length == 0)
    {
        changes();
        return;
    }
    
    self.showSkippedEditors = nil;
    self.isKeepingEditor = YES;
    changes();
    self.isKeepingEditor = NO;
    
    void (^showSkippedEditors)(void) = self.showSkippedEditors;
    self.showSkippedEditors = nil;
    if (showSkippedEditors == nil)
    {
        return;
    }
    if (self.xmlAttributesTableController.xmlElementForAttributesTable != element ||
            (attributeName.length > 0 && [element attributeForName:attributeName] == nil))
    {
        showSkippedEditors();
        return;
    }
    
    if (attributeName.length > 0)
    {
        // An edit in the editor can have deselected the row, and the editor needs it
        [self.xmlAttributesTableController selectRowOfShownAttribute:attributeName];
    }
    MacSVGPlugin * plugin = [kind isEqualToString:@"attribute"] ? self.attributeEditorPlugInController.currentPlugin :
            [kind isEqualToString:@"element"] ? self.elementEditorPlugInController.currentPlugin : nil;
    SEL update = @selector(attributesDidChange);
    if (plugin == nil || [plugin methodForSelector:update] == [NSClassFromString(@"MacSVGPlugin") instanceMethodForSelector:update])
    {
        [self setCurrentEditor:title kind:kind];        // it does not update itself
    }
}

- (NSString *)macsvgidInTable
{
    return [self.xmlAttributesTableController.xmlElementForAttributesTable attributeForName:@"macsvgid"].stringValue;
}

- (void)showChangesOfOthers:(NS_NOESCAPE void (^)(void))show
{
    [self showChangesBy:@"Someone else" changes:show];
}

- (void)showChangesBy:(NSString *)who changes:(NS_NOESCAPE void (^)(void))show
{
    if (self.isShowingChangesOfOthers)
    {
        show();
        return;
    }
    
    NSString * macsvgid = [self macsvgidInTable];
    MacSVGTyping * typing = [self.typingKeeper typingInWindow:self.macSVGDocumentWindowController.window];
    NSString * textInPanel = self.textEditorController.typedText ?: self.attributeEditorController.typedText;
    
    self.typedValueWasChanged = NO;
    self.lostText = nil;
    self.isShowingChangesOfOthers = YES;
    show();
    self.isShowingChangesOfOthers = NO;
    
    if (macsvgid != nil && [macsvgid isEqualToString:[self macsvgidInTable]] == NO)
    {
        NSString * typedText = (typing.hasTypedText && typing.isUntouched == NO) ? typing.text : textInPanel;
        if (typedText != nil)
        {
            [self.editorArea showNotice:[who stringByAppendingString:@" deleted the element that you were editing."] typedText:typedText];
        }
        return;
    }
    
    if (self.lostText != nil)
    {
        [self.editorArea showNotice:[who stringByAppendingString:@" deleted the attribute that you were editing."] typedText:self.lostText];
        return;
    }
    
    // The attributes table has kept its own fields
    if (typing != nil && [typing.field isDescendantOf:self.xmlAttributesTableController.xmlAttributesTableView] == NO)
    {
        MacSVGTypingResult result = [self.typingKeeper restoreTyping:typing];
        if (result == MacSVGTypingResultLost)
        {
            [self.editorArea showNotice:[who stringByAppendingString:@" changed this list, so what you typed has no place anymore."] typedText:typing.text];
            return;
        }
        if (result == MacSVGTypingResultValueChanged)
        {
            self.typedValueWasChanged = YES;
        }
    }
    if (self.typedValueWasChanged)
    {
        [self.editorArea showNotice:[who stringByAppendingString:@" changed this value too. What you typed replaces it when you apply it."] typedText:nil];
    }
}

// The typed value is applied or given up now
- (void)fieldDidEndEditing:(NSNotification *)notification
{
    NSWindow * window = ((NSView *)notification.object).window;
    NSWindow * documentWindow = self.macSVGDocumentWindowController.window;
    if (documentWindow != nil && (window == documentWindow || window.parentWindow == documentWindow))
    {
        [self.editorArea hideNoticeAboutValue];
    }
}

- (void)didKeepTypedValue
{
    self.typedValueWasChanged = YES;
}

- (void)didLoseTypedText:(NSString *)typedText
{
    self.lostText = typedText;
}

//==================================================================================
//	removeTypingFromUndoInTextView:
//==================================================================================

// Undo of typing raises an exception if the text view has another text by then
- (void)removeTypingFromUndoInTextView:(NSTextView *)textView
{
    [textView breakUndoCoalescing];

    // The text view has no undo manager while it is not in the window
    NSUndoManager * undoManager = self.macSVGDocumentWindowController.window.undoManager;
    if (undoManager.isUndoing || undoManager.isRedoing)
    {
        // canUndo would stay YES with nothing to undo
        dispatch_async(dispatch_get_main_queue(), ^{
            [undoManager removeAllActionsWithTarget:textView.textStorage];
        });
        return;
    }
    [undoManager removeAllActionsWithTarget:textView.textStorage];
}

//==================================================================================
//	loadChosenEditor
//==================================================================================

- (void)loadChosenEditor
{
    NSInteger selectedItemIndex = self.editorArea.indexOfSelectedItem;
    
    NSDictionary * selectedItemDictionary = (self.editorPanelsArray)[selectedItemIndex];

    NSString * selectedItemTitle = selectedItemDictionary[@"title"];
    NSString * selectedItemKind = selectedItemDictionary[@"kind"];
    
    [self loadEditor:selectedItemTitle kind:selectedItemKind];

    [self reloadData];
}

//==================================================================================
//	handlePluginEvent
//==================================================================================

- (void) handlePluginEvent:(DOMEvent *)event
{
    if (self.macSVGDocumentWindowController.editorState.isViewOnly)
    {
        return;     // no editor is shown
    }

    //NSString * eventType = objc_msgSend(event, sel_getUid("type"));
    //#pragma unused(eventType)

    NSInteger currentEditorIndex = self.editorArea.indexOfSelectedItem;
    NSDictionary * currentEditorSelectionDictionary = (self.editorPanelsArray)[currentEditorIndex];
    
    NSString * currentEditorKind = currentEditorSelectionDictionary[@"kind"];

    if ([currentEditorKind isEqualToString:@"element"] == YES)
    {
        [self.elementEditorPlugInController handlePluginEvent:event];
    }
    else if ([currentEditorKind isEqualToString:@"attribute"] == YES)
    {
        [self.attributeEditorPlugInController handlePluginEvent:event];
    }
}

//==================================================================================
//	contextMenuItemsForPlugin
//==================================================================================

- (NSMutableArray *) contextMenuItemsForPlugin
{
    NSMutableArray * result = [NSMutableArray array];

    NSInteger currentEditorIndex = self.editorArea.indexOfSelectedItem;
    NSDictionary * currentEditorSelectionDictionary = (self.editorPanelsArray)[currentEditorIndex];
    
    NSString * currentEditorKind = currentEditorSelectionDictionary[@"kind"];

    if ([currentEditorKind isEqualToString:@"element"] == YES)
    {
        result = [self.elementEditorPlugInController contextMenuItemsForPlugin];
    }
    else if ([currentEditorKind isEqualToString:@"attribute"] == YES)
    {
        result = [self.attributeEditorPlugInController contextMenuItemsForPlugin];
    }
    
    return result;
}

//==================================================================================
//	setCurrentEditor
//==================================================================================

- (void) setCurrentEditor:(NSString *)newCurrentEditor kind:(NSString *)editorKind
{
    [self loadEditor:newCurrentEditor kind:editorKind];
    
    [self reloadData];
}

//==================================================================================
//	loadEditor:kind:
//==================================================================================

- (void)loadEditor:(NSString *)newCurrentEditor kind:(NSString *)editorKind
{
    if (self.macSVGDocumentWindowController.editorState.isViewOnly)
    {
        editorKind = @"disable";
    }

    self.macSVGDocumentWindowController.editorState.attributeHelpEnabled = NO;

    NSString * currentEditor = self.editorArea.titleOfSelectedItem;

    if ([currentEditor isEqualToString:newCurrentEditor] == NO)
    {
        [self.editorArea selectItemWithTitle:newCurrentEditor];
    }
    
    if ([editorKind isEqualToString:@"main"] == YES)
    {
        self.currentEditorKind = @"main";
        if ([newCurrentEditor isEqualToString:@"Attribute Editor"] == YES)
        {
            [self setAttributeEditorView];
        }
        else if ([newCurrentEditor isEqualToString:@"Text Content Editor"] == YES)
        {
            [self setTextEditorView];
        }
        else if ([newCurrentEditor isEqualToString:@"Valid Attributes"] == YES)
        {
            [self setValidAttributesView];

            self.macSVGDocumentWindowController.editorState.attributeHelpEnabled = YES;
        }
    }
    else if ([editorKind isEqualToString:@"element"] == YES)
    {
        self.currentEditorKind = @"element";
        [self setElementEditorPlugInView:newCurrentEditor];
    }
    else if ([editorKind isEqualToString:@"attribute"] == YES)
    {
        self.currentEditorKind = @"attribute";
        [self setAttributeEditorPlugInView:newCurrentEditor];
    }
    else if ([editorKind isEqualToString:@"disable"] == YES)
    {
        self.currentEditorKind = @"main";
        [self setEmptyView];
    }
    else
    {
        self.currentEditorKind = @"main";
        [self.editorArea setItemTitles:@[] enabled:NO];
        [self setEmptyView];
    }
    
    NSInteger selectedRow = (self.macSVGDocumentWindowController.xmlAttributesTableController.xmlAttributesTableView).selectedRow;
    if (selectedRow >= 0)
    {
        self.macSVGDocumentWindowController.editorState.attributeHelpEnabled = YES;
    }
}

//==================================================================================
//	buildEditorPanelsArrayForContext
//==================================================================================

- (void)buildEditorPanelsArrayForContext:(NSString *)context
{
    [self.editorPanelsArray removeAllObjects];

    if ([context isEqualToString:@"disable"])
    {
        NSMutableDictionary * validAttributesEditorItemDictionary =
                [NSMutableDictionary dictionaryWithObjectsAndKeys:
                @"No Element Selected", @"title",
                @"disable", @"kind",
                nil];
        [self.editorPanelsArray addObject:validAttributesEditorItemDictionary];
    }
    else
    {
        NSMutableDictionary * validAttributesEditorItemDictionary =
                [NSMutableDictionary dictionaryWithObjectsAndKeys:
                @"Valid Attributes", @"title",
                @"main", @"kind",
                nil];
        [self.editorPanelsArray addObject:validAttributesEditorItemDictionary];

        if ([context isEqualToString:@"attribute"] == YES)
        {
            NSMutableDictionary * attributeEditorItemDictionary =
                    [NSMutableDictionary dictionaryWithObjectsAndKeys:
                    @"Attribute Editor", @"title",
                    @"main", @"kind",
                    nil];
            [self.editorPanelsArray addObject:attributeEditorItemDictionary];
        }

        NSMutableDictionary * textContentEditorItemDictionary =
                [NSMutableDictionary dictionaryWithObjectsAndKeys:
                @"Text Content Editor", @"title",
                @"main", @"kind",
                nil];
        [self.editorPanelsArray addObject:textContentEditorItemDictionary];
    }
    
    [self buildEditorPanelsMenu];
}

//==================================================================================
//	addEditorPanelItemWithTitle:kind:
//==================================================================================

- (void)addEditorPanelItemWithTitle:(NSString *)titleString kind:(NSString *)kindString
{
    // Check for an existing entry for this panel
    BOOL existingPanelFound = NO;
    for (NSDictionary * existingEditorPanelItemDictionary in self.editorPanelsArray)
    {
        NSString * existingTitleString = [existingEditorPanelItemDictionary objectForKey:@"title"];
        
        if ([existingTitleString isEqualToString:titleString] == YES)
        {
            existingPanelFound = YES;
            break;
        }
    }

    if (existingPanelFound == NO)
    {
        NSMutableDictionary * editorPanelItemDictionary =
                [NSMutableDictionary dictionaryWithObjectsAndKeys:
                titleString, @"title",
                kindString, @"kind",
                nil];
        [self.editorPanelsArray addObject:editorPanelItemDictionary];
    }
    
    //[self buildEditorPanelsMenu];
}

//==================================================================================
//	buildEditorPanelsMenu
//==================================================================================

- (void)buildEditorPanelsMenu
{
    // the only item that cannot be chosen says that nothing is selected, and is alone in the menu
    BOOL isDisabled = [self.editorPanelsArray.firstObject[@"kind"] isEqualToString:@"disable"];
    [self.editorArea setItemTitles:[self.editorPanelsArray valueForKey:@"title"] enabled:!isDisabled];
}

//==================================================================================
//	setValidEditorsForXMLNode:elementName:attributeName:context:
//==================================================================================

- (void) setValidEditorsForXMLNode:(NSXMLNode *)node
        elementName:(NSString *)aElementName
        attributeName:(NSString *)aAttributeName context:(NSString *)aContext;
{
    //NSLog(@"setValidEditorsForXMLNode:%@ elementName:%@ attributeName:%@ context:%@", node, aElementName, aAttributeName, aContext);
    
    if (self.isKeepingEditor)
    {
        __weak EditorUIFrameController * weakSelf = self;
        self.showSkippedEditors = ^{
            [weakSelf setValidEditorsForXMLNode:node elementName:aElementName attributeName:aAttributeName context:aContext];
        };
        return;
    }
    
    BOOL disableEditors = self.macSVGDocumentWindowController.editorState.isViewOnly;
    
    [self.editorArea hideNoticeAboutValue];
    
    if (node == NULL)
    {
        if (aElementName == NULL)
        {
            disableEditors = YES;
        }
        else
        {
            if (aElementName.length == 0)
            {
                disableEditors = YES;
            }
        }
    }
    
    NSString * validContext = aContext;
    if ([validContext isEqualToString:@"attribute"] == YES)
    {
        if (aAttributeName.length == 0)
        {
            validContext = @"element";
        }
    }
    
    if (disableEditors == YES)
    {
        [self buildEditorPanelsArrayForContext:@"disable"];
        [self setEmptyView];
    }
    else
    {
        [self buildEditorPanelsArrayForContext:validContext];
        
        NSXMLElement * selectedElement = NULL;
        if (node.kind == NSXMLElementKind)
        {
            selectedElement = (NSXMLElement *)node;
        }
        else
        {
            NSXMLNode * nodeParent = node.parent;
            if (nodeParent.kind == NSXMLElementKind)
            {
                selectedElement = (NSXMLElement *)nodeParent;
            }
        }

        self.elementName = aElementName;
        self.attributeName = aAttributeName;
        self.editorContext = validContext;
        
        if (aElementName == NULL)
        {
            NSLog(@"setValidEditorsForXMLNode:elementName:attributeName:context aElementName=NULL");
            self.elementName = @"";
        }
        
        if (aAttributeName == NULL)
        {
            self.attributeName = @"";
        }
        
        if ([self.elementName isEqualToString:@""] == YES)
        {
            if ([self.attributeName isEqualToString:@""] == YES)
            {
                // probably a newly-created element, check selected elements array
                SelectedElementsManager * selectedElementsManager =
                        self.macSVGDocumentWindowController.svgXMLDOMSelectionManager.selectedElementsManager;
                NSUInteger selectedItemsCount =
                        [selectedElementsManager selectedElementsCount];
                if (selectedItemsCount > 0)
                {
                    NSXMLElement * selectedXMLElement = [selectedElementsManager xmlElementAtIndex:0];
                    self.elementName = selectedXMLElement.name;
                }
                else
                {
                    NSLog(@"setValidEditorsForXMLNode:elementName:attributeName:context elementName='', attributeName=''");
                }
            }
        }
        
        NSMutableArray * pluginsArray = self.macSVGDocumentWindowController.pluginsArray;
        
        NSString * newCurrentEditor = NULL;
        NSString * newCurrentEditorKind = NULL;
        
        NSInteger bestEditorPriority = -1000;
        NSString * bestEditorName = @"";
        NSString * bestEditorKind = @"";

        if ([self.editorContext isEqualToString:@"tool"] == YES)
        {
            if ([self.elementName isEqualToString:@"plugin"] == YES)
            {
                NSLog(@"setValidEditorsForXMLNode:elementName:attributeName:context self.editorContext='tool' self.elementName='plugin'");
                newCurrentEditor = self.editorArea.titleOfSelectedItem;
                newCurrentEditorKind = self.currentEditorKind;
                bestEditorName = newCurrentEditor;
                [self addEditorPanelItemWithTitle:newCurrentEditor kind:newCurrentEditorKind];
            }
            else if ([self.elementName isEqualToString:@""] == YES)
            {
                NSLog(@"setValidEditorsForXMLNode:elementName:attributeName:context self.editorContext='tool' self.elementName=''");
                newCurrentEditor = self.editorArea.titleOfSelectedItem;
                newCurrentEditorKind = self.currentEditorKind;

                for (MacSVGPlugin * macSVGPlugin in pluginsArray)
                {
                    NSString * elementEditorLabel = [macSVGPlugin isEditorForElement:selectedElement elementName:self.elementName];
                            
                    if (elementEditorLabel != NULL)
                    {
                        // found a match for element tag name
                        newCurrentEditor = elementEditorLabel;
                        newCurrentEditorKind = @"element";
                        [self addEditorPanelItemWithTitle:newCurrentEditor kind:newCurrentEditorKind];
                        NSInteger editorPriority = [macSVGPlugin editorPriority:selectedElement context:@"tool"];
                        if (editorPriority > bestEditorPriority)
                        {
                            bestEditorName = newCurrentEditor;
                            bestEditorKind = newCurrentEditorKind;
                            bestEditorPriority = editorPriority;
                        }
                    }
                }
            }
            else
            {
                for (MacSVGPlugin * macSVGPlugin in pluginsArray)
                {
                    NSString * elementEditorLabel = [macSVGPlugin isEditorForElement:selectedElement elementName:self.elementName];
                            
                    if (elementEditorLabel != NULL)
                    {
                        // found a match for element tag name
                        newCurrentEditor = elementEditorLabel;
                        newCurrentEditorKind = @"element";
                        [self addEditorPanelItemWithTitle:newCurrentEditor kind:newCurrentEditorKind];
                        NSInteger editorPriority = [macSVGPlugin editorPriority:selectedElement context:@"tool"];
                        if (editorPriority > bestEditorPriority)
                        {
                            bestEditorName = newCurrentEditor;
                            bestEditorKind = newCurrentEditorKind;
                            bestEditorPriority = editorPriority;
                        }
                    }
                }
            }
        }
        else if ([self.editorContext isEqualToString:@"element"] == YES)
        {
            for (MacSVGPlugin * macSVGPlugin in pluginsArray)
            {
                NSString * elementEditorLabel = [macSVGPlugin isEditorForElement:selectedElement elementName:self.elementName];
                        
                if (elementEditorLabel != NULL)
                {
                    // found a match for element tag name
                    newCurrentEditor = elementEditorLabel;
                    newCurrentEditorKind = @"element";
                    [self addEditorPanelItemWithTitle:newCurrentEditor kind:newCurrentEditorKind];
                    NSInteger editorPriority = [macSVGPlugin editorPriority:selectedElement context:@"element"];
                    if (editorPriority > bestEditorPriority)
                    {
                        bestEditorName = newCurrentEditor;
                        bestEditorKind = newCurrentEditorKind;
                        bestEditorPriority = editorPriority;
                    }
                }
            }
        }
        else if ([self.editorContext isEqualToString:@"attribute"] == YES)
        {
            // first add element editors
            NSString * bestElementEditorName = bestEditorName;
            NSString * bestElementEditorKind = bestEditorKind;
            NSInteger bestElementEditorPriority = bestEditorPriority;
            
            for (MacSVGPlugin * macSVGPlugin in pluginsArray)
            {
                NSString * elementEditorLabel = [macSVGPlugin isEditorForElement:selectedElement elementName:self.elementName];
                        
                if (elementEditorLabel != NULL)
                {
                    // found a match for element tag name
                    //newCurrentEditor = @"Element Editor Plug-in";
                    newCurrentEditor = elementEditorLabel;
                    newCurrentEditorKind = @"element";
                    [self addEditorPanelItemWithTitle:newCurrentEditor kind:newCurrentEditorKind];
                    NSInteger editorPriority = [macSVGPlugin editorPriority:selectedElement context:@"attribute"];
                    if (editorPriority > bestElementEditorPriority)
                    {
                        bestElementEditorName = newCurrentEditor;
                        bestElementEditorKind = newCurrentEditorKind;
                        bestElementEditorPriority = editorPriority;
                    }
                }
            }

            // add attribute editors after element editors
            for (MacSVGPlugin * macSVGPlugin in pluginsArray)
            {
                NSString * attributeEditorLabel = [macSVGPlugin isEditorForElement:selectedElement elementName:self.elementName
                        attribute:self.attributeName];
                        
                if (attributeEditorLabel != NULL)
                {
                    // found a match
                    
                    newCurrentEditor = attributeEditorLabel;
                    newCurrentEditorKind = @"attribute";
                    [self addEditorPanelItemWithTitle:newCurrentEditor kind:newCurrentEditorKind];
                    NSInteger attributePriority = [macSVGPlugin editorPriority:selectedElement context:@"attribute"];
                    if (attributePriority > bestEditorPriority)
                    {
                        bestEditorName = newCurrentEditor;
                        bestEditorKind = newCurrentEditorKind;
                        bestEditorPriority = attributePriority;
                    }
                }
            }
            
            if (bestEditorPriority < 0)
            {
                if (bestElementEditorPriority >= 0)
                {
                    bestEditorName = bestElementEditorName;
                    bestEditorKind = bestElementEditorKind;
                    bestEditorPriority = bestElementEditorPriority;
                }
            }
            
            if (bestEditorName.length == 0)
            {
                newCurrentEditor = @"Attribute Editor";
                newCurrentEditorKind = @"main";
                if (bestEditorPriority < 0)
                {
                    bestEditorName = newCurrentEditor;
                    bestEditorKind = newCurrentEditorKind;
                    bestEditorPriority = 0;
                    [self addEditorPanelItemWithTitle:bestEditorName kind:bestEditorKind];
                }
            }
        }
        else if ([self.editorContext isEqualToString:@"text"] == YES)
        {
            newCurrentEditor = @"Text Content Editor";
            newCurrentEditorKind = @"main";
            if (bestEditorPriority < 0)
            {
                bestEditorName = newCurrentEditor;
                bestEditorKind = newCurrentEditorKind;
                bestEditorPriority = 0;
                [self addEditorPanelItemWithTitle:bestEditorName kind:bestEditorKind];
            }
        }

        [self buildEditorPanelsMenu];

        if (bestEditorName.length > 0)
        {
            [self setCurrentEditor:bestEditorName kind:bestEditorKind];
        }
        else
        {
            bestEditorName = @"Valid Attributes";
            bestEditorKind = @"main";
            [self setCurrentEditor:bestEditorName kind:bestEditorKind];
        }
        
        if ([bestEditorName isEqualToString:@""] == YES)
        {
            NSLog(@"setValidEditorsForXMLNode:elementName:attributeName:context bestEditorName=''");
        }
        
        [self.editorArea selectItemWithTitle:bestEditorName];
    }
}

@end
