//
//  PieChartGenerator.m
//  PieChartGenerator
//
//  Created by Douglas Ward on 10/5/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "PieChartGenerator.h"
#import "PieChartGeneratorWindowController.h"

@implementation PieChartGenerator

//==================================================================================
//	pluginMenuTitle
//==================================================================================

- (NSString *)pluginMenuTitle
{
    return @"Pie Chart Generator";    // override for menu plugins
}

//==================================================================================
//	isMenuPlugIn
//==================================================================================

- (BOOL) isMenuPlugIn
{
    return YES;
}

//==================================================================================
//	beginMenuPlugInForSelectedXMLItems:
//==================================================================================

- (BOOL)beginMenuPlugIn
{
    // for menu plug-ins
    if (pieChartGeneratorWindowController.window == NULL)
    {
        NSString * pluginNameString = self.className;
        NSArray * topLevelObjects = NULL;

        NSString * bundlePath = [NSBundle bundleForClass:[self class]].bundlePath;

        NSBundle * pluginBundle = [NSBundle bundleWithPath:bundlePath];

        BOOL result = [pluginBundle loadNibNamed:pluginNameString owner:self topLevelObjects:&topLevelObjects];
        #pragma unused(result)
    }

    [[NSApplication sharedApplication] runModalForWindow:pieChartGeneratorWindowController.window];

    return YES;
}

//==================================================================================
//	createPieChartWithValues:centerX:centerY:radius:
//==================================================================================

- (void)createPieChartWithValues:(NSString *)pieChartValuesString
        centerX:(NSString *)centerXString centerY:(NSString *)centerYString
        radius:(NSString *)radiusString
{
    NSCharacterSet * arrayCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@" ,;\n\r"];
    NSArray * unfilteredValuesArray = [pieChartValuesString componentsSeparatedByCharactersInSet:arrayCharacterSet];
    
    NSMutableArray * valuesArray = [NSMutableArray array];
    
    for (NSString * aValue in unfilteredValuesArray)
    {
        if (aValue.floatValue > 0.0f)
        {
            [valuesArray addObject:aValue];
        }
    }

    double valuesTotal = 0;
    for (NSString * aValue in valuesArray)
    {
        valuesTotal += aValue.floatValue;
    }
    if (valuesArray.count == 0)
    {
        NSBeep();
        return;
    }

    float centerX = centerXString.floatValue;
    float centerY = centerYString.floatValue;
    float radius = radiusString.floatValue;

    NSXMLElement * pieChartGroupElement = [[NSXMLElement alloc] initWithName:@"g"];
    [pieChartGroupElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:@"pieChart"]];

    NSArray * colors = @[@"red", @"green", @"blue"];
    double endValue = 0;

    for (NSInteger i = 0; i < valuesArray.count; i++)
    {
        double startValue = endValue;
        endValue += [valuesArray[i] floatValue];

        double startAngle = 2 * M_PI * startValue / valuesTotal;
        double endAngle = 2 * M_PI * endValue / valuesTotal;

        double x1 = centerX + radius * cos(startAngle);
        double y1 = centerY + radius * sin(startAngle);
        double x2 = centerX + radius * cos(endAngle);
        double y2 = centerY + radius * sin(endAngle);

        NSString * segmentString = NULL;
        if (valuesArray.count == 1)
        {
            // An arc with the same start and end draws nothing, so a full circle needs two
            segmentString = [NSString stringWithFormat:@"M%f,%f A%f,%f 0 0,1 %f,%f A%f,%f 0 0,1 %f,%f z",
                    x1, y1, radius, radius, centerX - radius, centerY, radius, radius, x1, y1];
        }
        else
        {
            int largeArc = (endAngle - startAngle > M_PI) ? 1 : 0;
            segmentString = [NSString stringWithFormat:@"M%f,%f L%f,%f A%f,%f 0 %d,1 %f,%f z",
                    centerX, centerY, x1, y1, radius, radius, largeArc, x2, y2];
        }

        NSArray * attributes = @[@"stroke", @"black", @"stroke-width", @"1", @"fill", colors[i % colors.count],
                @"id", @"chartSegment", @"d", segmentString];
        NSXMLElement * pathElement = [[NSXMLElement alloc] initWithName:@"path"];
        for (NSInteger j = 0; j < attributes.count; j += 2)
        {
            [pathElement addAttribute:[NSXMLNode attributeWithName:attributes[j] stringValue:attributes[j + 1]]];
        }
        [pieChartGroupElement addChild:pathElement];
    }

    [self addGeneratedElement:pieChartGroupElement actionName:@"Generate Pie Chart"];
}

@end
