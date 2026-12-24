//
//  MacSVGCanvas.h
//  macSVG
//
//  The canvas of a document window, for Objective-C and Swift. SVGWebKitController provides it.
//
//  New code reaches the canvas only through this. The legacy WebView and the WebKit DOM classes
//  are named only in Objective-C: in Swift, WebView is also the name of a SwiftUI type. Older
//  Objective-C code, such as the selection handles and the drawing tools, still uses them directly.
//
//  To add something, do the work in SVGWebKitController and use plain values here: numbers,
//  rectangles, strings, or the macsvgid of an element. Add a method only when a panel needs it.
//
//  To reload the canvas, use MacSVGViewReloading. To read the zoom, or whether the animation is
//  shown or paused, use MacSVGEditorState.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UI_ACTOR
@protocol MacSVGCanvas <NSObject>

// The box around all selected elements, each in its own coordinates, so without its transforms.
// CGRectNull if nothing is selected.
- (CGRect)boundsOfSelectedElements;

// Shows the drawing at a time, without pausing or resuming. Also moves the play head and the time display.
- (void)showAnimationTime:(float)seconds;

- (void)seekAnimationToTime:(double)seconds;   // pauses, and shows the drawing at that time

// Pauses the animation, if it is playing, and moves it to the next or previous frame (frames = 1 or -1), or
// to the start (frames = 0 with toStart YES). A frame is 1/framesPerSecond seconds, counted from time zero.
- (void)stepAnimationByFrames:(NSInteger)frames framesPerSecond:(NSInteger)framesPerSecond toStart:(BOOL)toStart;

- (IBAction)pausePlayAnimationButtonClicked:(nullable id)sender NS_SWIFT_NAME(pauseOrPlayAnimation(_:));
- (IBAction)restartAnimationButtonClicked:(nullable id)sender NS_SWIFT_NAME(restartAnimation(_:));

@end

NS_ASSUME_NONNULL_END
