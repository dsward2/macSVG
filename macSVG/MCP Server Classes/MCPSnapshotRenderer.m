//
//  MCPSnapshotRenderer.m
//  macSVG
//

#import "MCPSnapshotRenderer.h"
#import <WebKit/WebKit.h>

static const NSTimeInterval kRenderTimeout = 10.0;

// one rendering in progress
@interface MCPSnapshotJob : NSObject <WKNavigationDelegate>
@property (strong) WKWebView * webView;
@property (strong) NSWindow * window;
@property (assign) NSSize pixelSize;
@property (copy) MCPSnapshotCompletion completion;
@property (copy) void (^finished)(void);
@end

@implementation MCPSnapshotJob

- (void)finishWithData:(NSData *)data error:(NSString *)errorMessage
{
    if (self.completion == nil)
    {
        return;
    }
    MCPSnapshotCompletion completion = self.completion;
    self.completion = nil;
    self.webView.navigationDelegate = nil;

    completion(data, self.pixelSize, errorMessage);

    if (self.finished != nil)
    {
        self.finished();
        self.finished = nil;
    }
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
    WKSnapshotConfiguration * configuration = [[WKSnapshotConfiguration alloc] init];
    configuration.rect = NSMakeRect(0, 0, self.pixelSize.width, self.pixelSize.height);

    [webView takeSnapshotWithConfiguration:configuration completionHandler:^(NSImage * image, NSError * error) {
        if (image == nil)
        {
            [self finishWithData:nil error:error.localizedDescription];
            return;
        }

        // redraw at the requested pixel size, whatever the display scale
        NSBitmapImageRep * bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                pixelsWide:(NSInteger)self.pixelSize.width pixelsHigh:(NSInteger)self.pixelSize.height
                bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        bitmap = [bitmap bitmapImageRepByRetaggingWithColorSpace:[NSColorSpace sRGBColorSpace]];

        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap]];
        [image drawInRect:NSMakeRect(0, 0, self.pixelSize.width, self.pixelSize.height)];
        [NSGraphicsContext restoreGraphicsState];

        [self finishWithData:[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] error:nil];
    }];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error
{
    [self finishWithData:nil error:error.localizedDescription];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error
{
    [self finishWithData:nil error:error.localizedDescription];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView
{
    [self finishWithData:nil error:@"The preview process stopped."];
}

@end


@interface MCPSnapshotRenderer ()
@property (strong) NSMutableSet * jobs;
@end

@implementation MCPSnapshotRenderer

- (instancetype)init
{
    self = [super init];
    if (self)
    {
        _jobs = [NSMutableSet set];
    }
    return self;
}

// a length in CSS pixels, or 0 if absent or relative (percent, em)
+ (CGFloat)pixelsForLength:(NSString *)length
{
    if (length.length == 0)
    {
        return 0;
    }
    NSScanner * scanner = [NSScanner scannerWithString:length];
    double value = 0;
    if (![scanner scanDouble:&value])
    {
        return 0;
    }
    NSString * unit = [[length substringFromIndex:scanner.scanLocation]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    NSDictionary * factors = @{@"": @1, @"px": @1, @"pt": @(96.0 / 72.0), @"pc": @16,
            @"in": @96, @"cm": @(96.0 / 2.54), @"mm": @(96.0 / 25.4)};
    return value * [factors[unit] doubleValue];
}

+ (NSSize)viewBoxSizeForRootElement:(NSXMLElement *)rootElement
{
    NSString * viewBox = [rootElement attributeForName:@"viewBox"].stringValue;
    NSMutableArray * parts = [[viewBox componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@" ,\t\n\r"]] mutableCopy];
    [parts removeObject:@""];
    return (parts.count == 4) ? NSMakeSize([parts[2] doubleValue], [parts[3] doubleValue]) : NSZeroSize;
}

+ (NSSize)canvasSizeForRootElement:(NSXMLElement *)rootElement
{
    CGFloat width = [self pixelsForLength:[rootElement attributeForName:@"width"].stringValue];
    CGFloat height = [self pixelsForLength:[rootElement attributeForName:@"height"].stringValue];
    NSSize viewBox = [self viewBoxSizeForRootElement:rootElement];

    if (width <= 0)
    {
        width = viewBox.width > 0 ? viewBox.width : 640;
    }
    if (height <= 0)
    {
        height = viewBox.height > 0 ? viewBox.height : 480;
    }
    return NSMakeSize(width, height);
}

- (void)setValue:(NSString *)value forAttributeName:(NSString *)name element:(NSXMLElement *)element
{
    [element removeAttributeForName:name];
    [element addAttribute:[NSXMLNode attributeWithName:name stringValue:value]];
}

- (void)renderSVGString:(NSString *)svgString maxDimension:(NSInteger)maxDimension
        completion:(MCPSnapshotCompletion)completion
{
    NSError * error = nil;
    NSXMLDocument * document = [[NSXMLDocument alloc] initWithXMLString:svgString
            options:NSXMLNodePreserveCDATA error:&error];
    NSXMLElement * root = document.rootElement;

    if (![root.localName isEqualToString:@"svg"])
    {
        completion(nil, NSZeroSize, @"Only documents with an svg root element can be previewed.");
        return;
    }

    NSSize canvas = [MCPSnapshotRenderer canvasSizeForRootElement:root];
    CGFloat scale = maxDimension / MAX(canvas.width, canvas.height);
    NSSize size = NSMakeSize(MAX(1, round(canvas.width * scale)), MAX(1, round(canvas.height * scale)));

    // without a viewBox, changing width and height would crop instead of scale
    if ([root attributeForName:@"viewBox"] == nil)
    {
        [self setValue:[NSString stringWithFormat:@"0 0 %g %g", canvas.width, canvas.height]
                forAttributeName:@"viewBox" element:root];
    }
    [self setValue:[NSString stringWithFormat:@"%.0f", size.width] forAttributeName:@"width" element:root];
    [self setValue:[NSString stringWithFormat:@"%.0f", size.height] forAttributeName:@"height" element:root];

    NSString * html = [NSString stringWithFormat:
            @"<!DOCTYPE html><meta charset=\"utf-8\">"
            @"<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src data:; style-src 'unsafe-inline'\">"
            @"<body style=\"margin:0;background:white\">"
            @"<img style=\"display:block\" width=\"%.0f\" height=\"%.0f\" src=\"data:image/svg+xml;base64,%@\">",
            size.width, size.height, [document.XMLData base64EncodedStringWithOptions:0]];

    WKWebViewConfiguration * configuration = [[WKWebViewConfiguration alloc] init];
    configuration.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
    if (@available(macOS 11.0, *))
    {
        configuration.defaultWebpagePreferences.allowsContentJavaScript = NO;
    }

    MCPSnapshotJob * job = [[MCPSnapshotJob alloc] init];
    job.pixelSize = size;
    job.completion = completion;

    NSRect frame = NSMakeRect(0, 0, size.width, size.height);
    job.webView = [[WKWebView alloc] initWithFrame:frame configuration:configuration];
    job.webView.navigationDelegate = job;

    // a window that is never shown, so that the view has somewhere to draw
    job.window = [[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless
            backing:NSBackingStoreBuffered defer:NO];
    job.window.releasedWhenClosed = NO;
    job.window.contentView = job.webView;

    [self.jobs addObject:job];
    __weak MCPSnapshotRenderer * weakSelf = self;
    __weak MCPSnapshotJob * weakJob = job;
    job.finished = ^{
        if (weakJob != nil)
        {
            [weakSelf.jobs removeObject:weakJob];
        }
    };

    [job.webView loadHTMLString:html baseURL:nil];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kRenderTimeout * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
        [weakJob finishWithData:nil error:@"Rendering the preview timed out."];
    });
}

@end
