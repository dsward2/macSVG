//
//  MCPDocumentEditor.h
//  macSVG
//
//  Changes to a document requested by an AI app.  Each successful call is one
//  Undo step.  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocument;

@interface MCPDocumentEditor : NSObject

// All methods return nil on success, otherwise why nothing was changed

// why the document cannot be edited just now
+ (NSString *)busyReasonForDocument:(MacSVGDocument *)document;

+ (NSString *)addSVG:(NSString *)svg toParent:(NSXMLElement *)parent atPosition:(NSNumber *)position
        document:(MacSVGDocument *)document added:(NSMutableArray *)added notes:(NSMutableArray *)notes;

+ (NSString *)replaceElement:(NSXMLElement *)element withSVG:(NSString *)svg
        document:(MacSVGDocument *)document added:(NSMutableArray *)added notes:(NSMutableArray *)notes;

// attribute values are strings, or NSNull to remove; text may be nil to leave the content alone
+ (NSString *)setAttributes:(NSDictionary *)attributes text:(NSString *)text onElement:(NSXMLElement *)element
        document:(MacSVGDocument *)document;

// runs a change as one Undo step, then refreshes the window and keeps the selection
+ (void)changeDocument:(MacSVGDocument *)document actionName:(NSString *)actionName block:(void (^)(void))change;

+ (NSString *)deleteElements:(NSArray *)elements document:(MacSVGDocument *)document;

@end
