//
//  JSUtilityExamplesView.h
//  macSVG
//
//  Shows what a JavaScript utility makes, with the examples in its file, or with its default settings if it has
//  none. The pictures come from running the utility on small drawings; no document is touched.
//

#import <Cocoa/Cocoa.h>

@interface JSUtilityExamplesView : NSView

// Runs the examples and shows them. Does nothing if they are shown already, so that the page stays where it is.
- (void)showExamplesOfUtility:(NSDictionary *)utility;

// shows a line of text instead
- (void)showText:(NSString *)text;

// stops everything that runs or plays
- (void)clear;

@end
