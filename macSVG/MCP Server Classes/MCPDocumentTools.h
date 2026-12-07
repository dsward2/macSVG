//
//  MCPDocumentTools.h
//  macSVG
//
//  The tools offered by the MCP server.  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@interface MCPDocumentTools : NSObject

@property (readonly) NSArray * toolDefinitions;

- (BOOL)hasToolNamed:(NSString *)name;

- (void)callToolNamed:(NSString *)name arguments:(NSDictionary *)arguments
        completion:(void (^)(NSArray * content, BOOL isError))completion;

@end
