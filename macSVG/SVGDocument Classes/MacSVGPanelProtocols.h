//
//  MacSVGPanelProtocols.h
//  macSVG
//
//  What the panels of a document window may ask of the window, for Objective-C and Swift.
//  MacSVGDocumentWindowController provides all of it.
//
//  Give a panel only the protocols it uses, not the window controller. Then the panel can be
//  replaced or tested on its own. To read or watch the editing state, use MacSVGEditorState.
//
//  Add a method here only when a panel needs it. Keep legacy WebView and WebKit DOM types out.
//

#import <Cocoa/Cocoa.h>
#import "MacSVGCanvas.h"
#import "MacSVGToolModes.h"

NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UI_ACTOR
@protocol MacSVGViewReloading <NSObject>

- (void)reloadAllViews;     // outline, attributes, canvas and timeline, after a change to the document
- (void)reloadWebView;      // the same without the outline

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGAttributeEditing <NSObject>

// Stores the attributes in the element and updates the canvas. Each attribute is a dictionary
// with a name and a value. The caller saves the Undo step.
- (void)userChangedElement:(NSXMLElement *)aElement attributes:(NSMutableArray *)xmlAttributesArray;

- (void)reloadAttributesTableData;
- (void)updateSelections;   // the attributes table, and the selection drawn on the canvas

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGToolModeChoosing <NSObject>

@property(nonatomic, readonly) NSUInteger currentToolMode;  // one of the toolMode... constants

// Chooses the tool as a click in the tool palette does, with its button, cursor and handles
- (void)setToolMode:(NSUInteger)newToolMode;

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGSelectionReading <NSObject>

// a dictionary with an xmlElement and a domElement for each selected element
@property(readonly, copy) NSMutableArray * selectedElementsArray;

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGCanvasProviding <NSObject>

@property(nonatomic, readonly) id<MacSVGCanvas> canvas;

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGToolSettingsHosting <NSObject>

- (void)toolSettingsDidFinish:(nullable id)sender;  // closes the popover and shows the new settings

@end

NS_ASSUME_NONNULL_END
