//
//  PathTextGenerator.m
//  PathTextGenerator
//
//  Created by Douglas Ward on 9/25/17.
//  Copyright © 2017 ArkPhone LLC. All rights reserved.
//

//  based on -
//  TextToSvgPath
//
//  Created by Garth Minette on 7/24/11.
//  Copyright 2011 Belfry DevWorks. All rights reserved.
//

#import "PathTextGenerator.h"
#import "PathTextGeneratorWindowController.h"
#import "NSBezierPath+EMMBezierPath.h"

@implementation PathTextGenerator

//==================================================================================
//	pluginMenuTitle
//==================================================================================

- (NSString *)pluginMenuTitle
{
    return @"Path Text Generator";    // override for menu plugins
}

//==================================================================================
//	isMenuPlugIn
//==================================================================================

- (BOOL) isMenuPlugIn
{
    return YES;
}

//==================================================================================
//	beginMenuPlugIn
//==================================================================================

- (BOOL)beginMenuPlugIn
{
    // for menu plug-ins
    if (pathTextGeneratorWindowController.window == NULL)
    {
        NSString * pluginNameString = self.className;
        NSArray * topLevelObjects = NULL;

        NSString * bundlePath = [NSBundle bundleForClass:[self class]].bundlePath;

        NSBundle * pluginBundle = [NSBundle bundleWithPath:bundlePath];

        BOOL result = [pluginBundle loadNibNamed:pluginNameString owner:self topLevelObjects:&topLevelObjects];
        #pragma unused(result)
    }
    
    [pathTextGeneratorWindowController setupFontsBrowser];

    [[NSApplication sharedApplication] runModalForWindow:pathTextGeneratorWindowController.window];

    return YES;
}

//==================================================================================
//	pathDataForBezierPath:
//==================================================================================

- (NSString *)pathDataForBezierPath:(NSBezierPath *)bezierPath
{
    NSMutableString * outStr = [NSMutableString string];
    NSInteger elements = [bezierPath elementCount];
    for (NSInteger i = 0; i < elements; i++)
    {
        NSPoint points[3];

        if (i != 0)
        {
            [outStr appendString:@" "];
        }
        switch ([bezierPath elementAtIndex:i associatedPoints:points])
        {
            case NSBezierPathElementMoveTo:
                if (i < elements-1)
                {
                    [outStr appendFormat:@"M %.1f %.1f", points[0].x, points[0].y];
                }
                break;
            case NSBezierPathElementLineTo:
                [outStr appendFormat:@"L %.1f %.1f", points[0].x, points[0].y];
                break;
            case NSBezierPathElementCubicCurveTo:
                [outStr appendFormat:@"C %.1f %.1f %.1f %.1f %.1f %.1f",
                    points[0].x, points[0].y,
                    points[1].x, points[1].y,
                    points[2].x, points[2].y];
                break;
            case NSBezierPathElementQuadraticCurveTo:
                [outStr appendFormat:@"Q %.1f %.1f %.1f %.1f",
                    points[0].x, points[0].y,
                    points[1].x, points[1].y];
                break;
            case NSBezierPathElementClosePath:
                [outStr appendString:@"Z"];
                break;
        }
    }
    return outStr;
}

//==================================================================================
//	createPathWithString:font:originX:originY:
//==================================================================================

- (void)createPathWithString:(NSString *)pathTextString font:(NSFont *)font
        originX:(float)originX originY:(float)originY
{
    NSBezierPath * bezierPath = [NSBezierPath bezierPath];
    [bezierPath moveToPoint:(NSPoint){originX, -originY}];
    [bezierPath appendBezierPathWithString:pathTextString font:font];
    [bezierPath transformIntoSVGCoordinateSpaceWithOffset:NSMakePoint(0, 0)];

    [self addGroupWithPathData:@[[self pathDataForBezierPath:bezierPath]]];
}

//==================================================================================
//	createMultiplePathsWithString:font:originX:originY:
//==================================================================================

- (void)createMultiplePathsWithString:(NSString *)pathTextString font:(NSFont *)font
        originX:(float)originX originY:(float)originY
{
    NSMutableArray<NSString *> * pathDataArray = [NSMutableArray array];
    __block NSPoint currentPoint = (NSPoint){originX, -originY};

    // a character such as an emoji can have more than one unichar
    [pathTextString enumerateSubstringsInRange:NSMakeRange(0, pathTextString.length)
            options:NSStringEnumerationByComposedCharacterSequences
            usingBlock:^(NSString * aCharString, NSRange range, NSRange enclosingRange, BOOL * stop)
    {
        NSBezierPath * bezierPath = [NSBezierPath bezierPath];
        [bezierPath moveToPoint:NSMakePoint(currentPoint.x, 0)];
        currentPoint.x += [bezierPath appendBezierPathWithString:aCharString font:font];
        [bezierPath transformIntoSVGCoordinateSpaceWithOffset:currentPoint];

        [pathDataArray addObject:[self pathDataForBezierPath:bezierPath]];
    }];

    [self addGroupWithPathData:pathDataArray];
}

//==================================================================================
//	addGroupWithPathData:
//==================================================================================

- (void)addGroupWithPathData:(NSArray<NSString *> *)pathDataArray
{
    NSXMLElement * textPathGroupElement = [[NSXMLElement alloc] initWithName:@"g"];
    [textPathGroupElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:@"textToPathGroup"]];

    for (NSString * pathData in pathDataArray)
    {
        NSXMLElement * pathElement = [self newPathElement];
        [pathElement addAttribute:[NSXMLNode attributeWithName:@"d" stringValue:pathData]];
        [pathElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:@"textToPath-"]];
        [textPathGroupElement addChild:pathElement];
    }

    [self addGeneratedElement:textPathGroupElement actionName:@"Generate Path Text"];
}

//==================================================================================
//	newPathElement
//==================================================================================

- (NSXMLElement *)newPathElement
{
    NSXMLElement * pathElement = [[NSXMLElement alloc] init];
    pathElement.name = @"path";
    
    NSXMLNode * strokeAttribute = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    strokeAttribute.name = @"stroke";
    strokeAttribute.stringValue = @"none";
    [pathElement addAttribute:strokeAttribute];

    NSXMLNode * strokeWidthAttribute = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    strokeWidthAttribute.name = @"stroke-width";
    strokeWidthAttribute.stringValue = @"1";
    [pathElement addAttribute:strokeWidthAttribute];

    NSXMLNode * fillAttribute = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    fillAttribute.name = @"fill";
    fillAttribute.stringValue = @"black";
    [pathElement addAttribute:fillAttribute];

    NSXMLNode * transformAttribute = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    transformAttribute.name = @"transform";
    transformAttribute.stringValue = @"";
    [pathElement addAttribute:transformAttribute];

    return pathElement;
}



@end
