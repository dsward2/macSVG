//
//  MacSVGDocumentWindowController.m
//  macSVG
//
//  Created by Douglas Ward on 7/29/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "MacSVGDocumentWindowController.h"
#import "FilterGeneratorWindowController.h"
#import "AnimationHelperWindowController.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentObjects.h"

#import "MacSVGPlugin/MacSVGPlugin.h"
#import "SVGDTDData.h"

#import "XMLOutlineController.h"
#import "XMLAttributesTableController.h"
#import "XMLAttributesTableView.h"
#import "SVGWebKitController.h"
#import "SVGElementsTableController.h"
#import "EditorUIFrameController.h"
#import "TextDocumentWindowController.h"
#import "TextDocument.h"
#import "DOMMouseEventsController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "VerticalRulerView.h"
#import "HorizontalRulerView.h"
#import "CheckeredBackgroundView.h"
#import "AnimationTimelineView.h"
#import "SynchroScrollView.h"
#import "TimelineLabelsTableViewDelegate.h"
#import "AnimationTimescaleView.h"
#import "ElementIDController.h"
#import "AnimationLoopEstimator.h"
#import "MacSVGAppDelegate.h"
#import "SelectedElementsManager.h"
#import "WebServerController.h"
#import "SVGWebView.h"
#import "SVGPathEditor.h"
#import "SVGPolylineEditor.h"
#import "SVGLineEditor.h"
#import "NetworkConnectionManager.h"
#import "NSOutlineView_Extensions.h"
#import "DOMSelectionControlsManager.h"
#import "SVGHelpManager.h"
#import "SVGtoCoreGraphicsConverter.h"
#import "SVGtoVideoConverter.h"
#import "SVGtoImagesConverter.h"
#import "macSVG-Swift.h"

#import <stdio.h>
#import <string.h>
#import <sys/socket.h>
#import <sys/sysctl.h>
#import <arpa/inet.h>
#import <ifaddrs.h>

// methods of the Transform Attribute Editor plugin used by the transform palette tool
@protocol TransformAttributeEditorControlling <NSObject>
- (NSInteger)currentTransformToolModeNumber;
- (void)selectTransformToolMode:(NSInteger)mode;
@end

@interface MacSVGDocumentWindowController () <NSTextFieldDelegate>
{
    NSButton * mcpIndicatorButton;
    id modifierKeyMonitor;      // local NSEvent monitor, switches the magnifier cursor when Option changes
}

@property (strong) MacSVGToolSettingsPopover * toolSettingsPopover;    // made when first shown
@property (strong) MacSVGExportImagesSheet * exportImagesSheet;    // while images are exported
@property (strong) NSButton * videoProportionalCheckbox;            // width and height change together
@property (strong) ProportionalLinkView * videoProportionalLinkView;
@property (assign) NSSize videoProportion;                          // the size that gives the proportion

@end

@implementation MacSVGTimeField
{
    NSString * timeBeforeEditing;
}

// the running time must not overwrite what is being typed
- (void)setStringValue:(NSString *)stringValue
{
    if (self.currentEditor == nil)
    {
        super.stringValue = stringValue;
    }
}

- (BOOL)becomeFirstResponder
{
    if (self.currentEditor == nil)
    {
        timeBeforeEditing = [self.stringValue copy];
    }
    BOOL result = [super becomeFirstResponder];
    if (result)
    {
        // after the click that started editing: offer only the number, selected, ready to be typed over
        dispatch_async(dispatch_get_main_queue(), ^{
            NSText * editor = self.currentEditor;
            double seconds = [MacSVGDocumentWindowController secondsFromTimeString:editor.string];
            if (seconds >= 0)
            {
                editor.string = [NSString stringWithFormat:@"%.2f", seconds];
            }
            [editor selectAll:nil];
        });
    }
    return result;
}

- (void)textDidEndEditing:(NSNotification *)notification
{
    [super textDidEndEditing:notification];
    super.stringValue = timeBeforeEditing ?: @"0.00";
}

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector
{
    if (commandSelector == @selector(insertNewline:) || commandSelector == @selector(cancelOperation:))
    {
        double seconds = (commandSelector == @selector(insertNewline:)) ?
                [MacSVGDocumentWindowController secondsFromTimeString:textView.string] : -1;
        [self abortEditing];
        super.stringValue = timeBeforeEditing ?: @"0.00";
        [self.window makeFirstResponder:nil];
        if (seconds >= 0 && self.commitTime != nil)
        {
            self.commitTime(seconds);
        }
        return YES;
    }
    return NO;
}

@end

@implementation MacSVGDocumentWindowController
{
    BOOL _exportingAnimatedGIF;     // the video export sheets are also used for GIFs
    __weak SVGtoVideoConverter * _videoConverter;
}

// ================================================================

- (void)dealloc 
{
    if (modifierKeyMonitor != NULL)
    {
        [NSEvent removeMonitor:modifierKeyMonitor];
        modifierKeyMonitor = NULL;
    }
    
    [self.svgWebKitController stopPeriodicTimer];
    
    self.currentTimeString = NULL;
    self.pluginsArray = NULL;
    self.menuPlugInsArray = NULL;
}

//==================================================================================
//	initWithWindow
//==================================================================================

- (instancetype)initWithWindow:(NSWindow *)window
{
    self = [super initWithWindow:window];
    if (self) {
        // Initialization code here.
        _editorState = [[MacSVGEditorState alloc] init];
        self.pluginsArray = [[NSMutableArray alloc] init];
        self.menuPlugInsArray = [[NSMutableArray alloc] init];
    }
    
    return self;
}

//==================================================================================
//	initWithWindowNibName
//==================================================================================

- (instancetype)initWithWindowNibName:(NSString *)windowNibName owner:(id)owner
{
    //self = [super initWithWindowNibName:windowNibName owner:owner];
    self = [super initWithWindowNibName:windowNibName owner:self];
    if (self)
    {
        // Add your subclass-specific initialization here.
        // If an error occurs here, send a [self release] message and return nil.
        self.pluginsArray = [[NSMutableArray alloc] init];
        self.menuPlugInsArray = [[NSMutableArray alloc] init];
        self.creatingNewElement = NO;
    }
    return self;
}

//==================================================================================
//	Editing state, kept in editorState
//==================================================================================

- (NSUInteger)currentToolMode
{
    return self.editorState.toolMode;
}

- (void)setCurrentToolMode:(NSUInteger)newToolMode
{
    BOOL isPossible = MacSVGIsViewingToolMode(newToolMode) || (self.editorState.isViewOnly == NO);
    self.editorState.toolMode = isPossible ? newToolMode : toolModeArrowCursor;
}

- (NSString *)selectedPathMode
{
    return self.editorState.pathMode;
}

- (void)setSelectedPathMode:(NSString *)newPathMode
{
    self.editorState.pathMode = newPathMode;
}

- (BOOL)animationEnabled
{
    return self.editorState.animationEnabled;
}

- (void)setAnimationEnabled:(BOOL)enabled
{
    self.editorState.animationEnabled = enabled;
    self.enableAnimationCheckbox.state = enabled ? NSControlStateValueOn : NSControlStateValueOff;
}

//==================================================================================
//	loadPlugins
//==================================================================================

- (IBAction)loadPlugins:(id)sender
{
    // Load plugins
    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;

    NSString * plugInsPath = [NSBundle mainBundle].builtInPlugInsPath;
    
    NSArray * bundlePaths = [NSBundle pathsForResourcesOfType:@"plugin"
            inDirectory:plugInsPath];
    
    //WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];

    // Build array of MacSVGPlugin modules
    for (NSString * pathToPlugin in bundlePaths) 
    {
        NSBundle * bundlePlugin = [NSBundle bundleWithPath:pathToPlugin];

        // instantiate the principal class and call the method
        Class principalClass = bundlePlugin.principalClass;
        
        id principalClassObj = [[principalClass alloc] init];
        
        MacSVGPlugin * macSVGPlugin = principalClassObj;
                
        [self.pluginsArray addObject:macSVGPlugin];

        NSMutableDictionary * elementsDictionary =
                macSVGAppDelegate.svgDtdData.elementsDictionary;
        NSMutableDictionary * elementContentsDictionary =
                macSVGAppDelegate.svgDtdData.elementContentsDictionary;
        NSOutlineView * svgXmlOutlineView = self.xmlOutlineController.xmlOutlineView;
        WebView * svgWebView = self.svgWebKitController.svgWebView;
        
        [macSVGPlugin setMacSVGDocument:self.document
                svgXmlOutlineView:svgXmlOutlineView
                svgWebView:svgWebView
                webKitInterface:macSVGAppDelegate.webKitInterface
                elementsDictionary:elementsDictionary
                elementContentsDictionary:elementContentsDictionary];
        
        if (macSVGPlugin.isMenuPlugIn == YES)
        {
            [self.menuPlugInsArray addObject:macSVGPlugin];
        }
    }

    NSMenu * mainMenu = NSApp.mainMenu;

    NSUInteger plugInsMenuIndex = [mainMenu indexOfItemWithTitle:@"Utilities"];
    NSMenuItem * plugInsMenuItem = [mainMenu itemAtIndex:plugInsMenuIndex];
    NSMenu * plugInsMenu = plugInsMenuItem.submenu;
    [plugInsMenu setAutoenablesItems:NO];
    while (plugInsMenu.numberOfItems > 5)   // keep the Utility Scripts, Filter Generator and Animation Helper items, the separator and the Plug-ins heading
    {
        [plugInsMenu removeItemAtIndex:5];
    }

    NSString * itemTitle = @"No Plug-Ins Enabled";
    NSMenuItem * pluginMenuItem = [plugInsMenu addItemWithTitle:itemTitle action:NULL keyEquivalent:@""];
    [pluginMenuItem setEnabled:NO];
}


// ================================================================

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    /*
    if ([menuItem action] == @selector(Open:))
    {
        // The delete selection item should be disabled if nothing is selected.
        if ([[self selectedNodes] count] > 0)
        {
            return YES;
        }
        else
        {
            return NO;
        }
    }
    */
    
    //NSLog(@"macSVGDocument validateMenuItem %@", menuItem);
    
    return YES;
}

// ================================================================

- (BOOL)validateUserInterfaceItem:(id <NSValidatedUserInterfaceItem>)anItem
{
    /*
    if ([menuItem action] == @selector(Open:))
    {
        // The delete selection item should be disabled if nothing is selected.
        if ([[self selectedNodes] count] > 0)
        {
            return YES;
        }
        else
        {
            return NO;
        }
    }
    */
    return YES;
}

//==================================================================================
//	windowDidResignKey:
//==================================================================================

- (void)windowDidResignKey:(NSNotification *)notification
{
    //NSWindow * aWindow = [notification object];
    //NSLog(@"MacSVGDocumentWindowController - windowDidResignKey %@", aWindow);
}

//==================================================================================
//	windowDidBecomeKey:
//==================================================================================

- (void)windowDidBecomeKey:(NSNotification *)notification
{
    //NSWindow * aWindow = [notification object];
    //NSLog(@"MacSVGDocumentWindowController - windowDidBecomeKey %@", aWindow);


    [self showWebBrowserPreviewURL];
}

//==================================================================================
//	windowDidResignMain
//==================================================================================

- (void)windowDidResignMain:(NSNotification *)notification
{
    // Deactivate menu command targets and actions
    NSWindow * aWindow = notification.object;
    #pragma unused(aWindow)
    
    //NSLog(@"MacSVGDocumentWindowController - windowDidResignMain %@", aWindow);

    NSMenu * mainMenu = NSApp.mainMenu;

    NSUInteger fileMenuIndex = [mainMenu indexOfItemWithTitle:@"File"];
    NSMenuItem * fileMenuItem = [mainMenu itemAtIndex:fileMenuIndex];
    NSMenu * fileMenu = fileMenuItem.submenu;

	NSMenuItem * saveWithNetworkConnectionMenuItem = [fileMenu itemWithTitle:@"Save With Network Connection…"];
    [saveWithNetworkConnectionMenuItem setTarget:NULL];
    [saveWithNetworkConnectionMenuItem setAction:NULL];

    NSUInteger svgMenuIndex = [mainMenu indexOfItemWithTitle:@"SVG"];
    NSMenuItem * svgMenuItem = [mainMenu itemAtIndex:svgMenuIndex];
    NSMenu * svgMenu = svgMenuItem.submenu; 

	NSMenuItem * showSvgXmlTextMenuItem = [svgMenu itemWithTitle:@"Show SVG XML Text"];
    [showSvgXmlTextMenuItem setTarget:NULL];
    [showSvgXmlTextMenuItem setAction:NULL];


    NSUInteger editMenuIndex = [mainMenu indexOfItemWithTitle:@"Edit"];
    NSMenuItem * editMenuItem = [mainMenu itemAtIndex:editMenuIndex];
    NSMenu * editMenu = editMenuItem.submenu;

	NSUInteger findMenuIndex = [editMenu indexOfItemWithTitle:@"Find"];
    NSMenuItem * findMenuItem = [editMenu itemAtIndex:findMenuIndex];
    NSMenu * findMenu = findMenuItem.submenu;

	NSMenuItem * findElementMenuItem = [findMenu itemWithTitle:@"Find…"];
    [findElementMenuItem setTarget:NULL];
    [findElementMenuItem setAction:NULL];

	NSMenuItem * findNextElementMenuItem = [findMenu itemWithTitle:@"Find Next"];
    [findNextElementMenuItem setTarget:NULL];
    [findNextElementMenuItem setAction:NULL];

    editMenu.delegate = NULL;

    // With no document window, Cut and Copy go through the responder chain and are enabled
    // automatically, so the text in the About panel can be copied.
    [editMenu setAutoenablesItems:YES];

    NSMenuItem * cutMenuItem = [editMenu itemWithTitle:@"Cut"];
    cutMenuItem.target = NULL;
    cutMenuItem.action = @selector(cut:);

    NSMenuItem * copyMenuItem = [editMenu itemWithTitle:@"Copy"];
    copyMenuItem.target = NULL;
    copyMenuItem.action = @selector(copy:);

    NSMenuItem * revealMenuItem = [editMenu itemWithTitle:@"Reveal Selected Items in Outline"];
    [revealMenuItem setTarget:NULL];
    [revealMenuItem setAction:NULL];
    revealMenuItem.enabled = NO;


    NSUInteger plugInsMenuIndex = [mainMenu indexOfItemWithTitle:@"Utilities"];
    NSMenuItem * plugInsMenuItem = [mainMenu itemAtIndex:plugInsMenuIndex];
    NSMenu * plugInsMenu = plugInsMenuItem.submenu;
    [plugInsMenu setAutoenablesItems:NO];
    while (plugInsMenu.numberOfItems > 5)   // keep the Utility Scripts, Filter Generator and Animation Helper items, the separator and the Plug-ins heading
    {
        [plugInsMenu removeItemAtIndex:5];
    }

    NSString * itemTitle = @"No Plug-Ins Enabled";
    NSMenuItem * newPluginMenuItem = [plugInsMenu addItemWithTitle:itemTitle action:NULL keyEquivalent:@""];
    [newPluginMenuItem setEnabled:NO];

    for (NSMenuItem * menuItem in plugInsMenu.itemArray)
    {
        if ((menuItem.action == @selector(showFilterGenerator:)) || (menuItem.action == @selector(showAnimationHelper:)))
        {
            menuItem.enabled = YES;     // see updateUtilitiesMenuItems
        }
    }

    [self showWebBrowserPreviewURL];
}


//==================================================================================
//	windowDidBecomeMain:
//==================================================================================

- (void)windowDidBecomeMain:(NSNotification *)notification
{
    NSWindow * aWindow = notification.object;
    #pragma unused(aWindow)
    
    //NSLog(@"MacSVGDocumentWindowController - windowDidBecomeMain %@", aWindow);

    // Set the menu command targets and actions
    NSMenu * mainMenu = NSApp.mainMenu;

    NSUInteger fileMenuIndex = [mainMenu indexOfItemWithTitle:@"File"];
    NSMenuItem * fileMenuItem = [mainMenu itemAtIndex:fileMenuIndex];
    NSMenu * fileMenu = fileMenuItem.submenu;

	NSMenuItem * saveWithNetworkConnectionMenuItem = [fileMenu itemWithTitle:@"Save With Network Connection…"];
    saveWithNetworkConnectionMenuItem.target = self;
    saveWithNetworkConnectionMenuItem.action = @selector(saveWithNetworkConnection:);

    NSUInteger svgMenuIndex = [mainMenu indexOfItemWithTitle:@"SVG"];
    NSMenuItem * svgMenuItem = [mainMenu itemAtIndex:svgMenuIndex];
    NSMenu * svgMenu = svgMenuItem.submenu; 

	NSMenuItem * showSvgXmlTextMenuItem = [svgMenu itemWithTitle:@"Show SVG XML Text"];
    showSvgXmlTextMenuItem.target = self;
    showSvgXmlTextMenuItem.action = @selector(showSVGXMLTextDocument:);

	NSMenuItem * zoomInMenuItem = [svgMenu itemWithTitle:@"Zoom In"];
    zoomInMenuItem.target = self;
    zoomInMenuItem.action = @selector(zoomIn:);

	NSMenuItem * zoomOutMenuItem = [svgMenu itemWithTitle:@"Zoom Out"];
    zoomOutMenuItem.target = self;
    zoomOutMenuItem.action = @selector(zoomOut:);

	NSMenuItem * resetZoomMenuItem = [svgMenu itemWithTitle:@"Reset Zoom"];
    resetZoomMenuItem.target = self;
    resetZoomMenuItem.action = @selector(resetZoom:);

    // Edit menu items

    NSUInteger editMenuIndex = [mainMenu indexOfItemWithTitle:@"Edit"];
    NSMenuItem * editMenuItem = [mainMenu itemAtIndex:editMenuIndex];
    NSMenu * editMenu = editMenuItem.submenu;
    [editMenu setAutoenablesItems:NO];

	NSUInteger findMenuIndex = [editMenu indexOfItemWithTitle:@"Find"];
    NSMenuItem * findMenuItem = [editMenu itemAtIndex:findMenuIndex];
    NSMenu * findMenu = findMenuItem.submenu;

	NSMenuItem * findElementMenuItem = [findMenu itemWithTitle:@"Find…"];
    findElementMenuItem.target = self;
    findElementMenuItem.action = @selector(findElement:);

	NSMenuItem * findNextElementMenuItem = [findMenu itemWithTitle:@"Find Next"];
    findNextElementMenuItem.target = self;
    findNextElementMenuItem.action = @selector(findNextElement:);
    
    [self enableEditMenuItems];  // for cut/copy/paste elements

    editMenu.delegate = (id)self;     // see menuNeedsUpdate:

    NSMenuItem * revealMenuItem = [editMenu itemWithTitle:@"Reveal Selected Items in Outline"];
    revealMenuItem.target = self;
    revealMenuItem.action = @selector(revealSelectedItemsInOutline:);

    // Plugins menu items
    
    NSUInteger plugInsMenuIndex = [mainMenu indexOfItemWithTitle:@"Utilities"];
    NSMenuItem * plugInsMenuItem = [mainMenu itemAtIndex:plugInsMenuIndex];
    NSMenu * plugInsMenu = plugInsMenuItem.submenu;
    [plugInsMenu setAutoenablesItems:NO];
    while (plugInsMenu.numberOfItems > 5)   // keep the Utility Scripts, Filter Generator and Animation Helper items, the separator and the Plug-ins heading
    {
        [plugInsMenu removeItemAtIndex:5];
    }

    if ((self.menuPlugInsArray).count == 0)
    {
        NSString * itemTitle = @"No Plug-Ins Enabled";
        NSMenuItem * newPluginMenuItem = [plugInsMenu addItemWithTitle:itemTitle action:NULL keyEquivalent:@""];
        [newPluginMenuItem setEnabled:NO];
    }
    else
    {
        for (MacSVGPlugin * macSVGPlugin in self.menuPlugInsArray)
        {
            NSString * itemTitle = macSVGPlugin.pluginMenuTitle;
            NSMenuItem * newPluginMenuItem = [plugInsMenu addItemWithTitle:itemTitle
                    action:@selector(beginMenuPlugIn:) keyEquivalent:@""];
            newPluginMenuItem.target = self;
        }
    }
    [self updateUtilitiesMenuItems];
}

// Their menu does not enable its items automatically
- (void)updateUtilitiesMenuItems
{
    BOOL canEdit = (self.editorState.isViewOnly == NO);
    for (NSMenuItem * menuItem in [NSApp.mainMenu itemWithTitle:@"Utilities"].submenu.itemArray)
    {
        if ((menuItem.action == @selector(showFilterGenerator:)) || (menuItem.action == @selector(showAnimationHelper:)) ||
                (menuItem.action == @selector(beginMenuPlugIn:)))
        {
            menuItem.enabled = canEdit;
        }
    }
}

//==================================================================================
//	viewing only
//==================================================================================

- (BOOL)refusesEditing
{
    if (self.editorState.isViewOnly)
    {
        NSBeep();
    }
    return self.editorState.isViewOnly;
}

// Cut and Paste also work in a text field, such as the search field
- (BOOL)canEditOrTypes
{
    NSResponder * firstResponder = self.window.firstResponder;
    return (self.editorState.isViewOnly == NO) ||
            ([firstResponder isKindOfClass:[NSText class]] && ((NSText *)firstResponder).editable);
}

// Call after something was locked or unlocked, or after View Only: then the selection has no handles, or has them again.
- (void)updateHandles
{
    if (self.currentToolMode == toolModeArrowCursor)
    {
        [self.svgWebKitController refreshSelectionRectsAndHandles];
    }
    else if (self.currentToolMode == toolModeCrosshairCursor)
    {
        for (NSString * macsvgid in self.editorState.selectedElementIDs)
        {
            [self.svgWebKitController updatePointHandlesOfXMLElement:[self.document xmlElementForMacsvgid:macsvgid]];
        }
    }
}

