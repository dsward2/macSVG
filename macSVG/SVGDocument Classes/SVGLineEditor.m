//
//  SVGLineEditor.m
//  macSVG
//
//  Created by Douglas Ward on 9/13/16.
//
//

#import "SVGLineEditor.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "SVGWebView.h"
#import "DOMMouseEventsController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "EditorUIFrameController.h"
#import "MacSVGPlugin/MacSVGPlugin.h"
#import "MacSVGDocument.h"
#import "DOMSelectionControlsManager.h"
#import "SVGXMLDOMSelectionManager.h"

@implementation SVGLineEditor

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.selectedLineElement = NULL;
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) 
    {
        // Initialization code here.
        self.selectedLineElement = NULL;
        
        self.linePointIndex = -1;
        
        editingMode = kLineEditingModeNotActive;
    }
    
    return self;
}

//==================================================================================
//	connectToObjects:
//==================================================================================

- (void)connectToObjects:(MacSVGDocumentObjects *)objects
{
    macSVGDocumentWindowController = objects.windowController;
    svgWebKitController = objects.svgWebKitController;
    svgXMLDOMSelectionManager = objects.svgXMLDOMSelectionManager;
    domMouseEventsController = objects.domMouseEventsController;
    toolSettings = objects.toolSettings;
}

//==================================================================================
//	allocFloatString:
//==================================================================================

- (NSMutableString *)allocFloatString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    return aString;
}

//==================================================================================
//	allocPxString:
//==================================================================================

- (NSMutableString *)allocPxString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    
    [aString appendString:@"px"];
    
    return aString;
}

//==================================================================================
//	makeHandleCircleDOMElementWithX1:y1:x2:y2:
//==================================================================================

- (DOMElement *)makeHandleCircleDOMElementWithCx:(NSString *)cxString cy:(NSString *)cyString
        strokeWidth:(NSString *)strokeWidthString radius:(NSString *)radiusString
        masterID:(NSString *)masterID segmentIndex:(NSString *)segmentIndexString
        handlePoint:(NSString *)handlePointString

{
    DOMDocument * domDocument = (svgWebKitController.svgWebView).mainFrame.DOMDocument;

    DOMElement * handleCircleElement = [domDocument createElementNS:svgNamespace
            qualifiedName:@"circle" ];
    
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"class" value:@"_macsvg_line_handle"];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"pointer-events" value:@"all"]; // allow selection
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"cx" value:cxString];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"cy" value:cyString];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"fill"
            value:toolSettings.pathCurvePointFillColor];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"stroke"
            value:toolSettings.pathCurvePointStrokeColor];
    
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"stroke-width"
            value:strokeWidthString];
    
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"r"
            value:radiusString];
    
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"_macsvg_master_Macsvgid" value:masterID];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"_macsvg_line_handle_index" value:segmentIndexString];
    
    return handleCircleElement;
}

//==================================================================================
//	addHandleForLineXMLElement:pointIndex:lineHandlesGroup:
//==================================================================================

