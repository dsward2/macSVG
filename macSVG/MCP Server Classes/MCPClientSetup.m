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

// *data is nil if there is no file
+ (BOOL)readConfigurationAtURL:(NSURL *)configURL data:(NSData **)data error:(NSError **)error
{
    *data = nil;
    if (![[NSFileManager defaultManager] fileExistsAtPath:configURL.path])
    {
        return YES;
    }
    *data = [NSData dataWithContentsOfURL:configURL options:0 error:error];
    return (*data != nil);
}

+ (BOOL)writeData:(NSData *)newData toConfigurationAtURL:(NSURL *)configURL oldData:(NSData *)oldData
        backupURL:(NSURL *)backupURL error:(NSError **)error
{
    NSFileManager * fileManager = [NSFileManager defaultManager];
    NSNumber * permissions = @0600;     // the file holds the token

    if (oldData != nil)
    {
        permissions = [fileManager attributesOfItemAtPath:configURL.path error:NULL][NSFilePosixPermissions] ?: permissions;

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

#pragma mark - JSON

+ (BOOL)addServerEntry:(NSDictionary *)entry underKey:(NSString *)serversKey
        toConfigurationAtURL:(NSURL *)configURL backupURL:(NSURL *)backupURL error:(NSError **)error
{
    NSString * name = configURL.lastPathComponent;
    NSMutableDictionary * configuration = [NSMutableDictionary dictionary];
    NSData * oldData = nil;

    if (![self readConfigurationAtURL:configURL data:&oldData error:error])
    {
        return NO;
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
                    @"%@ is not plain JSON (it may have comments or a mistake), so it was left as it is. "
                    @"Use Copy Instead and paste the setup into it yourself.", name]];
            return NO;
        }
        configuration = parsed;
    }

    id servers = configuration[serversKey];
    if (servers == nil)
    {
        servers = [NSMutableDictionary dictionary];
        configuration[serversKey] = servers;
    }
    if (![servers isKindOfClass:[NSMutableDictionary class]])
    {
        if (error) *error = [self errorWithMessage:[NSString stringWithFormat:
                @"The \"%@\" item in %@ is not what was expected, so the file was left as it is.", serversKey, name]];
        return NO;
    }
    servers[@"macsvg"] = entry;

    NSData * newData = [NSJSONSerialization dataWithJSONObject:configuration
            options:NSJSONWritingPrettyPrinted | NSJSONWritingWithoutEscapingSlashes error:error];
    if (newData == nil)
    {
        return NO;
    }

    return [self writeData:newData toConfigurationAtURL:configURL oldData:oldData backupURL:backupURL error:error];
}

#pragma mark - TOML

