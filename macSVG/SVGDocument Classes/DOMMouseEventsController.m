//
//  DOMMouseEventsController.m
//  macSVG
//
//  Created by Douglas Ward on 1/25/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "DOMMouseEventsController.h"
#import <WebKit/WebKit.h>
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "SVGWebView.h"
#import "SVGPathEditor.h"
#import "SVGPolylineEditor.h"
#import "SVGLineEditor.h"
#import "XMLOutlineController.h"
#import "NSOutlineView_Extensions.h"
#import "AnimationTimelineView.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MacSVGAppDelegate.h"
#import "DOMSelectionControlsManager.h"
#import "EditorUIFrameController.h"
#import "ElementEditorPlugInController.h"
#import <MacSVGPlugin/MacSVGPlugin.h>

#import "DOMSelectionCacheRecord.h"
#import "DOMElement+Measurements.h"
#import "macSVG-Swift.h"


#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


@class DOMSVGSVGElement;

@interface DOMMouseEventsController()
@property (assign) BOOL isEndingPathDrawing;
@property (assign) BOOL hasExplainedLock;    // in this drag
@property (strong) id nudgeGesture;     // the same for an arrow key that is held down
@property (strong) id dragGesture;      // a new object for each drag, see changeWithEditCommands:actionName:gesture:error:
@end

@implementation DOMMouseEventsController

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.validElementsForTransformDictionary = NULL;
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
        self.mouseMode = MOUSE_DISENGAGED;
 
        self.clickTarget = NULL;
        self.targetParentDOMElement = NULL;
       
        self.previousMouseClientPoint = NSZeroPoint;
        self.previousMousePagePoint = NSZeroPoint;
        self.previousMouseScreenPoint = NSZeroPoint;
        
        self.previousTransformedMouseClientPoint = NSZeroPoint;
        self.previousTransformedMousePagePoint = NSZeroPoint;
        self.previousTransformedMouseScreenPoint = NSZeroPoint;
        
        self.currentMouseClientPoint = NSZeroPoint;
        self.currentMousePagePoint = NSZeroPoint;
        self.currentMouseScreenPoint = NSZeroPoint;
        
        self.transformedCurrentMouseClientPoint = NSZeroPoint;
        self.transformedCurrentMousePagePoint = NSZeroPoint;
        self.transformedCurrentMouseScreenPoint = NSZeroPoint;
        
        self.clickMouseClientPoint = NSZeroPoint;
        self.clickMousePagePoint = NSZeroPoint;
        self.clickMouseScreenPoint = NSZeroPoint;
        
        self.transformedClickMouseClientPoint = NSZeroPoint;
        self.transformedClickMousePagePoint = NSZeroPoint;
        self.transformedClickMouseScreenPoint = NSZeroPoint;
        
        mouseMoveCount = 0;
        selectionHandleClicked = NO;
        handle_orientation = NULL;

        self.validElementsForTransformDictionary = @{@"rect": @"rect",
                @"circle": @"circle",
                @"ellipse": @"ellipse",
                @"text": @"text",
                @"image": @"image",
                @"line": @"line",
                @"polyline": @"polyline",
                @"polygon": @"polygon",
                @"path": @"path",
                @"use": @"use",
                @"g": @"g",
                @"foreignObject": @"foreignObject"};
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
    domSelectionControlsManager = objects.domSelectionControlsManager;
    self.svgXMLDOMSelectionManager = objects.svgXMLDOMSelectionManager;
    self.svgPathEditor = objects.svgPathEditor;
    self.svgPolylineEditor = objects.svgPolylineEditor;
    self.svgLineEditor = objects.svgLineEditor;
}

//==================================================================================
//	connectToPane:
//==================================================================================

- (void)connectToPane:(MacSVGCanvasPaneController *)pane
{
    svgWebView = (SVGWebView *)pane.webView;
}

//==================================================================================
//	floatFromString:
//==================================================================================

-(float) floatFromString:(NSString *)valueString
{
    float floatValue = 0;
    
    NSMutableString * trimmedString = [[NSMutableString alloc] init];
    
    NSUInteger inputLength = valueString.length;
    for (int i = 0; i < inputLength; i++)
    {
        unichar aChar = [valueString characterAtIndex:i];
        
        BOOL validChar = YES;
        
        if (aChar < '0') validChar = NO;
        if (aChar > '9') validChar = NO;
        if (aChar == '.') validChar = YES;
        if (aChar == '-') validChar = YES;
        
        if (validChar == NO) 
        {
            break;
        }
        
        NSString * charString = [[NSString alloc] initWithFormat:@"%C", aChar];
        
        [trimmedString appendString:charString];
    }
    
    floatValue = trimmedString.floatValue;
    
    return floatValue;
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
//	logStackSymbols
//==================================================================================

- (void)logStackSymbols:(NSString *)messagePrefix
{
    NSArray * stackSymbols = [NSThread callStackSymbols];

    NSMutableArray * filteredStackSymbols = [NSMutableArray array];
    
    NSInteger lineIndex = 0;
    
    for (NSString * aStackString in stackSymbols)
    {
        NSMutableString * outputString = [NSMutableString stringWithString:aStackString];
        
        // 0   macSVG                        0x00000001000354ee -[SVGWebKitController logStackSymbols:] + 78,
        // 0....5...10...15...20...25...30...35...40...45...50...55...60
        NSRange deleteRange = NSMakeRange(4, 55);
        [outputString deleteCharactersInRange:deleteRange];
        
        [filteredStackSymbols addObject:outputString];
        
        lineIndex++;
    }
    
    NSLog(@"%@\n%@", messagePrefix, filteredStackSymbols);
}

//==================================================================================
//	setCurrentMousePointsWithDOMMouseEvent:
//==================================================================================

- (void) setCurrentMousePointsWithDOMMouseEvent:(DOMMouseEvent *)mouseEvent transformTargetDOMElement:(DOMElement *)transformTargetDOMElement
{
    self.currentMouseTarget = mouseEvent.target;

    self.targetParentDOMElement = transformTargetDOMElement;
    
    //NSLog(@"targetParentDOMElement %@", self.targetParentDOMElement);

    self.previousMouseClientPoint = self.currentMouseClientPoint;
    self.previousMousePagePoint = self.currentMousePagePoint;
    self.previousMouseScreenPoint = self.currentMouseScreenPoint;
    
    self.previousTransformedMouseClientPoint = self.transformedCurrentMouseClientPoint;
    self.previousTransformedMousePagePoint = self.transformedCurrentMousePagePoint;
    self.previousTransformedMouseScreenPoint = self.transformedCurrentMouseScreenPoint;
    
    float zoomFactor = svgWebView.zoomFactor;
    
    NSPoint scaledCurrentMouseClientPoint = NSZeroPoint;
    NSPoint scaledCurrentMousePagePoint = NSZeroPoint;
    NSPoint scaledCurrentMouseScreenPoint = NSZeroPoint;
    
    //NSLog(@"original clientX,Y %d,%d", mouseEvent.clientX, mouseEvent.clientY);
    //NSLog(@"original pageX,Y %d,%d", mouseEvent.pageX, mouseEvent.pageY);
    //NSLog(@"original screenX,Y %d,%d", mouseEvent.screenX, mouseEvent.screenX);
    
    if (zoomFactor == 1.0f)
    {
        scaledCurrentMouseClientPoint = NSMakePoint(mouseEvent.clientX, mouseEvent.clientY);
        scaledCurrentMousePagePoint = NSMakePoint(mouseEvent.pageX, mouseEvent.pageY);
        scaledCurrentMouseScreenPoint = NSMakePoint(mouseEvent.screenX, mouseEvent.screenY);
    }
    else
    {
        // adjust mouse points to match zoom factor for web view
        float reciprocalZoomFactor = 1.0f / zoomFactor;
        scaledCurrentMouseClientPoint = NSMakePoint(mouseEvent.clientX * reciprocalZoomFactor,
            mouseEvent.clientY * reciprocalZoomFactor);
        scaledCurrentMousePagePoint = NSMakePoint(mouseEvent.pageX * reciprocalZoomFactor,
            mouseEvent.pageY * reciprocalZoomFactor);
        scaledCurrentMouseScreenPoint = NSMakePoint(mouseEvent.screenX * reciprocalZoomFactor,
            mouseEvent.screenY * reciprocalZoomFactor);
    }
    
    self.currentMouseClientPoint = NSMakePoint(scaledCurrentMouseClientPoint.x, scaledCurrentMouseClientPoint.y);
    self.currentMousePagePoint = NSMakePoint(scaledCurrentMousePagePoint.x, scaledCurrentMousePagePoint.y);
    self.currentMouseScreenPoint = NSMakePoint(scaledCurrentMouseScreenPoint.x, scaledCurrentMouseScreenPoint.y);

    //NSLog(@"currentMouseClientPoint %f,%f", self.currentMouseClientPoint.x, self.currentMouseClientPoint.y);
    //NSLog(@"currentMousePagePoint %f,%f", self.currentMousePagePoint.x, self.currentMousePagePoint.y);
    //NSLog(@"currentMouseScreenPoint %f,%f", self.currentMouseScreenPoint.x, self.currentMouseScreenPoint.y);
    
    if (transformTargetDOMElement == NULL)
    {
        self.transformedCurrentMouseClientPoint = scaledCurrentMouseClientPoint;
        self.transformedCurrentMousePagePoint = scaledCurrentMousePagePoint;
        self.transformedCurrentMouseScreenPoint = scaledCurrentMouseScreenPoint;
    }
    else
    {
        self.transformedCurrentMouseClientPoint = [self transformPoint:self.currentMouseClientPoint targetElement:transformTargetDOMElement];
        self.transformedCurrentMousePagePoint = [self transformPoint:self.currentMousePagePoint targetElement:transformTargetDOMElement];
        self.transformedCurrentMouseScreenPoint = [self transformPoint:self.currentMouseScreenPoint targetElement:transformTargetDOMElement];
    }

    //NSLog(@"transformedCurrentMouseClientPoint %f,%f", self.transformedCurrentMouseClientPoint.x, self.transformedCurrentMouseClientPoint.y);
    //NSLog(@"transformedCurrentMousePagePoint %f,%f", self.transformedCurrentMousePagePoint.x, self.transformedCurrentMousePagePoint.y);
    //NSLog(@"transformedCurrentMouseScreenPoint %f,%f", self.transformedCurrentMouseScreenPoint.x, self.transformedCurrentMouseScreenPoint.y);

    [svgWebKitController updateLiveCoordinates];
}

//==================================================================================
//	setPreviousMousePointsWithCurrentMousePoints:
//==================================================================================

- (void) setPreviousMousePointsWithCurrentMousePoints
{
    self.previousMouseClientPoint = self.currentMouseClientPoint;
    self.previousMousePagePoint = self.currentMousePagePoint;
    self.previousMouseScreenPoint = self.currentMouseScreenPoint;

    self.previousTransformedMouseClientPoint = self.transformedCurrentMouseClientPoint;
    self.previousTransformedMousePagePoint = self.transformedCurrentMousePagePoint;
    self.previousTransformedMouseScreenPoint = self.transformedCurrentMouseScreenPoint;
}

//==================================================================================
//	setClickMousePointsWithCurrentMousePoints:
//==================================================================================

- (void) setClickMousePointsWithCurrentMousePoints
{
    self.clickTarget = self.currentMouseTarget;

    self.clickMouseClientPoint = self.currentMouseClientPoint;
    self.clickMousePagePoint = self.currentMousePagePoint;
    self.clickMouseScreenPoint = self.currentMouseScreenPoint;
    
    self.transformedClickMouseClientPoint = self.transformedCurrentMouseClientPoint;
    self.transformedClickMousePagePoint = self.transformedCurrentMousePagePoint;
    self.transformedClickMouseScreenPoint = self.transformedCurrentMouseScreenPoint;

    //NSLog(@"clickMouseClientPoint %f,%f", self.clickMouseClientPoint.x, self.clickMouseClientPoint.y);
    //NSLog(@"clickMousePagePoint %f,%f", self.clickMousePagePoint.x, self.clickMousePagePoint.y);
    //NSLog(@"clickMouseScreenPoint %f,%f", self.clickMouseScreenPoint.x, self.clickMouseScreenPoint.y);

    //NSLog(@"transformedClickMouseClientPoint %f,%f", self.transformedClickMouseClientPoint.x, self.transformedClickMouseClientPoint.y);
    //NSLog(@"transformedClickMousePagePoint %f,%f", self.transformedClickMousePagePoint.x, self.transformedClickMousePagePoint.y);
    //NSLog(@"transformedClickMouseScreenPoint %f,%f", self.transformedClickMouseScreenPoint.x, self.transformedClickMouseScreenPoint.y);
}

//==================================================================================
//	setMouseMode:
//==================================================================================

// Drawing can also begin without a click, with a button of the Path Element Editor
- (void)setMouseMode:(NSInteger)newMouseMode
{
    if ((_mouseMode == MOUSE_DISENGAGED) && (newMouseMode != MOUSE_DISENGAGED))
    {
        self.dragGesture = [[NSObject alloc] init];
    }
    _mouseMode = newMouseMode;
    
    if (newMouseMode == MOUSE_DISENGAGED)
    {
        [self removeFreehandPreview];   // also when Undo or another tool ends the drawing
    }
}

//==================================================================================
//	updatePathMode:
//==================================================================================

-(void) updatePathMode:(NSString *)newPathMode;
{
    if (self.mouseMode == MOUSE_HOVERING)
    {
        [self.svgPathEditor updatePathMode:newPathMode];
    }
}


//==================================================================================
//	setDefaultForElement:name:value
//==================================================================================

-(void) setDefaultForElement:(DOMElement *)aElement 
        name:(NSString *)attributeName value:(NSString *)defaultValue
{
    NSString * attribute = [aElement getAttributeNS:NULL localName:attributeName];

    BOOL setNewAttribute = NO;

    if (attribute == NULL)
    {
        setNewAttribute = YES;
    }
    else if ([attribute isEqualToString:@""] == YES)
    {
        setNewAttribute = YES;
    }

    if (setNewAttribute == YES)
    {
        [aElement setAttributeNS:NULL qualifiedName:attributeName value:defaultValue];
    }
}


//==================================================================================
//	transformPoint:targetElement:
//==================================================================================

-(NSPoint) transformPoint:(NSPoint)aMousePoint targetElement:(DOMElement *)targetElement
{
    NSPoint resultPoint = aMousePoint;

    DOMDocument * domDocument = svgWebView.mainFrame.DOMDocument;
    
    DOMElement * svgElement = domDocument.documentElement;
    
    if ([svgElement.tagName isEqualToString:@"svg"] == NO)
    {
        // for xhtml documents, search for first svg tag
        DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
        if (svgElementsList.length > 0)
        {
            DOMNode * svgElementNode = [svgElementsList item:0];
            svgElement = (DOMElement *)svgElementNode;
        }
    }
    
    if (svgElement != NULL)
    {
        MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
        WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];
        resultPoint = [webKitInterface transformPoint:aMousePoint fromElement:svgElement toElement:targetElement];
    }
    
    return resultPoint;
}

//==================================================================================
//	extendPolyline
//==================================================================================

- (void)extendPolyline
{
    DOMElement * polylineElement = [self.svgXMLDOMSelectionManager activeDOMElement];
    
    NSString * pointsString = [polylineElement getAttribute:@"points"];
            
    NSCharacterSet * pointsCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@" ,"];
    
    NSArray * pointsComponents = [pointsString componentsSeparatedByCharactersInSet:pointsCharacterSet];
    
    NSMutableArray * pointsArray = [[NSMutableArray alloc] init];
    
    for (NSString * aString in pointsComponents)
    {
        if ([aString isEqualToString:@""] == NO)
        {
            [pointsArray addObject:aString];
        }
    }
    
    NSUInteger pointsArrayCount = pointsArray.count;
    
    NSString * newXString = [self allocFloatString:self.transformedCurrentMousePagePoint.x];
    NSString * newYString = [self allocFloatString:self.transformedCurrentMousePagePoint.y];
    
    pointsArray[(pointsArrayCount - 2)] = newXString;
    pointsArray[(pointsArrayCount - 1)] = newYString;
    
    NSString * xString = @"0";
    NSString * yString = @"0";
    
    NSMutableString * newPointsString = [[NSMutableString alloc] init];
    
    for (int i = 0; i < pointsArrayCount; i+=2) 
    {
        xString = pointsArray[i];
        yString = pointsArray[(i + 1)];
        
        if (i > 0) 
        {
            [newPointsString appendString:@" "];
        }
        
        [newPointsString appendString:xString];
        [newPointsString appendString:@","];
        [newPointsString appendString:yString];
    }

    // add a new point by repeating the last coordinate
    [newPointsString appendString:@" "];
    [newPointsString appendString:xString];
    [newPointsString appendString:@","];
    [newPointsString appendString:yString];

    [polylineElement setAttribute:@"points" value:newPointsString];
}