- (void)changeToViewOnly:(BOOL)isViewOnly
{
    DOMMouseEventsController * mouseEventsController = self.svgWebKitController.domMouseEventsController;
    if (isViewOnly)
    {
        // While changes are still possible here, to finish a shape as another tool would. The owner refuses what
        // comes too late, and then it is taken back.
        [self.xmlAttributesTableController abortEditing];
        if ((self.currentToolMode == toolModeArrowCursor) || (MacSVGIsViewingToolMode(self.currentToolMode) == NO))
        {
            [self setToolMode:toolModeArrowCursor];
        }
        [mouseEventsController removeFreehandPreview];
        if (self.editorState.elementsPanelShown)
        {
            [self svgToolsButtonClicked:self];
        }
        // The owner would refuse to take back earlier changes
        [self.window.undoManager removeAllActions];
    }

    self.editorState.isViewOnly = isViewOnly;
    [self updateMCPIndicator:nil];

    attributesPane.editorArea.isViewOnly = isViewOnly;
    // The settings and the preview below the tools stay
    self.strokeColorWell.hidden = isViewOnly;
    self.strokeCheckboxButton.hidden = isViewOnly;
    self.strokeWidthTextField.hidden = isViewOnly;
    self.strokeWidthUnitPopUpButton.hidden = isViewOnly;
    self.fillColorWell.hidden = isViewOnly;
    self.fillCheckboxButton.hidden = isViewOnly;

    if (isViewOnly)
    {
        [mouseEventsController.svgPathEditor removePathHandles];
        [mouseEventsController.svgPolylineEditor removePolylineHandles];
        [mouseEventsController.svgLineEditor removeLineHandles];
    }
    [self.xmlAttributesTableController reloadForEditingChange];
    [self.xmlOutlineController reloadCheckboxes];
    [self.svgWebKitController updateSelections];
    if (isViewOnly == NO)
    {
        [self updateHandles];
    }
    [self.animationTimelineView setNeedsDisplay:YES];
    if (self.timelinePopover.shown)
    {
        [self refreshTimelinePopover];
    }
    if (self.window.mainWindow)
    {
        [self updateCutAndCopyMenuItems];
        [self updateUtilitiesMenuItems];
    }
}

//==================================================================================
//	enableEditMenuItems
//==================================================================================

- (void)enableEditMenuItems
{
    NSMenu * mainMenu = NSApp.mainMenu;

    NSUInteger editMenuIndex = [mainMenu indexOfItemWithTitle:@"Edit"];
    NSMenuItem * editMenuItem = [mainMenu itemAtIndex:editMenuIndex];
    NSMenu * editMenu = editMenuItem.submenu;

    [editMenu itemWithTitle:@"Paste"].enabled = [self canEditOrTypes];

    NSArray * selectedItems = [self selectedItemsInOutlineView];
    if (selectedItems.count > 0)
    {
        // enable pasteboard functions for selected elements
        NSMenuItem * cutElementMenuItem = [editMenu itemWithTitle:@"Cut"];
        cutElementMenuItem.target = self;
        cutElementMenuItem.action = @selector(cut:);
        cutElementMenuItem.enabled = [self canEditOrTypes];

        NSMenuItem * copyElementMenuItem = [editMenu itemWithTitle:@"Copy"];
        copyElementMenuItem.target = self;
        copyElementMenuItem.action = @selector(copy:);
        copyElementMenuItem.enabled = YES;
    }
    else
    {
        NSMenuItem * cutElementMenuItem = [editMenu itemWithTitle:@"Cut"];
        [cutElementMenuItem setTarget:NULL];
        [cutElementMenuItem setAction:NULL];
        cutElementMenuItem.enabled = NO;
    
        NSMenuItem * copyElementMenuItem = [editMenu itemWithTitle:@"Copy"];
        [copyElementMenuItem setTarget:NULL];
        [copyElementMenuItem setAction:NULL];
        copyElementMenuItem.enabled = NO;
    }
}

//==================================================================================
//	forwardEditCommand:toKeyWindowOtherThanDocumentWindow:
//==================================================================================

// The Edit menu's Cut and Copy items are aimed at this window controller. When another window is key,
// such as the Edit XML Text sheet or the Script Element Editor window, the command belongs to the text
// field that is being edited there, so pass it on. Returns YES if the key window was not the document window.

- (BOOL)forwardEditCommand:(SEL)command toKeyWindowOtherThanDocumentWindow:(id)sender
{
    NSWindow * keyWindow = NSApp.keyWindow;

    if ((keyWindow == nil) || (keyWindow == self.window))
    {
        return NO;
    }

    NSResponder * firstResponder = keyWindow.firstResponder;

    if ([firstResponder respondsToSelector:command] == YES)
    {
        IMP implementation = [firstResponder methodForSelector:command];
        void (*action)(id, SEL, id) = (void *)implementation;
        action(firstResponder, command, sender);
    }

    return YES;
}

//==================================================================================
//	cut:
//==================================================================================

- (IBAction)cut:(id)sender
{
    if ([self forwardEditCommand:@selector(cut:) toKeyWindowOtherThanDocumentWindow:sender] == YES)
    {
        return;
    }

    BOOL isKeyWindow = (self.window).keyWindow;
    if (isKeyWindow == YES)
    {
        NSResponder * firstResponder = (self.window).firstResponder;
        
        if ((firstResponder == self.xmlOutlineController.xmlOutlineView) || (firstResponder == self.svgWebKitController.svgWebView))
        {
            if ([self refusesEditing])
            {
                return;
            }
            [self.window makeFirstResponder:self.xmlOutlineController.xmlOutlineView];
        
            [self copyXMLElements:sender];
            
            [self.xmlOutlineController deleteSelectedNodesWithActionName:@"Cut"];
        }
        else
        {
            //NSLog(@"firstResponder = %@", firstResponder);
            
            if ([firstResponder respondsToSelector:@selector(cut:)] == YES)
            {
                id cutResponder = firstResponder;
                
                [cutResponder cut:sender];
            }
        }
    }
    else
    {
    }
}

//==================================================================================
//	copy:
//==================================================================================

- (IBAction)copy:(id)sender
{
    if ([self forwardEditCommand:@selector(copy:) toKeyWindowOtherThanDocumentWindow:sender] == YES)
    {
        return;
    }

    BOOL isKeyWindow = (self.window).keyWindow;
    if (isKeyWindow == YES)
    {
        NSResponder * firstResponder = (self.window).firstResponder;
        
        if ((firstResponder == self.xmlOutlineController.xmlOutlineView) || (firstResponder == self.svgWebKitController.svgWebView))
        {
            [self copyXMLElements:sender];
        }
        else
        {
            //NSLog(@"firstResponder = %@", firstResponder);
            
            if ([firstResponder respondsToSelector:@selector(copy:)] == YES)
            {
                id copyResponder = firstResponder;
                
                [copyResponder copy:sender];
            }
        }
    }
    else
    {
    }
}

//==================================================================================
//	copyXMLElements:
//==================================================================================

- (IBAction)copyXMLElements:(id)sender
{
    // copy NSXMLFidelityElement and NSXMLNode, which not implement the NSPasteboardWriting protocol
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    NSInteger changeCount = [pasteboard clearContents];
    #pragma unused(changeCount)
    
    NSArray * selectedItems = [self selectedItemsInOutlineView];
    
    NSMutableArray * copyNodesArray = [NSMutableArray array];
    
    for (NSXMLNode * aXMLNode in selectedItems)
    {
        NSXMLNodeKind nodeKind = aXMLNode.kind;
        
        switch (nodeKind)
        {
            case NSXMLInvalidKind:
            {
                break;
            }
            case NSXMLDocumentKind:
            {
                break;
            }
            case NSXMLElementKind:
            {
                NSXMLElement * aXMLElement = (NSXMLElement *)aXMLNode;
                NSString * elementString = [aXMLElement XMLStringWithOptions:NSXMLNodePreserveCDATA];
                [copyNodesArray addObject:elementString];
                break;
            }
            case NSXMLAttributeKind:
            {
                break;
            }
            case NSXMLNamespaceKind:
            {
                break;
            }
            case NSXMLProcessingInstructionKind:
            {
                break;
            }
            case NSXMLCommentKind:
            {
                break;
            }
            case NSXMLTextKind:
            {
                break;
            }
            case NSXMLDTDKind:
            {
                break;
            }
            case NSXMLEntityDeclarationKind:
            {
                break;
            }
            case NSXMLAttributeDeclarationKind:
            {
                break;
            }
            case NSXMLElementDeclarationKind:
            {
                break;
            }
            case NSXMLNotationDeclarationKind:
            {
                break;
            }
        }
    }

    BOOL copyOK = [pasteboard writeObjects:copyNodesArray];
    
    if (copyOK == NO)
    {
        NSLog(@"Pasteboard Copy failed");
    }
}

//==================================================================================
//	elementsFromPasteboardString:
//==================================================================================

- (NSArray *)elementsFromPasteboardString:(NSString *)aString
{
    // Parse the string inside a temporary wrapper element that declares the document's
    // namespace prefixes, so that names such as xlink:href can be resolved.
    // Only the wrapper's child elements are returned.

    MacSVGDocument * macSVGDocument = self.document;

    NSMutableDictionary * namespacesDictionary = [NSMutableDictionary dictionary];
    namespacesDictionary[@"xlink"] = @"http://www.w3.org/1999/xlink";

    for (NSXMLNode * aNamespace in [macSVGDocument.svgXmlDocument rootElement].namespaces)
    {
        NSString * prefix = aNamespace.name;
        if ((prefix.length > 0) && ([prefix isEqualToString:@"xml"] == NO))
        {
            namespacesDictionary[prefix] = aNamespace.stringValue;
        }
    }

    NSMutableString * wrapperString = [NSMutableString stringWithString:@"<g"];
    for (NSString * prefix in namespacesDictionary)
    {
        NSXMLNode * attributeNode = [NSXMLNode attributeWithName:[@"xmlns:" stringByAppendingString:prefix]
                stringValue:namespacesDictionary[prefix]];
        [wrapperString appendFormat:@" %@", attributeNode.XMLString];    // XMLString escapes the value
    }
    [wrapperString appendFormat:@">%@</g>", aString];

    NSMutableArray * elementsArray = [NSMutableArray array];

    NSXMLElement * wrapperElement = [[NSXMLElement alloc] initWithXMLString:wrapperString error:NULL];
    if (wrapperElement != NULL)
    {
        for (NSXMLNode * aChildNode in [wrapperElement.children copy])
        {
            if (aChildNode.kind == NSXMLElementKind)
            {
                [aChildNode detach];
                [elementsArray addObject:aChildNode];
            }
        }
    }
    else
    {
        // a string with an XML declaration or DOCTYPE can not be wrapped
        NSXMLElement * anElement = [[NSXMLElement alloc] initWithXMLString:aString error:NULL];
        if (anElement != NULL)
        {
            [elementsArray addObject:anElement];
        }
    }

    return elementsArray;
}

//==================================================================================
//	paste:
//==================================================================================

- (IBAction)paste:(id)sender
{
    if ([self refusesEditing])
    {
        return;
    }
    MacSVGDocument * macSVGDocument = self.document;
    XMLOutlineController * xmlOutlineController = self.xmlOutlineController;
    XMLOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;
    NSXMLElement * rootElement = [macSVGDocument.svgXmlDocument rootElement];

    NSPasteboard * pasteboard = [NSPasteboard generalPasteboard];
    NSArray * classes = @[[NSString class]];
    NSDictionary * options = @{};
    NSArray * pasteboardElementItems = [pasteboard readObjectsForClasses:classes options:options];

    if (pasteboardElementItems != nil)
    {
        // a context menu command can be chosen while the window is not the key window
        BOOL isKeyWindow = (self.window).keyWindow || self.pastingFromCanvasMenu;
        if (isKeyWindow == YES)
        {
            NSResponder * firstResponder = (self.window).firstResponder;
            
            if (firstResponder == self.svgWebKitController.svgWebView)
            {
                [xmlOutlineView.window makeFirstResponder:xmlOutlineView];
            }
            
            if (firstResponder == xmlOutlineView)
            {
                // convert pasteboard xml strings to array of NSXMLElements
                NSMutableArray * xmlElementsArray = [NSMutableArray array];
                for (id aPasteboardElementItem in pasteboardElementItems)
                {
                    if ([aPasteboardElementItem isKindOfClass:[NSString class]] == YES)
                    {
                        [xmlElementsArray addObjectsFromArray:[self elementsFromPasteboardString:aPasteboardElementItem]];
                    }
                    else if ([aPasteboardElementItem isKindOfClass:[NSXMLElement class]] == YES)
                    {
                        [xmlElementsArray addObject:aPasteboardElementItem];
                    }
                }
                
                NSXMLElement * pasteDestinationElement = NULL;
                NSArray * selectedNodes = [xmlOutlineController selectedNodes];
                NSUInteger pasteDestinationChildIndex = 0;
                if (selectedNodes.count == 0)
                {
                    // No node was selected, so use root element or last child element in root element
                    pasteDestinationElement = rootElement;
                    pasteDestinationChildIndex = rootElement.children.count;
                    [xmlOutlineView expandItem:rootElement expandChildren:NO];
                }
                else
                {
                    // Find the last valid selected NSXMLElement at minimum depth
                    NSInteger minNodeDepth = NSIntegerMax;
                    for (NSXMLNode * aSelectedNode in selectedNodes)
                    {
                        if (aSelectedNode.kind == NSXMLElementKind)
                        {
                            NSInteger aNodeDepth = [self nodeDepth:aSelectedNode];
                            if (aNodeDepth <= minNodeDepth)
                            {
                                NSXMLElement * aSelectedElement = (NSXMLElement *)aSelectedNode;
                                if ([xmlOutlineView isItemExpanded:aSelectedElement] == YES)
                                {
                                    // target node is expanded, insert into as a child
                                    if ([self validateProposedParentElement:aSelectedElement forChildren:xmlElementsArray] == YES)
                                    {
                                        pasteDestinationElement = aSelectedElement;
                                        pasteDestinationChildIndex = aSelectedElement.children.count;
                                        minNodeDepth = [self nodeDepth:aSelectedElement];
                                    }
                                }
                                else
                                {
                                    // target node is not expanded, insert after target node
                                    NSXMLElement * aParentElement = (NSXMLElement *)aSelectedElement.parent;
                                    if ([self validateProposedParentElement:aParentElement forChildren:xmlElementsArray] == YES)
                                    {
                                        pasteDestinationElement = aParentElement;
                                        pasteDestinationChildIndex = aParentElement.children.count;
                                        minNodeDepth = [self nodeDepth:aParentElement];
                                    }
                                }
                            }
                        }
                    }
                }

                if (pasteDestinationElement == NULL)
                {
                    // Try the parent elements of expanded selected elements
                    NSInteger minNodeDepth = NSIntegerMax;
                    for (NSXMLNode * aSelectedNode in selectedNodes)
                    {
                        if (aSelectedNode.kind == NSXMLElementKind)
                        {
                            NSInteger aNodeDepth = [self nodeDepth:aSelectedNode];
                            if (aNodeDepth <= minNodeDepth)
                            {
                                NSXMLElement * aSelectedElement = (NSXMLElement *)aSelectedNode.parent;
                                if ([xmlOutlineView isItemExpanded:aSelectedElement] == YES)
                                {
                                    // target node is expanded, insert into as a child
                                    if ([self validateProposedParentElement:aSelectedElement forChildren:xmlElementsArray] == YES)
                                    {
                                        pasteDestinationElement = aSelectedElement;
                                        pasteDestinationChildIndex = aSelectedElement.children.count;
                                        minNodeDepth = [self nodeDepth:aSelectedElement];
                                    }
                                }
                            }
                        }
                    }
                }

                if (pasteDestinationElement == NULL)
                {
                    // A valid destination was not found, so use root element
                    NSBeep();
                    pasteDestinationElement = rootElement;
                    pasteDestinationChildIndex = rootElement.children.count;
                    [xmlOutlineView expandItem:rootElement expandChildren:NO];
                }
                
                if (xmlElementsArray.count == 0)
                {
                    NSBeep();       // no elements on the pasteboard
                    return;
                }
                
                NSMutableArray<NSXMLElement *> * copiedElements = [NSMutableArray array];
                NSMutableArray * pendingIDs = [NSMutableArray array];
                
                for (NSXMLElement * sourceXMLElement in xmlElementsArray)
                {
                    NSXMLElement * copiedElement = [[NSXMLElement alloc] initWithName:sourceXMLElement.name];
                    [macSVGDocument deepCopyElement:sourceXMLElement destinationElement:copiedElement pendingIDsArray:pendingIDs];
                    [copiedElements addObject:copiedElement];
                }

                NSError * error = nil;
                MacSVGEditCommandList * commands = [[MacSVGEditCommandList alloc] initWithNewElements:copiedElements
                        parent:pasteDestinationElement index:pasteDestinationChildIndex error:&error];
                if (commands == nil || [self changeWithEditCommands:commands actionName:@"Paste"] == NO)
                {
                    NSLog(@"paste failed: %@", error);
                    NSBeep();
                    return;
                }
                
                // The document has copies of the new elements
                NSArray * newNodesArray = [macSVGDocument xmlElementsWithSameMacsvgids:copiedElements];

                [self performWhenPageIsLoaded:^{
                    // Make sure the target is expanded
                    //[xmlOutlineView expandItem:targetNode expandChildren:NO];
                    [self revealElementInXMLOutline:pasteDestinationElement];
                    
                    // Select new items.
                    [self.svgXMLDOMSelectionManager setSelectedXMLElements:newNodesArray];
                    
                    [self updateXMLOutlineViewSelections];
                }];
            }
            else
            {
                if ([firstResponder respondsToSelector:@selector(paste:)] == YES)
                {
                    id genericFirstResponder = firstResponder;
                    [genericFirstResponder paste:self];
                }
                else
                {
                    NSBeep();
                }
            }
        }
    }
}

//==================================================================================
//	performWhenPageIsLoaded:
//==================================================================================

// Now, or later if the page is being loaded. A new block replaces one that still waits.
- (void)performWhenPageIsLoaded:(void (^)(void))block
{
    NSNotificationCenter * notificationCenter = [NSNotificationCenter defaultCenter];
    if (self.svgLoadFinishedObserver != nil)
    {
        [notificationCenter removeObserver:self.svgLoadFinishedObserver];
        self.svgLoadFinishedObserver = nil;
    }
    if (self.svgWebKitController.isLoadingPage == NO)
    {
        block();
        return;
    }
    
    __weak MacSVGDocumentWindowController * weakSelf = self;
    self.svgLoadFinishedObserver = [notificationCenter addObserverForName:@"SVGWebViewMainFrameDidFinishLoad"
            object:self.svgWebKitController queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification * note)
    {
        MacSVGDocumentWindowController * strongSelf = weakSelf;
        if (strongSelf.svgLoadFinishedObserver != nil)
        {
            [[NSNotificationCenter defaultCenter] removeObserver:strongSelf.svgLoadFinishedObserver];
            strongSelf.svgLoadFinishedObserver = nil;
            block();
        }
    }];
}

//==================================================================================
//	validateProposedParentElement:forChildren:
//==================================================================================

- (BOOL)validateProposedParentElement:(NSXMLElement *)targetElement forChildren:(NSArray *)xmlElementsArray
{
    BOOL result = YES;

    BOOL checkDTDRules = self.toolSettings.validateElementPlacement;

    CGEventRef event = CGEventCreate(NULL);
    CGEventFlags modifiers = CGEventGetFlags(event);
    CFRelease(event);
    CGEventFlags flags = (kCGEventFlagMaskAlternate);
    
    if ((modifiers & flags) != 0)
    {
        checkDTDRules = NO;
    }
   
    if (checkDTDRules == YES)
    {
        MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
        SVGDTDData * svgDtdData = macSVGAppDelegate.svgDtdData;
        NSDictionary * elementContentsDictionary = svgDtdData.elementContentsDictionary;

        NSString * proposedParentTagName = targetElement.name;
        
        for (NSXMLNode * aNode in xmlElementsArray)
        {
            NSString * sourceTagName = aNode.name;
            
            NSDictionary * allowedChildrenDictionary = elementContentsDictionary[proposedParentTagName];
            NSDictionary * childTagDictionary = allowedChildrenDictionary[sourceTagName];
            
            if (childTagDictionary == NULL)
            {
                // matching tag not found in allowedChildrenDictionary, disallow child insertion
                result = NO;
                break;
            }
        }
    }
    return result;
}

//==================================================================================
//	nodeDepth
//==================================================================================

- (NSInteger)nodeDepth:(NSXMLNode *)aNode
{
    NSInteger nodeDepth = 0;

    NSXMLNode * nextParent = aNode.parent;
    
    while (nextParent != NULL)
    {
        nodeDepth++;
        
        nextParent = nextParent.parent;
    }
    
    return nodeDepth;
}

//==================================================================================
//	selectedElementsArray
//==================================================================================

- (NSMutableArray *)selectedElementsArray
{
    return self.svgXMLDOMSelectionManager.selectedElementsManager.selectedElementsArray;
}

//==================================================================================
//	beginMenuPlugIn:
//==================================================================================

- (IBAction)beginMenuPlugIn:(id)caller
{
    if ([self refusesEditing])
    {
        return;
    }
    NSMenu * mainMenu = NSApp.mainMenu;
    NSUInteger plugInsMenuIndex = [mainMenu indexOfItemWithTitle:@"Utilities"];
    NSMenuItem * plugInsMenuItem = [mainMenu itemAtIndex:plugInsMenuIndex];
    NSMenu * plugInsMenu = plugInsMenuItem.submenu;
    
    // plug-in items follow the Utility Scripts item, its separator and the Plug-ins heading
    NSInteger plugInIndex = [plugInsMenu indexOfItem:caller] - 5;
    if ((plugInIndex < 0) || (plugInIndex >= (NSInteger)self.menuPlugInsArray.count))
    {
        return;
    }

    MacSVGPlugin * macSVGPlugin = (self.menuPlugInsArray)[plugInIndex];
    
    NSString * plugInTitle = macSVGPlugin.pluginMenuTitle;
    #pragma unused(plugInTitle)
    
    BOOL result = [macSVGPlugin beginMenuPlugIn];
    #pragma unused(result)
}

//==================================================================================
//	saveWithNetworkConnection
//==================================================================================

- (IBAction)saveWithNetworkConnection:(id)sender
{
    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    NetworkConnectionManager * networkConnectionManager =
            [macSVGAppDelegate networkConnectionManager];
    
    MacSVGDocument * macSVGDocument = self.document;
    
    BOOL result = [networkConnectionManager saveAsDocument:macSVGDocument
        networkConnectionDictionary:macSVGDocument.networkConnectionDictionary];
    
    if (result == NO)
    {
        // alert was handled by networkConnectionManager
    }
}

//==================================================================================
//	showSVGXMLTextDocument
//==================================================================================

- (IBAction)showSVGXMLTextDocument:(id)sender
{
    TextDocument * textDocument = [TextDocument new];
    [textDocument makeWindowControllers];
    [[NSDocumentController sharedDocumentController] addDocument: textDocument];
    [textDocument showWindows];
    
	if (textDocument == NULL)
	{
		NSLog(@"showSVGXMLTextDocument failed");
	}
    else
    {
        MacSVGDocument * macSVGDocument = self.document;
        
        NSUInteger xmlOptions =   NSXMLNodePrettyPrint | NSXMLNodePreserveCDATA;
        
        NSString * xmlString = [macSVGDocument filteredSvgXmlDocumentStringWithOptions:xmlOptions];

        if (xmlString != NULL)
        {
            TextDocumentWindowController * aTextDocumentWindowController =
                    textDocument.textDocumentWindowController;
            
            NSTextView * documentTextView = aTextDocumentWindowController.documentTextView;
            
            documentTextView.string = xmlString;
            
            [textDocument showWindows];
        }
        else
        {
            NSBeep();
        }
    }
}

