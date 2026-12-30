//
//  MCPScriptedPreview.m
//  macSVG
//

#import "MCPScriptedPreview.h"
#import "MCPSnapshotRenderer.h"
#import "ScriptNetworkPolicy.h"
#import <WebKit/WebKit.h>
#import "macSVG-Swift.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

const double kMaxScriptedPreviewTime = 20.0;
static const NSTimeInterval kLoadTimeout = 10.0;

static MCPScriptedPreview * currentPreview;     // keeps it until it has finished

// WebKit stops requestAnimationFrame, SMIL and CSS animations in a page that is not on screen,
// even in a window that is ordered in beyond the edge of the screen.  Timers still run, so one
// of them drives all three.  SMIL has a clock of its own, which WebKit has paused: it is started
// again unless a script paused it, and its time is set to itself to update the drawing.  CSS
// animations are moved on from where they are, so that a script can still set their time.
static NSString * const kClockScript =
        @"(function () {"
        @"  var errors = [], callbacks = [], lastID = 0;"
        @"  var later = window.setTimeout.bind(window), now = performance.now.bind(performance), last = now();"
        @"  Object.defineProperty(window, '__macSVGPreviewErrors', {value: errors});"
        @"  window.addEventListener('error', function (e) {"
        @"    var t = e.target;"
        @"    if (errors.length >= 10) { return; }"
        @"    if (t && t !== window && t.localName === 'script') {"
        @"      errors.push('Could not load ' + (t.getAttribute('href') || t.getAttribute('xlink:href') || 'a script'));"
        @"    } else if (e.message) {"
        @"      errors.push(e.message + (e.lineno ? ' (line ' + e.lineno + ')' : ''));"
        @"    }"
        @"  }, true);"
        @"  if (!document.hidden) { return; }"
        @"  Object.defineProperty(document, 'hidden', {get: function () { return false; }});"
        @"  Object.defineProperty(document, 'visibilityState', {get: function () { return 'visible'; }});"
        @"  window.requestAnimationFrame = function (f) { callbacks.push({id: ++lastID, f: f}); return lastID; };"
        @"  window.cancelAnimationFrame = function (id) {"
        @"    callbacks.forEach(function (c) { if (c.id === id) { c.f = null; } });"
        @"  };"
        @"  var svgPrototype = SVGSVGElement.prototype, isPausedByScript = false;"
        @"  var pause = svgPrototype.pauseAnimations, unpause = svgPrototype.unpauseAnimations;"
        @"  svgPrototype.pauseAnimations = function () { isPausedByScript = true; pause.call(this); };"
        @"  svgPrototype.unpauseAnimations = function () { isPausedByScript = false; unpause.call(this); };"
        @"  function advance(milliseconds) {"
        @"    var svg = document.documentElement;"
        @"    if (document.readyState === 'complete' && svg.setCurrentTime && !isPausedByScript) {"
        @"      if (svg.animationsPaused()) { unpause.call(svg); }"
        @"      svg.setCurrentTime(svg.getCurrentTime());"
        @"    }"
        @"    (document.getAnimations ? document.getAnimations() : []).forEach(function (a) {"
        @"      if (a.playState === 'running' && a.currentTime !== null) {"
        @"        a.currentTime += milliseconds * a.playbackRate;"
        @"      }"
        @"    });"
        @"  }"
        @"  (function tick() {"
        @"    var time = now(), due = callbacks;"
        @"    later(tick, 16);"
        @"    callbacks = [];"
        @"    try { advance(time - last); } catch (x) {}"
        @"    last = time;"
        @"    due.forEach(function (c) {"
        @"      if (c.f) { try { c.f.call(window, time); } catch (x) { later(function () { throw x; }, 0); } }"
        @"    });"
        @"  })();"
        @"})();";


@interface MCPScriptedPreview () <WebFrameLoadDelegate>
@property (strong) WebView * webView;
@property (strong) NSWindow * window;
@property (strong) ScriptNetworkPolicy * networkPolicy;
@property (assign) NSSize pixelSize;
@property (copy) NSArray * times;               // in ascending order
@property (strong) NSMutableArray * images;
@property (strong) NSMutableArray * takenTimes;
@property (assign) NSTimeInterval startTime;    // system uptime when the page had loaded, or 0
@property (copy) MCPScriptedPreviewCompletion completion;
@end


@implementation MCPScriptedPreview

+ (void)playSVGString:(NSString *)svgString maxDimension:(NSInteger)maxDimension times:(NSArray *)times
        completion:(MCPScriptedPreviewCompletion)completion
{
    if (currentPreview != nil)
    {
        completion(nil, nil, NSZeroSize, nil, @"Another preview with scripts is still playing. Try again when it has finished.");
        return;
    }
    NSXMLDocument * document = [MacSVGLongValueReader documentWithXMLString:svgString
            options:NSXMLNodePreserveCDATA error:NULL];
    if (![document.rootElement.localName isEqualToString:@"svg"])
    {
        completion(nil, nil, NSZeroSize, nil, @"Only documents with an svg root element can be previewed.");
        return;
    }

    currentPreview = [[MCPScriptedPreview alloc] init];
    currentPreview.times = [times sortedArrayUsingSelector:@selector(compare:)];
    currentPreview.completion = completion;
    [currentPreview playDocument:document maxDimension:maxDimension];
}