-(void) addHandleForLineXMLElement:(NSXMLElement *)lineElement
        pointIndex:(NSUInteger)pointIndex lineHandlesGroup:(DOMElement *)lineHandlesGroup
{
    DOMDocument * domDocument = (svgWebKitController.svgWebView).mainFrame.DOMDocument;
    
    NSXMLNode * x1AttributeNode = [lineElement attributeForName:@"x1"];
    NSXMLNode * y1AttributeNode = [lineElement attributeForName:@"y1"];
    NSXMLNode * x2AttributeNode = [lineElement attributeForName:@"x2"];
    NSXMLNode * y2AttributeNode = [lineElement attributeForName:@"y2"];

    NSString * x1String = x1AttributeNode.stringValue;
    NSString * y1String = y1AttributeNode.stringValue;
    NSString * x2String = x2AttributeNode.stringValue;
    NSString * y2String = y2AttributeNode.stringValue;
    
    float scaleFactor = [svgWebKitController maxScaleForDOMElementHandles:lineHandlesGroup];
    
    NSString * linePointStrokeWidthString = toolSettings.pathEndpointStrokeWidth;
    float linePointStrokeWidthFloat = linePointStrokeWidthString.floatValue;
    linePointStrokeWidthFloat *= scaleFactor;
    linePointStrokeWidthString = [self allocPxString:linePointStrokeWidthFloat];

    NSString * lineLineStrokeWidthString = toolSettings.pathLineStrokeWidth;
    float lineLineStrokeWidthFloat = lineLineStrokeWidthString.floatValue;
    lineLineStrokeWidthFloat *= scaleFactor;
    lineLineStrokeWidthString = [self allocPxString:lineLineStrokeWidthFloat];

    NSString * linePointRadiusString = toolSettings.pathEndpointRadius;
    float linePointRadiusFloat = linePointRadiusString.floatValue;
    linePointRadiusFloat *= scaleFactor;
    linePointRadiusString = [self allocPxString:linePointRadiusFloat];
    
    NSString * cxString = x1String;
    NSString * cyString = y1String;
    
    if (pointIndex == 1)
    {
        cxString = x2String;
        cyString = y2String;
    }

    DOMElement * handleCircleElement = [domDocument createElementNS:svgNamespace
            qualifiedName:@"circle" ];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"class" value:@"_macsvg_line_handle"];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"pointer-events" value:@"all"]; // allow selection
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"cx" value:cxString];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"cy" value:cyString];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"fill"
            value:toolSettings.pathEndpointFillColor];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"stroke"
            value:toolSettings.pathEndpointStrokeColor];
    
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"stroke-width"
            value:linePointStrokeWidthString];
    
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"r"
            value:linePointRadiusString];
    
    NSString * pointIndexString = [NSString stringWithFormat:@"%ld", pointIndex];
    [handleCircleElement setAttributeNS:NULL qualifiedName:@"_macsvg_line_point_index" value:pointIndexString];

    NSXMLNode * MacsvgidNode = [self.selectedLineElement attributeForName:@"macsvgid"];
    NSString * selectedElementMacsvgid = MacsvgidNode.stringValue;

    [handleCircleElement setAttributeNS:NULL qualifiedName:@"_macsvg_master_Macsvgid" value:selectedElementMacsvgid];

    [lineHandlesGroup appendChild:handleCircleElement];
}

//==================================================================================
//	makeLineHandlesForXMLElement:
//==================================================================================

