//
//  MCPPreviewPanel.m
//  macSVG
//

#import "MCPPreviewPanel.h"

NSString * const MCPShowPreviewPanelKey = @"MCPShowPreviewPanel";

static const NSUInteger kMaxFrames = 18;
static const CGFloat kThumbnailWidth = 96.0;
static const CGFloat kThumbnailHeight = 54.0;

// one picture in the history
@interface MCPPreviewFrame : NSObject
@property (strong) NSImage * image;
@property (copy) NSString * label;      // short, under the thumbnail
@property (copy) NSString * caption;    // longer, under the large picture
@end

@implementation MCPPreviewFrame
@end


@interface MCPPreviewPanel ()
@property (strong) NSPanel * panel;
@property (strong) NSImageView * mainImageView;
@property (strong) NSTextField * captionField;
@property (strong) NSStackView * stripView;
@property (strong) NSScrollView * stripScrollView;
@property (strong) NSMutableArray * frames;
@property (assign) NSInteger selectedIndex;
@end


@implementation MCPPreviewPanel

+ (instancetype)sharedPanel
{
    static MCPPreviewPanel * shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[MCPPreviewPanel alloc] init];
    });
    return shared;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _frames = [NSMutableArray array];
        _selectedIndex = -1;
    }
    return self;
}

//==================================================================================
//	building the panel
//==================================================================================

