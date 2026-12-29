//
//  PathFunctions.m
//  macSVG
//
//  Created by Douglas Ward on 8/9/16.
//
//

#import "PathFunctions.h"
#import "MacSVGDocumentWindowController.h"
#import "MacSVGDocument.h"
#import "SVGWebKitController.h"
#import "PathSegment.h"

@implementation PathFunctions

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
//	computeBoundsForPathSegmentsArray
//==================================================================================

- (NSRect)computeBoundsForPathSegmentsArray:(NSMutableArray *)pathSegmentsArray withControlPoints:(BOOL)withControlPoints
{
    NSRect resultRect = NSZeroRect;
    
    float xMin = FLT_MAX;
    float xMax = FLT_MIN;
    float yMin = FLT_MAX;
    float yMax = FLT_MIN;

    [self.macSVGDocumentWindowController.svgWebKitController updatePathSegmentsAbsoluteValues:pathSegmentsArray];
    
    for (PathSegment * pathSegment in pathSegmentsArray)
    {
        float absoluteStartXFloat = pathSegment.absoluteStartXFloat;
        float absoluteStartYFloat = pathSegment.absoluteStartYFloat;
        float absoluteXFloat = pathSegment.absoluteXFloat;
        float absoluteYFloat = pathSegment.absoluteYFloat;

        if (xMin > absoluteStartXFloat)
        {
            xMin = absoluteStartXFloat;
        }
        
        if (xMax < absoluteStartXFloat)
        {
            xMax = absoluteStartXFloat;
        }
        
        if (yMin > absoluteStartYFloat)
        {
            yMin = absoluteStartYFloat;
        }
        
        if (yMax < absoluteStartYFloat)
        {
            yMax = absoluteStartYFloat;
        }

        if (xMin > absoluteXFloat)
        {
            xMin = absoluteXFloat;
        }
        
        if (xMax < absoluteXFloat)
        {
            xMax = absoluteXFloat;
        }
        
        if (yMin > absoluteYFloat)
        {
            yMin = absoluteYFloat;
        }
        
        if (yMax < absoluteYFloat)
        {
            yMax = absoluteYFloat;
        }

        unichar commandCharacter = pathSegment.pathCommand;

        switch (commandCharacter)
        {
            case 'M':     // moveto
            case 'm':     // moveto
            {
                break;
            }
            case 'L':     // lineto
            case 'l':     // lineto
            {
                break;
            }

            case 'H':     // horizontal lineto
            case 'h':     // horizontal lineto
            {
                break;
            }

            case 'V':     // vertical lineto
            case 'v':     // vertical lineto
            {
                break;
            }

            case 'C':     // curveto
            case 'c':     // curveto
            {
                if (withControlPoints == YES)
                {
                    float x1Float = pathSegment.absoluteX1Float;
                    float y1Float = pathSegment.absoluteY1Float;

                    if (xMin > x1Float)
                    {
                        xMin = x1Float;
                    }
                    else if (xMax < x1Float)
                    {
                        xMax = x1Float;
                    }
                    
                    if (yMin > y1Float)
                    {
                        yMin = y1Float;
                    }
                    else if (yMax < y1Float)
                    {
                        yMax = y1Float;
                    }

                    float x2Float = pathSegment.absoluteX2Float;
                    float y2Float = pathSegment.absoluteY2Float;

                    if (xMin > x2Float)
                    {
                        xMin = x2Float;
                    }
                    else if (xMax < x2Float)
                    {
                        xMax = x2Float;
                    }
                    
                    if (yMin > y2Float)
                    {
                        yMin = y2Float;
                    }
                    else if (yMax < y2Float)
                    {
                        yMax = y2Float;
                    }
                }

                break;
            }

            case 'S':     // smooth curveto
            case 's':     // smooth curveto
            {
                if (withControlPoints == YES)
                {
                    float x2Float = pathSegment.absoluteX2Float;
                    float y2Float = pathSegment.absoluteY2Float;

                    if (xMin > x2Float)
                    {
                        xMin = x2Float;
                    }
                    else if (xMax < x2Float)
                    {
                        xMax = x2Float;
                    }
                    
                    if (yMin > y2Float)
                    {
                        yMin = y2Float;
                    }
                    else if (yMax < y2Float)
                    {
                        yMax = y2Float;
                    }
                }

                break;
            }

            case 'Q':     // quadratic Bezier curve
            case 'q':     // quadratic Bezier curve
            {
                if (withControlPoints == YES)
                {
                    float x1Float = pathSegment.absoluteX1Float;
                    float y1Float = pathSegment.absoluteY1Float;

                    if (xMin > x1Float)
                    {
                        xMin = x1Float;
                    }
                    else if (xMax < x1Float)
                    {
                        xMax = x1Float;
                    }
                    
                    if (yMin > y1Float)
                    {
                        yMin = y1Float;
                    }
                    else if (yMax < y1Float)
                    {
                        yMax = y1Float;
                    }
                }

                break;
            }

            case 'T':     // smooth quadratic Bezier curve
            case 't':     // smooth quadratic Bezier curve
            {
                break;
            }

            case 'A':     // elliptical arc
            case 'a':     // elliptical arc
            {
                break;
            }

            case 'Z':     // closepath
            case 'z':     // closepath
                break;
        }
        
        resultRect = NSMakeRect(xMin, yMin, (xMax - xMin), (yMax - yMin));
    }
    
    return resultRect;
}

//==================================================================================
//	convertToAbsoluteCoordinates
//==================================================================================

- (NSMutableArray *)convertToAbsoluteCoordinates:(NSXMLElement *)pathElement
{
    NSXMLNode * pathAttributeNode = [pathElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.macSVGDocumentWindowController.svgWebKitController
            buildPathSegmentsArrayWithPathString:pathAttributeString];

    return [self convertToAbsoluteCoordinatesWithPathSegmentsArray:pathSegmentsArray];
}

//==================================================================================
//	convertCurvesToAbsoluteCubicBezier
//==================================================================================

- (NSMutableArray *)convertCurvesToAbsoluteCubicBezier:(NSXMLElement *)pathElement
{
    NSXMLNode * pathAttributeNode = [pathElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.macSVGDocumentWindowController.svgWebKitController
            buildPathSegmentsArrayWithPathString:pathAttributeString];

    return [self convertCurvesToAbsoluteCubicBezierWithPathSegmentsArray:pathSegmentsArray];
}

//==================================================================================
//	convertPathToAbsoluteCubicBezier
//==================================================================================

- (NSMutableArray *)convertPathToAbsoluteCubicBezier:(NSXMLElement *)pathElement
{
    NSXMLNode * pathAttributeNode = [pathElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.macSVGDocumentWindowController.svgWebKitController
            buildPathSegmentsArrayWithPathString:pathAttributeString];

    return [self convertPathToAbsoluteCubicBezierWithPathSegmentsArray:pathSegmentsArray];
}

//==================================================================================
//	copyPathSegmentsArray:
//==================================================================================

- (NSMutableArray *)copyPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    NSMutableArray * resultArray = [NSMutableArray array];

    for (PathSegment * pathSegment in pathSegmentsArray)
    {
        PathSegment * newPathSegment = [[PathSegment alloc] init];
        [newPathSegment copyValuesFromPathSegment:pathSegment];
        
        [resultArray addObject:newPathSegment];
    }
    
    return resultArray;
}

//==================================================================================
//	duplicatePathSegment
//==================================================================================

- (PathSegment *)duplicatePathSegment:(PathSegment *)pathSegment
{
    PathSegment * newPathSegment = [[PathSegment alloc] init];
    [newPathSegment copyValuesFromPathSegment:pathSegment];
    
    return newPathSegment;
}

// BEGIN relative conversion, split and join

