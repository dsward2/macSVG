//
//  PathTestSupport.m
//  macSVGTests
//

#import "PathTestSupport.h"
#import <Cocoa/Cocoa.h>
#import "PathFunctions.h"
#import "PathSegment.h"
#import "SVGPathEditor.h"

@interface SVGPathEditor (Tests)
- (NSMutableString *)allocFloatString:(float)number;     // the same as in MacSVGDocument
@end

@implementation PathTestWindow

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _pathEditor = [[SVGPathEditor alloc] init];
        _pathFunctions = [[PathFunctions alloc] init];
        _pathFunctions.macSVGDocumentWindowController = (id)self;
    }
    return self;
}

// what PathFunctions uses of the window controller, web view controller and document
- (id)svgWebKitController { return self; }
- (id)document { return self; }
- (NSMutableString *)allocFloatString:(float)number { return [self.pathEditor allocFloatString:number]; }
- (NSMutableArray *)buildPathSegmentsArrayWithPathString:(NSString *)string { return [self.pathEditor buildPathSegmentsArrayWithPathString:string]; }
- (void)updatePathSegmentsAbsoluteValues:(NSMutableArray *)segments { [self.pathEditor updatePathSegmentsAbsoluteValues:segments]; }
- (NSPoint)endPointForSegmentIndex:(NSInteger)index pathSegmentsArray:(NSArray *)segments
{
    return [self.pathEditor endPointForSegmentIndex:index pathSegmentsArray:segments];
}

- (NSMutableArray<PathSegment *> *)segments:(NSString *)pathString
{
    NSMutableArray * segments = [self.pathEditor buildPathSegmentsArrayWithPathString:pathString];
    return segments;
}