- (void)playDocument:(NSXMLDocument *)document maxDimension:(NSInteger)maxDimension
{
    self.images = [NSMutableArray array];
    self.takenTimes = [NSMutableArray array];

    // The page has the size of the canvas, which scripts can ask for.  Only the picture is scaled.
    NSSize canvas = [MCPSnapshotRenderer canvasSizeForRootElement:document.rootElement];
    CGFloat scale = maxDimension / MAX(canvas.width, canvas.height);
    self.pixelSize = NSMakeSize(MAX(1, round(canvas.width * scale)), MAX(1, round(canvas.height * scale)));

    NSRect frame = NSMakeRect(0, 0, ceil(canvas.width), ceil(canvas.height));
    self.webView = [[WebView alloc] initWithFrame:frame];
    self.webView.mainFrame.frameView.allowsScrolling = NO;

    // its own preferences: the standard ones are shared with other web views
    WebPreferences * preferences = [[WebPreferences alloc] initWithIdentifier:@"MCPScriptedPreview"];
    preferences.javaScriptEnabled = YES;
    preferences.javaScriptCanOpenWindowsAutomatically = NO;
    self.webView.preferences = preferences;

    self.window = [[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless
            backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed = NO;
    self.window.contentView = self.webView;

    // the web view does not retain its delegates
    self.networkPolicy = [ScriptNetworkPolicy previewPolicyForXMLDocument:document];
    self.webView.resourceLoadDelegate = self.networkPolicy;
    self.webView.frameLoadDelegate = self;

    [self.webView.mainFrame loadData:document.XMLData MIMEType:@"image/svg+xml" textEncodingName:@"UTF-8" baseURL:nil];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kLoadTimeout * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
        if (self.startTime == 0)
        {
            [self finishWithError:@"The page did not finish loading in time."];
        }
    });
}

- (void)webView:(WebView *)sender didClearWindowObject:(WebScriptObject *)windowObject forFrame:(WebFrame *)frame
{
    [self.networkPolicy removeFeaturesFromWindowObject:windowObject];
    [windowObject evaluateWebScript:kClockScript];
}

- (void)webView:(WebView *)sender didFinishLoadForFrame:(WebFrame *)frame
{
    if (frame == sender.mainFrame && self.startTime == 0)
    {
        self.startTime = NSProcessInfo.processInfo.systemUptime;
        [self waitForNextPicture];
    }
}

- (void)webView:(WebView *)sender didFailProvisionalLoadWithError:(NSError *)error forFrame:(WebFrame *)frame
{
    if (frame == sender.mainFrame && self.startTime == 0)
    {
        [self finishWithError:error.localizedDescription];
    }
}

- (void)waitForNextPicture
{
    NSTimeInterval elapsed = NSProcessInfo.processInfo.systemUptime - self.startTime;
    NSTimeInterval delay = MAX(0, [self.times[self.images.count] doubleValue] - elapsed);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self takePicture];
    });
}

- (void)takePicture
{
    if (self.completion == nil)
    {
        return;
    }
    NSTimeInterval elapsed = NSProcessInfo.processInfo.systemUptime - self.startTime;

    NSBitmapImageRep * bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
            pixelsWide:(NSInteger)self.pixelSize.width pixelsHigh:(NSInteger)self.pixelSize.height
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
            colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    bitmap = [bitmap bitmapImageRepByRetaggingWithColorSpace:[NSColorSpace sRGBColorSpace]];
    bitmap.size = self.webView.bounds.size;         // scales the drawing to the pixels
    [self.webView cacheDisplayInRect:self.webView.bounds toBitmapImageRep:bitmap];

    NSData * png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (png == nil)
    {
        [self finishWithError:nil];
        return;
    }
    [self.images addObject:png];
    [self.takenTimes addObject:@(elapsed)];

    if (self.images.count < self.times.count)
    {
        [self waitForNextPicture];
    }
    else
    {
        [self finishWithError:nil];
    }
}

// What the page reported.  Its scripts could put anything here, so types and sizes are checked.
- (NSArray *)notes
{
    NSString * json = [self.webView stringByEvaluatingJavaScriptFromString:
            @"JSON.stringify((window.__macSVGPreviewErrors || []).slice(0, 10))"];
    NSData * data = [(json.length <= 100000 ? json : @"") dataUsingEncoding:NSUTF8StringEncoding];
    id errors = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;

    NSMutableArray * notes = [NSMutableArray array];
    for (id error in [errors isKindOfClass:[NSArray class]] ? errors : @[])
    {
        if ([error isKindOfClass:[NSString class]])
        {
            [notes addObject:[@"Script error: " stringByAppendingString:error]];
        }
    }
    for (NSString * request in self.networkPolicy.blockedRequests)
    {
        [notes addObject:[@"Blocked, not approved: " stringByAppendingString:request]];
    }
    return notes;
}

- (void)finishWithError:(NSString *)errorMessage
{
    if (self.completion == nil)
    {
        return;
    }
    MCPScriptedPreviewCompletion completion = self.completion;
    self.completion = nil;

    BOOL succeeded = (errorMessage == nil && self.images.count == self.times.count);
    NSArray * notes = succeeded ? [self notes] : nil;

    [self.webView stopLoading:nil];
    [self.webView close];       // ends the page while its network policy still applies
    self.webView.frameLoadDelegate = nil;
    self.webView.resourceLoadDelegate = nil;
    self.window.contentView = nil;
    [self.window close];
    currentPreview = nil;

    completion(succeeded ? self.images : nil, self.takenTimes, self.pixelSize, notes, errorMessage);
}

@end

#pragma clang diagnostic pop
