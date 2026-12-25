//
//  XMLOutlineController.h
//  macSVG
//
//  Created by Douglas Ward on 9/18/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>
#import "MacSVGPanelProtocols.h"

@class XMLOutlineView;
@class MacSVGDocumentWindowController;
@class DOMSelectionControlsManager;

// must be a valid UTI, NSPasteboardItem rejects other type strings
#define XML_OUTLINE_PBOARD_TYPE      @"com.arkphone.macsvg.xml-outline-node"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


@interface XMLOutlineController : NSObject <NSOutlineViewDelegate, NSOutlineViewDataSource, NSMenuDelegate, NSMenuItemValidation, NSTextViewDelegate,
        MacSVGOutlineEditing>
{
    IBOutlet DOMSelectionControlsManager * domSelectionControlsManager;
    IBOutlet id<MacSVGToolSettingsReading> toolSettings;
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

- (void)updateOutlineHasSelection;
- (void)deleteSelectedNodesWithActionName:(NSString *)actionName;

- (IBAction)visibilityCheckboxAction:(id)sender;

- (void)expandAllNodes;
- (void)expandElementInOutline:(NSXMLElement *)aElement;

- (void)addSelectionIndexesForChildNodes:(NSXMLNode *)parentNode
        selectionIndexes:(NSMutableIndexSet *)selectionIndexes;

- (IBAction) applyEditXMLText:(id)sender;
- (IBAction) cancelEditXMLText:(id)sender;

- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toXMLElement:(NSXMLElement *)targetElement;
- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toDOMElement:(DOMElement *)targetElement;

@end


#pragma clang diagnostic pop
