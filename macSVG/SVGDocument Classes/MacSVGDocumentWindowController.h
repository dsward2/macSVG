//
//  MacSVGDocumentWindowController.h
//  macSVG
//
//  Created by Douglas Ward on 7/29/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "MacSVGToolModes.h"
#import "MacSVGPanelProtocols.h"

@class MacSVGOutlinePaneController;
@class MacSVGTimelinePaneController;
@class MacSVGAttributesPaneController;
@class MacSVGCanvasPaneController;
@class MacSVGDocumentSplitViews;
@class MacSVGDocumentObjects;
@class TimelineLabelsTableViewDelegate;
@class MacSVGEditCommandList;
@class FilterGeneratorWindowController;
@class AnimationHelperWindowController;
@class SVGXMLDOMSelectionManager;
@class XMLOutlineController;
@class XMLAttributesTableController;
@class SVGWebKitController;
@class HorizontalRulerView;
@class VerticalRulerView;
@class SVGElementsTableController;
@class AnimationTimelineView;
@class EditorUIFrameController;
@class EmbeddedFontEncoder;
@class DOMEvent;
@class MacSVGToolSettings;
@class SVGHelpManager;
@class DOMElement;
@class SVGtoCoreGraphicsConverter;
@class PathFunctions;
@class MacSVGEditorState;

// The current time of an animation: it shows the running time, and accepts a new time typed by the user.
// Return jumps to the typed time; Escape, Tab or a click elsewhere leaves the time unchanged.
@interface MacSVGTimeField : NSTextField
@property (copy) void (^commitTime)(double seconds);
@end

@interface MacSVGDocumentWindowController : NSWindowController <NSMenuDelegate, NSSharingServiceDelegate, NSSharingServicePickerDelegate, NSMenuItemValidation,
        MacSVGViewReloading, MacSVGAttributeEditing, MacSVGDocumentChanging, MacSVGToolModeChoosing, MacSVGSelectionReading, MacSVGCanvasProviding,
        MacSVGToolSettingsHosting, MacSVGElementsPanelShowing, MacSVGAttributeHelpShowing>
{
    IBOutlet NSView * infoView;
    IBOutlet NSTextField * selectedElementID;
    IBOutlet NSTextField * selectedElementBounds;

    @private

    IBOutlet NSTextView * detailTextView;
    IBOutlet NSFormCell * selectionOutput;
	IBOutlet NSTextView * infoTextView;
    
    IBOutlet NSView * toolsAndElementsSwitchContainer;
    
    IBOutlet NSView * toolsAndElementsPane;
    IBOutlet NSView * toolsAndElementsView;
    IBOutlet NSView * svgElementsPanel;
    IBOutlet NSView * svgToolsPanel;
    IBOutlet NSView * toolPaletteContainer;

    __weak IBOutlet NSTableView * elementsTableView;
    __weak IBOutlet NSPopUpButton * elementCategoriesPopUpButton;

    __weak IBOutlet NSWindow * xmlTextEditSheet;
    __weak IBOutlet NSTextView * xmlTextEditView;
    __weak IBOutlet NSTextField * xmlTextEditErrorTextField;
    __weak IBOutlet NSButton * xmlTextEditApplyButton;
    __weak IBOutlet NSButton * xmlTextEditCancelButton;

    MacSVGDocumentSplitViews * splitViews;
    
    IBOutlet NSButton * webBrowserPreviewButton;
    MacSVGOutlinePaneController * outlinePane;
    MacSVGTimelinePaneController * timelinePane;
    TimelineLabelsTableViewDelegate * timelineLabels;
    MacSVGAttributesPaneController * attributesPane;
    MacSVGCanvasPaneController * canvasPane;
    
    MacSVGDocumentObjects * documentObjects;    // owns the objects of this window; the properties below are weak
    SVGtoCoreGraphicsConverter * svgToCoreGraphicsConverter;
    
    IBOutlet NSButton * shareWebPreviewURLButton;
        
    
    NSXMLNode * selectedNode;
}

//@property(assign) float rulerScale;
@property(weak) HorizontalRulerView * horizontalRulerView;
@property(weak) VerticalRulerView * verticalRulerView;

