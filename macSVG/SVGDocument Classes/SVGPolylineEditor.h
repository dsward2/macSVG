//
//  SVGPolylineEditor.h
//  macSVG
//
//  Created by Douglas Ward on 9/6/16.
//
//

// Used for both polyline and polygon elements

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>
#import "MacSVGPanelProtocols.h"
#import "MacSVGDocumentObjects.h"

@class SVGWebKitController;
@class MacSVGDocumentWindowController;
@class DOMMouseEventsController;
@class SVGXMLDOMSelectionManager;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


#define kPolylineEditingModeNotActive 0
#define kPolylineEditingModeNextActive 1

@interface SVGPolylineEditor : NSObject <MacSVGDocumentObject>
{
    int editingMode;
    
    __weak SVGWebKitController * svgWebKitController;
    __weak MacSVGDocumentWindowController * macSVGDocumentWindowController;  
    __weak SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;
    __weak DOMMouseEventsController * domMouseEventsController;
    __weak id<MacSVGToolSettingsReading> toolSettings;
}

@property(strong) NSMutableArray * polylinePointsArray;     // array of dictionaries of x,y points
@property(strong) NSXMLElement * selectedPolylineElement;
@property(assign) NSInteger polylinePointIndex;
@property(assign) DOMElement * activeHandleDOMElement;
@property(assign) BOOL highlightSelectedPoint;

- (void)startPolylineWithParentDOMElement:(DOMElement *)parentDOMElement;
- (void)editPolyline;

- (void)updateActivePolylineInDOM;

- (void) handleMouseHoverEventForPolyline:(DOMEvent *)event;

- (void)updatePolylineInDOMForElement:(DOMElement *)polylineElement polylinePointsArray:(NSArray *)aPolylinePointsArray;

- (void)buildPolylinePointsArray:(NSXMLElement *)polylineElement;
- (BOOL)updateOtherPointsFromXMLElement:(NSXMLElement *)polylineElement;

- (NSMutableArray *)buildPolylinePointsArrayWithPointsString:(NSString *)pointsString;
- (NSString *)buildStringWithPolylinePointsArray:(NSArray *)aPolylinePointsArray;

//- (void) makePolylineHandles;
- (void) makePolylineHandlesForXMLElement:(NSXMLElement *)polylineXMLElement;

- (void)removePolylineHandles;

- (void)resetPolylinePointsArray;

- (NSInteger)setActiveDOMHandle:(DOMElement *)handleDOMElement;

- (NSInteger)didBeginPolylineEditingWithTargetXMLElement:(NSXMLElement *)targetXmlElement
        handleDOMElement:(DOMElement *)handleDOMElement;

-(void) deleteLastLineInPolyline;
- (void)deletePointOfDoubleClick;

@end

#pragma clang diagnostic pop
