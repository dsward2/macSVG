//
//  JSUtilityExamplesView.m
//  macSVG
//

#import "JSUtilityExamplesView.h"
#import "JSUtilityRunner.h"
#import <WebKit/WebKit.h>

static NSString * emptyPage(void);

@interface JSUtilityExamplesView () <WebUIDelegate, WebFrameLoadDelegate>

@property (strong) WebView * webView;
@property (copy) NSString * shownSource;                        // the utility whose examples are shown or on their way
@property (strong) id running;
@property (copy) NSString * body;                               // what the page shows
@property (assign) BOOL pageIsLoaded;
@property (strong) NSCache<NSString *, NSString *> * pages;     // the finished pages, without what is around them, by the source of the utility

@end

@implementation JSUtilityExamplesView

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        NSBox * border = [[NSBox alloc] initWithFrame:self.bounds];
        border.boxType = NSBoxCustom;
        border.titlePosition = NSNoTitle;
        border.borderColor = [NSColor separatorColor];
        border.contentViewMargins = NSZeroSize;
        border.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [self addSubview:border];

        // the pictures are images in the page, in which scripts never run, and the page itself has none
        self.webView = [[WebView alloc] initWithFrame:NSInsetRect(self.bounds, 1, 1)];
        self.webView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        WebPreferences * preferences = [[WebPreferences alloc] initWithIdentifier:@"JSUtilityExamples"];
        preferences.javaScriptEnabled = NO;
        preferences.plugInsEnabled = NO;
        self.webView.preferences = preferences;
        self.webView.UIDelegate = self;
        self.webView.frameLoadDelegate = self;
        self.webView.accessibilityLabel = @"Examples";
        [self addSubview:self.webView];

        self.pages = [[NSCache alloc] init];
        self.pages.countLimit = 12;

        // loaded once; after that only its body changes, because one load soon after another can get lost
        [self.webView.mainFrame loadHTMLString:emptyPage() baseURL:nil];
    }
    return self;
}

- (void)dealloc
{
    [JSUtilityRunner stopExamples:self.running];
    self.webView.UIDelegate = nil;
    self.webView.frameLoadDelegate = nil;
    [self.webView stopLoading:nil];
}

- (NSArray *)webView:(WebView *)sender contextMenuItemsForElement:(NSDictionary *)element
        defaultMenuItems:(NSArray *)defaultMenuItems
{
    return @[];     // Reload would empty the page
}

#pragma mark - page