typedef struct
{
    NSPoint start;          // current point before the segment
    NSPoint end;            // current point after the segment
    NSPoint control1;       // absolute control points, including the implied ones of S and T
    NSPoint control2;
    NSPoint subpathStart;   // where a closepath would return to
} PathSegmentGeometry;

//==================================================================================
//    geometryForPathSegmentsArray:
//==================================================================================

// Computed from the parameter strings, following the SVG path data rules.
// The result holds one PathSegmentGeometry for each segment.

- (NSData *)geometryForPathSegmentsArray:(NSArray *)pathSegmentsArray
{
    NSMutableData * data = [NSMutableData dataWithLength:pathSegmentsArray.count * sizeof(PathSegmentGeometry)];
    PathSegmentGeometry * geometry = data.mutableBytes;

    NSPoint current = NSZeroPoint;
    NSPoint subpathStart = NSZeroPoint;
    unichar previousCommand = ' ';

    for (NSUInteger i = 0; i < pathSegmentsArray.count; i++)
    {
        PathSegment * segment = pathSegmentsArray[i];
        unichar command = (unichar)toupper(segment.pathCommand);
        BOOL isRelative = (i > 0) && (segment.pathCommand != command);
        NSPoint base = isRelative ? current : NSZeroPoint;

        NSPoint end = NSMakePoint(base.x + segment.xString.doubleValue, base.y + segment.yString.doubleValue);
        NSPoint control1 = current;
        NSPoint control2 = current;

        switch (command)
        {
            case 'H':
                end.y = current.y;
                break;
            case 'V':
                end.x = current.x;
                break;
            case 'C':
                control1 = NSMakePoint(base.x + segment.x1String.doubleValue, base.y + segment.y1String.doubleValue);
                control2 = NSMakePoint(base.x + segment.x2String.doubleValue, base.y + segment.y2String.doubleValue);
                break;
            case 'S':
                if ((previousCommand == 'C') || (previousCommand == 'S'))
                {
                    control1 = NSMakePoint((2 * current.x) - geometry[i - 1].control2.x, (2 * current.y) - geometry[i - 1].control2.y);
                }
                control2 = NSMakePoint(base.x + segment.x2String.doubleValue, base.y + segment.y2String.doubleValue);
                break;
            case 'Q':
                control1 = NSMakePoint(base.x + segment.x1String.doubleValue, base.y + segment.y1String.doubleValue);
                break;
            case 'T':
                if ((previousCommand == 'Q') || (previousCommand == 'T'))
                {
                    control1 = NSMakePoint((2 * current.x) - geometry[i - 1].control1.x, (2 * current.y) - geometry[i - 1].control1.y);
                }
                break;
            case 'Z':
                end = subpathStart;
                break;
        }

        if (command == 'M')
        {
            subpathStart = end;
        }

        geometry[i].start = current;
        geometry[i].end = end;
        geometry[i].control1 = control1;
        geometry[i].control2 = control2;
        geometry[i].subpathStart = subpathStart;

        current = end;
        previousCommand = command;
    }

    return data;
}

//==================================================================================
//    pathNumberString:
//==================================================================================

- (NSString *)pathNumberString:(double)value
{
    NSMutableString * result = [NSMutableString stringWithFormat:@"%.6f", value];

    while ([result hasSuffix:@"0"])
    {
        [result deleteCharactersInRange:NSMakeRange(result.length - 1, 1)];
    }
    if ([result hasSuffix:@"."])
    {
        [result deleteCharactersInRange:NSMakeRange(result.length - 1, 1)];
    }

    return [result isEqualToString:@"-0"] ? @"0" : result;
}

//==================================================================================
//    convertToRelativeCoordinatesWithPathSegmentsArray:
//==================================================================================

- (NSMutableArray *)convertToRelativeCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;

    NSMutableArray * resultArray = [self copyPathSegmentsArray:pathSegmentsArray];

    for (NSUInteger i = 0; i < resultArray.count; i++)
    {
        PathSegment * segment = resultArray[i];
        unichar command = (unichar)toupper(segment.pathCommand);
        NSPoint start = geometry[i].start;

        // the first moveto stays absolute
        segment.pathCommand = (i == 0) ? command : (unichar)tolower(command);
        if ((i == 0) || (command == 'Z'))
        {
            continue;
        }

        if (command != 'V')
        {
            segment.xString = [self pathNumberString:geometry[i].end.x - start.x];
        }
        if (command != 'H')
        {
            segment.yString = [self pathNumberString:geometry[i].end.y - start.y];
        }
        if ((command == 'C') || (command == 'Q'))
        {
            segment.x1String = [self pathNumberString:geometry[i].control1.x - start.x];
            segment.y1String = [self pathNumberString:geometry[i].control1.y - start.y];
        }
        if ((command == 'C') || (command == 'S'))
        {
            segment.x2String = [self pathNumberString:geometry[i].control2.x - start.x];
            segment.y2String = [self pathNumberString:geometry[i].control2.y - start.y];
        }
    }

    return resultArray;
}

//==================================================================================
//    segmentWithCommand:point:
//==================================================================================

- (PathSegment *)segmentWithCommand:(unichar)command point:(NSPoint)point
{
    PathSegment * segment = [[PathSegment alloc] init];
    segment.pathCommand = command;
    segment.xString = [self pathNumberString:point.x];
    segment.yString = [self pathNumberString:point.y];
    return segment;
}

//==================================================================================
//    makeSmoothSegmentExplicit:geometry:
//==================================================================================

// S and T borrow a control point from the previous segment. Rewrite them as
// absolute C and Q so they keep their shape when that segment changes.

- (void)makeSmoothSegmentExplicit:(PathSegment *)segment geometry:(PathSegmentGeometry)geometry
{
    unichar command = (unichar)toupper(segment.pathCommand);

    if ((command != 'S') && (command != 'T'))
    {
        return;
    }

    segment.x1String = [self pathNumberString:geometry.control1.x];
    segment.y1String = [self pathNumberString:geometry.control1.y];
    if (command == 'S')
    {
        segment.x2String = [self pathNumberString:geometry.control2.x];
        segment.y2String = [self pathNumberString:geometry.control2.y];
    }
    segment.xString = [self pathNumberString:geometry.end.x];
    segment.yString = [self pathNumberString:geometry.end.y];
    segment.pathCommand = (command == 'S') ? 'C' : 'Q';
}

//==================================================================================
//    pointsForPathSegmentsArray:
//==================================================================================

// The editable points of a path, in absolute coordinates.  Each dictionary has
// "key" ("segmentIndex:kind"), "kind" (p, c1 or c2), "segment", "x" and "y".

- (NSArray *)pointsForPathSegmentsArray:(NSArray *)pathSegmentsArray
{
    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;

    NSMutableArray * points = [NSMutableArray array];

    for (NSUInteger i = 0; i < pathSegmentsArray.count; i++)
    {
        unichar command = (unichar)toupper(((PathSegment *)pathSegmentsArray[i]).pathCommand);

        void (^addPoint)(NSString *, NSPoint) = ^(NSString * kind, NSPoint point) {
            [points addObject:@{@"key": [NSString stringWithFormat:@"%lu:%@", (unsigned long)i, kind],
                    @"kind": kind, @"segment": @(i), @"x": @(point.x), @"y": @(point.y)}];
        };

        if (command == 'Z')
        {
            continue;
        }
        if ((command == 'C') || (command == 'S') || (command == 'Q') || (command == 'T'))
        {
            addPoint(@"c1", geometry[i].control1);
        }
        if ((command == 'C') || (command == 'S'))
        {
            addPoint(@"c2", geometry[i].control2);
        }
        addPoint(@"p", geometry[i].end);
    }

    return points;
}

//==================================================================================
//    transformArcSegment:transform:
//==================================================================================

// The ellipse of an arc after a transform. Its end point is not changed here.

