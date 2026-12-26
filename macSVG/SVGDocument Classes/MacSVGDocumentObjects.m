//
//  MacSVGDocumentObjects.m
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "MacSVGDocumentObjects.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "DOMSelectionControlsManager.h"
#import "DOMMouseEventsController.h"
#import "SVGPathEditor.h"
#import "SVGPolylineEditor.h"
#import "SVGLineEditor.h"
#import "XMLOutlineController.h"
#import "XMLAttributesTableController.h"
#import "SVGElementsTableController.h"
#import "EditorUIFrameController.h"
#import "ElementEditorPlugInController.h"
#import "AttributeEditorPlugInController.h"
#import "AttributeEditorController.h"
#import "TextEditorController.h"
#import "ValidAttributesController.h"
#import "SVGHelpManager.h"
#import "SVGtoCoreGraphicsConverter.h"
#import "PathFunctions.h"
#import "EmbeddedFontEncoder.h"
#import "macSVG-Swift.h"

@implementation MacSVGDocumentObjects

- (instancetype)initWithWindowController:(MacSVGDocumentWindowController *)windowController
{
    self = [super init];
    if (self)
    {
        _windowController = windowController;
        [self makeObjects];
        [self connectObjects];
    }
    return self;
}

// ================================================================

// No object uses another one while it is made
- (void)makeObjects
{
    _toolSettings = [[MacSVGToolSettings alloc] init];

    _svgWebKitController = [[SVGWebKitController alloc] init];
    _svgXMLDOMSelectionManager = [[SVGXMLDOMSelectionManager alloc] init];
    _domSelectionControlsManager = [[DOMSelectionControlsManager alloc] init];
    _domMouseEventsController = [[DOMMouseEventsController alloc] init];
    _svgPathEditor = [[SVGPathEditor alloc] init];
    _svgPolylineEditor = [[SVGPolylineEditor alloc] init];
    _svgLineEditor = [[SVGLineEditor alloc] init];

    _xmlOutlineController = [[XMLOutlineController alloc] init];
    _xmlAttributesTableController = [[XMLAttributesTableController alloc] init];
    _svgElementsTableController = [[SVGElementsTableController alloc] init];

    _editorUIFrameController = [[EditorUIFrameController alloc] init];
    _elementEditorPlugInController = [[ElementEditorPlugInController alloc] init];
    _attributeEditorPlugInController = [[AttributeEditorPlugInController alloc] init];
    _attributeEditorController = [[AttributeEditorController alloc] init];
    _textEditorController = [[TextEditorController alloc] init];
    _validAttributesController = [[ValidAttributesController alloc] init];

    _svgHelpManager = [[SVGHelpManager alloc] init];
    _svgToCoreGraphicsConverter = [[SVGtoCoreGraphicsConverter alloc] init];
    _pathFunctions = [[PathFunctions alloc] init];
    _embeddedFontEncoder = [[EmbeddedFontEncoder alloc] init];
}

// ================================================================

// Every object takes what it needs from this one. The order doesn't matter, because they only store it.
- (void)connectObjects
{
    for (id<MacSVGDocumentObject> object in @[
            self.svgWebKitController, self.svgXMLDOMSelectionManager, self.domSelectionControlsManager,
            self.domMouseEventsController, self.svgPathEditor, self.svgPolylineEditor, self.svgLineEditor,
            self.xmlOutlineController, self.xmlAttributesTableController, self.svgElementsTableController,
            self.editorUIFrameController, self.elementEditorPlugInController, self.attributeEditorPlugInController,
            self.attributeEditorController, self.textEditorController, self.validAttributesController])
    {
        [object connectToObjects:self];
    }

    self.svgHelpManager.macSVGDocumentWindowController = self.windowController;
    self.svgToCoreGraphicsConverter.macSVGDocumentWindowController = self.windowController;
    self.pathFunctions.macSVGDocumentWindowController = self.windowController;
}

@end
