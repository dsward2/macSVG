//
//  PathTests.m
//  macSVGTests
//
//  How the path code behaves today, so that a Swift version can be checked against it. The expected path
//  data is what macSVG writes. Where possible, the drawing is also compared with PathTestDrawing, which
//  reads path data separately.
//
//  The tests named testKnownFault... say what the code should do, and are expected to fail. Xcode reports
//  one of them when its fault is fixed: then remove its XCTExpectFailure line.
//

#import <XCTest/XCTest.h>
#import "PathFunctions.h"
#import "PathSegment.h"
#import "PathTestSupport.h"
#import "SVGPathEditor.h"
#import "SVGPolylineEditor.h"

typedef NSArray * (^PathOperation)(PathFunctions * functions, NSMutableArray * segments);

@interface PathFunctions (Tests)
- (NSMutableArray *)convertToAbsoluteCoordinatesWithPathSegmentsArray:(NSMutableArray *)segments;
@end

@interface PathTests : XCTestCase
@property (strong) PathTestWindow * window;
@end

@implementation PathTests

- (void)setUp
{
    self.window = [[PathTestWindow alloc] init];
}

- (NSString *)apply:(PathOperation)operation to:(NSString *)path
{
    return [self.window string:operation(self.window.pathFunctions, [self.window segments:path])];
}

// Each input with its expected result. With a transform, also checks that the result draws the transformed input.
- (void)check:(NSDictionary<NSString *, NSString *> *)paths transform:(const CGAffineTransform *)transform
        operation:(PathOperation)operation
{
    for (NSString * path in paths)
    {
        NSString * result = [self apply:operation to:path];
        XCTAssertEqualObjects(result, paths[path], @"from %@", path);
        if (transform != NULL)
        {
            [self check:result draws:path transform:*transform];
        }
    }
}

- (void)check:(NSString *)result draws:(NSString *)path transform:(CGAffineTransform)transform
{
    double distance = PathTestDistance(PathTestDrawing(result), PathTestTransform(PathTestDrawing(path), transform));
    XCTAssertLessThan(distance, 0.001, @"%@ became %@", path, result);
}

#pragma mark - reading and writing path data

- (void)testParse
{
    CGAffineTransform same = CGAffineTransformIdentity;
    [self check:@{
        @"M10 20L30 40": @"M10,20 L30,40",
        @"  M 10,20\n\tL 30 , 40  ": @"M10,20 L30,40",
        @"m10 20l30 40": @"M10,20 l30,40",      // the first point is always absolute
        @"M10 20H50V60h-10v-5": @"M10,20 H50 V60 h-10 v-5",
        @"M10 20L30 40 50 60": @"M10,20 L30,40 L50,60",
        @"M10 20l5 5 5-5-5-5": @"M10,20 l5,5 l5,-5 l-5,-5",
        @"M10 20C20 30 40 50 60 20S80 0 100 20": @"M10,20 C20,30 40,50 60,20 S80,0 100,20",
        @"M10 20q20 40 40 0t40 0": @"M10,20 q20,40 40,0 t40,0",
        @"M10 20A30 20 0 0 1 60 40a30 20 30 1 0 50 20": @"M10,20 A30,20 0 0 1 60,40 a30,20 30 1 0 50,20",
        @"M10 20L50 20L50 60ZM100 100L120 100Z": @"M10,20 L50,20 L50,60  Z M100,100 L120,100  Z",
        @"M.5.5L1.5-2.5": @"M.5,.5 L1.5,-2.5",
        @"M10 20L30 40e-1": @"M10,20 L30,40e-1",
        @"M10 20L": @"M10,20",
        @"M10,20 30,40 50,10": @"M10,20 L30,40 L50,10",         // after the first point, lines
        @"m10 20 30 40 5-5": @"M10,20 l30,40 l5,-5",
        @"M10 20 30 40ZM50 60 70 80H5": @"M10,20 L30,40  Z M50,60 L70,80 H5",
        @"M10 20m5 5 6 6m7 7": @"M10,20 m5,5 l6,6 m7,7",
        @"M10 20M30 40L50 60": @"M10,20 M30,40 L50,60",         // a written M is never a line
        @"M10 20a30 20 0 0150 20": @"M10,20 a30,20 0 0 1 50,20",    // flags need no spaces
        @"M10 20a30 20 0 10-50-20": @"M10,20 a30,20 0 1 0 -50,-20",
        @"M10 20a30 20 0 01.5.5L9 9": @"M10,20 a30,20 0 0 1 .5,.5 L9,9",
        @"M10 20A30 20 15 1,0 60 40 30 20 0 0190 50": @"M10,20 A30,20 15 1 0 60,40 A30,20 0 0 1 90,50",
        @"M10 20a10 10 0 000 9 10 10 0 110-9": @"M10,20 a10,10 0 0 0 0,9 a10,10 0 1 1 0,-9",
        @"M10 20L3E1 40e0 5E-1-2E+1": @"M10,20 L3E1,40e0 L5E-1,-2E+1",
        @"": @"",
    } transform:&same operation:^(PathFunctions * functions, NSMutableArray * segments) { return segments; }];
}