- (void)transformArcSegment:(PathSegment *)segment transform:(CGAffineTransform)transform
{
    double degrees = segment.xAxisRotationString.doubleValue;
    double rx = fabs(segment.rxString.doubleValue);
    double ry = fabs(segment.ryString.doubleValue);
    BOOL mirrors = ((transform.a * transform.d) - (transform.b * transform.c)) < 0;

    if ((transform.b == 0) && (transform.c == 0) && ((degrees == 0) || (fabs(transform.a) == fabs(transform.d))))
    {
        // the same ellipse, only larger, smaller or mirrored
        if (fabs(transform.a) != 1)
        {
            segment.rxString = [self pathNumberString:rx * fabs(transform.a)];
        }
        if (fabs(transform.d) != 1)
        {
            segment.ryString = [self pathNumberString:ry * fabs(transform.d)];
        }
        if (mirrors && (degrees != 0))
        {
            segment.xAxisRotationString = [self pathNumberString:-degrees];
        }
    }
    else
    {
        // map the ellipse's axes through the linear part of the transform
        double phi = degrees * M_PI / 180.0;

        double ux = rx * cos(phi), uy = rx * sin(phi);
        double vx = -ry * sin(phi), vy = ry * cos(phi);

        double e = (transform.a * ux) + (transform.c * uy);
        double f = (transform.a * vx) + (transform.c * vy);
        double g = (transform.b * ux) + (transform.d * uy);
        double h = (transform.b * vx) + (transform.d * vy);

        double p = (e * e) + (f * f);
        double q = (e * g) + (f * h);
        double r = (g * g) + (h * h);

        double middle = (p + r) / 2.0;
        double spread = hypot((p - r) / 2.0, q);
        double newRx = sqrt(MAX(middle + spread, 0.0));
        double newRy = sqrt(MAX(middle - spread, 0.0));
        double newPhi = (spread < (1e-9 * middle)) ? 0.0 : atan2(2.0 * q, p - r) / 2.0;

        segment.rxString = [self pathNumberString:newRx];
        segment.ryString = [self pathNumberString:newRy];
        segment.xAxisRotationString = [self pathNumberString:newPhi * 180.0 / M_PI];
    }

    if (mirrors)
    {
        segment.sweepFlagString = (segment.sweepFlagString.intValue == 0) ? @"1" : @"0";
    }
}

//==================================================================================
//    transformPathSegmentsArray:transform:selectedKeys:
//==================================================================================

// Apply an affine transform to the points named by selectedKeys, or to the whole
// path when selectedKeys is nil.  A selected anchor carries its Bezier handles
// with it.  The result is absolute, without H and V. S and T stay only when the
// whole path is transformed.

- (NSMutableArray *)transformPathSegmentsArray:(NSArray *)pathSegmentsArray
        transform:(CGAffineTransform)transform selectedKeys:(NSSet *)selectedKeys
{
    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;
    NSUInteger count = pathSegmentsArray.count;

    NSMutableIndexSet * anchors = [NSMutableIndexSet indexSet];     // segments whose end point moves

    for (NSUInteger i = 0; i < count; i++)
    {
        NSString * key = [NSString stringWithFormat:@"%lu:p", (unsigned long)i];
        if ((selectedKeys == nil) || [selectedKeys containsObject:key])
        {
            [anchors addIndex:i];
        }
    }

    // a closed subpath often ends on its starting point; keep those two together
    NSUInteger subpathIndex = 0;
    for (NSUInteger i = 0; i < count; i++)
    {
        unichar command = (unichar)toupper(((PathSegment *)pathSegmentsArray[i]).pathCommand);
        if (command == 'M')
        {
            subpathIndex = i;
        }
        else if ((command == 'Z') && (i > 0) && NSEqualPoints(geometry[i - 1].end, geometry[subpathIndex].end))
        {
            if ([anchors containsIndex:i - 1] || [anchors containsIndex:subpathIndex])
            {
                [anchors addIndex:i - 1];
                [anchors addIndex:subpathIndex];
            }
        }
    }

    NSMutableArray * result = [NSMutableArray array];
    subpathIndex = 0;

    for (NSUInteger i = 0; i < count; i++)
    {
        PathSegment * original = pathSegmentsArray[i];
        unichar command = (unichar)toupper(original.pathCommand);
        if ((command == 'S') && (selectedKeys != nil)) command = 'C';
        if ((command == 'T') && (selectedKeys != nil)) command = 'Q';
        if ((command == 'H') || (command == 'V')) command = 'L';

        if (command == 'M')
        {
            subpathIndex = i;
        }

        PathSegment * segment = [self duplicatePathSegment:original];
        segment.pathCommand = command;
        [result addObject:segment];

        if (command == 'Z')
        {
            continue;
        }

        BOOL endMoves = [anchors containsIndex:i];
        BOOL startMoves = NO;
        if ((i > 0) && (command != 'M'))
        {
            unichar previous = (unichar)toupper(((PathSegment *)pathSegmentsArray[i - 1]).pathCommand);
            startMoves = [anchors containsIndex:(previous == 'Z') ? subpathIndex : i - 1];
        }

        NSPoint (^moved)(NSPoint, BOOL) = ^NSPoint(NSPoint point, BOOL move) {
            return move ? NSPointFromCGPoint(CGPointApplyAffineTransform(NSPointToCGPoint(point), transform)) : point;
        };
        BOOL (^isSelected)(NSString *) = ^BOOL(NSString * kind) {
            return (selectedKeys == nil) ||
                    [selectedKeys containsObject:[NSString stringWithFormat:@"%lu:%@", (unsigned long)i, kind]];
        };

        NSPoint end = moved(geometry[i].end, endMoves);
        segment.xString = [self pathNumberString:end.x];
        segment.yString = [self pathNumberString:end.y];

        if (command == 'S')
        {
            NSPoint control2 = moved(geometry[i].control2, YES);
            segment.x2String = [self pathNumberString:control2.x];
            segment.y2String = [self pathNumberString:control2.y];
        }
        else if (command == 'C')
        {
            NSPoint control1 = moved(geometry[i].control1, startMoves || isSelected(@"c1"));
            NSPoint control2 = moved(geometry[i].control2, endMoves || isSelected(@"c2"));
            segment.x1String = [self pathNumberString:control1.x];
            segment.y1String = [self pathNumberString:control1.y];
            segment.x2String = [self pathNumberString:control2.x];
            segment.y2String = [self pathNumberString:control2.y];
        }
        else if (command == 'Q')
        {
            NSPoint control1 = moved(geometry[i].control1, (startMoves && endMoves) || isSelected(@"c1"));
            segment.x1String = [self pathNumberString:control1.x];
            segment.y1String = [self pathNumberString:control1.y];
        }
        else if ((command == 'A') && startMoves && endMoves)
        {
            [self transformArcSegment:segment transform:transform];
        }
    }

    return result;
}

//==================================================================================
//    pathSegmentsArrayDraws:
//==================================================================================

- (BOOL)pathSegmentsArrayDraws:(NSArray *)pathSegmentsArray
{
    for (PathSegment * segment in pathSegmentsArray)
    {
        if (toupper(segment.pathCommand) != 'M')
        {
            return YES;
        }
    }
    return NO;
}

//==================================================================================
//    splitPathSegmentsArray:atIndex:
//==================================================================================

// The segment at splitIndex becomes the first one drawn by the second path.
// Returns the two segment arrays, or nil if either path would draw nothing.

