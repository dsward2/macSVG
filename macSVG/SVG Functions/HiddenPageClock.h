//
//  HiddenPageClock.h
//  macSVG
//
//  The time in the hidden web view of an export.  It stands still until the export moves it to
//  the time of the next frame, however long a frame takes to make.  Script timers, dates,
//  requestAnimationFrame, SMIL and CSS animations all follow it.  Downloads take real time.
//

#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

@class ScriptNetworkPolicy;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface HiddenPageClock : NSObject

// Becomes the web view's delegate for frame loads, and the policy that for resources.  The web
// view does not retain them.  Call before the document is loaded.
- (instancetype)initWithWebView:(WebView *)webView networkPolicy:(ScriptNetworkPolicy *)networkPolicy;

// Seconds since the document started.  Never goes back.
- (void)advanceToTime:(double)time;

// For a picture of the start: lets script timers go on to draw something, but no animations
- (void)advanceTimersToTime:(double)time;

@end

#pragma clang diagnostic pop
