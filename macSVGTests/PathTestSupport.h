//
//  PathTestSupport.h
//  macSVGTests
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

@class PathFunctions;
@class PathSegment;
@class SVGPathEditor;

NS_ASSUME_NONNULL_BEGIN

// The path code asks the window controller for the path editor and for number formatting.
// This stands in for the window, so the tests need no window, web view or document.
@interface PathTestWindow : NSObject

@property (strong, readonly) SVGPathEditor * pathEditor;
@property (strong, readonly) PathFunctions * pathFunctions;

- (NSMutableArray<PathSegment *> *)segments:(NSString *)pathString;     // parsed as the path editor's menu commands do
- (NSString *)string:(NSArray<PathSegment *> *)segments;                // path data, without spaces at the end

@end

// What path data draws, read by separate code that follows the SVG specification and shares nothing with
// the app: each subpath as evenly spaced points on each segment. Commands do not matter, so "h10" and
// "L10 0" are the same. For a line, curve or arc in another form, use the same number of segments.
NSArray<NSArray<NSValue *> *> * PathTestDrawing(NSString * pathString);

NSArray<NSArray<NSValue *> *> * PathTestTransform(NSArray<NSArray<NSValue *> *> * drawing, CGAffineTransform transform);

// The largest distance between two drawings, or infinity if they have different numbers of segments or subpaths.
double PathTestDistance(NSArray<NSArray<NSValue *> *> * first, NSArray<NSArray<NSValue *> *> * second);

NS_ASSUME_NONNULL_END
