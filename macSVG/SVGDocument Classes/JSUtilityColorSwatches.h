//
//  JSUtilityColorSwatches.h
//  macSVG
//
//  Shows the colors in a text field of a JavaScript utility's sheet, and opens the color panel for the one that is
//  clicked. The field can hold one color, or a text with several, such as "#4e79a7, orange" or "60: green, 80: red".
//

#import <Cocoa/Cocoa.h>

@interface JSUtilityColorSwatches : NSView

- (instancetype)initWithFrame:(NSRect)frame field:(NSTextField *)field isList:(BOOL)isList;

@property (copy) NSString * label;                  // the name of the setting, for VoiceOver
@property (assign) BOOL allowsAlpha;                // the color panel has an opacity slider
@property (copy) void (^changeHandler)(void);       // after a color was picked and put into the field

// after the text in the field changed
- (void)readField;

// lets go of the color panel, and closes it if it was open for these swatches
- (void)stop;

@end
