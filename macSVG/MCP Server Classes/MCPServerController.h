//
//  MCPServerController.h
//  macSVG
//
//  A Model Context Protocol server (Streamable HTTP, tools only) that listens
//  on this Mac only.  See MCP-DESIGN.md.
//

#import <Cocoa/Cocoa.h>

@interface MCPServerController : NSObject

// Starts the server if the MCPServerEnabled default is set, otherwise returns nil.
+ (instancetype)serverIfEnabled;

- (void)stop;

// the configured port, or the default
+ (NSUInteger)port;

// the secret clients must send; made and saved on first use
+ (NSString *)token;

// Makes a new token. A running server keeps the old one until it is restarted
+ (void)resetToken;

// the command that registers this server with Claude Code
+ (NSString *)claudeCodeSetupCommandForPort:(NSUInteger)port;

@end