//==================================================================================
// updateRulers
//==================================================================================

- (void)updateRulers
{
    [self.svgWebKitController reloadRulerViews];

    [self.horizontalRulerView setNeedsDisplay:YES];
    [self.verticalRulerView setNeedsDisplay:YES];
}

//==================================================================================
// showSVGElementsPanel
//==================================================================================

- (void)showSVGElementsPanel
{
    [toolsAndElementsView addSubview:svgElementsPanel];
    [svgToolsPanel removeFromSuperview];
    
    NSRect containerFrame = toolsAndElementsView.frame;
    
    svgElementsPanel.frame = containerFrame;
}

//==================================================================================
// showSettingsForCurrentToolMode
//==================================================================================

- (void)showSettingsForCurrentToolMode
{
    NSString * elementName = @"";
    NSString * editorContext = @"tool";

    switch (self.currentToolMode)
    {
        case toolModeNone:
        {
            elementName = @"";
            break;
        }
        case toolModeArrowCursor:
        {
            elementName = @"";
            break;
        }
        case toolModeCrosshairCursor:
        {
            elementName = @"";
            break;
        }
        case toolModeRect:
        {
            elementName = @"rect";
            break;
        }
        case toolModeCircle:
        {
            elementName = @"circle";
            break;
        }
        case toolModeEllipse:
        {
            elementName = @"ellipse";
            break;
        }
        case toolModeText:
        {
            elementName = @"text";
            break;
        }
        case toolModeImage:
        {
            elementName = @"image";
            break;
        }
        case toolModeLine:
        {
            elementName = @"line";
            break;
        }
        case toolModePolyline:
        {
            elementName = @"polyline";
            break;
        }
        case toolModePolygon:
        {
            elementName = @"polygon";
            break;
        }
        case toolModePath:
        {
            elementName = @"path";
            break;
        }
        case toolModePlugin:
        {
            elementName = @"plugin";
            break;
        }
    }

    NSXMLElement * selectedElement = NULL;
    
    NSInteger selectedElementCount = [self.svgXMLDOMSelectionManager.selectedElementsManager selectedElementsCount];
    if (selectedElementCount > 0)
    {
        selectedElement = [self.svgXMLDOMSelectionManager.selectedElementsManager xmlElementAtIndex:0];
    }
    
    if (elementName.length == 0)
    {
        if (selectedElement != NULL)
        {
            elementName = selectedElement.name;
        }
    }

    [self.editorUIFrameController
            setValidEditorsForXMLNode:selectedElement
            elementName:elementName
            attributeName:NULL context:editorContext];
}

//==================================================================================
// resetToolsPanel
//==================================================================================

- (void)resetToolsPanel
{
    // select the arrow tool
    switch (self.currentToolMode)
    {
        case toolModePolyline:
        case toolModePolygon:
            [self endPolylineDrawing];
            break;

        case toolModePath:
            [self endPathDrawing];
            break;

        default:
            break;
    }

    self.currentToolMode = toolModeArrowCursor;
    self.editorState.transformToolActive = NO;
    (self.svgWebKitController.domMouseEventsController).mouseMode = MOUSE_DISENGAGED;

    [self showSettingsForCurrentToolMode];
}

//==================================================================================
// showToolsPanel
//==================================================================================

- (void)showToolsPanel
{
    [toolsAndElementsView addSubview:svgToolsPanel];
    [svgElementsPanel removeFromSuperview];
    
    NSRect containerFrame = toolsAndElementsView.frame;
    NSRect panelFrame = svgToolsPanel.frame;
    
    NSRect newPanelFrame = panelFrame;
    newPanelFrame.size.width = containerFrame.size.width;
    svgToolsPanel.frame = newPanelFrame;
    
    [self showSettingsForCurrentToolMode];
}

//==================================================================================
// svgElementsButtonClicked
//==================================================================================

- (IBAction)svgElementsButtonClicked:(id)sender
{
    if ([self refusesEditing])
    {
        return;     // the list is for adding elements
    }
    self.editorState.elementsPanelShown = YES;
    [self showSVGElementsPanel];
    [self resetToolsPanel];
}

//==================================================================================
// svgToolsButtonClicked
//==================================================================================

- (IBAction)svgToolsButtonClicked:(id)sender
{
    self.editorState.elementsPanelShown = NO;
    [self showToolsPanel];
    [self resetToolsPanel];
}

//==================================================================================
//	windowDidLoad
//==================================================================================

- (void)windowDidLoad
{
    [super windowDidLoad];

    [self setUpObjects];            // first, because everything below uses them
    [self setUpNewElementSettings];

    [self setUpCanvasPane];         // before the other panes, because they use the canvas
    [self setUpOutlinePane];
    [self setUpTimelinePane];
    [self setUpAttributesPane];
    [self setUpSplitViews];

    // The Tab key order was set while the XIB of the window was loaded, without the panes above
    [self.window recalculateKeyViewLoop];
 
    [self loadPlugins:self];
    
    // the magnifier tool shows a minus cursor while the Option key is down
    __weak MacSVGDocumentWindowController * weakSelf = self;
    modifierKeyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskFlagsChanged
            handler:^NSEvent * (NSEvent * event)
    {
        MacSVGDocumentWindowController * strongSelf = weakSelf;
        if ((strongSelf != NULL) && (strongSelf.currentToolMode == toolModeMagnifier))
        {
            [strongSelf setWebViewCursor];
        }
        return event;
    }];
   
    // Implement this method to handle any initialization after your window controller's window has been loaded from its nib file.
    
    [self addMCPIndicator];

    [self setUpFrameSteppingControls];
    [splitViews rememberPositions];     // after the buttons, because they need room

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(webViewDidFinishLoad:)
            name:@"SVGWebViewMainFrameDidFinishLoad" object:self.svgWebKitController];
    
    NSView * toolPalette = [MacSVGToolPalette makeViewWithState:self.editorState window:self];
    toolPalette.frame = toolPaletteContainer.bounds;
    [toolPaletteContainer addSubview:toolPalette];

    NSView * toolsAndElementsSwitch = [MacSVGPanelHeaderBars makeToolsAndElementsSwitchWithState:self.editorState window:self];
    toolsAndElementsSwitch.frame = toolsAndElementsSwitchContainer.bounds;
    [toolsAndElementsSwitchContainer addSubview:toolsAndElementsSwitch];

    // After recalculateKeyViewLoop, because Shift-Tab from the timeline would stop at this bar
    NSView * attributesBar = [MacSVGPanelHeaderBars makeAttributesBarWithState:self.editorState
            table:self.xmlAttributesTableController window:self];
    attributesBar.frame = attributesPane.headerContainer.bounds;
    [attributesPane.headerContainer addSubview:attributesBar];

    [self updateRulers];
    
    [self.svgElementsTableController loadElementsData];
    
    [self showToolsPanel];
    
    //[self.editorUIFrameController setValidAttributesView];
    [self.editorUIFrameController setEmptyView];
    
    [self.xmlAttributesTableController unsetXmlElementForAttributesTable];
    
    [self reloadAllViews];
        
    MacSVGDocument * macSVGDocument = self.document;
    NSInteger elementCount = [macSVGDocument countAllXMLElements];
    if (elementCount <= 100)
    {
        [self.xmlOutlineController expandAllNodes];
    }
    
    BOOL enableHTTPServer = [[NSUserDefaults standardUserDefaults] boolForKey:@"EnableHTTPServer"];
    if (enableHTTPServer == YES)
    {
    
    }
    
    [self showWebBrowserPreviewURL];

    [self.window makeKeyWindow];
    [self.window makeMainWindow];
}

// ================================================================

// Makes the objects of this window and connects the views of its XIB to them. The panes connect their own views.
- (void)setUpObjects
{
    documentObjects = [[MacSVGDocumentObjects alloc] initWithWindowController:self];

    self.toolSettings = documentObjects.toolSettings;
    self.svgWebKitController = documentObjects.svgWebKitController;
    self.svgXMLDOMSelectionManager = documentObjects.svgXMLDOMSelectionManager;
    self.xmlOutlineController = documentObjects.xmlOutlineController;
    self.xmlAttributesTableController = documentObjects.xmlAttributesTableController;
    self.svgElementsTableController = documentObjects.svgElementsTableController;
    self.editorUIFrameController = documentObjects.editorUIFrameController;
    self.svgHelpManager = documentObjects.svgHelpManager;
    self.pathFunctions = documentObjects.pathFunctions;
    self.embeddedFontEncoder = documentObjects.embeddedFontEncoder;
    svgToCoreGraphicsConverter = documentObjects.svgToCoreGraphicsConverter;

    [self.svgElementsTableController connectToTableView:elementsTableView categoriesPopUpButton:elementCategoriesPopUpButton];

    self.xmlOutlineController.xmlTextEditSheet = xmlTextEditSheet;
    self.xmlOutlineController.xmlTextEditView = xmlTextEditView;
    self.xmlOutlineController.editErrorTextField = xmlTextEditErrorTextField;
    xmlTextEditApplyButton.target = self.xmlOutlineController;
    xmlTextEditApplyButton.action = @selector(applyEditXMLText:);
    xmlTextEditCancelButton.target = self.xmlOutlineController;
    xmlTextEditCancelButton.action = @selector(cancelEditXMLText:);
}

// ================================================================

// The panes are in the window, complete, before anything shows the document in them
- (void)setUpSplitViews
{
    splitViews = [[MacSVGDocumentSplitViews alloc] initWithTools:toolsAndElementsPane outline:outlinePane
            canvas:canvasPane attributes:attributesPane timeline:timelinePane];
    [splitViews placeInView:self.window.contentView];

    // The window already chose its first responder while its XIB was loaded, without the outline
    self.window.initialFirstResponder = outlinePane.outlineView;
    [self.window makeFirstResponder:outlinePane.outlineView];
}

// ================================================================

// The outline has all its connections before anything else uses it
- (void)setUpOutlinePane
{
    outlinePane = [[MacSVGOutlinePaneController alloc] init];
    [outlinePane loadViewIfNeeded];

    [self.xmlOutlineController connectToPane:outlinePane];

    NSView * outlineBar = [MacSVGPanelHeaderBars makeOutlineBarWithState:self.editorState outline:self.xmlOutlineController];
    outlineBar.frame = outlinePane.headerContainer.bounds;
    [outlinePane.headerContainer addSubview:outlineBar];

    outlinePane.searchField.target = self;
    outlinePane.searchField.action = @selector(svgSearchFieldAction:);
}

// ================================================================

// The canvas has all its connections before anything loads the drawing
- (void)setUpCanvasPane
{
    canvasPane = [[MacSVGCanvasPaneController alloc] init];
    [canvasPane loadViewIfNeeded];

    ((SVGWebView *)canvasPane.webView).macSVGDocumentWindowController = self;
    self.horizontalRulerView = (HorizontalRulerView *)canvasPane.horizontalRuler;
    self.verticalRulerView = (VerticalRulerView *)canvasPane.verticalRuler;
    ((CheckeredBackgroundView *)canvasPane.checkeredBackground).toolSettings = self.toolSettings;
    [self.toolSettings connectToPane:canvasPane];

    [self.svgWebKitController connectToPane:canvasPane];
    [self.svgWebKitController.domMouseEventsController connectToPane:canvasPane];
    [self.svgWebKitController.domSelectionControlsManager connectToPane:canvasPane];
    [self.svgXMLDOMSelectionManager connectToPane:canvasPane];

}

// ================================================================

// The attributes table and the editors have all their connections before anything shows a selected element
- (void)setUpAttributesPane
{
    attributesPane = [[MacSVGAttributesPaneController alloc] init];
    [attributesPane loadViewIfNeeded];

    [self.xmlAttributesTableController connectToPane:attributesPane];
    [self.editorUIFrameController connectToPane:attributesPane];
}

// ================================================================

// The timeline has all its connections before setUpFrameSteppingControls adds buttons to it
- (void)setUpTimelinePane
{
    timelinePane = [[MacSVGTimelinePaneController alloc] init];
    [timelinePane loadViewIfNeeded];

    AnimationTimelineView * timelineView = (AnimationTimelineView *)timelinePane.timelineView;
    timelineView.macSVGDocumentWindowController = self;
    self.animationTimelineView = timelineView;
    ((AnimationTimescaleView *)timelinePane.timescaleView).macSVGDocumentWindowController = self;

    timelineLabels = [[TimelineLabelsTableViewDelegate alloc] init];
    [timelineLabels connectToPane:timelinePane windowController:self];
    timelineView.timelineLabelsTableViewDelegate = timelineLabels;

    self.svgWebKitController.currentTimeTextField = timelinePane.timeField;

    timelinePane.restartButton.target = self.svgWebKitController;
    timelinePane.restartButton.action = @selector(restartAnimationButtonClicked:);

    self.pausePlayAnimationButton = timelinePane.playPauseButton;
    timelinePane.playPauseButton.target = self.svgWebKitController;
    timelinePane.playPauseButton.action = @selector(pausePlayAnimationButtonClicked:);

    self.enableAnimationCheckbox = timelinePane.animateCheckbox;
    timelinePane.animateCheckbox.target = self;
    timelinePane.animateCheckbox.action = @selector(enableAnimationCheckboxAction:);
}

// ================================================================

- (void)addMCPIndicator
{
    NSButton * button = [NSButton buttonWithTitle:@"" target:self action:@selector(openMCPSettings:)];
    button.bezelStyle = NSBezelStyleRounded;
    button.controlSize = NSControlSizeSmall;
    button.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];

    NSView * container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 170, 28)];
    button.frame = NSMakeRect(0, 2, 162, 24);
    [container addSubview:button];

    NSTitlebarAccessoryViewController * accessory = [[NSTitlebarAccessoryViewController alloc] init];
    accessory.view = container;
    accessory.layoutAttribute = NSLayoutAttributeRight;
    [self.window addTitlebarAccessoryViewController:accessory];
    mcpIndicatorButton = button;

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateMCPIndicator:)
            name:@"MCPServerStatusDidChange" object:nil];
    [self updateMCPIndicator:nil];
}

// ================================================================

// Shows that other apps can reach the documents, and how far
- (void)updateMCPIndicator:(NSNotification *)notification
{
    NSUserDefaults * defaults = [NSUserDefaults standardUserDefaults];
    MacSVGAppDelegate * appDelegate = (MacSVGAppDelegate *)NSApp.delegate;

    mcpIndicatorButton.superview.hidden = ![defaults boolForKey:@"MCPServerEnabled"];

    if (appDelegate.mcpServerController == nil)
    {
        mcpIndicatorButton.title = @"AI access: not running";
        mcpIndicatorButton.toolTip = @"The server could not start. Another app may be using its port.";
    }
    else if (self.editorState.isViewOnly)
    {
        mcpIndicatorButton.title = @"AI access: view only";
        mcpIndicatorButton.toolTip = @"AI apps can view this document. Its owner lets nobody here change it. Click for settings.";
    }
    else
    {
        BOOL canEdit = [defaults boolForKey:@"MCPServerAllowEditing"];
        mcpIndicatorButton.title = canEdit ? @"AI access: can edit" : @"AI access: view only";
        mcpIndicatorButton.toolTip = canEdit ? @"AI apps can view and change open documents. Click for settings."
                : @"AI apps can view open documents. Click for settings.";
    }
}

// ================================================================

- (void)openMCPSettings:(id)sender
{
    [(MacSVGAppDelegate *)NSApp.delegate openMacSVGPreferences:self];
}

// ================================================================

// The page loads after the selection has been restored, so the Element Info panel
// would otherwise keep the numbers from before a change
- (void)webViewDidFinishLoad:(NSNotification *)notification
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshElementInfo];
    });
}

- (void)refreshElementInfo
{
    id currentPlugin = self.editorUIFrameController.elementEditorPlugInController.currentPlugin;
    SelectedElementsManager * selectedElements = self.svgXMLDOMSelectionManager.selectedElementsManager;
    if (![[currentPlugin pluginName] isEqualToString:@"Element Info"] || selectedElements.selectedElementsCount == 0)
    {
        return;
    }

    NSXMLElement * element = [selectedElements xmlElementAtIndex:0];
    NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
    DOMElement * domElement = macsvgid ? [self.svgWebKitController domElementForMacsvgid:macsvgid] : nil;
    if (domElement != nil)
    {
        [currentPlugin updateElementInfoForXMLElement:element domElement:domElement];
    }
}

// ================================================================

// ================================================================

// What the drawing tools make until the user changes it
- (void)setUpNewElementSettings
{
    NSURL * requestURL = [NSURL URLWithString:@"https://upload.wikimedia.org/wikipedia/commons/thumb/e/ec/Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg/250px-Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg"];
    NSString * pathExtension = requestURL.pathExtension;
    NSString * mimeType = @"image/jpeg";
    NSString * imageReferenceOptionString = @"Link to Image";
    NSImage * previewImage = [NSImage imageNamed:@"Mona_Lisa,_by_Leonardo_da_Vinci,_from_C2RMF_retouched.jpg"];
    NSNumber * jpegCompressionNumber = @0.5f;
    
    NSMutableDictionary * newImageDictionary = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            requestURL, @"url",
            pathExtension, @"pathExtension",
            mimeType, @"MIMEType",
            imageReferenceOptionString, @"imageReferenceOption",
            previewImage, @"previewImage",
            jpegCompressionNumber, @"jpegCompressionNumber",
            //previewData, @"previewData",
            //encodedImageDataString, @"encodedImageDataString",
            nil];
            
    self.imageDictionary = newImageDictionary;
    
    [self setDefaultToolSettings];
}

//==================================================================================
//	setAttributesForXMLNode:
//==================================================================================

- (void)setAttributesForXMLNode:(NSXMLNode *)newSelectedNode
{
    if (newSelectedNode != NULL)
    {
        if (newSelectedNode.kind == NSXMLElementKind)
        {
            // get attributes, populate attributes table view
            NSXMLElement * aElement = (NSXMLElement *)newSelectedNode;
            [self.xmlAttributesTableController setXmlElementForAttributesTable:aElement];
        }
        else
        {
            // clear attributes from attributes table view
            [self.xmlAttributesTableController unsetXmlElementForAttributesTable];
        }
    }
    else
    {
        [self.xmlAttributesTableController unsetXmlElementForAttributesTable];
    }
}

//==================================================================================
//	expandElementInOutline
//==================================================================================

- (void) expandElementInOutline:(NSXMLElement *)aElement
{
    [self.xmlOutlineController expandElementInOutline:aElement];
}

//==================================================================================
//	reloadAllViews
//==================================================================================

- (void)reloadAllViews
{
    [self.xmlOutlineController reloadView];
    [self.xmlAttributesTableController reloadView];
    [self.svgWebKitController reloadView];
    [self.animationTimelineView reloadData];
}

// ================================================================

- (void)reloadWebView
{
    [self.svgWebKitController reloadView];
    [self.xmlAttributesTableController reloadView];
    [self.animationTimelineView reloadData];
}

// ================================================================

- (void)reloadData 
{
    [self.xmlOutlineController reloadData];
    [self.xmlAttributesTableController reloadData];
    [self.animationTimelineView reloadData];
}

// ================================================================

- (void) reloadAttributesTableData;
{
    ////NSIndexSet * xmlAttributesSelectedRowIndexes = self.xmlAttributesTableController.xmlAttributesTableView.selectedRowIndexes;
    
    //NSString * selectedAttributeName = [self.xmlAttributesTableController selectedAttributeName];

    [self.xmlAttributesTableController buildAttributesTableForElement];
    
    ////[self.xmlAttributesTableController.xmlAttributesTableView selectRowIndexes:xmlAttributesSelectedRowIndexes byExtendingSelection:NO];
    
    //[self.xmlAttributesTableController selectAttributeWithName:selectedAttributeName];
}

// ================================================================

- (void)showChangesByEditCommands:(MacSVGEditCommandList *)commands
{
    NSDictionary<NSString *, NSSet<NSString *> *> * changedAttributes = commands.changedAttributes;
    if (changedAttributes == nil)
    {
        NSArray<NSString *> * addedElements = commands.addedElements;
        if (self.creatingNewElement == NO || addedElements == nil)
        {
            [self showStructureChangesByEditCommands:commands];
            return;
        }
        
        // Loading the page again would interrupt the drawing. createElement:atPoint:gesture: updates the outline later,
        // because until then, its selection shows where the shape belongs.
        for (NSString * macsvgid in addedElements)
        {
            [self addDOMElementForXMLElement:[self.document xmlElementForMacsvgid:macsvgid]];
        }
        return;
    }
    
    NSDictionary<NSString *, NSXMLElement *> * elementsByID = [commands changedElementsInXMLDocument:[self.document svgXmlDocument]];
    BOOL canvasIsCurrent = [self.svgWebKitController showAttributes:changedAttributes ofXMLElements:elementsByID];
    
    // Look for the same objects: isEqual: compares the content of elements
    NSHashTable<NSXMLElement *> * changedElements = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    for (NSXMLElement * element in elementsByID.allValues)
    {
        [changedElements addObject:element];
    }
    
    XMLOutlineView * outlineView = self.xmlOutlineController.xmlOutlineView;
    NSMutableIndexSet * changedRows = [NSMutableIndexSet indexSet];
    for (NSInteger row = 0; row < outlineView.numberOfRows; row++)
    {
        // The visibility checkbox of a text or comment shows the attribute of its parent
        NSXMLNode * node = [outlineView itemAtRow:row];
        if ([changedElements containsObject:(NSXMLElement *)((node.kind == NSXMLElementKind) ? node : node.parent)])
        {
            [changedRows addIndex:row];
        }
    }
    [outlineView reloadDataForRowIndexes:changedRows
            columnIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, outlineView.numberOfColumns)]];
    if ([MacSVGElementLock canChangeByCommands:commands])
    {
        [self.xmlOutlineController reloadCheckboxes];       // also of everything in the element
        [self updateHandles];
    }
    
    // Leave the table alone if it shows another element, because someone may be typing there
    NSXMLElement * elementInTable = self.xmlAttributesTableController.xmlElementForAttributesTable;
    if (elementInTable != nil && [changedElements containsObject:elementInTable])
    {
        if (self.editorUIFrameController.isShowingChangesOfOthers)
        {
            [self.xmlAttributesTableController showChangesOfOthersInElement:elementInTable];
        }
        else
        {
            [self.xmlAttributesTableController reloadView];
        }
        [self.editorUIFrameController.attributeEditorController attributesDidChange];
    }
    // The color editor also shows the gradients, which are not in the table
    [self.editorUIFrameController.attributeEditorPlugInController attributesDidChange];
    // For a <use> element, the image editor shows the image, which is not in the table
    [self.editorUIFrameController.elementEditorPlugInController attributesDidChange];
    [self.animationTimelineView reloadData];
    
    if (canvasIsCurrent)
    {
        if (self.creatingNewElement == NO)
        {
            [self.svgWebKitController updateSelections];    // a shape has no handles while it is being drawn
        }
        for (NSXMLElement * element in changedElements)
        {
            [self.svgWebKitController updatePointHandlesOfXMLElement:element];
        }
    }
    else
    {
        [self.svgWebKitController reloadView];
    }
}