static NSString * escaped(NSString * text)
{
    text = [text stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    text = [text stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    text = [text stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    return [text stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
}

static NSString * emptyPage(void)
{
    return
        @"<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>\n"
        @":root { --page: #f4f4f5; --card: #ffffff; --line: #d9d9dc; --text: #1d1d1f; --quiet: #62626a; --bad: #b3261e; }\n"
        @"@media (prefers-color-scheme: dark) {\n"
        @"  :root { --page: #1e1e20; --card: #2b2b2e; --line: #434348; --text: #ececee; --quiet: #a5a5ad; --bad: #ff8a80; } }\n"
        @"* { box-sizing: border-box; }\n"
        @"body { margin: 0; padding: 12px; background: var(--page); color: var(--text); font: 12px/1.4 -apple-system, sans-serif;\n"
        @"  -webkit-user-select: none; }\n"
        @"#cards { display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 12px; align-items: start; }\n"
        @".card { background: var(--card); border: 1px solid var(--line); border-radius: 8px; padding: 10px; min-width: 0; }\n"
        @".pair { grid-column: 1 / -1; }\n"
        @".pictures { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); gap: 10px; }\n"
        @"h2 { font-size: 13px; margin: 0 0 8px; }\n"
        @".frame { display: flex; align-items: center; justify-content: center; background: var(--page); border: 1px solid var(--line);\n"
        @"  overflow: hidden; }\n"
        @".frame img { display: block; background: #ffffff; }\n"
        @".name { color: var(--quiet); margin: 0 0 3px; }\n"
        @"p { margin: 8px 0 0; overflow-wrap: break-word; }\n"
        @".settings { color: var(--quiet); }\n"
        @".problem { color: var(--bad); }\n"
        @".note { color: var(--quiet); margin: 0 0 12px; }\n"
        @"pre { margin: 0; padding: 8px; background: var(--page); border: 1px solid var(--line); font: 11px/1.45 ui-monospace, Menlo, monospace;\n"
        @"  white-space: pre-wrap; overflow-wrap: anywhere; -webkit-user-select: text; }\n"
        @"</style></head><body></body></html>";
}

// Before and after are drawn at the same scale, so that a change of size shows.
static NSString * pictureFrame(NSDictionary * picture, NSSize largest)
{
    NSString * data = [[picture[@"svg"] dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
    return [NSString stringWithFormat:
        @"<div class=\"frame\" style=\"aspect-ratio: %.6g / %.6g\"><img alt=\"\" style=\"width: %.4f%%\" "
        @"src=\"data:image/svg+xml;base64,%@\"></div>",
        largest.width, largest.height, 100.0 * [picture[@"width"] doubleValue] / largest.width, data];
}

static NSString * cardOfExample(NSDictionary * example)
{
    NSDictionary * before = example[@"before"];
    NSDictionary * after = example[@"after"];
    NSMutableString * card = [NSMutableString stringWithFormat:@"<section class=\"card%@\"><h2>%@</h2>",
            (before != nil) ? @" pair" : @"", escaped(example[@"title"])];
    if (after != nil)
    {
        NSSize largest = NSMakeSize(MAX([before[@"width"] doubleValue], [after[@"width"] doubleValue]),
                MAX([before[@"height"] doubleValue], [after[@"height"] doubleValue]));
        BOOL sizeChanges = (before != nil) && ([before[@"width"] isEqual:after[@"width"]] == NO ||
                [before[@"height"] isEqual:after[@"height"]] == NO);
        [card appendString:(before != nil) ? @"<div class=\"pictures\">" : @"<div>"];
        for (NSDictionary * picture in (before != nil) ? @[before, after] : @[after])
        {
            [card appendString:@"<div>"];
            if (before != nil)
            {
                NSString * size = sizeChanges ? [NSString stringWithFormat:@", %.6g × %.6g", [picture[@"width"] doubleValue],
                        [picture[@"height"] doubleValue]] : @"";
                [card appendFormat:@"<div class=\"name\">%@%@</div>", (picture == before) ? @"Before" : @"After", size];
            }
            if ([example[@"showsCode"] boolValue])
            {
                [card appendFormat:@"<pre>%@</pre>", escaped(picture[@"code"])];
            }
            else
            {
                [card appendString:pictureFrame(picture, largest)];
            }
            [card appendString:@"</div>"];
        }
        [card appendString:@"</div>"];
    }
    [card appendFormat:@"<p class=\"settings\">%@</p>", escaped(example[@"settings"])];
    if ([example[@"message"] length] > 0)
    {
        [card appendFormat:@"<p>%@</p>", escaped(example[@"message"])];
    }
    if ([example[@"problem"] length] > 0)
    {
        [card appendFormat:@"<p class=\"problem\">%@</p>", escaped(example[@"problem"])];
    }
    [card appendString:@"</section>"];
    return card;
}

#pragma mark - showing

- (void)showBody:(NSString *)body
{
    self.body = body;
    DOMDocument * document = self.webView.mainFrameDocument;
    if (self.pageIsLoaded && [document isKindOfClass:[DOMHTMLDocument class]])
    {
        ((DOMHTMLDocument *)document).body.innerHTML = body;
        ((DOMHTMLDocument *)document).body.scrollTop = 0;
        [self.webView.mainFrame.frameView.documentView scrollPoint:NSZeroPoint];
    }
}

- (void)webView:(WebView *)sender didFinishLoadForFrame:(WebFrame *)frame
{
    if (frame == sender.mainFrame)
    {
        self.pageIsLoaded = YES;
        [self showBody:self.body ?: @""];
    }
}

- (void)showExamplesOfUtility:(NSDictionary *)utility
{
    NSString * source = utility[@"source"] ?: @"";
    if ([source isEqualToString:self.shownSource])
    {
        return;
    }
    [JSUtilityRunner stopExamples:self.running];
    self.running = nil;
    self.shownSource = source;

    NSString * page = [self.pages objectForKey:source];
    if (page != nil)
    {
        [self showBody:page];
        return;
    }
    [self showBody:@"<p class=\"note\">Making the examples…</p>"];

    BOOL hasOwn = [utility[@"examples"] isKindOfClass:[NSArray class]] && [utility[@"examples"] count] > 0;
    __weak typeof(self) weakSelf = self;
    self.running = [JSUtilityRunner makeExamplesOfUtility:utility completion:^(NSArray<NSDictionary *> * examples) {
        typeof(self) view = weakSelf;
        if (view == nil || [view.shownSource isEqualToString:source] == NO)
        {
            return;
        }
        view.running = nil;
        NSMutableString * body = [NSMutableString string];
        if (hasOwn == NO)
        {
            [body appendString:@"<p class=\"note\">This utility has no examples of its own, so here it is with its default "
                    @"settings. To add some, put an examples list in its source.</p>"];
        }
        [body appendString:@"<div id=\"cards\">"];
        for (NSDictionary * example in examples)
        {
            [body appendString:cardOfExample(example)];
        }
        [body appendString:@"</div>"];
        [view.pages setObject:body forKey:source];
        [view showBody:body];
    }];
}

- (void)showText:(NSString *)text
{
    [self clear];
    [self showBody:[NSString stringWithFormat:@"<p class=\"note\">%@</p>", escaped(text)]];
}

- (void)clear
{
    [JSUtilityRunner stopExamples:self.running];
    self.running = nil;
    self.shownSource = nil;
    [self showBody:@""];
}

@end
