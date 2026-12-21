//
//  JSUtilityRunner.h
//  macSVG
//
//  Runs a JavaScript utility on a document. The utility runs in a hidden web view that holds a copy of the
//  document without its scripts, and returns a list of changes that is applied to the document as one
//  Undo step. Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocumentWindowController;

@interface JSUtilityRunner : NSObject

// asks for the utility's parameters in a sheet, then runs it
+ (void)runUtility:(NSDictionary *)utility forWindowController:(MacSVGDocumentWindowController *)windowController;

@end