// ================================================================

// Shows a document in which nodes were added, removed or moved. What was selected and expanded in the outline
// stays so, except nodes that are gone.
// Leaves out the nodes that are not in the document anymore. If there is another element with the same macsvgid,
// such as after Undo and Redo, uses that one.
- (void)keepNodes:(NSMutableArray *)nodes1 andNodes:(NSMutableArray *)nodes2 inXMLDocument:(NSXMLDocument *)xmlDocument
{
    NSMutableSet<NSString *> * missing = [NSMutableSet set];
    for (NSXMLNode * node in [nodes1 arrayByAddingObjectsFromArray:nodes2])
    {
        NSString * macsvgid = (node.kind == NSXMLElementKind && node.rootDocument != xmlDocument) ?
                [(NSXMLElement *)node attributeForName:@"macsvgid"].stringValue : nil;
        if (macsvgid != nil)
        {
            [missing addObject:macsvgid];
        }
    }
    NSDictionary<NSString *, NSXMLElement *> * replacements = [xmlDocument elementsWithMacsvgids:missing];
    
    for (NSMutableArray * nodes in @[nodes1, nodes2])
    {
        for (NSInteger i = nodes.count - 1; i >= 0; i--)
        {
            NSXMLNode * node = nodes[i];
            if (node.rootDocument == xmlDocument)
            {
                continue;
            }
            NSString * macsvgid = (node.kind == NSXMLElementKind) ? [(NSXMLElement *)node attributeForName:@"macsvgid"].stringValue : nil;
            NSXMLElement * replacement = (macsvgid != nil) ? replacements[macsvgid] : nil;
            if (replacement != nil)
            {
                nodes[i] = replacement;
            }
            else
            {
                [nodes removeObjectAtIndex:i];
            }
        }
    }
}

// Shows another XML document with the same elements. What was selected and expanded in the outline stays so.
- (void)showReplacedDocument
{
    [self showStructureChangesByEditCommands:nil];
}

- (BOOL)isBusyWithDrag
{
    return self.creatingNewElement || (self.svgWebKitController.domMouseEventsController.mouseMode != MOUSE_DISENGAGED);
}

// The element in the attributes table, if it is still the selected one. Not the same object if there is a new document.
- (NSXMLElement *)elementInTableOfSelectedNodes:(NSArray *)selectedNodes
{
    NSString * macsvgid = [self.xmlAttributesTableController.xmlElementForAttributesTable attributeForName:@"macsvgid"].stringValue;
    NSXMLNode * node = selectedNodes.firstObject;
    NSXMLElement * element = (NSXMLElement *)((node.kind == NSXMLElementKind) ? node : node.parent);
    return (macsvgid != nil && element.kind == NSXMLElementKind &&
            [macsvgid isEqualToString:[element attributeForName:@"macsvgid"].stringValue]) ? element : nil;
}

// The elements that are selected with everything that the outline shows in them, as a click in the outline selects them
- (NSMutableArray<NSXMLNode *> *)nodesSelectedWithContents
{
    XMLOutlineView * outlineView = self.xmlOutlineController.xmlOutlineView;
    NSMutableArray<NSXMLNode *> * result = [NSMutableArray array];
    [outlineView.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger row, BOOL * stop)
    {
        NSIndexSet * rows = [self rowsInsideRow:row];
        if (rows.count > 0 && [outlineView.selectedRowIndexes containsIndexes:rows])
        {
            [result addObject:[outlineView itemAtRow:row]];
        }
    }];
    return result;
}

- (NSIndexSet *)rowsInsideRow:(NSInteger)row
{
    XMLOutlineView * outlineView = self.xmlOutlineController.xmlOutlineView;
    NSInteger end = row + 1;
    while (end < outlineView.numberOfRows && [outlineView levelForRow:end] > [outlineView levelForRow:row])
    {
        end++;
    }
    return [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(row + 1, end - row - 1)];
}

- (void)showStructureChangesByEditCommands:(MacSVGEditCommandList *)commands      // nil if everything can be different
{
    NSUInteger toolMode = self.currentToolMode;
    if (self.editorUIFrameController.isShowingChangesOfOthers == NO && self.creatingNewElement == NO &&
            (toolMode == toolModeArrowCursor || toolMode == toolModeCrosshairCursor || toolMode == toolModePlugin))
    {
        // Such as a color stop, which the color editor adds or deletes for the selected element
        [self.editorUIFrameController keepEditorDuringChanges:^{
            [self updateViewsForStructureChanges:commands];
        }];
    }
    else
    {
        [self updateViewsForStructureChanges:commands];
    }
}

- (void)updateViewsForStructureChanges:(MacSVGEditCommandList *)commands
{
    XMLOutlineView * outlineView = self.xmlOutlineController.xmlOutlineView;
    NSXMLDocument * xmlDocument = [self.document svgXmlDocument];
    
    NSMutableArray * selectedNodes = [NSMutableArray array];
    NSMutableArray * expandedNodes = [NSMutableArray array];
    for (NSInteger row = 0; row < outlineView.numberOfRows; row++)
    {
        NSXMLNode * node = [outlineView itemAtRow:row];
        if ([outlineView isRowSelected:row])
        {
            [selectedNodes addObject:node];
        }
        // After a change, isItemExpanded: can say NO for an element whose content changed even though its
        // children are showing, so look at the rows too
        BOOL showsChildren = (row + 1 < outlineView.numberOfRows) &&
                ([outlineView levelForRow:row + 1] > [outlineView levelForRow:row]);
        if (showsChildren || [outlineView isItemExpanded:node])
        {
            [expandedNodes addObject:node];
        }
    }
    
    BOOL isChangeOfOthers = self.editorUIFrameController.isShowingChangesOfOthers;
    NSMutableArray * nodesWithContents = isChangeOfOthers ? [self nodesSelectedWithContents] : [NSMutableArray array];

    [self keepNodes:selectedNodes andNodes:expandedNodes inXMLDocument:xmlDocument];
    [self keepNodes:nodesWithContents andNodes:[NSMutableArray array] inXMLDocument:xmlDocument];
    
    NSXMLElement * keptElement = isChangeOfOthers ?
            [self elementInTableOfSelectedNodes:selectedNodes] : nil;
    self.xmlAttributesTableController.isKeepingElement = (keptElement != nil);
    // Loading and expanding the rows selects others for a moment. For the editors, that is not another selection.
    self.xmlOutlineController.keepCurrentEditorDisplayed = (keptElement != nil);
    
    [self.svgXMLDOMSelectionManager setSelectedXMLElements:@[]];
    [self.xmlOutlineController reloadView];
    [self.xmlAttributesTableController reloadView];
    if (commands == nil || [self.svgWebKitController showElementsOfEditCommands:commands] == NO)
    {
        [self.svgWebKitController reloadView];
    }
    [self.animationTimelineView reloadData];
    
    for (NSXMLNode * node in expandedNodes)
    {
        [outlineView expandItem:node];
    }
    // What someone else added to a selected group belongs to the selection
    for (NSXMLNode * node in nodesWithContents)
    {
        NSInteger row = [outlineView rowForItem:node];
        [((row >= 0) ? [self rowsInsideRow:row] : [NSIndexSet indexSet]) enumerateIndexesUsingBlock:^(NSUInteger index, BOOL * stop)
        {
            NSXMLNode * innerNode = [outlineView itemAtRow:index];
            if ([selectedNodes indexOfObjectIdenticalTo:innerNode] == NSNotFound)
            {
                [selectedNodes addObject:innerNode];
            }
        }];
    }
    [outlineView setSelectedItems:selectedNodes];
    if (keptElement != nil)
    {
        self.xmlOutlineController.keepCurrentEditorDisplayed = NO;
        [self.xmlOutlineController updateRowIcons];
    }
    [self.svgXMLDOMSelectionManager setSelectedXMLElements:selectedNodes];
    [self updateSelections];

    if (keptElement != nil)
    {
        self.xmlAttributesTableController.isKeepingElement = NO;
        [self.xmlAttributesTableController showChangesOfOthersInElement:keptElement];
        [self.editorUIFrameController.textEditorController textDidChangeByOthers];
    }

    // The table keeps its selection if it shows the same element, so the editors would not notice
    [self.editorUIFrameController.attributeEditorPlugInController attributesDidChange];
    [self.editorUIFrameController.attributeEditorController attributesDidChange];
    [self.editorUIFrameController.elementEditorPlugInController attributesDidChange];
}

// ================================================================

- (id<MacSVGCanvas>)canvas
{
    return self.svgWebKitController;
}

// ================================================================

- (void)toolSettingsDidFinish:(id)sender
{
    [self.toolSettingsPopover close];
    [self reloadWebView];
}

// ================================================================

- (void)updateSelections
{
    [self reloadAttributesTableData];
    
    [self.svgWebKitController updateSelections];
    
    //[self enableEditMenuItems];
    
    [self performSelector:@selector(enableEditMenuItems) withObject:NULL afterDelay:0.1f];
}

// ================================================================

- (void) updateXMLOutlineViewSelections
{
    [self.xmlOutlineController setSelectedXMLDOMElements:
            self.svgXMLDOMSelectionManager.selectedElementsManager.selectedElementsArray];

    [self enableEditMenuItems];
}

// ================================================================

- (void) revealElementInXMLOutline:(NSXMLElement *)aElement
{
    NSXMLElement * parentElement = aElement;
    
    while (parentElement != NULL)
    {
        [self.xmlOutlineController.xmlOutlineView expandItem:parentElement];
        
        parentElement = (NSXMLElement *)parentElement.parent;
    }
}

//==================================================================================
//	currentSelectionNodes
//==================================================================================

- (NSArray *)currentSelectionNodes
{
    // elements selected on the drawing, plus any nodes selected in the outline
    MacSVGDocument * macSVGDocument = self.document;
    NSXMLDocument * svgXmlDocument = macSVGDocument.svgXmlDocument;
    XMLOutlineView * xmlOutlineView = self.xmlOutlineController.xmlOutlineView;

    NSMutableArray * nodesArray = [NSMutableArray array];

    for (NSDictionary * elementDictionary in [self.svgXMLDOMSelectionManager.selectedElementsManager selectedElementsArray])
    {
        NSXMLNode * aNode = elementDictionary[@"xmlElement"];
        if ((aNode.rootDocument == svgXmlDocument) && ([nodesArray indexOfObjectIdenticalTo:aNode] == NSNotFound))
        {
            [nodesArray addObject:aNode];
        }
    }

    [xmlOutlineView.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger row, BOOL *stop)
    {
        NSXMLNode * aNode = [xmlOutlineView itemAtRow:row];
        if ((aNode != NULL) && ([nodesArray indexOfObjectIdenticalTo:aNode] == NSNotFound))
        {
            [nodesArray addObject:aNode];
        }
    }];

    return nodesArray;
}

//==================================================================================
//	expandOutlineToNodes:
//==================================================================================

- (void)expandOutlineToNodes:(NSArray *)nodesArray
{
    // expand the parents of the nodes, and make sure their rows are selected
    XMLOutlineView * xmlOutlineView = self.xmlOutlineController.xmlOutlineView;

    for (NSXMLNode * aNode in nodesArray)
    {
        NSMutableArray * ancestorsArray = [NSMutableArray array];

        for (NSXMLNode * parentNode = aNode.parent; parentNode.kind == NSXMLElementKind; parentNode = parentNode.parent)
        {
            [ancestorsArray insertObject:parentNode atIndex:0];
        }

        for (NSXMLNode * ancestorNode in ancestorsArray)
        {
            [xmlOutlineView expandItem:ancestorNode];
        }
    }

    NSMutableIndexSet * rowIndexSet = [xmlOutlineView.selectedRowIndexes mutableCopy];

    for (NSXMLNode * aNode in nodesArray)
    {
        NSInteger row = [xmlOutlineView rowForItem:aNode];
        if (row != -1)
        {
            [rowIndexSet addIndex:row];
        }
    }

    if ([rowIndexSet isEqualToIndexSet:xmlOutlineView.selectedRowIndexes] == NO)
    {
        [xmlOutlineView selectRowIndexes:rowIndexSet byExtendingSelection:NO];
    }
}

//==================================================================================
//	revealSelectedItemsInOutline:
//==================================================================================

- (IBAction)revealSelectedItemsInOutline:(id)sender
{
    NSArray * nodesArray = [self currentSelectionNodes];

    if (nodesArray.count == 0)
    {
        NSBeep();
        return;
    }

    [self expandOutlineToNodes:nodesArray];

    XMLOutlineView * xmlOutlineView = self.xmlOutlineController.xmlOutlineView;
    NSUInteger firstRow = xmlOutlineView.selectedRowIndexes.firstIndex;

    if (firstRow != NSNotFound)
    {
        [xmlOutlineView scrollRowToVisible:firstRow];
    }
}

//==================================================================================
//	menuNeedsUpdate:
//==================================================================================

- (void)menuNeedsUpdate:(NSMenu *)menu
{
    // delegate of the Edit menu, which does not enable its items automatically
    NSMenuItem * revealMenuItem = [menu itemWithTitle:@"Reveal Selected Items in Outline"];
    revealMenuItem.enabled = ([self currentSelectionNodes].count > 0);

    [self updateCutAndCopyMenuItems];
    [self updateResponderChainItemsInMenu:menu];
}

//==================================================================================
//	updateResponderChainItemsInMenu:
//==================================================================================

// These items belong to whatever is in use, so they are checked as a menu that enables its items
// automatically does it. Otherwise they would stay as they were in the last window that has such a menu.
// The window also sets their titles, such as Undo Move.

- (void)updateResponderChainItemsInMenu:(NSMenu *)menu
{
    for (NSMenuItem * menuItem in menu.itemArray)
    {
        SEL action = menuItem.action;
        if (action != @selector(undo:) && action != @selector(redo:) && action != @selector(delete:) &&
                action != @selector(selectAll:) && action != @selector(selectNone:))
        {
            continue;
        }

        id target = [NSApp targetForAction:action to:menuItem.target from:menuItem];
        BOOL isEnabled = (target != nil);
        if ([target respondsToSelector:@selector(validateMenuItem:)])
        {
            isEnabled = [target validateMenuItem:menuItem];
        }
        else if ([target respondsToSelector:@selector(validateUserInterfaceItem:)])
        {
            isEnabled = [target validateUserInterfaceItem:menuItem];
        }
        menuItem.enabled = isEnabled;
    }
}

//==================================================================================
//	updateCutAndCopyMenuItems
//==================================================================================

// Cut and Copy normally act on the selected elements of this document. When another window is key,
// such as the About panel, a sheet or an editor window, they belong to the text selected there.

- (void)updateCutAndCopyMenuItems
{
    NSWindow * keyWindow = NSApp.keyWindow;

    if ((keyWindow == nil) || (keyWindow == self.window))
    {
        [self enableEditMenuItems];
        return;
    }

    NSResponder * firstResponder = keyWindow.firstResponder;

    BOOL canCopy = [firstResponder respondsToSelector:@selector(copy:)];
    BOOL canCut = [firstResponder respondsToSelector:@selector(cut:)];

    if ([firstResponder isKindOfClass:[NSText class]] == YES)
    {
        NSText * text = (NSText *)firstResponder;
        BOOL hasSelection = (text.selectedRange.length > 0);
        canCopy = canCopy && hasSelection;
        canCut = canCut && hasSelection && text.editable;
    }

    NSMenu * editMenu = [NSApp.mainMenu itemWithTitle:@"Edit"].submenu;

    NSMenuItem * cutMenuItem = [editMenu itemWithTitle:@"Cut"];
    cutMenuItem.target = self;
    cutMenuItem.action = @selector(cut:);
    cutMenuItem.enabled = canCut;

    NSMenuItem * copyMenuItem = [editMenu itemWithTitle:@"Copy"];
    copyMenuItem.target = self;
    copyMenuItem.action = @selector(copy:);
    copyMenuItem.enabled = canCopy;
}

//==================================================================================
//	pasteboardContainsElements
//==================================================================================

- (BOOL)pasteboardContainsElements
{
    NSArray * stringsArray = [[NSPasteboard generalPasteboard] readObjectsForClasses:@[[NSString class]] options:@{}];

    for (NSString * aString in stringsArray)
    {
        NSString * trimmedString = [aString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];

        if ([trimmedString hasPrefix:@"<"] == YES)
        {
            if ([self elementsFromPasteboardString:trimmedString].count > 0)
            {
                return YES;
            }
        }
    }

    return NO;
}

//==================================================================================
//	canvasContextMenuItems
//==================================================================================

- (NSMenuItem *)canvasMenuItemWithTitle:(NSString *)title action:(SEL)action enabled:(BOOL)enabled
{
    // an item with no action is shown disabled
    NSMenuItem * menuItem = [[NSMenuItem alloc] initWithTitle:title action:(enabled ? action : NULL) keyEquivalent:@""];
    menuItem.target = enabled ? self : NULL;
    menuItem.enabled = enabled;
    return menuItem;
}

//==================================================================================
//	jump to referenced elements
//==================================================================================

- (NSArray<NSString *> *)referencedIDsInAttribute:(NSXMLNode *)attributeNode
{
    // the ids that one attribute refers to: url(#id), href="#id", begin="id.end"
    NSString * name = attributeNode.name;
    NSString * value = attributeNode.stringValue;
    if (value.length == 0)
    {
        return @[];
    }

    NSString * pattern = @"url\\(\\s*['\"]?#([^)'\"\\s]+)";
    if ([name isEqualToString:@"href"] || [name isEqualToString:@"xlink:href"])
    {
        // url(#id) is not valid here, but offer the jump so the mistake can be found
        pattern = @"^\\s*(?:url\\(\\s*['\"]?)?#([^)'\"\\s]+)";
    }
    else if ([name isEqualToString:@"begin"] || [name isEqualToString:@"end"])
    {
        pattern = @"(?:^|;)\\s*([A-Za-z_][\\w\\-]*)\\.[A-Za-z]";
    }

    NSRegularExpression * regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSMutableArray * result = [NSMutableArray array];
    for (NSTextCheckingResult * match in [regex matchesInString:value options:0 range:NSMakeRange(0, value.length)])
    {
        [result addObject:[value substringWithRange:[match rangeAtIndex:1]]];
    }
    return result;
}

- (NSXMLElement *)xmlElementWithID:(NSString *)elementID inElement:(NSXMLElement *)element
{
    if ([[element attributeForName:@"id"].stringValue isEqualToString:elementID] ||
            [[element attributeForName:@"xml:id"].stringValue isEqualToString:elementID])
    {
        return element;
    }
    for (NSXMLNode * childNode in element.children)
    {
        if (childNode.kind == NSXMLElementKind)
        {
            NSXMLElement * found = [self xmlElementWithID:elementID inElement:(NSXMLElement *)childNode];
            if (found != NULL)
            {
                return found;
            }
        }
    }
    return NULL;
}

// menu items which select the elements referred to by the attributes
- (NSArray<NSMenuItem *> *)referenceMenuItemsForAttributes:(NSArray<NSXMLNode *> *)attributeNodes
{
    MacSVGDocument * macSVGDocument = self.document;
    NSXMLElement * rootElement = [macSVGDocument.svgXmlDocument rootElement];

    NSMutableArray * menuItems = [NSMutableArray array];
    NSMutableSet * listedIDs = [NSMutableSet set];

    for (NSXMLNode * attributeNode in attributeNodes)
    {
        for (NSString * elementID in [self referencedIDsInAttribute:attributeNode])
        {
            NSXMLElement * target = [self xmlElementWithID:elementID inElement:rootElement];
            if ((target == NULL) || [listedIDs containsObject:elementID])
            {
                continue;
            }
            [listedIDs addObject:elementID];

            NSString * title = [NSString stringWithFormat:@"Go to #%@ (%@)", elementID, target.name];
            if ([attributeNode.name hasSuffix:@"href"] && [attributeNode.stringValue containsString:@"url("])
            {
                title = [title stringByAppendingFormat:@" \u2013 invalid %@, use #%@", attributeNode.name, elementID];
            }
            NSMenuItem * menuItem = [self canvasMenuItemWithTitle:title
                    action:@selector(jumpToReferencedElement:) enabled:YES];
            menuItem.representedObject = target;
            [menuItems addObject:menuItem];
        }
    }

    return menuItems;
}

- (IBAction)jumpToReferencedElement:(id)sender
{
    NSXMLElement * target = ((NSMenuItem *)sender).representedObject;
    NSOutlineView * outlineView = self.xmlOutlineController.xmlOutlineView;

    [self.window makeKeyAndOrderFront:self];
    [self expandElementInOutline:target];
    [self.window makeFirstResponder:outlineView];

    NSInteger row = [outlineView rowForItem:target];
    if (row < 0)
    {
        NSBeep();
        return;
    }

    // select the element as a click on its row would
    NSIndexSet * rowIndexes = [self.xmlOutlineController outlineView:outlineView
            selectionIndexesForProposedSelection:[NSIndexSet indexSetWithIndex:row]];
    [outlineView selectRowIndexes:rowIndexes byExtendingSelection:NO];
    [outlineView scrollRowToVisible:row];
}

- (NSArray *)canvasContextMenuItems
{
    // editing commands for the right-click menu of the drawing
    MacSVGDocument * macSVGDocument = self.document;
    NSXMLElement * rootElement = [macSVGDocument.svgXmlDocument rootElement];

    NSArray * nodesArray = [self currentSelectionNodes];
    BOOL hasSelection = (nodesArray.count > 0);
    BOOL canEdit = (self.editorState.isViewOnly == NO);
    BOOL canRemove = canEdit && hasSelection && ([nodesArray indexOfObjectIdenticalTo:rootElement] == NSNotFound);

    return @[
        [self canvasMenuItemWithTitle:@"Cut" action:@selector(cutFromCanvasMenu:) enabled:canRemove],
        [self canvasMenuItemWithTitle:@"Copy" action:@selector(copyFromCanvasMenu:) enabled:hasSelection],
        [self canvasMenuItemWithTitle:@"Paste" action:@selector(pasteFromCanvasMenu:) enabled:canEdit && [self pasteboardContainsElements]],
        [self canvasMenuItemWithTitle:@"Delete" action:@selector(deleteFromCanvasMenu:) enabled:canRemove],
        [self canvasMenuItemWithTitle:@"Duplicate" action:@selector(duplicateFromCanvasMenu:) enabled:canRemove],
        [NSMenuItem separatorItem],
        [self canvasMenuItemWithTitle:@"Reveal in Outline" action:@selector(revealSelectedItemsInOutline:) enabled:hasSelection],
    ];
}

//==================================================================================
//	canvas context menu actions
//==================================================================================

- (void)prepareOutlineForCanvasMenuCommand
{
    // the existing editing actions work on the rows selected in the outline
    [self.window makeKeyAndOrderFront:self];
    [self expandOutlineToNodes:[self currentSelectionNodes]];
    [self.window makeFirstResponder:self.xmlOutlineController.xmlOutlineView];
}

