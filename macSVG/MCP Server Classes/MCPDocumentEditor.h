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

// Inserts the elements of the SVG text at the end of the parent, with new ids and macsvgids. It makes no
// Undo step of its own: call it inside changeDocument:actionName:block: (see the JavaScript utilities).
+ (NSString *)insertSVG:(NSString *)svg intoParent:(NSXMLElement *)parent document:(MacSVGDocument *)document;

// Puts one new element in the place of element, keeping its id. Like insertSVG, it makes no Undo step of its own.
+ (NSString *)swapElement:(NSXMLElement *)element withSVG:(NSString *)svg document:(MacSVGDocument *)document;

+ (NSString *)replaceElement:(NSXMLElement *)element withSVG:(NSString *)svg
        document:(MacSVGDocument *)document added:(NSMutableArray *)added notes:(NSMutableArray *)notes;

// attribute values are strings, or NSNull to remove; text may be nil to leave the content alone
+ (NSString *)setAttributes:(NSDictionary *)attributes text:(NSString *)text onElement:(NSXMLElement *)element
        document:(MacSVGDocument *)document;

// runs a change as one Undo step, then refreshes the window and keeps the selection
+ (void)changeDocument:(MacSVGDocument *)document actionName:(NSString *)actionName block:(void (^)(void))change;

+ (NSString *)deleteElements:(NSArray *)elements document:(MacSVGDocument *)document;

@end
