//
//  SVGLineEditor.h
//  macSVG
//
//  Created by Douglas Ward on 9/13/16.
//
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>
#import "MacSVGPanelProtocols.h"
#import "MacSVGDocumentObjects.h"

#define kLineEditingModeNotActive 0
#define kLineEditingModeActive 1

@class SVGWebKitController;
@class DOMMouseEventsController;
@class SVGXMLDOMSelectionManager;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


@interface SVGLineEditor : NSObject <MacSVGDocumentObject>
{
    int editingMode;
    
    __weak SVGWebKitController * svgWebKitController;
    __weak id<MacSVGToolModeChoosing, MacSVGAttributeEditing> macSVGDocumentWindowController;
    __weak SVGXMLDOMSelectionManager * svgXMLDOMSelectionManager;
    __weak DOMMouseEventsController * domMouseEventsController;
    __weak id<MacSVGToolSettingsReading> toolSettings;
}

@property(strong) NSXMLElement * selectedLineElement;
@property(assign) NSInteger linePointIndex;
@property(strong) DOMElement * activeHandleDOMElement;

- (void)startLineWithParentDOMElement:(DOMElement *)parentDOMElement;
- (void)editLine;

- (void)updateActiveLineInDOM;

- (void) handleMouseHoverEventForLine:(DOMEvent *)event;

//- (void) makeLineHandles;
- (void) makeLineHandlesForXMLElement:(NSXMLElement *)lineXMLElement;

- (void)removeLineHandles;

- (void)resetLinePoints;

- (NSInteger)setActiveDOMHandle:(DOMElement *)handleDOMElement;

- (NSInteger)didBeginLineEditingWithTargetXMLElement:(NSXMLElement *)targetXmlElement
        handleDOMElement:(DOMElement *)handleDOMElement;

@end


#pragma clang diagnostic pop
