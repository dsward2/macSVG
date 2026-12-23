//
//  MCPStdioBridge.m
//  macSVG
//

#import "MCPStdioBridge.h"
#import "MCPServerController.h"
#import "MCPDocumentTools.h"
#import "MCPPrompts.h"

@interface MCPStdioBridge () <NSURLSessionTaskDelegate>
@property (strong) NSURLSession * session;
@property (strong) NSURL * url;
@property (copy) NSString * token;
@property (strong) MCPDocumentTools * documentTools;
@end

@implementation MCPStdioBridge

+ (int)run
{
    signal(SIGPIPE, SIG_IGN);       // the AI app may close first; the write then fails

    MCPStdioBridge * bridge = [[MCPStdioBridge alloc] init];

    char * line = NULL;
    size_t capacity = 0;
    ssize_t length;
    BOOL writable = YES;

    while (writable && ((length = getline(&line, &capacity, stdin)) > 0))
    {
        @autoreleasepool
        {
            NSData * data = [NSData dataWithBytes:line length:(NSUInteger)length];
            NSDictionary * reply = [bridge replyToMessageData:data];
            if (reply != nil)
            {
                NSData * json = [NSJSONSerialization dataWithJSONObject:reply options:0 error:NULL];
                writable = (fwrite(json.bytes, 1, json.length, stdout) == json.length)
                        && (fputc('\n', stdout) != EOF) && (fflush(stdout) == 0);
            }
        }
    }

    free(line);
    return 0;
}

- (instancetype)init
{
    self = [super init];
    if (self)
    {
        NSDictionary * environment = [NSProcessInfo processInfo].environment;

        NSInteger port = [environment[@"MACSVG_MCP_PORT"] integerValue];
        if ((port <= 0) || (port > 65535))
        {
            port = 8765;
        }
        _url = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%ld/mcp", (long)port]];
        _token = [environment[@"MACSVG_MCP_TOKEN"] copy] ?: @"";

        NSURLSessionConfiguration * configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.connectionProxyDictionary = @{};      // never send this through a proxy
        configuration.timeoutIntervalForRequest = 120;
        _session = [NSURLSession sessionWithConfiguration:configuration delegate:self delegateQueue:nil];
    }
    return self;
}

// the token must not follow a redirect
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
        willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
        completionHandler:(void (^)(NSURLRequest *))completionHandler
{
    completionHandler(nil);
}

// nil when nothing should be written back (notifications and unreadable lines)
- (NSDictionary *)replyToMessageData:(NSData *)data
{
    id message = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![message isKindOfClass:[NSDictionary class]])
    {
        return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0 ? nil
                : @{@"jsonrpc": @"2.0", @"id": [NSNull null],
                    @"error": @{@"code": @(-32700), @"message": @"Expected one JSON-RPC object"}};
    }

    NSString * method = message[@"method"];
    if (![method isKindOfClass:[NSString class]])
    {
        return nil;
    }

    NSInteger status = 0;
    NSDictionary * reply = [self forwardData:data message:message status:&status];

    if (message[@"id"] == nil)
    {
        return nil;
    }

    return reply ?: [self localReplyToMessage:message status:status];
}

- (NSDictionary *)forwardData:(NSData *)data message:(NSDictionary *)message status:(NSInteger *)status
{
    NSString * method = message[@"method"];
    NSDictionary * params = [message[@"params"] isKindOfClass:[NSDictionary class]] ? message[@"params"] : @{};
    NSDictionary * meta = [params[@"_meta"] isKindOfClass:[NSDictionary class]] ? params[@"_meta"] : @{};

    NSMutableURLRequest * request = [NSMutableURLRequest requestWithURL:self.url];
    request.HTTPMethod = @"POST";
    request.HTTPBody = data;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json, text/event-stream" forHTTPHeaderField:@"Accept"];
    [request setValue:[@"Bearer " stringByAppendingString:self.token] forHTTPHeaderField:@"Authorization"];

    // the newer protocol repeats parts of the body in headers
    NSString * version = meta[@"io.modelcontextprotocol/protocolVersion"];
    if ([version isKindOfClass:[NSString class]])
    {
        [request setValue:version forHTTPHeaderField:@"MCP-Protocol-Version"];
        [request setValue:method forHTTPHeaderField:@"Mcp-Method"];
        id named = [method isEqualToString:@"resources/read"] ? params[@"uri"] : params[@"name"];
        if ([named isKindOfClass:[NSString class]])
        {
            NSData * name = [named dataUsingEncoding:NSUTF8StringEncoding];
            [request setValue:[NSString stringWithFormat:@"=?base64?%@?=", [name base64EncodedStringWithOptions:0]]
                    forHTTPHeaderField:@"Mcp-Name"];
        }
    }

    __block NSData * body = nil;
    __block NSInteger code = 0;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [[self.session dataTaskWithRequest:request
            completionHandler:^(NSData * responseData, NSURLResponse * response, NSError * error) {
        body = responseData;
        code = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        dispatch_semaphore_signal(done);
    }] resume];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);

    *status = code;

    id reply = body.length ? [NSJSONSerialization JSONObjectWithData:body options:0 error:NULL] : nil;
    return ([reply isKindOfClass:[NSDictionary class]] && (reply[@"jsonrpc"] != nil)) ? reply : nil;
}

