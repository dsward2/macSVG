//
//  AttributeEditorPlugInController.h
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGDocumentObjects.h"

@class EditorUIFrameController;
@class DOMEvent;
@class SVGXMLDOMSelectionManager;
@class MacSVGAttributesPaneController;

@interface AttributeEditorPlugInController : NSObject <MacSVGDocumentObject>
{
    __weak EditorUIFrameController * editorUIFrameController;
    NSView * attributeEditorPlugInView;
    //IBOutlet NSPopUpButton * attributeEditorPlugInPopUpButton;
    __weak SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;
}

@property(weak) NSScrollView * pluginHostScrollView;

@property(strong) NSXMLElement * currentXMLElementForAttribute;
@property(strong) NSString * currentAttributeName;
@property(strong) id currentPlugin;

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here

-(void)setEnabled:(BOOL)enabled;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

- (void) handlePluginEvent:(DOMEvent *)event;

#pragma clang diagnostic pop

- (void)loadAttributeEditorPlugIn:(NSString *)selectedAttributeEditorPlugIn;
- (void)attributesDidChange;
- (NSMutableArray *) contextMenuItemsForPlugin;

@end