- (IBAction)cutFromCanvasMenu:(id)sender
{
    if ([self refusesEditing])
    {
        return;
    }
    [self prepareOutlineForCanvasMenuCommand];
    [self copyXMLElements:sender];
    [self.xmlOutlineController deleteSelectedNodesWithActionName:@"Cut"];
}

- (IBAction)copyFromCanvasMenu:(id)sender
{
    [self prepareOutlineForCanvasMenuCommand];
    [self copyXMLElements:sender];
}

- (IBAction)pasteFromCanvasMenu:(id)sender
{
    [self prepareOutlineForCanvasMenuCommand];
    self.pastingFromCanvasMenu = YES;
    [self paste:sender];
    self.pastingFromCanvasMenu = NO;
}

- (IBAction)deleteFromCanvasMenu:(id)sender
{
    [self prepareOutlineForCanvasMenuCommand];
    [self.xmlOutlineController deleteElementAction:sender];
}

- (IBAction)duplicateFromCanvasMenu:(id)sender
{
    [self prepareOutlineForCanvasMenuCommand];
    [self.xmlOutlineController duplicateElementAction:sender];
}

// ================================================================

- (NSString *)windowTitleForDocumentDisplayName:(NSString *)displayName
{
    NSString * title = [super windowTitleForDocumentDisplayName:displayName];
    NSString * size = ((MacSVGDocument *)self.document).documentSize.text;
    return (size != nil) ? [NSString stringWithFormat:@"%@ (%@)", title, size] : title;
}

// ================================================================

- (void)windowWillClose:(NSNotification *)notification
{
    [((MacSVGDocument *)self.document).documentSize stop];

    if (modifierKeyMonitor != NULL)
    {
        [NSEvent removeMonitor:modifierKeyMonitor];
        modifierKeyMonitor = NULL;
    }
    
    // a paste or a duplication that still waits for the drawing to load
    MacSVGDocument * macSVGDocument = self.document;
    if (self.svgLoadFinishedObserver != NULL)
    {
        [[NSNotificationCenter defaultCenter] removeObserver:self.svgLoadFinishedObserver];
        self.svgLoadFinishedObserver = NULL;
    }

    for (MacSVGPlugin * macSVGPlugin in self.pluginsArray)
    {
        [macSVGPlugin documentWindowIsClosing];
    }

    // these windows change this document only
    [self.filterGeneratorWindowController close];
    [self.animationHelperWindowController close];
    
    [self.svgWebKitController willCloseSVGWebView];
}

// ================================================================

- (NSArray *)selectedItemsInOutlineView
{
    NSArray * selectedItems = [self.xmlOutlineController selectedItems];
    return selectedItems;
}

// ================================================================

- (BOOL)changeWithEditCommands:(MacSVGEditCommandList *)commands actionName:(NSString *)actionName
{
    NSError * error = nil;
    BOOL changed = [self.document changeWithEditCommands:commands actionName:actionName gesture:nil error:&error];
    if (changed == NO)
    {
        NSLog(@"%@ is not possible: %@", actionName, error);
    }
    return changed;
}

// ================================================================

- (void)endPolylineDrawing
{
    [self.svgWebKitController.domMouseEventsController endPolylineDrawing];
}

// ================================================================

- (void)endLineDrawing
{
    [self.svgWebKitController.domMouseEventsController endLineDrawing];
}

// ================================================================

- (void)endPathDrawing
{
    [self.svgWebKitController.domMouseEventsController endPathDrawing];
}

// ================================================================

- (void)endCrosshairCursorEditing
{
    [self.svgWebKitController.domMouseEventsController.svgPathEditor removePathHandles];
    [self.svgWebKitController.domMouseEventsController.svgPolylineEditor removePolylineHandles];
    [self.svgWebKitController.domMouseEventsController.svgLineEditor removeLineHandles];
}

// ================================================================

- (void)setToolMode:(NSUInteger)newToolMode
{
    if ((newToolMode < toolModeArrowCursor) || (newToolMode > toolModeFreehand) ||
            (self.editorState.isViewOnly && MacSVGIsViewingToolMode(newToolMode) == NO))
    {
        newToolMode = toolModeArrowCursor;
    }
    
    NSUInteger previousToolMode = self.currentToolMode;
    
    switch (previousToolMode) 
    {
        case toolModePolyline:
            if (newToolMode != toolModePolyline)
            {
                [self endPolylineDrawing];
            }
            break;
        case toolModePolygon:
            if (newToolMode != toolModePolygon)
            {
                [self endPolylineDrawing];
            }
            break;
        case toolModeLine:
            if (newToolMode != toolModeLine)
            {
                [self endLineDrawing];
            }
            break;
        case toolModePath:
            {
                [self endPathDrawing];
            }
            break;
        case toolModeCrosshairCursor:
            if (newToolMode != toolModeCrosshairCursor)
            {
                [self endCrosshairCursorEditing];
            }
            break;
        default:
            break;
    }

    self.currentToolMode = newToolMode;
    self.editorState.transformToolActive = NO;
    (self.svgWebKitController.domMouseEventsController).mouseMode = MOUSE_DISENGAGED;

    if (self.currentToolMode != toolModePlugin)
    {
        // the Path Element Editor's Multi-Vertex Select overlay belongs to plug-in mode
        [self.svgXMLDOMSelectionManager.domSelectionControlsManager
                removeMacsvgTopGroupChildByID:@"_macsvg_multiVertexGroup"];

        [self showSettingsForCurrentToolMode];
    }
    
    if (previousToolMode == toolModeCrosshairCursor)
    {
        if (self.currentToolMode == toolModeArrowCursor)
        {
            NSInteger selectedElementCount = [self.svgXMLDOMSelectionManager.selectedElementsManager selectedElementsCount];
            if (selectedElementCount == 1)
            {
                NSXMLElement * selectedElement = [self.svgXMLDOMSelectionManager.selectedElementsManager xmlElementAtIndex:0];
                [self.svgXMLDOMSelectionManager selectXMLElement:selectedElement];
            }
        }
    }
    
    if (self.currentToolMode == toolModeCrosshairCursor)
    {
        NSInteger drawableSelectedElementCount = [self.svgXMLDOMSelectionManager.selectedElementsManager drawableSelectedElementsCount]; // omit counting of non-drawable elements like 'animate', etc.
        if (drawableSelectedElementCount == 1)
        {
            NSXMLElement * selectedElement = [self.svgXMLDOMSelectionManager.selectedElementsManager xmlElementAtIndex:0];
            [self.svgXMLDOMSelectionManager selectXMLElement:selectedElement];
            
            NSString * elementName = selectedElement.name;
            
            if ([elementName isEqualToString:@"path"] == YES)
            {
                [self.svgWebKitController.domMouseEventsController
                        handleCrosshairToolSelectionForPathXMLElement:selectedElement
                        handleDOMElement:NULL];
            }
            else if ([elementName isEqualToString:@"polyline"] == YES)
            {
                //[self.svgWebKitController.domMouseEventsController
                //        handleCrosshairToolSelectionForPolylineElement:selectedElement];

                [self.svgWebKitController.domMouseEventsController
                        handleCrosshairToolSelectionForPolylineXMLElement:selectedElement
                        handleDOMElement:NULL];
            }
            else if ([elementName isEqualToString:@"polygon"] == YES)
            {
                //[self.svgWebKitController.domMouseEventsController
                //        handleCrosshairToolSelectionForPolylineElement:selectedElement];

                [self.svgWebKitController.domMouseEventsController
                        handleCrosshairToolSelectionForPolylineXMLElement:selectedElement
                        handleDOMElement:NULL];
            }
            else if ([elementName isEqualToString:@"line"] == YES)
            {
                //[self.svgWebKitController.domMouseEventsController
                //        handleCrosshairToolSelectionForPolylineElement:selectedElement];

                [self.svgWebKitController.domMouseEventsController
                        handleCrosshairToolSelectionForLineXMLElement:selectedElement
                        handleDOMElement:NULL];
            }
        }
    }

    self.svgXMLDOMSelectionManager.activeXMLElement = NULL;
    
    [self restoreSettingsForTool];
    
    NSOutlineView * svgXmlOutlineView = self.xmlOutlineController.xmlOutlineView;
    
    if ((self.editorUIFrameController.isShowingChangesOfOthers == NO) && (outlinePane.isSearching == NO))     // someone may be typing
    {
        [svgXmlOutlineView.window makeFirstResponder:svgXmlOutlineView];
    }

    [self setWebViewCursor];
}

// ================================================================

- (void)setWebViewCursor
{
    NSString * cursorName = @"crosshair";
    
    switch (self.currentToolMode)
    {
        case toolModeArrowCursor:
            {
                cursorName = @"default";
            }
            break;
        case toolModeCrosshairCursor:
            {
                cursorName = @"crosshair";
            }
            break;
        case toolModeText:
            {
                cursorName = @"default";
            }
            break;
        case toolModePlugin:
            {
                cursorName = @"pointer";
            }
            break;
        case toolModeMagnifier:
            {
                BOOL optionKeyDown = (([NSEvent modifierFlags] & NSEventModifierFlagOption) != 0);
                cursorName = (optionKeyDown == YES) ? @"zoom-out" : @"zoom-in";
            }
            break;
        case toolModeHand:
            {
                cursorName = @"grab";
            }
            break;
        case toolModeFreehand:
            {
                cursorName = @"crosshair";
            }
            break;
        default:
                cursorName = @"crosshair";
            break;
    }

    [self setWebViewCursorNamed:cursorName];
}

//==================================================================================
// setWebViewCursorNamed:
//==================================================================================

- (void)setWebViewCursorNamed:(NSString *)cursorName
{
    DOMDocument * domDocument = (self.svgWebKitController.svgWebView).mainFrame.DOMDocument;
    DOMElement * svgElement = NULL;
	DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length > 0)
    {
        DOMNode * svgElementNode = [svgElementsList item:0];
        svgElement = (DOMElement *)svgElementNode;
        [svgElement setAttribute:@"cursor" value:cursorName];
    }
}

// ================================================================

- (void)selectXMLElement:(NSXMLElement *)selectedElement
{
    [self.svgXMLDOMSelectionManager selectXMLElement:selectedElement];
}

// ================================================================
// transformToolButtonAction:
// ================================================================

- (IBAction)transformToolButtonAction:(id)sender
{
    if ([self refusesEditing])
    {
        return;
    }
    // clicking the tool while it is active steps to the next transform mode
    MacSVGPlugin * activeTransformPlugin = [self transformAttributeEditorPlugin];
    if ((activeTransformPlugin != NULL) && (self.currentToolMode == toolModePlugin))
    {
        NSInteger nextMode = ([(id<TransformAttributeEditorControlling>)activeTransformPlugin currentTransformToolModeNumber] % 5) + 1;
        [(id<TransformAttributeEditorControlling>)activeTransformPlugin selectTransformToolMode:nextMode];
        [self updateTransformToolButtonForMode:nextMode];
        return;
    }
    
    self.editorState.transformToolActive = NO;
    
    SelectedElementsManager * selectedElementsManager = self.svgXMLDOMSelectionManager.selectedElementsManager;
    NSDictionary * validElements = self.svgXMLDOMSelectionManager.domSelectionControlsManager.validElementsForTransformDictionary;
    
    // use the first selected element that can have a transform attribute
    NSXMLElement * selectedElement = NULL;
    NSUInteger selectedElementCount = [selectedElementsManager selectedElementsCount];
    for (NSUInteger index = 0; index < selectedElementCount; index++)
    {
        NSXMLElement * candidateElement = [selectedElementsManager xmlElementAtIndex:index];
        if (validElements[candidateElement.name] != NULL)
        {
            selectedElement = candidateElement;
            break;
        }
    }
    
    if (selectedElement == NULL)
    {
        NSBeep();       // nothing selected that can have a transform attribute
        return;
    }
    
    if ([selectedElement attributeForName:@"transform"] == NULL)
    {
        MacSVGEditCommandList * commands = [[MacSVGEditCommandList alloc] initWithElement:selectedElement attribute:@"transform" value:@""];
        if ([self changeWithEditCommands:commands actionName:@"Add Attribute"] == NO)
        {
            NSBeep();
            return;
        }
    }
    
    // select the element again so the attributes table lists the new attribute. Don't reload the web view:
    // it loads asynchronously, so the editor would be given an element from the page being replaced,
    // and an empty transform attribute doesn't change the drawing anyway.
    [self.svgXMLDOMSelectionManager selectXMLElement:selectedElement];
    
    // selecting the transform row makes the Transform Attribute Editor appear in the editor panel
    XMLAttributesTableController * attributesTableController = self.xmlAttributesTableController;
    NSMutableArray * attributesArray = attributesTableController.xmlAttributesArray;
    for (NSUInteger rowIndex = 0; rowIndex < attributesArray.count; rowIndex++)
    {
        NSDictionary * attributeDictionary = attributesArray[rowIndex];
        if ([attributeDictionary[@"name"] isEqualToString:@"transform"] == YES)
        {
            [attributesTableController.xmlAttributesTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:rowIndex]
                    byExtendingSelection:NO];
            break;
        }
    }
    
    MacSVGPlugin * transformPlugin = [self transformAttributeEditorPlugin];
    if (transformPlugin == NULL)
    {
        return;
    }
    
    // if no mode has been chosen yet, start with translate
    NSInteger transformMode = [(id<TransformAttributeEditorControlling>)transformPlugin currentTransformToolModeNumber];
    if ((transformMode < 1) || (transformMode > 5))
    {
        transformMode = 1;
    }
    
    // canvas mouse events go to the plugin while it has the tool
    [self setToolMode:toolModePlugin];
    [(id<TransformAttributeEditorControlling>)transformPlugin selectTransformToolMode:transformMode];
    [self updateTransformToolButtonForMode:transformMode];
}

// ================================================================
// transformAttributeEditorPlugin
// ================================================================

// the Transform Attribute Editor, if it is the plugin currently showing in the editor panel
- (MacSVGPlugin *)transformAttributeEditorPlugin
{
    MacSVGPlugin * currentPlugin = [self.editorUIFrameController currentPlugin];
    
    if ([[currentPlugin pluginName] isEqualToString:@"Transform Attribute Editor"] == YES)
    {
        if ([currentPlugin respondsToSelector:@selector(selectTransformToolMode:)] == YES)
        {
            return currentPlugin;
        }
    }
    
    return NULL;
}

// ================================================================
// updateTransformToolButtonForMode:
// ================================================================

// shows the icon for the current transform mode (1 = translate ... 5 = skewY) and highlights the tool
- (void)updateTransformToolButtonForMode:(NSInteger)transformMode
{
    if ((transformMode >= 1) && (transformMode <= 5))
    {
        self.editorState.transformToolMode = transformMode;
    }
    
    if (self.currentToolMode == toolModePlugin)
    {
        self.editorState.transformToolActive = ([self transformAttributeEditorPlugin] != NULL);
    }
}

// ================================================================

- (void)beginPluginEditorToolMode
{
    [self setToolMode:toolModePlugin];
    
    if ([self transformAttributeEditorPlugin] != NULL)
    {
        [self updateTransformToolButtonForMode:[(id<TransformAttributeEditorControlling>)[self transformAttributeEditorPlugin] currentTransformToolModeNumber]];
    }
}

// ================================================================

- (void)beginArrowToolMode
{
    [self setToolMode:toolModeArrowCursor];
}

// ================================================================

- (void)beginCrosshairToolMode
{
    [self setToolMode:toolModeCrosshairCursor];
}

// ================================================================

- (void) addDOMElementForXMLElement:(NSXMLElement *)aElement
{
    [self.svgWebKitController addDOMElementForXMLElement:aElement];
}

// ================================================================

// ================================================================

- (void)setColorWellPosition:(NSColorWell *)aColorWell row:(NSUInteger)row
        column:(NSUInteger)column
{
    NSView * parentView = aColorWell.superview;
    NSRect parentFrame = parentView.frame;
    
    float widthFloat = parentFrame.size.width / 4.0f;
    NSUInteger width = (NSUInteger)widthFloat;
    
    NSRect newFrame = aColorWell.frame;
    newFrame.origin.x = column * width;
    newFrame.size.width = width;
    aColorWell.frame = newFrame;
}

// ================================================================

/*
- (void) handlePluginEvent:(DOMEvent *)event
{
    [self.svgWebKitController.domMouseEventsController handlePluginEvent:event];

    [self.editorUIFrameController handlePluginEvent:event];
}
*/

// ================================================================

- (NSMutableArray *) contextMenuItemsForPlugin
{
    return [self.editorUIFrameController contextMenuItemsForPlugin];
}

// ================================================================

//==================================================================================
//	frame stepper
//==================================================================================

static NSString * const AnimationFramesPerSecondKey = @"AnimationFramesPerSecond";

// Adds the start, previous frame and next frame buttons to the bottom row of the timeline, and makes the frames per second field
- (void)setUpFrameSteppingControls
{
    NSInteger savedRate = [[NSUserDefaults standardUserDefaults] integerForKey:AnimationFramesPerSecondKey];
    self.animationFramesPerSecond = (savedRate >= 1 && savedRate <= 50) ? savedRate : 30;

    // the frame rate field lives in the timeline popover
    NSTextField * rateField = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 44, 20)];
    rateField.stringValue = [NSString stringWithFormat:@"%ld", (long)self.animationFramesPerSecond];
    rateField.toolTip = @"Frames per second: the size of one step. The export dialogs start from this rate (1 to 50).";
    rateField.target = self;
    rateField.action = @selector(framesPerSecondFieldAction:);
    self.framesPerSecondTextField = rateField;

    NSTextField * timeField = self.svgWebKitController.currentTimeTextField;
    NSView * header = timeField.superview;
    if (header == NULL)
    {
        return;
    }

    if ([timeField isKindOfClass:[MacSVGTimeField class]])
    {
        timeField.editable = YES;
        timeField.selectable = YES;
        timeField.bordered = YES;
        timeField.drawsBackground = YES;
        // a little taller than the plain label it replaces, so the border does not crowd the digits
        timeField.frame = NSInsetRect(timeField.frame, 0, -2);
        timeField.toolTip = @"Current time in seconds. Type a time and press Return to go there.";
        __weak SVGWebKitController * webKitController = self.svgWebKitController;
        ((MacSVGTimeField *)timeField).commitTime = ^(double seconds) {
            [webKitController seekAnimationToTime:seconds];
        };
    }

    // one row of five buttons in the same style: restart, go to start, previous frame, play/pause, next frame
    NSButton * restartButton = NULL;
    for (NSView * subview in header.subviews)
    {
        if ([subview isKindOfClass:[NSButton class]] && ((NSButton *)subview).action == @selector(restartAnimationButtonClicked:))
        {
            restartButton = (NSButton *)subview;
        }
    }
    NSButton * playPauseButton = self.pausePlayAnimationButton;

    // the box of the Animate checkbox is above the left edge of the first button in the bottom row
    for (NSView * subview in header.subviews)
    {
        if ([subview isKindOfClass:[NSButton class]] && ((NSButton *)subview).action == @selector(enableAnimationCheckboxAction:))
        {
            subview.frame = NSMakeRect(11, subview.frame.origin.y, subview.frame.size.width, subview.frame.size.height);
            timeField.frame = NSMakeRect(NSMaxX(subview.frame) + 2, timeField.frame.origin.y, 76, timeField.frame.size.height);
        }
    }

    NSArray * symbols = @[@"arrow.counterclockwise", @"backward.end.fill", @"backward.frame.fill", @"pause.fill", @"forward.frame.fill"];
    NSArray * tips = @[@"Restart: reload the SVG view, running scripts again from the beginning",
            @"Go to the start of the animation", @"Previous frame", @"Pause or resume the animation", @"Next frame"];
    NSArray * descriptions = @[@"Restart", @"Go to start", @"Previous frame", @"Pause or play", @"Next frame"];
    // below the list, and not in the round corner of the window
    CGFloat x = 12;
    CGFloat rowY = 1;
    CGFloat buttonHeight = MacSVGTimelinePaneController.bottomRowHeight - 2;
    for (NSInteger i = 0; i < 5; i++)
    {
        NSButton * button = (i == 0) ? restartButton : (i == 3) ? playPauseButton : NULL;
        if (button == NULL)
        {
            button = [[NSButton alloc] initWithFrame:NSZeroRect];
            [header addSubview:button];
            button.tag = (i == 1) ? 0 : (i == 2) ? 1 : 2;
            button.target = self;
            button.action = @selector(frameStepButtonClicked:);
        }
        button.bezelStyle = NSBezelStyleShadowlessSquare;
        button.bordered = YES;
        button.imagePosition = NSImageOnly;
        button.controlSize = NSControlSizeSmall;
        button.imageScaling = NSImageScaleProportionallyDown;
        button.frame = NSMakeRect(x, rowY, 22, buttonHeight);     // after the style, which can change the frame
        button.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
        button.toolTip = tips[i];
        if (i == 3)
        {
            button.image = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:YES];
        }
        else
        {
            button.image = [NSImage imageWithSystemSymbolName:symbols[i] accessibilityDescription:descriptions[i]];
        }
        button.accessibilityLabel = descriptions[i];
        x += 23;
    }

    // frame rate, export length and zoom are in a popover, which keeps this pane narrow
    NSButton * optionsButton = [[NSButton alloc] initWithFrame:NSMakeRect(x + 4, rowY, 22, buttonHeight)];
    optionsButton.bezelStyle = NSBezelStyleShadowlessSquare;
    optionsButton.imagePosition = NSImageOnly;
    optionsButton.controlSize = NSControlSizeSmall;
    optionsButton.image = [NSImage imageWithSystemSymbolName:@"slider.horizontal.3" accessibilityDescription:@"Timeline options"];
    optionsButton.imageScaling = NSImageScaleProportionallyDown;
    optionsButton.toolTip = @"Frame rate, export length and zoom";
    optionsButton.accessibilityLabel = @"Timeline options";
    optionsButton.target = self;
    optionsButton.action = @selector(showTimelinePopover:);
    optionsButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [header addSubview:optionsButton];

    // make sure the left pane of the timeline is wide enough to show them
    CGFloat neededWidth = MAX(NSMaxX(optionsButton.frame), NSMaxX(timeField.frame)) + 6;
    [splitViews setTimelineLabelsMinimumWidth:neededWidth];

    // the time field lost its place in the Tab key order when its style changed
    timeField.nextKeyView = self.animationTimelineView.labelScrollView;
}

// the popover: frames per second, export length, and horizontal zoom of the timeline
- (BOOL)loopsAtExportLength
{
    return [NSUserDefaults.standardUserDefaults boolForKey:@"TimelineLoopAtExportLength"];
}

- (void)timelinePopoverLoopChanged:(NSButton *)sender
{
    [NSUserDefaults.standardUserDefaults setBool:(sender.state == NSControlStateValueOn) forKey:@"TimelineLoopAtExportLength"];
}