//==================================================================================
//	offsetPolyline:deltaX:deltaY:
//==================================================================================

- (void)offsetPolyline:(DOMElement *)polylineElement deltaX:(float)deltaX deltaY:(float)deltaY
{
    NSString * pointsString = [polylineElement getAttribute:@"points"];
            
    NSMutableCharacterSet * pointsCharacterSet = [NSMutableCharacterSet whitespaceAndNewlineCharacterSet];
    [pointsCharacterSet addCharactersInString:@","];
    
    NSArray * pointsComponents = [pointsString componentsSeparatedByCharactersInSet:pointsCharacterSet];
    
    NSMutableArray * pointsArray = [[NSMutableArray alloc] init];
    
    for (NSString * aString in pointsComponents)
    {
        if ([aString isEqualToString:@""] == NO)
        {
            [pointsArray addObject:aString];
        }
    }
    
    if (pointsArray.count % 2 != 0)
    {
        [pointsArray removeLastObject];     // half a point is not drawn
    }

    NSUInteger pointsArrayCount = pointsArray.count;

    NSMutableString * newPointsString = [[NSMutableString alloc] init];
    
    for (int i = 0; i < pointsArrayCount; i+=2) 
    {
        NSString * xString = pointsArray[i];
        NSString * yString = pointsArray[(i + 1)];
        
        float x = xString.floatValue;
        float y = yString.floatValue;
        
        float newX = x + deltaX;
        float newY = y + deltaY;
        
        NSString * newXString = [self allocFloatString:newX];
        NSString * newYString = [self allocFloatString:newY];

        pointsArray[i] = newXString;
        pointsArray[(i + 1)] = newYString;
        
        if (i > 0) 
        {
            [newPointsString appendString:@" "];
        }
        
        [newPointsString appendString:newXString];
        [newPointsString appendString:@","];
        [newPointsString appendString:newYString];
    }

    [polylineElement setAttribute:@"points" value:newPointsString];

    NSMutableArray * polylinePointsArray = [NSMutableArray array];
    for (NSInteger i = 0; i < pointsArray.count; i += 2)
    {
        NSString * xString = [pointsArray objectAtIndex:i];
        NSString * yString = [pointsArray objectAtIndex:i + 1];
        
        NSMutableDictionary * aPointDictionary = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            xString, @"x",
            yString, @"y",
            NULL];
        
        [polylinePointsArray addObject:aPointDictionary];
    }

    [self.svgPolylineEditor updatePolylineInDOMForElement:polylineElement polylinePointsArray:polylinePointsArray];
}


//==================================================================================
//	endPolylineDrawing
//==================================================================================

- (void) endPolylineDrawing
{
    if (self.mouseMode == MOUSE_HOVERING)
    {
        if ((macSVGDocumentWindowController.currentToolMode == toolModePolyline) ||
                (macSVGDocumentWindowController.currentToolMode == toolModePolygon))
        {
            // Only here, because ending a drawing selects it and changes the tool, which end it again
            [self.svgPolylineEditor deleteLastLineInPolyline];
            self.mouseMode = MOUSE_DISENGAGED;

            DOMElement * polylineElement = [self.svgXMLDOMSelectionManager activeDOMElement];
            
            NSString * pointsString = [polylineElement getAttribute:@"points"];
                    
            NSCharacterSet * pointsCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@" ,"];
            
            NSArray * pointsComponents = [pointsString componentsSeparatedByCharactersInSet:pointsCharacterSet];
            
            NSMutableArray * pointsArray = [[NSMutableArray alloc] init];
            
            for (NSString * aString in pointsComponents)
            {
                if ([aString isEqualToString:@""] == NO)
                {
                    [pointsArray addObject:aString];
                }
            }
            
            NSUInteger pointsArrayCount = pointsArray.count;

            /*
            NSString * newXString = [self allocFloatString:self.currentMousePoint.x];
            NSString * newYString = [self allocFloatString:self.currentMousePoint.y];
            
            pointsArray[(pointsArrayCount - 2)] = newXString;
            pointsArray[(pointsArrayCount - 1)] = newYString;
            */
            
            NSString * xString = @"0";
            NSString * yString = @"0";
            
            NSMutableString * newPointsString = [[NSMutableString alloc] init];
            
            NSInteger outputPointsArrayCount = pointsArrayCount - 2;
            
            for (int i = 0; i <= outputPointsArrayCount; i+=2)
            {
                xString = pointsArray[i];
                yString = pointsArray[(i + 1)];
                
                if (i > 0) 
                {
                    [newPointsString appendString:@" "];
                }
                
                [newPointsString appendString:xString];
                [newPointsString appendString:@","];
                [newPointsString appendString:yString];
            }

            [polylineElement setAttribute:@"points" value:newPointsString];
            
            [self updateDocumentWhileDrawing];

            [self.svgXMLDOMSelectionManager selectXMLElement:self.svgXMLDOMSelectionManager.activeXMLElement];
            
            self.clickTarget = NULL;
            
            self.svgXMLDOMSelectionManager.activeXMLElement = NULL;

            [macSVGDocumentWindowController setToolMode:toolModeArrowCursor];
        }
    }

    [self.svgPolylineEditor removePolylineHandles];
}

//==================================================================================
//	endLineDrawing
//==================================================================================

- (void) endLineDrawing
{
    if (self.mouseMode == MOUSE_HOVERING)
    {
        if (macSVGDocumentWindowController.currentToolMode == toolModeLine)
        {
            self.mouseMode = MOUSE_DISENGAGED;

            [self updateDocumentWhileDrawing];

            [self.svgXMLDOMSelectionManager selectXMLElement:self.svgXMLDOMSelectionManager.activeXMLElement];
            
            self.clickTarget = NULL;
            
            self.svgXMLDOMSelectionManager.activeXMLElement = NULL;

            [macSVGDocumentWindowController setToolMode:toolModeArrowCursor];
        }
    }

    [self.svgLineEditor removeLineHandles];
}

//==================================================================================
//	endPathDrawing
//==================================================================================

-(void) endPathDrawing
{
    if (self.mouseMode == MOUSE_HOVERING)
    {
        if (macSVGDocumentWindowController.currentToolMode == toolModePath)
        {
            self.isEndingPathDrawing = YES;
            self.mouseMode = MOUSE_DISENGAGED;
            
            if (self.svgPathEditor.closePathAutomatically == YES)
            {
                MacSVGPlugin * currentPlugin = macSVGDocumentWindowController.editorUIFrameController.elementEditorPlugInController.currentPlugin;
                
                NSString * pluginName = [currentPlugin pluginName];
                
                if ([pluginName isEqualToString:@"Path Element Editor"] == YES)
                {
                    [currentPlugin closePath];
                }
            }

            [self.svgPathEditor deleteLastSegmentInPath];
            
            self.isEndingPathDrawing = NO;
                        
            [self.svgXMLDOMSelectionManager selectXMLElement:self.svgXMLDOMSelectionManager.activeXMLElement];

            /*
            self.clickMouseClientPoint = self.currentMouseClientPoint;
            self.clickMousePagePoint = self.currentMousePagePoint;
            self.clickMouseScreenPoint = self.currentMouseScreenPoint;
            
            self.transformedClickMouseClientPoint = self.transformedCurrentMouseClientPoint;
            self.transformedClickMousePagePoint = self.transformedCurrentMousePagePoint;
            self.transformedClickMouseScreenPoint = self.transformedCurrentMouseScreenPoint;
            */

            [self setClickMousePointsWithCurrentMousePoints];

            self.clickTarget = NULL;
            self.svgXMLDOMSelectionManager.activeXMLElement = NULL;

            [macSVGDocumentWindowController setToolMode:toolModeArrowCursor];
        }
    }

    [self.svgPathEditor removePathHandles];
}

//==================================================================================
//	handleCrosshairToolSelectionWithTargetXMLElement:handleDOMElement:
//==================================================================================

