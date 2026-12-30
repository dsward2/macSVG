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
@class MacSVGEditorArea;
@class MacSVGTypingKeeper;

@interface EditorUIFrameController : NSObject <MacSVGDocumentObject>
{
}
@property(weak) XMLAttributesTableController * xmlAttributesTableController;

@property(weak) MacSVGEditorArea * editorArea;       // the menu with editors and the place for the editor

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

// The editor stays, unless the changes remove the element or attribute that it shows or select another one
- (void)keepEditorDuringChanges:(NS_NOESCAPE void (^)(void))changes;

// What others typed or drew is shown in the block. The text that someone is typing here stays.
- (void)showChangesOfOthers:(NS_NOESCAPE void (^)(void))show;     // of other people
- (void)showChangesBy:(NSString *)who changes:(NS_NOESCAPE void (^)(void))show;     // who starts a sentence
@property(readonly) BOOL isShowingChangesOfOthers;
@property(readonly) MacSVGTypingKeeper * typingKeeper;
- (void)didKeepTypedValue;                              // while changes of others are shown: they changed the same value
- (void)didLoseTypedText:(NSString *)typedText;         // and this if the attribute is gone

- (void)removeTypingFromUndoInTextView:(NSTextView *)textView;     // before it gets another text

@end
