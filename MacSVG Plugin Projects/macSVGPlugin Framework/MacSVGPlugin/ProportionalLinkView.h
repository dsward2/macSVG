//
//  ProportionalLinkView.h
//  MacSVGPlugin
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>

// A bracket with a link symbol beside two fields that change together, such as width and height.
@interface ProportionalLinkView : NSView

// Adds itself to the superview of the two controls, at their right, from the middle of one to the middle of the other
- (instancetype)initBesideUpperControl:(NSView *)upperControl lowerControl:(NSView *)lowerControl;

// For the tooltip and VoiceOver
- (void)setUpperName:(NSString *)upperName lowerName:(NSString *)lowerName;

// The new value for the linked field, after a field changed from startValue to newValue. The linked field had
// linkedStartValue at that start, and shows linkedValue now. It keeps its sign, so that a mirror (scale -1 1) is possible.
+ (double)valueLinkedToValue:(double)newValue startValue:(double)startValue
        linkedStartValue:(double)linkedStartValue linkedValue:(double)linkedValue;

@end
