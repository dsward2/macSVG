//
//  ElementIDController.h
//  macSVG
//
//  The "Element ID Tools" sheet in the SVG menu, and the id functions it uses.
//  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocumentWindowController;
@class MacSVGDocument;

@interface ElementIDController : NSObject

// shows the Element ID Tools sheet on the document window
+ (void)showSheetForWindowController:(MacSVGDocumentWindowController *)windowController;

// gives each element that has no id a unique one, as one Undo step; returns how many were assigned
+ (NSUInteger)assignMissingIDsToElements:(NSArray<NSXMLElement *> *)elements
        windowController:(MacSVGDocumentWindowController *)windowController;

@end
