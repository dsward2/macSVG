//
//  SVGtoCoreGraphicsConverter.m
//  macSVG
//
//  Created by Douglas Ward on 7/25/16.
//
//

#import "SVGtoCoreGraphicsConverter.h"
#import "MacSVGDocumentWindowController.h"
#import "MacSVGDocument.h"
#import "SVGWebKitController.h"
#import "TextDocument.h"
#import "TextDocumentWindowController.h"
#import "MacSVGAppDelegate.h"
#import "WebKitInterface.h"
#import "WebKit/WebKit.h"
#import "JavaScriptCore/JavaScriptCore.h"
#import "PathSegment.h"

@implementation SVGtoCoreGraphicsConverter

//========================================================================================
// init
//========================================================================================

- (instancetype)init
{
    self = [super init];
    if (self)
    {
        [self buildWebColorsArray];
        self.variableIndex = 0;
    }
    return self;
}


//========================================================================================
// indexVarName:
//========================================================================================

- (NSString *)indexVarName:(NSString *)baseVarName
{
    self.variableIndex++;

    NSString * resultString = [NSString stringWithFormat:@"%@%ld", baseVarName, self.variableIndex];
    
    return resultString;
}

//========================================================================================
// convertSVGXMLElementsToCoreGraphics:
//========================================================================================

- (NSString *)convertSVGXMLElementsToCoreGraphics:(NSArray *)svgElementsArray
{
    NSMutableString * resultString = [NSMutableString string];
    
    [resultString appendString:@"- (void)drawRect:(NSRect)dirtyRect {\n"];
    [resultString appendString:@"\t[super drawRect:dirtyRect];\n"];

    [resultString appendString:@"\t// ============================================\n"];
    [resultString appendString:@"\t// Common settings\n"];
    [resultString appendString:@"\tBOOL flipImage = !self.isFlipped;\t// SVG y coordinates increase downward\n"];
    [resultString appendString:@"\tBOOL centerImage = NO;\n"];
    [resultString appendString:@"\tCGFloat translateX = 0.0f;\n"];
    [resultString appendString:@"\tCGFloat translateY = 0.0f;\n"];
    [resultString appendString:@"\tCGFloat scale = 1.0f;\n"];
    [resultString appendString:@"\tNSRect cellBounds = self.bounds;\n"];
    [resultString appendString:@"\tNSRect cellFrame = self.frame;\n"];
    [resultString appendString:@"\t// ============================================\n"];

    [resultString appendString:@"\tNSGraphicsContext * nsctx = [NSGraphicsContext currentContext];\n"];
    [resultString appendString:@"\tCGContextRef context = nsctx.CGContext;\n"];
    

    self.processedElementsSet = [NSMutableSet set];
    
    self.webBBox = NSZeroRect;

    if (svgElementsArray.count > 0)
    {
        for (NSXMLNode * aXMLNode in svgElementsArray)
        {
            NSXMLNodeKind nodeKind = aXMLNode.kind;
            
            if (nodeKind == NSXMLElementKind)
            {
                NSXMLElement * aXMLElement = (NSXMLElement *)aXMLNode;
                
                [self computeBounds:aXMLElement];
            }
        }
    }
    
    [resultString appendFormat:@"\tNSRect webBBox = NSMakeRect(%f, %f, %f, %f);\n",
            self.webBBox.origin.x, self.webBBox.origin.y,
            self.webBBox.size.width, self.webBBox.size.height];

    [resultString appendString:@"\tCGFloat hViewScale = cellFrame.size.width / (webBBox.size.width);\n"];
    [resultString appendString:@"\tCGFloat vViewScale = cellFrame.size.height / (webBBox.size.height);\n"];
    [resultString appendString:@"\tCGFloat viewScale = MIN(hViewScale, vViewScale);\n"];

    [resultString appendString:@"\tviewScale *= scale; \t// A good place to adjust scale relative to view\n"];

    self.processedElementsSet = [NSMutableSet set];

    if (svgElementsArray.count > 0)
    {
        for (NSXMLNode * aXMLNode in svgElementsArray)
        {
            NSXMLNodeKind nodeKind = aXMLNode.kind;
            
            if (nodeKind == NSXMLElementKind)
            {
                NSXMLElement * aXMLElement = (NSXMLElement *)aXMLNode;
                
                [self convertSVGXMLElement:aXMLElement resultString:resultString];
            }
        }
    }
    
    self.processedElementsSet = NULL;

    [resultString appendString:@"}\n"];

    TextDocument * textDocument = [TextDocument new];
    [textDocument makeWindowControllers];
    [[NSDocumentController sharedDocumentController] addDocument: textDocument];
    [textDocument showWindows];
    
    TextDocumentWindowController * aTextDocumentWindowController =
            textDocument.textDocumentWindowController;
    
    [aTextDocumentWindowController showWindow:self];
    
    if (textDocument == NULL)
    {
        NSLog(@"OpenUntitledTextDocument failed");
    }

    NSTextView * documentTextView = aTextDocumentWindowController.documentTextView;
    
    documentTextView.string = resultString;
    
    [textDocument showWindows];

    return resultString;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

//========================================================================================
// computeBounds:
//========================================================================================

- (void)computeBounds:(NSXMLElement *)svgElement
{
    if ([self.processedElementsSet member:svgElement] == NULL)
    {
        [self.processedElementsSet addObject:svgElement];

        MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
        WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];
        NSXMLNode * MacsvgidNode = [svgElement attributeForName:@"macsvgid"];
        if (MacsvgidNode != NULL)
        {
            NSString * macsvgid = MacsvgidNode.stringValue;
            DOMElement * domElement = [self.macSVGDocumentWindowController.svgWebKitController domElementForMacsvgid:macsvgid];
            if (domElement != NULL)
            {
                NSRect elementRect = [webKitInterface bBoxForDOMElement:domElement];
                
                if (NSIsEmptyRect(elementRect) == NO)
                {
                    if (NSIsEmptyRect(self.webBBox) == YES)
                    {
                        self.webBBox = elementRect;
                    }
                    else
                    {
                        NSXMLNode * strokeWidthAttributeNode = [svgElement attributeForName:@"stroke-width"];
                        if (strokeWidthAttributeNode != NULL)
                        {
                            NSString * strokeWidthString = strokeWidthAttributeNode.stringValue;
                            CGFloat strokeWidth = strokeWidthString.floatValue;
                            self.webBBox = NSInsetRect(self.webBBox, -(strokeWidth / 2.0f), -(strokeWidth / 2.0f));
                        }
                    
                        self.webBBox = NSUnionRect(self.webBBox, elementRect);
                    }

                    NSArray * childElementsArray = svgElement.children;
                    
                    for (NSXMLNode * childNode in childElementsArray)
                    {
                        NSXMLNodeKind kind = childNode.kind;
                        
                        if (kind == NSXMLElementKind)
                        {
                            NSXMLElement * childElement = (NSXMLElement *)childNode;
                            
                            [self computeBounds:childElement]; // recursive call
                        }
                    }
                }
            }
        }
    }
}

//========================================================================================
// convertSVGXMLElement:resultString:
//========================================================================================