- (NSString *)string:(NSArray<PathSegment *> *)segments
{
    return [[self.pathEditor buildPathStringWithPathSegmentsArray:segments]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

@end

#pragma mark - reading path data independently

static const int kPointsPerSegment = 8;

static CGPoint ArcPoint(CGPoint start, CGPoint end, double rx, double ry, double degrees, BOOL large, BOOL sweep, double t)
{
    // SVG 1.1, appendix F.6
    rx = fabs(rx);
    ry = fabs(ry);
    if (rx == 0 || ry == 0)
    {
        return CGPointMake(start.x + (end.x - start.x) * t, start.y + (end.y - start.y) * t);
    }
    double phi = degrees * M_PI / 180, c = cos(phi), s = sin(phi);
    double dx = (start.x - end.x) / 2, dy = (start.y - end.y) / 2;
    double x1 = c * dx + s * dy, y1 = -s * dx + c * dy;
    double tooSmall = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry);
    if (tooSmall > 1)
    {
        rx *= sqrt(tooSmall);
        ry *= sqrt(tooSmall);
    }
    double below = rx * rx * y1 * y1 + ry * ry * x1 * x1;
    double root = below == 0 ? 0 : sqrt(MAX(0, (rx * rx * ry * ry - below) / below)) * (large == sweep ? -1 : 1);
    double cx1 = root * rx * y1 / ry, cy1 = -root * ry * x1 / rx;
    double cx = c * cx1 - s * cy1 + (start.x + end.x) / 2, cy = s * cx1 + c * cy1 + (start.y + end.y) / 2;
    double from = atan2((y1 - cy1) / ry, (x1 - cx1) / rx), to = atan2((-y1 - cy1) / ry, (-x1 - cx1) / rx);
    double extent = to - from;
    if (sweep && extent < 0) extent += 2 * M_PI;
    if (!sweep && extent > 0) extent -= 2 * M_PI;
    double angle = from + extent * t;
    return CGPointMake(cx + rx * cos(angle) * c - ry * sin(angle) * s, cy + rx * cos(angle) * s + ry * sin(angle) * c);
}

NSArray<NSArray<NSValue *> *> * PathTestDrawing(NSString * pathString)
{
    NSMutableArray * subpaths = [NSMutableArray array];
    NSScanner * scanner = [NSScanner scannerWithString:pathString];
    scanner.charactersToBeSkipped = [NSCharacterSet characterSetWithCharactersInString:@" ,\t\r\n"];
    NSCharacterSet * commands = [NSCharacterSet characterSetWithCharactersInString:@"MmLlHhVvCcSsQqTtAaZz"];

    CGPoint current = CGPointZero, subpathStart = CGPointZero, control = CGPointZero;
    unichar command = 0, previous = 0;

    while (!scanner.isAtEnd)
    {
        NSString * found = nil;
        if ([scanner scanCharactersFromSet:commands intoString:&found])
        {
            for (NSUInteger i = 0; i + 1 < found.length; i++)
            {
                if (toupper([found characterAtIndex:i]) == 'Z')     // "ZM"
                {
                    scanner.scanLocation -= found.length - i - 1;
                    found = [found substringToIndex:i + 1];
                }
            }
            command = [found characterAtIndex:found.length - 1];
        }
        else if (command == 'M') command = 'L';
        else if (command == 'm') command = 'l';

        unichar kind = (unichar)toupper(command);
        NSUInteger count = kind == 'Z' ? 0 : (kind == 'H' || kind == 'V') ? 1 : (kind == 'S' || kind == 'Q') ? 4 : kind == 'C' ? 6 : kind == 'A' ? 7 : 2;
        double values[7] = {0};
        double * n = values;
        for (NSUInteger i = 0; i < count; i++)
        {
            if (kind == 'A' && (i == 3 || i == 4))      // flags need no space after them
            {
                NSString * flag = nil;
                if ([scanner scanString:@"0" intoString:&flag]) n[i] = 0;
                else if ([scanner scanString:@"1" intoString:&flag]) n[i] = 1;
                else return subpaths;
            }
            else if (![scanner scanDouble:&n[i]])
            {
                return subpaths;
            }
        }
        BOOL relative = command != kind;
        CGPoint (^at)(int) = ^(int i) { return CGPointMake(n[i] + (relative ? current.x : 0), n[i + 1] + (relative ? current.y : 0)); };

        CGPoint a = current, b = current, c = current, d = current;
        BOOL afterCubic = previous == 'C' || previous == 'S', afterQuadratic = previous == 'Q' || previous == 'T';
        CGPoint mirrored = CGPointMake(2 * current.x - control.x, 2 * current.y - control.y);
        CGPoint q = current;
        switch (kind)
        {
            case 'M': case 'L': case 'T': d = at(0); break;
            case 'H': d.x = n[0] + (relative ? current.x : 0); break;
            case 'V': d.y = n[0] + (relative ? current.y : 0); break;
            case 'C': b = at(0); c = at(2); d = at(4); break;
            case 'S': b = afterCubic ? mirrored : current; c = at(0); d = at(2); break;
            case 'Q': q = at(0); d = at(2); break;
            case 'A': d = at(5); break;
            case 'Z': d = subpathStart; break;
        }
        if (kind == 'T') q = afterQuadratic ? mirrored : current;

        if (kind == 'M')
        {
            [subpaths addObject:[NSMutableArray arrayWithObject:[NSValue valueWithPoint:d]]];
            subpathStart = d;
        }
        else
        {
            if (previous == 'Z')    // the next subpath starts where the last one did
            {
                [subpaths addObject:[NSMutableArray arrayWithObject:[NSValue valueWithPoint:current]]];
            }
            for (int i = 1; i <= kPointsPerSegment; i++)
            {
                double t = (double)i / kPointsPerSegment, u = 1 - t;
                CGPoint p = CGPointMake(a.x * u + d.x * t, a.y * u + d.y * t);
                if (kind == 'C' || kind == 'S')
                    p = CGPointMake(u*u*u*a.x + 3*u*u*t*b.x + 3*u*t*t*c.x + t*t*t*d.x, u*u*u*a.y + 3*u*u*t*b.y + 3*u*t*t*c.y + t*t*t*d.y);
                else if (kind == 'Q' || kind == 'T')
                    p = CGPointMake(u*u*a.x + 2*u*t*q.x + t*t*d.x, u*u*a.y + 2*u*t*q.y + t*t*d.y);
                else if (kind == 'A')
                    p = ArcPoint(a, d, n[0], n[1], n[2], n[3] != 0, n[4] != 0, t);
                [subpaths.lastObject addObject:[NSValue valueWithPoint:p]];
            }
        }
        control = (kind == 'C' || kind == 'S') ? c : (kind == 'Q' || kind == 'T') ? q : d;
        current = d;
        previous = kind;
    }
    return subpaths;
}

NSArray<NSArray<NSValue *> *> * PathTestTransform(NSArray<NSArray<NSValue *> *> * drawing, CGAffineTransform transform)
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSArray<NSValue *> * subpath in drawing)
    {
        NSMutableArray * points = [NSMutableArray array];
        for (NSValue * value in subpath)
        {
            [points addObject:[NSValue valueWithPoint:CGPointApplyAffineTransform(value.pointValue, transform)]];
        }
        [result addObject:points];
    }
    return result;
}

double PathTestDistance(NSArray<NSArray<NSValue *> *> * first, NSArray<NSArray<NSValue *> *> * second)
{
    if (first.count != second.count)
    {
        return INFINITY;
    }
    double largest = 0;
    for (NSUInteger i = 0; i < first.count; i++)
    {
        if (first[i].count != second[i].count)
        {
            return INFINITY;
        }
        for (NSUInteger j = 0; j < first[i].count; j++)
        {
            NSPoint a = first[i][j].pointValue, b = second[i][j].pointValue;
            largest = MAX(largest, hypot(a.x - b.x, a.y - b.y));
        }
    }
    return largest;
}