- (void)buildTimelinePopover
{
    NSFont * smallFont = [NSFont systemFontOfSize:11];
    NSFont * headingFont = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];

    NSTextField * (^label)(NSString *, NSFont *) = ^NSTextField *(NSString * text, NSFont * font)
    {
        NSTextField * textField = [NSTextField labelWithString:text];
        textField.font = font;
        return textField;
    };
    NSButton * (^button)(NSString *, SEL) = ^NSButton *(NSString * title, SEL action)
    {
        NSButton * b = [NSButton buttonWithTitle:title target:self action:action];
        b.controlSize = NSControlSizeSmall;
        b.font = smallFont;
        return b;
    };
    NSStackView * (^row)(NSArray *) = ^NSStackView *(NSArray * views)
    {
        NSStackView * stack = [NSStackView stackViewWithViews:views];
        stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
        stack.spacing = 6;
        stack.alignment = NSLayoutAttributeCenterY;
        return stack;
    };

    // frame rate: the field the stepper uses
    self.framesPerSecondTextField.frame = NSMakeRect(0, 0, 44, 20);
    [self.framesPerSecondTextField.widthAnchor constraintEqualToConstant:44].active = YES;
    self.framesPerSecondTextField.alignment = NSTextAlignmentRight;
    self.framesPerSecondTextField.font = smallFont;

    self.exportLengthStatusLabel = label(@"", smallFont);
    self.exportLengthStatusLabel.textColor = NSColor.secondaryLabelColor;
    self.exportLengthTextField = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 60, 20)];
    self.exportLengthTextField.font = smallFont;
    self.exportLengthTextField.alignment = NSTextAlignmentRight;
    self.exportLengthTextField.target = self;
    self.exportLengthTextField.action = @selector(timelinePopoverSetExportLength:);
    [self.exportLengthTextField.widthAnchor constraintEqualToConstant:60].active = YES;
    self.setExportLengthButton = button(@"Set", @selector(timelinePopoverSetExportLength:));
    self.clearExportLengthButton = button(@"Clear", @selector(clearExportLength:));
    self.useLoopLengthButton = button(@"Use Loop Length", @selector(setExportLengthToEstimatedLoop:));

    self.timelineZoomSlider = [NSSlider sliderWithValue:2.0 minValue:1.0 maxValue:log10(400.0)
            target:self action:@selector(timelineZoomSliderChanged:)];
    self.timelineZoomSlider.controlSize = NSControlSizeSmall;
    [self.timelineZoomSlider.widthAnchor constraintEqualToConstant:130].active = YES;
    NSButton * zoomOut = button(@"−", @selector(timelineZoomOut:));
    NSButton * zoomIn = button(@"+", @selector(timelineZoomIn:));
    self.timelineZoomLabel = label(@"", smallFont);
    self.timelineZoomLabel.textColor = NSColor.secondaryLabelColor;

    self.removeAllBreakpointsButton = button(@"Remove All Breakpoints", @selector(timelinePopoverRemoveAllBreakpoints:));

    NSButton * loopCheckbox = [NSButton checkboxWithTitle:@"Loop playback at the export length" target:self
            action:@selector(timelinePopoverLoopChanged:)];
    loopCheckbox.controlSize = NSControlSizeSmall;
    loopCheckbox.font = smallFont;
    loopCheckbox.state = self.loopsAtExportLength ? NSControlStateValueOn : NSControlStateValueOff;
    loopCheckbox.toolTip = @"When the running time reaches the export length, or the estimated loop length, the animation starts again from zero.";

    NSStackView * stack = [NSStackView stackViewWithViews:@[
        label(@"Frame rate", headingFont),
        row(@[self.framesPerSecondTextField, label(@"frames per second (1 to 50)", smallFont)]),
        label(@"Export length", headingFont),
        self.exportLengthStatusLabel,
        row(@[self.exportLengthTextField, label(@"seconds", smallFont), self.setExportLengthButton, self.clearExportLengthButton]),
        self.useLoopLengthButton,
        loopCheckbox,
        label(@"Timeline zoom", headingFont),
        row(@[zoomOut, self.timelineZoomSlider, zoomIn]),
        row(@[self.timelineZoomLabel, button(@"Fit to Export Length", @selector(timelineZoomFit:))]),
        label(@"Breakpoints", headingFont),
        self.removeAllBreakpointsButton,
    ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 6;
    stack.edgeInsets = NSEdgeInsetsMake(12, 14, 14, 14);
    [stack setCustomSpacing:12 afterView:stack.views[1]];
    [stack setCustomSpacing:12 afterView:stack.views[6]];
    [stack setCustomSpacing:12 afterView:stack.views[9]];

    NSViewController * viewController = [[NSViewController alloc] init];
    viewController.view = stack;
    NSSize size = stack.fittingSize;
    stack.frame = NSMakeRect(0, 0, MAX(size.width, 250), size.height);

    self.timelinePopover = [[NSPopover alloc] init];
    self.timelinePopover.behavior = NSPopoverBehaviorTransient;
    self.timelinePopover.contentViewController = viewController;
    self.timelinePopover.contentSize = stack.frame.size;
}

- (IBAction)showAnimationHelper:(id)sender
{
    if ([self refusesEditing])
    {
        return;
    }
    if (self.animationHelperWindowController == NULL)
    {
        self.animationHelperWindowController = [[AnimationHelperWindowController alloc] initWithDocumentWindowController:self];
    }
    [self.animationHelperWindowController showAnimationHelper];
}

- (IBAction)showFilterGenerator:(id)sender
{
    if ([self refusesEditing])
    {
        return;
    }
    if (self.filterGeneratorWindowController == NULL)
    {
        self.filterGeneratorWindowController = [[FilterGeneratorWindowController alloc] initWithDocumentWindowController:self];
    }
    [self.filterGeneratorWindowController showFilterGenerator];
}

- (IBAction)showTimelinePopover:(NSButton *)sender
{
    if (self.timelinePopover == NULL)
    {
        [self buildTimelinePopover];
    }
    if (self.timelinePopover.shown)
    {
        [self.timelinePopover close];
        return;
    }
    [self refreshTimelinePopover];
    [self.timelinePopover showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSRectEdgeMinY];
}

- (void)refreshTimelinePopover
{
    self.framesPerSecondTextField.stringValue = [NSString stringWithFormat:@"%ld", (long)self.animationFramesPerSecond];

    NSXMLElement * root = ((MacSVGDocument *)self.document).svgXmlDocument.rootElement;
    double stored = [AnimationLoopEstimator storedExportSecondsForRootElement:root];
    AnimationLoopEstimate * estimate = [AnimationLoopEstimator estimateForRootElement:root];
    self.exportLengthStatusLabel.stringValue = (stored > 0) ?
            [NSString stringWithFormat:@"Stored in the document: %@ s", [AnimationLoopEstimator stringForSeconds:stored]] :
            @"Not set: exports use the loop length.";
    self.exportLengthTextField.stringValue = (stored > 0) ? [AnimationLoopEstimator stringForSeconds:stored] : @"";
    self.useLoopLengthButton.title = (estimate.seconds > 0) ?
            [NSString stringWithFormat:@"Use %@ Loop Length (%@ s)", estimate.seamless ? @"Seamless" : @"Estimated",
                    [AnimationLoopEstimator stringForSeconds:estimate.seconds]] : @"Use Loop Length";
    BOOL canEdit = (self.editorState.isViewOnly == NO);
    self.useLoopLengthButton.enabled = canEdit && (estimate.seconds > 0);
    self.exportLengthTextField.enabled = canEdit;
    self.setExportLengthButton.enabled = canEdit;
    self.clearExportLengthButton.enabled = canEdit;

    NSUInteger breakpointCount = self.animationTimelineView.breakpoints.count;
    self.removeAllBreakpointsButton.title = (breakpointCount > 0) ?
            [NSString stringWithFormat:@"Remove All Breakpoints (%lu)", (unsigned long)breakpointCount] : @"Remove All Breakpoints";
    self.removeAllBreakpointsButton.enabled = (breakpointCount > 0);

    float pixelsPerSecond = self.animationTimelineView.pixelsPerSecond;
    self.timelineZoomSlider.doubleValue = log10(MAX(pixelsPerSecond, 10.0));
    self.timelineZoomLabel.stringValue = [NSString stringWithFormat:@"%.0f pixels per second", pixelsPerSecond];
}

- (IBAction)timelinePopoverSetExportLength:(id)sender
{
    double seconds = self.exportLengthTextField.doubleValue;
    if (seconds > 0)
    {
        [self.animationTimelineView commitExportSeconds:seconds];
    }
    else
    {
        NSBeep();
    }
    [self refreshTimelinePopover];
}

- (void)timelinePopoverRemoveAllBreakpoints:(id)sender
{
    [self.animationTimelineView timelineRemoveAllBreakpoints:sender];
    [self refreshTimelinePopover];
}

- (void)timelineZoomSliderChanged:(NSSlider *)sender
{
    [self.animationTimelineView setZoomPixelsPerSecond:(float)round(pow(10.0, sender.doubleValue))];
    self.timelineZoomLabel.stringValue = [NSString stringWithFormat:@"%.0f pixels per second", self.animationTimelineView.pixelsPerSecond];
}

- (void)timelineZoomOut:(id)sender
{
    [self.animationTimelineView setZoomPixelsPerSecond:self.animationTimelineView.pixelsPerSecond / 1.5f];
    [self refreshTimelinePopover];
}

- (void)timelineZoomIn:(id)sender
{
    [self.animationTimelineView setZoomPixelsPerSecond:self.animationTimelineView.pixelsPerSecond * 1.5f];
    [self refreshTimelinePopover];
}

- (void)timelineZoomFit:(id)sender
{
    NSXMLElement * root = ((MacSVGDocument *)self.document).svgXmlDocument.rootElement;
    double seconds = [AnimationLoopEstimator storedExportSecondsForRootElement:root];
    if (seconds <= 0)
    {
        seconds = [AnimationLoopEstimator estimateForRootElement:root].seconds;
    }
    [self.animationTimelineView fitZoomToSeconds:(seconds > 0) ? seconds : 5.0];
    [self refreshTimelinePopover];
}

+ (NSImage *)playPauseButtonImageShowingPause:(BOOL)showsPause
{
    return [NSImage imageWithSystemSymbolName:(showsPause ? @"pause.fill" : @"play.fill")
            accessibilityDescription:(showsPause ? @"Pause" : @"Play")];
}

+ (double)secondsFromTimeString:(NSString *)string
{
    NSScanner * scanner = [NSScanner scannerWithString:string ?: @""];
    double seconds = 0;
    if (![scanner scanDouble:&seconds] || !isfinite(seconds) || seconds < 0)
    {
        return -1;
    }
    return seconds;
}

+ (NSButton *)transportButtonWithSymbol:(NSString *)symbol toolTip:(NSString *)toolTip target:(id)target action:(SEL)action
{
    NSButton * button = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:toolTip]
            target:target action:action];
    button.bezelStyle = NSBezelStyleShadowlessSquare;
    button.imageScaling = NSImageScaleProportionallyDown;
    button.toolTip = toolTip;
    button.accessibilityLabel = toolTip;
    [button.widthAnchor constraintEqualToConstant:24].active = YES;
    [button.heightAnchor constraintEqualToConstant:24].active = YES;
    return button;
}

- (IBAction)frameStepButtonClicked:(NSButton *)sender
{
    [self applyFramesPerSecondField];
    NSInteger tag = sender.tag;
    [self.svgWebKitController stepAnimationByFrames:(tag == 1) ? -1 : 1
            framesPerSecond:self.animationFramesPerSecond toStart:(tag == 0)];
}

- (IBAction)framesPerSecondFieldAction:(id)sender
{
    [self applyFramesPerSecondField];
}

// reads the field, keeps it between 1 and 50 and remembers it
- (void)applyFramesPerSecondField
{
    NSInteger rate = self.framesPerSecondTextField.integerValue;
    if (rate < 1 || rate > 50 || ![self.framesPerSecondTextField.stringValue isEqualToString:[NSString stringWithFormat:@"%ld", (long)rate]])
    {
        rate = MAX(1, MIN(50, rate > 0 ? rate : self.animationFramesPerSecond));
    }
    self.animationFramesPerSecond = rate;
    self.framesPerSecondTextField.stringValue = [NSString stringWithFormat:@"%ld", (long)rate];
    [[NSUserDefaults standardUserDefaults] setInteger:rate forKey:AnimationFramesPerSecondKey];
}

- (IBAction)enableAnimationCheckboxAction:(id)sender;
{
    self.animationEnabled = (self.enableAnimationCheckbox.state == NSControlStateValueOn);

    NSIndexSet * xmlOutlineSelectedRowIndexes = self.xmlOutlineController.xmlOutlineView.selectedRowIndexes;
    NSIndexSet * xmlAttributesSelectedRowIndexes =  self.xmlAttributesTableController.xmlAttributesTableView.selectedRowIndexes;

    [self reloadAllViews];
    
    if (self.animationEnabled == YES)
    {
        NSImage * buttonImage = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:YES];
        (self.pausePlayAnimationButton).image = buttonImage;
    }
    else
    {
        NSImage * buttonImage = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:NO];
        (self.pausePlayAnimationButton).image = buttonImage;
    }
    
    [self.xmlOutlineController.xmlOutlineView selectRowIndexes:xmlOutlineSelectedRowIndexes byExtendingSelection:NO];
    [self.xmlAttributesTableController.xmlAttributesTableView selectRowIndexes:xmlAttributesSelectedRowIndexes byExtendingSelection:NO];
}

// ================================================================

- (void) setDOMVisibility:(NSString *)visibility forMacsvgid:(NSString *)macsvgid
{
    [self.svgWebKitController setDOMVisibility:visibility forMacsvgid:macsvgid];
}

// ================================================================

- (NSString *)hostString
{
    NSString * hostString = @"error";
    struct ifaddrs * interfaces = NULL;
    struct ifaddrs * temp_addr = NULL;
    int success = 0;

    // retrieve the current interfaces - returns 0 on success
    success = getifaddrs(&interfaces);
    if (success == 0)
    {
        // Loop through linked list of interfaces
        temp_addr = interfaces;
        while(temp_addr != NULL)
        {
            if(temp_addr->ifa_addr->sa_family == AF_INET)
            {
                    // Get NSString from C String
                    hostString = @(inet_ntoa(((struct sockaddr_in *)temp_addr->ifa_addr)->sin_addr));
            }
            temp_addr = temp_addr->ifa_next;
        }
    }

    // Free memory
    freeifaddrs(interfaces);

    return hostString;
}

// ================================================================

- (NSString *)portString
{
    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    WebServerController * webServerController = macSVGAppDelegate.webServerController;

    NSUInteger webHostPort = webServerController.webServerPort;
    
    NSString * portString = [NSString stringWithFormat:@"%lu", (unsigned long)webHostPort];
    
    return portString;
}

// ================================================================

- (NSString *)webPreviewURLString
{
    NSString * urlString = @"HTTP Server Not Enabled";

    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    WebServerController * webServerController = macSVGAppDelegate.webServerController;
    
    if (webServerController.httpServer != NULL)
    {
        BOOL allowLANAccess = [[NSUserDefaults standardUserDefaults] boolForKey:@"HTTPServerAllowLANAccess"];
        NSString * hostString = allowLANAccess ? [self hostString] : @"localhost";
        //NSString * hostString = [[NSHost currentHost] localizedName]; // doesn't work - Safari won't find capitalized hosts
        
        NSString * portString = [self portString];

        urlString = [NSString stringWithFormat:@"http://%@:%@", hostString, portString];
    }
    
    return urlString;
}

// ================================================================

- (void)showWebBrowserPreviewURL;
{
    NSString * urlString = [self webPreviewURLString];

    webBrowserPreviewButton.title = urlString;

    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    WebServerController * webServerController = macSVGAppDelegate.webServerController;
    
    if (webServerController.httpServer != NULL)
    {
        webBrowserPreviewButton.enabled = YES;
        // a localhost URL is of no use to share with another device
        shareWebPreviewURLButton.enabled = [[NSUserDefaults standardUserDefaults] boolForKey:@"HTTPServerAllowLANAccess"];
    }
    else
    {
        webBrowserPreviewButton.enabled = NO;
        shareWebPreviewURLButton.enabled = NO;
    }
}

// ================================================================

- (IBAction)launchWebBrowserPreview:(id)sender;
{
    NSString * urlString = [self webPreviewURLString];
    
    NSURL * url = [NSURL URLWithString:urlString];

    [[NSWorkspace sharedWorkspace] openURL:url];
}

// -------------------------------------------------------------------------------
//  showPopoverAction:sender
// -------------------------------------------------------------------------------
- (IBAction)showPopoverAction:(id)sender
{
    if (self.toolSettingsPopover == nil)
    {
        self.toolSettingsPopover = [[MacSVGToolSettingsPopover alloc] initWithSettings:self.toolSettings window:self];
    }
    [self.toolSettingsPopover showFrom:sender];
}

// -------------------------------------------------------------------------------
//  assignElementIDIfUnassigned:
// -------------------------------------------------------------------------------

- (void) assignElementIDIfUnassigned:(NSXMLNode *)aNode
{
    MacSVGDocument * macSVGDocument = self.document;
    [macSVGDocument assignElementIDIfUnassigned:aNode];
}

// -------------------------------------------------------------------------------
//  assignElementIDIfUnassigned:
// -------------------------------------------------------------------------------

- (NSString *)uniqueIDForElementTagName:(NSString *)tagName
{
    MacSVGDocument * macSVGDocument = self.document;
    return [macSVGDocument uniqueIDForElementTagName:tagName pendingIDs:NULL];
}

// -------------------------------------------------------------------------------
//  newMacsvgid
// -------------------------------------------------------------------------------

- (NSString *)newMacsvgid
{
    MacSVGDocument * macSVGDocument = self.document;
    NSString * macsvgid = [macSVGDocument newMacsvgid];
    return macsvgid;
}

//==================================================================================
//	hexadecimalValueOfAnNSColor
//==================================================================================

-(NSString *)hexadecimalValueOfAnNSColor:(NSColor *)aColor
{
    CGFloat redFloatValue, greenFloatValue, blueFloatValue;
    int redIntValue, greenIntValue, blueIntValue;
    NSString *redHexValue, *greenHexValue, *blueHexValue;

    // Convert the NSColor to the RGB color space before we can access its components
    //NSColor * convertedColor = [aColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    NSColor * convertedColor = [aColor colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];

    if(convertedColor)
    {
        // Get the red, green, and blue components of the color
        [convertedColor getRed:&redFloatValue green:&greenFloatValue blue:&blueFloatValue alpha:NULL];

        // Convert the components to numbers (unsigned decimal integer) between 0 and 255
        redIntValue = redFloatValue * 255.99999f;
        greenIntValue = greenFloatValue * 255.99999f;
        blueIntValue = blueFloatValue * 255.99999f;

        // Convert the numbers to hex strings
        redHexValue=[NSString stringWithFormat:@"%02x", redIntValue]; 
        greenHexValue=[NSString stringWithFormat:@"%02x", greenIntValue];
        blueHexValue=[NSString stringWithFormat:@"%02x", blueIntValue];

        // Concatenate the red, green, and blue components' hex strings together with a "#"
        return [NSString stringWithFormat:@"#%@%@%@", redHexValue, greenHexValue, blueHexValue];
    }
    return nil;
}

//==================================================================================
//	numericStringWithFloat
//==================================================================================