- (void)testInvalidArcFlagsKeepTheirValues
{
    [self check:@{
        @"M360 120a25 25 0 1 -1 25 25": @"M360,120 a25,25 0 1 -1 25,25",
        @"M360 200a25 25 0 -1 0 25 -25": @"M360,200 a25,25 0 -1 0 25,-25",
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) { return segments; }];
}

- (void)testAbsoluteValues
{
    NSArray<PathSegment *> * segments = [self.window segments:@"M10 20c10 10 30 30 50 0h5v-7l-5 7s1 2 3 4"];
    NSMutableArray * values = [NSMutableArray array];
    for (PathSegment * segment in segments)
    {
        [values addObject:[NSString stringWithFormat:@"%C from %g,%g to %g,%g", segment.pathCommand, segment.absoluteStartXFloat,
                segment.absoluteStartYFloat, segment.absoluteXFloat, segment.absoluteYFloat]];
    }
    NSArray * expected = @[@"M from 10,20 to 10,20", @"c from 10,20 to 60,20", @"h from 60,20 to 65,20",
            @"v from 65,20 to 65,13", @"l from 65,13 to 60,20", @"s from 60,20 to 63,24"];
    XCTAssertEqualObjects(values, expected);
    XCTAssertEqual(segments[1].absoluteX1Float, 20);
    XCTAssertEqual(segments[1].absoluteY1Float, 30);
    XCTAssertEqual(segments[1].absoluteX2Float, 40);
    XCTAssertEqual(segments[1].absoluteY2Float, 50);

    for (NSUInteger i = 0; i < segments.count; i++)
    {
        NSPoint end = [self.window.pathEditor endPointForSegmentIndex:i pathSegmentsArray:segments];
        XCTAssertEqual(end.x, segments[i].absoluteXFloat, @"segment %lu", i);
        XCTAssertEqual(end.y, segments[i].absoluteYFloat, @"segment %lu", i);
    }
}

- (void)testSegmentCopyIsIndependent
{
    PathSegment * original = [self.window segments:@"M10 20A30 20 15 1 0 60 40"][1];
    PathSegment * copy = [[PathSegment alloc] init];
    [copy copyValuesFromPathSegment:original];
    XCTAssertEqualObjects([self.window string:@[copy]], @"A30,20 15 1 0 60,40");

    copy.xFloat = 7.5f;
    copy.sweepFlagBool = YES;
    XCTAssertEqualObjects([self.window string:@[copy]], @"A30,20 15 1 1 7.5,40");
    XCTAssertEqualObjects([self.window string:@[original]], @"A30,20 15 1 0 60,40");
}

- (void)testNumbers
{
    PathSegment * segment = [[PathSegment alloc] init];
    XCTAssertEqualObjects([segment allocFloatString:12.5f], @"12.5");
    XCTAssertEqualObjects([segment allocFloatString:100.0f], @"100");
    XCTAssertEqualObjects([segment allocFloatString:0.0f], @"0");
    XCTAssertEqualObjects([segment allocFloatString:-0.25f], @"-0.25");
    XCTAssertEqualObjects([segment allocFloatString:0.0000001f], @"0");     // six decimal places
}

- (void)testPolylinePoints
{
    SVGPolylineEditor * editor = [[SVGPolylineEditor alloc] init];
    NSString * (^read)(NSString *) = ^(NSString * points) {
        return [editor buildStringWithPolylinePointsArray:[editor buildPolylinePointsArrayWithPointsString:points]];
    };
    XCTAssertEqualObjects(read(@" 150,120 200,120  200 160 "), @"150,120 200,120 200,160 ");
    XCTAssertEqualObjects(read(@"1.5 -2;3,4"), @"1.5,-2 3,4 ");
    XCTAssertEqualObjects(read(@"1,2 3"), @"");      // an odd number of values gives no points
}

