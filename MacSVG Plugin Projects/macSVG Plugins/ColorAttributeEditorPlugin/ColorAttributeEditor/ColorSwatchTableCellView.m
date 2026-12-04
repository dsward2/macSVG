//
//  ColorSwatchTableCellView.m
//  ColorAttributeEditor
//
//  Created by Douglas Ward on 10/4/19.
//  Copyright © 2019 ArkPhone LLC. All rights reserved.
//

#import "ColorSwatchTableCellView.h"

@implementation ColorSwatchTableCellView


- (instancetype)init {
    if ((self = [super init])) {
        //[self setSelectable:YES];
        self.colorString = @"255,0,0";
    }
    return self;
}

//==================================================================================
//    initWithCoder:
//==================================================================================

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    if (self = [super initWithCoder:aDecoder])
    {
        //[self setSelectable:YES];
        self.colorString = @"255,0,0";
    }
    return self;
}




//==================================================================================
//    setColorString:
//==================================================================================

- (void)setColorString:(NSString *)colorString
{
    _colorString = colorString;
    
    self.needsDisplay = YES;    // cell views are reused as the table scrolls
}

//==================================================================================
//    drawRect:
//==================================================================================

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    
    // leave a margin so the row's selection highlight shows evenly around the swatch
    NSRect swatchRect = NSInsetRect(self.bounds, 4.0f, 2.0f);
    NSBezierPath * rectPath = [NSBezierPath bezierPathWithRoundedRect:swatchRect xRadius:3.0f yRadius:3.0f];
    
    NSString * colorRGB = self.colorString;

    NSArray * channelsArray = [colorRGB componentsSeparatedByString:@","];
    NSString * redString = channelsArray[0];
    NSString * greenString = channelsArray[1];
    NSString * blueString = channelsArray[2];
    
    int redInt = redString.intValue;
    int greenInt = greenString.intValue;
    int blueInt = blueString.intValue;
    
    float redFloat = ((float)redInt / 255.0f);
    float greenFloat = ((float)greenInt / 255.0f);
    float blueFloat = ((float)blueInt / 255.0f);

    NSColor * aColor = [NSColor colorWithCalibratedRed:redFloat green:greenFloat blue:blueFloat alpha:1.0];
    [aColor set];
    [rectPath fill];

    // an outline keeps white and other pale colors visible
    NSBezierPath * outlinePath = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(swatchRect, 0.5f, 0.5f) xRadius:2.5f yRadius:2.5f];
    outlinePath.lineWidth = 1.0f;
    [[NSColor separatorColor] set];
    [outlinePath stroke];
}

@end
