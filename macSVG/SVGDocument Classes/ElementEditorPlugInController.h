//
//  ElementEditorPlugInController.h
//  macSVG
//
//  Created by Douglas Ward on 3/2/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGDocumentObjects.h"

@class EditorUIFrameController;
@class DOMEvent;
@class SVGXMLDOMSelectionManager;
@class MacSVGAttributesPaneController;

@interface ElementEditorPlugInController : NSObject <MacSVGDocumentObject>
{
    __weak SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;
    __weak EditorUIFrameController * editorUIFrameController;
    NSView * elementEditorPlugInView;
}

@property(weak) NSScrollView * pluginHostScrollView;

@property(strong) NSXMLElement * currentXmlElement;
@property(strong) NSString * currentElementName;
@property(strong) id currentPlugin;

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here

- (void)setEnabled:(BOOL)enabled;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

- (void) handlePluginEvent:(DOMEvent *)event;

#pragma clang diagnostic pop

- (void)loadElementEditorPlugIn:(NSString *)selectedElementEditorPlugIn;
- (void)attributesDidChange;
- (NSMutableArray *) contextMenuItemsForPlugin;

@end