#pragma mark - conversions

- (void)testAbsolute
{
    CGAffineTransform same = CGAffineTransformIdentity;
    [self check:@{
        @"M10 20l20 0l0 20l-15 0": @"M10,20 L30,20 L30,40 L15,40",
        @"M10 20H50V60h-10v-5": @"M10,20 H50 V60 H40 V55",
        @"M10 20c10 10 30 30 50 0s20-20 40 0": @"M10,20 C20,30 40,50 60,20 S80,0 100,20",
        @"M10 20q20 40 40 0t40 0": @"M10,20 Q30,60 50,20 T90,20",
        @"M10 20a30 20 30 1 0 50 20": @"M10,20 A30,20 30 1 0 60,40",
        @"M10 20l40 0l0 40z": @"M10,20 L50,20 L50,60  z",
    } transform:&same operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions convertToAbsoluteCoordinatesWithPathSegmentsArray:segments];
    }];
}

- (void)testAbsoluteFromElement
{
    NSXMLElement * element = [[NSXMLElement alloc] initWithXMLString:@"<path d='M10 20l20 5'/>" error:NULL];
    XCTAssertEqualObjects([self.window string:[self.window.pathFunctions convertToAbsoluteCoordinates:element]], @"M10,20 L30,25");
}

- (void)testRelative
{
    CGAffineTransform same = CGAffineTransformIdentity;
    [self check:@{
        @"M10 20L30 40": @"M10,20 l20,20",
        @"m10 20l30 40": @"M10,20 l30,40",
        @"M10 20H50V60h-10v-5": @"M10,20 h40 v40 h-10 v-5",
        @"M10 20C20 30 40 50 60 20S80 0 100 20": @"M10,20 c10,10 30,30 50,0 s20,-20 40,0",
        @"M10 20Q30 60 50 20T90 20": @"M10,20 q20,40 40,0 t40,0",
        @"M10 20A30 20 0 0 1 60 40": @"M10,20 a30,20 0 0 1 50,20",
        @"M10 20L50 20L50 60ZM100 100L120 100Z": @"M10,20 l40,0 l0,40  z m90,80 l20,0  z",
        @"M10 20L50 20L50 60zl5 5": @"M10,20 l40,0 l0,40  z l5,5",
    } transform:&same operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions convertToRelativeCoordinatesWithPathSegmentsArray:segments];
    }];
}

- (void)testCurvesToCubic
{
    CGAffineTransform same = CGAffineTransformIdentity;
    [self check:@{
        @"M10 20l20 0h5": @"M10,20 L30,20 H35",
        @"M10 20c10 10 30 30 50 0s20-20 40 0": @"M10,20 C20,30 40,50 60,20 C80,-10 80,0 100,20",
        @"M10 20Q30 60 50 20T90 20": @"M10,20 C23.333334,46.666668 36.666668,46.666668 50,20 C63.333332,-6.666667 76.666664,-6.666667 90,20",
        @"M10 20S30 40 60 20": @"M10,20 C10,20 30,40 60,20",
        @"M10 20a30 20 30 1 0 50 20": @"M10,20 A30,20 30 1 0 60,40",       // arcs stay arcs
    } transform:&same operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions convertCurvesToAbsoluteCubicBezierWithPathSegmentsArray:segments];
    }];
}

- (void)testAllToCubic
{
    // both control points of a line are at its end, so it has the same shape but not the same evenly spaced points
    [self check:@{
        @"M10 20l20 0l0 20z": @"M10,20 C30,20 30,20 30,20 C30,40 30,40 30,40  z",
        @"M10 20L50 20Q70 40 50 60": @"M10,20 C50,20 50,20 50,20 C63.333332,33.333332 63.333332,46.666668 50,60",
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions convertPathToAbsoluteCubicBezierWithPathSegmentsArray:segments];
    }];
}

#pragma mark - transforms