- (NSString *)numericStringWithFloat:(float)attributeFloat
{
    NSString * numericString = @"0";

    numericString = [NSString stringWithFormat:@"%f", attributeFloat];
    
    NSRange decimalPointRange = [numericString rangeOfString:@"."];
    if (decimalPointRange.location != NSNotFound)
    {
        NSInteger index = numericString.length - 1;
        BOOL continueTrim = YES;
        while (continueTrim == YES)
        {
            if ([numericString characterAtIndex:index] == '0')
            {
                index--;
            }
            else if ([numericString characterAtIndex:index] == '.')
            {
                index--;
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
            
            if (index < decimalPointRange.location)
            {
                continueTrim = NO;
            }
        }
        
        numericString = [numericString substringToIndex:index + 1];
    }
    

    return numericString;
}

//==================================================================================
//	hexColorFromColorWell
//==================================================================================

- (NSString *)hexColorFromColorWell:(NSColorWell *)aColorWell
{
    NSColor * aColor = aColorWell.color;
    
    NSString * hexColor = [self hexadecimalValueOfAnNSColor:aColor];
    
    return hexColor;
}

//==================================================================================
//	strokeColorString
//==================================================================================

- (NSString *)strokeColorString
{
    NSString * strokeColorString = [self hexColorFromColorWell:self.strokeColorWell];
    
    if (self.strokeCheckboxButton.state == 0)
    {
        strokeColorString = @"none";
    }
    
    return strokeColorString;
}

//==================================================================================
//	fillColorString
//==================================================================================

- (NSString *)fillColorString
{
    NSString * fillColorString = [self hexColorFromColorWell:self.fillColorWell];
    
    if (self.fillCheckboxButton.state == 0)
    {
        fillColorString = @"none";
    }
    
    return fillColorString;
}

//==================================================================================
//	strokeWidthString
//==================================================================================

- (NSString *)strokeWidthString
{
    NSString * strokeWidthTextFieldValue = (self.strokeWidthTextField).stringValue;
    float strokeWidthFloat = strokeWidthTextFieldValue.floatValue;
    NSString * strokeWidthNumericString = [self numericStringWithFloat:strokeWidthFloat];
    
    NSString * strokeWidthUnitString = (self.strokeWidthUnitPopUpButton).titleOfSelectedItem;
    
    NSString * strokeWidthString = [NSString stringWithFormat:@"%@%@",
            strokeWidthNumericString, strokeWidthUnitString];
    
    return strokeWidthString;
}

//==================================================================================
//	strokeCheckboxButtonAction
//==================================================================================

- (IBAction)strokeCheckboxButtonAction:(id)sender
{
    [self preserveSettingsForTool];
}

//==================================================================================
//	fillCheckboxButtonAction
//==================================================================================

- (IBAction)fillCheckboxButtonAction:(id)sender
{
    [self preserveSettingsForTool];
}

//==================================================================================
//	strokeColorWellAction
//==================================================================================

- (IBAction)strokeColorWellAction:(id)sender
{
    [self preserveSettingsForTool];
}

//==================================================================================
//	fillColorWellAction
//==================================================================================

- (IBAction)fillColorWellAction:(id)sender
{
    [self preserveSettingsForTool];
}

//==================================================================================
//	strokeWidthStepperAction
//==================================================================================

- (IBAction)strokeWidthStepperAction:(id)sender
{
    [self preserveSettingsForTool];
}

//==================================================================================
//	strokeWidthTextFieldAction
//==================================================================================

- (IBAction)strokeWidthTextFieldAction:(id)sender
{
    [self preserveSettingsForTool];
}

//==================================================================================
//	strokeWidthUnitPopUpButtonAction
//==================================================================================

- (IBAction)strokeWidthUnitPopUpButtonAction:(id)sender
{
    [self preserveSettingsForTool];
}

//==================================================================================
//	preserveSettingsForTool
//==================================================================================

- (void)preserveSettingsForTool
{
    BOOL strokeEnabled = (self.strokeCheckboxButton).integerValue;
    BOOL fillEnabled = (self.fillCheckboxButton).integerValue;
    float strokeWidth = (self.strokeWidthTextField).floatValue;
    NSString * unitString = (self.strokeWidthUnitPopUpButton).titleOfSelectedItem;
    NSColor * strokeColor = (self.strokeColorWell).color;
    NSColor * fillColor = (self.fillColorWell).color;

    switch (self.currentToolMode)
    {
        case toolModeNone:
        {
            break;
        }
        case toolModeArrowCursor:
        {
            break;
        }
        case toolModeCrosshairCursor:
        {
            break;
        }
        case toolModeRect:
        {
            self.rectStrokeEnabled = strokeEnabled;
            self.rectFillEnabled = fillEnabled;
            self.rectStrokeWidth = strokeWidth;
            self.rectUnit = unitString;
            self.rectStrokeColor = strokeColor;
            self.rectFillColor = fillColor;
            break;
        }
        case toolModeCircle:
        {
            self.circleStrokeEnabled = strokeEnabled;
            self.circleFillEnabled = fillEnabled;
            self.circleStrokeWidth = strokeWidth;
            self.circleUnit = unitString;
            self.circleStrokeColor = strokeColor;
            self.circleFillColor = fillColor;
            break;
        }
        case toolModeEllipse:
        {
            self.ellipseStrokeEnabled = strokeEnabled;
            self.ellipseFillEnabled = fillEnabled;
            self.ellipseStrokeWidth = strokeWidth;
            self.ellipseUnit = unitString;
            self.ellipseStrokeColor = strokeColor;
            self.ellipseFillColor = fillColor;
            break;
        }
        case toolModeText:
        {
            self.textStrokeEnabled = strokeEnabled;
            self.textFillEnabled = fillEnabled;
            self.textStrokeWidth = strokeWidth;
            self.textUnit = unitString;
            self.textStrokeColor = strokeColor;
            self.textFillColor = fillColor;
            break;
        }
        case toolModeImage:
        {
            self.imageStrokeEnabled = strokeEnabled;
            self.imageFillEnabled = fillEnabled;
            self.imageStrokeWidth = strokeWidth;
            self.imageUnit = unitString;
            self.imageStrokeColor = strokeColor;
            self.imageFillColor = fillColor;
            break;
        }
        case toolModeLine:
        {
            self.lineStrokeEnabled = strokeEnabled;
            self.lineFillEnabled = fillEnabled;
            self.lineStrokeWidth = strokeWidth;
            self.lineUnit = unitString;
            self.lineStrokeColor = strokeColor;
            self.lineFillColor = fillColor;
            break;
        }
        case toolModePolyline:
        {
            self.polylineStrokeEnabled = strokeEnabled;
            self.polylineFillEnabled = fillEnabled;
            self.polylineStrokeWidth = strokeWidth;
            self.polylineUnit = unitString;
            self.polylineStrokeColor = strokeColor;
            self.polylineFillColor = fillColor;
            break;
        }
        case toolModePolygon:
        {
            self.polygonStrokeEnabled = strokeEnabled;
            self.polygonFillEnabled = fillEnabled;
            self.polygonStrokeWidth = strokeWidth;
            self.polygonUnit = unitString;
            self.polygonStrokeColor = strokeColor;
            self.polygonFillColor = fillColor;
            break;
        }
        case toolModePath:
        {
            self.pathStrokeEnabled = strokeEnabled;
            self.pathFillEnabled = fillEnabled;
            self.pathStrokeWidth = strokeWidth;
            self.pathUnit = unitString;
            self.pathStrokeColor = strokeColor;
            self.pathFillColor = fillColor;
            break;
        }
        case toolModePlugin:
        {
            break;
        }
    }
}

//==================================================================================
//	restoreSettingsForTool
//==================================================================================

- (void)restoreSettingsForTool
{
    BOOL strokeEnabled = (self.strokeCheckboxButton).integerValue;
    BOOL fillEnabled = (self.fillCheckboxButton).integerValue;
    float strokeWidth = (self.strokeWidthTextField).floatValue;
    NSString * unitString = (self.strokeWidthUnitPopUpButton).titleOfSelectedItem;
    NSColor * strokeColor = (self.strokeColorWell).color;
    NSColor * fillColor = (self.fillColorWell).color;

    switch (self.currentToolMode)
    {
        case toolModeNone:
        {
            break;
        }
        case toolModeArrowCursor:
        {
            break;
        }
        case toolModeCrosshairCursor:
        {
            break;
        }
        case toolModeRect:
        {
            strokeEnabled = self.rectStrokeEnabled;
            fillEnabled = self.rectFillEnabled;
            strokeWidth = self.rectStrokeWidth;
            unitString = self.rectUnit;
            strokeColor = self.rectStrokeColor;
            fillColor = self.rectFillColor;
            break;
        }
        case toolModeCircle:
        {
            strokeEnabled = self.circleStrokeEnabled;
            fillEnabled = self.circleFillEnabled;
            strokeWidth = self.circleStrokeWidth;
            unitString = self.circleUnit;
            strokeColor = self.circleStrokeColor;
            fillColor = self.circleFillColor;
            break;
        }
        case toolModeEllipse:
        {
            strokeEnabled = self.ellipseStrokeEnabled;
            fillEnabled = self.ellipseFillEnabled;
            strokeWidth = self.ellipseStrokeWidth;
            unitString = self.ellipseUnit;
            strokeColor = self.ellipseStrokeColor;
            fillColor = self.ellipseFillColor;
            break;
        }
        case toolModeText:
        {
            strokeEnabled = self.textStrokeEnabled;
            fillEnabled = self.textFillEnabled;
            strokeWidth = self.textStrokeWidth;
            unitString = self.textUnit;
            strokeColor = self.textStrokeColor;
            fillColor = self.textFillColor;
            break;
        }
        case toolModeImage:
        {
            strokeEnabled = self.imageStrokeEnabled;
            fillEnabled = self.imageFillEnabled;
            strokeWidth = self.imageStrokeWidth;
            unitString = self.imageUnit;
            strokeColor = self.imageStrokeColor;
            fillColor = self.imageFillColor;
            break;
        }
        case toolModeLine:
        {
            strokeEnabled = self.lineStrokeEnabled;
            fillEnabled = self.lineFillEnabled;
            strokeWidth = self.lineStrokeWidth;
            unitString = self.lineUnit;
            strokeColor = self.lineStrokeColor;
            fillColor = self.lineFillColor;
            break;
        }
        case toolModePolyline:
        {
            strokeEnabled = self.polylineStrokeEnabled;
            fillEnabled = self.polylineFillEnabled;
            strokeWidth = self.polylineStrokeWidth;
            unitString = self.polylineUnit;
            strokeColor = self.polylineStrokeColor;
            fillColor = self.polylineFillColor;
            break;
        }
        case toolModePolygon:
        {
            strokeEnabled = self.polygonStrokeEnabled;
            fillEnabled = self.polygonFillEnabled;
            strokeWidth = self.polygonStrokeWidth;
            unitString = self.polygonUnit;
            strokeColor = self.polygonStrokeColor;
            fillColor = self.polygonFillColor;
            break;
        }
        case toolModePath:
        {
            strokeEnabled = self.pathStrokeEnabled;
            fillEnabled = self.pathFillEnabled;
            strokeWidth = self.pathStrokeWidth;
            unitString = self.pathUnit;
            strokeColor = self.pathStrokeColor;
            fillColor = self.pathFillColor;
            break;
        }
        case toolModePlugin:
        {
            break;
        }
    }

    (self.strokeCheckboxButton).state = strokeEnabled;
    (self.fillCheckboxButton).state = fillEnabled;
    (self.strokeWidthTextField).floatValue = strokeWidth;
    [self.strokeWidthUnitPopUpButton selectItemWithTitle:unitString];
    (self.strokeColorWell).color = strokeColor;
    (self.fillColorWell).color = fillColor;
}

//==================================================================================
// setDefaultToolSettings
//==================================================================================

- (void)setDefaultToolSettings
{
    self.rectStrokeEnabled = YES;
    self.rectFillEnabled = YES;
    self.rectStrokeWidth = 3.0f;
    self.rectUnit = @"px";
    self.rectStrokeColor = [NSColor blackColor];
    self.rectFillColor = [NSColor whiteColor];

    self.circleStrokeEnabled = YES;
    self.circleFillEnabled = YES;
    self.circleStrokeWidth = 3.0f;
    self.circleUnit = @"px";
    self.circleStrokeColor = [NSColor blackColor];
    self.circleFillColor = [NSColor whiteColor];

    self.ellipseStrokeEnabled = YES;
    self.ellipseFillEnabled = YES;
    self.ellipseStrokeWidth = 3.0f;
    self.ellipseUnit = @"px";
    self.ellipseStrokeColor = [NSColor blackColor];
    self.ellipseFillColor = [NSColor whiteColor];

    self.polylineStrokeEnabled = YES;
    self.polylineFillEnabled = NO;
    self.polylineStrokeWidth = 3.0f;
    self.polylineUnit = @"px";
    self.polylineStrokeColor = [NSColor blackColor];
    self.polylineFillColor = [NSColor whiteColor];

    self.polygonStrokeEnabled = YES;
    self.polygonFillEnabled = YES;
    self.polygonStrokeWidth = 3.0f;
    self.polygonUnit = @"px";
    self.polygonStrokeColor = [NSColor blackColor];
    self.polygonFillColor = [NSColor whiteColor];

    self.lineStrokeEnabled = YES;
    self.lineFillEnabled = NO;
    self.lineStrokeWidth = 3.0f;
    self.lineUnit = @"px";
    self.lineStrokeColor = [NSColor blackColor];
    self.lineFillColor = [NSColor whiteColor];

    self.textStrokeEnabled = NO;
    self.textFillEnabled = YES;
    self.textStrokeWidth = 1.0f;
    self.textUnit = @"px";
    self.textStrokeColor = [NSColor redColor];
    self.textFillColor = [NSColor blackColor];

    self.imageStrokeEnabled = NO;
    self.imageFillEnabled = NO;
    self.imageStrokeWidth = 1.0f;
    self.imageUnit = @"px";
    self.imageStrokeColor = [NSColor blackColor];
    self.imageFillColor = [NSColor whiteColor];

    self.pathStrokeEnabled = YES;
    self.pathFillEnabled = NO;
    self.pathStrokeWidth = 3.0f;
    self.pathUnit = @"px";
    self.pathStrokeColor = [NSColor blackColor];
    self.pathFillColor = [NSColor whiteColor];
}

//==================================================================================
// findElement
//==================================================================================

- (IBAction)findElement:(id)sender
{
    [outlinePane showSearchField];
}

//==================================================================================
// findNextElement
//==================================================================================

- (IBAction)findNextElement:(id)sender
{
    [outlinePane showSearchField];

    NSString * svgSearchText = outlinePane.searchField.stringValue;
    
    NSXMLElement * foundElement = NULL;
    
    MacSVGDocument * macSVGDocument = self.document;
    NSXMLElement * rootElement = [macSVGDocument.svgXmlDocument rootElement];
    
    NSInteger selectedRow = (self.xmlOutlineController.xmlOutlineView).selectedRow;
    NSXMLElement * findAfterElement = NULL;
    
    if (selectedRow != -1)
    {
        NSXMLNode * findAfterNode = [self.xmlOutlineController.xmlOutlineView itemAtRow:selectedRow];
        if (findAfterNode.kind == NSXMLElementKind)
        {
            findAfterElement = (NSXMLElement *)findAfterNode;
        }
        else
        {
            findAfterElement = (NSXMLElement *)findAfterNode.parent;
        }
    }

    foundElement = [self elementContainingString:svgSearchText afterElement:findAfterElement ?: rootElement];
    
    if (foundElement != NULL)
    {
        [self expandElementInOutline:foundElement];
        [self.xmlOutlineController selectElement:foundElement];
    }
    else
    {
        [self.xmlOutlineController.xmlOutlineView selectRowIndexes:[NSIndexSet indexSet] byExtendingSelection:NO];
    }
}

//==================================================================================
// svgSearchFieldAction
//==================================================================================

- (IBAction)svgSearchFieldAction:(id)sender
{
    NSString * svgSearchText = outlinePane.searchField.stringValue;
    
    NSXMLElement * foundElement = NULL;
    
    MacSVGDocument * macSVGDocument = self.document;
    NSXMLElement * rootElement = [macSVGDocument.svgXmlDocument rootElement];
    
    BOOL result = [self searchInElement:rootElement forString:svgSearchText];
    
    if (result == YES)
    {
        foundElement = rootElement;
    }
    else
    {
        foundElement = [self elementContainingString:svgSearchText afterElement:rootElement];
    }
    
    if (foundElement != NULL)
    {
        [self expandElementInOutline:foundElement];
        [self.xmlOutlineController selectElement:foundElement];
    }
    else
    {
        // deselectAll: would also change the tool, and take the focus out of the search field
        [self.xmlOutlineController.xmlOutlineView selectRowIndexes:[NSIndexSet indexSet] byExtendingSelection:NO];
    }
}

//==================================================================================
// searchInElement:forString:
//==================================================================================

- (BOOL)searchInElement:(NSXMLElement *)searchElement forString:(NSString *)searchString
{
    BOOL result = NO;
    
    NSString * tagName = searchElement.name;
    
    NSRange foundRange = [tagName rangeOfString:searchString options:NSCaseInsensitiveSearch];
    
    if (foundRange.location != NSNotFound)
    {
        result = YES;
    }
    else
    {
        NSArray * attributesArray = searchElement.attributes;
        
        for (NSXMLNode * aAttribute in attributesArray)
        {
            NSString * attributeName = aAttribute.name;
            foundRange = [attributeName rangeOfString:searchString options:NSCaseInsensitiveSearch];
            if (foundRange.location != NSNotFound)
            {
                result = YES;
                break;
            }

            NSString * attributeValue = aAttribute.stringValue;
            foundRange = [attributeValue rangeOfString:searchString options:NSCaseInsensitiveSearch];
            if (foundRange.location != NSNotFound)
            {
                result = YES;
                break;
            }
        }
    }
    
    return result;
}

//==================================================================================
// elementContainingString:afterElement:
//==================================================================================

// The next one in the order of the drawing, also after the end of a group
- (NSXMLElement *)elementContainingString:(NSString *)searchString afterElement:(NSXMLElement *)element
{
    for (NSXMLNode * node = element.nextNode; node != NULL; node = node.nextNode)
    {
        if ((node.kind == NSXMLElementKind) && [self searchInElement:(NSXMLElement *)node forString:searchString])
        {
            return (NSXMLElement *)node;
        }
    }
    return NULL;
}

//==================================================================================
// showElementDocumentation:
//==================================================================================

- (IBAction)showElementDocumentation:(id)sender
{
    
    NSString * elementTag = @"svg";
    
    BOOL tryOutlineFirst = NO;

    if (self.window.firstResponder == self.xmlOutlineController.xmlOutlineView)
    {
        tryOutlineFirst = YES;
    }
    
    if (self.editorState.elementsPanelShown == YES)
    {
        tryOutlineFirst = NO;
    }
    
    if (tryOutlineFirst == YES)
    {
        NSArray * outlineSelectedItemsArray = self.xmlOutlineController.selectedItems;
        
        if (outlineSelectedItemsArray.count > 0)
        {
            NSXMLElement * selectedElement = [outlineSelectedItemsArray objectAtIndex:0];
            
            elementTag = selectedElement.name;
        }
        else
        {
            NSInteger selectedRow = (self.svgElementsTableController.elementsTableView).selectedRow;

            if (selectedRow >= 0)
            {
                elementTag = (self.svgElementsTableController.svgElementsArray)[selectedRow];
            }
        }
    }
    else
    {
        NSInteger selectedRow = (self.svgElementsTableController.elementsTableView).selectedRow;

        if (selectedRow >= 0)
        {
            elementTag = (self.svgElementsTableController.svgElementsArray)[selectedRow];
        }
        else
        {
            NSArray * outlineSelectedItemsArray = self.xmlOutlineController.selectedItems;
            
            if (outlineSelectedItemsArray.count > 0)
            {
                NSXMLElement * selectedElement = [outlineSelectedItemsArray objectAtIndex:0];
                
                elementTag = selectedElement.name;
            }
        }
    }

    [self.svgHelpManager showDocumentationForElement:elementTag];
}

//==================================================================================
// showAttributeDocumentation:
//==================================================================================

- (IBAction)showAttributeDocumentation:(id)sender
{
    id firstResponder = (self.window).firstResponder;
    
    NSString * attributeName = NULL;
    
    if (self.xmlAttributesTableController.xmlAttributesTableView == firstResponder)
    {
        NSInteger selectedRow = (self.xmlAttributesTableController.xmlAttributesTableView).selectedRow;

        if (selectedRow >= 0)
        {
            NSDictionary * attributeDictionary = (self.xmlAttributesTableController.xmlAttributesArray)[selectedRow];

            attributeName = attributeDictionary[@"name"];
        }
    }
    
    if (self.editorUIFrameController.validAttributesController.listIsFocused)
    {
        attributeName = self.editorUIFrameController.validAttributesController.selectedAttributeName;
    }

    if (attributeName != NULL)
    {
        [self.svgHelpManager showDocumentationForAttribute:attributeName];
    }
}

//==================================================================================
// addCSSStyleName:styleValue:toXMLElement:
//==================================================================================

- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toXMLElement:(NSXMLElement *)targetElement
{
    return [self.xmlOutlineController addCSSStyleName:styleName styleValue:styleValue toXMLElement:targetElement];
}

//==================================================================================
// addCSSStyleName:styleValue:toDOMElement:
//==================================================================================

- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toDOMElement:(DOMElement *)targetElement
{
    return [self.xmlOutlineController addCSSStyleName:styleName styleValue:styleValue toDOMElement:targetElement];
}

//==================================================================================
// zoomIn:
//==================================================================================

- (IBAction)zoomIn:(id)sender
{
    NSScrollView * webScrollView = [[[[self.svgWebKitController.svgWebView mainFrame] frameView] documentView] enclosingScrollView];
    
    NSRect documentVisibleRect = webScrollView.documentVisibleRect;

    float zoomFactor = self.svgWebKitController.svgWebView.zoomFactor;
    
    zoomFactor *= 2.0f;
    
    NSPoint scrollToPoint = NSZeroPoint;
    
    if ((documentVisibleRect.origin.x > 0) || (documentVisibleRect.origin.y > 0))
    {
        CGFloat newMidX = (documentVisibleRect.origin.x + (documentVisibleRect.size.width / 4.0f)) * 2.0f;
        CGFloat newMidY = (documentVisibleRect.origin.y + (documentVisibleRect.size.height / 4.0f)) * 2.0f;
        scrollToPoint = NSMakePoint(newMidX, newMidY);
    }
    
    self.svgWebKitController.svgWebView.zoomFactor = zoomFactor;

    [self.svgWebKitController setScrollToPoint:scrollToPoint];
    
    [self reloadAllViews];
}

//==================================================================================
// zoomOut:
//==================================================================================

- (IBAction)zoomOut:(id)sender
{
    NSScrollView * webScrollView = [[[[self.svgWebKitController.svgWebView mainFrame] frameView] documentView] enclosingScrollView];

    NSRect documentVisibleRect = webScrollView.documentVisibleRect;

    CGFloat scaleFactor = 0.5f;
    
    CGFloat zoomFactor = self.svgWebKitController.svgWebView.zoomFactor * scaleFactor;
    
    CGFloat newMidX = (documentVisibleRect.origin.x * scaleFactor) - ((documentVisibleRect.size.width * scaleFactor) / 2.0f);
    CGFloat newMidY = (documentVisibleRect.origin.y * scaleFactor) - ((documentVisibleRect.size.height * scaleFactor) / 2.0f);
    NSPoint scrollToPoint = NSMakePoint(newMidX, newMidY);
    
    self.svgWebKitController.svgWebView.zoomFactor = zoomFactor;

    [self.svgWebKitController setScrollToPoint:scrollToPoint];

    [self reloadAllViews];
}

//==================================================================================
// zoomByFactor:aroundViewportPoint:
//==================================================================================

// Zooms the drawing by scaleFactor and keeps the point under the pointer where it was.
// viewportPoint is in the web view's visible area (DOM clientX/clientY), not page coordinates.

- (void)zoomByFactor:(CGFloat)scaleFactor aroundViewportPoint:(NSPoint)viewportPoint
{
    SVGWebView * svgWebView = self.svgWebKitController.svgWebView;
    NSScrollView * webScrollView = [[[[svgWebView mainFrame] frameView] documentView] enclosingScrollView];
    
    NSRect documentVisibleRect = webScrollView.documentVisibleRect;
    
    CGFloat oldZoom = svgWebView.zoomFactor;
    CGFloat newZoom = oldZoom * scaleFactor;
    
    if (newZoom < 0.0625f) newZoom = 0.0625f;
    if (newZoom > 64.0f) newZoom = 64.0f;
    
    CGFloat appliedFactor = newZoom / oldZoom;
    if (fabs(appliedFactor - 1.0f) < 0.0001f)
    {
        return;     // already at the zoom limit
    }
    
    CGFloat pageX = documentVisibleRect.origin.x + viewportPoint.x;
    CGFloat pageY = documentVisibleRect.origin.y + viewportPoint.y;
    
    NSPoint scrollToPoint = NSMakePoint((pageX * appliedFactor) - viewportPoint.x,
            (pageY * appliedFactor) - viewportPoint.y);
    
    if (scrollToPoint.x < 0) scrollToPoint.x = 0;
    if (scrollToPoint.y < 0) scrollToPoint.y = 0;
    
    svgWebView.zoomFactor = newZoom;

    [self.svgWebKitController setScrollToPoint:scrollToPoint];

    [self reloadAllViews];
}

//==================================================================================
// resetZoom:
//==================================================================================

- (IBAction)resetZoom:(id)sender
{
    self.svgWebKitController.svgWebView.zoomFactor = 1.0f;

    [self.svgWebKitController setScrollToPoint:NSZeroPoint];    // back to the origin, not the old pan

    [self reloadAllViews];
}

//==================================================================================
// exportImages:
//==================================================================================

- (IBAction)exportImages:(id)sender
{
    if (self.window.attachedSheet != nil)
    {
        return;
    }

    DOMDocument * domDocument = (self.svgWebKitController.svgWebView).mainFrame.DOMDocument;
    DOMElement * documentElement = domDocument.documentElement;
    
    MacSVGExportImagesSheet * exportSheet = [[MacSVGExportImagesSheet alloc] init];
    self.exportImagesSheet = exportSheet;
    MacSVGExportImagesSettings * settings = exportSheet.settings;

    settings.width = [self exportSizeStringForSVGLength:[documentElement getAttribute:@"width"]];
    settings.height = [self exportSizeStringForSVGLength:[documentElement getAttribute:@"height"]];
    
    NSString * note = nil;
    double seconds = [AnimationLoopEstimator defaultExportSecondsForDocument:self.document note:&note];
    settings.endTime = [AnimationLoopEstimator stringForSeconds:seconds];
    settings.endTimeNote = note;
    settings.framesPerSecond = [NSString stringWithFormat:@"%ld", (long)self.animationFramesPerSecond];

    __weak MacSVGDocumentWindowController * weakSelf = self;
    [exportSheet beginSettingsFor:self.window completionHandler:^(BOOL accepted)
    {
        if (accepted == NO)
        {
            weakSelf.exportImagesSheet = nil;
        }
        else if (settings.isAnimation)
        {
            [weakSelf exportAnimationImagesLocation];
        }
        else
        {
            [weakSelf exportImagesLocationWithDefaultName:@"Untitled"
                    extension:[SVGtoImagesConverter fileExtensionForFormat:settings.formatTitle]];
        }
    }];
}

//==================================================================================
//	exportImagesLocationWithDefaultName:extension:
//==================================================================================

- (void)exportImagesLocationWithDefaultName:(NSString*)name extension:(NSString *)extension
{
    // Set the default name for the file and show the panel.
    NSSavePanel * panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = [name stringByAppendingPathExtension:extension];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSInteger result){
        if (result == NSModalResponseOK)
        {
            [self exportImagesWithPath:panel.URL.path];
        }
        else
        {
            self.exportImagesSheet = nil;
        }
    }];
}

