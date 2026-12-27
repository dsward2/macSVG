//
//  ScriptNetworkPolicy.m
//  macSVG
//

#import "ScriptNetworkPolicy.h"
#import "SafePage.h"
#import "MacSVGDocument.h"
#import "macSVG-Swift.h"
#import <CommonCrypto/CommonDigest.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSString * const kApprovedScriptsKey = @"MCPApprovedScripts";
static NSString * const kSourceAttributeName = @"data-macsvg-source";
static const NSUInteger kMaxApprovedScripts = 1000;
static const NSUInteger kMaxBlockedRequests = 20;

@interface ScriptNetworkPolicy ()
@property (strong) NSXMLDocument * xmlDocument;
@property (assign) BOOL limitsNetwork;
@property (copy) NSArray * scriptIdentifiers;           // of the scripts from AI apps
@property (strong) NSSet * linkedAddresses;             // whole addresses, from the document
@property (strong) NSMutableSet * redirectedAddresses;  // where those led
@property (assign) CFAbsoluteTime linksReadTime;
@property (strong) NSMutableOrderedSet * blocked;
@property (assign) BOOL isForJoinedCopy;
@property (weak) MacSVGContentPermission * contentPermission;    // of a joined copy, gone when the person withdraws it
@end


@implementation ScriptNetworkPolicy

//==================================================================================
//	approved scripts
//==================================================================================

+ (NSString *)identifierForCode:(NSString *)code
{
    // white space around the code can change when a document is saved and opened
    NSData * data = [[code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
            dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString * identifier = [NSMutableString string];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
    {
        [identifier appendFormat:@"%02x", digest[i]];
    }
    return identifier;
}

+ (void)approveCode:(NSString *)code addresses:(NSArray *)addresses documentName:(NSString *)documentName
        summary:(NSString *)summary
{
    NSUserDefaults * defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary * scripts = [[defaults dictionaryForKey:kApprovedScriptsKey] mutableCopy]
            ?: [NSMutableDictionary dictionary];
    NSMutableDictionary * script = [@{@"addresses": addresses ?: @[], @"date": [NSDate date]} mutableCopy];
    script[@"document"] = documentName;
    script[@"summary"] = summary;
    scripts[[self identifierForCode:code]] = script;

    // a forgotten script stays limited by its attribute, and loses its addresses
    if (scripts.count > kMaxApprovedScripts)
    {
        NSArray * oldestFirst = [scripts keysSortedByValueUsingComparator:^(NSDictionary * a, NSDictionary * b) {
            return [a[@"date"] compare:b[@"date"]];
        }];
        [scripts removeObjectsForKeys:[oldestFirst subarrayWithRange:
                NSMakeRange(0, scripts.count - kMaxApprovedScripts)]];
    }
    [defaults setObject:scripts forKey:kApprovedScriptsKey];
}

+ (NSArray *)scriptsWithApprovedAddresses
{
    NSDictionary * scripts = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kApprovedScriptsKey];
    NSMutableArray * result = [NSMutableArray array];
    for (NSString * identifier in scripts)
    {
        if ([scripts[identifier][@"addresses"] count] > 0)
        {
            NSMutableDictionary * script = [scripts[identifier] mutableCopy];
            script[@"identifier"] = identifier;
            [result addObject:script];
        }
    }
    [result sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"date" ascending:NO]]];
    return result;
}

// The script stays in the list, so that a document without the attribute remains limited
+ (void)withdrawAddressesOfScripts:(NSArray *)identifiers
{
    NSUserDefaults * defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary * scripts = [[defaults dictionaryForKey:kApprovedScriptsKey] mutableCopy];
    for (NSString * identifier in identifiers)
    {
        NSMutableDictionary * script = [scripts[identifier] mutableCopy];
        script[@"addresses"] = @[];
        scripts[identifier] = script;
    }
    [defaults setObject:scripts forKey:kApprovedScriptsKey];
}

+ (void)markScript:(NSXMLElement *)script
{
    [script removeAttributeForName:kSourceAttributeName];
    [script addAttribute:[NSXMLNode attributeWithName:kSourceAttributeName stringValue:@"ai"]];
}

//==================================================================================
//	policyForXMLDocument:
//==================================================================================

