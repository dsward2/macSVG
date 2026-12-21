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
//	gear, spiral and hexagon grid geometry
//==================================================================================

// Angles are in degrees, clockwise from straight up
+ (NSString *)pointAtAngle:(double)degrees radius:(double)radius center:(NSPoint)center
{
    double angle = (degrees - 90.0) * M_PI / 180.0;
    return [NSString stringWithFormat:@"%@,%@",
            [self formatCoordinate:center.x + radius * cos(angle)],
            [self formatCoordinate:center.y + radius * sin(angle)]];
}

// Straight-sided teeth, the first one centered at the top. A hole is a second subpath.
+ (NSString *)gearPathStringWithTeeth:(NSInteger)teeth center:(NSPoint)center radius:(double)radius
        rootRadius:(double)rootRadius holeRadius:(double)holeRadius rotation:(double)rotation
{
    double pitch = 360.0 / teeth;
    NSMutableArray * points = [NSMutableArray arrayWithCapacity:teeth * 4];
    for (NSInteger i = 0; i < teeth; i++)
    {
        double middle = rotation + pitch * i;
        [points addObject:[self pointAtAngle:middle - pitch * 0.30 radius:rootRadius center:center]];
        [points addObject:[self pointAtAngle:middle - pitch * 0.17 radius:radius center:center]];
        [points addObject:[self pointAtAngle:middle + pitch * 0.17 radius:radius center:center]];
        [points addObject:[self pointAtAngle:middle + pitch * 0.30 radius:rootRadius center:center]];
    }

    NSMutableString * path = [NSMutableString stringWithFormat:@"M%@ L%@ Z",
            points.firstObject,
            [[points subarrayWithRange:NSMakeRange(1, points.count - 1)] componentsJoinedByString:@" L"]];

    if (holeRadius > 0)
    {
        NSString * r = [self formatCoordinate:holeRadius];
        NSString * y = [self formatCoordinate:center.y];
        NSString * right = [self formatCoordinate:center.x + holeRadius];
        NSString * left = [self formatCoordinate:center.x - holeRadius];
        [path appendFormat:@" M%@,%@ A%@,%@ 0 1 0 %@,%@ A%@,%@ 0 1 0 %@,%@ Z",
                right, y, r, r, left, y, r, r, right, y];
    }

    return path;
}

// Archimedean spiral drawn clockwise as cubic curves, eight or more per turn
+ (NSString *)spiralPathStringWithTurns:(double)turns center:(NSPoint)center radius:(double)radius
        startRadius:(double)startRadius rotation:(double)rotation
{
    double totalAngle = turns * 2.0 * M_PI;
    NSInteger segments = (NSInteger)ceil(turns * 8.0);
    double step = totalAngle / segments;
    double growth = (radius - startRadius) / totalAngle;    // radius change per radian
    double start = (rotation - 90.0) * M_PI / 180.0;

    NSMutableString * path = [NSMutableString string];
    NSPoint previousPoint = NSZeroPoint;
    NSPoint previousTangent = NSZeroPoint;

    for (NSInteger i = 0; i <= segments; i++)
    {
        double angle = start + step * i;
        double r = startRadius + growth * step * i;
        NSPoint point = NSMakePoint(center.x + r * cos(angle), center.y + r * sin(angle));
        NSPoint tangent = NSMakePoint(growth * cos(angle) - r * sin(angle),
                growth * sin(angle) + r * cos(angle));

        if (i == 0)
        {
            [path appendFormat:@"M%@,%@", [self formatCoordinate:point.x], [self formatCoordinate:point.y]];
        }
        else
        {
            [path appendFormat:@" C%@,%@ %@,%@ %@,%@",
                    [self formatCoordinate:previousPoint.x + previousTangent.x * step / 3.0],
                    [self formatCoordinate:previousPoint.y + previousTangent.y * step / 3.0],
                    [self formatCoordinate:point.x - tangent.x * step / 3.0],
                    [self formatCoordinate:point.y - tangent.y * step / 3.0],
                    [self formatCoordinate:point.x], [self formatCoordinate:point.y]];
        }

        previousPoint = point;
        previousTangent = tangent;
    }

    return path;
}