- (void)testTranslate
{
    CGAffineTransform moved = CGAffineTransformMakeTranslation(5, -3);
    [self check:@{
        @"M10 20L30 40": @"M15,17 L35,37",
        @"m10 20l30 40": @"M15,17 l30,40",
        @"M10 20H50V60h-10v-5": @"M15,17 H55 V57 h-10 v-5",
        @"M10 20C20 30 40 50 60 20S80 0 100 20": @"M15,17 C25,27 45,47 65,17 S85,-3 105,17",
        @"M10 20Q30 60 50 20t40 0": @"M15,17 Q35,57 55,17 t40,0",
        @"M10 20A30 20 30 0 1 60 40": @"M15,17 A30,20 30 0 1 65,37",
        @"M10 20L50 20L50 60ZM100 100L120 100Z": @"M15,17 L55,17 L55,57  Z M105,97 L125,97  Z",
    } transform:&moved operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions translatePathCoordinatesWithPathSegmentsArray:segments x:5 y:-3];
    }];
}

- (void)testScale
{
    CGAffineTransform scaled = CGAffineTransformMake(2, 0, 0, 3, -10, -40);     // about the start of the path, 10,20
    [self check:@{
        @"M10 20L30 40": @"M10,20 L50,80",
        @"M10 20H50V60h-10v-5": @"M10,20 H90 V140 h-20 v-15",
        @"M10 20c10 10 30 30 50 0s20-20 40 0": @"M10,20 c20,30 60,90 100,0 s40,-60 80,0",
        @"M10 20Q30 60 50 20T90 20": @"M10,20 Q50,140 90,20 T170,20",
        @"M10 20A30 20 0 0 1 60 40": @"M10,20 A60,60 0 0 1 110,80",
        @"M10 20l40 0l0 40z": @"M10,20 l80,0 l0,120  z",
    } transform:&scaled operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions scalePathCoordinatesWithPathSegmentsArray:segments scaleX:2 scaleY:3];
    }];
}

- (void)testRotate
{
    // a quarter turn about 10,20; compared as drawings, because sines leave numbers such as 9.999998
    CGAffineTransform turned = CGAffineTransformMake(0, 1, -1, 0, 30, 10);
    for (NSString * path in @[@"M10 20L30 40", @"m10 20l30 40", @"M10 20H50V60h-10v-5", @"M10 20c10 10 30 30 50 0s20-20 40 0",
            @"M10 20Q30 60 50 20T90 20", @"M10 20L50 20L50 60ZM100 100L120 100Z"])
    {
        NSString * result = [self apply:^(PathFunctions * functions, NSMutableArray * segments) {
            return [functions rotatePathCoordinatesWithPathSegmentsArray:segments x:10 y:20 degrees:90];
        } to:path];
        [self check:result draws:path transform:turned];
    }
}

- (void)testFlip
{
    CGAffineTransform horizontally = CGAffineTransformMake(-1, 0, 0, 1, 20, 0);     // about the start of the path, x = 10
    [self check:@{
        @"M10 20L30 40": @"M10,20 L-10,40",
        @"M10 20H50V60h-10v-5": @"M10,20 H-30 V60 h10 v-5",
        @"M10 20C20 30 40 50 60 20s20-20 40 0": @"M10,20 C0,30 -20,50 -40,20 s-20,-20 -40,0",
        @"M10 20q20 40 40 0t40 0": @"M10,20 q-20,40 -40,0 t-40,0",
        @"M10 20L50 20L50 60Z": @"M10,20 L-30,20 L-30,60  Z",
    } transform:&horizontally operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions flipPathHorizontallyWithPathSegmentsArray:segments];
    }];

    CGAffineTransform vertically = CGAffineTransformMake(1, 0, 0, -1, 0, 60);       // halfway between start and end, y = 30
    [self check:@{
        @"M10 20L30 40": @"M10,40 L30,20",
        @"M10 20V50h10V40": @"M10,40 V10 h10 V20",
        @"M10 20C20 30 40 50 60 40": @"M10,40 C20,30 40,10 60,20",
        @"M10 20Q30 60 50 40": @"M10,40 Q30,0 50,20",
    } transform:&vertically operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions flipPathVerticallyWithPathSegmentsArray:segments];
    }];
}