+ (instancetype)policyForXMLDocument:(NSXMLDocument *)xmlDocument
{
    ScriptNetworkPolicy * policy = [[self alloc] init];
    policy.xmlDocument = xmlDocument;
    policy.blocked = [NSMutableOrderedSet orderedSet];
    policy.redirectedAddresses = [NSMutableSet set];

    NSDictionary * approvedScripts = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kApprovedScriptsKey];
    NSMutableArray * identifiers = [NSMutableArray array];
    for (NSXMLElement * script in [xmlDocument nodesForXPath:@"//*[local-name()='script']" error:NULL])
    {
        BOOL isMarked = [[script attributeForName:kSourceAttributeName].stringValue isEqualToString:@"ai"];
        if (!isMarked && approvedScripts.count == 0)
        {
            continue;
        }
        NSString * identifier = [self identifierForCode:script.stringValue ?: @""];
        if (isMarked || approvedScripts[identifier] != nil)
        {
            policy.limitsNetwork = YES;
            [identifiers addObject:identifier];
        }
    }
    policy.scriptIdentifiers = identifiers;
    return policy;
}

+ (instancetype)policyForDocument:(MacSVGDocument *)document xmlDocument:(NSXMLDocument *)xmlDocument
{
    if (document.isJoinedCopy == NO)
    {
        return [self policyForXMLDocument:xmlDocument];
    }
    ScriptNetworkPolicy * policy = [self previewPolicyForXMLDocument:xmlDocument];
    policy.isForJoinedCopy = YES;
    policy.contentPermission = document.contentPermission;
    return policy;
}

+ (instancetype)previewPolicyForXMLDocument:(NSXMLDocument *)xmlDocument
{
    ScriptNetworkPolicy * policy = [self policyForXMLDocument:xmlDocument];
    policy.limitsNetwork = YES;
    return policy;
}

// read each time, because the user can withdraw a permission while the page is open
- (NSArray *)approvedAddresses
{
    NSDictionary * approvedScripts = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kApprovedScriptsKey];
    NSMutableOrderedSet * addresses = [NSMutableOrderedSet orderedSet];
    for (NSString * identifier in self.scriptIdentifiers)
    {
        [addresses addObjectsFromArray:approvedScripts[identifier][@"addresses"] ?: @[]];
    }
    return addresses.array;
}

//==================================================================================
//	addresses the document links to
//==================================================================================

// without the fragment, which is not sent
+ (NSString *)addressOfURL:(NSURL *)url
{
    NSString * address = url.absoluteString ?: @"";
    NSRange fragment = [address rangeOfString:@"#"];
    return (fragment.location == NSNotFound) ? address : [address substringToIndex:fragment.location];
}

- (void)addLink:(NSString *)link to:(NSMutableSet *)links
{
    link = [link stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([link hasPrefix:@"//"])
    {
        return;     // the canvas has no base address
    }
    NSURL * url = [NSURL URLWithString:link];
    if ([@[@"http", @"https"] containsObject:url.scheme.lowercaseString ?: @""])
    {
        // as WebKit writes it: a lowercase host, and a path
        NSURLComponents * components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        components.scheme = components.scheme.lowercaseString;
        components.host = components.host.lowercaseString;
        if (components.percentEncodedPath.length == 0)
        {
            components.percentEncodedPath = @"/";
        }
        [links addObject:[ScriptNetworkPolicy addressOfURL:components.URL ?: url]];
    }
}

- (void)readLinks
{
    static NSRegularExpression * cssLinks = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cssLinks = [NSRegularExpression regularExpressionWithPattern:
                @"url\\(\\s*['\"]?([^'\"()\\s]+)|@import\\s+['\"]([^'\"]+)" options:NSRegularExpressionCaseInsensitive error:NULL];
    });

    NSMutableSet * links = [NSMutableSet set];
    for (NSXMLNode * node in [self.xmlDocument nodesForXPath:
            @"//@*[local-name()='href' or local-name()='src']" error:NULL])
    {
        NSString * value = node.stringValue;
        if (![value hasPrefix:@"data:"])
        {
            [self addLink:value to:links];
        }
    }
    for (NSXMLNode * node in [self.xmlDocument nodesForXPath:
            @"//*[local-name()='style'] | //@*[contains(., 'url(') and not(starts-with(local-name(), 'on'))]" error:NULL])
    {
        NSString * css = node.stringValue ?: @"";
        for (NSTextCheckingResult * match in [cssLinks matchesInString:css options:0 range:NSMakeRange(0, css.length)])
        {
            NSRange range = [match rangeAtIndex:1];
            range = (range.location != NSNotFound) ? range : [match rangeAtIndex:2];
            [self addLink:[css substringWithRange:range] to:links];
        }
    }
    self.linkedAddresses = links;
    self.linksReadTime = CFAbsoluteTimeGetCurrent();
}

