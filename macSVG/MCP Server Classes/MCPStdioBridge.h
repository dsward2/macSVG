//
//  MCPStdioBridge.h
//  macSVG
//
//  Lets AI apps that only launch local programs, such as the Claude desktop
//  chat, use the MCP server: "macSVG --mcp-stdio" forwards each line of standard
//  input to the server in the running macSVG.  No window or Dock icon.
//

#import <Foundation/Foundation.h>

@interface MCPStdioBridge : NSObject

// Reads until standard input closes.  Returns the process exit status.
// The token and port come from MACSVG_MCP_TOKEN and MACSVG_MCP_PORT.
+ (int)run;

@end
