//
//  MacSVGIconButton.h
//  macSVG
//
//  Created by Douglas Ward on 7/31/16.
//
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface MacSVGIconButton : NSButton

@property (assign) NSInteger iconIndex;

// Only the icon, without the button
+ (NSImage *)imageOfIcon:(NSInteger)iconIndex size:(NSSize)size NS_SWIFT_NAME(image(ofIcon:size:));

@end

NS_ASSUME_NONNULL_END