- (BOOL)documentLinksToAddress:(NSString *)address
{
    if (self.linkedAddresses == nil)
    {
        [self readLinks];
    }
    for (NSUInteger attempt = 0; attempt < 2; attempt++)
    {
        if ([self.linkedAddresses containsObject:address] || [self.redirectedAddresses containsObject:address])
        {
            return YES;
        }
        // Google's font style sheets lead to font files on a second host
        if ([address hasPrefix:@"https://fonts.gstatic.com/s/"])
        {
            for (NSString * link in self.linkedAddresses)
            {
                if ([link hasPrefix:@"https://fonts.googleapis.com/"] || [link hasPrefix:@"http://fonts.googleapis.com/"])
                {
                    return YES;
                }
            }
        }
        // the user may have added a link since; a script that keeps trying must not make this slow
        if (attempt > 0 || CFAbsoluteTimeGetCurrent() - self.linksReadTime < 0.5)
        {
            return NO;
        }
        [self readLinks];
    }
    return NO;
}

//==================================================================================
//	approved addresses
//==================================================================================

// An encoded slash or dot can mean another path to the server than it does here
+ (BOOL)pathIsAmbiguous:(NSString *)path
{
    return [path rangeOfString:@"%2e|%2f|%5c|%25|\\\\|/\\.\\.?(/|$)"
            options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound;
}

+ (NSString *)problemWithAddress:(NSString *)address
{
    if (![address isKindOfClass:[NSString class]] || address.length > 300)
    {
        return @"Each network address must be text of at most 300 characters.";
    }
    NSString * problem = nil;
    if ([address rangeOfString:@"^https://" options:NSRegularExpressionSearch].location == NSNotFound)
    {
        problem = @"it must start with https://";
    }
    else if ([address rangeOfString:@"^[\\x21-\\x7e]+$" options:NSRegularExpressionSearch].location == NSNotFound
            || [address rangeOfString:@"[?#*\"<>]" options:NSRegularExpressionSearch].location != NSNotFound)
    {
        problem = @"it must be plain ASCII without spaces, wildcards, a query or a fragment";
    }
    else if ([address rangeOfString:@"^https://([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]/"
            options:NSRegularExpressionSearch].location == NSNotFound)
    {
        problem = @"it needs a full host name in lowercase, without a port or user name, and then a slash";
    }
    else if ([address rangeOfString:@"^https://([^/]*\\.)?(xn--[^/]*|(local|localhost|internal|lan|home|arpa|test)/)"
            options:NSRegularExpressionSearch].location != NSNotFound)
    {
        problem = @"local and internationalized host names are not accepted";
    }
    else if ([self pathIsAmbiguous:address])
    {
        problem = @"the path must not contain dots as folders, or encoded slashes, dots or percent signs";
    }
    return problem ? [NSString stringWithFormat:@"The network address \"%@\" cannot be used: %@.", address, problem] : nil;
}

- (BOOL)approvedAddressesIncludeURL:(NSURL *)url
{
    if (![url.scheme.lowercaseString isEqualToString:@"https"] || url.user != nil || url.password != nil
            || url.port != nil)     // WebKit leaves out the standard port
    {
        return NO;
    }
    NSString * address = [ScriptNetworkPolicy addressOfURL:url];
    NSString * withoutQuery = [address componentsSeparatedByString:@"?"].firstObject;
    if ([ScriptNetworkPolicy pathIsAmbiguous:withoutQuery])
    {
        return NO;
    }
    for (NSString * approved in self.approvedAddresses)
    {
        if ([approved hasSuffix:@"/"] ? [withoutQuery hasPrefix:approved] : [withoutQuery isEqualToString:approved])
        {
            return YES;
        }
    }
    return NO;
}

//==================================================================================
//	allowsRequest:redirectResponse:
//==================================================================================

- (BOOL)allowsRequest:(NSURLRequest *)request redirectResponse:(NSURLResponse *)redirectResponse
{
    if (self.limitsNetwork == NO)
    {
        return YES;
    }

    NSURL * url = request.URL;
    NSString * scheme = url.scheme.lowercaseString ?: @"";
    if ([@[@"about", @"data", @"blob", @"applewebdata", SafePage.scheme] containsObject:scheme])
    {
        return YES;     // nothing leaves the page
    }

    if (self.isForJoinedCopy)
    {
        if ([request.HTTPMethod isEqualToString:@"GET"]
                && [self joinedCopyAllowsURL:url redirectedFrom:redirectResponse.URL])
        {
            return YES;
        }
    }
    else if ([request.HTTPMethod isEqualToString:@"GET"])
    {
        NSString * address = [ScriptNetworkPolicy addressOfURL:url];
        if ([self approvedAddressesIncludeURL:url] || [self documentLinksToAddress:address])
        {
            return YES;
        }
        // A link in the document may lead elsewhere.  An approved address may not.
        if (redirectResponse.URL != nil && [@[@"http", @"https"] containsObject:scheme]
                && [self documentLinksToAddress:[ScriptNetworkPolicy addressOfURL:redirectResponse.URL]])
        {
            [self.redirectedAddresses addObject:address];
            return YES;
        }
    }

    NSString * description = [NSString stringWithFormat:@"%@ %@", request.HTTPMethod, url.absoluteString];
    if (description.length > 300)
    {
        description = [[description substringToIndex:300] stringByAppendingString:@"…"];
    }
    if (self.blocked.count < kMaxBlockedRequests && ![self.blocked containsObject:description])
    {
        [self.blocked addObject:description];
        if (self.blockedHandler != nil)
        {
            self.blockedHandler(description);
        }
    }
    return NO;
}

// An allowed address may lead to another one on the same server, which learns nothing new by that
- (BOOL)joinedCopyAllowsURL:(NSURL *)url redirectedFrom:(NSURL *)redirectURL
{
    MacSVGContentPermission * permission = self.contentPermission;
    if ([permission allowsURL:url])
    {
        return YES;
    }
    if (permission == nil || redirectURL == nil || url.user != nil || url.password != nil
            || [url.scheme isEqualToString:redirectURL.scheme] == NO || [url.host isEqualToString:redirectURL.host] == NO
            || (url.port != redirectURL.port && [url.port isEqual:redirectURL.port] == NO))
    {
        return NO;
    }
    if ([permission allowsURL:redirectURL] == NO
            && [self.redirectedAddresses containsObject:[ScriptNetworkPolicy addressOfURL:redirectURL]] == NO)
    {
        return NO;
    }
    [self.redirectedAddresses addObject:[ScriptNetworkPolicy addressOfURL:url]];
    return YES;
}

- (NSArray *)blockedRequests
{
    return self.blocked.array;
}

//==================================================================================
//	removeFeaturesFromWindowObject:
//==================================================================================

// Web sockets and WebRTC do not ask the resource load delegate.  Workers have web sockets of
// their own, in a global object that cannot be reached from here.
- (void)removeFeaturesFromWindowObject:(WebScriptObject *)windowObject
{
    if (self.limitsNetwork == NO)
    {
        return;
    }
    [windowObject evaluateWebScript:
            @"['WebSocket','RTCPeerConnection','webkitRTCPeerConnection','WebTransport','Worker','SharedWorker']"
            ".forEach(function(name){"
            "Object.defineProperty(window, name, {value: undefined, writable: false, configurable: false});"
            "});"];
}

//==================================================================================
//	delegate methods, for hidden web views
//==================================================================================

- (NSURLRequest *)webView:(WebView *)sender resource:(id)identifier willSendRequest:(NSURLRequest *)request
        redirectResponse:(NSURLResponse *)redirectResponse fromDataSource:(WebDataSource *)dataSource
{
    return [self allowsRequest:request redirectResponse:redirectResponse] ? request : nil;
}

- (void)webView:(WebView *)sender didClearWindowObject:(WebScriptObject *)windowObject forFrame:(WebFrame *)frame
{
    [self removeFeaturesFromWindowObject:windowObject];
}

@end

#pragma clang diagnostic pop