//==================================================================================
//	exportAnimationImagesLocation
//==================================================================================

- (void)exportAnimationImagesLocation
{
    // Use NSOpenPanel to select a directory for output, for one file per frame

    NSOpenPanel * panel = [NSOpenPanel openPanel];

    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.canCreateDirectories = YES;
    panel.message = @"Choose where to save the animation images. macSVG makes a new folder there for the numbered files.";
    panel.prompt = @"Save Animation Images";

    [panel beginSheetModalForWindow:self.window completionHandler:^(NSInteger result){
        if (result != NSModalResponseOK)
        {
            self.exportImagesSheet = nil;
            return;
        }

        NSError * folderError = nil;
        NSString * directoryPath = [self createFolderForAnimationImagesIn:panel.URL.path error:&folderError];
        if (directoryPath == nil)
        {
            self.exportImagesSheet = nil;
            // after the panel has gone
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showImagesExportError:folderError];
            });
            return;
        }
        [self exportImagesWithPath:directoryPath];
    }];
}

//==================================================================================
//	createFolderForAnimationImagesIn:error:
//==================================================================================

// A new folder each time, so that frames of an earlier export are never replaced or mixed in
- (NSString *)createFolderForAnimationImagesIn:(NSString *)parentPath error:(NSError **)error
{
    NSString * documentName = [self.document displayName].stringByDeletingPathExtension;
    documentName = [documentName stringByReplacingOccurrencesOfString:@"/" withString:@"-"];
    NSString * folderName = [NSString stringWithFormat:@"%@ frames", (documentName.length > 0) ? documentName : @"Untitled"];
    NSFileManager * fileManager = [NSFileManager defaultManager];

    NSString * folderPath = [parentPath stringByAppendingPathComponent:folderName];
    for (NSInteger number = 2; [fileManager fileExistsAtPath:folderPath]; number++)
    {
        folderPath = [parentPath stringByAppendingPathComponent:
                [NSString stringWithFormat:@"%@ %ld", folderName, (long)number]];
    }

    BOOL created = [fileManager createDirectoryAtPath:folderPath withIntermediateDirectories:NO
            attributes:nil error:error];
    return created ? folderPath : nil;
}

//==================================================================================
//	showImagesExportError:
//==================================================================================

- (void)showImagesExportError:(NSError *)error
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = @"The animation images could not be saved.";
    alert.informativeText = error.localizedDescription ?: @"";
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}

//==================================================================================
//	exportingImagesDone
//==================================================================================

- (void)exportingImagesDone
{
    [self.exportImagesSheet endProgress];
    self.exportImagesSheet = nil;
}

//==================================================================================
// exportImagesWithPath
//==================================================================================

- (void)exportImagesWithPath:(NSString *)filePath
{
    MacSVGExportImagesSheet * exportSheet = self.exportImagesSheet;
    MacSVGExportImagesSettings * settings = exportSheet.settings;

    SVGtoImagesConverter * svgToImagesConverter = [[SVGtoImagesConverter alloc] init];
    svgToImagesConverter.macSVGDocumentWindowController = self;
    
    exportSheet.progress.path = filePath;
    __weak MacSVGDocumentWindowController * weakSelf = self;
    __weak SVGtoImagesConverter * weakConverter = svgToImagesConverter;
    [exportSheet beginProgressFor:self.window cancelHandler:^
    {
        weakConverter.cancelled = YES;
        weakSelf.exportImagesSheet = nil;
    }];

    NSInteger imageWidth = settings.width.integerValue ?: 320;
    NSInteger imageHeight = settings.height.integerValue ?: 240;
    
    MacSVGDocument * macSVGDocument = self.document;
    NSString * svgXmlString = [macSVGDocument.svgXmlDocument XMLStringWithOptions:NSXMLNodePreserveCDATA];
    
    svgXmlString = [self svgXmlString:svgXmlString sizedForExportWidth:imageWidth height:imageHeight];

    [svgToImagesConverter writeSVGAnimationAsImages:filePath
            svgXmlString:svgXmlString
            width:imageWidth height:imageHeight
            startTime:settings.startTime.floatValue endTime:settings.endTime.floatValue
            framesPerSecond:settings.framesPerSecond.integerValue
            outputFormat:settings.formatTitle
            outputOptions:settings.outputTitle
            includeAlpha:settings.includesAlpha
            progress:exportSheet.progress];
}

//==================================================================================
// generateCoreGraphicsCode:
//==================================================================================

- (IBAction)generateCoreGraphicsCode:(id)sender
{
    NSArray * selectedItems = [self selectedItemsInOutlineView];
    
    NSString * codeString = [svgToCoreGraphicsConverter convertSVGXMLElementsToCoreGraphics:selectedItems];
    #pragma unused(codeString)
}

//==================================================================================
// generateHTML5Video:
//==================================================================================

- (IBAction)generateHTML5Video:(id)sender
{
    [self showVideoExportSheetForAnimatedGIF:NO];
}

// Fills an End Time field with the export length stored in the document, else an estimate of
// the length of one loop, else 5 seconds; a small note beside the field says which
- (void)applyDefaultExportLengthToField:(NSTextField *)field
{
    NSString * note = nil;
    double seconds = [AnimationLoopEstimator defaultExportSecondsForDocument:self.document note:&note];
    field.stringValue = [AnimationLoopEstimator stringForSeconds:seconds];
    field.toolTip = note;

    NSView * container = field.superview;
    const NSInteger hintTag = 7731;
    [[container viewWithTag:hintTag] removeFromSuperview];

    CGFloat left = NSMaxX(field.frame) + 8;
    CGFloat width = NSWidth(container.bounds) - left - 10;
    if ((note.length == 0) || (width < 90))
    {
        return;
    }
    NSTextField * hint = [NSTextField wrappingLabelWithString:note];
    hint.tag = hintTag;
    hint.font = [NSFont systemFontOfSize:10];
    hint.textColor = NSColor.secondaryLabelColor;
    hint.translatesAutoresizingMaskIntoConstraints = YES;
    hint.frame = NSMakeRect(left, field.frame.origin.y - 14, width, 40);
    [container addSubview:hint];
}

- (IBAction)setExportLength:(id)sender
{
    [self.animationTimelineView timelinePromptExportLength:sender];
}

- (IBAction)setExportLengthToEstimatedLoop:(id)sender
{
    MacSVGDocument * macSVGDocument = self.document;
    AnimationLoopEstimate * estimate = [AnimationLoopEstimator estimateForRootElement:macSVGDocument.svgXmlDocument.rootElement];
    if (estimate.seconds > 0)
    {
        [self.animationTimelineView commitExportSeconds:estimate.seconds];
    }
    else
    {
        NSBeep();
    }
}

- (IBAction)clearExportLength:(id)sender
{
    [self.animationTimelineView commitExportSeconds:0];
}

- (IBAction)showElementIDTools:(id)sender
{
    if ([self refusesEditing])
    {
        return;
    }
    [ElementIDController showSheetForWindowController:self];
}

- (IBAction)generateAnimatedGIF:(id)sender
{
    [self showVideoExportSheetForAnimatedGIF:YES];
}

- (void)showVideoExportSheetForAnimatedGIF:(BOOL)animatedGIF
{
    _exportingAnimatedGIF = animatedGIF;
    self.videoSheetTitleTextField.alignment = NSTextAlignmentCenter;
    self.videoSheetTitleTextField.stringValue = animatedGIF ? @"Export Animated GIF" : @"Generate HTML5 MPEG-4 Video";
    self.videoWidthHintTextField.hidden = animatedGIF;
    self.videoHeightHintTextField.hidden = animatedGIF;

    NSWindow * hostWindow = self.window;

    DOMDocument * domDocument = (self.svgWebKitController.svgWebView).mainFrame.DOMDocument;
    DOMElement * documentElement = domDocument.documentElement;
    
    self.videoWidthTextField.stringValue = [self exportSizeStringForSVGLength:[documentElement getAttribute:@"width"]];
    self.videoHeightTextField.stringValue = [self exportSizeStringForSVGLength:[documentElement getAttribute:@"height"]];
    
    [self makeVideoProportionalCheckbox];
    [self updateVideoProportionalLinkView:nil];

    self.videoStartTimeTextField.stringValue = @"0.0";
    [self applyDefaultExportLengthToField:self.videoEndTimeTextField];
    
    self.videoFramesPerSecondTextField.stringValue = [NSString stringWithFormat:@"%ld", (long)self.animationFramesPerSecond];

    [hostWindow beginSheet:self.generateHTML5VideoSheet  completionHandler:^(NSModalResponse returnCode)
    {
        if (returnCode == NSModalResponseContinue)
        {
            [self saveVideoLocationWithDefaultName:@"Untitled"
                    toType:(animatedGIF ? @"com.compuserve.gif" : @"public.mpeg-4")];
        }
    }];
}

//==================================================================================
//	makeVideoProportionalCheckbox
//==================================================================================

- (void)makeVideoProportionalCheckbox
{
    if (self.videoProportionalCheckbox != nil)
    {
        return;
    }

    NSView * container = self.videoHeightTextField.superview;
    NSButton * checkbox = [NSButton checkboxWithTitle:@"Proportional Width/Height" target:self
            action:@selector(updateVideoProportionalLinkView:)];
    checkbox.state = NSControlStateValueOn;
    [checkbox sizeToFit];
    [checkbox setFrameOrigin:NSMakePoint(NSMinX(self.videoHeightTextField.frame), NSMinY(self.videoHeightTextField.frame) - 26)];
    checkbox.autoresizingMask = self.videoHeightTextField.autoresizingMask;
    [container addSubview:checkbox];
    self.videoProportionalCheckbox = checkbox;

    // The app does not link to the plug-in framework, which comes with the plug-ins
    self.videoProportionalLinkView = [[NSClassFromString(@"ProportionalLinkView") alloc] initBesideUpperControl:self.videoWidthTextField
            lowerControl:self.videoHeightTextField];
    [self.videoProportionalLinkView setUpperName:@"Width" lowerName:@"Height"];
    self.videoWidthTextField.delegate = self;
    self.videoHeightTextField.delegate = self;
}

- (IBAction)updateVideoProportionalLinkView:(id)sender
{
    self.videoProportionalLinkView.hidden = (self.videoProportionalCheckbox.state == NSControlStateValueOff);
    self.videoProportion = NSMakeSize(self.videoWidthTextField.integerValue, self.videoHeightTextField.integerValue);
}

//==================================================================================
//	controlTextDidChange:
//==================================================================================

- (void)controlTextDidChange:(NSNotification *)notification
{
    NSTextField * field = notification.object;
    BOOL widthChanged = (field == self.videoWidthTextField);
    if ((widthChanged == NO) && (field != self.videoHeightTextField))
    {
        return;
    }

    NSSize proportion = self.videoProportion;
    NSInteger pixels = field.integerValue;
    if (self.videoProportionalLinkView.hidden || (pixels <= 0) || (proportion.width <= 0) || (proportion.height <= 0))
    {
        return;
    }
    double value = pixels * (widthChanged ? proportion.height / proportion.width : proportion.width / proportion.height);
    NSInteger step = _exportingAnimatedGIF ? 1 : 2;     // MPEG-4 video needs even numbers
    NSInteger linkedPixels = MAX(lround(value / step) * step, step);
    (widthChanged ? self.videoHeightTextField : self.videoWidthTextField).stringValue =
            [NSString stringWithFormat:@"%ld", (long)linkedPixels];
}

//==================================================================================
//	saveHTML5Video:
//==================================================================================

- (IBAction) saveVideoButtonAction:(id)sender
{
    [self.window endSheet:self.generateHTML5VideoSheet returnCode:NSModalResponseContinue];
    [self.generateHTML5VideoSheet orderOut:sender];
}

//==================================================================================
//	cancelVideoButtonAction:
//==================================================================================

- (IBAction) cancelVideoButtonAction:(id)sender
{
    [self.window endSheet:self.generateHTML5VideoSheet returnCode:NSModalResponseCancel];
    [self.generateHTML5VideoSheet orderOut:sender];
}

//==================================================================================
//	saveLocationWithDefaultName:toType:
//==================================================================================

- (void)saveVideoLocationWithDefaultName:(NSString*)name toType:(NSString *)typeUTI
{
   // Build a new name for the file using the current name and
   // the filename extension associated with the specified UTI.
   CFStringRef newExtension = UTTypeCopyPreferredTagWithClass((__bridge CFStringRef)typeUTI,
                                   kUTTagClassFilenameExtension);
   NSString* newName = [name.stringByDeletingPathExtension
                       stringByAppendingPathExtension:(__bridge NSString*)newExtension];
   CFRelease(newExtension);
 
   // Set the default name for the file and show the panel.
   NSSavePanel*    panel = [NSSavePanel savePanel];
   panel.nameFieldStringValue = newName;
   if (_exportingAnimatedGIF)
   {
       panel.allowedFileTypes = @[@"gif"];
   }
   [panel beginSheetModalForWindow:self.window completionHandler:^(NSInteger result)
   {
        if (result == NSFileHandlingPanelOKButton)
        {
            NSURL *  theFile = panel.URL;
 
            // Write the contents in the new format.
            
            NSString * filePath = theFile.path;
            
            self.generatingVideoTitleTextField.stringValue = self->_exportingAnimatedGIF
                    ? @"Generating animated GIF…" : @"Generating HTML5 MPEG-4 video…";
            self.generatingVideoPathTextField.stringValue = filePath;
            self.generatingVideoWidthTextField.stringValue = self.videoWidthTextField.stringValue;
            self.generatingVideoHeightTextField.stringValue = self.videoHeightTextField.stringValue;
            self.generatingVideoFramesPerSecondTextField.stringValue = self.videoFramesPerSecondTextField.stringValue;
            self.generatingVideoStartTimeTextField.stringValue = self.videoStartTimeTextField.stringValue;
            self.generatingVideoEndTimeTextField.stringValue = self.videoEndTimeTextField.stringValue;
            self.generatingVideoCurrentTimeTextField.stringValue = self.videoStartTimeTextField.stringValue;

            [self.window beginSheet:self.generatingHTML5VideoSheet  completionHandler:^(NSModalResponse returnCode)
            {
                /*
                if (returnCode == NSModalResponseContinue)
                {
                    [self saveVideoLocationWithDefaultName:@"Untitled" toType:@"public.mpeg-4"]; // kUTTypeMPEG4
                }
                */
                
            }];

            [self exportHTML5Video:filePath];
        }
    }];
}

//==================================================================================
// pixelsForSVGLength:
//==================================================================================

// Returns 0 for lengths that depend on something else, such as percentages
- (CGFloat)pixelsForSVGLength:(NSString *)lengthString
{
    NSScanner * scanner = [NSScanner scannerWithString:lengthString ?: @""];
    double number = 0;
    if (![scanner scanDouble:&number])
    {
        return 0;
    }

    NSString * unit = [[lengthString substringFromIndex:scanner.scanLocation]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    NSNumber * pixels = @{@"": @1, @"px": @1, @"pt": @(96.0 / 72.0), @"pc": @16, @"in": @96,
            @"cm": @(96.0 / 2.54), @"mm": @(96.0 / 25.4)}[unit];
    return number * pixels.doubleValue;
}

//==================================================================================
// exportSizeStringForSVGLength:
//==================================================================================

// The size in whole pixels that the export sheets suggest for the document's width or height
- (NSString *)exportSizeStringForSVGLength:(NSString *)lengthString
{
    NSInteger pixels = lround([self pixelsForSVGLength:lengthString]) ?: lengthString.integerValue;
    return [NSString stringWithFormat:@"%ld", (long)pixels];
}

//==================================================================================
// svgXmlString:sizedForExportWidth:height:
//==================================================================================

// Returns a copy of the document that fills the exported picture or video frame, without the editor's zoom
- (NSString *)svgXmlString:(NSString *)svgXmlString sizedForExportWidth:(NSInteger)exportWidth height:(NSInteger)exportHeight
{
    NSXMLDocument * xmlDocument = [MacSVGLongValueReader documentWithXMLString:svgXmlString
            options:NSXMLNodePreserveCDATA | NSXMLNodePreserveWhitespace | ((MacSVGDocument *)self.document).xmlReadingOptions error:NULL];
    NSXMLElement * rootElement = xmlDocument.rootElement;
    if (rootElement == nil)
    {
        return svgXmlString;
    }

    NSXMLNode * styleAttribute = [rootElement attributeForName:@"style"];
    if (styleAttribute != nil)
    {
        styleAttribute.stringValue = [styleAttribute.stringValue
                stringByReplacingOccurrencesOfString:@"(?<![\\w-])zoom\\s*:[^;]*;?"
                withString:@"" options:NSRegularExpressionSearch
                range:NSMakeRange(0, styleAttribute.stringValue.length)];
    }

    // Without a viewBox, changing the size would not scale the drawing
    CGFloat width = [self pixelsForSVGLength:[rootElement attributeForName:@"width"].stringValue];
    CGFloat height = [self pixelsForSVGLength:[rootElement attributeForName:@"height"].stringValue];
    if (([rootElement attributeForName:@"viewBox"] == nil) && (width > 0) && (height > 0))
    {
        [rootElement addAttribute:[NSXMLNode attributeWithName:@"viewBox"
                stringValue:[NSString stringWithFormat:@"0 0 %g %g", width, height]]];
    }

    [rootElement removeAttributeForName:@"width"];
    [rootElement removeAttributeForName:@"height"];
    [rootElement addAttribute:[NSXMLNode attributeWithName:@"width"
            stringValue:[NSString stringWithFormat:@"%ld", (long)exportWidth]]];
    [rootElement addAttribute:[NSXMLNode attributeWithName:@"height"
            stringValue:[NSString stringWithFormat:@"%ld", (long)exportHeight]]];

    return [xmlDocument XMLStringWithOptions:NSXMLNodePreserveCDATA];
}

//==================================================================================
// exportHTML5Video
//==================================================================================

- (IBAction)exportHTML5Video:(NSString *)filePath
{
    SVGtoVideoConverter * svgToVideoConverter = [[SVGtoVideoConverter alloc] init];
    
    NSInteger movieWidth = (self.videoWidthTextField.stringValue).integerValue;
    NSInteger movieHeight = (self.videoHeightTextField.stringValue).integerValue;
    
    float startTime = (self.videoStartTimeTextField.stringValue).floatValue;
    float endTime = (self.videoEndTimeTextField.stringValue).floatValue;
    NSInteger framesPerSecond = (self.videoFramesPerSecondTextField.stringValue).integerValue;
    
    if (movieWidth == 0)
    {
        movieWidth = 320;
    }

    if (movieHeight == 0)
    {
        movieHeight = 240;
    }
    
    MacSVGDocument * macSVGDocument = self.document;
    NSString * svgXmlString = [macSVGDocument.svgXmlDocument XMLStringWithOptions:NSXMLNodePreserveCDATA];
    svgXmlString = [self svgXmlString:svgXmlString sizedForExportWidth:movieWidth height:movieHeight];

    svgToVideoConverter.document = macSVGDocument;
    svgToVideoConverter.outputAnimatedGIF = _exportingAnimatedGIF;
    _videoConverter = svgToVideoConverter;

    [svgToVideoConverter writeSVGAnimationAsMovie:filePath
            svgXmlString:svgXmlString
            width:movieWidth height:movieHeight
            startTime:startTime endTime:endTime
            framesPerSecond:framesPerSecond
            currentTimeTextLabel:self.generatingVideoCurrentTimeTextField
            generatingHTML5VideoSheet:self.generatingHTML5VideoSheet
            hostWindow:self.window];
}

- (IBAction)cancelGeneratingVideoButtonAction:(id)sender
{
    _videoConverter.cancelled = YES;
    [self.window endSheet:self.generatingHTML5VideoSheet returnCode:NSModalResponseCancel];
    [self.generatingHTML5VideoSheet orderOut:sender];
}

// AirDrop methods

- (IBAction)shareWebPreviewURL:(id)sender
{
    NSString * urlString = [self webPreviewURLString];

    NSURL* url = [NSURL URLWithString:urlString];

    NSSharingServicePicker *sharingServicePicker = [[NSSharingServicePicker alloc] initWithItems:[NSArray arrayWithObjects:url, nil]];
    sharingServicePicker.delegate = self;

    [sharingServicePicker showRelativeToRect:shareWebPreviewURLButton.bounds
                                      ofView:shareWebPreviewURLButton
                               preferredEdge:NSMinYEdge];
}


- (NSRect) sharingService: (NSSharingService *) sharingService
sourceFrameOnScreenForShareItem: (id<NSPasteboardWriting>) item
{
    if([item isKindOfClass: [NSURL class]])
    {
        //return a rect from where the image will fly
        return NSZeroRect;
    }

    return NSZeroRect;
}

- (NSImage *) sharingService: (NSSharingService *) sharingService
 transitionImageForShareItem: (id <NSPasteboardWriting>) item
                 contentRect: (NSRect *) contentRect
{
    if([item isKindOfClass: [NSURL class]])
    {

        return [NSImage imageNamed:@"svg-logo.png"];
    }

    return nil;
}

- (id < NSSharingServiceDelegate >)sharingServicePicker:(NSSharingServicePicker *)sharingServicePicker delegateForSharingService:(NSSharingService *)sharingService
{
    return self;
}


@end