- (NSArray *)splitPathSegmentsArray:(NSMutableArray *)pathSegmentsArray atIndex:(NSInteger)splitIndex
{
    if ((splitIndex <= 0) || (splitIndex >= (NSInteger)pathSegmentsArray.count))
    {
        return nil;
    }

    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;

    NSMutableArray * copies = [self copyPathSegmentsArray:pathSegmentsArray];
    NSMutableArray * firstArray = [[copies subarrayWithRange:NSMakeRange(0, splitIndex)] mutableCopy];
    NSMutableArray * secondArray = [[copies subarrayWithRange:NSMakeRange(splitIndex, copies.count - splitIndex)] mutableCopy];

    while ((firstArray.count > 0) && (toupper(((PathSegment *)firstArray.lastObject).pathCommand) == 'M'))
    {
        [firstArray removeLastObject];
    }

    PathSegment * splitSegment = secondArray.firstObject;

    if (toupper(splitSegment.pathCommand) == 'M')
    {
        secondArray[0] = [self segmentWithCommand:'M' point:geometry[splitIndex].end];
    }
    else
    {
        [self makeSmoothSegmentExplicit:splitSegment geometry:geometry[splitIndex]];
        [secondArray insertObject:[self segmentWithCommand:'M' point:geometry[splitIndex].start] atIndex:0];

        // A closepath belonging to the cut subpath would now return to the split
        // point, so draw its line to the original starting point instead.
        NSPoint subpathStart = geometry[splitIndex].subpathStart;
        if (NSEqualPoints(subpathStart, geometry[splitIndex].start) == NO)
        {
            for (NSUInteger i = 1; i < secondArray.count; i++)
            {
                unichar command = (unichar)toupper(((PathSegment *)secondArray[i]).pathCommand);
                if (command == 'M')
                {
                    break;
                }
                if (command == 'Z')
                {
                    secondArray[i] = [self segmentWithCommand:'L' point:subpathStart];
                }
            }
        }
    }

    if (([self pathSegmentsArrayDraws:firstArray] == NO) || ([self pathSegmentsArrayDraws:secondArray] == NO))
    {
        return nil;
    }

    return @[firstArray, secondArray];
}

//==================================================================================
//    joinPathSegmentsArray:secondPathSegmentsArray:
//==================================================================================

// The second path follows the first. If it starts where the first one ends and
// both are open there, its moveto is dropped to make one continuous line.

- (NSMutableArray *)joinPathSegmentsArray:(NSMutableArray *)pathSegmentsArray secondPathSegmentsArray:(NSMutableArray *)secondPathSegmentsArray
{
    NSMutableArray * firstArray = [self copyPathSegmentsArray:pathSegmentsArray];
    NSMutableArray * secondArray = [self copyPathSegmentsArray:secondPathSegmentsArray];

    if ((firstArray.count == 0) || (secondArray.count == 0))
    {
        [firstArray addObjectsFromArray:secondArray];
        return firstArray;
    }

    NSData * firstData = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * firstGeometry = firstData.bytes;
    NSData * secondData = [self geometryForPathSegmentsArray:secondPathSegmentsArray];
    const PathSegmentGeometry * secondGeometry = secondData.bytes;

    PathSegment * secondMoveto = secondArray.firstObject;
    secondMoveto.pathCommand = 'M';     // a leading 'm' is only absolute at the start of path data

    NSPoint firstEnd = firstGeometry[firstArray.count - 1].end;
    NSPoint secondStart = secondGeometry[0].end;

    BOOL continuous = (secondArray.count > 1)
            && (toupper(((PathSegment *)firstArray.lastObject).pathCommand) != 'Z')
            && (toupper(((PathSegment *)secondArray[1]).pathCommand) != 'M')
            && (fabs(firstEnd.x - secondStart.x) < 0.001)
            && (fabs(firstEnd.y - secondStart.y) < 0.001);

    // a closed subpath must keep its own starting point
    for (NSUInteger i = 1; continuous && (i < secondArray.count); i++)
    {
        unichar command = (unichar)toupper(((PathSegment *)secondArray[i]).pathCommand);
        if (command == 'M')
        {
            break;
        }
        if (command == 'Z')
        {
            continuous = NO;
        }
    }

    if (continuous)
    {
        [self makeSmoothSegmentExplicit:secondArray[1] geometry:secondGeometry[1]];
        [secondArray removeObjectAtIndex:0];
    }

    [firstArray addObjectsFromArray:secondArray];

    return firstArray;
}

// END relative conversion, split and join

//==================================================================================
//	path commands
//==================================================================================

// All of these work with the exact points from geometryForPathSegmentsArray:

- (unichar)commandOfSegment:(PathSegment *)segment
{
    return (unichar)toupper(segment.pathCommand);
}

- (BOOL)isRelativeSegmentAtIndex:(NSUInteger)index inArray:(NSArray *)pathSegmentsArray
{
    return (index > 0) && (islower(((PathSegment *)pathSegmentsArray[index]).pathCommand) != 0);     // a first m is absolute
}

- (void)updateAbsoluteValues:(NSMutableArray *)pathSegmentsArray
{
    [self.macSVGDocumentWindowController.svgWebKitController updatePathSegmentsAbsoluteValues:pathSegmentsArray];
}

// Writes the points that the command needs. For a relative command, they count from geometry.start.
- (void)setCommand:(unichar)command geometry:(PathSegmentGeometry)geometry isRelative:(BOOL)isRelative
        ofSegment:(PathSegment *)segment
{
    NSPoint base = isRelative ? geometry.start : NSZeroPoint;
    segment.pathCommand = isRelative ? (unichar)tolower(command) : command;

    if (command != 'V')
    {
        segment.xString = [self pathNumberString:geometry.end.x - base.x];
    }
    if (command != 'H')
    {
        segment.yString = [self pathNumberString:geometry.end.y - base.y];
    }
    if ((command == 'C') || (command == 'Q'))
    {
        segment.x1String = [self pathNumberString:geometry.control1.x - base.x];
        segment.y1String = [self pathNumberString:geometry.control1.y - base.y];
    }
    if ((command == 'C') || (command == 'S'))
    {
        segment.x2String = [self pathNumberString:geometry.control2.x - base.x];
        segment.y2String = [self pathNumberString:geometry.control2.y - base.y];
    }
}

- (void)makeSegmentsAbsolute:(NSArray *)pathSegmentsArray
{
    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;

    for (NSUInteger i = 0; i < pathSegmentsArray.count; i++)
    {
        PathSegment * segment = pathSegmentsArray[i];
        unichar command = [self commandOfSegment:segment];
        if (i == 0)
        {
            segment.pathCommand = command;
        }
        else if ((segment.pathCommand != command) && (command != 'Z'))
        {
            [self setCommand:command geometry:geometry[i] isRelative:NO ofSegment:segment];
        }
    }
}

- (NSMutableArray *)convertToAbsoluteCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    [self makeSegmentsAbsolute:pathSegmentsArray];
    [self updateAbsoluteValues:pathSegmentsArray];
    return pathSegmentsArray;
}

//==================================================================================
//	conversion to cubic curves
//==================================================================================

- (NSMutableArray *)convertToCubicWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray includingLines:(BOOL)includingLines
{
    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;

    [self makeSegmentsAbsolute:pathSegmentsArray];

    for (NSUInteger i = 0; i < pathSegmentsArray.count; i++)
    {
        PathSegment * segment = pathSegmentsArray[i];
        PathSegmentGeometry cubic = geometry[i];

        switch ([self commandOfSegment:segment])
        {
            case 'S':
                break;
            case 'Q':
            case 'T':
            {
                NSPoint control = cubic.control1;
                cubic.control1 = NSMakePoint((cubic.start.x + (2 * control.x)) / 3, (cubic.start.y + (2 * control.y)) / 3);
                cubic.control2 = NSMakePoint((cubic.end.x + (2 * control.x)) / 3, (cubic.end.y + (2 * control.y)) / 3);
                break;
            }
            case 'L':
            case 'H':
            case 'V':
                if (includingLines == NO)
                {
                    continue;
                }
                cubic.control1 = cubic.end;
                cubic.control2 = cubic.end;
                break;
            default:
                continue;       // arcs stay arcs
        }
        [self setCommand:'C' geometry:cubic isRelative:NO ofSegment:segment];
    }

    [self updateAbsoluteValues:pathSegmentsArray];
    return pathSegmentsArray;
}

