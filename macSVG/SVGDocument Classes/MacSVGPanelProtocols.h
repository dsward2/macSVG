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

@class MacSVGEditCommandList;

NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UI_ACTOR
@protocol MacSVGViewReloading <NSObject>

- (void)reloadAllViews;     // outline, attributes, canvas and timeline, after a change to the document
- (void)reloadWebView;      // the same without the outline

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGAttributeEditing <NSObject>

- (void)reloadAttributesTableData;
- (void)updateSelections;   // the attributes table, and the selection drawn on the canvas

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGDocumentChanging <NSObject>

// Changes the document as an edit that the user can undo, and shows the change in the window.
// Returns NO, with the document as it was, if that is not possible.
- (BOOL)changeWithEditCommands:(MacSVGEditCommandList *)commands actionName:(NSString *)actionName;

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGToolModeChoosing <NSObject>

@property(nonatomic, readonly) NSUInteger currentToolMode;  // one of the toolMode... constants

// Chooses the tool as a click in the tool palette does, with its button, cursor and handles
- (void)setToolMode:(NSUInteger)newToolMode;

// The Transform tool has no mode of its own. Starts it for the selected element, or steps to its next kind of transform.
- (IBAction)transformToolButtonAction:(nullable id)sender;

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGElementsPanelShowing <NSObject>

// The panel above the outline shows either the tools or the list of SVG elements
- (IBAction)svgToolsButtonClicked:(nullable id)sender;
- (IBAction)svgElementsButtonClicked:(nullable id)sender;

@end

// An editor in the attributes pane with a text that is only changed in the document when it is saved
NS_SWIFT_UI_ACTOR
@protocol MacSVGTextEditing <NSObject>

- (IBAction)saveChangesButtonAction:(nullable id)sender;
- (IBAction)revertButtonAction:(nullable id)sender;

@end

// Edits of the elements that are selected in the outline
NS_SWIFT_UI_ACTOR
@protocol MacSVGOutlineEditing <NSObject>

- (IBAction)addElementAction:(nullable id)sender;       // the one that is selected in the list of SVG elements
- (IBAction)deleteElementAction:(nullable id)sender;
- (IBAction)duplicateElementAction:(nullable id)sender;
- (IBAction)addGroupElementAction:(nullable id)sender;
- (IBAction)editXMLTextAction:(nullable id)sender;
- (IBAction)selectedElementsInfoAction:(NSView *)sender;    // the popover points at the sender

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGAttributesTableEditing <NSObject>

- (IBAction)addAttributeAction:(nullable id)sender;
- (IBAction)deleteAttributeAction:(nullable id)sender;

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGAttributeHelpShowing <NSObject>

// for the attribute that is selected in the table or list with the keyboard focus
- (IBAction)showAttributeDocumentation:(nullable id)sender;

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

// How the window shows the selection and the handles of the path editors: colors as "#rrggbb", sizes with "px"
NS_SWIFT_UI_ACTOR
@protocol MacSVGToolSettingsReading <NSObject>

@property(nonatomic, readonly) NSString * selectionStrokeColor;
@property(nonatomic, readonly) NSString * selectionStrokeWidth;
@property(nonatomic, readonly) NSString * selectionHandleColor;
@property(nonatomic, readonly) NSString * selectionHandleSize;

@property(nonatomic, readonly) NSString * pathEndpointStrokeColor;
@property(nonatomic, readonly) NSString * pathEndpointStrokeWidth;
@property(nonatomic, readonly) NSString * pathEndpointFillColor;
@property(nonatomic, readonly) NSString * pathEndpointRadius;

@property(nonatomic, readonly) NSString * pathCurvePointStrokeColor;
@property(nonatomic, readonly) NSString * pathCurvePointStrokeWidth;
@property(nonatomic, readonly) NSString * pathCurvePointFillColor;
@property(nonatomic, readonly) NSString * pathCurvePointRadius;

@property(nonatomic, readonly) NSString * pathLineStrokeColor;
@property(nonatomic, readonly) NSString * pathLineStrokeWidth;

@property(nonatomic, readonly) BOOL showCheckerboardBackground;
@property(nonatomic, readonly) BOOL validateElementPlacement;   // offer only the places that the SVG DTD allows

@end

NS_SWIFT_UI_ACTOR
@protocol MacSVGToolSettingsHosting <NSObject>

- (void)toolSettingsDidFinish:(nullable id)sender;  // closes the popover and shows the new settings

@end

NS_ASSUME_NONNULL_END