- (void)buildPanelIfNeeded
{
    if (self.panel != nil)
    {
        return;
    }

    NSRect frame = NSMakeRect(0, 0, 540, 420);
    NSUInteger style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
            | NSWindowStyleMaskUtilityWindow | NSWindowStyleMaskNonactivatingPanel;
    NSPanel * panel = [[NSPanel alloc] initWithContentRect:frame styleMask:style
            backing:NSBackingStoreBuffered defer:NO];
    panel.title = @"Claude’s view";
    panel.floatingPanel = YES;
    panel.hidesOnDeactivate = NO;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.releasedWhenClosed = NO;
    panel.minSize = NSMakeSize(320, 260);
    [panel center];
    [panel setFrameAutosaveName:@"MCPPreviewPanel"];

    NSImageView * mainImageView = [[NSImageView alloc] initWithFrame:NSZeroRect];
    mainImageView.imageScaling = NSImageScaleProportionallyUpOrDown;
    mainImageView.imageFrameStyle = NSImageFrameGrayBezel;
    mainImageView.translatesAutoresizingMaskIntoConstraints = NO;
    [mainImageView setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    [mainImageView setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [mainImageView setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    [mainImageView setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationVertical];

    NSTextField * captionField = [NSTextField labelWithString:@"Waiting for an AI app to preview a drawing…"];
    captionField.font = [NSFont systemFontOfSize:11];
    captionField.textColor = [NSColor secondaryLabelColor];
    captionField.lineBreakMode = NSLineBreakByTruncatingTail;
    captionField.translatesAutoresizingMaskIntoConstraints = NO;

    NSStackView * stripView = [[NSStackView alloc] initWithFrame:NSZeroRect];
    stripView.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    stripView.spacing = 8;
    stripView.alignment = NSLayoutAttributeTop;
    stripView.translatesAutoresizingMaskIntoConstraints = NO;

    NSScrollView * stripScrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    stripScrollView.hasHorizontalScroller = YES;
    stripScrollView.hasVerticalScroller = NO;
    stripScrollView.drawsBackground = NO;
    stripScrollView.borderType = NSNoBorder;
    stripScrollView.translatesAutoresizingMaskIntoConstraints = NO;
    stripScrollView.documentView = stripView;

    NSView * content = panel.contentView;
    [content addSubview:mainImageView];
    [content addSubview:captionField];
    [content addSubview:stripScrollView];

    [NSLayoutConstraint activateConstraints:@[
        [mainImageView.topAnchor constraintEqualToAnchor:content.topAnchor constant:10],
        [mainImageView.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:10],
        [mainImageView.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-10],
        [captionField.topAnchor constraintEqualToAnchor:mainImageView.bottomAnchor constant:6],
        [captionField.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:12],
        [captionField.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-12],
        [stripScrollView.topAnchor constraintEqualToAnchor:captionField.bottomAnchor constant:6],
        [stripScrollView.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:10],
        [stripScrollView.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-10],
        [stripScrollView.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-8],
        [stripScrollView.heightAnchor constraintEqualToConstant:kThumbnailHeight + 40],
        [stripView.topAnchor constraintEqualToAnchor:stripScrollView.contentView.topAnchor],
        [stripView.leadingAnchor constraintEqualToAnchor:stripScrollView.contentView.leadingAnchor],
        [stripView.heightAnchor constraintEqualToAnchor:stripScrollView.contentView.heightAnchor]
    ]];

    self.panel = panel;
    self.mainImageView = mainImageView;
    self.captionField = captionField;
    self.stripView = stripView;
    self.stripScrollView = stripScrollView;
}

//==================================================================================
//	showing pictures
//==================================================================================

- (void)showPNGImages:(NSArray *)pngImages times:(NSArray *)times documentName:(NSString *)documentName
        pixelSize:(NSSize)pixelSize
{
    if ([[NSUserDefaults standardUserDefaults] boolForKey:MCPShowPreviewPanelKey] == NO || pngImages.count == 0)
    {
        return;
    }

    [self buildPanelIfNeeded];

    NSDateFormatter * formatter = [[NSDateFormatter alloc] init];
    formatter.timeStyle = NSDateFormatterMediumStyle;
    formatter.dateStyle = NSDateFormatterNoStyle;
    NSString * clock = [formatter stringFromDate:[NSDate date]];

    for (NSUInteger i = 0; i < pngImages.count; i++)
    {
        NSImage * image = [[NSImage alloc] initWithData:pngImages[i]];
        if (image == nil)
        {
            continue;
        }

        NSString * timeText = nil;
        if (times != nil && i < times.count)
        {
            timeText = [NSString stringWithFormat:@"%g s", [times[i] doubleValue]];
        }

        MCPPreviewFrame * frame = [[MCPPreviewFrame alloc] init];
        frame.image = image;
        frame.label = timeText ?: @"still";
        frame.caption = [NSString stringWithFormat:@"%@  ·  %@  ·  %.0f × %.0f pixels  ·  %@",
                documentName.length ? documentName : @"Untitled",
                timeText ? [@"at " stringByAppendingString:timeText] : @"time 0",
                pixelSize.width, pixelSize.height, clock];
        [self.frames addObject:frame];
    }

    while (self.frames.count > kMaxFrames)
    {
        [self.frames removeObjectAtIndex:0];
    }

    self.selectedIndex = (NSInteger)self.frames.count - 1;
    [self refreshStrip];
    [self refreshLargePicture];

    // in front, without taking the keyboard from the AI app's window or macSVG
    [self.panel orderFrontRegardless];
}

- (void)refreshLargePicture
{
    if (self.selectedIndex < 0 || self.selectedIndex >= (NSInteger)self.frames.count)
    {
        self.mainImageView.image = nil;
        return;
    }
    MCPPreviewFrame * frame = self.frames[self.selectedIndex];
    self.mainImageView.image = frame.image;
    self.captionField.stringValue = frame.caption;
}

- (void)refreshStrip
{
    for (NSView * old in [self.stripView.arrangedSubviews copy])
    {
        [self.stripView removeArrangedSubview:old];
        [old removeFromSuperview];
    }

    for (NSUInteger i = 0; i < self.frames.count; i++)
    {
        MCPPreviewFrame * frame = self.frames[i];

        NSButton * button = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, kThumbnailWidth, kThumbnailHeight + 22)];
        button.bordered = NO;
        button.imagePosition = NSImageAbove;
        button.imageScaling = NSImageScaleProportionallyDown;
        button.image = frame.image;
        button.title = frame.label;
        button.font = [NSFont systemFontOfSize:10];
        button.tag = (NSInteger)i;
        button.target = self;
        button.action = @selector(selectFrame:);
        button.wantsLayer = YES;
        button.layer.cornerRadius = 4;
        button.layer.borderWidth = ((NSInteger)i == self.selectedIndex) ? 2 : 0;
        button.layer.borderColor = [NSColor controlAccentColor].CGColor;
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [button.widthAnchor constraintEqualToConstant:kThumbnailWidth].active = YES;
        [button.heightAnchor constraintEqualToConstant:kThumbnailHeight + 22].active = YES;
        [self.stripView addArrangedSubview:button];
    }

    // newest picture in view
    [self.stripView layoutSubtreeIfNeeded];
    NSRect last = self.stripView.arrangedSubviews.lastObject.frame;
    [self.stripView scrollRectToVisible:last];
}

- (void)selectFrame:(NSButton *)sender
{
    self.selectedIndex = sender.tag;
    for (NSButton * button in self.stripView.arrangedSubviews)
    {
        button.layer.borderWidth = (button.tag == self.selectedIndex) ? 2 : 0;
    }
    [self refreshLargePicture];
}

- (void)closeAndForget
{
    [self.panel orderOut:nil];
    [self.frames removeAllObjects];
    self.selectedIndex = -1;
    if (self.panel != nil)
    {
        [self refreshStrip];
        self.mainImageView.image = nil;
        self.captionField.stringValue = @"Waiting for an AI app to preview a drawing…";
    }
}

@end
