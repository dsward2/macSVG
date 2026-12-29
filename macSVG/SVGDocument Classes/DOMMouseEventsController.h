//
//  DOMMouseEventsController.h
//  macSVG
//
//  Created by Douglas Ward on 1/25/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGDocumentObjects.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@class DOMSelectionControlsManager;

// mouseMode values
enum {
    MOUSE_UNSPECIFIED = 0,
    MOUSE_DISENGAGED = 1,
    MOUSE_DRAGGING = 2,
    MOUSE_HOVERING = 3
};

@class MacSVGDocumentWindowController;
@class SVGWebKitController;
@class SVGXMLDOMSelectionManager;
@class SVGWebView;
@class MacSVGCanvasPaneController;
@class SVGPathEditor;
@class SVGPolylineEditor;
@class SVGLineEditor;
@class DOMNode;
@class DOMElement;
@class DOMEvent;
@class DOMMouseEvent;

@interface DOMMouseEventsController : NSObject <MacSVGDocumentObject>
{
    __weak SVGWebView * svgWebView;
    __weak SVGWebKitController * svgWebKitController;
    __weak MacSVGDocumentWindowController * macSVGDocumentWindowController;
    __weak DOMSelectionControlsManager * domSelectionControlsManager;

    //DOMNode * clickTarget;
    int mouseMoveCount;
    
    BOOL selectionHandleClicked;
    NSString * handle_orientation;  // static string, e.g. @"topLeft"

    NSPoint viewToolStartClientPoint;   // magnifier and hand tools
    NSPoint viewToolStartScrollOrigin;
    BOOL viewToolDidDrag;

    NSMutableArray * freehandPoints;        // NSValue points in the new path's user coordinates
    DOMElement * freehandParentDOMElement;  // where the new path will live
    DOMElement * freehandPreviewDOMElement; // temporary rubber-band path shown while drawing
}

@property (weak) SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;

@property (nonatomic, assign) NSInteger mouseMode;

- (void)connectToPane:(MacSVGCanvasPaneController *)pane;     // called once, before the other methods here

- (void)handleViewToolEvent:(DOMEvent *)event;    // magnifier and hand tools
- (void)handleFreehandEvent:(DOMEvent *)event;    // freehand drawing tool

@property (strong) DOMNode * currentMouseTarget;
@property (strong) DOMNode * clickTarget;
@property (strong) DOMElement * targetParentDOMElement;

// previous mouse points

@property (assign) NSPoint previousMouseClientPoint;
@property (assign) NSPoint previousMousePagePoint;
@property (assign) NSPoint previousMouseScreenPoint;

@property (assign) NSPoint previousTransformedMouseClientPoint;
@property (assign) NSPoint previousTransformedMousePagePoint;
@property (assign) NSPoint previousTransformedMouseScreenPoint;

// current mouse points, after scaling with web view zoom factor

@property (assign) NSPoint currentMouseClientPoint;
@property (assign) NSPoint currentMousePagePoint;
@property (assign) NSPoint currentMouseScreenPoint;

@property (assign) NSPoint transformedCurrentMouseClientPoint;
@property (assign) NSPoint transformedCurrentMousePagePoint;
@property (assign) NSPoint transformedCurrentMouseScreenPoint;

// mouse click points

@property (assign) NSPoint clickMouseClientPoint;
@property (assign) NSPoint clickMousePagePoint;
@property (assign) NSPoint clickMouseScreenPoint;

@property (assign) NSPoint transformedClickMouseClientPoint;
@property (assign) NSPoint transformedClickMousePagePoint;
@property (assign) NSPoint transformedClickMouseScreenPoint;


@property (strong) NSDictionary * validElementsForTransformDictionary;

@property (weak) SVGPathEditor * svgPathEditor;
@property (weak) SVGPolylineEditor * svgPolylineEditor;
@property (weak) SVGLineEditor * svgLineEditor;

- (void) setMouseMode:(NSInteger)newMode;

- (void) setCurrentMousePointsWithDOMMouseEvent:(DOMMouseEvent *)mouseEvent transformTargetDOMElement:(DOMElement *)transformTargetDOMElement;
- (void) setPreviousMousePointsWithCurrentMousePoints;

- (void) updatePathMode:(NSString *)newPathMode;

- (void) handleMouseDownEvent:(DOMEvent *)event;
- (void) handleMouseMoveOrHoverEvent:(DOMEvent *)event;
- (void) handleMouseUpEvent:(DOMEvent *)event;
- (void) handleMouseDoubleClickEvent:(DOMEvent *)event;
- (void) handlePluginEvent:(DOMEvent *)event;

- (void) endPathDrawing;
- (void) endPolylineDrawing;
- (void) updateDocumentWhileDrawing;
@property (readonly) BOOL isMovingPoint;    // with the crosshair tool
@property (readonly) BOOL isHoldingPoint;   // the same, also before it moves
- (void)keepHeldPointWhile:(void (NS_NOESCAPE ^)(void))changes;
@property (readonly) BOOL drawsWithEditCommands;    // a drawing tool is changing the document
- (void) endLineDrawing;
- (void) removeFreehandPreview;
- (void) nudgeSelectedElementsByPageDelta:(NSPoint)pageDelta keyIsRepeating:(BOOL)keyIsRepeating;

-(void) handleCrosshairToolSelectionForPathXMLElement:(NSXMLElement *)pathXMLElement
        handleDOMElement:(DOMElement *)handleDOMElement;
-(void) handleCrosshairToolSelectionForPolylineXMLElement:(NSXMLElement *)polylineXMLElement
        handleDOMElement:(DOMElement *)handleDOMElement;
-(void) handleCrosshairToolSelectionForLineXMLElement:(NSXMLElement *)polylineXMLElement
        handleDOMElement:(DOMElement *)handleDOMElement;

-(NSPoint) transformPoint:(NSPoint)aMousePoint targetElement:(DOMElement *)targetElement;

@end


#pragma clang diagnostic pop
