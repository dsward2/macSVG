//
//  PolygonGenerator.h
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/MacSVGPlugin.h>

@class PolygonGeneratorWindowController;

@interface PolygonGenerator : MacSVGPlugin
{
    IBOutlet PolygonGeneratorWindowController * polygonGeneratorWindowController;
}

+ (NSString *)pointsStringForSides:(NSInteger)sides star:(BOOL)star center:(NSPoint)center
        radius:(double)radius innerRadius:(double)innerRadius rotation:(double)rotation;

+ (NSString *)gearPathStringWithTeeth:(NSInteger)teeth center:(NSPoint)center radius:(double)radius
        rootRadius:(double)rootRadius holeRadius:(double)holeRadius rotation:(double)rotation;

+ (NSString *)spiralPathStringWithTurns:(double)turns center:(NSPoint)center radius:(double)radius
        startRadius:(double)startRadius rotation:(double)rotation;

+ (NSArray *)hexagonGridPointsStringsWithColumns:(NSInteger)columns rows:(NSInteger)rows
        center:(NSPoint)center radius:(double)radius gap:(double)gap rotation:(double)rotation;

// Arrows point right when rotation is zero
+ (NSString *)arrowPointsStringWithCenter:(NSPoint)center length:(double)length headLength:(double)headLength
        shaftWidth:(double)shaftWidth headWidth:(double)headWidth doubleHeaded:(BOOL)doubleHeaded
        rotation:(double)rotation;

+ (NSString *)crossPointsStringWithCenter:(NSPoint)center radius:(double)radius armWidth:(double)armWidth
        rotation:(double)rotation;

+ (NSString *)heartPathStringWithCenter:(NSPoint)center width:(double)width height:(double)height
        rotation:(double)rotation;

- (NSPoint)documentCenter;

// The drawing area in user units: the viewBox, else the width and height, else 0 0 200 200
- (NSRect)documentRect;

- (void)createPolygonWithPoints:(NSString *)pointsString fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth;

// A hole needs fill-rule evenodd
- (void)createPathWithPathString:(NSString *)pathString evenOdd:(BOOL)evenOdd fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth;

- (void)createGroupWithPointsStrings:(NSArray *)pointsStrings fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth;

@end