- (void)testTransform
{
    CGAffineTransform skewed = CGAffineTransformMake(1.5, 0.5, -0.25, 2, 7, -3);
    PathOperation skew = ^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions transformPathSegmentsArray:segments transform:skewed selectedKeys:nil];
    };
    for (NSString * path in @[@"m10 20l30 40h5v-5", @"M10 20c10 10 30 30 50 0s20-20 40 0", @"M10 20q20 40 40 0t40 0",
            @"M10 20l40 0l0 40zm100 100l20 0l0 30z", @"M10 20L50 20L50 60zl5 5"])
    {
        [self check:[self apply:skew to:path] draws:path transform:skewed];
    }

    CGAffineTransform turned = CGAffineTransformMake(0, 1, -1, 0, 30, 10);
    [self check:@{
        @"M10 20h40v40h-10": @"M10,20 L10,60 L-30,60 L-30,50",
        @"M10 20A30 20 0 0 1 60 40": @"M10,20 A30,20 90 0 1 -10,70",
    } transform:&turned operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions transformPathSegmentsArray:segments transform:turned selectedKeys:nil];
    }];

    CGAffineTransform flipped = CGAffineTransformMake(-1, 0, 0, 1, 20, 0);
    NSString * arc = @"M10 20A30 20 30 1 0 60 40";
    NSString * result = [self apply:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions transformPathSegmentsArray:segments transform:flipped selectedKeys:nil];
    } to:arc];
    [self check:result draws:arc transform:flipped];
}

- (void)testPointsAndSelectedPoints
{
    NSMutableArray * segments = [self.window segments:@"M10 20C20 30 40 50 60 20L80 20Z"];
    NSArray * points = [self.window.pathFunctions pointsForPathSegmentsArray:segments];
    NSMutableArray * found = [NSMutableArray array];
    for (NSDictionary * point in points)
    {
        [found addObject:[NSString stringWithFormat:@"%@ %@,%@", point[@"key"], point[@"x"], point[@"y"]]];
    }
    XCTAssertEqualObjects(found, (@[@"0:p 10,20", @"1:c1 20,30", @"1:c2 40,50", @"1:p 60,20", @"2:p 80,20"]));

    // an anchor takes its handles with it, a handle moves alone
    CGAffineTransform moved = CGAffineTransformMakeTranslation(1, 2);
    NSString * (^move)(NSString *) = ^(NSString * key) {
        return [self.window string:[self.window.pathFunctions transformPathSegmentsArray:segments transform:moved
                selectedKeys:[NSSet setWithObject:key]]];
    };
    XCTAssertEqualObjects(move(@"1:p"), @"M10,20 C20,30 41,52 61,22 L80,20  Z");
    XCTAssertEqualObjects(move(@"0:p"), @"M11,22 C21,32 40,50 60,20 L80,20  Z");
    XCTAssertEqualObjects(move(@"1:c1"), @"M10,20 C21,32 40,50 60,20 L80,20  Z");
    XCTAssertEqualObjects([self.window string:segments], @"M10,20 C20,30 40,50 60,20 L80,20  Z", @"the original must not change");
}

#pragma mark - changing the order of segments

- (void)testReverse
{
    [self check:@{
        @"M10 20L30 5L50 40": @"M50,40 L30,5 L10,20",
        @"M10 20H50V60": @"M50,60 V20 H10",
        @"M10 20C20 30 40 50 60 20S80 0 100 20": @"M100,20 C80,0 80,-10 60,20 C40,50 20,30 10,20",
        @"M10 20L50 20L50 60Z": @"M50,60 L50,20 L10,20  Z",
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions reversePathWithPathSegmentsArray:segments];
    }];
}

- (void)testMirror
{
    // the path editor adds these segments to the end of the original path
    [self check:@{
        @"M10 20L30 40": @"L50,20 M50,20",
        @"M10 20L30 5L50 40L70 10": @"L90,40 L110,5 L130,20 M130,20",
        @"M10 20C20 30 40 50 60 20": @"C80,50 100,30 110,20 M110,20",
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions mirrorPathHorizontallyWithPathSegmentsArray:segments];
    }];
    [self check:@{
        @"M10 20L30 40": @"L10,60 M10,60",
        @"M10 20C20 30 40 50 60 20": @"C40,-10 20,10 10,20 M10,20",
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions mirrorPathVerticallyWithPathSegmentsArray:segments];
    }];
}

