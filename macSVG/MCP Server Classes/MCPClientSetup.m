//
//  MCPClientSetup.m
//  macSVG
//

#import "MCPClientSetup.h"

@implementation MCPClientSetup

+ (NSError *)errorWithMessage:(NSString *)message
{
    return [NSError errorWithDomain:@"MCPClientSetup" code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

+ (BOOL)addServerEntry:(NSDictionary *)entry toConfigurationAtURL:(NSURL *)configURL
        backupURL:(NSURL *)backupURL error:(NSError **)error
{
    NSFileManager * fileManager = [NSFileManager defaultManager];
    NSString * name = configURL.lastPathComponent;
    NSMutableDictionary * configuration = [NSMutableDictionary dictionary];
    NSData * oldData = nil;
    NSNumber * permissions = @0600;     // the file holds the token

    if ([fileManager fileExistsAtPath:configURL.path])
    {
        oldData = [NSData dataWithContentsOfURL:configURL options:0 error:error];
        if (oldData == nil)
        {
            return NO;
        }
        permissions = [fileManager attributesOfItemAtPath:configURL.path error:NULL][NSFilePosixPermissions] ?: permissions;
    }

    NSString * oldText = oldData ? [[NSString alloc] initWithData:oldData encoding:NSUTF8StringEncoding] : @"";
    BOOL blank = (oldData.length == 0) || ((oldText != nil)
            && [oldText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0);

    if (!blank)
    {
        id parsed = [NSJSONSerialization JSONObjectWithData:oldData options:NSJSONReadingMutableContainers error:NULL];
        if (![parsed isKindOfClass:[NSDictionary class]])
        {
            if (error) *error = [self errorWithMessage:[NSString stringWithFormat:
                    @"%@ is not valid JSON, so it was left as it is. Fix or remove it, then try again.", name]];
            return NO;
        }
        configuration = parsed;
    }

    id servers = configuration[@"mcpServers"];
    if (servers == nil)
    {
        servers = [NSMutableDictionary dictionary];
        configuration[@"mcpServers"] = servers;
    }
    if (![servers isKindOfClass:[NSMutableDictionary class]])
    {
        if (error) *error = [self errorWithMessage:[NSString stringWithFormat:
                @"The \"mcpServers\" item in %@ is not what was expected, so the file was left as it is.", name]];
        return NO;
    }
    servers[@"macsvg"] = entry;

    NSData * newData = [NSJSONSerialization dataWithJSONObject:configuration
            options:NSJSONWritingPrettyPrinted | NSJSONWritingWithoutEscapingSlashes error:error];
    if (newData == nil)
    {
        return NO;
    }

    if (oldData != nil)
    {
        if (![oldData writeToURL:backupURL options:NSDataWritingAtomic error:error])
        {
            return NO;
        }
        [fileManager setAttributes:@{NSFilePosixPermissions: @0600} ofItemAtPath:backupURL.path error:NULL];
    }

    if (![newData writeToURL:configURL options:NSDataWritingAtomic error:error])
    {
        return NO;
    }
    [fileManager setAttributes:@{NSFilePosixPermissions: permissions} ofItemAtPath:configURL.path error:NULL];

    return YES;
}

@end
