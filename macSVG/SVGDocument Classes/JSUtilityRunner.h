//
//  JSUtilityRunner.h
//  macSVG
//
//  Runs a JavaScript utility on a document. The utility runs in a hidden web view that holds a copy of the
//  document without its scripts, and returns a list of changes that is applied to the document as one
//  Undo step. Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocument;
@class MacSVGDocumentWindowController;

@interface JSUtilityRunner : NSObject

// asks for the utility's parameters in a sheet, then runs it
+ (void)runUtility:(NSDictionary *)utility forWindowController:(MacSVGDocumentWindowController *)windowController;

// Runs a utility for an AI app, without any sheets. The caller checks that the document may be edited, and that
// the parameters fit the utility. The utility cannot load anything that the document does not link to, and its
// changes must pass the same checks as other changes by AI apps. The completion gets either error, or result with
// the keys message (NSString), changed and added (arrays of NSXMLElement), and removed (NSNumber, a count).
+ (void)runUtility:(NSDictionary *)utility forAIOnDocument:(MacSVGDocument *)document
        parameters:(NSDictionary *)parameters macsvgids:(NSArray<NSString *> *)macsvgids
        completion:(void (^)(NSDictionary * result, NSString * error))completion;

// Runs the examples in the file of a utility, each on its own small drawing, in a hidden web view that cannot load
// anything. No document is touched. A utility without examples is run once, with its default settings. The completion
// gets for each example: title, settings, message and problem (NSString), showsCode (NSNumber), and after, and before
// if there is something to compare with, both with svg and code (NSString), width and height (NSNumber).
// Returns what stopExamples needs; after that the completion is not called.
+ (id)makeExamplesOfUtility:(NSDictionary *)utility completion:(void (^)(NSArray<NSDictionary *> * examples))completion;
+ (void)stopExamples:(id)running;

@end