- (void)testClose
{
    // moves the last point to the start
    [self check:@{
        @"M10 20L30 5L50 40L70 10": @"M10,20 L30,5 L50,40 L10,20  Z",
        @"M10 20l20 0l0 20l-15 0": @"M10,20 l20,0 l0,20 l-20,-20  z",
        @"M10 20H50V60h-10": @"M10,20 H50 V60 l-40,-40  z",
        @"M10 20L50 20L50 60Z": @"M10,20 L50,20 L50,60  Z",
        @"M10 20L30 40": @"M10,20 L30,40",     // too short to close
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions closePathWithPathSegmentsArray:segments];
    }];
}

- (void)testRotateSegments
{
    [self check:@{
        @"M10 20L50 20L50 60L10 60L10 20Z": @"M50,20 L50,60 L10,60 L10,20 L50,20  Z",
        @"M10 20l20 0": @"M10,20 L30,20",      // too short, but still becomes absolute
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions rotateSegmentsWithPathSegmentsArray:segments offset:-1];
    }];
    [self check:@{
        @"M10 20L50 20L50 60L10 60L10 20": @"M10,60 L10,20 L50,20 L50,60 L10,60",
    } transform:NULL operation:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions rotateSegmentsWithPathSegmentsArray:segments offset:1];
    }];
}

- (void)testSplit
{
    NSString * (^split)(NSString *, NSInteger) = ^(NSString * path, NSInteger index) {
        NSArray * parts = [self.window.pathFunctions splitPathSegmentsArray:[self.window segments:path] atIndex:index];
        return parts ? [NSString stringWithFormat:@"%@ | %@", [self.window string:parts[0]], [self.window string:parts[1]]] : @"none";
    };
    XCTAssertEqualObjects(split(@"M10 20L30 5L50 40", 2), @"M10,20 L30,5 | M30,5 L50,40");
    XCTAssertEqualObjects(split(@"M10 20L50 20L50 60Z", 2), @"M10,20 L50,20 | M50,20 L50,60 L10,20");
    XCTAssertEqualObjects(split(@"M10 20L30 40M50 60L70 80", 2), @"M10,20 L30,40 | M50,60 L70,80");
    XCTAssertEqualObjects(split(@"M10 20C20 30 40 50 60 20S80 0 100 20", 2), @"M10,20 C20,30 40,50 60,20 | M60,20 C80,-10 80,0 100,20");
    XCTAssertEqualObjects(split(@"M10 20L30 5L50 40", 1), @"none");
    XCTAssertEqualObjects(split(@"M10 20L30 5L50 40", 3), @"none");
}

- (void)testJoin
{
    NSString * (^join)(NSString *, NSString *) = ^(NSString * first, NSString * second) {
        return [self.window string:[self.window.pathFunctions joinPathSegmentsArray:[self.window segments:first]
                secondPathSegmentsArray:[self.window segments:second]]];
    };
    XCTAssertEqualObjects(join(@"M10 20L30 5", @"M30 5L50 40"), @"M10,20 L30,5 L50,40");
    XCTAssertEqualObjects(join(@"M10 20L30 5", @"m50 60l5 5"), @"M10,20 L30,5 M50,60 l5,5");
    XCTAssertEqualObjects(join(@"M10 20L30 5", @"M30 5L50 40L60 60Z"), @"M10,20 L30,5 M30,5 L50,40 L60,60  Z");
    XCTAssertEqualObjects(join(@"", @"M30 5L50 40"), @"M30,5 L50,40");
}

#pragma mark - known faults

- (void)expect:(PathOperation)operation of:(NSString *)path toDraw:(NSString *)expected fault:(NSString *)fault
{
    XCTExpectFailure(fault);
    NSString * result = [self apply:operation to:path];
    [self check:result draws:expected transform:CGAffineTransformIdentity];
}

- (void)testKnownFaultAbsoluteAfterSmallMoveto
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions convertToAbsoluteCoordinatesWithPathSegmentsArray:segments]; }
            of:@"m10 20l30 40" toDraw:@"M10 20L40 60" fault:@"The first point is added twice when the path starts with a small m"];
}

- (void)testKnownFaultAbsoluteAfterClose
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions convertToAbsoluteCoordinatesWithPathSegmentsArray:segments]; }
            of:@"M10 20L50 20L50 60zl5 5" toDraw:@"M10 20L50 20L50 60ZL15 25" fault:@"A relative command after z must count from the start of the subpath"];
}

