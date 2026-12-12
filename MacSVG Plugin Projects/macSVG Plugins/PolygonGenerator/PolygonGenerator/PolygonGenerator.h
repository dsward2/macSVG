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

- (NSPoint)documentCenter;

- (void)createPolygonWithPoints:(NSString *)pointsString fill:(NSString *)fill
        stroke:(NSString *)stroke strokeWidth:(NSString *)strokeWidth;

@end