-(void) makeLineHandlesForXMLElement:(NSXMLElement *)lineXMLElement
{
    if ([svgXMLDOMSelectionManager.domSelectionControlsManager isLockedElement:lineXMLElement])
    {
        [self removeLineHandles];
        return;
    }

    DOMDocument * domDocument = (svgWebKitController.svgWebView).mainFrame.DOMDocument;

    DOMSelectionControlsManager * domSelectionControlsManager =
            svgXMLDOMSelectionManager.domSelectionControlsManager;
    
    DOMElement * newLineHandlesGroup = [domDocument createElementNS:svgNamespace
            qualifiedName:@"g"];
    [newLineHandlesGroup setAttributeNS:NULL qualifiedName:@"id" value:@"_macsvg_lineHandlesGroup"];
    [newLineHandlesGroup setAttributeNS:NULL qualifiedName:@"class" value:@"_macsvg_lineHandlesGroup"];

    NSXMLNode * transformAttributeNode = [lineXMLElement attributeForName:@"transform"];
    if (transformAttributeNode != NULL)
    {
        NSString * transformAttribureString = transformAttributeNode.stringValue;
        [newLineHandlesGroup setAttributeNS:NULL qualifiedName:@"transform" value:transformAttribureString];
    }

    //DOMElement * activeDOMElement = [svgXMLDOMSelectionManager activeDOMElement];
    
    //[self addHandleForLineElement:activeDOMElement pointIndex:0 lineHandlesGroup:newLineHandlesGroup];
    //[self addHandleForLineElement:activeDOMElement pointIndex:1 lineHandlesGroup:newLineHandlesGroup];

    [self addHandleForLineXMLElement:lineXMLElement pointIndex:0 lineHandlesGroup:newLineHandlesGroup];
    [self addHandleForLineXMLElement:lineXMLElement pointIndex:1 lineHandlesGroup:newLineHandlesGroup];

    //[domSelectionControlsManager setMacsvgTopGroupChild:newLineHandlesGroup];

    // create parent group elements to match transforms for selected element
    DOMElement * topGroupChild = newLineHandlesGroup;
    NSXMLElement * pathParentElement = (NSXMLElement *)lineXMLElement.parent;
    NSInteger groupIndex = 0;
    while (pathParentElement != NULL)
    {
        if (pathParentElement.kind == NSXMLElementKind)
        {
            NSXMLNode * transformAttributeNode = [pathParentElement attributeForName:@"transform"];
            if (transformAttributeNode != NULL)
            {
                NSString * transformValueString = transformAttributeNode.stringValue;
                if (transformValueString.length > 0)
                {
                    DOMElement * transformGroupElement = [domDocument createElementNS:svgNamespace qualifiedName:@"g"];
                    NSString * groupIDString = [NSString stringWithFormat:@"_macsvg_line_transform_group-%ld", groupIndex + 1];
                    [transformGroupElement setAttributeNS:NULL qualifiedName:@"id" value:groupIDString];
                    [transformGroupElement setAttributeNS:NULL qualifiedName:@"class" value:@"_macsvg_line_transform_group"];
                    
                    [transformGroupElement setAttributeNS:NULL qualifiedName:@"transform" value:transformValueString];
                    
                    [transformGroupElement appendChild:topGroupChild];
                    topGroupChild = transformGroupElement;
                    
                    groupIndex++;
                }
            }
        }
        pathParentElement = (NSXMLElement *)pathParentElement.parent;
    }
    [domSelectionControlsManager setMacsvgTopGroupChild:topGroupChild];

    [domSelectionControlsManager highlightLinePoint];
}

//==================================================================================
//	updateActiveLineInDOM
//==================================================================================

- (void)updateActiveLineInDOM
{
    NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;

    if ((currentToolMode == toolModeLine) || (currentToolMode == toolModeCrosshairCursor))
    {
        // selecting a line with the crosshair tool only makes its handles
        if ((currentToolMode != toolModeCrosshairCursor) || domMouseEventsController.isMovingPoint)
        {
            [domMouseEventsController updateDocumentWhileDrawing];
        }
        
        //[self makeLineHandles];
        NSXMLElement * activeXMLElement = (NSXMLElement *)[svgXMLDOMSelectionManager activeXMLElement];
        if (activeXMLElement != NULL)
        {
            NSString * activeXMLElementName = activeXMLElement.name;
            if ([activeXMLElementName isEqualToString:@"line"] == YES)
            {
                [self makeLineHandlesForXMLElement:activeXMLElement];
            }
        }
    }
}

//==================================================================================
//	handleMouseHoverEventForLine:
//==================================================================================

-(void) handleMouseHoverEventForLine:(DOMEvent *)event
{
    DOMElement * lineElement = [svgXMLDOMSelectionManager.selectedElementsManager firstDomElement];
    
    if (lineElement != NULL)
    {
        NSString * newXString = [self allocFloatString:domMouseEventsController.transformedClickMousePagePoint.x];
        NSString * newYString = [self allocFloatString:domMouseEventsController.transformedClickMousePagePoint.y];
        
        if (self.linePointIndex == 0)
        {
            [lineElement setAttribute:@"x1" value:newXString];
            [lineElement setAttribute:@"y1" value:newYString];
        }
        else
        {
            [lineElement setAttribute:@"x2" value:newXString];
            [lineElement setAttribute:@"y2" value:newYString];
        }
    }

    [self updateActiveLineInDOM];
}

//==================================================================================
//	removeLineHandles
//==================================================================================