- (void)testKnownFaultHorizontalLineToCubic
{
    XCTExpectFailure(@"H and V have only one coordinate, so the other becomes NAN");
    NSString * result = [self apply:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions convertPathToAbsoluteCubicBezierWithPathSegmentsArray:segments];
    } to:@"M10 20H50V60"];
    XCTAssertFalse([result.lowercaseString containsString:@"nan"], @"%@", result);
}

- (void)testKnownFaultReverseRelative
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions reversePathWithPathSegmentsArray:segments]; }
            of:@"M10 20l20 0l0 20" toDraw:@"M30 40L30 20L10 20" fault:@"Relative commands become zero length"];
}

- (void)testKnownFaultReverseArc
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions reversePathWithPathSegmentsArray:segments]; }
            of:@"M10 20A30 20 0 0 1 60 40" toDraw:@"M60 40A30 20 0 0 0 10 20" fault:@"The sweep flag of an absolute arc must change"];
}

- (void)testKnownFaultReverseSmoothCurveAfterMoveto
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions reversePathWithPathSegmentsArray:segments]; }
            of:@"M10 20S30 40 60 20" toDraw:@"M60 20C30 40 10 20 10 20" fault:@"A control point becomes 0,0"];
}

- (void)testKnownFaultMirrorRelative
{
    XCTExpectFailure(@"Relative curves are given absolute control points");
    NSString * result = [self apply:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions mirrorPathHorizontallyWithPathSegmentsArray:segments];
    } to:@"M10 20c10 10 30 30 50 0"];
    [self check:[@"M60 20" stringByAppendingString:result] draws:@"M60 20C80 50 100 30 110 20M110 20" transform:CGAffineTransformIdentity];
}

- (void)testKnownFaultMirrorEmptyPath
{
    XCTExpectFailure(@"An empty path raises an exception");
    XCTAssertNoThrow([self.window.pathFunctions mirrorPathHorizontallyWithPathSegmentsArray:[NSMutableArray array]]);
}

- (void)testKnownFaultFlipArc
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions flipPathHorizontallyWithPathSegmentsArray:segments]; }
            of:@"M10 20A30 20 0 0 1 60 40" toDraw:@"M10 20A30 20 0 0 0 -40 40" fault:@"The sweep flag of an arc must change"];
}

- (void)testKnownFaultFlipQuadratic
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions flipPathHorizontallyWithPathSegmentsArray:segments]; }
            of:@"M10 20Q30 60 50 20" toDraw:@"M10 20Q-10 60 -30 20" fault:@"The control point of an absolute Q goes to the end point's x"];
}

- (void)testKnownFaultFlipAfterSmallMoveto
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions flipPathHorizontallyWithPathSegmentsArray:segments]; }
            of:@"m10 20l30 40" toDraw:@"M10 20l-30 40" fault:@"A path that starts with a small m moves"];
}

- (void)testKnownFaultScaleAfterSmallMoveto
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions scalePathCoordinatesWithPathSegmentsArray:segments scaleX:2 scaleY:3]; }
            of:@"m10 20l30 40" toDraw:@"M10 20l60 120" fault:@"A path that starts with a small m moves"];
}

- (void)testKnownFaultRotateArc
{
    [self expect:^(PathFunctions * functions, NSMutableArray * segments) { return [functions rotatePathCoordinatesWithPathSegmentsArray:segments x:10 y:20 degrees:90]; }
            of:@"M10 20A30 20 0 0 1 60 40" toDraw:@"M10 20A30 20 90 0 1 -10 70" fault:@"The ellipse of an arc must turn too"];
}

- (void)testKnownFaultRotateSegmentsRightOpensPath
{
    XCTExpectFailure(@"Moving the start to the right loses the Z of a closed path");
    NSString * result = [self apply:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions rotateSegmentsWithPathSegmentsArray:segments offset:1];
    } to:@"M10 20L50 20L50 60L10 60L10 20Z"];
    XCTAssertTrue([result hasSuffix:@"Z"], @"%@", result);
}

- (void)testKnownFaultCloseSecondSubpath
{
    XCTExpectFailure(@"A short second subpath is closed at the start of the first one");
    NSString * result = [self apply:^(PathFunctions * functions, NSMutableArray * segments) {
        return [functions closePathWithPathSegmentsArray:segments];
    } to:@"M10 20L30 40ZM50 60L70 80"];
    XCTAssertFalse([result containsString:@"M50,60 L10,20"], @"%@", result);
}

@end
