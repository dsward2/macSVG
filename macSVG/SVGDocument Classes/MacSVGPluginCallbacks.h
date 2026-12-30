//
//  MacSVGPluginCallbacks.h
//  macSVG
//
//  Created by Douglas Ward on 3/8/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@class DOMElement;

@interface MacSVGPluginCallbacks : NSObject
{
}
@property (weak) id macSVGDocument;     // the document owns this object

//- (void)setMacSVGDocumentObject:(id)aMacSVGDocument;

@property (readonly, strong) id svgXmlDocument;                           // returns NSXMLDocument
@property (readonly, strong) id macSVGDocumentWindowController;      // returns MacSVGDocumentWindowController
@property (readonly, strong) id svgWebKitController;                      // returns SVGWebKitController
@property (readonly, strong) id svgWebView;                               // returns SVGWebView
@property (readonly) float zoomFactor;

//@property (readonly, strong) id svgPathEditorSelectedPathElement;           // returns NSXMLElement
- (id)svgPathEditorSelectedPathElement;  // returns NSXMLElement

- (void)svgPathEditorSetSelectedPathElement:(NSXMLElement *)aSelectedPathElement;
@property (readonly, strong) id mouseEventsControllerActiveDOMElement;    // returns DOMElement
@property (copy) NSMutableArray *pathSegmentsArray;          // array of dictionaries for path segments
- (NSMutableArray *)buildPathSegmentsArrayWithPathString:(NSString *)pathString;
- (void)buildPathSegmentsArray:(NSXMLElement *)pathElement;
- (void)updatePathSegmentsAbsoluteValues:(NSMutableArray *)aPathSegmentsArray;
- (NSPoint)endPointForSegmentIndex:(NSInteger)segmentIndex
        pathSegmentsArray:(NSArray *)aPathSegmentsArray;
- (void)beginPluginEditorToolMode;
- (void)reloadAllViews;
- (void)updateSelections;                       // redraw selection rectangles and handles
- (void)updateActivePathInDOM:(BOOL)updatePathLength;
- (void)updateSelectedPathInDOM:(BOOL)updatePathLength;
- (void)updatePathInDOMForElement:(DOMElement *)pathElement pathSegmentsArray:(NSArray *)aPathSegmentsArray;
- (void)assignElementIDIfUnassigned:(NSXMLNode *)aNode;
- (NSString *)uniqueIDForElementTagName:(NSString *)elementTagName pendingIDs:(NSArray *)pendingIDs;
@property (readonly, copy) NSString *newMacsvgid;

// Sets an attribute, or removes it if value is nil, as an Undo step, and updates the window. For a drag, pass the
// same object in "gesture" with each change, and a new one for the next drag.
- (BOOL)setAttribute:(NSString *)attributeName value:(NSString *)value ofElement:(NSXMLElement *)element
        actionName:(NSString *)actionName gesture:(id)gesture;

// The same for several attributes in one Undo step. Attributes without a value in the dictionary are removed.
- (BOOL)setAttributes:(NSArray<NSString *> *)attributeNames values:(NSDictionary<NSString *, NSString *> *)values
        ofElement:(NSXMLElement *)element actionName:(NSString *)actionName gesture:(id)gesture;

// Makes elements of the document the same as changed copies of them, in one Undo step. The macsvgid of a copy
// tells which element it is for. Does nothing if the copies are the same.
- (BOOL)changeElementsToCopies:(NSArray<NSXMLElement *> *)changedCopies actionName:(NSString *)actionName;
- (BOOL)changeElementsToCopies:(NSArray<NSXMLElement *> *)changedCopies actionName:(NSString *)actionName
        gesture:(id)gesture;

// Adds a copy of a new element to the document in one Undo step. It needs a macsvgid, and so does everything in it.
- (BOOL)addElement:(NSXMLElement *)newElement parent:(NSXMLElement *)parentElement index:(NSUInteger)index
        actionName:(NSString *)actionName;
- (BOOL)addElement:(NSXMLElement *)newElement parent:(NSXMLElement *)parentElement index:(NSUInteger)index
        actionName:(NSString *)actionName gesture:(id)gesture;

