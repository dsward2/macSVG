//
//  MacSVGDocumentObjects.h
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>

@class MacSVGDocumentObjects;
@class MacSVGDocumentWindowController;
@class MacSVGToolSettings;
@class SVGWebKitController;
@class SVGXMLDOMSelectionManager;
@class DOMSelectionControlsManager;
@class DOMMouseEventsController;
@class SVGPathEditor;
@class SVGPolylineEditor;
@class SVGLineEditor;
@class XMLOutlineController;
@class XMLAttributesTableController;
@class SVGElementsTableController;
@class EditorUIFrameController;
@class ElementEditorPlugInController;
@class AttributeEditorPlugInController;
@class AttributeEditorController;
@class TextEditorController;
@class ValidAttributesController;
@class SVGHelpManager;
@class SVGtoCoreGraphicsConverter;
@class PathFunctions;
@class EmbeddedFontEncoder;

// Stores the other objects it uses. Called once, before any other method.
@protocol MacSVGDocumentObject <NSObject>
- (void)connectToObjects:(MacSVGDocumentObjects *)objects;
@end

// The objects behind one document window. This is the only place that makes them and connects them to each other.
// The window controller owns this object, and connects the views afterwards.
@interface MacSVGDocumentObjects : NSObject

// All objects exist and are connected when this returns
- (instancetype)initWithWindowController:(MacSVGDocumentWindowController *)windowController;
- (instancetype)init NS_UNAVAILABLE;

@property(weak, readonly) MacSVGDocumentWindowController * windowController;

@property(strong, readonly) MacSVGToolSettings * toolSettings;

// canvas
@property(strong, readonly) SVGWebKitController * svgWebKitController;
@property(strong, readonly) SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;
@property(strong, readonly) DOMSelectionControlsManager * domSelectionControlsManager;
@property(strong, readonly) DOMMouseEventsController * domMouseEventsController;
@property(strong, readonly) SVGPathEditor * svgPathEditor;
@property(strong, readonly) SVGPolylineEditor * svgPolylineEditor;
@property(strong, readonly) SVGLineEditor * svgLineEditor;

// outline, attributes and elements
@property(strong, readonly) XMLOutlineController * xmlOutlineController;
@property(strong, readonly) XMLAttributesTableController * xmlAttributesTableController;
@property(strong, readonly) SVGElementsTableController * svgElementsTableController;

// editors
@property(strong, readonly) EditorUIFrameController * editorUIFrameController;
@property(strong, readonly) ElementEditorPlugInController * elementEditorPlugInController;
@property(strong, readonly) AttributeEditorPlugInController * attributeEditorPlugInController;
@property(strong, readonly) AttributeEditorController * attributeEditorController;
@property(strong, readonly) TextEditorController * textEditorController;
@property(strong, readonly) ValidAttributesController * validAttributesController;

// functions
@property(strong, readonly) SVGHelpManager * svgHelpManager;
@property(strong, readonly) SVGtoCoreGraphicsConverter * svgToCoreGraphicsConverter;
@property(strong, readonly) PathFunctions * pathFunctions;
@property(strong, readonly) EmbeddedFontEncoder * embeddedFontEncoder;

@end
