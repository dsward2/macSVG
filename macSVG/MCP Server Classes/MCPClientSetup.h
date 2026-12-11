//
//  MCPClientSetup.h
//  macSVG
//
//  Adds macSVG to an AI app's JSON configuration file, keeping everything else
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

@end
