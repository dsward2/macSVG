//
//  EditorUIFrameController
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "XMLAttributesTableController.h"
#import "ElementEditorPlugInController.h"
#import "AttributeEditorPlugInController.h"
#import "AttributeEditorController.h"
#import "TextEditorController.h"
#import "ValidAttributesController.h"
#import "MacSVGDocumentObjects.h"

@class MacSVGDocumentWindowController;
@class DOMEvent;

@class ElementEditorPlugInController;
@class AttributeEditorPlugInController;
@class AttributeEditorController;
@class TextEditorController;
@class ValidAttributesController;
@class MacSVGPlugin;
@class MacSVGAttributesPaneController;

@interface EditorUIFrameController : NSObject <MacSVGDocumentObject>
{
}
@property(weak) XMLAttributesTableController * xmlAttributesTableController;

@property(weak) NSView * editorPanelFrameView;
@property(weak) NSPopUpButton * editorPanelPopUpButton;

@property(weak) MacSVGDocumentWindowController * macSVGDocumentWindowController;

@property(weak) ElementEditorPlugInController * elementEditorPlugInController;
@property(weak) AttributeEditorPlugInController * attributeEditorPlugInController;
@property(weak) AttributeEditorController * attributeEditorController;
@property(weak) TextEditorController * textEditorController;
@property(weak) ValidAttributesController * validAttributesController;

@property(strong) NSString * editorContext;
@property(strong) NSString * elementName;
@property(strong) NSString * attributeName;
@property(strong) NSString * currentEditorKind;

@property(strong) NSMutableArray * editorPanelsArray;

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here. Connects the five editors too.

- (MacSVGPlugin *)currentPlugin;

- (IBAction)setEditorFrameContent:(id)sender;

- (void)setAttributeEditorView;
- (void)setTextEditorView;
- (void)setValidAttributesView;
- (void)setEmptyView;

- (void)reloadData;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

- (void)handlePluginEvent:(DOMEvent *)event;

#pragma clang diagnostic pop

- (void)addEditorPanelItemWithTitle:(NSString *)titleString kind:(NSString *)kindString;

- (void)setValidEditorsForXMLNode:(NSXMLNode *)node
        elementName:(NSString *)aElementName
        attributeName:(NSString *)aAttributeName context:(NSString *)aContext;

- (NSMutableArray *) contextMenuItemsForPlugin;
- (void)removeTypingFromUndoInTextView:(NSTextView *)textView;     // before it gets another text

@end