-(void) handleCrosshairToolSelectionWithTargetXMLElement:(NSXMLElement *)targetXMLElement
        handleDOMElement:(DOMElement *)handleDOMElement
{
    // test for click on handles for existing selection, or new selection (not necessarily originalTargetXmlElement)

    NSString * targetXmlElementName = targetXMLElement.name;
    
    if ([targetXmlElementName isEqualToString:@"path"] == YES)
    {
        NSInteger pathEditingMode = kPathEditingModeNotActive;

        if (self.svgPathEditor.selectedPathElement != NULL)
        {        
            pathEditingMode = [self.svgPathEditor didBeginPathEditingWithTargetXMLElement:targetXMLElement
                    handleDOMElement:handleDOMElement];
        }
        
        if (pathEditingMode != kPathEditingModeNotActive)
        {
            NSXMLElement * xmlPathElement = self.svgPathEditor.selectedPathElement;
        
            self.svgXMLDOMSelectionManager.activeXMLElement = xmlPathElement;

            DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
            NSString * tagName = activeDOMElement.tagName;
            
            [self.svgXMLDOMSelectionManager.selectedElementsManager removeAllElements];
            
            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];

            [self.svgXMLDOMSelectionManager.selectedElementsManager
                    addElementDictionaryWithXMLElement:xmlPathElement
                    domElement:activeDOMElement];
            
            if ([tagName isEqualToString:@"path"] == YES)
            {
                [self.svgPathEditor setActiveDOMHandle:handleDOMElement];
                
                [self.svgPathEditor updateActivePathInDOM:YES];
                
                [self.svgXMLDOMSelectionManager selectXMLElement:xmlPathElement];

                // the Path Element Editor may have opened, and then the last segment is the current one
                [self.svgPathEditor setActiveDOMHandle:handleDOMElement];
                
                [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
            }
        }
        else
        {
            [macSVGDocumentWindowController.xmlAttributesTableController unsetXmlElementForAttributesTable];

            NSString * tagName = targetXMLElement.name;
            
            if ([tagName isEqualToString:@"path"] == YES)
            {
                // build path segments for new selection

                [self.svgPathEditor updateActivePathInDOM:YES];

                [self.svgXMLDOMSelectionManager selectXMLElement:targetXMLElement];
                
                [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
            }
        }
    }
    else if ([targetXmlElementName isEqualToString:@"polyline"] == YES)
    {
        [self handleCrosshairToolSelectionForPolylineXMLElement:targetXMLElement
                handleDOMElement:handleDOMElement];
    }
    else if ([targetXmlElementName isEqualToString:@"polygon"] == YES)
    {
        [self handleCrosshairToolSelectionForPolylineXMLElement:targetXMLElement
                handleDOMElement:handleDOMElement];
    }
    else if ([targetXmlElementName isEqualToString:@"line"] == YES)
    {
        [self handleCrosshairToolSelectionForLineXMLElement:targetXMLElement
                handleDOMElement:handleDOMElement];
    }
}

//==================================================================================
//	handleCrosshairToolSelectionForPathXMLElement
//==================================================================================

-(void) handleCrosshairToolSelectionForPathXMLElement:(NSXMLElement *)pathXMLElement
        handleDOMElement:(DOMElement *)handleDOMElement
{
    // for path element selected in XMLOutlineView

    NSInteger pathEditingMode = kPathEditingModeNotActive;

    if (self.svgPathEditor.selectedPathElement != NULL)
    {        
        pathEditingMode = [self.svgPathEditor didBeginPathEditingWithTargetXMLElement:pathXMLElement
                handleDOMElement:handleDOMElement];
    }
    
    if (pathEditingMode != kPathEditingModeNotActive)
    {
        NSXMLElement * xmlPathElement = self.svgPathEditor.selectedPathElement;
    
        self.svgXMLDOMSelectionManager.activeXMLElement = xmlPathElement;

        DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
        NSString * tagName = activeDOMElement.tagName;
        
        [self.svgXMLDOMSelectionManager.selectedElementsManager removeAllElements];
        
        [domSelectionControlsManager removeDOMSelectionRectsAndHandles];

        [self.svgXMLDOMSelectionManager.selectedElementsManager
                addElementDictionaryWithXMLElement:xmlPathElement
                domElement:activeDOMElement];
        
        if ([tagName isEqualToString:@"path"] == YES)
        {
            // build path segments for new selection
            NSInteger result = [self.svgPathEditor setActiveDOMHandle:handleDOMElement];
            #pragma unused(result)

            [self.svgPathEditor updateActivePathInDOM:YES];
            
            [self.svgXMLDOMSelectionManager selectXMLElement:xmlPathElement];

            // the Path Element Editor may have opened, and then the last segment is the current one
            [self.svgPathEditor setActiveDOMHandle:handleDOMElement];
            
            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
        }
    }
    else
    {
        [self.svgPolylineEditor resetPolylinePointsArray];
        [self.svgPathEditor resetPathSegmentsArray];
        [self.svgLineEditor resetLinePoints];

        NSString * tagName = pathXMLElement.name;
        
        if ([tagName isEqualToString:@"path"] == YES)
        {
            // build path segments for new selection

            [self.svgPathEditor buildPathSegmentsArray:pathXMLElement];
            
            self.svgPathEditor.selectedPathElement = pathXMLElement;

            [self.svgPathEditor updateActivePathInDOM:YES];

            [self.svgXMLDOMSelectionManager selectXMLElement:pathXMLElement];
            
            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
            
            [self.svgPathEditor makePathHandlesForXMLElement:pathXMLElement];
        }
    }
}

//==================================================================================
//	handleCrosshairToolSelectionForPolylineXMLElement:handleDOMElement:
//==================================================================================

-(void) handleCrosshairToolSelectionForPolylineXMLElement:(NSXMLElement *)polylineXMLElement
        handleDOMElement:(DOMElement *)handleDOMElement
{
    // used for both polyline and polygon

    // for polyline element selected in XMLOutlineView

    NSInteger polylineEditingMode = kPolylineEditingModeNotActive;

    if (self.svgPolylineEditor.selectedPolylineElement != NULL)
    {        
        polylineEditingMode = [self.svgPolylineEditor didBeginPolylineEditingWithTargetXMLElement:polylineXMLElement
                handleDOMElement:handleDOMElement];
    }

    if (polylineEditingMode != kPolylineEditingModeNotActive)
    {
        NSXMLElement * xmlPolylineElement = self.svgPolylineEditor.selectedPolylineElement;
    
        self.svgXMLDOMSelectionManager.activeXMLElement = xmlPolylineElement;

        DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
        NSString * tagName = activeDOMElement.tagName;
        
        [self.svgXMLDOMSelectionManager.selectedElementsManager removeAllElements];
        
        [domSelectionControlsManager removeDOMSelectionRectsAndHandles];

        [self.svgXMLDOMSelectionManager.selectedElementsManager
                addElementDictionaryWithXMLElement:xmlPolylineElement
                domElement:activeDOMElement];

        BOOL validElementFound = NO;
        
        if ([tagName isEqualToString:@"polyline"] == YES)
        {
            validElementFound = YES;
        }
        else if ([tagName isEqualToString:@"polygon"] == YES)
        {
            validElementFound = YES;
        }
        
        if (validElementFound == YES)
        {
            // build polyline points array for new selection
            //BOOL result = [self.svgPolylineEditor findClickedPolylinePointHandle];

            NSInteger result = [self.svgPolylineEditor setActiveDOMHandle:handleDOMElement];
            #pragma unused(result)

            [self.svgPolylineEditor updateActivePolylineInDOM];
            
            [self.svgXMLDOMSelectionManager selectXMLElement:xmlPolylineElement];
            
            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
        }
    }
    else
    {
        [macSVGDocumentWindowController.xmlAttributesTableController unsetXmlElementForAttributesTable];

        NSString * tagName = polylineXMLElement.name;
        
        BOOL validElementFound = NO;
        
        if ([tagName isEqualToString:@"polyline"] == YES)
        {
            validElementFound = YES;
        }
        else if ([tagName isEqualToString:@"polygon"] == YES)
        {
            validElementFound = YES;
        }
        
        if (validElementFound == YES)
        {
            // build polyline points array for new selection

            [self.svgPolylineEditor buildPolylinePointsArray:polylineXMLElement];
            
            self.svgPolylineEditor.selectedPolylineElement = polylineXMLElement;

            [self.svgPolylineEditor updateActivePolylineInDOM];

            [self.svgXMLDOMSelectionManager selectXMLElement:polylineXMLElement];
            
            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
            
            //[self.svgPolylineEditor makePolylineHandles];
            [self.svgPolylineEditor makePolylineHandlesForXMLElement:polylineXMLElement];
        }
    }
}




//==================================================================================
//	handleCrosshairToolSelectionForLineXMLElement:handleDOMElement:
//==================================================================================

-(void) handleCrosshairToolSelectionForLineXMLElement:(NSXMLElement *)lineXMLElement
        handleDOMElement:(DOMElement *)handleDOMElement
{
    // for line element selected in XMLOutlineView

    NSInteger lineEditingMode = kLineEditingModeNotActive;

    if (self.svgLineEditor.selectedLineElement != NULL)
    {        
        lineEditingMode = [self.svgLineEditor didBeginLineEditingWithTargetXMLElement:lineXMLElement
                handleDOMElement:handleDOMElement];
    }

    if (lineEditingMode != kLineEditingModeNotActive)
    {
        NSXMLElement * xmlLineElement = self.svgLineEditor.selectedLineElement;
    
        self.svgXMLDOMSelectionManager.activeXMLElement = xmlLineElement;

        DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
        NSString * tagName = activeDOMElement.tagName;
        
        [self.svgXMLDOMSelectionManager.selectedElementsManager removeAllElements];
        
        [domSelectionControlsManager removeDOMSelectionRectsAndHandles];

        [self.svgXMLDOMSelectionManager.selectedElementsManager
                addElementDictionaryWithXMLElement:xmlLineElement
                domElement:activeDOMElement];

        BOOL validElementFound = NO;
        
        if ([tagName isEqualToString:@"line"] == YES)
        {
            validElementFound = YES;
        }
        
        if (validElementFound == YES)
        {
            NSInteger result = [self.svgLineEditor setActiveDOMHandle:handleDOMElement];
            #pragma unused(result)

            [self.svgLineEditor updateActiveLineInDOM];
            
            [self.svgXMLDOMSelectionManager selectXMLElement:xmlLineElement];
            
            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
        }
    }
    else
    {
        [macSVGDocumentWindowController.xmlAttributesTableController unsetXmlElementForAttributesTable];

        NSString * tagName = lineXMLElement.name;
        
        BOOL validElementFound = NO;
        
        if ([tagName isEqualToString:@"line"] == YES)
        {
            validElementFound = YES;
        }
        
        if (validElementFound == YES)
        {
            [self.svgLineEditor resetLinePoints];
        
            self.svgLineEditor.selectedLineElement = lineXMLElement;

            [self.svgLineEditor updateActiveLineInDOM];

            [self.svgXMLDOMSelectionManager selectXMLElement:lineXMLElement];
            
            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
            
            //[self.svgLineEditor makeLineHandles];
            [self.svgLineEditor makeLineHandlesForXMLElement:lineXMLElement];
        }
    }
}

//==================================================================================
//	unlockedElementForMouseEvent:
//==================================================================================

// Drawing goes through what has a padlock in the outline, such as a background. The path tool would otherwise
// extend a locked path. The arrow and crosshair tools do select what is locked.
- (DOMElement *)unlockedElementForMouseEvent:(DOMMouseEvent *)mouseEvent
{
    DOMElement * targetElement = (DOMElement *)mouseEvent.target;
    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
    DOMDocument * domDocument = svgWebView.mainFrame.DOMDocument;
    NSMutableArray<DOMElement *> * lockedElements = [NSMutableArray array];
    NSMutableArray<NSString *> * styles = [NSMutableArray array];

    while ([targetElement isKindOfClass:[DOMElement class]] && targetElement != domDocument.documentElement)
    {
        NSXMLElement * xmlElement = [macSVGDocument xmlElementForMacsvgid:[targetElement getAttribute:@"macsvgid"]];
        if ([MacSVGElementLock isLocked:xmlElement] == NO || [lockedElements containsObject:targetElement])
        {
            break;
        }
        [lockedElements addObject:targetElement];
        [styles addObject:[targetElement hasAttribute:@"style"] ? [targetElement getAttribute:@"style"] : @""];
        [targetElement.style setProperty:@"pointer-events" value:@"none" priority:@"important"];
        targetElement = [domDocument elementFromPoint:mouseEvent.clientX y:mouseEvent.clientY];
    }

    if (lockedElements.count == 0)
    {
        return targetElement;
    }
    [lockedElements enumerateObjectsUsingBlock:^(DOMElement * element, NSUInteger index, BOOL * stop)
    {
        if (styles[index].length > 0)
        {
            [element setAttribute:@"style" value:styles[index]];
        }
        else
        {
            [element removeAttribute:@"style"];
        }
    }];
    return [targetElement isKindOfClass:[DOMElement class]] ? targetElement : domDocument.documentElement;
}

//==================================================================================
//	isSelectingTool
//==================================================================================

- (BOOL)isSelectingTool
{
    NSUInteger toolMode = macSVGDocumentWindowController.currentToolMode;
    return (toolMode == toolModeArrowCursor) || (toolMode == toolModeCrosshairCursor);
}

//==================================================================================
//	refusesToDragLockedElement
//==================================================================================

// What is locked can be selected, but not moved. A real drag, not the small movement in a click, says why, once.
- (BOOL)refusesToDragLockedElement
{
    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
    NSXMLElement * xmlElement = self.svgXMLDOMSelectionManager.activeXMLElement;
    NSString * explanation = [self isSelectingTool] ? [MacSVGElementLock explanationForElement:xmlElement] : nil;
    if (explanation == nil)
    {
        return NO;
    }
    CGFloat distance = hypot(self.currentMousePagePoint.x - self.clickMousePagePoint.x,
            self.currentMousePagePoint.y - self.clickMousePagePoint.y);
    if ((self.hasExplainedLock == NO) && (distance >= 4) && (xmlElement != macSVGDocument.svgXmlDocument.rootElement))
    {
        self.hasExplainedLock = YES;
        [macSVGDocument showRefusals:@[explanation] texts:@[]];
    }
    return YES;
}

//==================================================================================
//	handleMouseDownEvent:
//==================================================================================

-(void) handleMouseDownEvent:(DOMEvent *)event
{
    //NSLog(@"handleMouseDownEvent");
    
    DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;

    if (mouseEvent.button == 0) // left button mouse click
    {
        // for selecting elements or to initiate dragging for element creation
        BOOL continuesDrawing = (self.mouseMode == MOUSE_HOVERING);     // the next point of a polyline, polygon or path
        self.mouseMode = MOUSE_DRAGGING;

        MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
        
        // either a document node, or an editing handle node
        DOMElement * targetElement = [self isSelectingTool] ? (DOMElement *)mouseEvent.target :
                [self unlockedElementForMouseEvent:mouseEvent];
        self.hasExplainedLock = NO;

        DOMElement * parentElement = targetElement.parentElement;

        if ([macSVGDocument.fileNameExtension isEqualToString:@"svg"] == YES)
        {
            if ([targetElement isKindOfClass:[DOMHTMLElement class]] == YES)   // check for HTML element within SVG
            {
                // user clicked on an HTML-class element, is it contained within a foreignObject element?
                parentElement = targetElement;    // either a document element, or an editing handle element
                BOOL continueSearch = YES;
                while (continueSearch == YES)
                {
                    if (parentElement == NULL)
                    {
                        continueSearch = NO;
                    }
                    else
                    {
                        NSString * parentElementName = [parentElement tagName];
                        if ([parentElementName isEqualToString:@"foreignObject"] == YES)
                        {
                            continueSearch = NO;
                            targetElement = parentElement;     // change target selection to the parent foreignObject element
                        }
                    }
                    
                    if (continueSearch == YES)
                    {
                        parentElement = [parentElement parentElement];
                    }
                }
            }
        }
        
        NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;

        if (self.svgXMLDOMSelectionManager.activeXMLElement == NULL)
        {
            NSString * newElementName = NULL;
            switch (currentToolMode)
            {
                case toolModeNone:
                case toolModeArrowCursor:
                case toolModeCrosshairCursor:
                {
                    break;
                }
                case toolModeRect:
                {
                    newElementName = @"rect";
                    break;
                }
                case toolModeCircle:
                {
                    newElementName = @"circle";
                    break;
                }
                case toolModeEllipse:
                {
                    newElementName = @"ellipse";
                    break;
                }
                case toolModeText:
                {
                    newElementName = @"text";
                    break;
                }
                case toolModeImage:
                {
                    newElementName = @"image";
                    break;
                }
                case toolModeLine:
                {
                    newElementName = @"line";
                    break;
                }
                case toolModePolyline:
                {
                    newElementName = @"polyline";
                    break;
                }
                case toolModePolygon:
                {
                    newElementName = @"polygon";
                    break;
                }
               case toolModePath:
                {
                    newElementName = @"path";
                    break;
                }
            }
            
            if (newElementName != NULL)
            {
                NSXMLElement * tempElement = [[NSXMLElement alloc] initWithName:newElementName];
                NSDictionary * parentDictionary = [macSVGDocument validParentForNewElement:tempElement];
                if (parentDictionary != NULL)
                {
                    NSXMLElement * parentXMLElement = parentDictionary[@"parentElement"];
                    NSXMLNode * parentMacsvgidAttribute = [parentXMLElement attributeForName:@"macsvgid"];
                    NSString * parentMacsvgid = parentMacsvgidAttribute.stringValue;
                    parentElement = [svgWebKitController domElementForMacsvgid:parentMacsvgid];
                }
            }
        }
        
        //[self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:targetElement.parentElement];
        //[self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:parentElement];
        
        // 20160627 - added check for toolModeArrowCursor
        if (currentToolMode == toolModeArrowCursor)
        {
            CGEventRef event = CGEventCreate(NULL);
            CGEventFlags modifiers = CGEventGetFlags(event);
            CFRelease(event);
            CGEventFlags flags = (kCGEventFlagMaskShift | kCGEventFlagMaskCommand);
            if ((modifiers & flags) == 0)
            {
                // shift key or command key are not pressed
                //self.currentMousePoint = [self transformPoint:self.currentMousePoint targetElement:targetElement];
            }
        }
        else
        {
            CGEventRef event = CGEventCreate(NULL);
            CGEventFlags modifiers = CGEventGetFlags(event);
            CFRelease(event);
            CGEventFlags flags = (kCGEventFlagMaskShift | kCGEventFlagMaskCommand);
            if ((modifiers & flags) != 0)
            {
                // shift key or command key are pressed
                //self.currentMousePoint = [self transformPoint:self.currentMousePoint targetElement:targetElement];
            }
        }

/* moved below
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:targetElement];

        [self setClickMousePointsWithCurrentMousePoints];
        
        [self setPreviousMousePointsWithCurrentMousePoints];
*/
        
        [event preventDefault];
        [event stopPropagation];

        NSString * newElementTagName = NULL;
            
        NSXMLElement * targetXMLElement = NULL;
        
        if (self.svgXMLDOMSelectionManager.activeXMLElement != NULL)
        {
            targetXMLElement = self.svgXMLDOMSelectionManager.activeXMLElement;
        }
        else
        {
            NSString * newTargetElementMacsvgid = [targetElement getAttribute:@"_macsvg_master_Macsvgid"];
            if (newTargetElementMacsvgid.length != 0)
            {
                // user clicked in a control handle, change the target to the owner of the handle
                NSXMLElement * newTargetElement = [macSVGDocument xmlElementForMacsvgid:newTargetElementMacsvgid];
                if (newTargetElement != NULL)
                {
                    self.svgXMLDOMSelectionManager.activeXMLElement = newTargetElement;
                    targetXMLElement = newTargetElement;
                }
            }
            else
            {
                // targetXMLElement is a document element, not a handle
                NSString * macsvgid = [targetElement getAttribute:@"macsvgid"];
                targetXMLElement = [macSVGDocument xmlElementForMacsvgid:macsvgid];
                self.svgXMLDOMSelectionManager.activeXMLElement = targetXMLElement;
            }
        }

        // test for click in existing selection handle
        selectionHandleClicked = NO;
        handle_orientation = NULL;
        NSString * classAttribute = [targetElement getAttribute:@"class"];
        if ([classAttribute isEqualToString:@"_macsvg_selectionHandle"] == YES)
        {
            selectionHandleClicked = YES;
            handle_orientation = NULL;
            NSString * newHandleOrientation = [targetElement getAttribute:@"_macsvg_handle_orientation"];
            
            // assign a string value to handle_orientation
            if ([newHandleOrientation isEqualToString:@"top"] == YES)
            {
                handle_orientation = @"top";
            }
            else if ([newHandleOrientation isEqualToString:@"left"] == YES)
            {
                handle_orientation = @"left";
            }
            else if ([newHandleOrientation isEqualToString:@"bottom"] == YES)
            {
                handle_orientation = @"bottom";
            }
            else if ([newHandleOrientation isEqualToString:@"right"] == YES)
            {
                handle_orientation = @"right";
            }
            else if ([newHandleOrientation isEqualToString:@"topLeft"] == YES)
            {
                handle_orientation = @"topLeft";
            }
            else if ([newHandleOrientation isEqualToString:@"topRight"] == YES)
            {
                handle_orientation = @"topRight";
            }
            else if ([newHandleOrientation isEqualToString:@"bottomLeft"] == YES)
            {
                handle_orientation = @"bottomLeft";
            }
            else if ([newHandleOrientation isEqualToString:@"bottomRight"] == YES)
            {
                handle_orientation = @"bottomRight";
            }
            
            //NSLog(@"handleMouseDownEvent - handle_orientation=%@", handle_orientation);
        }
        
        mouseMoveCount = 0;
        if (continuesDrawing == NO)
        {
            self.dragGesture = [[NSObject alloc] init];
        }

        if ((currentToolMode != toolModeCrosshairCursor) && (currentToolMode != toolModePath) && (currentToolMode != toolModePolyline)  && (currentToolMode != toolModePolygon)&& (currentToolMode != toolModeLine))
        {
            [self.svgPathEditor resetPathSegmentsArray];
            [self.svgPolylineEditor resetPolylinePointsArray];
            [self.svgLineEditor resetLinePoints];
            
            [macSVGDocumentWindowController.xmlAttributesTableController unsetXmlElementForAttributesTable];
        }

        // A click on a polyline or polygon that is not selected begins a new one. Its points are not known here,
        // so extending it would remove them.
        NSXMLElement * clickedXMLElement = self.svgXMLDOMSelectionManager.activeXMLElement;
        BOOL activeElementIsSelected = NO;
        for (NSDictionary * elementDictionary in self.svgXMLDOMSelectionManager.selectedElementsManager.selectedElementsArray)
        {
            activeElementIsSelected = activeElementIsSelected || (elementDictionary[@"xmlElement"] == clickedXMLElement);
        }

        switch (currentToolMode)
        {
            case toolModeNone:
                break;
            case toolModeArrowCursor:
            {
                if (selectionHandleClicked == NO)
                {
                    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
                    NSXMLDocument * svgXmlDocument = macSVGDocument.svgXmlDocument;
                    NSXMLElement * rootXMLElement = [svgXmlDocument rootElement];
                    if (targetXMLElement == rootXMLElement)
                    {
                        XMLOutlineController * xmlOutlineController = macSVGDocumentWindowController.xmlOutlineController;
                        NSOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;
                        [(id)xmlOutlineView selectNone:self];
                    }
                    else
                    {
                        [self.svgXMLDOMSelectionManager selectXMLElement:targetXMLElement];
                    }
                }
                break;
            }
            case toolModeCrosshairCursor:
            {
                if (selectionHandleClicked == NO)
                {
                    NSString * classAttributeString = [targetElement getAttribute:@"class"];
                    if (classAttributeString != NULL)
                    {
                        BOOL pathOrPointHandleSelected = NO;
                        
                        if ([classAttributeString isEqualToString:@"_macsvg_path_handle"] == YES)
                        {
                            pathOrPointHandleSelected = YES;
                        }
                        else if ([classAttributeString isEqualToString:@"_macsvg_polyline_handle"] == YES)
                        {
                            pathOrPointHandleSelected = YES;
                        }
                        else if ([classAttributeString isEqualToString:@"_macsvg_line_handle"] == YES)
                        {
                            pathOrPointHandleSelected = YES;
                        }
                        
                        if (pathOrPointHandleSelected == YES)
                        {
                            [self handleCrosshairToolSelectionWithTargetXMLElement:targetXMLElement handleDOMElement:targetElement];
                        }
                        else
                        {
                            NSString * targetXMLElementName = [targetXMLElement name];
                            
                            BOOL validSelectionForCrosshairCursor = NO;
                            
                            if ([targetXMLElementName isEqualToString:@"polyline"] == YES)
                            {
                                validSelectionForCrosshairCursor = YES;
                                //[self.svgLineEditor removeLineHandles];
                                //[self.svgPathEditor removePathHandles];
                            }
                            else if ([targetXMLElementName isEqualToString:@"polygon"] == YES)
                            {
                                validSelectionForCrosshairCursor = YES;
                                //[self.svgLineEditor removeLineHandles];
                                //[self.svgPathEditor removePathHandles];
                            }
                            else if ([targetXMLElementName isEqualToString:@"line"] == YES)
                            {
                                validSelectionForCrosshairCursor = YES;
                                //[self.svgLineEditor removeLineHandles];
                                //[self.svgPolylineEditor removePolylineHandles];
                                //[self.svgPathEditor removePathHandles];
                            }
                            else if ([targetXMLElementName isEqualToString:@"path"] == YES)
                            {
                                validSelectionForCrosshairCursor = YES;
                                //[self.svgLineEditor removeLineHandles];
                                //[self.svgPolylineEditor removePolylineHandles];
                           }
                            
                            if (validSelectionForCrosshairCursor == YES)
                            {
                                [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
                                
                                self.svgPathEditor.pathSegmentIndex = -1;
                                self.svgPolylineEditor.polylinePointIndex = -1;
                                self.svgLineEditor.linePointIndex = -1;
                                
                                [self.svgXMLDOMSelectionManager selectXMLElement:targetXMLElement];
                            }
                        }
                    }
                }
                break;
            }
            case toolModeRect:
            {
                newElementTagName = @"rect";
                break;
            }
            case toolModeCircle:
            {
                newElementTagName = @"circle";
                break;
            }
            case toolModeEllipse:
            {
                newElementTagName = @"ellipse";
                break;
            }
            case toolModeText:
            {
                newElementTagName = @"text";
                break;
            }
            case toolModeImage:
            {
                newElementTagName = @"image";
                break;
            }
            case toolModeLine:
            {
                newElementTagName = @"line";
                break;
            }
            case toolModePolyline:
            {
                BOOL extendExistingPolyline = NO;
                
                DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
                if (activeDOMElement != NULL)
                {
                    NSString * tagName = activeDOMElement.tagName;
                    if (([tagName isEqualToString:@"polyline"] == YES) && (continuesDrawing || activeElementIsSelected))
                    {
                        extendExistingPolyline = YES;
                    }
                }
                
                if (extendExistingPolyline == YES)
                {   
                    [self extendPolyline];
                }
                else
                {
                    newElementTagName = @"polyline";
                    self.mouseMode = MOUSE_HOVERING;
                }
                break;
            }
            case toolModePolygon:
            {
                BOOL extendExistingPolyline = NO;
                
                DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
                if (activeDOMElement != NULL)
                {
                    NSString * tagName = activeDOMElement.tagName;
                    if (([tagName isEqualToString:@"polygon"] == YES) && (continuesDrawing || activeElementIsSelected))
                    {
                        extendExistingPolyline = YES;
                    }
                }
                
                if (extendExistingPolyline == YES)
                {   
                    [self extendPolyline];
                }
                else
                {
                    newElementTagName = @"polygon";
                    self.mouseMode = MOUSE_HOVERING;
                }
                break;
            }
            case toolModePath:
            {
                //NSLog(@"handleMouseDownEvent - toolModePath");
                BOOL editExistingPath = NO;
                
                DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
                if (activeDOMElement != NULL)
                {
                    NSString * tagName = activeDOMElement.tagName;
                    if ([tagName isEqualToString:@"path"] == YES)
                    {
                        editExistingPath = YES;
                    }
                }
                
                if (editExistingPath == NO)
                {
                    newElementTagName = @"path";
                }
                break;
            }
            default:
            break;
        }

        if (selectionHandleClicked == YES)
        {
            // user clicked on a selection handle
            newElementTagName = NULL;       // not creating a new element, just modifying an existing one
            
            NSString * handle_Macsvgid = [targetElement getAttribute:@"_macsvg_master_Macsvgid"];
            NSXMLElement * handleXMLElement = [macSVGDocument xmlElementForMacsvgid:handle_Macsvgid];
            
            self.svgXMLDOMSelectionManager.activeXMLElement = handleXMLElement;
        }


        // set MouseEvent point properties for first click, including transformed coordinates

        DOMElement * transformTargetDOMElement = targetElement;
        if (newElementTagName != NULL)
        {
            transformTargetDOMElement = parentElement;  // if creating new element, use transform from parentElement of new element
        }
        
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:transformTargetDOMElement];

        [self setClickMousePointsWithCurrentMousePoints];
        
        [self setPreviousMousePointsWithCurrentMousePoints];




        // create the new element according to the tool selection
        if (newElementTagName != NULL)
        {
            macSVGDocumentWindowController.creatingNewElement = YES;

            [domSelectionControlsManager removeDOMSelectionRectsAndHandles];

            self.dragGesture = [[NSObject alloc] init];
            NSXMLElement * newXMLElement = [macSVGDocument createElement:newElementTagName
                    atPoint:self.transformedClickMousePagePoint gesture:self.dragGesture];
           
            if (newXMLElement != NULL)
            {
                NSXMLElement * parentXMLElement = (NSXMLElement *)newXMLElement.parent;

                NSXMLNode * parentMacsvgidNode = [parentXMLElement attributeForName:@"macsvgid"];
                NSString * parentMacsvgid = parentMacsvgidNode.stringValue;

                DOMElement * parentDOMElement = [svgWebKitController domElementForMacsvgid:parentMacsvgid];

                [self.svgXMLDOMSelectionManager selectXMLElement:newXMLElement];
                self.svgXMLDOMSelectionManager.activeXMLElement = NULL;     // the clicked element, it keeps its points

                if (currentToolMode == toolModePath)
                {
                    [self.svgPathEditor startPathWithParentDOMElement:parentDOMElement];       // set the moveto path segment
                }
                else if (currentToolMode == toolModePolyline)
                {
                    [self.svgPolylineEditor startPolylineWithParentDOMElement:parentDOMElement];
                }
                else if (currentToolMode == toolModePolygon)
                {
                    [self.svgPolylineEditor startPolylineWithParentDOMElement:parentDOMElement];
                }
                
                self.svgXMLDOMSelectionManager.activeXMLElement = newXMLElement;
            }
            else
            {
                // such as in a locked group. Dragging must not change the clicked element instead.
                self.svgXMLDOMSelectionManager.activeXMLElement = NULL;
                self.mouseMode = MOUSE_DISENGAGED;
            }
            
            macSVGDocumentWindowController.creatingNewElement = NO;
            
            if ([newElementTagName isEqualToString:@"image"] == YES)
            {
                [macSVGDocumentWindowController reloadAllViews];

                self.mouseMode = MOUSE_DISENGAGED;

                //self.clickTarget = NULL;
                //self.svgXMLDOMSelectionManager.activeXMLElement = NULL;

                [macSVGDocumentWindowController setToolMode:toolModeArrowCursor];
            }
        }
    }
}

//==================================================================================
//	drawsWithEditCommands
//==================================================================================

// The path tool can be active without drawing. The Path Element Editor then makes its own Undo steps.
- (BOOL)drawsWithEditCommands
{
    switch (macSVGDocumentWindowController.currentToolMode)
    {
        case toolModeRect:
        case toolModeCircle:
        case toolModeEllipse:
        case toolModeText:
        case toolModeImage:
        case toolModeLine:
        case toolModePolyline:
        case toolModePolygon:
            return YES;
        case toolModePath:
            return (self.mouseMode != MOUSE_DISENGAGED) || self.isEndingPathDrawing;
        default:
            return NO;
    }
}

//==================================================================================
//	isMovingPoint
//==================================================================================

- (BOOL)isMovingPoint
{
    return self.isHoldingPoint && (mouseMoveCount > 0);
}

// The mouse button is down on a point, which may not have moved yet.
- (BOOL)isHoldingPoint
{
    return (macSVGDocumentWindowController.currentToolMode == toolModeCrosshairCursor) &&
            (self.mouseMode == MOUSE_DRAGGING);
}

//==================================================================================
//	keepHeldPointWhile:
//==================================================================================

// The changes of others also reload the editors, and the Path Element Editor then selects another point.
- (void)keepHeldPointWhile:(void (NS_NOESCAPE ^)(void))changes
{
    BOOL isHoldingPoint = self.isHoldingPoint;
    NSXMLElement * pathElement = self.svgPathEditor.selectedPathElement;
    NSUInteger segmentCount = self.svgPathEditor.pathSegmentsArray.count;
    NSInteger pathSegmentIndex = self.svgPathEditor.pathSegmentIndex;
    NSString * pathEditingKey = self.svgPathEditor.pathEditingKey;
    NSInteger polylinePointIndex = self.svgPolylineEditor.polylinePointIndex;
    NSXMLElement * polylineElement = self.svgPolylineEditor.selectedPolylineElement;
    NSUInteger pointCount = self.svgPolylineEditor.polylinePointsArray.count;
    
    changes();
    
    if (isHoldingPoint == NO || self.isHoldingPoint == NO)
    {
        return;
    }
    if (pathElement != nil && self.svgPathEditor.selectedPathElement == pathElement
            && self.svgPathEditor.pathSegmentsArray.count == segmentCount)
    {
        self.svgPathEditor.pathSegmentIndex = pathSegmentIndex;
        self.svgPathEditor.pathEditingKey = pathEditingKey;
    }
    if (polylineElement != nil && self.svgPolylineEditor.selectedPolylineElement == polylineElement
            && self.svgPolylineEditor.polylinePointsArray.count == pointCount)
    {
        self.svgPolylineEditor.polylinePointIndex = polylinePointIndex;
    }
}

//==================================================================================
//	updateDocumentWhileDrawing
//==================================================================================

// Makes the changes to the shape on the canvas in the document too. With edit commands, they belong to the
// Undo step that added the shape, or to the one for moving a point.
- (void)updateDocumentWhileDrawing
{
    if (self.isMovingPoint)
    {
        [self changeDocumentByDragWithActionName:@"Move Point" otherElement:nil];
    }
    else if ([self drawsWithEditCommands])
    {
        BOOL creatingNewElement = macSVGDocumentWindowController.creatingNewElement;
        macSVGDocumentWindowController.creatingNewElement = YES;
        [self changeDocumentByDragWithActionName:@"Draw" otherElement:nil];
        macSVGDocumentWindowController.creatingNewElement = creatingNewElement;
    }
}

//==================================================================================
//	changeDocumentByDragWithActionName:otherElement:
//==================================================================================

// A drag changes the selected elements on the canvas first. This makes the same changes in the document,
// and one Undo step for the whole drag. "otherElement" is one that changes too but is not selected.
- (void)changeDocumentByDragWithActionName:(NSString *)actionName otherElement:(NSDictionary *)otherElement
{
    NSArray * changedElements = self.svgXMLDOMSelectionManager.selectedElementsManager.selectedElementsArray;
    if (otherElement != nil)
    {
        changedElements = [changedElements arrayByAddingObject:otherElement];
    }
    [self changeDocumentByDragWithActionName:actionName elements:changedElements];
}

- (void)changeDocumentByDragWithActionName:(NSString *)actionName elements:(NSArray<NSDictionary *> *)changedElements
{
    NSMutableArray<MacSVGEditCommandList *> * commands = [NSMutableArray array];
    for (NSDictionary * elementDictionary in changedElements)
    {
        DOMElement * domElement = elementDictionary[@"domElement"];
        NSXMLElement * xmlElement = elementDictionary[@"xmlElement"];
        
        NSArray<NSString *> * names = @[@"x", @"y", @"width", @"height", @"cx", @"cy", @"r", @"rx", @"ry",
                @"x1", @"y1", @"x2", @"y2", @"points", @"d"];
        if (elementDictionary[@"movesByTransform"] != nil)
        {
            names = @[@"transform"];
        }
        for (NSString * name in names)
        {
            if ([domElement hasAttribute:name] == NO)
            {
                continue;
            }
            NSString * value = [domElement getAttribute:name];
            if ([value isEqualToString:[xmlElement attributeForName:name].stringValue] == NO)
            {
                [commands addObject:[[MacSVGEditCommandList alloc] initWithElement:xmlElement attribute:name value:value]];
            }
        }
    }

    if (commands.count > 0)
    {
        NSError * error = nil;
        MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
        MacSVGEditCommandList * allCommands = [[MacSVGEditCommandList alloc] initWithLists:commands];
        if ([macSVGDocument changeWithEditCommands:allCommands actionName:actionName gesture:self.dragGesture error:&error] == NO)
        {
            NSLog(@"%@ is not possible: %@", actionName, error);
            [macSVGDocument showUnchangedElementsOf:allCommands];   // the canvas shows the change already
        }
    }
}

//==================================================================================
//	dragHandleForImageUseElement:
//==================================================================================

// A <use> takes no size of its own for an image, so resizing one changes the <image>
// it shows.  Every <use> of that image changes size with it.
- (BOOL)dragHandleForImageUseElement:(DOMElement *)useDOMElement
{
    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
    NSXMLElement * useElement = [macSVGDocument xmlElementForMacsvgid:[useDOMElement getAttribute:@"macsvgid"]];
    NSXMLElement * imageElement = [macSVGDocument imageElementShownByUseElement:useElement];
    DOMElement * imageDOMElement = [macSVGDocumentWindowController.svgWebKitController
            domElementForMacsvgid:[imageElement attributeForName:@"macsvgid"].stringValue];
    if ((imageDOMElement == NULL) || (handle_orientation == NULL))
    {
        return NO;
    }

    float x = [useDOMElement getAttribute:@"x"].floatValue;
    float y = [useDOMElement getAttribute:@"y"].floatValue;
    float width = [imageDOMElement getAttribute:@"width"].floatValue;
    float height = [imageDOMElement getAttribute:@"height"].floatValue;
    float right = x + width;
    float bottom = y + height;

    NSPoint mouse = self.transformedCurrentMousePagePoint;
    NSString * side = handle_orientation.lowercaseString;

    if ([side hasSuffix:@"left"])
    {
        x = MIN(mouse.x, right);
        width = right - x;
    }
    if ([side hasSuffix:@"right"])
    {
        width = MAX(mouse.x - x, 0);
    }
    if ([side hasPrefix:@"top"])
    {
        y = MIN(mouse.y, bottom);
        height = bottom - y;
    }
    if ([side hasPrefix:@"bottom"])
    {
        height = MAX(mouse.y - y, 0);
    }

    [useDOMElement setAttribute:@"x" value:[self allocPxString:x]];
    [useDOMElement setAttribute:@"y" value:[self allocPxString:y]];

    for (NSString * name in @[@"width", @"height"])
    {
        NSString * value = [self allocPxString:([name isEqualToString:@"width"] ? width : height)];
        [imageDOMElement setAttribute:name value:value];
    }

    [self changeDocumentByDragWithActionName:@"Resize"
            otherElement:@{@"domElement": imageDOMElement, @"xmlElement": imageElement}];

    return YES;
}

//==================================================================================
//	dragHandleForDOMElement:
//==================================================================================

-(void) dragHandleForDOMElement:(DOMElement *)aDomElement
{
    //NSLog(@"dragHandleForDOMElement:%@", aDomElement);

    NSString * tagName = aDomElement.tagName;
    
    if ([tagName isEqualToString:@"use"] && [self dragHandleForImageUseElement:aDomElement])
    {
        return;
    }
    
    NSString * elementName = aDomElement.nodeName;
    if ((self.validElementsForTransformDictionary)[elementName] != NULL)
    {
        if (([tagName isEqualToString:@"rect"] == YES) ||
                ([tagName isEqualToString:@"image"] == YES) ||
                ([tagName isEqualToString:@"foreignObject"] == YES))
        
        {
            NSString * xString = [aDomElement getAttribute:@"x"];
            NSString * yString = [aDomElement getAttribute:@"y"];
            NSString * widthString = [aDomElement getAttribute:@"width"];
            NSString * heightString = [aDomElement getAttribute:@"height"];
            
            //NSPoint xyPoint = NSMakePoint(xString.floatValue, yString.floatValue);
            //NSPoint sizePoint = NSMakePoint(widthString.floatValue, heightString.floatValue);
            
            //NSPoint translatedXyPoint = [self transformPoint:xyPoint targetElement:aDomElement];
            //NSPoint translatedSizePoint = [self transformPoint:sizePoint targetElement:aDomElement];
            
            //NSString * translatedXString = [self allocPxString:translatedXyPoint.x];
            //NSString * translatedYString = [self allocPxString:translatedXyPoint.y];
            //NSString * translatedWidthString = [self allocPxString:translatedSizePoint.x];
            //NSString * translatedHeightString = [self allocPxString:translatedSizePoint.y];
            
            if ((xString != NULL) && (yString != NULL) &&
                    (widthString != NULL) && (heightString != NULL) &&
                    (handle_orientation != NULL))
            {
                // clicked in selection handle for rect, image or foreignObject element
                float x = xString.floatValue;
                float y = yString.floatValue;
                float width = widthString.floatValue;
                float height = heightString.floatValue;

                float deltaX = self.transformedCurrentMousePagePoint.x - x;
                float deltaY = self.transformedCurrentMousePagePoint.y - y;
                
                if ([handle_orientation isEqualToString:@"left"] == YES)
                {
                    float newX = self.transformedCurrentMousePagePoint.x;
                    
                    if (newX > (x + width))
                    {
                        newX = x + width;
                        width = 0;
                    }
                    
                    float newY = y;
                    float newWidth = width - deltaX;
                    float newHeight = height;
                    
                    if (newWidth < 0)
                    {
                        newWidth = 0;
                    }
                    if (newHeight < 0)
                    {
                        newHeight = 0;
                    }
                    
                    NSString * newXString = [self allocPxString:newX];
                    NSString * newYString = [self allocPxString:newY];
                    NSString * newWidthString = [self allocPxString:newWidth];
                    NSString * newHeightString = [self allocPxString:newHeight];
                    
                    [aDomElement setAttribute:@"x" value:newXString];
                    [aDomElement setAttribute:@"y" value:newYString];
                    [aDomElement setAttribute:@"width" value:newWidthString];
                    [aDomElement setAttribute:@"height" value:newHeightString];
                }
                else if ([handle_orientation isEqualToString:@"topLeft"] == YES)
                {
                    float newX = self.transformedCurrentMousePagePoint.x;
                    float newY = self.transformedCurrentMousePagePoint.y;

                    if (newX > (x + width))
                    {
                        newX = x + width;
                        width = 0;
                    }
                    if (newY > (y + height))
                    {
                        newY = y + height;
                        height = 0;
                    }
                    
                    float newWidth = width - deltaX;
                    float newHeight = height - deltaY;
                    
                    if (newWidth < 0)
                    {
                        newWidth = 0;
                    }
                    if (newHeight < 0)
                    {
                        newHeight = 0;
                    }
                    
                    NSString * newXString = [self allocPxString:newX];
                    NSString * newYString = [self allocPxString:newY];
                    NSString * newWidthString = [self allocPxString:newWidth];
                    NSString * newHeightString = [self allocPxString:newHeight];
                    
                    [aDomElement setAttribute:@"x" value:newXString];
                    [aDomElement setAttribute:@"y" value:newYString];
                    [aDomElement setAttribute:@"width" value:newWidthString];
                    [aDomElement setAttribute:@"height" value:newHeightString];
                }
                else if ([handle_orientation isEqualToString:@"top"] == YES)
                {
                    float newX = x;
                    float newY = self.transformedCurrentMousePagePoint.y;

                    if (newY > (y + height))
                    {
                        newY = y + height;
                        height = 0;
                    }
 
                    float newWidth = width;
                    float newHeight = height - deltaY;
                   
                    if (newWidth < 0)
                    {
                        newWidth = 0;
                    }
                    if (newHeight < 0)
                    {
                        newHeight = 0;
                    }
                    
                    NSString * newXString = [self allocPxString:newX];
                    NSString * newYString = [self allocPxString:newY];
                    NSString * newWidthString = [self allocPxString:newWidth];
                    NSString * newHeightString = [self allocPxString:newHeight];
                    
                    [aDomElement setAttribute:@"x" value:newXString];
                    [aDomElement setAttribute:@"y" value:newYString];
                    [aDomElement setAttribute:@"width" value:newWidthString];
                    [aDomElement setAttribute:@"height" value:newHeightString];
                }
                else if ([handle_orientation isEqualToString:@"topRight"] == YES)
                {
                    float newY = self.transformedCurrentMousePagePoint.y;
                    float newWidth = self.transformedCurrentMousePagePoint.x - x;
                    float newHeight = height - deltaY;

                    if (newWidth < 0)
                    {
                        newWidth = 0;
                    }
                    if (newHeight < 0)
                    {
                        newHeight = 0;
                    }
                    
                    NSString * newYString = [self allocPxString:newY];
                    NSString * newWidthString = [self allocPxString:newWidth];
                    NSString * newHeightString = [self allocPxString:newHeight];
                    
                    [aDomElement setAttribute:@"width" value:newWidthString];
                    [aDomElement setAttribute:@"y" value:newYString];
                    [aDomElement setAttribute:@"height" value:newHeightString];
                }
                else if ([handle_orientation isEqualToString:@"right"] == YES)
                {
                    float newWidth = self.transformedCurrentMousePagePoint.x - x;

                    if (newWidth < 0)
                    {
                        newWidth = 0;
                    }
                    
                    NSString * newWidthString = [self allocPxString:newWidth];
                    
                    [aDomElement setAttribute:@"width" value:newWidthString];
                }
                else if ([handle_orientation isEqualToString:@"bottomLeft"] == YES)
                {
                    float newX = self.transformedCurrentMousePagePoint.x;
                    float newWidth = width - deltaX;
                    float newHeight = self.transformedCurrentMousePagePoint.y - y;

                    if (newWidth < 0)
                    {
                        newWidth = 0;
                    }
                    if (newHeight < 0)
                    {
                        newHeight = 0;
                    }
                
                    NSString * newXString = [self allocPxString:newX];
                    NSString * newWidthString = [self allocPxString:newWidth];
                    NSString * newHeightString = [self allocPxString:newHeight];

                    [aDomElement setAttribute:@"x" value:newXString];
                    [aDomElement setAttribute:@"width" value:newWidthString];
                    [aDomElement setAttribute:@"height" value:newHeightString];
                }
                else if ([handle_orientation isEqualToString:@"bottom"] == YES)
                {
                    float newHeight = self.transformedCurrentMousePagePoint.y - y;

                    if (newHeight < 0)
                    {
                        newHeight = 0;
                    }
                
                    NSString * newHeightString = [self allocPxString:newHeight];

                    [aDomElement setAttribute:@"height" value:newHeightString];
                }
                else if ([handle_orientation isEqualToString:@"bottomRight"] == YES)
                {
                    float newWidth = self.transformedCurrentMousePagePoint.x - x;
                    float newHeight = self.transformedCurrentMousePagePoint.y - y;
                    
                    if (newWidth < 0)
                    {
                        newWidth = 0;
                    }
                    if (newHeight < 0)
                    {
                        newHeight = 0;
                    }
                
                    NSString * newWidthString = [self allocPxString:newWidth];
                    NSString * newHeightString = [self allocPxString:newHeight];

                    [aDomElement setAttribute:@"width" value:newWidthString];
                    [aDomElement setAttribute:@"height" value:newHeightString];
                }
            }
            
            [self changeDocumentByDragWithActionName:@"Resize" otherElement:nil];
        }
        else if ([tagName isEqualToString:@"circle"] == YES)
        {
            NSString * cxString = [aDomElement getAttribute:@"cx"];
            NSString * cyString = [aDomElement getAttribute:@"cy"];
            NSString * radiusString = [aDomElement getAttribute:@"r"];
                       
            if ((cxString != NULL) && (cyString != NULL) &&
                    (radiusString != NULL) && (handle_orientation != NULL))
            {
                float cx = cxString.floatValue;
                float cy = cyString.floatValue;

                if ([handle_orientation isEqualToString:@"top"] == YES) 
                {
                    float radius = cy - self.transformedCurrentMousePagePoint.y;
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"left"] == YES)
                {
                    float radius = cx - self.transformedCurrentMousePagePoint.x;
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"bottom"] == YES)
                {
                    float radius = self.transformedCurrentMousePagePoint.y - cy;
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"right"] == YES)
                {
                    float radius = self.transformedCurrentMousePagePoint.x - cx;
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"topLeft"] == YES)
                {
                    float xDelta = cx - self.transformedCurrentMousePagePoint.x;
                    float yDelta = cy - self.transformedCurrentMousePagePoint.y;
                    
                    float radius = xDelta;
                    if (fabs(yDelta) < fabs(xDelta))
                    {
                        radius = yDelta;
                    }
                    
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"topRight"] == YES)
                {
                    float xDelta = self.transformedCurrentMousePagePoint.x - cx;
                    float yDelta = cy - self.transformedCurrentMousePagePoint.y;
                    
                    float radius = xDelta;
                    if (fabs(yDelta) < fabs(xDelta))
                    {
                        radius = yDelta;
                    }
                    
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"bottomLeft"] == YES)
                {
                    float xDelta = cx - self.transformedCurrentMousePagePoint.x;
                    float yDelta = self.transformedCurrentMousePagePoint.y - cy;
                    
                    float radius = xDelta;
                    if (fabs(yDelta) < fabs(xDelta))
                    {
                        radius = yDelta;
                    }
                    
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"bottomRight"] == YES)
                {
                    float xDelta = self.transformedCurrentMousePagePoint.x - cx;
                    float yDelta = self.transformedCurrentMousePagePoint.y - cy;
                    
                    float radius = xDelta;
                    if (fabs(yDelta) < fabs(xDelta))
                    {
                        radius = yDelta;
                    }
                    
                    if (radius < 0)
                    {
                        radius = 0;
                    }
                    
                    NSString * newRadiusString = [self allocPxString:radius];
                    
                    [aDomElement setAttribute:@"r" value:newRadiusString];
                }
            }
            
            [self changeDocumentByDragWithActionName:@"Resize" otherElement:nil];
        }
        else if ([tagName isEqualToString:@"ellipse"] == YES)
        {
            NSString * cxString = [aDomElement getAttribute:@"cx"];
            NSString * cyString = [aDomElement getAttribute:@"cy"];
            NSString * rxString = [aDomElement getAttribute:@"rx"];
            NSString * ryString = [aDomElement getAttribute:@"ry"];
                       
            if ((cxString != NULL) && (cyString != NULL) &&
                    (rxString != NULL) && (ryString != NULL) && 
                    (handle_orientation != NULL))
            {
                float cx = cxString.floatValue;
                float cy = cyString.floatValue;

                if ([handle_orientation isEqualToString:@"left"] == YES) 
                {
                    NSString * newRadiusString = [self allocPxString:(cx - self.transformedCurrentMousePagePoint.x)];
                    
                    [aDomElement setAttribute:@"rx" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"top"] == YES)
                {
                    NSString * newRadiusString = [self allocPxString:(cy - self.transformedCurrentMousePagePoint.y)];
                    
                    [aDomElement setAttribute:@"ry" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"right"] == YES)
                {
                    NSString * newRadiusString = [self allocPxString:(self.transformedCurrentMousePagePoint.x - cx)];
                    
                    [aDomElement setAttribute:@"rx" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"bottom"] == YES)
                {
                    NSString * newRadiusString = [self allocPxString:(self.transformedCurrentMousePagePoint.y - cy)];
                    
                    [aDomElement setAttribute:@"ry" value:newRadiusString];
                }
                else if ([handle_orientation isEqualToString:@"topLeft"] == YES)
                {
                    float xDelta = cx - self.transformedCurrentMousePagePoint.x;
                    float yDelta = cy - self.transformedCurrentMousePagePoint.y;
                    
                    float radiusX = xDelta;
                    float radiusY = yDelta;
                    
                    if (radiusX < 0)
                    {
                        radiusX = 0;
                    }
                    if (radiusY < 0)
                    {
                        radiusY = 0;
                    }
                    
                    NSString * newRadiusXString = [self allocPxString:radiusX];
                    NSString * newRadiusYString = [self allocPxString:radiusY];
                    
                    [aDomElement setAttribute:@"rx" value:newRadiusXString];
                    [aDomElement setAttribute:@"ry" value:newRadiusYString];
                }
                else if ([handle_orientation isEqualToString:@"topRight"] == YES)
                {
                    float xDelta = self.transformedCurrentMousePagePoint.x - cx;
                    float yDelta = cy - self.transformedCurrentMousePagePoint.y;
                    
                    float radiusX = xDelta;
                    float radiusY = yDelta;
                    
                    if (radiusX < 0)
                    {
                        radiusX = 0;
                    }
                    if (radiusY < 0)
                    {
                        radiusY = 0;
                    }
                    
                    NSString * newRadiusXString = [self allocPxString:radiusX];
                    NSString * newRadiusYString = [self allocPxString:radiusY];
                    
                    [aDomElement setAttribute:@"rx" value:newRadiusXString];
                    [aDomElement setAttribute:@"ry" value:newRadiusYString];
                }
                else if ([handle_orientation isEqualToString:@"bottomLeft"] == YES)
                {
                    float xDelta = cx - self.transformedCurrentMousePagePoint.x;
                    float yDelta = self.transformedCurrentMousePagePoint.y - cy;
                    
                    float radiusX = xDelta;
                    float radiusY = yDelta;
                    
                    if (radiusX < 0)
                    {
                        radiusX = 0;
                    }
                    if (radiusY < 0)
                    {
                        radiusY = 0;
                    }
                    
                    NSString * newRadiusXString = [self allocPxString:radiusX];
                    NSString * newRadiusYString = [self allocPxString:radiusY];
                    
                    [aDomElement setAttribute:@"rx" value:newRadiusXString];
                    [aDomElement setAttribute:@"ry" value:newRadiusYString];
                }
                else if ([handle_orientation isEqualToString:@"bottomRight"] == YES)
                {
                    float xDelta = self.transformedCurrentMousePagePoint.x - cx;
                    float yDelta = self.transformedCurrentMousePagePoint.y - cy;
                    
                    float radiusX = xDelta;
                    float radiusY = yDelta;
                    
                    if (radiusX < 0)
                    {
                        radiusX = 0;
                    }
                    if (radiusY < 0)
                    {
                        radiusY = 0;
                    }
                    
                    NSString * newRadiusXString = [self allocPxString:radiusX];
                    NSString * newRadiusYString = [self allocPxString:radiusY];
                    
                    [aDomElement setAttribute:@"rx" value:newRadiusXString];
                    [aDomElement setAttribute:@"ry" value:newRadiusYString];
                }
            }
            
            [self changeDocumentByDragWithActionName:@"Resize" otherElement:nil];
        }
        else if ([tagName isEqualToString:@"line"] == YES)
        {
        }
        else if ([tagName isEqualToString:@"polyline"] == YES)
        {
        }
        else if ([tagName isEqualToString:@"polygon"] == YES)
        {
        }
        else if ([tagName isEqualToString:@"path"] == YES)
        {
        }
        else
        {
        }
    }
    
}

