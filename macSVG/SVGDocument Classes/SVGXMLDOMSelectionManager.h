//
//  SVGXMLDOMSelectionManager.h
//  macSVG
//
//  Created by Douglas Ward on 3/25/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGDocumentObjects.h"

@class DOMElement;
@class MacSVGDocumentWindowController;
@class SVGWebView;
@class MacSVGCanvasPaneController;
@class SVGWebKitController;
@class SelectedElementsManager;
@class DOMSelectionControlsManager;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


// Selection management notes -
// XMLOutlineView is the primary selection manager, containing the "source of truth" master copy of SVG XML data.
// SelectedElementsManager manages selectedElementsArray for multiple XML/DOM elements
// SVGXMLDOMSelectionManager manages activeElement for creation and live editing, usually during mouse-down
// DOMSelectionControlsManager manages keyElement with handles, and selection rects
// MacSVGPlugin manages pluginTargetXMLElement and pluginTargetDOMElement
// XMLAttributesTableController manages xmlElementForAttributesTable

@interface SVGXMLDOMSelectionManager : NSObject <MacSVGDocumentObject>
{
    __weak MacSVGDocumentWindowController * macSVGDocumentWindowController;
    __weak SVGWebView * svgWebView;
    __weak SVGWebKitController * svgWebKitController;
}

@property (strong) SelectedElementsManager * selectedElementsManager;
@property (weak) DOMSelectionControlsManager * domSelectionControlsManager;
@property (strong) NSXMLElement * activeXMLElement;
@property (strong) NSMutableArray * pathSegmentsArray;      // array of path segment dictionaries

@property (readonly, copy) DOMElement *activeDOMElement;    // result corresponds to activeXMLElement
- (void)connectToPane:(MacSVGCanvasPaneController *)pane;     // called once, before the other methods here

- (DOMElement *)createTemporaryDOMElementForXMLElement:(NSXMLElement *)aXmlElement;
- (void) selectXMLElement:(NSXMLElement *)aElement;
-(void) selectXMLElementAndChildNodes:(NSXMLElement *)aXMLElement;
- (void) setSelectedXMLElements:(NSArray *)selectedXMLElements;
- (void) syncSelectedDOMElementsToXMLDocument;
- (void) recursiveBuildDOMElementsDictionary:(NSMutableDictionary *)domElementsDictionary
        parent:(DOMElement *)parent depth:(unsigned int)depth;
- (void) resyncDOMElementsInSelectedElementsArray;

@end

#pragma clang diagnostic pop