- (void)removeLineHandles
{
    // remove existing line handles from DOM
    
    [svgXMLDOMSelectionManager.domSelectionControlsManager
            removeMacsvgTopGroupChildByID:@"_macsvg_lineHandlesGroup"];

    [svgXMLDOMSelectionManager.domSelectionControlsManager
            removeMacsvgTopGroupChildByClass:@"_macsvg_line_transform_group"];
}

//==================================================================================
//	resetLinePoints
//==================================================================================

- (void)resetLinePoints
{
    self.selectedLineElement = NULL;
    self.linePointIndex = -1;
    editingMode = kLineEditingModeNotActive;

    [self removeLineHandles];
}

//==================================================================================
//	startLineWithParentDOMElement
//==================================================================================

- (void)startLineWithParentDOMElement:(DOMElement *)parentDOMElement
{
    [self resetLinePoints];

    [self updateActiveLineInDOM];
}

//==================================================================================
//	didBeginLineEditing
//==================================================================================

//- (int)didBeginLineEditing:(DOMEvent *)event;

- (NSInteger)didBeginLineEditingWithTargetXMLElement:(NSXMLElement *)targetXmlElement
        handleDOMElement:(DOMElement *)handleDOMElement
{
    NSInteger result = kLineEditingModeNotActive;
    
    editingMode = kLineEditingModeNotActive;
    
    if (self.selectedLineElement != NULL)
    {
        result = [self setActiveDOMHandle:handleDOMElement];
        
        if (handleDOMElement == NULL)
        {
            //result = kLineEditingModeActive;
        }
    }
    
    return result;
}

//==================================================================================
//	editLine
//==================================================================================

- (void)editLine
{
    //NSLog(@"editLine");       // mousedown move event, i.e., dragging an endpoint or control point

    [self editLinePoint];

    svgXMLDOMSelectionManager.activeXMLElement = self.selectedLineElement;
    
    [self updateActiveLineInDOM];
}

//==================================================================================
//	editLinePoint
//==================================================================================

-(void) editLinePoint
{
    NSString * xString = [self allocPxString:domMouseEventsController.transformedCurrentMousePagePoint.x];
    NSString * yString = [self allocPxString:domMouseEventsController.transformedCurrentMousePagePoint.y];
    
    NSString * macsvgid = [self.selectedLineElement attributeForName:@"macsvgid"].stringValue;
    DOMElement * lineElement = [svgWebKitController domElementForMacsvgid:macsvgid];
    
    if (self.linePointIndex == 0)
    {
        [lineElement setAttribute:@"x1" value:xString];
        [lineElement setAttribute:@"y1" value:yString];
    }
    else
    {
        [lineElement setAttribute:@"x2" value:xString];
        [lineElement setAttribute:@"y2" value:yString];
    }
}

//==================================================================================
//	setActiveDOMHandle:
//==================================================================================

- (NSInteger)setActiveDOMHandle:(DOMElement *)handleDOMElement
{
    NSInteger newEditingMode = kLineEditingModeNotActive;

    self.linePointIndex = -1;
    
    self.activeHandleDOMElement = handleDOMElement;
    
    if (self.activeHandleDOMElement != NULL)
    {
        if ([self.activeHandleDOMElement hasAttribute:@"class"] == YES)
        {
            NSString * domElementClass = [self.activeHandleDOMElement getAttribute:@"class"];
            if ([domElementClass isEqualToString:@"_macsvg_line_handle"] == YES)
            {
                if ([self.activeHandleDOMElement hasAttribute:@"_macsvg_line_point_index"] == YES)
                {
                    NSString * handleSegmentString = [self.activeHandleDOMElement getAttribute:@"_macsvg_line_point_index"];
                    NSInteger newLinePointIndex = handleSegmentString.integerValue;
                    
                    editingMode = kLineEditingModeActive;
                    newEditingMode = kLineEditingModeActive;
                    
                    self.linePointIndex = newLinePointIndex;
                }
            }
        }
    }

    return newEditingMode;
}


@end