+ (NSString *)tomlString:(NSString *)string
{
    NSString * escaped = [string stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    escaped = [escaped stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    return [NSString stringWithFormat:@"\"%@\"", escaped];
}

+ (NSString *)codexTableForEntry:(NSDictionary *)entry
{
    NSMutableArray * arguments = [NSMutableArray array];
    for (NSString * argument in entry[@"args"])
    {
        [arguments addObject:[self tomlString:argument]];
    }

    NSDictionary * environment = entry[@"env"];
    NSMutableArray * variables = [NSMutableArray array];
    for (NSString * key in [environment.allKeys sortedArrayUsingSelector:@selector(compare:)])
    {
        [variables addObject:[NSString stringWithFormat:@"%@ = %@", key, [self tomlString:environment[key]]]];
    }

    return [NSString stringWithFormat:@"[mcp_servers.macsvg]\ncommand = %@\nargs = [%@]\nenv = { %@ }\n",
            [self tomlString:entry[@"command"]],
            [arguments componentsJoinedByString:@", "],
            [variables componentsJoinedByString:@", "]];
}

// Splits TOML into statements, so that a line inside a multi-line string or
// array is never taken for a table header.  nil if the text ends inside one.
+ (NSArray *)tomlStatementsInText:(NSString *)text
{
    NSMutableArray * statements = [NSMutableArray array];
    NSUInteger length = text.length;
    NSUInteger start = 0;
    NSUInteger depth = 0;
    unichar quote = 0;          // the open string's quote character
    BOOL multiline = NO;
    BOOL comment = NO;

    for (NSUInteger i = 0; i < length; i++)
    {
        unichar c = [text characterAtIndex:i];
        BOOL triple = (i + 2 < length) && ([text characterAtIndex:i + 1] == c) && ([text characterAtIndex:i + 2] == c);

        if (c == '\n')
        {
            if ((quote != 0) && !multiline)
            {
                return nil;
            }
            comment = NO;
            if ((quote == 0) && (depth == 0))
            {
                [statements addObject:[text substringWithRange:NSMakeRange(start, i + 1 - start)]];
                start = i + 1;
            }
        }
        else if (comment)
        {
        }
        else if (quote != 0)
        {
            if ((c == '\\') && (quote == '"'))
            {
                if ((i + 1 < length) && ([text characterAtIndex:i + 1] != '\n') && ([text characterAtIndex:i + 1] != '\r'))
                {
                    i++;
                }
            }
            else if ((c == quote) && (!multiline || triple))
            {
                if (multiline)
                {
                    i += 2;
                    // up to two more quotes belong to the string
                    while ((i + 1 < length) && ([text characterAtIndex:i + 1] == c))
                    {
                        i++;
                    }
                }
                quote = 0;
            }
        }
        else if ((c == '"') || (c == '\''))
        {
            quote = c;
            multiline = triple;
            if (triple)
            {
                i += 2;
            }
        }
        else if (c == '#')
        {
            comment = YES;
        }
        else if ((c == '[') || (c == '{'))
        {
            depth++;
        }
        else if ((c == ']') || (c == '}'))
        {
            if (depth == 0)
            {
                return nil;
            }
            depth--;
        }
    }

    if ((quote != 0) || (depth != 0))
    {
        return nil;
    }
    if (start < length)
    {
        [statements addObject:[text substringFromIndex:start]];
    }
    return statements;
}

// The parts of a dotted key at the start of string, such as a."b".c
+ (NSArray *)tomlKeyPathInString:(NSString *)string
{
    NSString * pattern = @"\\G[ \\t]*(?:\"((?:[^\"\\\\]|\\\\.)*)\"|'([^']*)'|([A-Za-z0-9_-]+))[ \\t]*(\\.?)";
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSMutableArray * path = [NSMutableArray array];
    NSUInteger location = 0;
    BOOL more = YES;

    while (more)
    {
        NSTextCheckingResult * match = [expression firstMatchInString:string options:0
                range:NSMakeRange(location, string.length - location)];
        if (match == nil)
        {
            break;
        }
        for (NSUInteger group = 1; group <= 3; group++)
        {
            if ([match rangeAtIndex:group].location != NSNotFound)
            {
                [path addObject:[string substringWithRange:[match rangeAtIndex:group]]];
            }
        }
        more = ([match rangeAtIndex:4].length > 0);
        location = NSMaxRange(match.range);
    }
    return path;
}

+ (BOOL)isMacSVGPath:(NSArray *)path
{
    return (path.count >= 2) && [path[0] isEqual:@"mcp_servers"] && [path[1] isEqual:@"macsvg"];
}

// text without its macsvg tables, or nil if it cannot be changed safely
+ (NSString *)textByRemovingMacSVGTablesFromText:(NSString *)text
{
    NSArray * statements = [self tomlStatementsInText:text];
    if (statements == nil)
    {
        return nil;
    }

    NSMutableString * result = [NSMutableString string];
    NSMutableString * held = [NSMutableString string];  // comments that may belong to the next table
    NSArray * table = @[];
    BOOL removing = NO;

    for (NSString * statement in statements)
    {
        NSString * trimmed = [statement stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

        if (trimmed.length == 0 || [trimmed hasPrefix:@"#"])
        {
            [(removing ? held : result) appendString:statement];
        }
        else if ([trimmed hasPrefix:@"["])
        {
            BOOL arrayOfTables = [trimmed hasPrefix:@"[["];
            table = [self tomlKeyPathInString:[trimmed substringFromIndex:arrayOfTables ? 2 : 1]];
            BOOL macsvg = [self isMacSVGPath:table];
            if (arrayOfTables && (macsvg || [table isEqual:@[@"mcp_servers"]]))
            {
                return nil;
            }
            removing = macsvg;
            if (!removing)
            {
                [result appendString:held];
                [result appendString:statement];
            }
            [held setString:@""];
        }
        else if (removing)
        {
            [held setString:@""];
        }
        else
        {
            NSArray * path = [table arrayByAddingObjectsFromArray:[self tomlKeyPathInString:trimmed]];
            // an inline mcp_servers table cannot be added to, and these would define macsvg twice
            if ([path isEqual:@[@"mcp_servers"]] || [self isMacSVGPath:path])
            {
                return nil;
            }
            [result appendString:statement];
        }
    }

    [result appendString:held];
    return result;
}

+ (BOOL)addCodexServerEntry:(NSDictionary *)entry toConfigurationAtURL:(NSURL *)configURL
        backupURL:(NSURL *)backupURL error:(NSError **)error
{
    NSData * oldData = nil;
    if (![self readConfigurationAtURL:configURL data:&oldData error:error])
    {
        return NO;
    }

    NSString * oldText = oldData.length ? [[NSString alloc] initWithData:oldData encoding:NSUTF8StringEncoding] : @"";
    NSString * keptText = oldText ? [self textByRemovingMacSVGTablesFromText:oldText] : nil;
    if (keptText == nil)
    {
        if (error) *error = [self errorWithMessage:[NSString stringWithFormat:
                @"%@ has a mistake, or sets up its servers in a way macSVG does not change, so it was left "
                @"as it is. Use Copy Instead and edit it yourself.", configURL.lastPathComponent]];
        return NO;
    }

    NSMutableString * newText = [NSMutableString stringWithString:keptText];
    if (newText.length > 0)
    {
        while (![newText hasSuffix:@"\n\n"])
        {
            [newText appendString:@"\n"];
        }
    }
    [newText appendString:[self codexTableForEntry:entry]];

    return [self writeData:[newText dataUsingEncoding:NSUTF8StringEncoding] toConfigurationAtURL:configURL
            oldData:oldData backupURL:backupURL error:error];
}

@end
