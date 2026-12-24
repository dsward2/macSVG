//
//  XMLOutlineController.h
//  macSVG
//
//  Created by Douglas Ward on 9/18/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

@class XMLOutlineView;
@class MacSVGDocumentWindowController;
@class DOMSelectionControlsManager;
@class ToolSettingsPopoverViewController;
@class SelectedElementsInfoPopoverViewController;

// must be a valid UTI, NSPasteboardItem rejects other type strings
#define XML_OUTLINE_PBOARD_TYPE      @"com.arkphone.macsvg.xml-outline-node"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


@interface XMLOutlineController : NSObject <NSOutlineViewDelegate, NSOutlineViewDataSource, NSMenuDelegate, NSMenuItemValidation, NSTextViewDelegate>
{
    IBOutlet DOMSelectionControlsManager * domSelectionControlsManager;
    IBOutlet ToolSettingsPopoverViewController * toolSettingsPopoverViewController;
@private
    NSMutableDictionary * iconImagesDictionary;
    BOOL draggingOutlineItems;
    BOOL validatingDrop;
    BOOL acceptingDrop;
}

@property(weak) IBOutlet MacSVGDocumentWindowController * macSVGDocumentWindowController;
@property(weak) IBOutlet XMLOutlineView * xmlOutlineView;
@property(weak) IBOutlet NSWindow * xmlTextEditSheet;
@property(strong) IBOutlet NSTextField * editErrorTextField;
@property(strong) IBOutlet NSTextView * xmlTextEditView;

// buttons below the outline that act on the selected elements
@property (weak) IBOutlet NSButton * addElementButton;
@property (weak) IBOutlet NSButton * deleteElementButton;
@property (weak) IBOutlet NSButton * duplicateElementButton;
@property (weak) IBOutlet NSButton * editXMLTextButton;
@property (weak) IBOutlet NSButton * selectedElementsInfoButton;

@property (weak) IBOutlet NSTableColumn * isVisibleColumn;
@property (weak) IBOutlet NSTableColumn * isLockedColumn;
@property (weak) IBOutlet NSTableColumn * itemKindColumn;
@property (weak) IBOutlet NSTableColumn * elementNameColumn;

@property (strong) NSArray * holdSelectedItems;

@property(assign) BOOL draggingActive;
@property(assign) BOOL keepCurrentEditorDisplayed;
@property(assign) BOOL isAwake;

@property(strong) NSXMLElement * editElement;
@property(strong) NSArray * draggedNodes;

@property(weak) IBOutlet NSPopover * selectedElementsInfoPopover;
@property(weak) IBOutlet SelectedElementsInfoPopoverViewController * selectedElementsInfoPopoverViewController;

- (void)setColumnHeaders;
- (void)reloadData;
- (void)reloadView;
- (void)registerDragTypes;

- (IBAction)outlineViewAction:(id)sender;

@property (readonly, copy) NSArray *selectedNodes;

- (void)selectElement:(NSXMLElement *)aElement;

@property (readonly, copy) NSArray *selectedItems;
@property (readonly, copy) NSArray *selectedElementIDs;

- (void)setSelectedXMLElements:(NSArray *)selectedXMLElements;
- (void)setSelectedXMLDOMElements:(NSArray *)selectedXMLDOMElements;

- (void)updateOutlineButtonsEnabled;
- (IBAction)addElementAction:(id)sender;
- (IBAction)deleteElementAction:(id)sender;
- (void)deleteSelectedNodesWithActionName:(NSString *)actionName;
- (IBAction)duplicateElementAction:(id)sender;
- (IBAction)addGroupElementAction:(id)sender;
- (IBAction)editXMLTextAction:(id)sender;
- (IBAction)selectedElementsInfoAction:(id)sender;

- (IBAction)visibilityCheckboxAction:(id)sender;

- (void)expandAllNodes;
- (void)expandElementInOutline:(NSXMLElement *)aElement;

- (void)addSelectionIndexesForChildNodes:(NSXMLNode *)parentNode
        selectionIndexes:(NSMutableIndexSet *)selectionIndexes;

- (IBAction) applyEditXMLText:(id)sender;
- (IBAction) cancelEditXMLText:(id)sender;

- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toXMLElement:(NSXMLElement *)targetElement;
- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toDOMElement:(DOMElement *)targetElement;

- (void)nudgeSelectedItemsUp;
- (void)nudgeSelectedItemsDown;
- (void)nudgeSelectedItemsLeft;
- (void)nudgeSelectedItemsRight;

@end


#pragma clang diagnostic pop