@property(nonatomic, readonly) MacSVGEditorState * editorState;   // the editing state of this window
@property(nonatomic, assign) NSUInteger currentToolMode;           // kept in editorState
@property(assign) BOOL creatingNewElement;

// For the document, see its isViewOnly
- (void)changeToViewOnly:(BOOL)isViewOnly;
// Beeps and returns YES if the document can only be viewed. For the start of each editing command.
- (BOOL)refusesEditing;
@property(assign) BOOL pastingFromCanvasMenu;

@property(strong) NSMutableArray * pluginsArray;
@property(nonatomic, copy) NSString * selectedPathMode;            // kept in editorState
@property(strong) NSString * currentTimeString;
@property(assign) NSInteger animationFramesPerSecond;   // size of one step of the frame stepper; the export dialogs start from it
@property(strong) NSTextField * framesPerSecondTextField;
@property(strong) NSPopover * timelinePopover;
@property(strong) FilterGeneratorWindowController * filterGeneratorWindowController;
@property(strong) AnimationHelperWindowController * animationHelperWindowController;
@property(strong) NSTextField * exportLengthStatusLabel;
@property(strong) NSTextField * exportLengthTextField;
@property(strong) NSButton * setExportLengthButton;
@property(strong) NSButton * clearExportLengthButton;
@property(strong) NSButton * useLoopLengthButton;
@property(strong) NSSlider * timelineZoomSlider;
@property(strong) NSButton * removeAllBreakpointsButton;
@property(strong) NSTextField * timelineZoomLabel;
@property(weak) PathFunctions * pathFunctions;

@property(weak) IBOutlet NSWindow * generateHTML5VideoSheet;
@property(weak) IBOutlet NSTextField * videoWidthTextField;
@property(weak) IBOutlet NSTextField * videoHeightTextField;
@property(weak) IBOutlet NSTextField * videoStartTimeTextField;
@property(weak) IBOutlet NSTextField * videoEndTimeTextField;
@property(weak) IBOutlet NSTextField * videoFramesPerSecondTextField;
@property(weak) IBOutlet NSButton * videoOKButton;
@property(weak) IBOutlet NSButton * videoCancelButton;

@property(weak) IBOutlet NSWindow * generatingHTML5VideoSheet;
@property(weak) IBOutlet NSTextField * generatingVideoPathTextField;
@property(weak) IBOutlet NSTextField * generatingVideoWidthTextField;
@property(weak) IBOutlet NSTextField * generatingVideoHeightTextField;
@property(weak) IBOutlet NSTextField * generatingVideoStartTimeTextField;
@property(weak) IBOutlet NSTextField * generatingVideoEndTimeTextField;
@property(weak) IBOutlet NSTextField * generatingVideoCurrentTimeTextField;
@property(weak) IBOutlet NSTextField * generatingVideoFramesPerSecondTextField;
@property(weak) IBOutlet NSButton * generatingVideoCancelButton;
@property(weak) IBOutlet NSTextField * videoSheetTitleTextField;
@property(weak) IBOutlet NSTextField * videoWidthHintTextField;
@property(weak) IBOutlet NSTextField * videoHeightHintTextField;
@property(weak) IBOutlet NSTextField * generatingVideoTitleTextField;





@property(strong) NSMutableDictionary * imageDictionary; // see ImageElementEditor plugin for description

@property(weak) SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;

@property(weak) AnimationTimelineView * animationTimelineView;
@property(weak) XMLOutlineController * xmlOutlineController;
@property(weak) SVGElementsTableController * svgElementsTableController;
@property(weak) EditorUIFrameController * editorUIFrameController;
@property(weak) XMLAttributesTableController * xmlAttributesTableController;
@property(weak) SVGWebKitController * svgWebKitController;
@property(weak) EmbeddedFontEncoder * embeddedFontEncoder;
@property(weak) IBOutlet NSTextField * liveCoordinatesTextField;
//@property(weak) IBOutlet NSTextField * liveInfoTextField;
@property(weak) NSButton * enableAnimationCheckbox;       // shows animationEnabled
@property(nonatomic, assign) BOOL animationEnabled;                // kept in editorState
@property(weak) NSButton * pausePlayAnimationButton;

@property(weak) IBOutlet NSButton * showElementHelpButton;

