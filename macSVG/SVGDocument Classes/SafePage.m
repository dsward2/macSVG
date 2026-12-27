//
//  SafePage.m
//  macSVG
//

#import "SafePage.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSString * const kScheme = @"macsvg-page";

// Content can be inside the document, and style sheets too. Nothing allows a script: 'unsafe-eval' only lets macSVG's
// own code compile one, to check its syntax.
static NSString * const kSources = @"default-src 'none'; img-src data: blob:; media-src data: blob:; font-src data:; "
        "style-src 'unsafe-inline' data:; form-action 'none'; base-uri 'none'";

@interface SafePageNavigation : NSObject <WebPolicyDelegate>
@end


@implementation SafePageNavigation

- (void)webView:(WebView *)webView decidePolicyForNavigationAction:(NSDictionary *)actionInformation
        request:(NSURLRequest *)request frame:(WebFrame *)frame decisionListener:(id <WebPolicyDecisionListener>)listener
{
    if ([@[kScheme, @"about", @"applewebdata"] containsObject:request.URL.scheme.lowercaseString ?: @""])
    {
        [listener use];
    }
    else
    {
        [listener ignore];
    }
}

- (void)webView:(WebView *)webView decidePolicyForNewWindowAction:(NSDictionary *)actionInformation
        request:(NSURLRequest *)request newFrameName:(NSString *)frameName
        decisionListener:(id <WebPolicyDecisionListener>)listener
{
    [listener ignore];
}

@end


@implementation SafePage

// address: @[data, MIME type, policy], until the web view has asked for it. WebKit asks on a thread of its own.
static NSMutableDictionary * waitingPages(void)
{
    static NSMutableDictionary * pages = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pages = [NSMutableDictionary dictionary];
    });
    return pages;
}

// host: permission. Each page has a host of its own that nobody can guess: its scripts can change the rest of its address.
static NSMapTable * permissions(void)
{
    static NSMapTable * table = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = [NSMapTable strongToWeakObjectsMapTable];
    });
    return table;
}

+ (NSString *)scheme
{
    return kScheme;
}

+ (NSString *)contentSecurityPolicy
{
    return [kSources stringByAppendingString:@"; script-src 'unsafe-eval'"];
}

//==================================================================================
//	loadData:MIMEType:inFrame:
//==================================================================================

+ (void)loadData:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame
{
    [self loadData:data MIMEType:mimeType inFrame:frame permission:nil ownScripts:nil];
}

+ (void)loadData:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame
        permission:(id <MacSVGPagePermission>)permission ownScripts:(NSArray *)ownScripts
{
    static SafePageNavigation * navigation = nil;
    if (navigation == nil)
    {
        navigation = [[SafePageNavigation alloc] init];
        [NSURLProtocol registerClass:self];
    }

    WebView * webView = frame.webView;
    if ([(id)webView.policyDelegate respondsToSelector:
            @selector(webView:decidePolicyForNavigationAction:request:frame:decisionListener:)] == NO)
    {
        webView.policyDelegate = navigation;
    }

    NSString * host = [NSUUID UUID].UUIDString.lowercaseString;
    NSString * address = [NSString stringWithFormat:@"%@://%@/", kScheme, host];
    if (permission != nil)
    {
        NSMapTable * table = permissions();
        @synchronized (table)
        {
            [table setObject:permission forKey:host];
        }
    }
    NSString * policy = [permission contentSecurityPolicyWithOwnScripts:ownScripts ?: @[]] ?: self.contentSecurityPolicy;
    NSMutableDictionary * pages = waitingPages();
    @synchronized (pages)
    {
        pages[address] = @[data ?: [NSData data], mimeType, policy];
    }
    [frame loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:address]]];
}

//==================================================================================
//	safeHTML:
//==================================================================================

+ (NSString *)safeHTML:(NSString *)html
{
    NSString * nonce = [NSUUID UUID].UUIDString;
    html = [html stringByReplacingOccurrencesOfString:@"<script>"
            withString:[NSString stringWithFormat:@"<script nonce='%@'>", nonce]];
    NSString * policy = [NSString stringWithFormat:
            @"<head><meta http-equiv=\"Content-Security-Policy\" content=\"%@; script-src 'nonce-%@'\">", kSources, nonce];
    NSRange head = [html rangeOfString:@"<head>"];
    NSAssert(head.location != NSNotFound, @"The page needs a head element");
    return [html stringByReplacingCharactersInRange:head withString:policy];
}

//==================================================================================
//	leavesOutPartOfDocument:
//==================================================================================

+ (BOOL)leavesOutPartOfDocument:(NSXMLDocument *)xmlDocument
{
    // links to other pages are not counted: the canvas does not follow them in any document
    if ([xmlDocument nodesForXPath:@"//*[local-name()='script'] | //@*[starts-with(local-name(), 'on')] | "
            "//*[local-name()!='a']/@*[(local-name()='href' or local-name()='src') and "
            "(starts-with(., 'http:') or starts-with(., 'https:') or starts-with(., '//'))]" error:NULL].count > 0)
    {
        return YES;
    }
    for (NSXMLNode * node in [xmlDocument nodesForXPath:@"//*[local-name()='style'] | //@*[contains(., 'url(')]" error:NULL])
    {
        if ([node.stringValue rangeOfString:@"(url\\(\\s*|@import\\s+)['\"]?\\s*(https?:)?//"
                options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound)
        {
            return YES;
        }
    }
    return NO;
}

//==================================================================================
//	NSURLProtocol
//==================================================================================

+ (BOOL)isSafePage:(NSURL *)url
{
    return [url.scheme.lowercaseString isEqualToString:kScheme];
}

// Also what a safe page asks for although it is not allowed, to refuse it here
+ (BOOL)canInitWithRequest:(NSURLRequest *)request
{
    if ([self isSafePage:request.URL])
    {
        return YES;
    }
    if ([self isSafePage:request.mainDocumentURL] == NO
            || [@[@"http", @"https", @"ftp", @"file"] containsObject:request.URL.scheme.lowercaseString ?: @""] == NO)
    {
        return NO;
    }
    id <MacSVGPagePermission> permission = nil;
    NSMapTable * table = permissions();
    @synchronized (table)
    {
        permission = [table objectForKey:request.mainDocumentURL.host.lowercaseString ?: @""];
    }
    return !([request.HTTPMethod isEqualToString:@"GET"] && [permission allowsURL:request.URL]);
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request
{
    return request;
}

- (void)startLoading
{
    NSArray * page = nil;
    if ([SafePage isSafePage:self.request.URL])
    {
        NSString * address = self.request.URL.absoluteString;
        NSMutableDictionary * pages = waitingPages();
        @synchronized (pages)
        {
            page = pages[address];
            [pages removeObjectForKey:address];
        }
    }
    if (page == nil)
    {
        [self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain
                code:NSURLErrorNoPermissionsToReadFile userInfo:nil]];
        return;
    }

    NSDictionary * headers = @{@"Content-Type": [page[1] stringByAppendingString:@"; charset=utf-8"],
            @"Content-Security-Policy": page[2], @"X-DNS-Prefetch-Control": @"off"};
    NSURLResponse * response = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:200
            HTTPVersion:@"HTTP/1.1" headerFields:headers];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:page[0]];
    [self.client URLProtocolDidFinishLoading:self];
}

- (void)stopLoading
{
}

@end

#pragma clang diagnostic pop
