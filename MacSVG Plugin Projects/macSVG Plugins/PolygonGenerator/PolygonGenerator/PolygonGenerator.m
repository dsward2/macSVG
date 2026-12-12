//
//  PolygonGenerator.m
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "PolygonGenerator.h"
#import "PolygonGeneratorWindowController.h"

@implementation PolygonGenerator

//==================================================================================
//	pluginMenuTitle
//==================================================================================

- (NSString *)pluginMenuTitle
{
    return @"Polygon Generator";
}

//==================================================================================
//	isMenuPlugIn
//==================================================================================

- (BOOL)isMenuPlugIn
{
    return YES;
}

//==================================================================================
//	beginMenuPlugIn
//==================================================================================

- (BOOL)beginMenuPlugIn
{
    if (polygonGeneratorWindowController.window == NULL)
    {
        NSBundle * pluginBundle = [NSBundle bundleForClass:[self class]];
        NSArray * topLevelObjects = NULL;
        [pluginBundle loadNibNamed:self.className owner:self topLevelObjects:&topLevelObjects];
    }

    if (polygonGeneratorWindowController.window == NULL)
    {
        return NO;
    }

    [polygonGeneratorWindowController prepareForDisplay];

    [[NSApplication sharedApplication] runModalForWindow:polygonGeneratorWindowController.window];

    return YES;
}

//==================================================================================
//	pointsStringForSides:star:center:radius:innerRadius:rotation:
//==================================================================================

+ (NSString *)formatCoordinate:(double)value
{
    NSString * string = [NSString stringWithFormat:@"%.3f", value];
    while ([string hasSuffix:@"0"])
    {
        string = [string substringToIndex:string.length - 1];
    }
    if ([string hasSuffix:@"."])
    {
        string = [string substringToIndex:string.length - 1];
    }
    if ([string isEqualToString:@"-0"])
    {
        string = @"0";
    }
    return string;
}

// The first vertex points up when rotation is zero; positive rotation is clockwise.
// A star alternates between radius and innerRadius, so it has sides * 2 vertices.
+ (NSString *)pointsStringForSides:(NSInteger)sides star:(BOOL)star center:(NSPoint)center
        radius:(double)radius innerRadius:(double)innerRadius rotation:(double)rotation
{
    NSInteger vertexCount = star ? sides * 2 : sides;
    NSMutableArray * points = [NSMutableArray arrayWithCapacity:vertexCount];

    for (NSInteger i = 0; i < vertexCount; i++)
    {
        double angle = ((-90.0 + rotation) + (360.0 * i / vertexCount)) * M_PI / 180.0;
        double r = (star && (i % 2 == 1)) ? innerRadius : radius;
        NSString * x = [self formatCoordinate:center.x + r * cos(angle)];
        NSString * y = [self formatCoordinate:center.y + r * sin(angle)];
        [points addObject:[NSString stringWithFormat:@"%@,%@", x, y]];
    }

    return [points componentsJoinedByString:@" "];
}

//==================================================================================
//	documentCenter
//==================================================================================

- (NSPoint)documentCenter
{
    NSXMLElement * rootElement = self.svgXmlDocument.rootElement;

    NSString * viewBox = [rootElement attributeForName:@"viewBox"].stringValue;
    NSArray * parts = [viewBox componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@" ,\t\n\r"]];
    parts = [parts filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    if (parts.count == 4)
    {
        return NSMakePoint([parts[0] doubleValue] + [parts[2] doubleValue] / 2.0,
                [parts[1] doubleValue] + [parts[3] doubleValue] / 2.0);
    }

    // percentage sizes say nothing about the coordinate space
    NSString * width = [rootElement attributeForName:@"width"].stringValue;
    NSString * height = [rootElement attributeForName:@"height"].stringValue;
    double x = 100;
    double y = 100;
    if (width.doubleValue > 0 && [width hasSuffix:@"%"] == NO)
    {
        x = width.doubleValue / 2.0;
    }
    if (height.doubleValue > 0 && [height hasSuffix:@"%"] == NO)
    {
        y = height.doubleValue / 2.0;
    }
    return NSMakePoint(x, y);
}

//==================================================================================
//	createPolygonWithPoints:fill:stroke:strokeWidth:
//==================================================================================

- (void)createPolygonWithPoints:(NSString *)pointsString fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth
{
    NSXMLElement * polygonElement = [[NSXMLElement alloc] initWithName:@"polygon"];

    NSString * idString = [self.macSVGPluginCallbacks uniqueIDForElementTagName:@"polygon" pendingIDs:NULL];
    [polygonElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:idString]];
    [polygonElement addAttribute:[NSXMLNode attributeWithName:@"points" stringValue:pointsString]];
    [polygonElement addAttribute:[NSXMLNode attributeWithName:@"fill" stringValue:fill]];
    [polygonElement addAttribute:[NSXMLNode attributeWithName:@"stroke" stringValue:stroke]];
    [polygonElement addAttribute:[NSXMLNode attributeWithName:@"stroke-width" stringValue:strokeWidth]];

    [self assignMacsvgidsForNode:polygonElement];

    // Append to a selected <g> or <svg>; otherwise insert after the selected element,
    // within its nearest <g> or <svg> ancestor.
    NSXMLElement * parentElement = self.svgXmlDocument.rootElement;
    NSInteger childIndex = -1;

    NSInteger selectedRow = self.svgXmlOutlineView.selectedRow;
    if (selectedRow != -1)
    {
        NSXMLNode * node = [self.svgXmlOutlineView itemAtRow:selectedRow];
        NSXMLNode * childNode = NULL;
        while (node != NULL)
        {
            if (node.kind == NSXMLElementKind &&
                    ([node.name isEqualToString:@"g"] || [node.name isEqualToString:@"svg"]))
            {
                parentElement = (NSXMLElement *)node;
                if (childNode != NULL)
                {
                    childIndex = childNode.index + 1;
                }
                break;
            }
            childNode = node;
            node = node.parent;
        }
    }

    [self.macSVGPluginCallbacks pushUndoRedoDocumentChanges];

    if (childIndex != -1 && childIndex < parentElement.childCount)
    {
        [parentElement insertChild:polygonElement atIndex:childIndex];
    }
    else
    {
        [parentElement addChild:polygonElement];
    }

    [self updateDocumentViews];
}

@end
