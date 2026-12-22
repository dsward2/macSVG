//
//  MCPServerController.m
//  macSVG
//

#import "MCPServerController.h"
#import "MCPDocumentTools.h"
#import "MCPPrompts.h"
#import "MCPClientSetup.h"

#import "GCDWebServer.h"
#import "GCDWebServerDataRequest.h"
#import "GCDWebServerDataResponse.h"

static NSString * const kModernVersion = @"2026-07-28";
static NSString * const kInstructionsKey = @"MCPServerInstructions";
static const NSUInteger kDefaultPort = 8765;
static const NSUInteger kMaxRequestBytes = 2 * 1024 * 1024;

@interface MCPServerController ()
@property (strong) GCDWebServer * httpServer;
@property (strong) MCPDocumentTools * documentTools;
@property (copy) NSString * token;
@property (assign) NSUInteger port;
@end

@implementation MCPServerController

+ (instancetype)serverIfEnabled
{
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"MCPServerEnabled"] == NO)
    {
        return nil;
    }

    MCPServerController * controller = [[MCPServerController alloc] init];

    return [controller start] ? controller : nil;
}

+ (NSUInteger)port
{
    NSInteger port = [[NSUserDefaults standardUserDefaults] integerForKey:@"MCPServerPort"];
    return ((port > 0) && (port <= 65535)) ? (NSUInteger)port : kDefaultPort;
}

+ (NSString *)token
{
    NSUserDefaults * defaults = [NSUserDefaults standardUserDefaults];

    NSString * token = [defaults stringForKey:@"MCPServerToken"];
    if (token.length < 16)
    {
        uint8_t bytes[24];
        arc4random_buf(bytes, sizeof(bytes));
        NSMutableString * newToken = [NSMutableString string];
        for (NSUInteger i = 0; i < sizeof(bytes); i++)
        {
            [newToken appendFormat:@"%02x", bytes[i]];
        }
        token = newToken;
        [defaults setObject:newToken forKey:@"MCPServerToken"];
    }
    return token;
}

// the next call to +token makes a new one
+ (void)resetToken
{
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"MCPServerToken"];
    [self token];
}

+ (NSString *)claudeCodeSetupCommandForPort:(NSUInteger)port
{
    return [NSString stringWithFormat:@"claude mcp add --scope user --transport http macsvg "
            @"http://127.0.0.1:%lu/mcp --header \"Authorization: Bearer %@\"", (unsigned long)port, [self token]];
}

+ (NSDictionary *)claudeCodeServerEntryForPort:(NSUInteger)port
{
    return @{@"type": @"http",
            @"url": [NSString stringWithFormat:@"http://127.0.0.1:%lu/mcp", (unsigned long)port],
            @"headers": @{@"Authorization": [@"Bearer " stringByAppendingString:[self token]]}};
}

+ (NSDictionary *)desktopServerEntryForPort:(NSUInteger)port
{
    return @{@"command": [NSBundle mainBundle].executablePath,
            @"args": @[@"--mcp-stdio"],
            @"env": @{@"MACSVG_MCP_TOKEN": [self token],
                    @"MACSVG_MCP_PORT": [NSString stringWithFormat:@"%lu", (unsigned long)port]}};
}

// VS Code starts the same helper, but wants the transport named
+ (NSDictionary *)vsCodeServerEntryForPort:(NSUInteger)port
{
    NSMutableDictionary * entry = [[self desktopServerEntryForPort:port] mutableCopy];
    entry[@"type"] = @"stdio";
    return entry;
}