@property(weak) MacSVGToolSettings * toolSettings;

@property(weak) SVGHelpManager * svgHelpManager;


@property(weak) IBOutlet NSButton * strokeCheckboxButton;
@property(weak) IBOutlet NSButton * fillCheckboxButton;

@property(weak) IBOutlet NSColorWell * strokeColorWell;
@property(weak) IBOutlet NSColorWell * fillColorWell;
    
@property(weak) IBOutlet NSTextField * strokeWidthTextField;
@property(weak) IBOutlet NSPopUpButton * strokeWidthUnitPopUpButton;
@property(weak) IBOutlet NSStepper * strokeWidthStepper;

@property(assign) BOOL rectStrokeEnabled;
@property(assign) BOOL rectFillEnabled;
@property(assign) float rectStrokeWidth;
@property(assign) NSString * rectUnit;
@property(strong) NSColor * rectStrokeColor;
@property(strong) NSColor * rectFillColor;

@property(assign) BOOL circleStrokeEnabled;
@property(assign) BOOL circleFillEnabled;
@property(assign) float circleStrokeWidth;
@property(assign) NSString * circleUnit;
@property(strong) NSColor * circleStrokeColor;
@property(strong) NSColor * circleFillColor;

@property(assign) BOOL ellipseStrokeEnabled;
@property(assign) BOOL ellipseFillEnabled;
@property(assign) float ellipseStrokeWidth;
@property(assign) NSString * ellipseUnit;
@property(strong) NSColor * ellipseStrokeColor;
@property(strong) NSColor * ellipseFillColor;

@property(assign) BOOL polylineStrokeEnabled;
@property(assign) BOOL polylineFillEnabled;
@property(assign) float polylineStrokeWidth;
@property(assign) NSString * polylineUnit;
@property(strong) NSColor * polylineStrokeColor;
@property(strong) NSColor * polylineFillColor;

@property(assign) BOOL polygonStrokeEnabled;
@property(assign) BOOL polygonFillEnabled;
@property(assign) float polygonStrokeWidth;
@property(assign) NSString * polygonUnit;
@property(strong) NSColor * polygonStrokeColor;
@property(strong) NSColor * polygonFillColor;

@property(assign) BOOL lineStrokeEnabled;
@property(assign) BOOL lineFillEnabled;
@property(assign) float lineStrokeWidth;
@property(assign) NSString * lineUnit;
@property(strong) NSColor * lineStrokeColor;
@property(strong) NSColor * lineFillColor;

@property(assign) BOOL textStrokeEnabled;
@property(assign) BOOL textFillEnabled;
@property(assign) float textStrokeWidth;
@property(assign) NSString * textUnit;
@property(strong) NSColor * textStrokeColor;
@property(strong) NSColor * textFillColor;

@property(assign) BOOL imageStrokeEnabled;
@property(assign) BOOL imageFillEnabled;
@property(assign) float imageStrokeWidth;
@property(assign) NSString * imageUnit;
@property(strong) NSColor * imageStrokeColor;
@property(strong) NSColor * imageFillColor;

@property(assign) BOOL pathStrokeEnabled;
@property(assign) BOOL pathFillEnabled;
@property(assign) float pathStrokeWidth;
@property(assign) NSString * pathUnit;
@property(strong) NSColor * pathStrokeColor;
@property(strong) NSColor * pathFillColor;

@property (weak) IBOutlet NSButton * toolSettingsButton;

@property(strong) NSMutableArray * menuPlugInsArray;

@property(strong) id svgLoadFinishedObserver;
- (void)performWhenPageIsLoaded:(void (^)(void))block;

- (void) reloadData;
- (void) setAttributesForXMLNode:(NSXMLNode *)newSelectedNode;
- (void) expandElementInOutline:(NSXMLElement *)aElement;
@property (readonly, copy) NSMutableArray *selectedElementsArray;

@property (readonly, copy) NSArray *selectedItemsInOutlineView;

- (void)showWebBrowserPreviewURL;

- (void) updateXMLOutlineViewSelections;

//- (void) setAnimationCurrentTime:(NSString *)currentTime;

- (void) addDOMElementForXMLElement:(NSXMLElement *)aElement;

