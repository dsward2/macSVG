//
//  CropToContentsController.h
//  macSVG
//
//  The "Crop to Contents" command in the SVG menu: sets the viewBox, width and height of the root
//  svg element to the bounds of the drawing. Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocumentWindowController;

@interface CropToContentsController : NSObject

// asks for a margin and applies the crop to the document of the window controller as one Undo step
+ (void)showSheetForWindowController:(MacSVGDocumentWindowController *)windowController;

@end
