//
//  SVGWebKitController.h
//  macSVG
//
//  Created by Douglas Ward on 9/18/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>
#import "MacSVGCanvas.h"
#import "MacSVGDocumentObjects.h"

@class MacSVGDocumentWindowController;
@class SVGWebView;
@class MacSVGCanvasPaneController;
@class ScriptNetworkPolicy;
@class MacSVGPictureLoader;
@class DOMMouseEventsController;
@class DOMNode;
@class DOMElement;
@class DOMDocument;
@class SVGXMLDOMSelectionManager;
@class DOMSelectionControlsManager;
@class MacSVGEditCommandList;

#define svgNamespace @"http://www.w3.org/2000/svg"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface SVGWebKitController : NSObject <MacSVGCanvas, MacSVGDocumentObject>
{
}

@property (weak) MacSVGDocumentWindowController * macSVGDocumentWindowController;
@property (weak) DOMSelectionControlsManager * domSelectionControlsManager;
@property (weak) SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;
@property (weak) NSTextField * currentTimeTextField;
@property (weak) DOMDocument * previousDomDocument;  // used to detect domDocument changed

@property (strong) NSTimer * periodicTimer;

@property (weak) SVGWebView * svgWebView;
@property (weak) DOMMouseEventsController * domMouseEventsController;
@property (assign) BOOL mainFrameIsLoading;
@property (assign) time_t lastLoadFinishedTime;

@property (assign) BOOL webKitInspectorIsOpen;
@property (assign) BOOL debugNamesForScripts;   // YES: the web view's copy runs each inline script by name so the WebKit Inspector can show it
@property (assign) BOOL webKitInspectorIsAttached;
@property (assign) BOOL javaScriptIsDisabled;
@property (strong) ScriptNetworkPolicy * networkPolicy;   // for the page that was loaded last
@property (strong) MacSVGPictureLoader * pictureLoader;
@property (assign) double lastBreakpointCheckTime;   // the animation time at the previous timer tick
@property (assign) BOOL pageClockPaused;   // YES: the drawing's scripts are held by the pause button, and a reload starts paused

@property (assign) NSPoint mainFrameScrollToPoint;
@property (assign) BOOL scrollToPointAfterMainFrameLoad;

@property (assign) DOMTimeStamp lastMouseUpDOMTimeStamp;
@property (strong) DOMNode * contextMenuTargetNode;  // element that was right-clicked

- (void)connectToPane:(MacSVGCanvasPaneController *)pane;     // called once, before the other methods here

- (NSPoint) scaleForDOMElementHandles:(DOMElement *)domElement;
- (float) maxScaleForDOMElementHandles:(DOMElement *)domElement;

- (IBAction)showWebKitInspectorAction:(id)sender;
- (IBAction)detachWebKitInspectorAction:(id)sender;
- (IBAction)disableJavaScriptAction:(id)sender;
- (IBAction)enableJavaScriptProfilingAction:(id)sender;
- (IBAction)enableTimelineProfilingAction:(id)sender;
- (IBAction)startDebuggingJavaScriptAction:(id)sender;
- (IBAction)startProfilingJavaScriptAction:(id)sender;

- (void)enableJavaScript;
- (void)disableJavaScript;

- (void)configureWebKitMenu;

- (void)reloadView;
- (void)willCloseSVGWebView;

- (void)updateAnimationPausedState;    // call after pausing or resuming the animation in the web page

- (DOMElement *)domElementForMacsvgid:(NSString *)macsvgid;
- (void) addDOMElementForXMLElement:(NSXMLElement *)aElement;

- (void)stopPeriodicTimer;


// Gives attributes in the page the values they have in the XML, or removes them if they are not there.
// Both dictionaries have the macsvgid of the elements as keys.
// Returns NO if that is not enough to show the change. Then the page has to be reloaded.
- (BOOL)showAttributes:(NSDictionary<NSString *, NSSet<NSString *> *> *)attributeNames
        ofXMLElements:(NSDictionary<NSString *, NSXMLElement *> *)elements;

// Adds, removes and moves shapes in the page as in the XML. Returns NO if that is not enough to show the change.
// Then the page has to be reloaded.
- (BOOL)showElementsOfEditCommands:(MacSVGEditCommandList *)commands;

@property (readonly) BOOL isLoadingPage;

// If the crosshair tool edits the points of this element: reads them again from the XML and moves the handles.
// Otherwise dragging a handle would bring back the old points.
- (void)updatePointHandlesOfXMLElement:(NSXMLElement *)element;

- (void) setDOMVisibility:(NSString *)visibility forMacsvgid:(NSString *)macsvgid;

- (void)updateSelections;
- (void)refreshSelectionRectsAndHandles;
- (void) updateLiveCoordinates;

- (void)reloadRulerViews;

@property (copy) NSMutableArray *pathSegmentsArray;
- (NSMutableArray *)buildPathSegmentsArrayWithPathString:(NSString *)pathString;
- (void)updatePathSegmentsAbsoluteValues:(NSMutableArray *)pathSegmentsArray;
- (void)updateActivePathInDOM:(BOOL)updatePathLength;
- (void)updateSelectedPathInDOM:(BOOL)updatePathLength;
//- (void)updatePathInDOMForElement:(DOMElement *)pathElement pathSegmentsArray:(NSArray *)aPathSegmentsArray;
- (void)updatePathInDOMForElement:(DOMElement *)pathElement pathSegmentsArray:(NSArray *)aPathSegmentsArray  updatePathLength:(BOOL)updatePathLength;

- (NSPoint)endPointForSegmentIndex:(NSInteger)segmentIndex
        pathSegmentsArray:(NSArray *)aPathSegmentsArray;

@property (readonly, strong) id svgPathEditorSelectedPathElement;   // returns NSXMLElement
- (void)buildPathSegmentsArray:(NSXMLElement *)pathElement;
- (void)svgPathEditorSetSelectedPathElement:(NSXMLElement *)aSelectedPathElement;

- (void)walkDOMNodeTree:(DOMNode *)parent level:(unsigned int)level;

- (void)setScrollToPoint:(NSPoint)scrollToPoint;

@end

#pragma clang diagnostic pop