//==================================================================================
//	localDeltaForPageDelta:domElement:
//==================================================================================

// A mouse movement on the page, expressed in an element's own coordinates, which
// are affected by its transforms and those of its parent groups.
- (NSPoint)localDeltaForPageDelta:(NSPoint)pageDelta domElement:(DOMElement *)domElement
{
    CGAffineTransform ctm;
    
    if ([domElement getMacSVGCTM:&ctm] == NO)
    {
        return pageDelta;
    }
    
    double a = ctm.a;
    double b = ctm.b;
    double c = ctm.c;
    double d = ctm.d;
    double determinant = (a * d) - (b * c);
    
    if (fabs(determinant) < 1e-9)
    {
        return NSZeroPoint;     // the element is collapsed, no movement can be calculated
    }
    
    return NSMakePoint(((d * pageDelta.x) - (c * pageDelta.y)) / determinant,
            ((a * pageDelta.y) - (b * pageDelta.x)) / determinant);
}

//==================================================================================
//	handleMouseMoveEventForSelection:
//==================================================================================

-(void) handleMouseMoveEventForSelection:(DOMEvent *)event
{
    //NSLog(@"handleMouseMoveEventForSelection");

    // update the rectangles around the selected elements

    NSPoint pageDelta = NSMakePoint(self.currentMousePagePoint.x - self.previousMousePagePoint.x,
            self.currentMousePagePoint.y - self.previousMousePagePoint.y);
    if (NSEqualPoints(pageDelta, NSZeroPoint))
    {
        return;     // a click can have such events too, and must not change the document
    }

    [self moveSelectedElementsByPageDelta:pageDelta];
}

