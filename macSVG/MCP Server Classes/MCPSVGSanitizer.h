//
//  MCPSVGSanitizer.h
//  macSVG
//
//  Checks SVG supplied by an AI app before it goes into a document.  The editing
//  canvas is a web view that runs scripts and loads links, so only elements and
//  values on an allow list get through.
//

#import <Cocoa/Cocoa.h>

@interface MCPSVGSanitizer : NSObject

+ (BOOL)isAllowedElementName:(NSString *)name;

// Each method returns nil if acceptable, otherwise a message saying why not

+ (NSString *)problemWithElement:(NSXMLElement *)element;     // and everything inside it

+ (NSString *)problemWithAttributeName:(NSString *)name value:(NSString *)value elementName:(NSString *)elementName;

+ (NSString *)problemWithStyleText:(NSString *)css;

@end
