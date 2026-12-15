//
//  MCPPreviewPanel.h
//  macSVG
//
//  A small floating panel, "Claude's view", that shows the pictures render_preview makes
//  for an AI app, with a strip of the recent ones.  The pictures come from the offscreen
//  renderer; this panel only displays copies of them.  It is shown only when the
//  "Show what AI apps preview" setting is on.  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

extern NSString * const MCPShowPreviewPanelKey;

@interface MCPPreviewPanel : NSObject

+ (instancetype)sharedPanel;

// pngImages are the pictures just made.  times holds the seconds into the animation for
// each one, or is nil for a single picture at time zero.  Does nothing if the setting is off.
- (void)showPNGImages:(NSArray *)pngImages times:(NSArray *)times documentName:(NSString *)documentName
        pixelSize:(NSSize)pixelSize;

// Hides the panel and forgets the pictures, for when the setting is turned off
- (void)closeAndForget;

@end