//==================================================================================
//	nudgeSelectedElementsByPageDelta:keyIsRepeating:
//==================================================================================

// Option and an arrow key. Holding the key down makes one Undo step.
- (void)nudgeSelectedElementsByPageDelta:(NSPoint)pageDelta keyIsRepeating:(BOOL)keyIsRepeating
{
    if ([macSVGDocumentWindowController refusesEditing])
    {
        return;
    }
    if (self.mouseMode != MOUSE_DISENGAGED)
    {
        return;     // a shape is being drawn or dragged
    }

    if ((keyIsRepeating == NO) || (self.nudgeGesture == nil))
    {
        self.nudgeGesture = [[NSObject alloc] init];
    }
    self.dragGesture = self.nudgeGesture;
    [self moveSelectedElementsByPageDelta:pageDelta];
}

//==================================================================================
//	coordinates:movedBy:
//==================================================================================

// Text can have a list of positions, one for each character
- (NSString *)coordinates:(NSString *)coordinatesString movedBy:(float)delta
{
    NSMutableCharacterSet * separators = [NSMutableCharacterSet whitespaceAndNewlineCharacterSet];
    [separators addCharactersInString:@","];
    
    NSMutableArray<NSString *> * coordinates = [NSMutableArray array];
    for (NSString * coordinate in [coordinatesString componentsSeparatedByCharactersInSet:separators])
    {
        if (coordinate.length > 0)
        {
            [coordinates addObject:[self allocPxString:[self floatFromString:coordinate] + delta]];
        }
    }
    
    return (coordinates.count > 0) ? [coordinates componentsJoinedByString:@" "] : [self allocPxString:delta];
}

//==================================================================================
//	elementsToMove
//==================================================================================

