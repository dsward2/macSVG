//
//  MCPDocumentTools.h
//  macSVG
//
//  The tools and resources offered by the MCP server.  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@interface MCPDocumentTools : NSObject

@property (readonly) NSArray * toolDefinitions;

// one entry for each open document, for resources/list
- (NSArray *)resources;

// the contents for resources/read, or nil if there is no such resource
- (NSDictionary *)resourceContentsForURI:(NSString *)uri;

- (BOOL)hasToolNamed:(NSString *)name;

- (void)callToolNamed:(NSString *)name arguments:(NSDictionary *)arguments
        completion:(void (^)(NSArray * content, BOOL isError))completion;

@end