// Used when the server did not answer, so the AI app can still start and list
// the tools and prompts before macSVG is open
- (NSDictionary *)localReplyToMessage:(NSDictionary *)message status:(NSInteger)status
{
    NSString * method = message[@"method"];
    NSDictionary * params = [message[@"params"] isKindOfClass:[NSDictionary class]] ? message[@"params"] : @{};
    BOOL modern = [params[@"_meta"] isKindOfClass:[NSDictionary class]]
            && (params[@"_meta"][@"io.modelcontextprotocol/protocolVersion"] != nil);

    NSString * problem;
    if (status == 401)
    {
        problem = @"macSVG refused the token. In macSVG's Settings, click Show Token… to copy the current token or the whole setup.";
    }
    else if (status == 0)
    {
        problem = @"macSVG isn't reachable. Open macSVG and turn on \"Allow AI apps to view documents\" in its Settings.";
    }
    else
    {
        problem = [NSString stringWithFormat:@"macSVG refused the request (HTTP %ld).", (long)status];
    }

    NSMutableDictionary * result = nil;
    if ([method isEqualToString:@"initialize"])
    {
        result = [[MCPServerController initializeResultForVersion:params[@"protocolVersion"]] mutableCopy];
    }
    else if ([method isEqualToString:@"server/discover"])
    {
        result = [[MCPServerController discoverResult] mutableCopy];
    }
    else if ([method isEqualToString:@"ping"])
    {
        result = [NSMutableDictionary dictionary];
    }
    else if ([method isEqualToString:@"tools/list"])
    {
        if (self.documentTools == nil)
        {
            self.documentTools = [[MCPDocumentTools alloc] init];
        }
        result = [@{@"tools": self.documentTools.toolDefinitions} mutableCopy];
        if (modern)
        {
            result[@"ttlMs"] = @0;
            result[@"cacheScope"] = @"private";
        }
    }
    else if ([method isEqualToString:@"resources/list"] || [method isEqualToString:@"resources/templates/list"])
    {
        // no documents while macSVG is closed
        NSString * key = [method isEqualToString:@"resources/list"] ? @"resources" : @"resourceTemplates";
        result = [@{key: @[]} mutableCopy];
        if (modern)
        {
            result[@"ttlMs"] = @0;
            result[@"cacheScope"] = @"private";
        }
    }
    else if ([method isEqualToString:@"prompts/list"])
    {
        result = [@{@"prompts": [MCPPrompts promptDefinitions]} mutableCopy];
        if (modern)
        {
            result[@"ttlMs"] = @0;
            result[@"cacheScope"] = @"private";
        }
    }
    else if ([method isEqualToString:@"prompts/get"])
    {
        result = [[MCPPrompts promptForParams:params] mutableCopy];
    }
    else if ([method isEqualToString:@"tools/call"])
    {
        result = [@{@"content": @[@{@"type": @"text", @"text": problem}], @"isError": @YES} mutableCopy];
    }

    if (result == nil)
    {
        return @{@"jsonrpc": @"2.0", @"id": message[@"id"],
                @"error": @{@"code": @(-32603), @"message": problem}};
    }

    if (modern)
    {
        result[@"resultType"] = @"complete";
    }
    return @{@"jsonrpc": @"2.0", @"id": message[@"id"], @"result": result};
}

@end