- (void)zoomByFactor:(CGFloat)scaleFactor aroundViewportPoint:(NSPoint)viewportPoint;
- (void)setWebViewCursorNamed:(NSString *)cursorName;
- (IBAction)transformToolButtonAction:(id)sender;
- (void)updateTransformToolButtonForMode:(NSInteger)transformMode;

- (IBAction)launchWebBrowserPreview:(id)sender;
- (IBAction)showPopoverAction:(id)sender;

- (IBAction)strokeCheckboxButtonAction:(id)sender;
- (IBAction)fillCheckboxButtonAction:(id)sender;
- (IBAction)strokeColorWellAction:(id)sender;
- (IBAction)fillColorWellAction:(id)sender;
- (IBAction)strokeWidthStepperAction:(id)sender;
- (IBAction)strokeWidthTextFieldAction:(id)sender;
- (IBAction)strokeWidthUnitPopUpButtonAction:(id)sender;

- (IBAction)svgSearchFieldAction:(id)sender;

- (IBAction)exportImages:(id)sender;
- (IBAction)generateCoreGraphicsCode:(id)sender;
- (IBAction)generateHTML5Video:(id)sender;
- (IBAction)generateAnimatedGIF:(id)sender;
- (IBAction)showElementIDTools:(id)sender;
- (IBAction)setExportLength:(id)sender;
- (IBAction)setExportLengthToEstimatedLoop:(id)sender;
- (IBAction)clearExportLength:(id)sender;
- (void)applyDefaultExportLengthToField:(NSTextField *)field;
- (IBAction)cancelGeneratingVideoButtonAction:(id)sender;

@property (readonly, copy) NSString *strokeColorString;
@property (readonly, copy) NSString *fillColorString;
@property (readonly, copy) NSString *strokeWidthString;

- (void)selectXMLElement:(NSXMLElement *)selectedElement;

- (void) endPathDrawing;
- (void) endPolylineDrawing;

- (void) setDOMVisibility:(NSString *)visibility forMacsvgid:(NSString *)macsvgid;

- (void)beginArrowToolMode;
- (void)beginCrosshairToolMode;

- (void)beginPluginEditorToolMode;  // called from MacSVGDocument when a plugin needs mouse control
//- (void) handlePluginEvent:(DOMEvent *)event;

- (void)enableEditMenuItems;

- (void) assignElementIDIfUnassigned:(NSXMLNode *)aNode;
@property (readonly, copy) NSString *newMacsvgid;

- (void) revealElementInXMLOutline:(NSXMLElement *)aElement;

- (IBAction)revealSelectedItemsInOutline:(id)sender;
- (NSArray *)canvasContextMenuItems;
- (NSArray<NSMenuItem *> *)referenceMenuItemsForAttributes:(NSArray<NSXMLNode *> *)attributeNodes;

- (IBAction)showElementDocumentation:(id)sender;

- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toXMLElement:(NSXMLElement *)targetElement;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toDOMElement:(DOMElement *)targetElement;

#pragma clang diagnostic pop

- (void)setWebViewCursor;

- (void)exportingImagesDone;
- (void)showImagesExportError:(NSError *)error;

- (NSMutableArray *) contextMenuItemsForPlugin;

- (IBAction)shareWebPreviewURL:(id)sender;

- (IBAction)enableAnimationCheckboxAction:(id)sender;
- (void)setUpFrameSteppingControls;
@property(readonly) BOOL loopsAtExportLength;   // playback returns to zero at the export length
- (IBAction)showFilterGenerator:(id)sender;
- (IBAction)showAnimationHelper:(id)sender;
+ (NSImage *)playPauseButtonImageShowingPause:(BOOL)showsPause;
+ (double)secondsFromTimeString:(NSString *)string;   // -1 when it does not start with a time
// a small icon button in the style of the timeline's transport controls, for the helper windows
+ (NSButton *)transportButtonWithSymbol:(NSString *)symbol toolTip:(NSString *)toolTip target:(id)target action:(SEL)action;

- (void)showChangesByEditCommands:(MacSVGEditCommandList *)commands;    // after they have changed the XML
- (void)showReplacedDocument;               // after a copy of someone else has replaced the XML
@property(readonly) BOOL isBusyWithDrag;    // or with drawing a shape

@end