// The selected elements with all that is in them. The selection has the children of a group only when its rows in the
// outline are open, but a group always moves as a whole.
- (NSArray<NSDictionary *> *)elementsToMove
{
    NSArray<NSDictionary *> * selectedElements = [self.svgXMLDOMSelectionManager.selectedElementsManager.selectedElementsArray copy];
    NSHashTable * selectedXMLElements = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    for (NSDictionary * elementDictionary in selectedElements)
    {
        [selectedXMLElements addObject:elementDictionary[@"xmlElement"]];
    }

    NSMutableArray<NSDictionary *> * elementsToMove = [NSMutableArray array];
    for (NSDictionary * elementDictionary in selectedElements)
    {
        NSXMLElement * xmlElement = elementDictionary[@"xmlElement"];
        DOMElement * domElement = elementDictionary[@"domElement"];

        BOOL isInSelectedElement = NO;
        for (NSXMLNode * ancestor = xmlElement.parent; (ancestor != nil) && (isInSelectedElement == NO); ancestor = ancestor.parent)
        {
            isInSelectedElement = [selectedXMLElements containsObject:ancestor];
        }
        if (isInSelectedElement)
        {
            continue;       // comes with the outer element
        }

        if ([xmlElement.localName isEqualToString:@"g"] && [self hasAnimatedGeometryIn:xmlElement])
        {
            [elementsToMove addObject:@{@"xmlElement": xmlElement, @"domElement": domElement, @"movesByTransform": @YES}];
            continue;
        }

        [elementsToMove addObject:elementDictionary];
        if (xmlElement.childCount > 0)
        {
            NSMutableDictionary<NSString *, DOMElement *> * domElements = [NSMutableDictionary dictionary];
            [self addDOMElementsIn:domElement toDictionary:domElements];
            [self addElementsIn:xmlElement domElements:domElements isInDefs:[xmlElement.localName isEqualToString:@"defs"]
                    toArray:elementsToMove];
        }
    }
    return elementsToMove;
}

// An animation has its own positions, such as the center that something turns around. New coordinates for the shapes
// would not change these, so a group with such an animation inside gets a transform.
- (BOOL)hasAnimatedGeometryIn:(NSXMLElement *)groupElement
{
    NSSet<NSString *> * geometry = [NSSet setWithArray:@[@"x", @"y", @"cx", @"cy", @"x1", @"y1", @"x2", @"y2", @"points", @"d"]];
    for (NSXMLNode * node in groupElement.children)
    {
        if (node.kind != NSXMLElementKind)
        {
            continue;
        }
        for (NSXMLNode * child in node.children)
        {
            if (child.kind != NSXMLElementKind)
            {
                continue;
            }
            NSString * name = child.localName;
            if ([name isEqualToString:@"animateTransform"] || [name isEqualToString:@"animateMotion"])
            {
                return YES;
            }
            NSString * attributeName = [(NSXMLElement *)child attributeForName:@"attributeName"].stringValue;
            if (([name isEqualToString:@"animate"] || [name isEqualToString:@"set"]) && (attributeName != nil) &&
                    [geometry containsObject:attributeName])
            {
                return YES;
            }
        }
        if ([self hasAnimatedGeometryIn:(NSXMLElement *)node])
        {
            return YES;
        }
    }
    return NO;
}

- (void)addDOMElementsIn:(DOMElement *)parentElement toDictionary:(NSMutableDictionary<NSString *, DOMElement *> *)domElements
{
    for (DOMNode * node = parentElement.firstChild; node != nil; node = node.nextSibling)
    {
        if ([node isKindOfClass:[DOMElement class]])
        {
            NSString * macsvgid = [(DOMElement *)node getAttribute:@"macsvgid"];
            if (macsvgid.length > 0)
            {
                domElements[macsvgid] = (DOMElement *)node;
            }
            [self addDOMElementsIn:(DOMElement *)node toDictionary:domElements];
        }
    }
}

// Not what is only drawn by way of another element, which moves itself: a marker, a pattern, or the original of a copy.
// A clip path or mask has to move with the elements that use it, and so does the path under a text.
- (void)addElementsIn:(NSXMLElement *)parentElement domElements:(NSDictionary<NSString *, DOMElement *> *)domElements
        isInDefs:(BOOL)isInDefs toArray:(NSMutableArray<NSDictionary *> *)elements
{
    for (NSXMLNode * node in parentElement.children)
    {
        if (node.kind != NSXMLElementKind)
        {
            continue;
        }
        NSXMLElement * xmlElement = (NSXMLElement *)node;
        NSString * name = xmlElement.localName;
        NSString * macsvgid = [xmlElement attributeForName:@"macsvgid"].stringValue;
        DOMElement * domElement = (macsvgid != nil) ? domElements[macsvgid] : nil;

        if ((domElement == nil) || [@[@"marker", @"pattern", @"symbol", @"foreignObject"] containsObject:name])
        {
            if ((domElement != nil) && (isInDefs == NO) && [name isEqualToString:@"foreignObject"])
            {
                [elements addObject:@{@"xmlElement": xmlElement, @"domElement": domElement}];
            }
            continue;
        }

        BOOL isClip = [name isEqualToString:@"clipPath"];
        if (isClip || [name isEqualToString:@"mask"])
        {
            NSString * units = [xmlElement attributeForName:(isClip ? @"clipPathUnits" : @"maskContentUnits")].stringValue;
            if ([units isEqualToString:@"objectBoundingBox"] == NO)
            {
                [self addElementsIn:xmlElement domElements:domElements isInDefs:NO toArray:elements];
            }
            continue;
        }

        BOOL isDefs = isInDefs || [name isEqualToString:@"defs"];
        if ((isDefs == NO) || ([name isEqualToString:@"path"] && [self isPathUnderText:domElement]))
        {
            [elements addObject:@{@"xmlElement": xmlElement, @"domElement": domElement}];
        }
        [self addElementsIn:xmlElement domElements:domElements isInDefs:isDefs toArray:elements];
    }
}

- (BOOL)isPathUnderText:(DOMElement *)pathElement
{
    NSString * elementID = [pathElement getAttribute:@"id"];
    if (elementID.length == 0)
    {
        return NO;
    }
    DOMNodeList * textPaths = [pathElement.ownerDocument getElementsByTagName:@"textPath"];
    for (unsigned i = 0; i < textPaths.length; i++)
    {
        if ([[self referenceOfElement:(DOMElement *)[textPaths item:i]] isEqualToString:elementID])
        {
            return YES;
        }
    }
    return NO;
}

//==================================================================================
//	referenceOfElement:
//==================================================================================

// The id in the href of a <use> or <textPath>, or nil
- (NSString *)referenceOfElement:(DOMElement *)domElement
{
    NSString * reference = [domElement getAttribute:@"href"];
    if (reference.length == 0)
    {
        reference = [domElement getAttributeNS:@"http://www.w3.org/1999/xlink" localName:@"href"];
    }
    return [reference hasPrefix:@"#"] ? [reference substringFromIndex:1] : nil;
}

//==================================================================================
//	moveSelectedElementsByPageDelta:
//==================================================================================

- (void)moveSelectedElementsByPageDelta:(NSPoint)pageDelta
{
    // update the positions of the selected SVG elements
    NSArray<NSDictionary *> * elementsToMove = [self elementsToMove];

    // the elements that have an id, for copies and text on a path that move together with their original
    NSMutableDictionary<NSString *, DOMElement *> * movingElements = [NSMutableDictionary dictionary];
    for (NSDictionary * elementDictionary in elementsToMove)
    {
        DOMElement * domElement = elementDictionary[@"domElement"];
        NSString * elementID = [domElement getAttribute:@"id"];
        if (elementID.length > 0)
        {
            movingElements[elementID] = domElement;
        }
    }
    
    for (NSDictionary * elementDictionary in elementsToMove)
    {
        DOMElement * aSvgElement = elementDictionary[@"domElement"];

        if (elementDictionary[@"movesByTransform"] != nil)
        {
            [self moveGroupByTransform:aSvgElement byPageDelta:pageDelta];
            continue;
        }

        // a part of a text can have its own position
        if ([aSvgElement.tagName isEqualToString:@"tspan"])
        {
            [self moveTextPart:aSvgElement byPageDelta:pageDelta];
            continue;
        }

        NSString * tagName = aSvgElement.tagName;
        
        NSString * elementName = aSvgElement.nodeName;
        if ((self.validElementsForTransformDictionary)[elementName] != NULL)
        {
            DOMElement * locatableElement = (id)aSvgElement;
            
            // each element moves in its own coordinate system
            NSPoint localDelta = [self localDeltaForPageDelta:pageDelta domElement:aSvgElement];
            float deltaX = localDelta.x;
            float deltaY = localDelta.y;

            if ([tagName isEqualToString:@"use"])
            {
                // the original takes its copies along
                NSString * reference = [self referenceOfElement:aSvgElement];
                DOMElement * original = (reference != nil) ? movingElements[reference] : nil;
                if (original != nil)
                {
                    NSPoint originalDelta = [self localDeltaForPageDelta:pageDelta domElement:original.parentElement];
                    deltaX -= originalDelta.x;
                    deltaY -= originalDelta.y;
                    if (hypot(deltaX, deltaY) < 1e-4)
                    {
                        continue;
                    }
                }
            }
            else if ([tagName isEqualToString:@"text"])
            {
                DOMNodeList * textPaths = [aSvgElement getElementsByTagName:@"textPath"];
                NSString * reference = (textPaths.length > 0) ? [self referenceOfElement:(DOMElement *)[textPaths item:0]] : nil;
                if ((reference != nil) && (movingElements[reference] != nil))
                {
                    continue;       // moves with its path
                }
            }
                        
            NSString * coordinateType = @"xy";

            if ([tagName isEqualToString:@"g"] == YES)
            {
                coordinateType = @"none";       // don't apply x,y attributes to groups
            }
            else if ([tagName isEqualToString:@"circle"] == YES)
            {
                coordinateType = @"cxcy";
            }
            else if ([tagName isEqualToString:@"ellipse"] == YES)
            {
                coordinateType = @"cxcy";
            }
            else if ([tagName isEqualToString:@"line"] == YES)
            {
                coordinateType = @"xyxy";
            }
            else if ([tagName isEqualToString:@"polyline"] == YES)
            {
                coordinateType = @"xyxyxy";     // not the best description, but it will do for now
            }
            else if ([tagName isEqualToString:@"polygon"] == YES)
            {
                coordinateType = @"xyxyxy";
            }
            else if ([tagName isEqualToString:@"path"] == YES)
            {
                coordinateType = @"d";
            }
            
            if ([coordinateType isEqualToString:@"xy"] == YES)
            {
                NSString * xString = [locatableElement getAttribute:@"x"];
                NSString * yString = [locatableElement getAttribute:@"y"];
                
                if ((xString != NULL) && (yString != NULL))
                {
                    NSString * newXString = [self coordinates:xString movedBy:deltaX];
                    NSString * newYString = [self coordinates:yString movedBy:deltaY];
                    
                    [locatableElement setAttribute:@"x" value:newXString];
                    [locatableElement setAttribute:@"y" value:newYString];
                }
            }
            else if ([coordinateType isEqualToString:@"cxcy"] == YES)
            {
                NSString * xString = [locatableElement getAttribute:@"cx"];
                NSString * yString = [locatableElement getAttribute:@"cy"];

                if ((xString != NULL) && (yString != NULL))
                {
                    float cx = [self floatFromString:xString] + deltaX;
                    float cy = [self floatFromString:yString] + deltaY;
                    
                    NSString * newXString = [self allocPxString:cx];
                    NSString * newYString = [self allocPxString:cy];
                    
                    [locatableElement setAttribute:@"cx" value:newXString];
                    [locatableElement setAttribute:@"cy" value:newYString];
                }
            }
            else if ([coordinateType isEqualToString:@"xyxy"] == YES)
            {
                NSString * x1String = [locatableElement getAttribute:@"x1"];
                NSString * y1String = [locatableElement getAttribute:@"y1"];
                NSString * x2String = [locatableElement getAttribute:@"x2"];
                NSString * y2String = [locatableElement getAttribute:@"y2"];

                if ((x1String != NULL) && (y1String != NULL) && (x2String != NULL) && (y2String != NULL))
                {
                    float x1 = [self floatFromString:x1String] + deltaX;
                    float y1 = [self floatFromString:y1String] + deltaY;
                    float x2 = [self floatFromString:x2String] + deltaX;
                    float y2 = [self floatFromString:y2String] + deltaY;
                    
                    NSString * newX1String = [self allocPxString:x1];
                    NSString * newY1String = [self allocPxString:y1];
                    NSString * newX2String = [self allocPxString:x2];
                    NSString * newY2String = [self allocPxString:y2];
                    
                    [locatableElement setAttribute:@"x1" value:newX1String];
                    [locatableElement setAttribute:@"y1" value:newY1String];
                    [locatableElement setAttribute:@"x2" value:newX2String];
                    [locatableElement setAttribute:@"y2" value:newY2String];
                }
            }
            else if ([coordinateType isEqualToString:@"xyxyxy"] == YES)     // it is a polyline or polygon, see above
            {
                [self offsetPolyline:locatableElement deltaX:deltaX deltaY:deltaY];
            }
            else if ([coordinateType isEqualToString:@"d"] == YES)
            {
                [self.svgPathEditor offsetPath:locatableElement deltaX:deltaX deltaY:deltaY];
            }
            else if ([coordinateType isEqualToString:@"none"] == YES)
            {
            }
            else
            {
                NSLog(@"unknown coordinate type");
            }
        }
    }

    [self changeDocumentByDragWithActionName:@"Move" elements:elementsToMove];
}

// Changes the translate() that the transform begins with, or adds one
- (void)moveGroupByTransform:(DOMElement *)groupElement byPageDelta:(NSPoint)pageDelta
{
    NSPoint offset = [self localDeltaForPageDelta:pageDelta domElement:groupElement.parentElement];
    NSString * transform = [groupElement hasAttribute:@"transform"] ? [groupElement getAttribute:@"transform"] : @"";

    NSString * number = @"([-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?)";
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:[NSString stringWithFormat:
            @"^\\s*translate\\s*\\(\\s*%@(?:(?:\\s*,\\s*|\\s+|(?=[-+]))%@)?\\s*\\)\\s*,?\\s*", number, number] options:0 error:NULL];
    NSTextCheckingResult * match = [expression firstMatchInString:transform options:0 range:NSMakeRange(0, transform.length)];
    if (match != nil)
    {
        NSRange yRange = [match rangeAtIndex:2];
        offset.x += [transform substringWithRange:[match rangeAtIndex:1]].doubleValue;
        offset.y += (yRange.location != NSNotFound) ? [transform substringWithRange:yRange].doubleValue : 0;
        transform = [transform substringFromIndex:NSMaxRange(match.range)];
    }

    NSString * translate = [NSString stringWithFormat:@"translate(%@,%@)", [self allocFloatString:offset.x], [self allocFloatString:offset.y]];
    [groupElement setAttribute:@"transform" value:(transform.length > 0) ?
            [NSString stringWithFormat:@"%@ %@", translate, transform] : translate];
}

- (void)moveTextPart:(DOMElement *)textPart byPageDelta:(NSPoint)pageDelta
{
    DOMElement * textElement = textPart;
    while ((textElement != nil) && ([textElement.tagName isEqualToString:@"text"] == NO))
    {
        textElement = textElement.parentElement;
    }
    if (textElement == nil)
    {
        return;
    }
    NSPoint localDelta = [self localDeltaForPageDelta:pageDelta domElement:textElement];
    if ([textPart hasAttribute:@"x"])
    {
        [textPart setAttribute:@"x" value:[self coordinates:[textPart getAttribute:@"x"] movedBy:localDelta.x]];
    }
    if ([textPart hasAttribute:@"y"])
    {
        [textPart setAttribute:@"y" value:[self coordinates:[textPart getAttribute:@"y"] movedBy:localDelta.y]];
    }
}

//==================================================================================
//	handleMouseMoveEventForDrawingTool:
//==================================================================================