- (NSMutableArray *)convertCurvesToAbsoluteCubicBezierWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    return [self convertToCubicWithPathSegmentsArray:pathSegmentsArray includingLines:NO];
}

- (NSMutableArray *)convertPathToAbsoluteCubicBezierWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    return [self convertToCubicWithPathSegmentsArray:pathSegmentsArray includingLines:YES];
}

//==================================================================================
//	reversePathWithPathSegmentsArray:
//==================================================================================

// The last subpath comes first. The result is absolute; S and T become C and Q, because the segment
// that they continue now comes after them.

- (NSMutableArray *)reversePathWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;

    NSMutableArray * result = [NSMutableArray array];
    NSInteger last = (NSInteger)pathSegmentsArray.count - 1;

    while (last >= 0)
    {
        PathSegment * closePath = nil;
        if ([self commandOfSegment:pathSegmentsArray[last]] == 'Z')
        {
            closePath = [self duplicatePathSegment:pathSegmentsArray[last]];
            last--;
        }

        // the segments that this subpath draws are first...last
        NSInteger first = last + 1;
        unichar before = ' ';
        while (first > 0)
        {
            before = [self commandOfSegment:pathSegmentsArray[first - 1]];
            if ((before == 'M') || (before == 'Z'))
            {
                break;
            }
            first--;
        }

        NSPoint start = (last >= 0) ? geometry[last].end : NSZeroPoint;
        [result addObject:[self segmentWithCommand:'M' point:start]];

        for (NSInteger i = last; i >= first; i--)
        {
            PathSegment * segment = [self duplicatePathSegment:pathSegmentsArray[i]];
            unichar command = [self commandOfSegment:segment];
            command = (command == 'S') ? 'C' : (command == 'T') ? 'Q' : command;

            PathSegmentGeometry reversed = geometry[i];
            reversed.start = geometry[i].end;
            reversed.end = geometry[i].start;
            if (command == 'C')
            {
                reversed.control1 = geometry[i].control2;
                reversed.control2 = geometry[i].control1;
            }
            if (command == 'A')
            {
                segment.sweepFlagBool = !segment.sweepFlagBool;
            }
            [self setCommand:command geometry:reversed isRelative:NO ofSegment:segment];
            [result addObject:segment];
        }

        if (closePath != nil)
        {
            [result addObject:closePath];
        }
        last = (before == 'M') ? first - 2 : first - 1;
    }

    [self updateAbsoluteValues:result];
    return result;
}

//==================================================================================
//	mirrorPathHorizontallyWithPathSegmentsArray:
//==================================================================================

// The segments to add to the end of the path: its mirror image about its last point, drawn backwards,
// so that the line continues.

- (NSMutableArray *)mirrorPathSegmentsArray:(NSMutableArray *)pathSegmentsArray scaleX:(double)scaleX scaleY:(double)scaleY
{
    if (pathSegmentsArray.count == 0)
    {
        return [NSMutableArray array];
    }

    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    NSPoint center = ((const PathSegmentGeometry *)data.bytes)[pathSegmentsArray.count - 1].end;

    NSMutableArray * result = [self mapPathSegmentsArray:[self reversePathWithPathSegmentsArray:pathSegmentsArray]
            scaleX:scaleX scaleY:scaleY center:center];

    if ([self commandOfSegment:pathSegmentsArray.lastObject] != 'Z')
    {
        [result removeObjectAtIndex:0];

        NSPoint start = ((const PathSegmentGeometry *)data.bytes)[0].end;
        [result addObject:[self segmentWithCommand:'M' point:NSMakePoint(center.x + ((start.x - center.x) * scaleX),
                center.y + ((start.y - center.y) * scaleY))]];
    }

    // The caller adds the result to the path, so these values count from its last point
    NSMutableArray * wholePath = [self copyPathSegmentsArray:pathSegmentsArray];
    [wholePath addObjectsFromArray:result];
    [self updateAbsoluteValues:wholePath];
    return result;
}

- (NSMutableArray *)mirrorPathHorizontallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    return [self mirrorPathSegmentsArray:pathSegmentsArray scaleX:-1 scaleY:1];
}

- (NSMutableArray *)mirrorPathVerticallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    return [self mirrorPathSegmentsArray:pathSegmentsArray scaleX:1 scaleY:-1];
}

//==================================================================================
//	mapPathSegmentsArray:scaleX:scaleY:center:
//==================================================================================

// Changes only the numbers. Every command stays as it is, also H, V, S, T and relative ones.

- (NSMutableArray *)mapPathSegmentsArray:(NSArray *)pathSegmentsArray scaleX:(double)scaleX scaleY:(double)scaleY
        moveX:(double)moveX moveY:(double)moveY
{
    NSMutableArray * result = [NSMutableArray array];

    for (NSUInteger i = 0; i < pathSegmentsArray.count; i++)
    {
        PathSegment * segment = [self duplicatePathSegment:pathSegmentsArray[i]];
        BOOL isRelative = [self isRelativeSegmentAtIndex:i inArray:pathSegmentsArray];
        unichar command = [self commandOfSegment:segment];
        [result addObject:segment];

        if (i == 0)
        {
            segment.pathCommand = command;
        }
        if (command == 'Z')
        {
            continue;
        }

        NSString * (^map)(NSString *, double, double) = ^(NSString * number, double scale, double move) {
            double offset = isRelative ? 0 : move;
            return ((scale == 1) && (offset == 0)) ? number : [self pathNumberString:(number.doubleValue * scale) + offset];
        };

        if (command != 'V')
        {
            segment.xString = map(segment.xString, scaleX, moveX);
        }
        if (command != 'H')
        {
            segment.yString = map(segment.yString, scaleY, moveY);
        }
        if ((command == 'C') || (command == 'Q'))
        {
            segment.x1String = map(segment.x1String, scaleX, moveX);
            segment.y1String = map(segment.y1String, scaleY, moveY);
        }
        if ((command == 'C') || (command == 'S'))
        {
            segment.x2String = map(segment.x2String, scaleX, moveX);
            segment.y2String = map(segment.y2String, scaleY, moveY);
        }
        if (command == 'A')
        {
            [self transformArcSegment:segment transform:CGAffineTransformMakeScale(scaleX, scaleY)];
        }
    }

    [self updateAbsoluteValues:result];
    return result;
}

- (NSMutableArray *)mapPathSegmentsArray:(NSArray *)pathSegmentsArray scaleX:(double)scaleX scaleY:(double)scaleY
        center:(NSPoint)center
{
    return [self mapPathSegmentsArray:pathSegmentsArray scaleX:scaleX scaleY:scaleY
            moveX:center.x - (center.x * scaleX) moveY:center.y - (center.y * scaleY)];
}

- (NSPoint)startOfPathSegmentsArray:(NSArray *)pathSegmentsArray
{
    PathSegment * first = pathSegmentsArray.firstObject;
    return NSMakePoint(first.xString.doubleValue, first.yString.doubleValue);
}

- (NSMutableArray *)flipPathHorizontallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    return [self mapPathSegmentsArray:pathSegmentsArray scaleX:-1 scaleY:1 center:[self startOfPathSegmentsArray:pathSegmentsArray]];
}

- (NSMutableArray *)flipPathVerticallyWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    NSPoint center = [self startOfPathSegmentsArray:pathSegmentsArray];
    if (pathSegmentsArray.count > 0)
    {
        NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
        NSPoint end = ((const PathSegmentGeometry *)data.bytes)[pathSegmentsArray.count - 1].end;
        center.y = (center.y + end.y) / 2;
    }
    return [self mapPathSegmentsArray:pathSegmentsArray scaleX:1 scaleY:-1 center:center];
}

