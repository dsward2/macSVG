//
//  MCPDocumentEditor.h
//  macSVG
//
//  Changes to a document requested by an AI app.  Each successful call is one
//  Undo step.  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocument;
@class MacSVGEditCommandList;

@interface MCPDocumentEditor : NSObject

// All methods return nil on success, otherwise why nothing was changed

// why the document cannot be edited just now
+ (NSString *)busyReasonForDocument:(MacSVGDocument *)document;
// the same, also if the person can only view the document
+ (NSString *)reasonAgainstEditingDocument:(MacSVGDocument *)document;

+ (NSString *)addSVG:(NSString *)svg toParent:(NSXMLElement *)parent atPosition:(NSNumber *)position
        document:(MacSVGDocument *)document added:(NSMutableArray *)added notes:(NSMutableArray *)notes;

// Inserts the elements of the SVG text at the end of the parent, with new ids and macsvgids. It makes no
// Undo step of its own: call it inside changeDocument:actionName:inCopy: (see the JavaScript utilities).
+ (NSString *)insertSVG:(NSString *)svg intoParent:(NSXMLElement *)parent document:(MacSVGDocument *)document;

// Puts one new element in the place of element, keeping its id. Like insertSVG, it makes no Undo step of its own.
+ (NSString *)swapElement:(NSXMLElement *)element withSVG:(NSString *)svg document:(MacSVGDocument *)document;

+ (NSString *)replaceElement:(NSXMLElement *)element withSVG:(NSString *)svg
        document:(MacSVGDocument *)document added:(NSMutableArray *)added notes:(NSMutableArray *)notes;

// attribute values are strings, or NSNull to remove; text may be nil to leave the content alone
+ (NSString *)setAttributes:(NSDictionary *)attributes text:(NSString *)text onElement:(NSXMLElement *)element
        document:(MacSVGDocument *)document;

// Changes the document with edit commands, as one Undo step, or not at all. No Undo step if there are no commands.
+ (NSString *)changeDocument:(MacSVGDocument *)document actionName:(NSString *)actionName
        commands:(MacSVGEditCommandList * (^)(NSError ** error))makeCommands;

// The same, for changes that depend on each other: the block changes a copy, then edit commands make the document
// the same as the copy. Find elements in the copy with xmlElementsWithSameMacsvgids:. If the block returns why it
// cannot make the change, the document stays as it is.
+ (NSString *)changeDocument:(MacSVGDocument *)document actionName:(NSString *)actionName
        inCopy:(NSString * (^)(MacSVGDocument * copy))change;

// 0 removes the export length
+ (NSString *)setExportSeconds:(double)seconds document:(MacSVGDocument *)document;

// Puts code that the user has approved into the script element, or into a new one at the end of the drawing
// if script is nil. A library URL adds a link just before it. Call only with the user's approval.
// Returns the script element in the document, or nil if the change is not possible.
+ (NSXMLElement *)insertApprovedCode:(NSString *)code libraryURL:(NSString *)libraryURL
        script:(NSXMLElement *)script document:(MacSVGDocument *)document;

// Why an AI app, or a utility that it runs, may not give the attribute this value
+ (NSString *)problemWithSettingAttribute:(NSString *)name value:(NSString *)value onElement:(NSXMLElement *)element;

+ (NSString *)deleteElements:(NSArray *)elements document:(MacSVGDocument *)document;

@end