-(void) handleMouseMoveEventForDrawingTool:(DOMEvent *)event
{
    // handle drag events for drawing tools

    // find the element we are drawing
    NSString * tagName = NULL;

    DOMElement * updateDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];

    //DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
    //[self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:updateDOMElement];

    if (updateDOMElement != NULL)
    {
        // update the element, projected to current mouse position
        
        tagName = updateDOMElement.tagName;

        float deltaX = self.transformedCurrentMousePagePoint.x - self.transformedClickMousePagePoint.x;
        float deltaY = self.transformedCurrentMousePagePoint.y - self.transformedClickMousePagePoint.y;

        NSRect objectRect = NSMakeRect(self.transformedClickMousePagePoint.x, self.transformedClickMousePagePoint.y,
                fabs(deltaX), fabs(deltaY));
        
        if (deltaX < 0)
        {
            objectRect.origin.x = self.transformedCurrentMousePagePoint.x;
        }
        if (deltaY < 0)
        {
            objectRect.origin.y = self.transformedCurrentMousePagePoint.y;
        }

        
        NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;

        switch (currentToolMode) 
        {
            case toolModeRect:
            {
                NSString * xString = [self allocPxString:objectRect.origin.x];
                NSString * yString = [self allocPxString:objectRect.origin.y];
                NSString * widthString = [self allocPxString:objectRect.size.width];
                NSString * heightString = [self allocPxString:objectRect.size.height];
                
                [updateDOMElement setAttribute:@"x" value:xString];
                [updateDOMElement setAttribute:@"y" value:yString];
                [updateDOMElement setAttribute:@"width" value:widthString];
                [updateDOMElement setAttribute:@"height" value:heightString];
                break;
            }
            case toolModeCircle:
            {
                float distance = fabs(deltaX);
                if (fabs(deltaY) < distance)
                {
                    distance = fabs(deltaY);
                }
                
                float cx = self.transformedClickMousePagePoint.x;
                float cy = self.transformedClickMousePagePoint.y;
                
                NSString * cxString = [self allocPxString:cx];
                NSString * cyString = [self allocPxString:cy];
                NSString * rString = [self allocPxString:distance];
                
                [updateDOMElement setAttribute:@"cx" value:cxString];
                [updateDOMElement setAttribute:@"cy" value:cyString];
                [updateDOMElement setAttribute:@"r" value:rString];
                
                objectRect.origin.x = self.transformedClickMousePagePoint.x - distance;
                objectRect.origin.y = self.transformedClickMousePagePoint.y - distance;
                objectRect.size.width = distance * 2.0f;
                objectRect.size.height = distance * 2.0f;
                break;
            }
            case toolModeEllipse:
            {
                float cx = self.transformedClickMousePagePoint.x;
                float cy = self.transformedClickMousePagePoint.y;
                
                NSString * cxString = [self allocPxString:cx];
                NSString * cyString = [self allocPxString:cy];
                NSString * rxString = [self allocPxString:fabs(deltaX)];
                NSString * ryString = [self allocPxString:fabs(deltaY)];
                
                [updateDOMElement setAttribute:@"cx" value:cxString];
                [updateDOMElement setAttribute:@"cy" value:cyString];
                [updateDOMElement setAttribute:@"rx" value:rxString];
                [updateDOMElement setAttribute:@"ry" value:ryString];
                
                objectRect.origin.x = self.transformedClickMousePagePoint.x - fabs(deltaX);
                objectRect.origin.y = self.transformedClickMousePagePoint.y - fabs(deltaY);
                objectRect.size.width = fabs(deltaX) * 2.0f;
                objectRect.size.height = fabs(deltaY) * 2.0f;
                break;
            }
            case toolModeText:
             {
                NSString * xString = [self allocPxString:self.transformedCurrentMousePagePoint.x];
                NSString * yString = [self allocPxString:self.transformedCurrentMousePagePoint.y];
                
                [updateDOMElement setAttribute:@"x" value:xString];
                [updateDOMElement setAttribute:@"y" value:yString];
                break;
            }
           case toolModeImage:
            {
                break;
            }
            case toolModeLine:
            {
                NSString * x2String = [self allocPxString:self.transformedCurrentMousePagePoint.x];
                NSString * y2String = [self allocPxString:self.transformedCurrentMousePagePoint.y];
                
                [updateDOMElement setAttribute:@"x2" value:x2String];
                [updateDOMElement setAttribute:@"y2" value:y2String];

                break;
            }
            case toolModePolyline:
            case toolModePolygon:
            {
                break;
            }
            case toolModePath:
            {
                [self.svgPathEditor modifyPath];
                break;
            }
            default:
            {
                NSLog(@"handleMouseMoveEventForDrawingTool - undefined tool mode");
                break;
            }
        }
        
        // find the selection rectangles
        DOMElement * selectedRectElement = NULL;
        
        DOMElement * selectedRectsGroup = [domSelectionControlsManager
                getMacsvgTopGroupChildByID:@"_macsvg_selectedRectsGroup" createIfNew:NO];
        
        int selectedRectsCount = selectedRectsGroup.childElementCount;
        if (selectedRectsCount == 1)
        {
            DOMNode * selectedRectNode = [selectedRectsGroup.childNodes item:0];
            selectedRectElement = (id)selectedRectNode;

            MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
            WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];
            NSRect selectionRect = NSMakeRect(objectRect.origin.x, objectRect.origin.y, objectRect.size.width, objectRect.size.height);
            [webKitInterface setRect:selectionRect forElement:selectedRectElement];
        }
        
        [self updateDocumentWhileDrawing];
    }

}

//==================================================================================
//	handleMouseMoveEventForCrosshairCursor:
//==================================================================================

-(void) handleMouseMoveEventForCrosshairCursor:(DOMEvent *)event
{
    // handle drag events for crosshair cursor tool
    // find the selection rectangle
    DOMElement * selectedRectElement = NULL;
    
    DOMElement * selectedRectsGroup = [domSelectionControlsManager
            getMacsvgTopGroupChildByID:@"_macsvg_selectedRectsGroup" createIfNew:NO];
    
    int selectedRectsCount = selectedRectsGroup.childElementCount;
    if (selectedRectsCount == 1)
    {
        DOMNode * selectedRectNode = [selectedRectsGroup.childNodes item:0];
        selectedRectElement = (id)selectedRectNode;
    }
    
    NSString * tagName = NULL;
    DOMElement * movingDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
    if (movingDOMElement != NULL)
    {
        // update the element, projected to current mouse position
        
        tagName = movingDOMElement.tagName;
        
        if ([tagName isEqualToString:@"path"]  == YES)
        {
            [self.svgPathEditor editPath];
        }
        else if ([tagName isEqualToString:@"polyline"]  == YES)
        {
            [self.svgPolylineEditor editPolyline];
        }
        else if ([tagName isEqualToString:@"polygon"]  == YES)
        {
            [self.svgPolylineEditor editPolyline];
        }
        else if ([tagName isEqualToString:@"line"]  == YES)
        {
            [self.svgLineEditor editLine];
        }
        
        [self.svgXMLDOMSelectionManager.selectedElementsManager removeAllElements];
        [domSelectionControlsManager removeDOMSelectionRectsAndHandles];
        
        NSXMLElement * movingXMLElement = (self.svgXMLDOMSelectionManager).activeXMLElement;

        [self.svgXMLDOMSelectionManager.selectedElementsManager
                addElementDictionaryWithXMLElement:movingXMLElement domElement:movingDOMElement];
    }
}
      
//==================================================================================
//	handleMouseMoveEvent:
//==================================================================================

-(void) handleMouseMoveEvent:(DOMEvent *)event
{
    // handle dragging events
    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;

    DOMElement * targetElement = [self.svgXMLDOMSelectionManager activeDOMElement];
    
    DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
    
    [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:targetElement];

    [event preventDefault];
    [event stopPropagation];

    if (macSVGDocumentWindowController.editorState.isViewOnly)
    {
        return;
    }

    if ([self refusesToDragLockedElement])
    {
        return;
    }

    mouseMoveCount++;

    NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;
    
    NSString * idAttribute = [targetElement getAttribute:@"id"];
    #pragma unused(idAttribute)

    if (selectionHandleClicked == YES)
    {
        [self dragHandleForDOMElement:targetElement];
    }
    else
    {
        NSXMLElement * targetXMLElement = NULL;
        
        if (self.svgXMLDOMSelectionManager.activeXMLElement != NULL)
        {
            targetXMLElement = self.svgXMLDOMSelectionManager.activeXMLElement;
        }
        else
        {
            NSString * macsvgid = [targetElement getAttribute:@"macsvgid"];
            targetXMLElement = [macSVGDocument xmlElementForMacsvgid:macsvgid];
            self.svgXMLDOMSelectionManager.activeXMLElement = targetXMLElement;
        }

        switch (currentToolMode) 
        {
            case toolModeNone:
                break;
            case toolModeArrowCursor:
            {
                [self handleMouseMoveEventForSelection:event];
                break;
            }
            case toolModeCrosshairCursor:
            {
                [self handleMouseMoveEventForCrosshairCursor:event];
                break;
            }
            case toolModeRect:
            case toolModeCircle:
            case toolModeEllipse:
            case toolModeText:
            case toolModeImage:
            case toolModeLine:
            case toolModePolyline:
            case toolModePolygon:
            case toolModePath:
            {
                [self handleMouseMoveEventForDrawingTool:event];
                break;
            }
            default:
            break;
        }
    }
}



//==================================================================================
//	buildPolylinePointsArrayWithPointsString:
//==================================================================================

#define kSeparatorMode 0
#define kXValueMode 1
#define kYValueMode 1

- (NSMutableArray *)buildPolylinePointsArrayWithPointsString:(NSString *)aPointsString
{
    NSMutableArray * newPolylinePointsArray = [NSMutableArray array];

    NSCharacterSet * whitespaceSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];

    NSString * pointsString = [aPointsString stringByTrimmingCharactersInSet:whitespaceSet];
    pointsString = [pointsString stringByReplacingOccurrencesOfString:@"," withString:@" "];
    pointsString = [pointsString stringByReplacingOccurrencesOfString:@";" withString:@" "];
    
    while ([pointsString rangeOfString:@"  "].location != NSNotFound)
    {
        pointsString = [pointsString stringByReplacingOccurrencesOfString:@"  " withString:@" "];
    }
    
    NSCharacterSet * whitespaceCharacterSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    
    NSArray * valuesArray = [pointsString componentsSeparatedByCharactersInSet:whitespaceCharacterSet];
    
    NSInteger valuesArrayCount = valuesArray.count;
    
    if (valuesArrayCount %2 == 0)
    {
        for (NSInteger i = 0; i < valuesArrayCount; i += 2)
        {
            NSString * xString = valuesArray[i];
            NSString * yString = valuesArray[i + 1];
            
            NSMutableDictionary * polylinePointDictionary = [NSMutableDictionary dictionary];
            polylinePointDictionary[@"x"] = xString;
            polylinePointDictionary[@"y"] = yString;
            
            [newPolylinePointsArray addObject:polylinePointDictionary];
        }
    }
    
    return newPolylinePointsArray;
}


//==================================================================================
//	handleMouseHoverEvent:
//==================================================================================

-(void) handleMouseHoverEvent:(DOMEvent *)event
{
    // handle dragging events
    DOMElement * targetElement = [self.svgXMLDOMSelectionManager activeDOMElement];
    if (targetElement != NULL)
    {
        DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
        
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:targetElement];

        [event preventDefault];
        [event stopPropagation];

        NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;

        switch (currentToolMode) 
        {
            case toolModeNone:
            case toolModeArrowCursor:
            case toolModeCrosshairCursor:
            case toolModeRect:
            case toolModeCircle:
            case toolModeEllipse:
            case toolModeText:
            case toolModeImage:
            case toolModeLine:
            {
                break;
            }
            case toolModePolyline:
            case toolModePolygon:
            {
                [self.svgPolylineEditor handleMouseHoverEventForPolyline:event];
                break;
            }
            case toolModePath:
            {
                [self.svgPathEditor handleMouseHoverEventForPath:event];
                break;
            }
            default:
            break;
        }
    }
    else
    {
        NSLog(@"DOMMouseEventsController handleMouseHoverEvent - activeDOMElement is NULL");
    }
}

//==================================================================================
//	handleMouseIdleEvent:
//==================================================================================

-(void) handleMouseIdleEvent:(DOMEvent *)event
{
    // handle dragging events
    //NSString * eventType = event.type;

    DOMNode * targetNode = event.target;
    DOMElement * targetElement = (DOMElement *)targetNode;

    DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
    
    [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:targetElement];

    [event preventDefault];
    [event stopPropagation];

    NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;

    switch (currentToolMode) 
    {
        case toolModeNone:
        case toolModeArrowCursor:
        case toolModeCrosshairCursor:
        case toolModeRect:
        case toolModeCircle:
        case toolModeEllipse:
        case toolModeText:
        case toolModeImage:
        case toolModeLine:
        case toolModePolyline:
        case toolModePolygon:
        case toolModePath:
        {
            break;
        }
        default:
        break;
    }
}

//==================================================================================
//	handleViewToolEvent:
//==================================================================================

// Mouse handling for the magnifier and hand tools. These tools change the view only,
// so they never select, create or edit elements.
//
// Magnifier: click to zoom in, Option-click to zoom out.
// Hand: drag to scroll the drawing.

- (void)handleViewToolEvent:(DOMEvent *)event
{
    NSString * eventType = event.type;
    
    if (([eventType isEqualToString:@"mousedown"] == NO) &&
            ([eventType isEqualToString:@"mousemove"] == NO) &&
            ([eventType isEqualToString:@"mouseup"] == NO))
    {
        return;
    }
    
    DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
    NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;
    
    NSPoint clientPoint = NSMakePoint(mouseEvent.clientX, mouseEvent.clientY);

    NSScrollView * webScrollView = [[[[svgWebView mainFrame] frameView] documentView] enclosingScrollView];
    NSClipView * clipView = webScrollView.contentView;

    if ([eventType isEqualToString:@"mousedown"] == YES)
    {
        if (mouseEvent.button != 0)
        {
            return;
        }
        
        [event preventDefault];
        [event stopPropagation];

        self.mouseMode = MOUSE_DRAGGING;
        viewToolStartClientPoint = clientPoint;
        viewToolStartScrollOrigin = clipView.bounds.origin;
        viewToolDidDrag = NO;
        
        if (currentToolMode == toolModeHand)
        {
            [macSVGDocumentWindowController setWebViewCursorNamed:@"grabbing"];
        }
    }
    else if ([eventType isEqualToString:@"mousemove"] == YES)
    {
        if ((self.mouseMode == MOUSE_DRAGGING) && (currentToolMode == toolModeHand))
        {
            [event preventDefault];
            [event stopPropagation];

            CGFloat deltaX = clientPoint.x - viewToolStartClientPoint.x;
            CGFloat deltaY = clientPoint.y - viewToolStartClientPoint.y;
            
            if ((fabs(deltaX) > 1.0f) || (fabs(deltaY) > 1.0f))
            {
                viewToolDidDrag = YES;
            }
            
            NSPoint newOrigin = NSMakePoint(viewToolStartScrollOrigin.x - deltaX,
                    viewToolStartScrollOrigin.y - deltaY);
            
            NSRect proposedBounds = clipView.bounds;
            proposedBounds.origin = newOrigin;
            newOrigin = [clipView constrainBoundsRect:proposedBounds].origin;
            
            [clipView scrollToPoint:newOrigin];
            [webScrollView reflectScrolledClipView:clipView];
        }
    }
    else if ([eventType isEqualToString:@"mouseup"] == YES)
    {
        if (self.mouseMode != MOUSE_DRAGGING)
        {
            return;
        }

        [event preventDefault];
        [event stopPropagation];

        self.mouseMode = MOUSE_DISENGAGED;
        
        if (currentToolMode == toolModeMagnifier)
        {
            CGFloat scaleFactor = (mouseEvent.altKey == YES) ? 0.5f : 2.0f;
            [macSVGDocumentWindowController zoomByFactor:scaleFactor aroundViewportPoint:clientPoint];
        }
        else if (currentToolMode == toolModeHand)
        {
            [macSVGDocumentWindowController setWebViewCursorNamed:@"grab"];
        }
    }
}

//==================================================================================
//	freehandPathStringForPoints:
//==================================================================================

// Douglas-Peucker simplification (iterative), then Catmull-Rom to cubic Bezier segments
- (NSString *)freehandPathStringForPoints:(NSArray *)points tolerance:(CGFloat)tolerance
{
    NSUInteger count = points.count;
    if (count < 2)
    {
        return NULL;
    }
    
    BOOL * keep = calloc(count, sizeof(BOOL));
    keep[0] = YES;
    keep[count - 1] = YES;
    
    NSMutableArray * rangeStack = [NSMutableArray arrayWithObject:@[@0, @(count - 1)]];
    while (rangeStack.count > 0)
    {
        NSArray * range = rangeStack.lastObject;
        [rangeStack removeLastObject];
        NSUInteger first = [range[0] unsignedIntegerValue];
        NSUInteger last = [range[1] unsignedIntegerValue];
        if (last <= first + 1)
        {
            continue;
        }
        
        NSPoint a = [points[first] pointValue];
        NSPoint b = [points[last] pointValue];
        CGFloat dx = b.x - a.x;
        CGFloat dy = b.y - a.y;
        CGFloat length = sqrt((dx * dx) + (dy * dy));
        
        CGFloat maxDistance = 0.0f;
        NSUInteger maxIndex = first;
        for (NSUInteger i = first + 1; i < last; i++)
        {
            NSPoint p = [points[i] pointValue];
            CGFloat distance;
            if (length < 0.0001f)
            {
                distance = hypot(p.x - a.x, p.y - a.y);
            }
            else
            {
                distance = fabs((dy * p.x) - (dx * p.y) + (b.x * a.y) - (b.y * a.x)) / length;
            }
            if (distance > maxDistance)
            {
                maxDistance = distance;
                maxIndex = i;
            }
        }
        
        if (maxDistance > tolerance)
        {
            keep[maxIndex] = YES;
            [rangeStack addObject:@[@(first), @(maxIndex)]];
            [rangeStack addObject:@[@(maxIndex), @(last)]];
        }
    }
    
    NSMutableArray * simplified = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++)
    {
        if (keep[i] == YES)
        {
            [simplified addObject:points[i]];
        }
    }
    free(keep);
    
    NSUInteger n = simplified.count;
    NSPoint start = [simplified[0] pointValue];
    NSMutableString * d = [NSMutableString stringWithFormat:@"M %.2f %.2f", start.x, start.y];
    
    if (n == 2)
    {
        NSPoint end = [simplified[1] pointValue];
        [d appendFormat:@" L %.2f %.2f", end.x, end.y];
        return d;
    }
    
    for (NSUInteger i = 0; i < (n - 1); i++)
    {
        NSPoint p0 = [simplified[(i == 0) ? 0 : (i - 1)] pointValue];
        NSPoint p1 = [simplified[i] pointValue];
        NSPoint p2 = [simplified[i + 1] pointValue];
        NSPoint p3 = [simplified[(i + 2 < n) ? (i + 2) : (n - 1)] pointValue];
        
        NSPoint c1 = NSMakePoint(p1.x + ((p2.x - p0.x) / 6.0f), p1.y + ((p2.y - p0.y) / 6.0f));
        NSPoint c2 = NSMakePoint(p2.x - ((p3.x - p1.x) / 6.0f), p2.y - ((p3.y - p1.y) / 6.0f));
        
        [d appendFormat:@" C %.2f %.2f %.2f %.2f %.2f %.2f", c1.x, c1.y, c2.x, c2.y, p2.x, p2.y];
    }
    
    return d;
}

