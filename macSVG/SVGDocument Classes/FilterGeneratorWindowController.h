//
//  FilterGeneratorWindowController.h
//  macSVG
//
//  Utilities > Filter Generator.  Builds an SVG <filter> from a pipeline of filter primitives, with sliders for
//  their settings and a live preview, then adds it to the document's <defs> and applies it to the selection.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocumentWindowController;

@interface FilterGeneratorWindowController : NSWindowController

- (instancetype)initWithDocumentWindowController:(MacSVGDocumentWindowController *)documentWindowController;

// shows the window and refreshes what it knows about the selection
- (void)showFilterGenerator;

- (void)reloadPreviewPage;      // when the document is protected from now on

@end
