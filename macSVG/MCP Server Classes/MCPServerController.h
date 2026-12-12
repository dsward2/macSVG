//
//  MCPServerController.h
//  macSVG
//
//  A Model Context Protocol server (Streamable HTTP; tools, prompts and resources) that listens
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


// the "macsvg" items for each AI app's "mcpServers"
+ (NSDictionary *)claudeCodeServerEntryForPort:(NSUInteger)port;
+ (NSDictionary *)desktopServerEntryForPort:(NSUInteger)port;
+ (NSDictionary *)vsCodeServerEntryForPort:(NSUInteger)port;
+ (NSString *)vsCodeSetupConfigurationForPort:(NSUInteger)port;
// Codex and Grok Build take the desktop entry, written as TOML
+ (NSString *)tomlSetupConfigurationForPort:(NSUInteger)port;

// the JSON for the Claude desktop app's claude_desktop_config.json
+ (NSString *)desktopSetupConfigurationForPort:(NSUInteger)port;

// what clients are told about using the server; the user can change it in Settings
+ (NSString *)defaultInstructions;
+ (NSString *)instructions;
+ (void)setInstructions:(NSString *)instructions;

// shared with the stdio bridge, which answers these when macSVG is not running
+ (NSDictionary *)initializeResultForVersion:(NSString *)requestedVersion;
+ (NSDictionary *)discoverResult;

@end