- (NSMutableArray *)translatePathCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray x:(float)translateX y:(float)translateY
{
    return [self mapPathSegmentsArray:pathSegmentsArray scaleX:1 scaleY:1 moveX:translateX moveY:translateY];
}

- (NSMutableArray *)scalePathCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray scaleX:(float)scaleX scaleY:(float)scaleY
{
    return [self mapPathSegmentsArray:pathSegmentsArray scaleX:scaleX scaleY:scaleY center:[self startOfPathSegmentsArray:pathSegmentsArray]];
}

- (NSMutableArray *)rotatePathCoordinatesWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray x:(float)rotateX y:(float)rotateY degrees:(float)degrees
{
    CGAffineTransform transform = CGAffineTransformMakeTranslation(rotateX, rotateY);
    transform = CGAffineTransformRotate(transform, degrees * M_PI / 180.0);
    transform = CGAffineTransformTranslate(transform, -rotateX, -rotateY);

    NSMutableArray * result = [self transformPathSegmentsArray:pathSegmentsArray transform:transform selectedKeys:nil];
    [self updateAbsoluteValues:result];
    return result;
}

//==================================================================================
//	closePathWithPathSegmentsArray:
//==================================================================================

// Moves the end of the last subpath to its start and adds a closepath, in the same array. A curve also
// turns its control point, so that it joins smoothly, if the subpath starts with the same kind of curve.

- (NSMutableArray *)closePathWithPathSegmentsArray:(NSMutableArray *)pathSegmentsArray
{
    NSInteger lastIndex = (NSInteger)pathSegmentsArray.count - 1;
    NSInteger firstIndex = lastIndex;       // the first segment that the last subpath draws
    while (firstIndex >= 0)
    {
        unichar command = [self commandOfSegment:pathSegmentsArray[firstIndex]];
        if ((command == 'M') || (command == 'Z'))
        {
            break;
        }
        firstIndex--;
    }
    firstIndex++;

    if (lastIndex <= firstIndex)
    {
        return pathSegmentsArray;       // closed already, or too short
    }

    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;

    PathSegment * lastSegment = pathSegmentsArray[lastIndex];
    BOOL isRelative = [self isRelativeSegmentAtIndex:lastIndex inArray:pathSegmentsArray];
    unichar command = [self commandOfSegment:lastSegment];
    BOOL isLine = (command == 'L') || (command == 'H') || (command == 'V');

    if (isLine || (command == [self commandOfSegment:pathSegmentsArray[firstIndex]]))
    {
        PathSegmentGeometry closed = geometry[lastIndex];
        NSPoint start = closed.subpathStart;
        NSPoint control = (command == 'S') ? geometry[firstIndex].control2 : geometry[firstIndex].control1;
        NSPoint opposite = NSMakePoint((2 * start.x) - control.x, (2 * start.y) - control.y);

        closed.end = start;
        if (command == 'Q')
        {
            closed.control1 = opposite;
        }
        else
        {
            closed.control2 = opposite;
        }
        [self setCommand:(isLine ? 'L' : command) geometry:closed isRelative:isRelative ofSegment:lastSegment];
    }

    PathSegment * closePathSegment = [[PathSegment alloc] init];
    closePathSegment.pathCommand = isRelative ? 'z' : 'Z';
    [pathSegmentsArray addObject:closePathSegment];

    return pathSegmentsArray;
}

//==================================================================================
//	rotateSegmentsWithPathSegmentsArray:offset:
//==================================================================================

// Lets a closed shape start at another of its points: -1 for the next one, 1 for the one before.
// The result is absolute. Other paths only become absolute, because their drawing would change.

- (NSMutableArray *)rotateSegmentsWithPathSegmentsArray:(NSMutableArray *)mixedPathSegmentsArray offset:(NSInteger)offset
{
    NSMutableArray * absoluteSegments = [self convertToAbsoluteCoordinatesWithPathSegmentsArray:mixedPathSegmentsArray];
    NSMutableArray * segments = [self copyPathSegmentsArray:absoluteSegments];
    if ((segments.count <= 3) || ([self commandOfSegment:segments[0]] != 'M'))
    {
        return absoluteSegments;
    }

    PathSegment * closePath = nil;
    if ([self commandOfSegment:segments.lastObject] == 'Z')
    {
        closePath = segments.lastObject;
        [segments removeLastObject];
    }

    NSData * data = [self geometryForPathSegmentsArray:segments];
    const PathSegmentGeometry * geometry = data.bytes;
    for (NSUInteger i = 1; i < segments.count; i++)
    {
        unichar command = [self commandOfSegment:segments[i]];
        if ((command == 'M') || (command == 'Z'))
        {
            return absoluteSegments;        // several subpaths
        }
        [self makeSmoothSegmentExplicit:segments[i] geometry:geometry[i]];
    }

    NSPoint start = geometry[0].end;
    NSPoint end = geometry[segments.count - 1].end;
    if ((fabs(start.x - end.x) > 0.001) || (fabs(start.y - end.y) > 0.001))
    {
        if (closePath == nil)
        {
            return absoluteSegments;        // an open line
        }
        [segments addObject:[self segmentWithCommand:'L' point:start]];     // the line that the closepath drew
    }

    [segments removeObjectAtIndex:0];
    NSInteger count = (NSInteger)segments.count;
    NSInteger shift = ((-offset % count) + count) % count;
    NSArray * moved = [segments subarrayWithRange:NSMakeRange(0, shift)];
    [segments removeObjectsInRange:NSMakeRange(0, shift)];
    [segments addObjectsFromArray:moved];

    BOOL startsAtAddedLine = (shift >= (NSInteger)(data.length / sizeof(PathSegmentGeometry)));
    NSPoint newStart = startsAtAddedLine ? start : geometry[shift].end;
    [segments insertObject:[self segmentWithCommand:'M' point:newStart] atIndex:0];

    if (closePath != nil)
    {
        closePath.pathCommand = 'Z';
        [segments addObject:closePath];
    }

    [self updateAbsoluteValues:segments];
    return segments;
}

//==================================================================================
//	subdividePathSegmentsArray:atIndex:
//==================================================================================

// Divides one segment into two that draw the same. Returns nil for a moveto or closepath.

- (NSMutableArray *)subdividePathSegmentsArray:(NSArray *)pathSegmentsArray atIndex:(NSInteger)index
{
    if ((index <= 0) || (index >= (NSInteger)pathSegmentsArray.count))
    {
        return nil;
    }

    NSPoint (^middle)(NSPoint, NSPoint) = ^(NSPoint a, NSPoint b) {
        return NSMakePoint((a.x + b.x) / 2, (a.y + b.y) / 2);
    };

    NSData * data = [self geometryForPathSegmentsArray:pathSegmentsArray];
    const PathSegmentGeometry * geometry = data.bytes;
    NSMutableArray * result = [self copyPathSegmentsArray:(NSMutableArray *)pathSegmentsArray];

    PathSegment * first = result[index];
    PathSegment * second = [self duplicatePathSegment:first];
    BOOL isRelative = [self isRelativeSegmentAtIndex:index inArray:pathSegmentsArray];
    unichar command = [self commandOfSegment:first];

    PathSegmentGeometry whole = geometry[index];
    PathSegmentGeometry half1 = whole;
    PathSegmentGeometry half2 = whole;
    half1.end = middle(whole.start, whole.end);

    switch (command)
    {
        case 'L':
        case 'H':
        case 'V':
            break;
        case 'S':
            command = 'C';
            // fall through
        case 'C':
        {
            NSPoint center = middle(whole.control1, whole.control2);
            half1.control1 = middle(whole.start, whole.control1);
            half1.control2 = middle(half1.control1, center);
            half2.control2 = middle(whole.control2, whole.end);
            half2.control1 = middle(center, half2.control2);
            half1.end = middle(half1.control2, half2.control1);
            break;
        }
        case 'T':
            command = 'Q';
            // fall through
        case 'Q':
            half1.control1 = middle(whole.start, whole.control1);
            half2.control1 = middle(whole.control1, whole.end);
            half1.end = middle(half1.control1, half2.control1);
            break;
        case 'A':
            if (NSEqualPoints(whole.start, whole.end))
            {
                return nil;     // draws nothing
            }
            half1.end = [self divideArcSegment:first geometry:whole];
            second.rxString = first.rxString;
            second.ryString = first.ryString;
            second.largeArcFlagString = first.largeArcFlagString;
            break;
        default:
            return nil;
    }
    half2.start = half1.end;

    [self setCommand:command geometry:half1 isRelative:isRelative ofSegment:first];
    [self setCommand:command geometry:half2 isRelative:isRelative ofSegment:second];
    [result insertObject:second atIndex:(index + 1)];

    // S and T continue the curve before them, and that has another control point now
    if (index + 1 < (NSInteger)pathSegmentsArray.count)
    {
        PathSegment * next = result[index + 2];
        unichar nextCommand = [self commandOfSegment:next];
        if (((nextCommand == 'S') && (command == 'C')) || ((nextCommand == 'T') && (command == 'Q')))
        {
            [self setCommand:((nextCommand == 'S') ? 'C' : 'Q') geometry:geometry[index + 1]
                    isRelative:[self isRelativeSegmentAtIndex:index + 1 inArray:pathSegmentsArray] ofSegment:next];
        }
    }

    [self updateAbsoluteValues:result];
    return result;
}

