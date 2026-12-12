//
//  MCPPrompts.h
//  macSVG
//
//  The canned prompts offered by the MCP server.
//

#import <Foundation/Foundation.h>

@interface MCPPrompts : NSObject

+ (NSArray *)promptDefinitions;

// the prompts/get result for the request's params, or nil for an unknown prompt
+ (NSDictionary *)promptForParams:(NSDictionary *)params;

@end