- (NSString *)convertSVGXMLElement:(NSXMLElement *)svgElement resultString:(NSMutableString *)resultString
{
    if ([self.processedElementsSet member:svgElement] == NULL)
    {
        [self.processedElementsSet addObject:svgElement];
    
        [self insertSeparatorLine:resultString];

        NSString * svgElementXmlString = svgElement.XMLString;
        NSRange tagEnd = [svgElementXmlString rangeOfString:@">"];
        if (tagEnd.location != NSNotFound)
        {
            svgElementXmlString = [svgElementXmlString substringToIndex:NSMaxRange(tagEnd)];
        }
        svgElementXmlString = [[svgElementXmlString componentsSeparatedByCharactersInSet:
                NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
        NSString * commentString = [NSString stringWithFormat:@"\t// SVG element: %@\n", svgElementXmlString];
        [resultString appendString:commentString];

        [resultString appendString:@"\tCGContextSaveGState(context);\n"];
        
        NSString * ctmMatrixVar = NULL;
        
        NSString * currenTransformVar = [self indexVarName:@"currentTransform"];
        [resultString appendFormat:@"\tCGAffineTransform %@ = CGAffineTransformIdentity;\n", currenTransformVar];
        
        NSXMLNode * MacsvgidNode = [svgElement attributeForName:@"macsvgid"];
        if (MacsvgidNode != NULL)
        {
            NSString * macsvgid = MacsvgidNode.stringValue;
            DOMElement * domElement = [self.macSVGDocumentWindowController.svgWebKitController domElementForMacsvgid:macsvgid];
            if (domElement != NULL)
            {
                id ctmMatrix = [domElement callWebScriptMethod:@"getCTM" withArguments:NULL];  // call JavaScript function
                
                if (ctmMatrix != NULL)
                {
                    NSString * ctmMatrixAString = [ctmMatrix valueForKey:@"a"];
                    NSString * ctmMatrixBString = [ctmMatrix valueForKey:@"b"];
                    NSString * ctmMatrixCString = [ctmMatrix valueForKey:@"c"];
                    NSString * ctmMatrixDString = [ctmMatrix valueForKey:@"d"];
                    NSString * ctmMatrixEString = [ctmMatrix valueForKey:@"e"];
                    NSString * ctmMatrixFString = [ctmMatrix valueForKey:@"f"];
                    
                    CGFloat ctmMatrixA = ctmMatrixAString.floatValue;
                    CGFloat ctmMatrixB = ctmMatrixBString.floatValue;
                    CGFloat ctmMatrixC = ctmMatrixCString.floatValue;
                    CGFloat ctmMatrixD = ctmMatrixDString.floatValue;
                    CGFloat ctmMatrixE = ctmMatrixEString.floatValue;
                    CGFloat ctmMatrixF = ctmMatrixFString.floatValue;

                    ctmMatrixVar = [self indexVarName:@"ctmMatrix"];
                    [resultString appendFormat:@"\tCGAffineTransform %@ = CGAffineTransformMake(%f, %f, %f, %f, %f, %f);\n",
                            ctmMatrixVar, ctmMatrixA, ctmMatrixB, ctmMatrixC, ctmMatrixD, ctmMatrixE, ctmMatrixF];
                    
                    [resultString appendFormat:@"\t%@ = CGAffineTransformConcat(%@, %@);\n", currenTransformVar, currenTransformVar, ctmMatrixVar];
                }
            }
        }

        NSString * svgElementName = svgElement.name;
        
        if ([svgElementName isEqualToString:@"rect"] == YES)
        {
            [self convertRectElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if ([svgElementName isEqualToString:@"circle"] == YES)
        {
            [self convertCircleElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if ([svgElementName isEqualToString:@"ellipse"] == YES)
        {
            [self convertEllipseElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if ([svgElementName isEqualToString:@"polyline"] == YES)
        {
            [self convertPolylineElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if ([svgElementName isEqualToString:@"polygon"] == YES)
        {
            [self convertPolygonElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if ([svgElementName isEqualToString:@"line"] == YES)
        {
            [self convertLineElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if ([svgElementName isEqualToString:@"path"] == YES)
        {
            [self convertPathElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if ([svgElementName isEqualToString:@"text"] == YES)
        {
            [self convertTextElement:svgElement currentTransformVar:currenTransformVar resultString:resultString];
        }
        else if (([svgElementName isEqualToString:@"image"] == YES) || ([svgElementName isEqualToString:@"use"] == YES))
        {
            [resultString appendFormat:@"\t// Not converted: <%@> elements are not supported\n", svgElementName];
        }
        
        NSArray * childElementsArray = svgElement.children;

        [resultString appendString:@"\tCGContextRestoreGState(context);\n"];
        
        // definitions are drawn only where they are referenced; text handles its own children
        NSSet * skipChildrenOf = [NSSet setWithObjects:@"defs", @"clipPath", @"mask", @"pattern",
                @"marker", @"symbol", @"text", nil];
        if ([skipChildrenOf containsObject:svgElementName])
        {
            childElementsArray = @[];
        }
        
        for (NSXMLNode * childNode in childElementsArray)
        {
            NSXMLNodeKind kind = childNode.kind;
            
            if (kind == NSXMLElementKind)
            {
                NSXMLElement * childElement = (NSXMLElement *)childNode;
                
                [self convertSVGXMLElement:childElement resultString:resultString]; // recursive call
            }
        }
    }
    
    return resultString;
}

#pragma clang diagnostic pop

//========================================================================================
// insertSeparatorLine:
//========================================================================================

- (void)insertSeparatorLine:(NSMutableString *)resultString
{
    [resultString appendString:@"\n\t//--------------------------------------------------------\n\n"];
}

//========================================================================================
// convertLineElement:resultString:
//========================================================================================

- (void)convertLineElement:(NSXMLElement *)svgElement currentTransformVar:(NSString *)currentTransformVar  resultString:(NSMutableString *)resultString
{
    NSString * linePathVar = [self indexVarName:@"linePath"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", linePathVar];

    NSXMLNode * x1AttributeNode = [svgElement attributeForName:@"x1"];
    NSXMLNode * y1AttributeNode = [svgElement attributeForName:@"y1"];
    NSXMLNode * x2AttributeNode = [svgElement attributeForName:@"x2"];
    NSXMLNode * y2AttributeNode = [svgElement attributeForName:@"y2"];

    NSString * x1String = x1AttributeNode.stringValue;
    NSString * y1String = y1AttributeNode.stringValue;
    NSString * x2String = x2AttributeNode.stringValue;
    NSString * y2String = y2AttributeNode.stringValue;
    
    CGFloat x1 = x1String.floatValue;
    CGFloat y1 = y1String.floatValue;
    CGFloat x2 = x2String.floatValue;
    CGFloat y2 = y2String.floatValue;
    
    NSString * x1VarName = [self indexVarName:@"x1_"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", x1VarName, x1];
    
    NSString * y1VarName = [self indexVarName:@"y1_"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", y1VarName, y1];
    
    NSString * x2VarName = [self indexVarName:@"x2_"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", x2VarName, x2];
    
    NSString * y2VarName = [self indexVarName:@"y2_"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", y2VarName, y2];
    
    NSString * movetoString = [NSString stringWithFormat:@"\tCGPathMoveToPoint(%@, NULL, %@, %@);\n", linePathVar, x1VarName, y1VarName];
    [resultString appendString:movetoString];

    NSString * linetoString = [NSString stringWithFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@, %@);\n", linePathVar, x2VarName, y2VarName];
    [resultString appendString:linetoString];


    
    [self drawTransformedPath:svgElement pathVar:linePathVar currentTransformVar:currentTransformVar resultString:resultString];
    
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", linePathVar];
}

//========================================================================================
// convertRectElement:resultString:
//========================================================================================

- (void)convertRectElement:(NSXMLElement *)svgElement
        currentTransformVar:(NSString *)currentTransformVar resultString:(NSMutableString *)resultString
{
    NSString * rectPathVar = [self indexVarName:@"rectPath"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", rectPathVar];

    NSXMLNode * xAttributeNode = [svgElement attributeForName:@"x"];
    NSXMLNode * yAttributeNode = [svgElement attributeForName:@"y"];
    NSXMLNode * widthAttributeNode = [svgElement attributeForName:@"width"];
    NSXMLNode * heightAttributeNode = [svgElement attributeForName:@"height"];
    NSXMLNode * rxAttributeNode = [svgElement attributeForName:@"rx"];
    NSXMLNode * ryAttributeNode = [svgElement attributeForName:@"ry"];

    NSString * xString = xAttributeNode.stringValue;
    NSString * yString = yAttributeNode.stringValue;
    NSString * widthString = widthAttributeNode.stringValue;
    NSString * heightString = heightAttributeNode.stringValue;
    NSString * rxString = @"0";
    if (rxAttributeNode != NULL)
    {
        rxString = rxAttributeNode.stringValue;
    }
    NSString * ryString = @"0";
    if (ryAttributeNode != NULL)
    {
        ryString = ryAttributeNode.stringValue;
    }

    CGFloat xFloat = xString.floatValue;
    CGFloat yFloat = yString.floatValue;
    CGFloat widthFloat = widthString.floatValue;
    CGFloat heightFloat = heightString.floatValue;
    CGFloat rxFloat = rxString.floatValue;
    CGFloat ryFloat = ryString.floatValue;
    #pragma unused(ryFloat)

    NSString * xVarName = [self indexVarName:@"x"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", xVarName, xFloat];
    NSString * yVarName = [self indexVarName:@"y"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", yVarName, yFloat];
    NSString * widthVarName = [self indexVarName:@"width"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", widthVarName, widthFloat];
    NSString * heightVarName = [self indexVarName:@"height"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", heightVarName, heightFloat];

    NSString * rxVarName = [self indexVarName:@"rx"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", rxVarName, rxFloat];
    NSString * ryVarName = [self indexVarName:@"ry"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", ryVarName, rxFloat];    // use rx for both h and v dimensions
    
    NSString * rectVar = [self indexVarName:@"rect"];
    NSString * rectString = [NSString stringWithFormat:@"\tCGRect %@ = CGRectMake(%@, %@, %@, %@);\n",
            rectVar, xVarName, yVarName, widthVarName, heightVarName];
    
    [resultString appendString:rectString];
    
    if ((rxFloat == 0.0f) && (rxFloat == 0.0f))
    {
        [resultString appendFormat:@"\tCGPathAddRect(%@, NULL, %@);\n", rectPathVar, rectVar];
    }
    else
    {
        // draw rectangle with rounded corners (using rx only for radius)
        NSString * radiusString = [NSString stringWithFormat:@"%f", rxFloat];
        NSString * radiusVarName = [self indexVarName:@"radius"];
        [resultString appendFormat:@"\tCGFloat %@ = %@;\n", radiusVarName, radiusString];

        // adapted from http://snipplr.com/view/8559/
        [resultString appendFormat:@"\tCGPathMoveToPoint(%@, NULL, %@.origin.x, %@.origin.y + %@);\n", rectPathVar, rectVar, rectVar, radiusVarName];
        
        [resultString appendFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@.origin.x, %@.origin.y + %@.size.height - %@);\n",
                rectPathVar, rectVar, rectVar, rectVar, radiusVarName];
        
        //[resultString appendFormat:@"\tCGPathAddArc(%@, NULL, %@.origin.x + %@, %@.origin.y + %@.size.height - %@, %@, M_PI / 4, M_PI / 2, 1);\n",
        //        rectPathVar, rectVar, radiusVarName, rectVar, rectVar, radiusVarName, radiusVarName];

        [resultString appendFormat:@"\tCGPathAddArc(%@, NULL, %@.origin.x + %@, %@.origin.y + %@.size.height - %@, %@, M_PI, M_PI / 2, 1);\n",
                rectPathVar, rectVar, radiusVarName, rectVar, rectVar, radiusVarName, radiusVarName];
        
        [resultString appendFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@.origin.x + %@.size.width - %@, %@.origin.y + %@.size.height);\n",
                rectPathVar, rectVar, rectVar, radiusVarName, rectVar, rectVar];
        
        [resultString appendFormat:@"\tCGPathAddArc(%@, NULL, %@.origin.x + %@.size.width - %@, %@.origin.y + %@.size.height - %@, %@, M_PI / 2, 0.0f, 1);\n",
                rectPathVar, rectVar, rectVar, radiusVarName, rectVar, rectVar, radiusVarName, radiusVarName];
         
        [resultString appendFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@.origin.x + %@.size.width, %@.origin.y + %@);\n",
                rectPathVar, rectVar, rectVar, rectVar, radiusVarName];
        
        [resultString appendFormat:@"\tCGPathAddArc(%@, NULL, %@.origin.x + %@.size.width - %@, %@.origin.y + %@, %@, 0.0f, -M_PI / 2, 1);\n",
                rectPathVar, rectVar, rectVar, radiusVarName, rectVar, radiusVarName, radiusVarName];
         
        [resultString appendFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@.origin.x + %@, %@.origin.y);\n",
                rectPathVar, rectVar, radiusVarName, rectVar];
        
        [resultString appendFormat:@"\tCGPathAddArc(%@, NULL, %@.origin.x + %@, %@.origin.y + %@, %@, -M_PI / 2, M_PI, 1);\n",
                rectPathVar, rectVar, radiusVarName, rectVar, radiusVarName, radiusVarName];
    }
    
    [self drawTransformedPath:svgElement pathVar:rectPathVar currentTransformVar:currentTransformVar resultString:resultString];
    
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", rectPathVar];
}


//========================================================================================
// convertCircleElement:resultString:
//========================================================================================

- (void)convertCircleElement:(NSXMLElement *)svgElement
        currentTransformVar:(NSString *)currentTransformVar resultString:(NSMutableString *)resultString
{
    NSString * circlePathVar = [self indexVarName:@"circlePath"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", circlePathVar];

    NSXMLNode * cxAttributeNode = [svgElement attributeForName:@"cx"];
    NSXMLNode * cyAttributeNode = [svgElement attributeForName:@"cy"];
    NSXMLNode * rAttributeNode = [svgElement attributeForName:@"r"];

    NSString * cxString = cxAttributeNode.stringValue;
    NSString * cyString = cyAttributeNode.stringValue;
    NSString * rString = rAttributeNode.stringValue;

    CGFloat cxFloat = cxString.floatValue;
    CGFloat cyFloat = cyString.floatValue;
    CGFloat rFloat = rString.floatValue;

    NSString * cxVarName = [self indexVarName:@"cx"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", cxVarName, cxFloat];
    NSString * cyVarName = [self indexVarName:@"cy"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", cyVarName, cyFloat];
    NSString * rVarName = [self indexVarName:@"r"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", rVarName, rFloat];
    
    NSString * circleRectVar = [self indexVarName:@"circleRect"];
    NSString * circleRectString = [NSString stringWithFormat:@"\tCGRect %@ = CGRectMake((%@ - %@), (%@ - %@), (%@ * 2.0f), (%@ * 2.0f));\n",
            circleRectVar, cxVarName, rVarName, cyVarName, rVarName, rVarName, rVarName];
    
    [resultString appendString:circleRectString];

    //[resultString appendFormat:@"\tCGContextFillEllipseInRect(context, %@);\n", circleRectVar];
    //[resultString appendFormat:@"\tCGContextStrokeEllipseInRect(context, %@);\n", circleRectVar];

    [resultString appendFormat:@"\tCGPathAddEllipseInRect(%@, NULL, %@);\n",
            circlePathVar, circleRectVar];

    
    [self drawTransformedPath:svgElement pathVar:circlePathVar
            currentTransformVar:currentTransformVar resultString:resultString];


    
    
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", circlePathVar];
}

//========================================================================================
// convertEllipseElement:resultString:
//========================================================================================

- (void)convertEllipseElement:(NSXMLElement *)svgElement
        currentTransformVar:(NSString *)currentTransformVar resultString:(NSMutableString *)resultString
{
    NSString * ellipsePathVar = [self indexVarName:@"ellipsePath"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", ellipsePathVar];

    NSXMLNode * cxAttributeNode = [svgElement attributeForName:@"cx"];
    NSXMLNode * cyAttributeNode = [svgElement attributeForName:@"cy"];
    NSXMLNode * rxAttributeNode = [svgElement attributeForName:@"rx"];
    NSXMLNode * ryAttributeNode = [svgElement attributeForName:@"ry"];

    NSString * cxString = cxAttributeNode.stringValue;
    NSString * cyString = cyAttributeNode.stringValue;
    NSString * rxString = rxAttributeNode.stringValue;
    NSString * ryString = ryAttributeNode.stringValue;

    CGFloat cxFloat = cxString.floatValue;
    CGFloat cyFloat = cyString.floatValue;
    CGFloat rxFloat = rxString.floatValue;
    CGFloat ryFloat = ryString.floatValue;

    NSString * cxVarName = [self indexVarName:@"cx"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", cxVarName, cxFloat];
    NSString * cyVarName = [self indexVarName:@"cy"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", cyVarName, cyFloat];
    NSString * rxVarName = [self indexVarName:@"rx"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", rxVarName, rxFloat];
    NSString * ryVarName = [self indexVarName:@"ry"];
    [resultString appendFormat:@"\tCGFloat %@ = %f;\n", ryVarName, ryFloat];
    
    //NSString * ellipseRectString = [NSString stringWithFormat:@"\tCGRect ellipseRect = CGRectMake(%f, %f, %f, %f);\n",
    //        cxFloat - rxFloat, cyFloat - ryFloat, rxFloat * 2.0f, ryFloat * 2.0f];

    NSString * ellipseRectVar = [self indexVarName:@"ellipseRect"];
    NSString * ellipseRectString = [NSString stringWithFormat:@"\tCGRect %@ = CGRectMake((%@ - %@), (%@ - %@), (%@ * 2.0f), (%@ * 2.0f));\n",
            ellipseRectVar, cxVarName, rxVarName, cyVarName, ryVarName, rxVarName, ryVarName];
    
    [resultString appendString:ellipseRectString];
    
    //[resultString appendString:@"\tCGContextFillEllipseInRect(context, ellipseRect);\n"];
    //[resultString appendString:@"\tCGContextStrokeEllipseInRect(context, ellipseRect);\n"];


    [resultString appendFormat:@"\tCGPathAddEllipseInRect(%@, NULL, %@);\n",
            ellipsePathVar, ellipseRectVar];
    
    [self drawTransformedPath:svgElement pathVar:ellipsePathVar
            currentTransformVar:currentTransformVar resultString:resultString];

    [resultString appendFormat:@"\tCGPathRelease(%@);\n", ellipsePathVar];
}

//========================================================================================
// convertPolylineElement:resultString:
//========================================================================================

- (void)convertPolylineElement:(NSXMLElement *)svgElement
        currentTransformVar:(NSString *)currentTransformVar  resultString:(NSMutableString *)resultString
{
    NSString * polylinePathVar = [self indexVarName:@"polylinePath"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", polylinePathVar];
    
    NSXMLNode * pointsAttributeNode = [svgElement attributeForName:@"points"];
    if (pointsAttributeNode != NULL)
    {
        NSString * pointsAttributeString = pointsAttributeNode.stringValue;
        
        NSCharacterSet * arrayCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@" ,;\n\r"];
        NSArray * pointsArray = [pointsAttributeString componentsSeparatedByCharactersInSet:arrayCharacterSet];
        
        NSInteger pointsArrayCount = pointsArray.count;
        if ((pointsArrayCount % 2) == 0)
        {
            for (NSInteger i = 0; i < pointsArrayCount; i+= 2)
            {
                NSString * xString = pointsArray[i];
                NSString * yString = pointsArray[(i + 1)];
                
                if (i == 0)
                {
                    NSString * movetoString = [NSString stringWithFormat:@"\tCGPathMoveToPoint(%@, NULL, %@, %@);\n", polylinePathVar, xString, yString];
                    [resultString appendString:movetoString];
                }
                else
                {
                    NSString * linetoString = [NSString stringWithFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@, %@);\n", polylinePathVar, xString, yString];
                    [resultString appendString:linetoString];
                }
            
            }
        }
    }
    
    [self drawTransformedPath:svgElement pathVar:polylinePathVar
            currentTransformVar:currentTransformVar resultString:resultString];
    
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", polylinePathVar];
}


//========================================================================================
// convertPolygonElement:resultString:
//========================================================================================

- (void)convertPolygonElement:(NSXMLElement *)svgElement
        currentTransformVar:(NSString *)currentTransformVar  resultString:(NSMutableString *)resultString
{
    NSString * polygonPathVar = [self indexVarName:@"polygonPath"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", polygonPathVar];
    
    NSXMLNode * pointsAttributeNode = [svgElement attributeForName:@"points"];
    if (pointsAttributeNode != NULL)
    {
        NSString * pointsAttributeString = pointsAttributeNode.stringValue;
        
        NSCharacterSet * arrayCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@" ,;\n\r"];
        NSArray * tempPointsArray = [pointsAttributeString componentsSeparatedByCharactersInSet:arrayCharacterSet];
        
        NSMutableArray * pointsArray = [NSMutableArray array];
        for (NSString * aPointValue in tempPointsArray)
        {
            if (aPointValue.length > 0)
            {
                [pointsArray addObject:aPointValue];
            }
        }
        
        NSInteger pointsArrayCount = pointsArray.count;
        if ((pointsArrayCount % 2) == 0)
        {
            for (NSInteger i = 0; i < pointsArrayCount; i+= 2)
            {
                NSString * xString = pointsArray[i];
                NSString * yString = pointsArray[(i + 1)];
                
                if (i == 0)
                {
                    NSString * movetoString = [NSString stringWithFormat:@"\tCGPathMoveToPoint(%@, NULL, %@, %@);\n", polygonPathVar, xString, yString];
                    [resultString appendString:movetoString];
                }
                else
                {
                    NSString * linetoString = [NSString stringWithFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@, %@);\n", polygonPathVar, xString, yString];
                    [resultString appendString:linetoString];
                }
            
            }

            NSString * lastXString = pointsArray[0];
            NSString * lastYString = pointsArray[1];
            
            NSString * linetoString = [NSString stringWithFormat:@"\tCGPathAddLineToPoint(%@, NULL, %@, %@);\n", polygonPathVar, lastXString, lastYString];
            [resultString appendString:linetoString];
        }
    }
    
    [self drawTransformedPath:svgElement pathVar:polygonPathVar currentTransformVar:currentTransformVar resultString:resultString];
    
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", polygonPathVar];
}

//========================================================================================
// convertPathElement:currentTransformVar:resultString:
//========================================================================================

- (void)convertPathElement:(NSXMLElement *)svgElement
        currentTransformVar:(NSString *)currentTransformVar resultString:(NSMutableString *)resultString
{
    NSString * pathDataString = @"";
    NSXMLNode * pathDataNode = [svgElement attributeForName:@"d"];
    if (pathDataNode.kind == NSXMLAttributeKind)
    {
        pathDataString = pathDataNode.stringValue;
    }

    // kCGPathEOFill kCGPathEOFillStroke kCGPathFillStroke kCGPathStroke
    
    NSMutableArray * pathSegmentsArray = [self.macSVGDocumentWindowController.svgWebKitController
            buildPathSegmentsArrayWithPathString:pathDataString];
    

    NSString * pathVar = [self indexVarName:@"path"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", pathVar];

    CGPoint current = CGPointZero;
    CGPoint subpathStart = CGPointZero;
    CGPoint lastCubicControl = CGPointZero;
    CGPoint lastQuadControl = CGPointZero;
    unichar previousCommand = 0;

    // PathSegment supplies absolute coordinates for both the absolute and relative forms
    for (PathSegment * pathSegment in pathSegmentsArray)
    {
        unichar command = toupper(pathSegment.pathCommand);
        CGPoint end = CGPointMake(pathSegment.absoluteXFloat, pathSegment.absoluteYFloat);
        
        switch (command)
        {
            case 'M':
                [resultString appendFormat:@"\tCGPathMoveToPoint(%@, NULL, %f, %f);\n", pathVar, end.x, end.y];
                subpathStart = end;
                break;
            case 'L':
            case 'H':
            case 'V':
                [resultString appendFormat:@"\tCGPathAddLineToPoint(%@, NULL, %f, %f);\n", pathVar, end.x, end.y];
                break;
            case 'C':
            case 'S':
            {
                CGPoint control1 = CGPointMake(pathSegment.absoluteX1Float, pathSegment.absoluteY1Float);
                if (command == 'S')
                {
                    // reflection of the previous curve's second control point
                    control1 = ((previousCommand == 'C') || (previousCommand == 'S'))
                            ? CGPointMake(2 * current.x - lastCubicControl.x, 2 * current.y - lastCubicControl.y)
                            : current;
                }
                lastCubicControl = CGPointMake(pathSegment.absoluteX2Float, pathSegment.absoluteY2Float);
                [resultString appendFormat:@"\tCGPathAddCurveToPoint(%@, NULL, %f, %f, %f, %f, %f, %f);\n",
                        pathVar, control1.x, control1.y, lastCubicControl.x, lastCubicControl.y, end.x, end.y];
                break;
            }
            case 'Q':
            case 'T':
            {
                if (command == 'Q')
                {
                    lastQuadControl = CGPointMake(pathSegment.absoluteX1Float, pathSegment.absoluteY1Float);
                }
                else if ((previousCommand == 'Q') || (previousCommand == 'T'))
                {
                    lastQuadControl = CGPointMake(2 * current.x - lastQuadControl.x, 2 * current.y - lastQuadControl.y);
                }
                else
                {
                    lastQuadControl = current;
                }
                [resultString appendFormat:@"\tCGPathAddQuadCurveToPoint(%@, NULL, %f, %f, %f, %f);\n",
                        pathVar, lastQuadControl.x, lastQuadControl.y, end.x, end.y];
                break;
            }
            case 'A':
                [self addSVGArcToPathVar:pathVar curPoint:current
                        xRadius:pathSegment.rxString.floatValue yRadius:pathSegment.ryString.floatValue
                        xAxisRotationDegrees:pathSegment.xAxisRotationString.doubleValue
                        largeArcFlag:pathSegment.largeArcFlagString.boolValue
                        sweepFlag:pathSegment.sweepFlagString.boolValue
                        endPointX:end.x endPointY:end.y resultString:resultString];
                break;
            case 'Z':
                [resultString appendFormat:@"\tCGPathCloseSubpath(%@);\n", pathVar];
                end = subpathStart;
                break;
        }
        
        current = end;
        previousCommand = command;
    }
    
    [self drawTransformedPath:svgElement pathVar:pathVar currentTransformVar:currentTransformVar resultString:resultString];
    
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", pathVar];
}

//==================================================================================
//	propertyValue:forElement:inherited:
//==================================================================================

// The value of a presentation property: the style attribute wins over the attribute of the
// same name, and inherited properties are also looked for on the ancestor elements
- (NSString *)propertyValue:(NSString *)name forElement:(NSXMLElement *)element inherited:(BOOL)inherited
{
    NSXMLNode * node = element;
    while ([node isKindOfClass:[NSXMLElement class]])
    {
        NSXMLElement * anElement = (NSXMLElement *)node;
        NSString * value = nil;
        for (NSString * declaration in [[anElement attributeForName:@"style"].stringValue componentsSeparatedByString:@";"])
        {
            NSRange colon = [declaration rangeOfString:@":"];
            if (colon.location == NSNotFound) continue;
            NSString * property = [[declaration substringToIndex:colon.location]
                    stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if ([property isEqualToString:name])
            {
                value = [declaration substringFromIndex:NSMaxRange(colon)];
            }
        }
        if (value == nil)
        {
            value = [anElement attributeForName:name].stringValue;
        }
        value = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if ((value.length > 0) && ([value isEqualToString:@"inherit"] == NO))
        {
            return value;
        }
        if (inherited == NO) return nil;
        node = node.parent;
    }
    return nil;
}

- (CGFloat)numberFromString:(NSString *)string defaultValue:(CGFloat)defaultValue
{
    if (string.length == 0) return defaultValue;
    CGFloat number = string.doubleValue;
    if ([string hasSuffix:@"%"]) number /= 100.0;
    return number;
}

// opacity of the element and of the groups around it
- (CGFloat)groupOpacityForElement:(NSXMLElement *)element
{
    CGFloat opacity = 1.0;
    for (NSXMLNode * node = element; [node isKindOfClass:[NSXMLElement class]]; node = node.parent)
    {
        NSString * value = [self propertyValue:@"opacity" forElement:(NSXMLElement *)node inherited:NO];
        opacity *= [self numberFromString:value defaultValue:1.0];
    }
    return opacity;
}

// "r, g, b" components from 0 to 1, or nil when the color is not understood
- (NSString *)rgbComponentsForColor:(NSString *)color
{
    NSString * value = color.lowercaseString;
    if ([value hasPrefix:@"rgb("])
    {
        NSArray * parts = [[value substringFromIndex:4] componentsSeparatedByString:@","];
        if (parts.count != 3) return nil;
        CGFloat rgb[3];
        for (NSInteger i = 0; i < 3; i++)
        {
            NSString * part = parts[i];
            BOOL percent = [part rangeOfString:@"%"].location != NSNotFound;
            rgb[i] = part.doubleValue / (percent ? 100.0 : 255.0);
        }
        return [NSString stringWithFormat:@"%f, %f, %f", rgb[0], rgb[1], rgb[2]];
    }
    NSString * hex = [self hexColorForColorName:value];
    if ((hex.length != 7) || ([hex characterAtIndex:0] != '#')) return nil;
    CGFloat rgb[3];
    for (NSInteger i = 0; i < 3; i++)
    {
        rgb[i] = [self getDecimalValueWithHex:[hex substringWithRange:NSMakeRange(1 + i * 2, 2)]].integerValue / 255.0;
    }
    return [NSString stringWithFormat:@"%f, %f, %f", rgb[0], rgb[1], rgb[2]];
}

// "r, g, b" components as the arguments of +[NSColor colorWithSRGBRed:green:blue:alpha:]
- (NSString *)srgbArguments:(NSString *)rgb
{
    NSArray * parts = [rgb componentsSeparatedByString:@", "];
    return [NSString stringWithFormat:@"%@ green:%@ blue:%@", parts[0], parts[1], parts[2]];
}

- (NSXMLElement *)elementWithID:(NSString *)elementID
{
    MacSVGDocument * macSVGDocument = (self.macSVGDocumentWindowController).document;
    NSString * query = [NSString stringWithFormat:@".//*[@id=\"%@\"]", elementID];
    NSArray * results = [macSVGDocument.svgXmlDocument.rootElement nodesForXPath:query error:NULL];
    return results.firstObject;
}

// the element referenced by a paint value such as url(#name)
- (NSXMLElement *)elementForPaintURL:(NSString *)paint
{
    NSRange hash = [paint rangeOfString:@"#"];
    NSRange close = [paint rangeOfString:@")"];
    if ((hash.location == NSNotFound) || (close.location == NSNotFound) || (close.location < NSMaxRange(hash))) return nil;
    NSString * elementID = [paint substringWithRange:NSMakeRange(NSMaxRange(hash), close.location - NSMaxRange(hash))];
    elementID = [elementID stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\"' "]];
    return [self elementWithID:elementID];
}

//==================================================================================
//	drawTransformedPath:pathVar:currentTransformVar:resultString:
//==================================================================================

- (void)drawTransformedPath:(NSXMLElement *)svgElement pathVar:(NSString *)pathVar
        currentTransformVar:(NSString *)currentTransformVar resultString:(NSMutableString *)resultString
{
    // move the drawing to the origin, flip and center it as requested, then scale to the view
    NSString * originVar = [self indexVarName:@"originShift"];
    [resultString appendFormat:@"\tCGAffineTransform %@ = CGAffineTransformMakeTranslation(-webBBox.origin.x, -webBBox.origin.y);\n", originVar];
    [resultString appendFormat:@"\t%@ = CGAffineTransformConcat(%@, %@);\n", currentTransformVar, currentTransformVar, originVar];

    [resultString appendString:@"\tif (flipImage == YES) { // flip image vertically\n"];
    [resultString appendFormat:@"\t\t%@ = CGAffineTransformConcat(%@, CGAffineTransformMake(1, 0, 0, -1, 0, webBBox.size.height));\n",
            currentTransformVar, currentTransformVar];
    [resultString appendString:@"\t}\n"];

    [resultString appendString:@"\tif (centerImage == YES) { // center image\n"];
    [resultString appendFormat:@"\t\t%@ = CGAffineTransformConcat(%@, CGAffineTransformMakeTranslation("
            "(NSMidX(cellBounds) / viewScale) - (webBBox.size.width / 2), (NSMidY(cellBounds) / viewScale) - (webBBox.size.height / 2)));\n",
            currentTransformVar, currentTransformVar];
    [resultString appendString:@"\t}\n"];

    [resultString appendFormat:@"\t%@ = CGAffineTransformConcat(%@, CGAffineTransformMakeTranslation(translateX, translateY));\n",
            currentTransformVar, currentTransformVar];
    [resultString appendFormat:@"\t%@ = CGAffineTransformConcat(%@, CGAffineTransformMakeScale(viewScale, viewScale));\n",
            currentTransformVar, currentTransformVar];

    NSString * finalPathVar = [self indexVarName:@"finalPath"];
    [resultString appendFormat:@"\tCGPathRef %@ = CGPathCreateCopyByTransformingPath(%@, &%@);\n", finalPathVar, pathVar, currentTransformVar];

    CGFloat opacity = [self groupOpacityForElement:svgElement];
    BOOL evenOdd = [[self propertyValue:@"fill-rule" forElement:svgElement inherited:YES] isEqualToString:@"evenodd"];

    NSString * fill = [self propertyValue:@"fill" forElement:svgElement inherited:YES];
    if (fill == nil) fill = @"black";
    CGFloat fillOpacity = opacity * [self numberFromString:
            [self propertyValue:@"fill-opacity" forElement:svgElement inherited:YES] defaultValue:1.0];

    if (([fill isEqualToString:@"none"] == NO) && ([svgElement.name isEqualToString:@"line"] == NO))
    {
        if ([fill hasPrefix:@"url("])
        {
            NSXMLElement * gradient = [self elementForPaintURL:fill];
            if ([gradient.name isEqualToString:@"linearGradient"] || [gradient.name isEqualToString:@"radialGradient"])
            {
                [self addGradient:gradient pathVar:pathVar finalPathVar:finalPathVar transformVar:currentTransformVar
                        opacity:fillOpacity evenOdd:evenOdd resultString:resultString];
            }
            else
            {
                [resultString appendFormat:@"\t// Not converted: fill %@ (only gradients are supported)\n", fill];
            }
        }
        else
        {
            NSString * rgb = [self rgbComponentsForColor:fill];
            if (rgb == nil) rgb = @"0, 0, 0";
            [resultString appendFormat:@"\tCGContextSetFillColorWithColor(context, [NSColor colorWithSRGBRed:%@ alpha:%f].CGColor);\n", [self srgbArguments:rgb], fillOpacity];
            [resultString appendFormat:@"\tCGContextAddPath(context, %@);\n", finalPathVar];
            [resultString appendFormat:@"\tCGContextDrawPath(context, %@);\n", evenOdd ? @"kCGPathEOFill" : @"kCGPathFill"];
        }
    }

    // SVG draws no stroke unless one is given
    NSString * stroke = [self propertyValue:@"stroke" forElement:svgElement inherited:YES];
    if ((stroke != nil) && ([stroke isEqualToString:@"none"] == NO))
    {
        NSString * rgb = [self rgbComponentsForColor:stroke];
        if (rgb == nil)
        {
            [resultString appendFormat:@"\t// Not converted: stroke %@\n", stroke];
        }
        else
        {
            CGFloat strokeOpacity = opacity * [self numberFromString:
                    [self propertyValue:@"stroke-opacity" forElement:svgElement inherited:YES] defaultValue:1.0];
            CGFloat strokeWidth = [self numberFromString:
                    [self propertyValue:@"stroke-width" forElement:svgElement inherited:YES] defaultValue:1.0];
            [resultString appendFormat:@"\tCGContextSetStrokeColorWithColor(context, [NSColor colorWithSRGBRed:%@ alpha:%f].CGColor);\n", [self srgbArguments:rgb], strokeOpacity];
            // the width grows and shrinks with the element's transform
            [resultString appendFormat:@"\tCGContextSetLineWidth(context, %f * sqrt(fabs(%@.a * %@.d - %@.b * %@.c)));\n",
                    strokeWidth, currentTransformVar, currentTransformVar, currentTransformVar, currentTransformVar];
            [resultString appendFormat:@"\tCGContextAddPath(context, %@);\n", finalPathVar];
            [resultString appendString:@"\tCGContextDrawPath(context, kCGPathStroke);\n"];
        }
    }
    
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", finalPathVar];
}

//==================================================================================
//	addGradient:pathVar:finalPathVar:transformVar:opacity:evenOdd:resultString:
//==================================================================================

- (void)addGradient:(NSXMLElement *)gradient pathVar:(NSString *)pathVar finalPathVar:(NSString *)finalPathVar
        transformVar:(NSString *)transformVar opacity:(CGFloat)opacity evenOdd:(BOOL)evenOdd
        resultString:(NSMutableString *)resultString
{
    // a gradient may take its stops and coordinates from another one named by href
    NSMutableArray * chain = [NSMutableArray array];
    NSXMLElement * next = gradient;
    while ((next != nil) && ([chain containsObject:next] == NO))
    {
        [chain addObject:next];
        NSString * href = [next attributeForName:@"xlink:href"].stringValue;
        if (href == nil) href = [next attributeForName:@"href"].stringValue;
        next = [href hasPrefix:@"#"] ? [self elementWithID:[href substringFromIndex:1]] : nil;
    }

    NSString * (^gradientAttribute)(NSString *) = ^NSString *(NSString * name) {
        for (NSXMLElement * element in chain)
        {
            NSString * value = [element attributeForName:name].stringValue;
            if (value != nil) return value;
        }
        return nil;
    };

    NSMutableArray * components = [NSMutableArray array];
    NSMutableArray * locations = [NSMutableArray array];
    for (NSXMLElement * element in chain)
    {
        for (NSXMLElement * stop in [element elementsForName:@"stop"])
        {
            NSString * rgb = [self rgbComponentsForColor:
                    [self propertyValue:@"stop-color" forElement:stop inherited:NO] ?: @"black"] ?: @"0, 0, 0";
            CGFloat stopOpacity = [self numberFromString:
                    [self propertyValue:@"stop-opacity" forElement:stop inherited:NO] defaultValue:1.0];
            [components addObject:[NSString stringWithFormat:@"%@, %f", rgb, stopOpacity * opacity]];
            [locations addObject:[NSString stringWithFormat:@"%f",
                    [self numberFromString:[stop attributeForName:@"offset"].stringValue defaultValue:0.0]]];
        }
        if (locations.count > 0) break;
    }
    if (locations.count == 0) return;

    NSString * spaceVar = [self indexVarName:@"gradientColorSpace"];
    NSString * componentsVar = [self indexVarName:@"gradientComponents"];
    NSString * locationsVar = [self indexVarName:@"gradientLocations"];
    NSString * gradientVar = [self indexVarName:@"gradient"];
    [resultString appendFormat:@"\tCGColorSpaceRef %@ = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);\n", spaceVar];
    [resultString appendFormat:@"\tCGFloat %@[] = {%@};\n", componentsVar, [components componentsJoinedByString:@", "]];
    [resultString appendFormat:@"\tCGFloat %@[] = {%@};\n", locationsVar, [locations componentsJoinedByString:@", "]];
    [resultString appendFormat:@"\tCGGradientRef %@ = CGGradientCreateWithColorComponents(%@, %@, %@, %ld);\n",
            gradientVar, spaceVar, componentsVar, locationsVar, (long)locations.count];

    [resultString appendString:@"\tCGContextSaveGState(context);\n"];
    [resultString appendFormat:@"\tCGContextAddPath(context, %@);\n", finalPathVar];
    [resultString appendString:evenOdd ? @"\tCGContextEOClip(context);\n" : @"\tCGContextClip(context);\n"];
    [resultString appendFormat:@"\tCGContextConcatCTM(context, %@);\n", transformVar];

    BOOL userSpace = [gradientAttribute(@"gradientUnits") isEqualToString:@"userSpaceOnUse"];
    if (userSpace == NO)
    {
        // coordinates are fractions of the shape's bounding box
        NSString * boundsVar = [self indexVarName:@"gradientBounds"];
        [resultString appendFormat:@"\tCGRect %@ = CGPathGetPathBoundingBox(%@);\n", boundsVar, pathVar];
        [resultString appendFormat:@"\tCGContextTranslateCTM(context, %@.origin.x, %@.origin.y);\n", boundsVar, boundsVar];
        [resultString appendFormat:@"\tCGContextScaleCTM(context, %@.size.width, %@.size.height);\n", boundsVar, boundsVar];
    }
    if (gradientAttribute(@"gradientTransform") != nil)
    {
        [resultString appendString:@"\t// Not converted: gradientTransform\n"];
    }

    CGFloat (^coordinate)(NSString *, CGFloat) = ^CGFloat(NSString * name, CGFloat defaultValue) {
        return [self numberFromString:gradientAttribute(name) defaultValue:defaultValue];
    };
    NSString * options = @"kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation";
    if ([gradient.name isEqualToString:@"linearGradient"])
    {
        [resultString appendFormat:@"\tCGContextDrawLinearGradient(context, %@, CGPointMake(%f, %f), CGPointMake(%f, %f), %@);\n",
                gradientVar, coordinate(@"x1", 0.0), coordinate(@"y1", 0.0),
                coordinate(@"x2", 1.0), coordinate(@"y2", 0.0), options];
    }
    else
    {
        CGFloat cx = coordinate(@"cx", 0.5);
        CGFloat cy = coordinate(@"cy", 0.5);
        [resultString appendFormat:@"\tCGContextDrawRadialGradient(context, %@, CGPointMake(%f, %f), 0, CGPointMake(%f, %f), %f, %@);\n",
                gradientVar, coordinate(@"fx", cx), coordinate(@"fy", cy), cx, cy, coordinate(@"r", 0.5), options];
    }

    [resultString appendString:@"\tCGContextRestoreGState(context);\n"];
    [resultString appendFormat:@"\tCGGradientRelease(%@);\n", gradientVar];
    [resultString appendFormat:@"\tCGColorSpaceRelease(%@);\n", spaceVar];
}

//==================================================================================
//	convertTextElement:currentTransformVar:resultString:
//==================================================================================

// Text becomes a path made of its glyph outlines, so it is painted like any other shape
- (void)convertTextElement:(NSXMLElement *)svgElement
        currentTransformVar:(NSString *)currentTransformVar resultString:(NSMutableString *)resultString
{
    // the element's own text and its tspan children, in document order
    NSMutableArray * runs = [NSMutableArray array];
    [self collectTextRuns:svgElement intoArray:runs];

    // as in SVG, white space collapses to single spaces and is trimmed at both ends
    BOOL previousWasSpace = YES;
    for (NSMutableDictionary * run in runs)
    {
        NSString * text = [run[@"text"] stringByReplacingOccurrencesOfString:@"\\s+" withString:@" "
                options:NSRegularExpressionSearch range:NSMakeRange(0, [run[@"text"] length])];
        if (previousWasSpace && [text hasPrefix:@" "]) text = [text substringFromIndex:1];
        if (text.length > 0) previousWasSpace = [text hasSuffix:@" "];
        run[@"text"] = text;
    }
    for (NSMutableDictionary * run in runs.reverseObjectEnumerator)
    {
        NSString * text = run[@"text"];
        if ([text hasSuffix:@" "]) run[@"text"] = [text substringToIndex:text.length - 1];
        if ([run[@"text"] length] > 0) break;
    }
    [runs filterUsingPredicate:[NSPredicate predicateWithFormat:@"text.length > 0"]];

    NSString * textPathVar = [self indexVarName:@"textPath"];
    NSString * chunkVar = [self indexVarName:@"chunkPath"];
    NSString * penVar = [self indexVarName:@"pen"];
    NSString * chunkStartVar = [self indexVarName:@"chunkStart"];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", textPathVar];
    [resultString appendFormat:@"\tCGMutablePathRef %@ = CGPathCreateMutable();\n", chunkVar];
    [resultString appendFormat:@"\tCGPoint %@ = CGPointMake(%f, %f);\n", penVar,
            [svgElement attributeForName:@"x"].stringValue.doubleValue,
            [svgElement attributeForName:@"y"].stringValue.doubleValue];
    [resultString appendFormat:@"\tCGFloat %@ = %@.x;\n", chunkStartVar, penVar];

    __block CGFloat anchor = 0.0;
    void (^endChunk)(void) = ^{
        NSString * shiftVar = [self indexVarName:@"anchorShift"];
        [resultString appendFormat:@"\tCGAffineTransform %@ = CGAffineTransformMakeTranslation(-%f * (%@.x - %@), 0);\n",
                shiftVar, anchor, penVar, chunkStartVar];
        [resultString appendFormat:@"\tCGPathAddPath(%@, &%@, %@);\n", textPathVar, shiftVar, chunkVar];
        [resultString appendFormat:@"\tCGPathRelease(%@);\n", chunkVar];
    };

    BOOL firstRun = YES;
    for (NSDictionary * run in runs)
    {
        NSXMLElement * element = run[@"element"];
        BOOL startsElement = [run[@"first"] boolValue] && (element != svgElement);
        NSString * x = startsElement ? [element attributeForName:@"x"].stringValue : nil;
        NSString * y = startsElement ? [element attributeForName:@"y"].stringValue : nil;

        if ((firstRun == NO) && ((x != nil) || (y != nil)))
        {
            // an absolute position starts a new text chunk
            endChunk();
            [resultString appendFormat:@"\t%@ = CGPathCreateMutable();\n", chunkVar];
        }
        if (x != nil) [resultString appendFormat:@"\t%@.x = %f;\n", penVar, x.doubleValue];
        if (y != nil) [resultString appendFormat:@"\t%@.y = %f;\n", penVar, y.doubleValue];
        if (startsElement)
        {
            [resultString appendFormat:@"\t%@.x += %f;\n\t%@.y += %f;\n",
                    penVar, [element attributeForName:@"dx"].stringValue.doubleValue,
                    penVar, [element attributeForName:@"dy"].stringValue.doubleValue];
        }
        if (firstRun || (x != nil) || (y != nil))
        {
            [resultString appendFormat:@"\t%@ = %@.x;\n", chunkStartVar, penVar];
            NSString * textAnchor = [self propertyValue:@"text-anchor" forElement:element inherited:YES];
            anchor = [textAnchor isEqualToString:@"middle"] ? 0.5 : ([textAnchor isEqualToString:@"end"] ? 1.0 : 0.0);
        }
        firstRun = NO;

        [self addTextRun:run[@"text"] element:element chunkVar:chunkVar penVar:penVar resultString:resultString];
    }
    endChunk();

    [self drawTransformedPath:svgElement pathVar:textPathVar
            currentTransformVar:currentTransformVar resultString:resultString];
    [resultString appendFormat:@"\tCGPathRelease(%@);\n", textPathVar];
}

- (void)collectTextRuns:(NSXMLElement *)element intoArray:(NSMutableArray *)runs
{
    BOOL first = YES;
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLTextKind)
        {
            [runs addObject:[@{@"element": element, @"text": child.stringValue ?: @"", @"first": @(first)} mutableCopy]];
            first = NO;
        }
        else if ((child.kind == NSXMLElementKind) && [child.name isEqualToString:@"tspan"])
        {
            [self collectTextRuns:(NSXMLElement *)child intoArray:runs];
        }
    }
}

// appends code that adds one run of glyph outlines to the chunk path and advances the pen
- (void)addTextRun:(NSString *)text element:(NSXMLElement *)element chunkVar:(NSString *)chunkVar
        penVar:(NSString *)penVar resultString:(NSMutableString *)resultString
{
    CGFloat fontSize = [self numberFromString:
            [self propertyValue:@"font-size" forElement:element inherited:YES] defaultValue:16.0];

    NSString * family = [self propertyValue:@"font-family" forElement:element inherited:YES];
    family = [family componentsSeparatedByString:@","].firstObject;
    family = [family stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\"' "]];
    NSDictionary * genericFamilies = @{@"serif": @"Times", @"sans-serif": @"Helvetica", @"monospace": @"Courier"};
    family = genericFamilies[family.lowercaseString] ?: family;
    if (family.length == 0) family = @"Times";

    NSString * weight = [self propertyValue:@"font-weight" forElement:element inherited:YES];
    NSString * style = [self propertyValue:@"font-style" forElement:element inherited:YES];
    BOOL bold = [weight hasPrefix:@"bold"] || (weight.integerValue >= 600);
    BOOL italic = [style isEqualToString:@"italic"] || [style isEqualToString:@"oblique"];
    NSString * traits = bold ? (italic ? @"NSBoldFontMask | NSItalicFontMask" : @"NSBoldFontMask")
            : (italic ? @"NSItalicFontMask" : @"0");

    NSString * (^literal)(NSString *) = ^NSString *(NSString * string) {
        string = [string stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
        return [string stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    };

    NSString * fontVar = [self indexVarName:@"font"];
    NSString * lineVar = [self indexVarName:@"textLine"];
    [resultString appendFormat:@"\tNSFont * %@ = [[NSFontManager sharedFontManager] fontWithFamily:@\"%@\" traits:%@ weight:%d size:%f];\n",
            fontVar, literal(family), traits, bold ? 9 : 5, fontSize];
    [resultString appendFormat:@"\tif (%@ == nil) { %@ = [NSFont systemFontOfSize:%f]; }\n", fontVar, fontVar, fontSize];
    [resultString appendFormat:@"\tCTLineRef %@ = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)"
            "[[NSAttributedString alloc] initWithString:@\"%@\" attributes:@{NSFontAttributeName: %@}]);\n",
            lineVar, literal(text), fontVar];
    [resultString appendFormat:
            @"\tfor (id run in (__bridge NSArray *)CTLineGetGlyphRuns(%@)) {\n"
             "\t\tCTRunRef glyphRun = (__bridge CTRunRef)run;\n"
             "\t\tCTFontRef runFont = (CTFontRef)CFDictionaryGetValue(CTRunGetAttributes(glyphRun), kCTFontAttributeName);\n"
             "\t\tfor (CFIndex i = 0; i < CTRunGetGlyphCount(glyphRun); i++) {\n"
             "\t\t\tCGGlyph glyph;\n"
             "\t\t\tCGPoint position;\n"
             "\t\t\tCTRunGetGlyphs(glyphRun, CFRangeMake(i, 1), &glyph);\n"
             "\t\t\tCTRunGetPositions(glyphRun, CFRangeMake(i, 1), &position);\n"
             "\t\t\tCGAffineTransform place = CGAffineTransformMake(1, 0, 0, -1, %@.x + position.x, %@.y - position.y);\n"
             "\t\t\tCGPathRef glyphPath = CTFontCreatePathForGlyph(runFont, glyph, &place);\n"
             "\t\t\tif (glyphPath != NULL) {\n"
             "\t\t\t\tCGPathAddPath(%@, NULL, glyphPath);\n"
             "\t\t\t\tCGPathRelease(glyphPath);\n"
             "\t\t\t}\n"
             "\t\t}\n"
             "\t}\n",
            lineVar, penVar, penVar, chunkVar];
    [resultString appendFormat:@"\t%@.x += CTLineGetTypographicBounds(%@, NULL, NULL, NULL);\n", penVar, lineVar];
    [resultString appendFormat:@"\tCFRelease(%@);\n", lineVar];
}

//==================================================================================
//	addSVGArcToPathVar:curPoint:xRadius:yRadius:xAxisRotationDegrees:largeArcFlag:sweepFlag:endPointX:endPointY:resultString:
//==================================================================================

const CGFloat kDegreesToRadiansConstant = (CGFloat)(M_PI/180.0);

-(void) addSVGArcToPathVar:(NSString *)pathVar
        curPoint:(CGPoint)curPoint
        xRadius:(CGFloat)xRadius
        yRadius:(CGFloat)yRadius
        xAxisRotationDegrees:(double)xAxisRotationDegrees
        largeArcFlag:(BOOL)largeArcFlag
        sweepFlag:(BOOL)sweepFlag
        endPointX:(CGFloat)endPointX
        endPointY:(CGFloat)endPointY
        resultString:(NSMutableString *)resultString
{
    //implementation notes http://www.w3.org/TR/SVG11/implnote.html#ArcConversionEndpointToCenter
    // adapted from https://github.com/GenerallyHelpfulSoftware/SVGgh/blob/master/SVGgh/SVG/SVGUtilities.m

	// first do first aid to the parameters to keep them in line
	
	//CGPoint curPoint = CGPathGetCurrentPoint(thePath);
    
	if(curPoint.x == endPointX && endPointY == curPoint.y)
	{ // do nothing
	}
	else if (xRadius == 0.0 || yRadius == 0.0) // not an actual arc, draw a line segment
	{
		//CGPathAddLineToPoint(thePath, NULL, endPointX, endPointY);
        [resultString appendFormat:@"CGPathAddLineToPoint(%@, NULL, %f, %f);\n", pathVar, endPointX, endPointY];
	}
	else // actually try to draw an arc
	{
		xRadius = fabs(xRadius); // make sure radius are positive
		yRadius = fabs(yRadius);
		xAxisRotationDegrees = fmod(xAxisRotationDegrees, 360.0);
		CGFloat	xAxisRotationRadians = xAxisRotationDegrees * kDegreesToRadiansConstant;
		CGFloat cosineAxisRotation = cosf(xAxisRotationRadians);
		CGFloat sineAxisRotation = sinf(xAxisRotationRadians);
		CGFloat deltaX = curPoint.x - endPointX;
		CGFloat deltaY = curPoint.y - endPointY;
        
        NSString * xAxisRotationRadiansVar = [self indexVarName:@"xAxisRotationRadians"];
        [resultString appendFormat:@"\tCGFloat %@ = %f;\n", xAxisRotationRadiansVar, (xAxisRotationDegrees * kDegreesToRadiansConstant)];
		
		// steps are from the implementation notes
		// F.6.5  Step 1: Compute (x1′, y1′)
		CGPoint	translatedCurPoint = CGPointMake(cosineAxisRotation*deltaX/2.0f + sineAxisRotation * deltaY / 2.0f,
                      -1.0f * sineAxisRotation * deltaX / 2.0f + cosineAxisRotation * deltaY / 2.0f);
		
		// (skipping to different section) F.6.6 Step 3: Ensure radii are large enough
		CGFloat	shouldBeNoMoreThanOne = translatedCurPoint.x * translatedCurPoint.x / (xRadius * xRadius) +
                translatedCurPoint.y * translatedCurPoint.y / (yRadius * yRadius);
        
		if(shouldBeNoMoreThanOne > 1.0)
		{
			xRadius *= sqrtf(shouldBeNoMoreThanOne);
			yRadius *= sqrtf(shouldBeNoMoreThanOne);
			
			shouldBeNoMoreThanOne = translatedCurPoint.x*translatedCurPoint.x/(xRadius*xRadius)
			+ translatedCurPoint.y*translatedCurPoint.y/(yRadius*yRadius);
			if(shouldBeNoMoreThanOne > 1.0) // sometimes just a bit north of 1.0000000 after first pass
			{
				shouldBeNoMoreThanOne += .000001; // making sure
				xRadius *= sqrtf(shouldBeNoMoreThanOne);
				yRadius *= sqrtf(shouldBeNoMoreThanOne);
			}
		}
		
		//CGAffineTransform	transform = CGAffineTransformIdentity;
        NSString * transformVar = [self indexVarName:@"transform"];
		[resultString appendFormat:@"\tCGAffineTransform %@ = CGAffineTransformIdentity;\n", transformVar];
        
		// back to  F.6.5   Step 2: Compute (cx′, cy′)
		double  centerScalingDivisor = xRadius * xRadius * translatedCurPoint.y * translatedCurPoint.y +
                yRadius * yRadius * translatedCurPoint.x * translatedCurPoint.x;
		double	centerScaling = 0.0;
		
		if (centerScalingDivisor != 0.0)
		{
			centerScaling = sqrt((xRadius * xRadius * yRadius * yRadius
                    - xRadius * xRadius * translatedCurPoint.y * translatedCurPoint.y
                    - yRadius * yRadius * translatedCurPoint.x * translatedCurPoint.x)
                    / centerScalingDivisor);
            
            if (centerScaling != centerScaling)
            {
                centerScaling = 0.0;
            }
            
			if (largeArcFlag == sweepFlag)
			{
				centerScaling *= -1.0;
			}
		}
		
		CGPoint translatedCenterPoint = CGPointMake(centerScaling * xRadius * translatedCurPoint.y / yRadius,
                                                    -1.0f * centerScaling * yRadius * translatedCurPoint.x / xRadius);
		
		// F.6.5  Step 3: Compute (cx, cy) from (cx′, cy′)
		CGPoint centerPoint = CGPointMake(
                (curPoint.x + endPointX) / 2.0f + cosineAxisRotation * translatedCenterPoint.x - sineAxisRotation * translatedCenterPoint.y,
                (curPoint.y + endPointY) / 2.0f + sineAxisRotation * translatedCenterPoint.x + cosineAxisRotation * translatedCenterPoint.y);
		// F.6.5   Step 4: Compute θ1 and Δθ
		
		// misusing CGPoint as a vector
		CGPoint vectorX = CGPointMake(1.0, 0.0);
		CGPoint vectorU = CGPointMake((translatedCurPoint.x - translatedCenterPoint.x) / xRadius,
									  (translatedCurPoint.y - translatedCenterPoint.y) / yRadius);
		CGPoint vectorV = CGPointMake((-1.0f * translatedCurPoint.x - translatedCenterPoint.x) / xRadius,
									  (-1.0f * translatedCurPoint.y - translatedCenterPoint.y) / yRadius);
		
		CGFloat	startAngle = CalculateVectorAngle(vectorX, vectorU);
		CGFloat	angleDelta = CalculateVectorAngle(vectorU, vectorV);
		CGFloat vectorRatio = CalculateVectorRatio(vectorU, vectorV);
		if(vectorRatio <= -1)
		{
			angleDelta = M_PI;
		}
		else if(vectorRatio >= 1.0)
		{
			angleDelta = 0.0;
		}
		
		if (sweepFlag == 0 && angleDelta > 0.0)
		{
			angleDelta = angleDelta - 2.0 * M_PI;
		}
		if (sweepFlag == 1 && angleDelta < 0.0)
		{
			angleDelta = angleDelta + 2.0 * M_PI;
		}
		
		//transform = CGAffineTransformTranslate(transform,
		//									   centerPoint.x, centerPoint.y);
		[resultString appendFormat:@"\t%@ = CGAffineTransformTranslate(%@, %f, %f);\n", transformVar, transformVar, centerPoint.x, centerPoint.y];
		
		//transform = CGAffineTransformRotate(transform, xAxisRotationRadians);
		[resultString appendFormat:@"\t%@ = CGAffineTransformRotate(%@, %@);\n", transformVar, transformVar, xAxisRotationRadiansVar];
		
		CGFloat radius = (xRadius > yRadius) ? xRadius : yRadius;
		CGFloat scaleX = (xRadius > yRadius) ? 1.0 : xRadius / yRadius;
		CGFloat scaleY = (xRadius > yRadius) ? yRadius / xRadius : 1.0;
		
		//transform = CGAffineTransformScale(transform, scaleX, scaleY);
		[resultString appendFormat:@"\t%@ = CGAffineTransformScale(%@, %f, %f);\n", transformVar, transformVar, scaleX, scaleY];
		
		//CGPathAddArc(thePath, &transform, 0.0, 0.0, radius, startAngle, startAngle+angleDelta,
		//			 !sweepFlag);
		[resultString appendFormat:@"\tCGPathAddArc(%@, &%@, 0.0, 0.0, %f, %f, %f, %ld);\n",
                pathVar, transformVar, radius, startAngle, (startAngle+angleDelta), (NSInteger)(!sweepFlag)];
	}
}

CGFloat CalculateVectorRatio(CGPoint	vector1, CGPoint vector2)
{
	CGFloat	result = vector1.x * vector2.x+vector1.y * vector2.y;
	result /= (CalculateVectorMagnitude(vector1) * CalculateVectorMagnitude(vector2));
	return result;
}

CGFloat CalculateVectorAngle(CGPoint	vector1, CGPoint vector2)
{
	CGFloat	vectorRatio = CalculateVectorRatio(vector1, vector2);
	
	CGFloat	result = acosf(fmax(-1.0, fmin(1.0, vectorRatio)));
	
	if((vector1.x*vector2.y) < (vector1.y*vector2.x))
	{
		result *= -1.0;
	}
	return result;
}

// misusing CGPoint as a vector for laziness
CGFloat CalculateVectorMagnitude(CGPoint aVector)
{
	CGFloat	result = sqrtf(aVector.x * aVector.x + aVector.y * aVector.y);
	
	
	return result;
}


//==================================================================================
//	getDecimalValueWithHex:
//==================================================================================

- (NSString *)getDecimalValueWithHex:(NSString *)hexString
{
    unichar hexHigh = [hexString characterAtIndex:0];
    unichar hexLow = [hexString characterAtIndex:1];
    
    NSInteger decimalHigh = 0;
    NSInteger decimalLow = 0;
    
    if ((hexHigh >= '0') && (hexHigh <= '9'))
    {
        decimalHigh = (hexHigh - '0') * 16;
    }
    else if ((hexHigh >= 'A') && (hexHigh <= 'F'))
    {
        decimalHigh = (hexHigh - 'A') + 10;
        decimalHigh *= 16;
    }
    else if ((hexHigh >= 'a') && (hexHigh <= 'f'))
    {
        decimalHigh = (hexHigh - 'a') + 10;
        decimalHigh *= 16;
    }

    if ((hexLow >= '0') && (hexLow <= '9'))
    {
        decimalLow = hexLow - '0';
    }
    else if ((hexLow >= 'A') && (hexLow <= 'F'))
    {
        decimalLow = (hexLow - 'A') + 10;
    
    }
    else if ((hexLow >= 'a') && (hexLow <= 'f'))
    {
        decimalLow = (hexLow - 'a') + 10;
    }

    NSInteger result = decimalHigh + decimalLow;
    NSString * resultString = [NSString stringWithFormat:@"%ld", result];
    
    return resultString;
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
//	hexColorForColorName:
//==================================================================================

- (NSString *)hexColorForColorName:(NSString *)colorName
{
    NSString * resultName = colorName;

    unichar colorFirstCharacter = [colorName characterAtIndex:0];

    if (colorFirstCharacter == '#')
    {
        if (colorName.length == 4)
        {
            unichar digit1 = [colorName characterAtIndex:1];
            unichar digit2 = [colorName characterAtIndex:2];
            unichar digit3 = [colorName characterAtIndex:3];
        
            resultName = [NSString stringWithFormat:@"#%C%C%C%C%C%C",
                    digit1, digit1, digit2, digit2, digit3, digit3];
        }
    }
    else
    {
        for (NSDictionary * aColorDictionary in self.webColorsArray)
        {
            NSString * aColorName = aColorDictionary[@"name"];
            
            if ([colorName isEqualToString:aColorName] == YES)
            {
                resultName  = aColorDictionary[@"hex"];
                break;
            }
        }
    }
    
    return resultName;
}

//==================================================================================
//	addWebColorName:hex:rgb:
//==================================================================================

- (void)addWebColorName:(NSString *)colorName hex:(NSString *)hex rgb:(NSString *)rgb
{
    NSDictionary * colorDictionary = @{@"name": colorName,
            @"hex": hex,
            @"rgb": rgb};
            
    [self.webColorsArray addObject:colorDictionary];
    
}

//==================================================================================
//	buildWebColorsArray
//==================================================================================

- (void)buildWebColorsArray
{
    self.webColorsArray = [[NSMutableArray alloc] init];

    [self addWebColorName:@"aliceblue" hex:@"#f0f8ff" rgb:@"240,248,255"];
    [self addWebColorName:@"antiquewhite" hex:@"#faebd7" rgb:@"250,235,215"];
    [self addWebColorName:@"aqua" hex:@"#00ffff" rgb:@"0,255,255"];
    [self addWebColorName:@"aquamarine" hex:@"#7fffd4" rgb:@"127,255,212"];
    [self addWebColorName:@"azure" hex:@"#f0ffff" rgb:@"240,255,255"];
    [self addWebColorName:@"beige" hex:@"#f5f5dc" rgb:@"245,245,220"];
    [self addWebColorName:@"bisque" hex:@"#ffe4c4" rgb:@"255,228,196"];
    [self addWebColorName:@"black" hex:@"#000000" rgb:@"0,0,0"];
    [self addWebColorName:@"blanchedalmond" hex:@"#ffebcd" rgb:@"255,235,205"];
    [self addWebColorName:@"blue" hex:@"#0000ff" rgb:@"0,0,255"];
    [self addWebColorName:@"blueviolet" hex:@"#8a2be2" rgb:@"138,43,226"];
    [self addWebColorName:@"brown" hex:@"#a52a2a" rgb:@"165,42,42"];
    [self addWebColorName:@"burlywood" hex:@"#deb887" rgb:@"222,184,135"];
    [self addWebColorName:@"cadetblue" hex:@"#5f9ea0" rgb:@"95,158,160"];
    [self addWebColorName:@"chartreuse" hex:@"#7fff00" rgb:@"127,255,0"];
    [self addWebColorName:@"chocolate" hex:@"#d2691e" rgb:@"210,105,30"];
    [self addWebColorName:@"coral" hex:@"#ff7f50" rgb:@"255,127,80"];
    [self addWebColorName:@"cornflowerblue" hex:@"#6495ed" rgb:@"100,149,237"];
    [self addWebColorName:@"cornsilk" hex:@"#fff8dc" rgb:@"255,248,220"];
    [self addWebColorName:@"crimson" hex:@"#dc143c" rgb:@"220,20,60"];
    [self addWebColorName:@"cyan" hex:@"#00ffff" rgb:@"0,255,255"];
    [self addWebColorName:@"darkblue" hex:@"#00008b" rgb:@"0,0,139"];
    [self addWebColorName:@"darkcyan" hex:@"#008b8b" rgb:@"0,139,139"];
    [self addWebColorName:@"darkgoldenrod" hex:@"#b8860b" rgb:@"184,134,11"];
    [self addWebColorName:@"darkgray" hex:@"#a9a9a9" rgb:@"169,169,169"];
    [self addWebColorName:@"darkgreen" hex:@"#006400" rgb:@"0,100,0"];
    [self addWebColorName:@"darkgrey" hex:@"#a9a9a9" rgb:@"169,169,169"];
    [self addWebColorName:@"darkkhaki" hex:@"#bdb76b" rgb:@"189,183,107"];
    [self addWebColorName:@"darkmagenta" hex:@"#8b008b" rgb:@"139,0,139"];
    [self addWebColorName:@"darkolivegreen" hex:@"#556b2f" rgb:@"85,107,47"];
    [self addWebColorName:@"darkorange" hex:@"#ff8c00" rgb:@"255,140,0"];
    [self addWebColorName:@"darkorchid" hex:@"#9932cc" rgb:@"153,50,204"];
    [self addWebColorName:@"darkred" hex:@"#8b0000" rgb:@"139,0,0"];
    [self addWebColorName:@"darksalmon" hex:@"#e9967a" rgb:@"233,150,122"];
    [self addWebColorName:@"darkseagreen" hex:@"#8fbc8f" rgb:@"143,188,143"];
    [self addWebColorName:@"darkslateblue" hex:@"#483d8b" rgb:@"72,61,139"];
    [self addWebColorName:@"darkslategray" hex:@"#2f4f4f" rgb:@"47,79,79"];
    [self addWebColorName:@"darkslategrey" hex:@"#2f4f4f" rgb:@"47,79,79"];
    [self addWebColorName:@"darkturquoise" hex:@"#00ced1" rgb:@"0,206,209"];
    [self addWebColorName:@"darkviolet" hex:@"#9400d3" rgb:@"148,0,211"];
    [self addWebColorName:@"deeppink" hex:@"#ff1493" rgb:@"255,20,147"];
    [self addWebColorName:@"deepskyblue" hex:@"#00bfff" rgb:@"0,191,255"];
    [self addWebColorName:@"dimgray" hex:@"#696969" rgb:@"105,105,105"];
    [self addWebColorName:@"dimgrey" hex:@"#696969" rgb:@"105,105,105"];
    [self addWebColorName:@"dodgerblue" hex:@"#1e90ff" rgb:@"30,144,255"];
    [self addWebColorName:@"firebrick" hex:@"#b22222" rgb:@"178,34,34"];
    [self addWebColorName:@"floralwhite" hex:@"#fffaf0" rgb:@"255,250,240"];
    [self addWebColorName:@"forestgreen" hex:@"#228b22" rgb:@"34,139,34"];
    [self addWebColorName:@"fuchsia" hex:@"#ff00ff" rgb:@"255,0,255"];
    [self addWebColorName:@"gainsboro" hex:@"#dcdcdc" rgb:@"220,220,220"];
    [self addWebColorName:@"ghostwhite" hex:@"#f8f8ff" rgb:@"248,248,255"];
    [self addWebColorName:@"gold" hex:@"#ffd700" rgb:@"255,215,0"];
    [self addWebColorName:@"goldenrod" hex:@"#daa520" rgb:@"218,165,32"];
    [self addWebColorName:@"gray" hex:@"#808080" rgb:@"128,128,128"];
    [self addWebColorName:@"green" hex:@"#008000" rgb:@"0,128,0"];
    [self addWebColorName:@"greenyellow" hex:@"#adff2f" rgb:@"173,255,47"];
    [self addWebColorName:@"grey" hex:@"#808080" rgb:@"128,128,128"];
    [self addWebColorName:@"honeydew" hex:@"#f0fff0" rgb:@"240,255,240"];
    [self addWebColorName:@"hotpink" hex:@"#ff69b4" rgb:@"255,105,180"];
    [self addWebColorName:@"indianred" hex:@"#cd5c5c" rgb:@"205,92,92"];
    [self addWebColorName:@"indigo" hex:@"#4b0082" rgb:@"75,0,130"];
    [self addWebColorName:@"ivory" hex:@"#fffff0" rgb:@"255,255,240"];
    [self addWebColorName:@"khaki" hex:@"#f0e68c" rgb:@"240,230,140"];
    [self addWebColorName:@"lavender" hex:@"#e6e6fa" rgb:@"230,230,250"];
    [self addWebColorName:@"lavenderblush" hex:@"#fff0f5" rgb:@"255,240,245"];
    [self addWebColorName:@"lawngreen" hex:@"#7cfc00" rgb:@"124,252,0"];
    [self addWebColorName:@"lemonchiffon" hex:@"#fffacd" rgb:@"255,250,205"];
    [self addWebColorName:@"lightblue" hex:@"#add8e6" rgb:@"173,216,230"];
    [self addWebColorName:@"lightcoral" hex:@"#f08080" rgb:@"240,128,128"];
    [self addWebColorName:@"lightcyan" hex:@"#e0ffff" rgb:@"224,255,255"];
    [self addWebColorName:@"lightgoldenrodyellow" hex:@"#fafad2" rgb:@"250,250,210"];
    [self addWebColorName:@"lightgray" hex:@"#d3d3d3" rgb:@"211,211,211"];
    [self addWebColorName:@"lightgreen" hex:@"#90ee90" rgb:@"144,238,144"];
    [self addWebColorName:@"lightgrey" hex:@"#d3d3d3" rgb:@"211,211,211"];
    [self addWebColorName:@"lightpink" hex:@"#ffb6c1" rgb:@"255,182,193"];
    [self addWebColorName:@"lightsalmon" hex:@"#ffa07a" rgb:@"255,160,122"];
    [self addWebColorName:@"lightseagreen" hex:@"#20b2aa" rgb:@"32,178,170"];
    [self addWebColorName:@"lightskyblue" hex:@"#87cefa" rgb:@"135,206,250"];
    [self addWebColorName:@"lightslategray" hex:@"#778899" rgb:@"119,136,153"];
    [self addWebColorName:@"lightslategrey" hex:@"#778899" rgb:@"119,136,153"];
    [self addWebColorName:@"lightsteelblue" hex:@"#b0c4de" rgb:@"176,196,222"];
    [self addWebColorName:@"lightyellow" hex:@"#ffffe0" rgb:@"255,255,224"];
    [self addWebColorName:@"lime" hex:@"#00ff00" rgb:@"0,255,0"];
    [self addWebColorName:@"limegreen" hex:@"#32cd32" rgb:@"50,205,50"];
    [self addWebColorName:@"linen" hex:@"#faf0e6" rgb:@"250,240,230"];
    [self addWebColorName:@"magenta" hex:@"#ff00ff" rgb:@"255,0,255"];
    [self addWebColorName:@"maroon" hex:@"#800000" rgb:@"128,0,0"];
    [self addWebColorName:@"mediumaquamarine" hex:@"#66cdaa" rgb:@"102,205,170"];
    [self addWebColorName:@"mediumblue" hex:@"#0000cd" rgb:@"0,0,205"];
    [self addWebColorName:@"mediumorchid" hex:@"#ba55d3" rgb:@"186,85,211"];
    [self addWebColorName:@"mediumpurple" hex:@"#9370db" rgb:@"147,112,219"];
    [self addWebColorName:@"mediumseagreen" hex:@"#3cb371" rgb:@"60,179,113"];
    [self addWebColorName:@"mediumslateblue" hex:@"#7b68ee" rgb:@"123,104,238"];
    [self addWebColorName:@"mediumspringgreen" hex:@"#00fa9a" rgb:@"0,250,154"];
    [self addWebColorName:@"mediumturquoise" hex:@"#48d1cc" rgb:@"72,209,204"];
    [self addWebColorName:@"mediumvioletred" hex:@"#c71585" rgb:@"199,21,133"];
    [self addWebColorName:@"midnightblue" hex:@"#191970" rgb:@"25,25,112"];
    [self addWebColorName:@"mintcream" hex:@"#f5fffa" rgb:@"245,255,250"];
    [self addWebColorName:@"mistyrose" hex:@"#ffe4e1" rgb:@"255,228,225"];
    [self addWebColorName:@"moccasin" hex:@"#ffe4b5" rgb:@"255,228,181"];
    [self addWebColorName:@"navajowhite" hex:@"#ffdead" rgb:@"255,222,173"];
    [self addWebColorName:@"navy" hex:@"#000080" rgb:@"0,0,128"];
    [self addWebColorName:@"oldlace" hex:@"#fdf5e6" rgb:@"253,245,230"];
    [self addWebColorName:@"olive" hex:@"#808000" rgb:@"128,128,0"];
    [self addWebColorName:@"olivedrab" hex:@"#6b8e23" rgb:@"107,142,35"];
    [self addWebColorName:@"orange" hex:@"#ffa500" rgb:@"255,165,0"];
    [self addWebColorName:@"orangered" hex:@"#ff4500" rgb:@"255,69,0"];
    [self addWebColorName:@"orchid" hex:@"#da70d6" rgb:@"218,112,214"];
    [self addWebColorName:@"palegoldenrod" hex:@"#eee8aa" rgb:@"238,232,170"];
    [self addWebColorName:@"palegreen" hex:@"#98fb98" rgb:@"152,251,152"];
    [self addWebColorName:@"paleturquoise" hex:@"#afeeee" rgb:@"175,238,238"];
    [self addWebColorName:@"palevioletred" hex:@"#db7093" rgb:@"219,112,147"];
    [self addWebColorName:@"papayawhip" hex:@"#ffefd5" rgb:@"255,239,213"];
    [self addWebColorName:@"peachpuff" hex:@"#ffdab9" rgb:@"255,218,185"];
    [self addWebColorName:@"peru" hex:@"#cd853f" rgb:@"205,133,63"];
    [self addWebColorName:@"pink" hex:@"#ffc0cb" rgb:@"255,192,203"];
    [self addWebColorName:@"plum" hex:@"#dda0dd" rgb:@"221,160,221"];
    [self addWebColorName:@"powderblue" hex:@"#b0e0e6" rgb:@"176,224,230"];
    [self addWebColorName:@"purple" hex:@"#800080" rgb:@"128,0,128"];
    [self addWebColorName:@"red" hex:@"#ff0000" rgb:@"255,0,0"];
    [self addWebColorName:@"rosybrown" hex:@"#bc8f8f" rgb:@"188,143,143"];
    [self addWebColorName:@"royalblue" hex:@"#4169e1" rgb:@"65,105,225"];
    [self addWebColorName:@"saddlebrown" hex:@"#8b4513" rgb:@"139,69,19"];
    [self addWebColorName:@"salmon" hex:@"#fa8072" rgb:@"250,128,114"];
    [self addWebColorName:@"sandybrown" hex:@"#f4a460" rgb:@"244,164,96"];
    [self addWebColorName:@"seagreen" hex:@"#2e8b57" rgb:@"46,139,87"];
    [self addWebColorName:@"seashell" hex:@"#fff5ee" rgb:@"255,245,238"];
    [self addWebColorName:@"sienna" hex:@"#a0522d" rgb:@"160,82,45"];
    [self addWebColorName:@"silver" hex:@"#c0c0c0" rgb:@"192,192,192"];
    [self addWebColorName:@"skyblue" hex:@"#87ceeb" rgb:@"135,206,235"];
    [self addWebColorName:@"slateblue" hex:@"#6a5acd" rgb:@"106,90,205"];
    [self addWebColorName:@"slategray" hex:@"#708090" rgb:@"112,128,144"];
    [self addWebColorName:@"slategrey" hex:@"#708090" rgb:@"112,128,144"];
    [self addWebColorName:@"snow" hex:@"#fffafa" rgb:@"255,250,250"];
    [self addWebColorName:@"springgreen" hex:@"#00ff7f" rgb:@"0,255,127"];
    [self addWebColorName:@"steelblue" hex:@"#4682b4" rgb:@"70,130,180"];
    [self addWebColorName:@"tan" hex:@"#d2b48c" rgb:@"210,180,140"];
    [self addWebColorName:@"teal" hex:@"#008080" rgb:@"0,128,128"];
    [self addWebColorName:@"thistle" hex:@"#d8bfd8" rgb:@"216,191,216"];
    [self addWebColorName:@"tomato" hex:@"#ff6347" rgb:@"255,99,71"];
    [self addWebColorName:@"turquoise" hex:@"#40e0d0" rgb:@"64,224,208"];
    [self addWebColorName:@"violet" hex:@"#ee82ee" rgb:@"238,130,238"];
    [self addWebColorName:@"wheat" hex:@"#f5deb3" rgb:@"245,222,179"];
    [self addWebColorName:@"white" hex:@"#ffffff" rgb:@"255,255,255"];
    [self addWebColorName:@"whitesmoke" hex:@"#f5f5f5" rgb:@"245,245,245"];
    [self addWebColorName:@"yellow" hex:@"#ffff00" rgb:@"255,255,0"];
    [self addWebColorName:@"yellowgreen" hex:@"#9acd32" rgb:@"154,205,50"];
}


@end