// Returns the point halfway along the arc, and changes the radii and flags of the segment to those of one half.
// See https://www.w3.org/TR/SVG11/implnote.html#ArcImplementationNotes

- (NSPoint)divideArcSegment:(PathSegment *)segment geometry:(PathSegmentGeometry)geometry
{
    double rx = fabs(segment.rxString.doubleValue);
    double ry = fabs(segment.ryString.doubleValue);
    NSPoint middle = NSMakePoint((geometry.start.x + geometry.end.x) / 2, (geometry.start.y + geometry.end.y) / 2);
    if ((rx == 0) || (ry == 0))
    {
        return middle;      // a straight line
    }

    double phi = segment.xAxisRotationString.doubleValue * M_PI / 180.0;
    double dx = (geometry.start.x - geometry.end.x) / 2;
    double dy = (geometry.start.y - geometry.end.y) / 2;

    // half of the line between the ends, as if the ellipse was a circle with radius 1
    double ux = ((cos(phi) * dx) + (sin(phi) * dy)) / rx;
    double uy = ((cos(phi) * dy) - (sin(phi) * dx)) / ry;
    double length = hypot(ux, uy);
    if (length > 1)
    {
        rx *= length;       // the radii are too small to reach both ends
        ry *= length;
        ux /= length;
        uy /= length;
        length = 1;
        segment.rxString = [self pathNumberString:rx];
        segment.ryString = [self pathNumberString:ry];
    }

    // the middle of the arc is straight above the middle of that line, on one side or on the other
    double height = sqrt(1 - (length * length));
    double distance = segment.largeArcFlagString.intValue != 0 ? 1 + height : 1 - height;
    double side = segment.sweepFlagString.intValue != 0 ? 1 : -1;
    double mx = -uy / length * distance * side * rx;
    double my = ux / length * distance * side * ry;

    segment.largeArcFlagString = @"0";
    return NSMakePoint(middle.x + (cos(phi) * mx) - (sin(phi) * my), middle.y + (sin(phi) * mx) + (cos(phi) * my));
}

//==================================================================================
//	degreesToRadians()
//==================================================================================

float degreesToRadians(float degree)
{
    return (degree * M_PI) / 180;
}

//==================================================================================
//	radiansToDegrees()
//==================================================================================

float radiansToDegrees(float radians)
{
    return (radians * 180) / (M_PI);
}

//==================================================================================
//	convertArcToEndPointWithRotation:angleStart:angleExtent:
//==================================================================================

/**
 * Conversion from center to endpoint parameterization
 * - following: http://www.w3.org/TR/SVG11/implnote.html#ArcConversionCenterToEndpoint
 * @param	a Arc
 * @return	Object containing parameters {start<Point>, end<Point>, rx<Number>, ry<Number>, rotation<Number>, isLarge<Boolean>, isClockwise<Boolean>}
 */
- (NSDictionary *) convertArcToEndPointWithRotation:(float)rotation angleStart:(float)angleStart angleExtent:(float)angleExtent
        cx:(float)cx cy:(float)cy rx:(float)rx ry:(float)ry
{
    // http://www.w3.org/TR/SVG11/implnote.html#ArcConversionCenterToEndpoint
    float radRotation = degreesToRadians(rotation);
    float radStart = degreesToRadians(angleStart);
    float radExtent = degreesToRadians(angleExtent);
    float sinRotation = sinf(radRotation);
    float cosRotation = cosf(radRotation);
    
    CGPoint start = CGPointZero;
    float rxcos = rx * cosf(radStart);
    float rysin = ry * sinf(radStart);
    start.x = (cosRotation * rxcos) - (sinRotation * rysin) + cx;
    start.y = (sinRotation * rxcos) + (cosRotation * rysin) + cy;
    
    CGPoint end = CGPointZero;
    rxcos = rx * cosf(radStart + radExtent);
    rysin = ry * sinf(radStart + radExtent);
    end.x = (cosRotation * rxcos) - (sinRotation * rysin) + cx;
    end.y = (sinRotation * rxcos) + (cosRotation * rysin) + cy;
    
    BOOL isLarge = (fabs(angleExtent) > 180);
    BOOL isCounterClockwise = (angleExtent > 0);
    
    //return { start:start, end:end, rx:a._rx, ry:a._ry, rotation:a._rotation, isLarge:isLarge, isCounterClockwise:isCounterClockwise };
    
    NSNumber * startXNumber = [NSNumber numberWithFloat:start.x];
    NSNumber * startYNumber = [NSNumber numberWithFloat:start.y];
    NSNumber * endXNumber = [NSNumber numberWithFloat:end.x];
    NSNumber * endYNumber = [NSNumber numberWithFloat:end.y];
    NSNumber * isLargeNumber = @(isLarge);
    NSNumber * isCounterClockwiseNumber = @(isCounterClockwise);
    
    NSDictionary * resultDictionary = @{@"startX": startXNumber,
            @"startY": startYNumber,
            @"endX": endXNumber,
            @"endY": endYNumber,
            @"isLarge": isLargeNumber,
            @"isCounterClockwise": isCounterClockwiseNumber};
    
    return resultDictionary;
}


/**
    * Create a new SVG Elliptical Arc object
    * - Conversion from endpoint to center parameterization following: http://www.w3.org/TR/SVG11/implnote.html#ArcImplementationNotes
    * @param	start	Start Point
    * @param	end	End Point
    * @param	rx	X radii of the ellipse
    * @param	ry	Y radii of the ellipse
    * @param	rotation Rotation angle of the ellipse (in degrees)
    * @param	isLarge	Define if is a large arc (large-arc-flag)
    * @param	isCounterClockwise	Define if arc should be draw clockwise (sweep-flag)
    */
