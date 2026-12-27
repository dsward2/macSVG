//
//  SafePageTests.m
//  macSVGTests
//

#import <XCTest/XCTest.h>
#import "SafePage.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface SafePageTests : XCTestCase
@end


@interface SafePageTestPermission : NSObject <MacSVGPagePermission>
@end


@implementation SafePageTestPermission

// the hashes of window.a=1 and window.b=1
- (NSString *)contentSecurityPolicyWithOwnScripts:(NSArray<NSString *> *)ownScripts
{
    return @"default-src 'none'; script-src 'unsafe-eval' 'unsafe-hashes' 'sha256-WpNQcWxgTJamkluTtRGYllok20MyGquJpWh9YXWGA4E=' 'sha256-dqBTv/MrHEdjuFSsl3L94pGfvhP4FCIot+g43f3xtlo='";
}

- (BOOL)allowsURL:(NSURL *)url
{
    return NO;
}

@end


@implementation SafePageTests

- (BOOL)leavesOut:(NSString *)content
{
    NSString * xml = [NSString stringWithFormat:@"<svg xmlns=\"http://www.w3.org/2000/svg\" "
            "xmlns:xlink=\"http://www.w3.org/1999/xlink\">%@</svg>", content];
    NSXMLDocument * document = [[NSXMLDocument alloc] initWithXMLString:xml options:0 error:NULL];
    XCTAssertNotNil(document, @"%@", content);
    return [SafePage leavesOutPartOfDocument:document];
}

- (void)testNoticesWhatIsOff
{
    for (NSString * content in @[@"<script>1</script>", @"<rect onclick=\"a()\"/>", @"<image href=\"https://a.example/b.png\"/>",
            @"<image xlink:href=\"//a.example/b.png\"/>", @"<rect style=\"fill:url( 'http://a.example/#b')\"/>",
            @"<style>@import \"https://a.example/b.css\";</style>"])
    {
        XCTAssertTrue([self leavesOut:content], @"%@", content);
    }
    for (NSString * content in @[@"", @"<a href=\"https://a.example/\"><rect fill=\"url(#a)\"/></a>",
            @"<image href=\"data:image/png;base64,AA//\"/>", @"<text>https://a.example/</text>",
            @"<style>rect { fill: url(#a) }</style>"])
    {
        XCTAssertFalse([self leavesOut:content], @"%@", content);
    }
}

- (void)testOnlyScriptsOfThePageItselfRun
{
    NSString * html = [SafePage safeHTML:@"<html><head></head><body><script>a</script></body></html>"];
    NSString * nonce = [[html componentsSeparatedByString:@"<script nonce='"].lastObject componentsSeparatedByString:@"'"].firstObject;
    XCTAssertGreaterThan(nonce.length, 30);
    NSString * policy = [NSString stringWithFormat:@"script-src 'nonce-%@'\"></head>", nonce];
    XCTAssertTrue([html containsString:policy]);
    XCTAssertFalse([html containsString:@"<script>"]);
}

- (NSString *)resultOfPage:(NSString *)page permission:(id <MacSVGPagePermission>)permission script:(NSString *)script
{
    WebView * view = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
    [SafePage loadData:[page dataUsingEncoding:NSUTF8StringEncoding] MIMEType:@"image/svg+xml" inFrame:view.mainFrame
            permission:permission ownScripts:nil];
    NSDate * end = [NSDate dateWithTimeIntervalSinceNow:10];
    while (view.isLoading && end.timeIntervalSinceNow > 0)
    {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    return [view stringByEvaluatingJavaScriptFromString:script];
}

- (void)testOnlyAllowedCodeRuns
{
    // onload is in the policy, onclick is not
    NSString * page = @"<svg xmlns='http://www.w3.org/2000/svg' onload='window.a=1'><script>window.b=1</script>"
            "<script>window.c=1</script><rect id='r' onclick='window.d=1'/></svg>";
    id permission = [[SafePageTestPermission alloc] init];
    NSString * script = @"document.getElementById('r').dispatchEvent(new Event('click'));"
            "var s=document.createElementNS('http://www.w3.org/2000/svg','script');s.textContent='window.e=1';"
            "document.documentElement.appendChild(s);[window.a,window.b,window.c,window.d,window.e].join()";
    XCTAssertEqualObjects([self resultOfPage:page permission:permission script:script], @"1,1,,,");
    XCTAssertEqualObjects([self resultOfPage:page permission:nil script:script], @",,,,");
}

- (void)testScriptsDoNotRunButCallsWork
{
    WebView * view = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
    NSString * page = @"<svg xmlns='http://www.w3.org/2000/svg' onload='window.ran=1'><script>window.ran=2</script>"
            "<rect id='r' width='7' height='7'/></svg>";
    [SafePage loadData:[page dataUsingEncoding:NSUTF8StringEncoding] MIMEType:@"image/svg+xml" inFrame:view.mainFrame];
    NSDate * end = [NSDate dateWithTimeIntervalSinceNow:10];
    while (view.isLoading && end.timeIntervalSinceNow > 0)
    {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertEqualObjects([view stringByEvaluatingJavaScriptFromString:@"String(window.ran)"], @"undefined");
    XCTAssertEqualObjects([view stringByEvaluatingJavaScriptFromString:
            @"String(document.getElementById('r').getBBox().width)"], @"7");
}

@end

#pragma clang diagnostic pop