@property (readonly, copy) NSMutableArray *selectedElementsArray;
- (void)setToolMode:(NSInteger)newToolMode;
- (NSInteger)currentToolMode;
- (void)selectXMLElement:(NSXMLElement *)aXMLElement;
- (void)setActiveXMLElement:(NSXMLElement *)aXMLElement;
- (void)updateDOMSelectionRectsAndHandles;

@property (copy) NSString *selectedPathMode;

// elliptical arc parameters
@property  BOOL useRelativePathCoordinates;
    
@property  BOOL closePathAutomatically;

@property  BOOL curveSegmentContinuity;

@property (copy) NSString *largeArcFlagString;

@property (copy) NSString *sweepFlagString;

@property (copy) NSString *xAxisRotationString;

@property (copy) NSString *pathRadiusXString;

@property (copy) NSString *pathRadiusYString;

@property (copy) NSMutableDictionary *imageDictionary;

- (void)restartLastPathSegment;

- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toXMLElement:(NSXMLElement *)targetElement;
- (NSString *)addCSSStyleName:(NSString *)styleName styleValue:(NSString *)styleValue toDOMElement:(DOMElement *)targetElement;

- (NSMutableArray *)convertToAbsoluteCoordinates:(NSXMLElement *)pathElement;
- (NSMutableArray *)convertCurvesToAbsoluteCubicBezier:(NSXMLElement *)pathElement;
- (NSMutableArray *)convertCurvesToAbsoluteCubicBezierWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)convertPathToAbsoluteCubicBezier:(NSXMLElement *)pathElement;
- (NSMutableArray *)convertPathToAbsoluteCubicBezierWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)reversePathWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)convertToRelativeCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSArray *)splitPathSegmentsArray:(NSMutableArray *)pathSegmentsArray atIndex:(NSInteger)splitIndex;
- (NSMutableArray *)subdividePathSegmentsArray:(NSArray *)pathSegmentsArray atIndex:(NSInteger)index;
- (NSArray *)pointsForPathSegmentsArray:(NSArray *)pathSegmentsArray;
- (NSMutableArray *)transformPathSegmentsArray:(NSArray *)pathSegmentsArray
        transform:(CGAffineTransform)transform selectedKeys:(NSSet *)selectedKeys;
- (NSMutableArray *)joinPathSegmentsArray:(NSMutableArray *)pathSegmentsArray secondPathSegmentsArray:(NSMutableArray *)secondPathSegmentsArray;
- (NSString *)pathStringWithPathSegmentsArray:(NSArray *)pathSegmentsArray;
- (NSMutableArray *)mirrorPathHorizontallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)mirrorPathVerticallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)flipPathHorizontallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)flipPathVerticallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)translatePathCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray x:(float)translateX y:(float)translateY;
- (NSMutableArray *)scalePathCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray scaleX:(float)scaleX scaleY:(float)scaleY;
- (NSMutableArray *)rotatePathCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray x:(float)rotateX y:(float)rotateY degrees:(float)degrees;
- (NSMutableArray *)closePathWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
- (NSMutableArray *)rotateSegmentsWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray offset:(NSInteger)offset;
- (NSDictionary *) convertArcToEndPointWithRotation:(float)rotation angleStart:(float)angleStart angleExtent:(float)angleExtent
        cx:(float)cx cy:(float)cy rx:(float)rx ry:(float)ry;
- (NSDictionary *) convertArcToCenterPointWithStart:(CGPoint)start end:(CGPoint)end rx:(float)rx ry:(float)ry
        rotation:(float)rotation isLarge:(BOOL)isLarge isCounterClockwise:(BOOL)isCounterClockwise;
- (NSPoint)scaleForDOMElementHandles:(DOMElement *)aDOMElement;
- (float)maxScaleForDOMElementHandles:(DOMElement *)aDOMElement;
- (void)addPluginSelectionHandleWithDOMElement:(DOMElement *)aDomElement
        handlesGroup:(DOMElement *)newSelectionHandlesGroup
        x:(float)x y:(float)y handleName:(NSString *)handleName
        pluginName:(NSString *)pluginName;

- (NSXMLElement *)xmlElementForMacsvgid:(NSString *)macsvgid;
- (DOMElement *)domElementForMacsvgid:(NSString *)macsvgid;

- (NSPoint) currentMouseClientPoint;
- (NSPoint) currentMousePagePoint;
- (NSPoint) currentMouseScreenPoint;

@end

#pragma clang diagnostic pop
