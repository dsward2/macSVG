//
//  AnimationLoopTests.m
//  macSVGTests
//
//  The length of one loop of the animation, used by the timeline and the export sheets.
//

#import <XCTest/XCTest.h>
#import "AnimationLoopEstimator.h"

@interface AnimationLoopTests : XCTestCase
@end

@implementation AnimationLoopTests

- (NSXMLElement *)rootWithAnimations:(NSArray<NSString *> *)animations
{
    NSMutableString * text = [NSMutableString stringWithString:@"<svg xmlns='http://www.w3.org/2000/svg'><rect>"];
    for (NSString * attributes in animations)
    {
        [text appendFormat:@"<animate attributeName='x' %@/>", attributes];
    }
    [text appendString:@"</rect></svg>"];
    NSError * error = nil;
    NSXMLDocument * document = [[NSXMLDocument alloc] initWithXMLString:text options:0 error:&error];
    XCTAssertNotNil(document, @"%@", error);
    NSXMLElement * root = document.rootElement;
    [root detach];
    return root;
}

- (void)check:(NSArray<NSString *> *)animations seconds:(double)seconds seamless:(BOOL)seamless
{
    AnimationLoopEstimate * estimate = [AnimationLoopEstimator estimateForRootElement:[self rootWithAnimations:animations]];
    XCTAssertEqualWithAccuracy(estimate.seconds, seconds, 0.0001, @"%@", animations);
    XCTAssertEqual(estimate.seamless, seamless, @"%@", animations);
    XCTAssertGreaterThan(estimate.explanation.length, 0);
}

- (void)testEstimate
{
    [self check:@[] seconds:0 seamless:NO];
    [self check:@[@"dur='indefinite'"] seconds:0 seamless:NO];
    [self check:@[@"dur='4s' begin='1s'"] seconds:5 seamless:NO];
    [self check:@[@"dur='4s' repeatCount='2.5'"] seconds:10 seamless:NO];
    [self check:@[@"dur='4s' repeatDur='7s'"] seconds:7 seamless:NO];
    [self check:@[@"dur='4s' repeatCount='indefinite'"] seconds:4 seamless:YES];
    [self check:@[@"dur='4s' repeatCount='indefinite'", @"dur='6s' repeatCount='indefinite'"] seconds:12 seamless:YES];
    [self check:@[@"dur='4s' repeatCount='indefinite'", @"dur='9s'"] seconds:12 seamless:YES];
    [self check:@[@"dur='7.001s' repeatCount='indefinite'", @"dur='11.003s' repeatCount='indefinite'"] seconds:11.003 seamless:NO];
}

- (void)testClockValues
{
    NSDictionary * values = @{@"4s": @4, @"500ms": @0.5, @"2min": @120, @"1h": @3600, @"12.5": @12.5, @" 3s ": @3,
            @"01:30": @90, @"1:02:03.5": @3723.5, @"other.end": @0, @"indefinite": @0, @"4 apples": @0};
    for (NSString * text in values)
    {
        [self check:@[[NSString stringWithFormat:@"dur='%@'", text]] seconds:[values[text] doubleValue] seamless:NO];
    }
}

- (void)testStoredLength
{
    NSXMLElement * root = [self rootWithAnimations:@[]];
    XCTAssertEqual([AnimationLoopEstimator storedExportSecondsForRootElement:root], 0);
    [AnimationLoopEstimator setStoredExportSeconds:7.25 onRootElement:root];
    XCTAssertEqualObjects([root attributeForName:kExportDurationAttribute].stringValue, @"7.25");
    XCTAssertEqual([AnimationLoopEstimator storedExportSecondsForRootElement:root], 7.25);
    [AnimationLoopEstimator setStoredExportSeconds:0 onRootElement:root];
    XCTAssertNil([root attributeForName:kExportDurationAttribute]);
}

- (void)testSecondsText
{
    XCTAssertEqualObjects([AnimationLoopEstimator stringForSeconds:4], @"4.0");
    XCTAssertEqualObjects([AnimationLoopEstimator stringForSeconds:4.5], @"4.5");
    XCTAssertEqualObjects([AnimationLoopEstimator stringForSeconds:4.256], @"4.26");
}

@end
