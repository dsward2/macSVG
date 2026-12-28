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
#import "MacSVGDocumentObjects.h"

@class XMLOutlineView;
@class MacSVGDocumentWindowController;
@class DOMSelectionControlsManager;
@class MacSVGOutlinePaneController;

// must be a valid UTI, NSPasteboardItem rejects other type strings
#define XML_OUTLINE_PBOARD_TYPE      @"com.arkphone.macsvg.xml-outline-node"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


@interface XMLOutlineController : NSObject <NSOutlineViewDelegate, NSOutlineViewDataSource, NSMenuDelegate, NSMenuItemValidation, NSTextViewDelegate,
        MacSVGOutlineEditing, MacSVGDocumentObject>
{
    __weak DOMSelectionControlsManager * domSelectionControlsManager;
    __weak id<MacSVGToolSettingsReading> toolSettings;
@private
    NSMutableDictionary * iconImagesDictionary;
    BOOL draggingOutlineItems;
    BOOL validatingDrop;
    BOOL acceptingDrop;
}

@property(weak) MacSVGDocumentWindowController * macSVGDocumentWindowController;
@property(weak, readonly) XMLOutlineView * xmlOutlineView;
@property(weak) NSWindow * xmlTextEditSheet;
@property(strong) NSTextField * editErrorTextField;
@property(strong) NSTextView * xmlTextEditView;

@property (strong) NSArray * holdSelectedItems;

@property(assign) BOOL draggingActive;
@property(assign) BOOL keepCurrentEditorDisplayed;

@property(strong) NSXMLElement * editElement;
@property(strong) NSArray * draggedNodes;


// Makes the outline of the pane show the document. The window controller calls this once, before the other methods here.
- (void)connectToPane:(MacSVGOutlinePaneController *)pane;

- (void)reloadData;
- (void)reloadView;
- (void)updateRowIcons;      // after a change of the selected rows

- (IBAction)outlineViewAction:(id)sender;

@property (readonly, copy) NSArray *selectedNodes;

- (void)selectElement:(NSXMLElement *)aElement;

@property (readonly, copy) NSArray *selectedItems;
@property (readonly, copy) NSArray *selectedElementIDs;

- (void)setSelectedXMLElements:(NSArray *)selectedXMLElements;
- (void)setSelectedXMLDOMElements:(NSArray *)selectedXMLDOMElements;

- (void)deleteSelectedNodesWithActionName:(NSString *)actionName;
- (void)reloadVisibilityCheckboxes;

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