// Pointy-topped hexagons with odd rows shifted half a cell. The gap is the space between
// neighbors. The whole grid is centered on center and rotated around it.
+ (NSArray *)hexagonGridPointsStringsWithColumns:(NSInteger)columns rows:(NSInteger)rows
        center:(NSPoint)center radius:(double)radius gap:(double)gap rotation:(double)rotation
{
    double pitchRadius = radius + gap / sqrt(3.0);
    double columnWidth = sqrt(3.0) * pitchRadius;
    double rowHeight = 1.5 * pitchRadius;
    double width = (columns - 1) * columnWidth + (rows > 1 ? columnWidth / 2.0 : 0);
    double height = (rows - 1) * rowHeight;
    double turn = rotation * M_PI / 180.0;

    NSMutableArray * cells = [NSMutableArray arrayWithCapacity:columns * rows];
    for (NSInteger row = 0; row < rows; row++)
    {
        for (NSInteger column = 0; column < columns; column++)
        {
            double x = column * columnWidth + (row % 2) * columnWidth / 2.0 - width / 2.0;
            double y = row * rowHeight - height / 2.0;
            NSPoint cellCenter = NSMakePoint(center.x + x * cos(turn) - y * sin(turn),
                    center.y + x * sin(turn) + y * cos(turn));
            [cells addObject:[self pointsStringForSides:6 star:NO center:cellCenter
                    radius:radius innerRadius:0 rotation:rotation]];
        }
    }
    return cells;
}

//==================================================================================
//	arrow, cross and heart geometry
//==================================================================================

// An offset from center, turned clockwise by rotation degrees
+ (NSString *)pointAtX:(double)x y:(double)y center:(NSPoint)center rotation:(double)rotation
{
    double turn = rotation * M_PI / 180.0;
    return [NSString stringWithFormat:@"%@,%@",
            [self formatCoordinate:center.x + x * cos(turn) - y * sin(turn)],
            [self formatCoordinate:center.y + x * sin(turn) + y * cos(turn)]];
}

// offsets holds x, y pairs
+ (NSString *)pointsStringWithOffsets:(NSArray *)offsets center:(NSPoint)center rotation:(double)rotation
{
    NSMutableArray * points = [NSMutableArray arrayWithCapacity:offsets.count / 2];
    for (NSInteger i = 0; i + 1 < (NSInteger)offsets.count; i += 2)
    {
        [points addObject:[self pointAtX:[offsets[i] doubleValue] y:[offsets[i + 1] doubleValue]
                center:center rotation:rotation]];
    }
    return [points componentsJoinedByString:@" "];
}

+ (NSString *)arrowPointsStringWithCenter:(NSPoint)center length:(double)length headLength:(double)headLength
        shaftWidth:(double)shaftWidth headWidth:(double)headWidth doubleHeaded:(BOOL)doubleHeaded
        rotation:(double)rotation
{
    double end = length / 2.0;
    double neck = end - headLength;
    double shaft = shaftWidth / 2.0;
    double head = headWidth / 2.0;

    NSArray * offsets = doubleHeaded ?
            @[@(-end), @0, @(-neck), @(-head), @(-neck), @(-shaft), @(neck), @(-shaft), @(neck), @(-head),
              @(end), @0, @(neck), @(head), @(neck), @(shaft), @(-neck), @(shaft), @(-neck), @(head)] :
            @[@(-end), @(-shaft), @(neck), @(-shaft), @(neck), @(-head), @(end), @0,
              @(neck), @(head), @(neck), @(shaft), @(-end), @(shaft)];

    return [self pointsStringWithOffsets:offsets center:center rotation:rotation];
}

// radius is the distance from the center to the end of each arm
+ (NSString *)crossPointsStringWithCenter:(NSPoint)center radius:(double)radius armWidth:(double)armWidth
        rotation:(double)rotation
{
    double r = radius;
    double a = armWidth / 2.0;
    NSArray * offsets = @[@(-a), @(-r), @(a), @(-r), @(a), @(-a), @(r), @(-a), @(r), @(a), @(a), @(a),
            @(a), @(r), @(-a), @(r), @(-a), @(a), @(-r), @(a), @(-r), @(-a), @(-a), @(-a)];

    return [self pointsStringWithOffsets:offsets center:center rotation:rotation];
}

