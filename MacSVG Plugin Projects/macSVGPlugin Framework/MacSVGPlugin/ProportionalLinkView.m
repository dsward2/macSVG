//
//  ProportionalLinkView.m
//  MacSVGPlugin
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "ProportionalLinkView.h"

@implementation ProportionalLinkView

- (instancetype)initBesideUpperControl:(NSView *)upperControl lowerControl:(NSView *)lowerControl
{
    NSRect upperFrame = upperControl.frame;
    NSRect lowerFrame = lowerControl.frame;
    self = [super initWithFrame:NSMakeRect(NSMaxX(upperFrame) + 1, NSMidY(lowerFrame),
            17, NSMidY(upperFrame) - NSMidY(lowerFrame))];
    if (self != nil)
    {
        self.autoresizingMask = upperControl.autoresizingMask & (NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin | NSViewMaxYMargin);

        NSImage * linkImage = [NSImage imageWithSystemSymbolName:@"link" accessibilityDescription:NULL];
        NSImageView * linkImageView = [NSImageView imageViewWithImage:[linkImage imageWithSymbolConfiguration:
                [NSImageSymbolConfiguration configurationWithPointSize:8 weight:NSFontWeightSemibold]]];
        linkImageView.contentTintColor = NSColor.secondaryLabelColor;
        linkImageView.frame = NSMakeRect(6, 0, 11, NSHeight(self.bounds));
        linkImageView.accessibilityElement = NO;
        [self addSubview:linkImageView];

        self.accessibilityElement = YES;
        self.accessibilityRole = NSAccessibilityImageRole;
        [upperControl.superview addSubview:self];
    }
    return self;
}

- (void)setUpperName:(NSString *)upperName lowerName:(NSString *)lowerName
{
    NSString * description = [NSString stringWithFormat:@"%@ and %@ change together", upperName, lowerName];
    self.toolTip = description;
    self.accessibilityLabel = description;
}

- (void)drawRect:(NSRect)dirtyRect
{
    [NSColor.secondaryLabelColor set];
    NSBezierPath * bracket = [NSBezierPath bezierPath];
    [bracket moveToPoint:NSMakePoint(0, 0.5)];
    [bracket lineToPoint:NSMakePoint(4.5, 0.5)];
    [bracket lineToPoint:NSMakePoint(4.5, NSHeight(self.bounds) - 0.5)];
    [bracket lineToPoint:NSMakePoint(0, NSHeight(self.bounds) - 0.5)];
    [bracket stroke];
}

+ (double)valueLinkedToValue:(double)newValue startValue:(double)startValue
        linkedStartValue:(double)linkedStartValue linkedValue:(double)linkedValue
{
    if (startValue == 0)
    {
        return (linkedStartValue == 0) ? newValue : linkedValue;    // no proportion to keep
    }
    return copysign(linkedStartValue * newValue / startValue, (linkedValue != 0) ? linkedValue : linkedStartValue);
}

@end
