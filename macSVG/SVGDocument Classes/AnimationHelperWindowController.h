//
//  AnimationHelperWindowController.h
//  macSVG
//
//  Utilities > SMIL Animation Helper.  Helps a user get started with SMIL animation: pick a preset or build a
//  list of animations (animate an attribute, transform, move along a path, set a value), see them play in a live
//  preview, then add the animation elements to the selected elements in the drawing.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocumentWindowController;

@interface AnimationHelperWindowController : NSWindowController

- (instancetype)initWithDocumentWindowController:(MacSVGDocumentWindowController *)documentWindowController;

// shows the window and refreshes what it knows about the selection
- (void)showAnimationHelper;

- (void)reloadPreviewPage;      // when the document is protected from now on

@end
