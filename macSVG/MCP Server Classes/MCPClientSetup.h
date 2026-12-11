//
//  MCPClientSetup.h
//  macSVG
//
//  Adds macSVG to an AI app's configuration file, keeping everything else
//  in the file.  The caller must already have permission to read and write it.
//

#import <Foundation/Foundation.h>

@interface MCPClientSetup : NSObject

// Sets <serversKey>.macsvg in the file at configURL, creating the file if there
// is none.  The Claude apps use "mcpServers", VS Code uses "servers".  The old
// contents are first saved to backupURL.  A file that is not a plain JSON object
// is left untouched.
+ (BOOL)addServerEntry:(NSDictionary *)entry underKey:(NSString *)serversKey
        toConfigurationAtURL:(NSURL *)configURL backupURL:(NSURL *)backupURL error:(NSError **)error;

// The same for the TOML file of Codex and of Grok Build: replaces any [mcp_servers.macsvg] tables
// with one made from entry (command, args, env).  A file that defines macsvg
// some other way, or that ends inside a string or bracket, is left untouched.
+ (BOOL)addTOMLServerEntry:(NSDictionary *)entry toConfigurationAtURL:(NSURL *)configURL
        backupURL:(NSURL *)backupURL error:(NSError **)error;

// the [mcp_servers.macsvg] table for entry
+ (NSString *)tomlTableForEntry:(NSDictionary *)entry;

@end