//==================================================================================
//	removeFreehandPreview
//==================================================================================

- (void)removeFreehandPreview
{
    if (freehandPreviewDOMElement != NULL)
    {
        DOMNode * previewParent = freehandPreviewDOMElement.parentNode;
        if (previewParent != NULL)
        {
            [previewParent removeChild:freehandPreviewDOMElement];
        }
        freehandPreviewDOMElement = NULL;
    }
}

//==================================================================================
//	handleFreehandEvent:
//==================================================================================

- (void)handleFreehandEvent:(DOMEvent *)event
{
    NSString * eventType = event.type;
    
    if (([eventType isEqualToString:@"mousedown"] == NO) &&
            ([eventType isEqualToString:@"mousemove"] == NO) &&
            ([eventType isEqualToString:@"mouseup"] == NO))
    {
        return;
    }
    
    DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
    
    if ([eventType isEqualToString:@"mousedown"] == YES)
    {
        if (mouseEvent.button != 0)
        {
            return;
        }
        
        [event preventDefault];
        [event stopPropagation];
        
        // find the element that will contain the new path, as the path tool does
        freehandParentDOMElement = NULL;
        NSXMLElement * tempElement = [[NSXMLElement alloc] initWithName:@"path"];
        NSDictionary * parentDictionary = [macSVGDocument validParentForNewElement:tempElement];
        if (parentDictionary != NULL)
        {
            NSXMLElement * parentXMLElement = parentDictionary[@"parentElement"];
            NSXMLNode * parentMacsvgidAttribute = [parentXMLElement attributeForName:@"macsvgid"];
            freehandParentDOMElement = [svgWebKitController domElementForMacsvgid:parentMacsvgidAttribute.stringValue];
        }
        
        if (freehandParentDOMElement == NULL)
        {
            return;
        }
        
        self.mouseMode = MOUSE_DRAGGING;
        
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:freehandParentDOMElement];
        
        freehandPoints = [NSMutableArray arrayWithObject:[NSValue valueWithPoint:self.transformedCurrentMousePagePoint]];
        
        // temporary rubber-band path, not part of the XML document
        [self removeFreehandPreview];
        DOMDocument * domDocument = svgWebView.mainFrame.DOMDocument;
        DOMElement * previewElement = [domDocument createElementNS:svgNamespace qualifiedName:@"path"];
        [previewElement setAttribute:@"id" value:@"_macsvg_freehand_preview"];
        [previewElement setAttribute:@"fill" value:@"none"];
        [previewElement setAttribute:@"stroke" value:[macSVGDocumentWindowController strokeColorString]];
        [previewElement setAttribute:@"stroke-width" value:[macSVGDocumentWindowController strokeWidthString]];
        [previewElement setAttribute:@"stroke-linecap" value:@"round"];
        [previewElement setAttribute:@"stroke-linejoin" value:@"round"];
        [previewElement setAttribute:@"pointer-events" value:@"none"];
        [freehandParentDOMElement appendChild:previewElement];
        freehandPreviewDOMElement = previewElement;
    }
    else if ([eventType isEqualToString:@"mousemove"] == YES)
    {
        if ((self.mouseMode != MOUSE_DRAGGING) || (freehandPoints == NULL))
        {
            return;
        }
        
        [event preventDefault];
        [event stopPropagation];
        
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:freehandParentDOMElement];
        
        NSPoint newPoint = self.transformedCurrentMousePagePoint;
        NSPoint lastPoint = [freehandPoints.lastObject pointValue];
        if (hypot(newPoint.x - lastPoint.x, newPoint.y - lastPoint.y) >= 0.5f)
        {
            [freehandPoints addObject:[NSValue valueWithPoint:newPoint]];
            
            NSMutableString * previewD = [NSMutableString stringWithFormat:@"M %.2f %.2f",
                    [freehandPoints[0] pointValue].x, [freehandPoints[0] pointValue].y];
            for (NSUInteger i = 1; i < freehandPoints.count; i++)
            {
                NSPoint p = [freehandPoints[i] pointValue];
                [previewD appendFormat:@" L %.2f %.2f", p.x, p.y];
            }
            [freehandPreviewDOMElement setAttribute:@"d" value:previewD];
        }
    }
    else if ([eventType isEqualToString:@"mouseup"] == YES)
    {
        if ((self.mouseMode != MOUSE_DRAGGING) || (freehandPoints == NULL))
        {
            return;
        }
        
        [event preventDefault];
        [event stopPropagation];
        
        self.mouseMode = MOUSE_DISENGAGED;     // removes the preview
        
        NSArray * points = freehandPoints;
        freehandPoints = NULL;
        freehandParentDOMElement = NULL;
        
        CGFloat zoom = svgWebView.zoomFactor;
        if (zoom <= 0.0f)
        {
            zoom = 1.0f;
        }
        
        NSString * pathString = [self freehandPathStringForPoints:points tolerance:(1.5f / zoom)];
        if (pathString == NULL)
        {
            return;     // a click without dragging draws nothing
        }
        
        macSVGDocumentWindowController.creatingNewElement = YES;
        
        // the attributes below belong to the Undo step that adds the path
        id gesture = [[NSObject alloc] init];
        NSXMLElement * newXMLElement = [macSVGDocument createElement:@"path" atPoint:[points[0] pointValue] gesture:gesture];
        if (newXMLElement != NULL)
        {
            NSMutableArray<MacSVGEditCommandList *> * commands = [NSMutableArray array];
            for (NSArray<NSString *> * attribute in @[@[@"d", pathString], @[@"fill", @"none"],
                    @[@"stroke-linecap", @"round"], @[@"stroke-linejoin", @"round"]])
            {
                [commands addObject:[[MacSVGEditCommandList alloc] initWithElement:newXMLElement
                        attribute:attribute[0] value:attribute[1]]];
            }
            
            NSError * error = nil;
            if ([macSVGDocument changeWithEditCommands:[[MacSVGEditCommandList alloc] initWithLists:commands]
                    actionName:@"Draw" gesture:gesture error:&error] == NO)
            {
                NSLog(@"Freehand drawing is not possible: %@", error);
            }
            
            [self.svgXMLDOMSelectionManager selectXMLElement:newXMLElement];
        }
        
        macSVGDocumentWindowController.creatingNewElement = NO;
        [svgWebKitController refreshSelectionRectsAndHandles];
    }
}

//==================================================================================
//	handleMouseMoveOrHoverEvent:
//==================================================================================

-(void) handleMouseMoveOrHoverEvent:(DOMEvent *)event
{
    if (self.mouseMode == MOUSE_DRAGGING)
    {
        [self handleMouseMoveEvent:event];
    }
    else if (self.mouseMode == MOUSE_HOVERING)
    {
        [self handleMouseHoverEvent:event];
    }
    else
    {
        [self handleMouseIdleEvent:event];
    }
}
        
//==================================================================================
//	handleMouseDoubleClickEvent:
//==================================================================================

-(void) handleMouseDoubleClickEvent:(DOMEvent *)event
{
    NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;

    if ((currentToolMode == toolModePolyline) || (currentToolMode == toolModePolygon) || (currentToolMode == toolModePath))
    {
        if ((currentToolMode != toolModePath) && (self.mouseMode == MOUSE_HOVERING))
        {
            [self.svgPolylineEditor deletePointOfDoubleClick];
        }
        [self.svgPathEditor deleteLastSegmentInPath];

        [self endPathDrawing];
        [self endPolylineDrawing];
        
        self.mouseMode = MOUSE_DISENGAGED;
        [event preventDefault];
        [event stopPropagation];
        
        /*
        self.clickMouseClientPoint = self.currentMouseClientPoint;
        self.clickMousePagePoint = self.currentMousePagePoint;
        self.clickMouseScreenPoint = self.currentMouseScreenPoint;
        */
        
        [self setClickMousePointsWithCurrentMousePoints];
        
        self.clickTarget = NULL;
        self.svgXMLDOMSelectionManager.activeXMLElement = NULL;
    }
}

//==================================================================================
//	handleMouseUpEvent:
//==================================================================================

-(void) handleMouseUpEvent:(DOMEvent *)event
{
    NSUInteger currentToolMode = macSVGDocumentWindowController.currentToolMode;

    switch (currentToolMode) 
    {
        case toolModeArrowCursor:
        {
            if (self.mouseMode == MOUSE_DRAGGING)
            {
                self.mouseMode = MOUSE_DISENGAGED;
            }

            DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
            
            /*
            float zoomFactor = svgWebView.zoomFactor;
            self.currentMousePoint = NSMakePoint(mouseEvent.pageX * (1.0f / zoomFactor), mouseEvent.pageY * (1.0f / zoomFactor));
            self.previousMousePoint = self.currentMousePoint;
            */
            
            [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:self.targetParentDOMElement];

            [event preventDefault];
            [event stopPropagation];

            MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
            NSXMLDocument * svgXmlDocument = macSVGDocument.svgXmlDocument;
            NSXMLElement * rootXMLElement = [svgXmlDocument rootElement];
            NSXMLElement * activeXMLElement = self.svgXMLDOMSelectionManager.activeXMLElement;
            BOOL activeElementIsGone = (activeXMLElement != NULL) && (activeXMLElement.rootDocument != svgXmlDocument);    // Undo while drawing it
            if ((activeXMLElement == rootXMLElement) || activeElementIsGone)
            {
                // clicked in an empty area within webview, deselect all
                XMLOutlineController * xmlOutlineController = macSVGDocumentWindowController.xmlOutlineController;
                NSOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;
                [(id)xmlOutlineView selectNone:self];
            }
            else
            {
                [self.svgXMLDOMSelectionManager selectXMLElementAndChildNodes:self.svgXMLDOMSelectionManager.activeXMLElement];
            }
            
            /*
            self.clickMouseClientPoint = self.currentMouseClientPoint;
            self.clickMousePagePoint = self.currentMousePagePoint;
            self.clickMouseScreenPoint = self.currentMouseScreenPoint;
            */
            
            [self setClickMousePointsWithCurrentMousePoints];
            
            self.clickTarget = NULL;
            self.targetParentDOMElement = NULL;
            self.svgXMLDOMSelectionManager.activeXMLElement = NULL;
            break;
        }
        case toolModeCrosshairCursor:
        {
            if (self.mouseMode == MOUSE_DRAGGING)
            {
                self.mouseMode = MOUSE_DISENGAGED;
            }

            DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
            
            /*
            float zoomFactor = svgWebView.zoomFactor;
            self.currentMousePoint = NSMakePoint(mouseEvent.pageX * (1.0f / zoomFactor), mouseEvent.pageY * (1.0f / zoomFactor));
            self.previousMousePoint = self.currentMousePoint;
            */
            
            [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:NULL];

            [event preventDefault];
            [event stopPropagation];

            /*
            self.clickMouseClientPoint = self.currentMouseClientPoint;
            self.clickMousePagePoint = self.currentMousePagePoint;
            self.clickMouseScreenPoint = self.currentMouseScreenPoint;
            */
            [self setClickMousePointsWithCurrentMousePoints];

            self.clickTarget = NULL;
            self.svgXMLDOMSelectionManager.activeXMLElement = NULL;
            break;
        }
        case toolModePolyline:
        case toolModePolygon:
        {
            self.mouseMode = MOUSE_HOVERING;
            [event preventDefault];
            [event stopPropagation];
            
            break;
        }
        case toolModePath:
        {
            self.mouseMode = MOUSE_HOVERING;
            [event preventDefault];
            [event stopPropagation];

            //NSLog(@"handleMouseEvent - toolModePath mouseup");
            
            DOMElement * activeDOMElement = [self.svgXMLDOMSelectionManager activeDOMElement];
            if (activeDOMElement != NULL)
            {
                NSString * tagName = activeDOMElement.tagName;
                if ([tagName isEqualToString:@"path"] == YES)
                {
                    [self.svgPathEditor extendPath];
                }
            }

            break;
        }
        default:
        {
            if (self.mouseMode == MOUSE_DRAGGING)
            {
                self.mouseMode = MOUSE_DISENGAGED;
            }

            DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
            
            /*
            float zoomFactor = svgWebView.zoomFactor;
            self.currentMousePoint = NSMakePoint(mouseEvent.pageX * (1.0f / zoomFactor), mouseEvent.pageY * (1.0f / zoomFactor));
            self.previousMousePoint = self.currentMousePoint;
            */
            
            [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:NULL];
            
            [self setPreviousMousePointsWithCurrentMousePoints];

            [event preventDefault];
            [event stopPropagation];

            MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
            NSXMLDocument * svgXmlDocument = macSVGDocument.svgXmlDocument;
            NSXMLElement * rootXMLElement = [svgXmlDocument rootElement];
            if (self.svgXMLDOMSelectionManager.activeXMLElement == rootXMLElement)
            {
                // clicked in an empty area within webview, deselect all
                XMLOutlineController * xmlOutlineController = macSVGDocumentWindowController.xmlOutlineController;
                NSOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;
                [(id)xmlOutlineView selectNone:self];
            }
            else
            {
                [self.svgXMLDOMSelectionManager selectXMLElementAndChildNodes:self.svgXMLDOMSelectionManager.activeXMLElement];
            }
            
            /*
            self.clickMouseClientPoint = self.currentMouseClientPoint;
            self.clickMousePagePoint = self.currentMousePagePoint;
            self.clickMouseScreenPoint = self.currentMouseScreenPoint;
            */
            
            [self setClickMousePointsWithCurrentMousePoints];
            
            self.clickTarget = NULL;
            self.svgXMLDOMSelectionManager.activeXMLElement = NULL;
            
            BOOL resetToolMode = YES;
            
            /*
            if (macSVGDocumentWindowController.currentToolMode == toolModeText)
            {
                resetToolMode = NO;
            }

            if (macSVGDocumentWindowController.currentToolMode == toolModeImage)
            {
                resetToolMode = NO;
            }
            */

            if (resetToolMode == YES)
            {
                [macSVGDocumentWindowController setToolMode:toolModeArrowCursor];
            }
            
            break;
        }
    }

    if (currentToolMode != toolModeCrosshairCursor)
    {
        [domSelectionControlsManager updateDOMSelectionRectsAndHandles];
    }
    
    selectionHandleClicked = NO;
    handle_orientation = NULL;
}


// ================================================================

- (void) handlePluginEvent:(DOMEvent *)event
{
    NSString * eventType = event.type;

    if ([eventType isEqualToString:@"mousedown"] == YES)
    {
        //self.mouseMode = MOUSE_DRAGGING;

        DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;

        //DOMNode * targetNode = mouseEvent.target;
        //self.clickTarget = (DOMElement *)targetNode;

        //[self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:self.targetParentDOMElement];
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:event.target];

        [self setClickMousePointsWithCurrentMousePoints];

        [self setPreviousMousePointsWithCurrentMousePoints];
    }
    else if ([eventType isEqualToString:@"mousemove"] == YES)
    {
        if (self.mouseMode == MOUSE_DRAGGING)
        {
        }

        DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
        //[self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:self.targetParentDOMElement];
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:(DOMElement *)self.clickTarget];
    }
    else if ([eventType isEqualToString:@"mouseup"] == YES)
    {
        if (self.mouseMode == MOUSE_DRAGGING)
        {
            self.mouseMode = MOUSE_DISENGAGED;
        }

        DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
        //[self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:self.targetParentDOMElement];
        [self setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:(DOMElement *)self.clickTarget];
    }

    [macSVGDocumentWindowController.editorUIFrameController handlePluginEvent:event];
}


@end


#pragma clang diagnostic pop