- (NSDictionary *) convertArcToCenterPointWithStart:(CGPoint)start end:(CGPoint)end rx:(float)rx ry:(float)ry
        rotation:(float)rotation isLarge:(BOOL)isLarge isCounterClockwise:(BOOL)isCounterClockwise
{
    // adapted from https://github.com/millermedeiros/SVGParser/blob/master/com/millermedeiros/geom/SVGArc.as
    // http://www.w3.org/TR/SVG11/implnote.html#ArcImplementationNotes

    //midpoint
    float midX = (start.x - end.x) / 2;
    float midY = (start.y - end.y) / 2;

    //rotation
    float radRotation = degreesToRadians(rotation);
    float sinRotation = sinf(radRotation);
    float cosRotation = cosf(radRotation);

    //(x1', y1')
    float x1 = cosRotation * midX + sinRotation * midY;
    float y1 = -sinRotation * midX + cosRotation * midY;

    // Correction of out-of-range radii
    if (rx == 0 || ry == 0)
    {
        // throw new Error("rx and rx can't be equal to zero !!"); // Ensure radii are non-zero
        return NULL;
    }

    float abs_rx = fabs(rx);
    float abs_ry = fabs(ry);
    
    float x1_2 = x1 * x1;
    float y1_2 = y1 * y1;
    float rx_2 = abs_rx * abs_rx;
    float ry_2 = abs_ry * abs_ry;
    
    float radiiFix = (x1_2 / rx_2) + (y1_2 / ry_2);
    
    if(radiiFix > 1)
    {
        abs_rx = sqrt(radiiFix) * abs_rx;
        abs_ry = sqrt(radiiFix) * abs_ry;
        rx_2 = abs_rx * abs_rx;
        ry_2 = abs_ry * abs_ry;
    }

    //(cx', cy')
    float cf = ((rx_2 * ry_2) - (rx_2 * y1_2) - (ry_2 * x1_2)) / ((rx_2 * y1_2) + (ry_2 * x1_2));
    cf = (cf > 0)? cf : 0;
    float sqr = sqrt(cf);
    sqr *= (isLarge != isCounterClockwise)? 1 : -1;
    float cx1 = sqr * ((abs_rx * y1) / abs_ry);
    float cy1 = sqr * -((abs_ry * x1) / abs_rx);

    //(cx, cy) from (cx', cy')
    float cx = (cosRotation * cx1 - sinRotation * cy1) + ((start.x + end.x) / 2);
    float cy = (sinRotation * cx1 + cosRotation * cy1) + ((start.y + end.y) / 2);

    // angleStart and angleExtent
    float ux = (x1 - cx1) / abs_rx;
    float uy = (y1 - cy1) / abs_ry;
    float vx = (-x1 - cx1) / abs_rx;
    float vy = (-y1 - cy1) / abs_ry;
    float uv = ux*vx + uy*vy; // u.v
    float u_norm = sqrt(ux*ux + uy*uy); // ||u||
    float uv_norm = sqrt((ux*ux + uy*uy) * (vx*vx + vy*vy)); // ||u||||v||
    
    NSInteger sign = (uy < 0)? -1 : 1; //((1,0),(vx, vy))
    
    float angleStart = radiansToDegrees( sign * acos(ux / u_norm));
    sign = ((ux * vy - uy * vx) < 0) ? -1 : 1; //((ux,uy),(vx, vy))
    float angleExtent = radiansToDegrees( sign * acos(uv / uv_norm));
    if (!isCounterClockwise && angleExtent > 0) angleExtent -= 360;
    else if (isCounterClockwise && angleExtent < 0) angleExtent += 360;
    angleStart = fmod(angleStart, 360);
    angleExtent = fmod(angleExtent, 360);
    
    NSNumber * angleStartNumber = [NSNumber numberWithFloat:angleStart];
    NSNumber * angleExtentNumber = [NSNumber numberWithFloat:angleExtent];
    NSNumber * cxNumber = [NSNumber numberWithFloat:cx];
    NSNumber * cyNumber = [NSNumber numberWithFloat:cy];

    NSDictionary * resultDictionary = @{@"angleStart": angleStartNumber,
            @"angleExtent": angleExtentNumber,
            @"cx": cxNumber,
            @"cy": cyNumber};
    
    return resultDictionary;
}


// from WebKit - https://github.com/WebKit/webkit/blob/master/Source/WebCore/svg/SVGPathParser.cpp
/*

// This works by converting the SVG arc to "simple" beziers.
// Partly adapted from Niko's code in kdelibs/kdecore/svgicons.
// See also SVG implementation notes: http://www.w3.org/TR/SVG11/implnote.html#ArcConversionEndpointToCenter
bool SVGPathParser::decomposeArcToCubic(float angle, float rx, float ry, FloatPoint& point1, FloatPoint& point2, bool largeArcFlag, bool sweepFlag)
{
    FloatSize midPointDistance = point1 - point2;
    midPointDistance.scale(0.5f);

    AffineTransform pointTransform;
    pointTransform.rotate(-angle);

    FloatPoint transformedMidPoint = pointTransform.mapPoint(FloatPoint(midPointDistance.width(), midPointDistance.height()));
    float squareRx = rx * rx;
    float squareRy = ry * ry;
    float squareX = transformedMidPoint.x() * transformedMidPoint.x();
    float squareY = transformedMidPoint.y() * transformedMidPoint.y();

    // Check if the radii are big enough to draw the arc, scale radii if not.
    // http://www.w3.org/TR/SVG11/implnote.html#ArcCorrectionOutOfRangeRadii
    float radiiScale = squareX / squareRx + squareY / squareRy;
    if (radiiScale > 1) {
        rx *= sqrtf(radiiScale);
        ry *= sqrtf(radiiScale);
    }

    pointTransform.makeIdentity();
    pointTransform.scale(1 / rx, 1 / ry);
    pointTransform.rotate(-angle);

    point1 = pointTransform.mapPoint(point1);
    point2 = pointTransform.mapPoint(point2);
    FloatSize delta = point2 - point1;

    float d = delta.width() * delta.width() + delta.height() * delta.height();
    float scaleFactorSquared = std::max(1 / d - 0.25f, 0.f);

    float scaleFactor = sqrtf(scaleFactorSquared);
    if (sweepFlag == largeArcFlag)
        scaleFactor = -scaleFactor;

    delta.scale(scaleFactor);
    FloatPoint centerPoint = point1 + point2;
    centerPoint.scale(0.5f, 0.5f);
    centerPoint.move(-delta.height(), delta.width());

    float theta1 = FloatPoint(point1 - centerPoint).slopeAngleRadians();
    float theta2 = FloatPoint(point2 - centerPoint).slopeAngleRadians();

    float thetaArc = theta2 - theta1;
    if (thetaArc < 0 && sweepFlag)
        thetaArc += 2 * piFloat;
    else if (thetaArc > 0 && !sweepFlag)
        thetaArc -= 2 * piFloat;

    pointTransform.makeIdentity();
    pointTransform.rotate(angle);
    pointTransform.scale(rx, ry);

    // Some results of atan2 on some platform implementations are not exact enough. So that we get more
    // cubic curves than expected here. Adding 0.001f reduces the count of sgements to the correct count.
    int segments = ceilf(fabsf(thetaArc / (piOverTwoFloat + 0.001f)));
    for (int i = 0; i < segments; ++i) {
        float startTheta = theta1 + i * thetaArc / segments;
        float endTheta = theta1 + (i + 1) * thetaArc / segments;

        float t = (8 / 6.f) * tanf(0.25f * (endTheta - startTheta));
        if (!std::isfinite(t))
            return false;
        float sinStartTheta = sinf(startTheta);
        float cosStartTheta = cosf(startTheta);
        float sinEndTheta = sinf(endTheta);
        float cosEndTheta = cosf(endTheta);

        point1 = FloatPoint(cosStartTheta - t * sinStartTheta, sinStartTheta + t * cosStartTheta);
        point1.move(centerPoint.x(), centerPoint.y());
        FloatPoint targetPoint = FloatPoint(cosEndTheta, sinEndTheta);
        targetPoint.move(centerPoint.x(), centerPoint.y());
        point2 = targetPoint;
        point2.move(t * sinEndTheta, -t * cosEndTheta);

        m_consumer.curveToCubic(pointTransform.mapPoint(point1), pointTransform.mapPoint(point2),
                                 pointTransform.mapPoint(targetPoint), AbsoluteCoordinates);
    }
    return true;
}
*/



@end