// Six cubic curves, starting at the bottom tip, filling a width by height box
+ (NSString *)heartPathStringWithCenter:(NSPoint)center width:(double)width height:(double)height
        rotation:(double)rotation
{
    static const double curves[6][6] = {
        {-0.25,  0.28,  -0.50,  0.08,  -0.50, -0.18},
        {-0.50, -0.38,  -0.35, -0.50,  -0.22, -0.50},
        {-0.10, -0.50,  -0.02, -0.42,   0.00, -0.32},
        { 0.02, -0.42,   0.10, -0.50,   0.22, -0.50},
        { 0.35, -0.50,   0.50, -0.38,   0.50, -0.18},
        { 0.50,  0.08,   0.25,  0.28,   0.00,  0.50}
    };

    NSMutableString * path = [NSMutableString stringWithFormat:@"M%@",
            [self pointAtX:0 y:height * 0.5 center:center rotation:rotation]];
    for (NSInteger i = 0; i < 6; i++)
    {
        [path appendString:@" C"];
        for (NSInteger j = 0; j < 6; j += 2)
        {
            [path appendFormat:@"%@%@", j > 0 ? @" " : @"",
                    [self pointAtX:curves[i][j] * width y:curves[i][j + 1] * height
                            center:center rotation:rotation]];
        }
    }
    [path appendString:@" Z"];
    return path;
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
//	documentRect
//==================================================================================

- (NSRect)documentRect
{
    NSXMLElement * rootElement = self.svgXmlDocument.rootElement;

    NSString * viewBox = [rootElement attributeForName:@"viewBox"].stringValue;
    NSArray * parts = [viewBox componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@" ,\t\n\r"]];
    parts = [parts filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    if (parts.count == 4 && [parts[2] doubleValue] > 0 && [parts[3] doubleValue] > 0)
    {
        return NSMakeRect([parts[0] doubleValue], [parts[1] doubleValue],
                [parts[2] doubleValue], [parts[3] doubleValue]);
    }

    NSString * width = [rootElement attributeForName:@"width"].stringValue;
    NSString * height = [rootElement attributeForName:@"height"].stringValue;
    double w = 200;
    double h = 200;
    if (width.doubleValue > 0 && [width hasSuffix:@"%"] == NO)
    {
        w = width.doubleValue;
    }
    if (height.doubleValue > 0 && [height hasSuffix:@"%"] == NO)
    {
        h = height.doubleValue;
    }
    return NSMakeRect(0, 0, w, h);
}

//==================================================================================
//	creating elements
//==================================================================================

- (NSXMLElement *)elementWithName:(NSString *)name attributes:(NSArray *)namesAndValues
{
    NSXMLElement * element = [[NSXMLElement alloc] initWithName:name];
    for (NSInteger i = 0; i + 1 < (NSInteger)namesAndValues.count; i += 2)
    {
        [element addAttribute:[NSXMLNode attributeWithName:namesAndValues[i] stringValue:namesAndValues[i + 1]]];
    }
    return element;
}

// Gives a new top-level element its id and paint, then adds it to the document
- (void)addElement:(NSXMLElement *)element fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth
{
    NSString * idString = [self.macSVGPluginCallbacks uniqueIDForElementTagName:element.name pendingIDs:NULL];
    [element addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:idString]];
    [element addAttribute:[NSXMLNode attributeWithName:@"fill" stringValue:fill]];
    [element addAttribute:[NSXMLNode attributeWithName:@"stroke" stringValue:stroke]];
    [element addAttribute:[NSXMLNode attributeWithName:@"stroke-width" stringValue:strokeWidth]];

    [self assignMacsvgidsForNode:element];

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
        [parentElement insertChild:element atIndex:childIndex];
    }
    else
    {
        [parentElement addChild:element];
    }

    [self updateDocumentViews];
}

- (void)createPolygonWithPoints:(NSString *)pointsString fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth
{
    [self addElement:[self elementWithName:@"polygon" attributes:@[@"points", pointsString]]
            fill:fill stroke:stroke strokeWidth:strokeWidth];
}

- (void)createPathWithPathString:(NSString *)pathString evenOdd:(BOOL)evenOdd fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth
{
    NSArray * attributes = evenOdd ? @[@"d", pathString, @"fill-rule", @"evenodd"] : @[@"d", pathString];
    [self addElement:[self elementWithName:@"path" attributes:attributes]
            fill:fill stroke:stroke strokeWidth:strokeWidth];
}

- (void)createGroupWithPointsStrings:(NSArray *)pointsStrings fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth
{
    NSXMLElement * groupElement = [self elementWithName:@"g" attributes:@[]];
    for (NSString * pointsString in pointsStrings)
    {
        [groupElement addChild:[self elementWithName:@"polygon" attributes:@[@"points", pointsString]]];
    }
    [self addElement:groupElement fill:fill stroke:stroke strokeWidth:strokeWidth];
}

@end