+ (NSString *)vsCodeSetupConfigurationForPort:(NSUInteger)port
{
    NSDictionary * configuration = @{@"servers": @{@"macsvg": [self vsCodeServerEntryForPort:port]}};

    NSData * data = [NSJSONSerialization dataWithJSONObject:configuration
            options:NSJSONWritingPrettyPrinted | NSJSONWritingWithoutEscapingSlashes error:NULL];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

+ (NSString *)tomlSetupConfigurationForPort:(NSUInteger)port
{
    return [MCPClientSetup tomlTableForEntry:[self desktopServerEntryForPort:port]];
}

+ (NSString *)desktopSetupConfigurationForPort:(NSUInteger)port
{
    NSDictionary * configuration = @{@"mcpServers": @{@"macsvg": [self desktopServerEntryForPort:port]}};

    NSData * data = [NSJSONSerialization dataWithJSONObject:configuration
            options:NSJSONWritingPrettyPrinted | NSJSONWritingWithoutEscapingSlashes error:NULL];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

+ (NSDictionary *)serverInfo
{
    return @{@"name": @"macSVG",
            @"version": [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"] ?: @"0"};
}

// Keep it under 2,000 characters: some clients cut off longer instructions
+ (NSString *)defaultInstructions
{
    return @"Works with the SVG documents open in macSVG.\n"
            @"- Call list_documents first, then get_outline or get_selection to find elements.\n"
            @"- For visual tasks in an open canvas, add content in small, meaningful stages so the user can "
            @"watch the scene develop.\n"
            @"- Build a drawing in small steps, one part in each add_elements call, so that the user can "
            @"watch it take shape and can undo one step.\n"
            @"- Start a drawing with a simple background, before working out the details.\n"
            @"- Make one add_elements call per reply and wait for its result before writing the next. Calls "
            @"sent together all appear at once.\n"
            @"- After changing something, call render_preview, look at it and correct what is wrong.\n"
            @"- render_preview shows time zero unless you give a time, so check animations at a few times.\n"
            @"- After a proposed script is approved, check its motion with render_preview, run_scripts and a few times.\n"
            @"- After adding animation elements and checking them, start them at once with "
            @"set_animation_state playing, without asking first. Set it to off again before more editing.\n"
            @"- Use new_document for a new drawing. First read the width and height of the svg element of "
            @"the document that is already open (list_documents, or get_outline) and pass them to new_document, "
            @"so the new drawing has the same size. With no document open, or if the user asks for a size, "
            @"use that size or the default.\n"
            @"- For an animation that repeats, give every repeating cycle a length that divides evenly into one "
            @"loop (for example 4, 8 and 16 seconds in a 16 second loop), then call set_export_duration with "
            @"the loop length, so video and GIF exports loop seamlessly.\n"
            @"- save_document asks the user; do not say a file is saved until list_documents shows it.\n"
            @"- Scripts go in only through propose_script, which shows the user the code to approve.\n"
            @"- Changes work only if the user has allowed them.";
}

+ (NSString *)instructions
{
    NSString * custom = [[NSUserDefaults standardUserDefaults] stringForKey:kInstructionsKey];
    return custom.length ? custom : [self defaultInstructions];
}

// The instructions plus what follows from the New image elements setting.  These
// lines are not part of the editable text, so custom instructions get them too.
+ (NSString *)instructionsForClients
{
    NSString * source = [[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageSource"];
    NSString * text = [[self instructions] stringByAppendingString:
            @"\n- For a sample picture, set xlink:href=\"macsvg:sample-image\" on <image> or <feImage>; "
            @"macSVG replaces it with embedded Mona Lisa data."];

    if ([source isEqualToString:@"jpeg"] || [source isEqualToString:@"png"])
    {
        text = [text stringByAppendingFormat:@"\n- The user wants new images embedded in the document, as %@.",
                source.uppercaseString];
    }
    if ([[[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageStructure"] isEqualToString:@"defs"])
    {
        text = [text stringByAppendingString:
                @"\n- The user wants new images kept in <defs> as <image id> without x or y, and shown with "
                @"<use xlink:href=\"#id\" x y>. Reuse the same <image> for the same picture."];
    }
    return text;
}

// blank or unchanged text is not saved, so that a later default is picked up
+ (void)setInstructions:(NSString *)instructions
{
    NSString * trimmed = [instructions stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ((trimmed.length == 0) || [trimmed isEqualToString:[self defaultInstructions]])
    {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kInstructionsKey];
    }
    else
    {
        [[NSUserDefaults standardUserDefaults] setObject:trimmed forKey:kInstructionsKey];
    }
}

+ (NSDictionary *)capabilities
{
    return @{@"tools": @{}, @"prompts": @{}, @"resources": @{}};
}

+ (NSDictionary *)initializeResultForVersion:(NSString *)requestedVersion
{
    NSArray * legacyVersions = @[@"2025-11-25", @"2025-06-18", @"2025-03-26"];
    NSString * version = [legacyVersions containsObject:requestedVersion] ? requestedVersion : legacyVersions.firstObject;
    return @{@"protocolVersion": version, @"capabilities": [self capabilities],
            @"serverInfo": [self serverInfo], @"instructions": [self instructionsForClients]};
}

+ (NSDictionary *)discoverResult
{
    return @{@"supportedVersions": @[kModernVersion], @"capabilities": [self capabilities],
            @"instructions": [self instructionsForClients], @"ttlMs": @0, @"cacheScope": @"private"};
}

- (BOOL)start
{
    self.port = [MCPServerController port];
    self.token = [MCPServerController token];

    self.documentTools = [[MCPDocumentTools alloc] init];
    self.httpServer = [[GCDWebServer alloc] init];

    __weak MCPServerController * weakSelf = self;

    [self.httpServer addDefaultHandlerForMethod:@"POST"
            requestClass:[GCDWebServerDataRequest class]
            asyncProcessBlock:^(GCDWebServerRequest * request, GCDWebServerCompletionBlock completionBlock) {
        [weakSelf handlePost:(GCDWebServerDataRequest *)request completion:completionBlock];
    }];

    // no server-to-client streams or sessions
    for (NSString * method in @[@"GET", @"DELETE"])
    {
        [self.httpServer addDefaultHandlerForMethod:method
                requestClass:[GCDWebServerRequest class]
                processBlock:^GCDWebServerResponse *(GCDWebServerRequest * request) {
            return [GCDWebServerResponse responseWithStatusCode:405];
        }];
    }

    NSDictionary * options = @{
            GCDWebServerOption_Port: @(self.port),
            GCDWebServerOption_BindToLocalhost: @YES};      // never reachable from the network

    NSError * error = nil;
    if ([self.httpServer startWithOptions:options error:&error] == NO)
    {
        NSLog(@"Error starting MCP server on port %lu: %@", (unsigned long)self.port, error);
        return NO;
    }

    NSLog(@"MCP server listening on 127.0.0.1:%lu", (unsigned long)self.port);
    return YES;
}

- (void)stop
{
    [self.httpServer stop];
    self.httpServer = nil;
}

#pragma mark - HTTP

- (NSString *)header:(NSString *)name inRequest:(GCDWebServerRequest *)request
{
    for (NSString * key in request.headers)
    {
        if ([key caseInsensitiveCompare:name] == NSOrderedSame)
        {
            return request.headers[key];
        }
    }
    return nil;
}

// Returns an HTTP status for a request that must be refused, or 0 to accept it
- (NSInteger)refusalStatusForRequest:(GCDWebServerRequest *)request
{
    // The intended clients are not web browsers, so any Origin is refused
    if ([self header:@"Origin" inRequest:request] != nil)
    {
        return 403;
    }

    // Guard against DNS rebinding
    NSString * host = [self header:@"Host" inRequest:request].lowercaseString;
    NSArray * allowedHosts = @[
            [NSString stringWithFormat:@"127.0.0.1:%lu", (unsigned long)self.port],
            [NSString stringWithFormat:@"localhost:%lu", (unsigned long)self.port],
            [NSString stringWithFormat:@"[::1]:%lu", (unsigned long)self.port]];
    if ((host == nil) || ([allowedHosts containsObject:host] == NO))
    {
        return 403;
    }

    NSData * given = [[self header:@"Authorization" inRequest:request] dataUsingEncoding:NSUTF8StringEncoding];
    NSData * expected = [[@"Bearer " stringByAppendingString:self.token] dataUsingEncoding:NSUTF8StringEncoding];
    if (given.length != expected.length)
    {
        return 401;
    }
    const uint8_t * a = given.bytes;
    const uint8_t * b = expected.bytes;
    uint8_t difference = 0;
    for (NSUInteger i = 0; i < expected.length; i++)
    {
        difference |= a[i] ^ b[i];      // constant time comparison
    }
    if (difference != 0)
    {
        return 401;
    }

    if (![request.path isEqualToString:@"/mcp"])
    {
        return 404;
    }

    return 0;
}

- (GCDWebServerResponse *)responseWithObject:(NSDictionary *)object status:(NSInteger)status
{
    NSData * data = [NSJSONSerialization dataWithJSONObject:object options:0 error:NULL];
    GCDWebServerDataResponse * response = [GCDWebServerDataResponse responseWithData:data contentType:@"application/json"];
    response.statusCode = status;
    return response;
}

- (GCDWebServerResponse *)errorWithCode:(NSInteger)code message:(NSString *)message
        identifier:(id)identifier data:(NSDictionary *)data status:(NSInteger)status
{
    NSMutableDictionary * error = [@{@"code": @(code), @"message": message} mutableCopy];
    error[@"data"] = data;
    return [self responseWithObject:@{@"jsonrpc": @"2.0", @"id": identifier ?: [NSNull null], @"error": error}
            status:status];
}

#pragma mark - JSON-RPC

- (void)handlePost:(GCDWebServerDataRequest *)request completion:(GCDWebServerCompletionBlock)completion
{
    NSInteger refusal = [self refusalStatusForRequest:request];
    if (refusal != 0)
    {
        completion([GCDWebServerResponse responseWithStatusCode:refusal]);
        return;
    }

    if (request.data.length > kMaxRequestBytes)
    {
        completion([GCDWebServerResponse responseWithStatusCode:413]);
        return;
    }

    id message = [NSJSONSerialization JSONObjectWithData:request.data options:0 error:NULL];
    if (![message isKindOfClass:[NSDictionary class]])
    {
        completion([self errorWithCode:-32700 message:@"Expected one JSON-RPC object"
                identifier:nil data:nil status:400]);
        return;
    }

    NSString * method = message[@"method"];
    id identifier = message[@"id"];
    NSDictionary * params = [message[@"params"] isKindOfClass:[NSDictionary class]] ? message[@"params"] : @{};

    if (![method isKindOfClass:[NSString class]])
    {
        completion([self errorWithCode:-32600 message:@"Invalid request" identifier:identifier data:nil status:400]);
        return;
    }

    if (identifier == nil)
    {
        completion([GCDWebServerResponse responseWithStatusCode:202]);     // notification
        return;
    }

    NSDictionary * meta = [params[@"_meta"] isKindOfClass:[NSDictionary class]] ? params[@"_meta"] : nil;
    NSString * metaVersion = meta[@"io.modelcontextprotocol/protocolVersion"];
    BOOL modern = (metaVersion != nil);
    if (modern)
    {
        if (![metaVersion isEqual:kModernVersion])
        {
            completion([self errorWithCode:-32022 message:@"Unsupported protocol version" identifier:identifier
                    data:@{@"supported": @[kModernVersion], @"requested": [metaVersion description]} status:400]);
            return;
        }

        NSString * nameHeader = [self header:@"Mcp-Name" inRequest:request];
        if ([nameHeader hasPrefix:@"=?base64?"] && [nameHeader hasSuffix:@"?="] && (nameHeader.length >= 11))
        {
            NSString * encoded = [nameHeader substringWithRange:NSMakeRange(9, nameHeader.length - 11)];
            NSData * decoded = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
            nameHeader = decoded ? [[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding] : nil;
        }

        // the header that repeats what the request is about
        id named = [method isEqualToString:@"resources/read"] ? params[@"uri"] : params[@"name"];

        BOOL headersMatch = [[self header:@"MCP-Protocol-Version" inRequest:request] isEqual:metaVersion]
                && [[self header:@"Mcp-Method" inRequest:request] isEqual:method]
                && (![@[@"tools/call", @"prompts/get", @"resources/read"] containsObject:method] || [nameHeader isEqual:named]);
        if (!headersMatch)
        {
            completion([self errorWithCode:-32020 message:@"Headers do not match the request body"
                    identifier:identifier data:nil status:400]);
            return;
        }
    }

    NSDictionary * serverInfo = [MCPServerController serverInfo];

    void (^reply)(NSDictionary *) = ^(NSDictionary * result) {
        NSMutableDictionary * fullResult = [result mutableCopy];
        if (modern)
        {
            fullResult[@"resultType"] = @"complete";
            fullResult[@"_meta"] = @{@"io.modelcontextprotocol/serverInfo": serverInfo};
        }
        completion([self responseWithObject:@{@"jsonrpc": @"2.0", @"id": identifier, @"result": fullResult} status:200]);
    };

    if (modern && [method isEqualToString:@"server/discover"])
    {
        reply([MCPServerController discoverResult]);
    }
    else if (!modern && [method isEqualToString:@"initialize"])
    {
        reply([MCPServerController initializeResultForVersion:params[@"protocolVersion"]]);
    }
    else if (!modern && [method isEqualToString:@"ping"])
    {
        reply(@{});
    }
    else if ([method isEqualToString:@"tools/list"])
    {
        NSMutableDictionary * result = [@{@"tools": self.documentTools.toolDefinitions} mutableCopy];
        if (modern)
        {
            result[@"ttlMs"] = @0;
            result[@"cacheScope"] = @"private";
        }
        reply(result);
    }
    else if ([@[@"resources/list", @"resources/templates/list", @"resources/read"] containsObject:method])
    {
        // documents may only be read on the main thread
        dispatch_async(dispatch_get_main_queue(), ^{
            NSMutableDictionary * result = nil;
            if ([method isEqualToString:@"resources/list"])
            {
                result = [@{@"resources": [self.documentTools resources]} mutableCopy];
            }
            else if ([method isEqualToString:@"resources/templates/list"])
            {
                result = [@{@"resourceTemplates": @[]} mutableCopy];
            }
            else
            {
                NSString * uri = [params[@"uri"] isKindOfClass:[NSString class]] ? params[@"uri"] : nil;
                NSDictionary * contents = uri ? [self.documentTools resourceContentsForURI:uri] : nil;
                if (contents == nil)
                {
                    // the two protocol generations use different codes for this
                    completion([self errorWithCode:modern ? -32602 : -32002 message:@"Resource not found"
                            identifier:identifier data:uri ? @{@"uri": uri} : nil status:200]);
                    return;
                }
                result = [@{@"contents": @[contents]} mutableCopy];
            }
            if (modern)
            {
                result[@"ttlMs"] = @0;
                result[@"cacheScope"] = @"private";
            }
            reply(result);
        });
    }
    else if ([method isEqualToString:@"prompts/list"])
    {
        NSMutableDictionary * result = [@{@"prompts": [MCPPrompts promptDefinitions]} mutableCopy];
        if (modern)
        {
            result[@"ttlMs"] = @0;
            result[@"cacheScope"] = @"private";
        }
        reply(result);
    }
    else if ([method isEqualToString:@"prompts/get"])
    {
        NSDictionary * prompt = [MCPPrompts promptForParams:params];
        if (prompt == nil)
        {
            completion([self errorWithCode:-32602 message:@"Unknown prompt" identifier:identifier data:nil status:200]);
            return;
        }
        reply(prompt);
    }
    else if ([method isEqualToString:@"tools/call"])
    {
        NSString * name = params[@"name"];
        NSDictionary * arguments = [params[@"arguments"] isKindOfClass:[NSDictionary class]] ? params[@"arguments"] : @{};

        if (![name isKindOfClass:[NSString class]] || ![self.documentTools hasToolNamed:name])
        {
            completion([self errorWithCode:-32602 message:@"Unknown tool" identifier:identifier data:nil status:200]);
            return;
        }

        // documents may only be touched on the main thread
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.documentTools callToolNamed:name arguments:arguments completion:^(NSArray * content, BOOL isError) {
                reply(@{@"content": content, @"isError": @(isError)});
            }];
        });
    }
    else
    {
        completion([self errorWithCode:-32601 message:@"Method not found" identifier:identifier
                data:nil status:modern ? 404 : 200]);
    }
}

@end
