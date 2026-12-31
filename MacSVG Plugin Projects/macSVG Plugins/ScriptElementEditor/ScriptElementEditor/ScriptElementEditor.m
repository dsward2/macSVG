//
//  ScriptElementEditor.m
//  ScriptElementEditor
//
//  Created by Douglas Ward and Claude on 12/18/26.
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "ScriptElementEditor.h"
#import <CommonCrypto/CommonDigest.h>
#import <objc/message.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// A view whose origin is at the top left, so the panel can be laid out from the top.
@interface ScriptEditorFlippedView : NSView
@property (copy) void (^widthChangedBlock)(void);
@end

@implementation ScriptEditorFlippedView
- (BOOL)isFlipped
{
    return YES;
}

- (void)setFrameSize:(NSSize)newSize
{
    CGFloat oldWidth = self.frame.size.width;
    [super setFrameSize:newSize];

    if ((oldWidth != newSize.width) && (self.widthChangedBlock != NULL))
    {
        self.widthChangedBlock();
    }
}
@end

// Line numbers beside a text view, drawn in a ruler.
@interface ScriptLineNumberRulerView : NSRulerView
@end

@implementation ScriptLineNumberRulerView

- (instancetype)initWithScrollView:(NSScrollView *)scrollView textView:(NSTextView *)textView
{
    self = [super initWithScrollView:scrollView orientation:NSVerticalRuler];
    if (self != NULL)
    {
        self.clientView = textView;
        self.ruleThickness = 36.0;

        scrollView.contentView.postsBoundsChangedNotifications = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(contentChanged:)
                name:NSViewBoundsDidChangeNotification object:scrollView.contentView];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(contentChanged:)
                name:NSTextDidChangeNotification object:textView];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(contentChanged:)
                name:NSTextViewDidChangeSelectionNotification object:textView];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)contentChanged:(NSNotification *)notification
{
    NSTextView * textView = (NSTextView *)self.clientView;
    NSUInteger lineCount = 1;
    NSString * text = textView.string;
    NSUInteger index = 0;
    while (index < text.length)
    {
        NSRange found = [text rangeOfString:@"\n" options:0 range:NSMakeRange(index, text.length - index)];
        if (found.location == NSNotFound)
        {
            break;
        }
        lineCount++;
        index = NSMaxRange(found);
    }

    CGFloat digits = [[NSString stringWithFormat:@"%lu", (unsigned long)lineCount] length];
    CGFloat thickness = MAX(32.0, digits * 8.0 + 18.0);
    if (thickness != self.ruleThickness)
    {
        self.ruleThickness = thickness;
    }
    [self setNeedsDisplay:YES];
}

- (void)drawHashMarksAndLabelsInRect:(NSRect)rect
{
    NSTextView * textView = (NSTextView *)self.clientView;
    NSLayoutManager * layoutManager = textView.layoutManager;
    NSString * text = textView.string;

    [[NSColor colorWithWhite:0.5 alpha:0.08] setFill];
    NSRectFill(self.bounds);
    [[NSColor separatorColor] setFill];
    NSRectFill(NSMakeRect(NSMaxX(self.bounds) - 1.0, NSMinY(self.bounds), 1.0, NSHeight(self.bounds)));

    NSDictionary * attributes = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [NSColor secondaryLabelColor]
    };

    NSRange selection = textView.selectedRange;
    NSUInteger selectedLineStart = [text lineRangeForRange:NSMakeRange(MIN(selection.location, text.length), 0)].location;

    NSRect visibleRect = self.scrollView.contentView.bounds;
    NSPoint containerOrigin = textView.textContainerOrigin;
    NSRange glyphRange = [layoutManager glyphRangeForBoundingRect:visibleRect inTextContainer:textView.textContainer];
    NSRange charRange = [layoutManager characterRangeForGlyphRange:glyphRange actualGlyphRange:NULL];

    // number of the first visible line
    NSUInteger lineNumber = 1;
    NSUInteger firstLineStart = [text lineRangeForRange:NSMakeRange(MIN(charRange.location, text.length), 0)].location;
    NSUInteger scan = 0;
    while (scan < firstLineStart)
    {
        NSRange found = [text rangeOfString:@"\n" options:0 range:NSMakeRange(scan, firstLineStart - scan)];
        if (found.location == NSNotFound)
        {
            break;
        }
        lineNumber++;
        scan = NSMaxRange(found);
    }

    NSUInteger index = firstLineStart;

    while (index < text.length)
    {
        NSRange lineRange = [text lineRangeForRange:NSMakeRange(index, 0)];
        NSUInteger glyphIndex = [layoutManager glyphIndexForCharacterAtIndex:index];
        NSRect fragmentRect = [layoutManager lineFragmentRectForGlyphAtIndex:glyphIndex effectiveRange:NULL];
        [self drawNumber:lineNumber atFragmentRect:fragmentRect origin:containerOrigin attributes:attributes
                highlighted:(index == selectedLineStart)];

        index = NSMaxRange(lineRange);
        lineNumber++;

        if (index > NSMaxRange(charRange))
        {
            break;
        }
    }

    // the empty last line after a final newline
    if ((index >= text.length) && ((text.length == 0) || ([text characterAtIndex:text.length - 1] == '\n')))
    {
        NSRect extraRect = layoutManager.extraLineFragmentRect;
        if (NSIsEmptyRect(extraRect) == NO)
        {
            [self drawNumber:lineNumber atFragmentRect:extraRect origin:containerOrigin attributes:attributes
                    highlighted:(selectedLineStart >= text.length)];
        }
    }
}

- (void)drawNumber:(NSUInteger)number atFragmentRect:(NSRect)fragmentRect origin:(NSPoint)origin
        attributes:(NSDictionary *)attributes highlighted:(BOOL)highlighted
{
    NSString * label = [NSString stringWithFormat:@"%lu", (unsigned long)number];
    NSPoint point = [self convertPoint:NSMakePoint(0, fragmentRect.origin.y + origin.y) fromView:self.clientView];
    NSSize size = [label sizeWithAttributes:attributes];

    NSDictionary * drawAttributes = attributes;
    if (highlighted)
    {
        drawAttributes = @{NSFontAttributeName: attributes[NSFontAttributeName],
                NSForegroundColorAttributeName: [NSColor labelColor]};
    }

    [label drawAtPoint:NSMakePoint(NSMaxX(self.bounds) - size.width - 6.0,
            point.y + (fragmentRect.size.height - size.height) / 2.0) withAttributes:drawAttributes];
}

@end

// The text view of the separate editor window: passes editor shortcuts to its owner.
@interface ScriptCodeTextView : NSTextView
@property (weak) id commandOwner;
@end

@implementation ScriptCodeTextView

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
    NSEventModifierFlags flags = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;

    if ((flags == (NSEventModifierFlagCommand | NSEventModifierFlagShift)) && (self.window.firstResponder == self)
            && [event.charactersIgnoringModifiers.lowercaseString isEqualToString:@"z"])
    {
        [self.undoManager redo];
        return YES;
    }

    if ((flags == NSEventModifierFlagCommand) && (self.window.firstResponder == self))
    {
        NSString * key = event.charactersIgnoringModifiers;

        // The document window turns the Edit menu's Cut and Copy into element commands
        // that ignore this window, so the standard editing keys are handled here.
        if ([key isEqualToString:@"x"] && (self.selectedRange.length > 0))
        {
            [self cut:self];
            return YES;
        }
        if ([key isEqualToString:@"c"] && (self.selectedRange.length > 0))
        {
            [self copy:self];
            return YES;
        }
        if ([key isEqualToString:@"v"])
        {
            [self paste:self];
            return YES;
        }
        if ([key isEqualToString:@"z"])
        {
            [self.undoManager undo];
            return YES;
        }

        if ([key isEqualToString:@"/"])
        {
            [self.commandOwner performSelector:@selector(toggleCommentAction:) withObject:self];
            return YES;
        }
        if ([key isEqualToString:@"]"])
        {
            [self.commandOwner performSelector:@selector(indentSelectionAction:) withObject:self];
            return YES;
        }
        if ([key isEqualToString:@"["])
        {
            [self.commandOwner performSelector:@selector(outdentSelectionAction:) withObject:self];
            return YES;
        }
        if ([key isEqualToString:@"l"])
        {
            [self.commandOwner performSelector:@selector(goToLineAction:) withObject:self];
            return YES;
        }
    }

    return [super performKeyEquivalent:event];
}

@end

static NSString * const kEditorWindowFontSizeKey = @"ScriptElementEditorWindowFontSize";
static NSString * const kEditorWindowWrapKey = @"ScriptElementEditorWindowWrap";
static NSString * const kEditorIndentUnit = @"  ";

static NSString * const kOtherURLTitle = @"Other URL…";
static NSString * const kEmbedMarkerPrefix = @"/* macSVG embedded library: ";

// Lines the Function constructor adds before the code in the engine's line count.
#define SYNTAX_CHECK_LINE_OFFSET 2

@implementation ScriptElementEditor

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"Script Element Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"script"] == YES)
    {
        result = self.pluginName;
    }

    return result;
}

//==================================================================================
//	isEditorForElement:elementName:attribute:
//==================================================================================

- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName attribute:(NSString *)attributeName
{
    return NULL;    // works for no attributes
}

//==================================================================================
//	editorPriority:context:
//==================================================================================

- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context
{
    return 50;      // above the generic Element Info editor
}

//==================================================================================
//	knownLibraries
//==================================================================================

// Pinned versions served by the jsDelivr CDN.  "global" is the name the library
// defines in the page, used to check that it loaded.  Newest version first.

- (NSArray *)knownLibraries
{
    if (_knownLibraries == NULL)
    {
        _knownLibraries = @[
            @{@"name": @"SVG.js", @"global": @"SVG",
                @"template": @"https://cdn.jsdelivr.net/npm/@svgdotjs/svg.js@%@/dist/svg.min.js",
                @"versions": @[@"3.2.4", @"3.2.0"],
                @"sha256": @{@"3.2.4": @"5c7085c694811f1c6382d2a83959a1638818112ebca6ae6c1c260661aea05ffc", @"3.2.0": @"0490b8cf4b27f75ceddf1ae462d1142eb3b86f9600e7251175b905c6d1c9057c"},
                @"bytes": @{@"3.2.4": @79539, @"3.2.0": @78567}},
            @{@"name": @"D3", @"global": @"d3",
                @"template": @"https://cdn.jsdelivr.net/npm/d3@%@/dist/d3.min.js",
                @"versions": @[@"7.9.0", @"7.8.5"],
                @"sha256": @{@"7.9.0": @"f2094bbf6141b359722c4fe454eb6c4b0f0e42cc10cc7af921fc158fceb86539", @"7.8.5": @"d6b03aefc9f6c44c7bc78713679c78c295028fa914319119e5cc4b4954855b1c"},
                @"bytes": @{@"7.9.0": @279706, @"7.8.5": @279633}},
            @{@"name": @"GSAP", @"global": @"gsap",
                @"template": @"https://cdn.jsdelivr.net/npm/gsap@%@/dist/gsap.min.js",
                @"versions": @[@"3.12.5", @"3.12.2"],
                @"sha256": @{@"3.12.5": @"28033e449a31ebcc396e5be8b13b63152bf03094288fb5867034321927bce087", @"3.12.2": @"efc85c7eb141819717cda0033484a84b1c890d13b02e355a2fec79d424b20e7a"},
                @"bytes": @{@"3.12.5": @72214, @"3.12.2": @71520}},
            @{@"name": @"Anime.js", @"global": @"anime",
                @"template": @"https://cdn.jsdelivr.net/npm/animejs@%@/lib/anime.min.js",
                @"versions": @[@"3.2.2", @"3.2.1"],
                @"sha256": @{@"3.2.2": @"b5ce1be3c3f530f192e0f2571d1942846096d66119cbada34bfdc912c4873f35", @"3.2.1": @"5cbda29ea5096ac9404c59c77493a2f467d0eb4a27f16c750b61fc0d888dd716"},
                @"bytes": @{@"3.2.2": @17384, @"3.2.1": @17741}},
            @{@"name": @"Snap.svg", @"global": @"Snap",
                @"template": @"https://cdn.jsdelivr.net/npm/snapsvg@%@/dist/snap.svg-min.js",
                @"versions": @[@"0.5.1"],
                @"sha256": @{@"0.5.1": @"a08f9e973fac226fa3a67f05fea12ca4aa0abde4dce6e29e14734d55ec5ee9df"},
                @"bytes": @{@"0.5.1": @82374}}
        ];
    }
    return _knownLibraries;
}

//==================================================================================
//	libraryNamed:
//==================================================================================

- (NSDictionary *)libraryNamed:(NSString *)name
{
    for (NSDictionary * library in self.knownLibraries)
    {
        if ([library[@"name"] isEqualToString:name])
        {
            return library;
        }
    }
    return NULL;
}

//==================================================================================
//	urlForLibrary:version:
//==================================================================================

- (NSString *)urlForLibrary:(NSDictionary *)library version:(NSString *)version
{
    return [NSString stringWithFormat:library[@"template"], version];
}

//==================================================================================
//	libraryMatchingURL:version:
//==================================================================================

// Finds the known library and version whose URL is exactly the given URL.

- (NSDictionary *)libraryMatchingURL:(NSString *)url version:(NSString **)versionOut
{
    for (NSDictionary * library in self.knownLibraries)
    {
        for (NSString * version in library[@"versions"])
        {
            if ([[self urlForLibrary:library version:version] isEqualToString:url])
            {
                if (versionOut != NULL)
                {
                    *versionOut = version;
                }
                return library;
            }
        }
    }
    return NULL;
}

//==================================================================================
//	makeLabelWithString:fontSize:color:frame:
//==================================================================================

- (NSTextField *)makeLabelWithString:(NSString *)string fontSize:(CGFloat)fontSize color:(NSColor *)color frame:(NSRect)frame
{
    NSTextField * label = [[NSTextField alloc] initWithFrame:frame];
    label.stringValue = string;
    label.editable = NO;
    label.selectable = YES;
    label.bordered = NO;
    label.drawsBackground = NO;
    label.font = [NSFont systemFontOfSize:fontSize];
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.usesSingleLineMode = NO;
    label.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    return label;
}

//==================================================================================
//	makeButtonWithTitle:action:frame:
//==================================================================================

- (NSButton *)makeButtonWithTitle:(NSString *)title action:(SEL)action frame:(NSRect)frame
{
    NSButton * button = [[NSButton alloc] initWithFrame:frame];
    button.title = title;
    button.bezelStyle = NSBezelStyleRounded;
    button.controlSize = NSControlSizeSmall;
    button.font = [NSFont systemFontOfSize:11];
    button.target = self;
    button.action = action;
    button.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    return button;
}

//==================================================================================
//	makePopUpWithFrame:action:
//==================================================================================

- (NSPopUpButton *)makePopUpWithFrame:(NSRect)frame action:(SEL)action
{
    NSPopUpButton * popUp = [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO];
    popUp.controlSize = NSControlSizeSmall;
    popUp.font = [NSFont systemFontOfSize:11];
    popUp.target = self;
    popUp.action = action;
    popUp.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    return popUp;
}

//==================================================================================
//	buildLibraryViewWithFrame:
//==================================================================================

- (NSView *)buildLibraryViewWithFrame:(NSRect)frame
{
    NSView * view = [[ScriptEditorFlippedView alloc] initWithFrame:frame];
    view.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;

    CGFloat width = frame.size.width;
    CGFloat labelWidth = 52.0;
    CGFloat fieldX = labelWidth + 4.0;
    CGFloat fieldWidth = width - fieldX;
    CGFloat y = 0.0;

    NSTextField * libraryLabel = [self makeLabelWithString:@"Library" fontSize:11 color:[NSColor labelColor]
            frame:NSMakeRect(0, y + 3, labelWidth, 16)];
    libraryLabel.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [view addSubview:libraryLabel];

    self.libraryPopUp = [self makePopUpWithFrame:NSMakeRect(fieldX, y, fieldWidth, 22) action:@selector(libraryPopUpAction:)];
    for (NSDictionary * library in self.knownLibraries)
    {
        [self.libraryPopUp addItemWithTitle:library[@"name"]];
    }
    [self.libraryPopUp addItemWithTitle:kOtherURLTitle];
    [view addSubview:self.libraryPopUp];
    y += 28.0;

    NSTextField * versionLabel = [self makeLabelWithString:@"Version" fontSize:11 color:[NSColor labelColor]
            frame:NSMakeRect(0, y + 3, labelWidth, 16)];
    versionLabel.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [view addSubview:versionLabel];

    self.versionPopUp = [self makePopUpWithFrame:NSMakeRect(fieldX, y, fieldWidth, 22) action:@selector(versionPopUpAction:)];
    [view addSubview:self.versionPopUp];
    y += 28.0;

    NSTextField * urlLabel = [self makeLabelWithString:@"URL" fontSize:11 color:[NSColor labelColor]
            frame:NSMakeRect(0, y + 1, labelWidth, 16)];
    urlLabel.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [view addSubview:urlLabel];

    NSTextField * urlField = [[NSTextField alloc] initWithFrame:NSMakeRect(fieldX, y, fieldWidth, 70)];
    urlField.font = [NSFont fontWithName:@"Menlo" size:10] ?: [NSFont userFixedPitchFontOfSize:10];
    urlField.lineBreakMode = NSLineBreakByCharWrapping;
    urlField.usesSingleLineMode = NO;
    urlField.cell.wraps = YES;
    urlField.cell.scrollable = NO;
    urlField.delegate = self;
    urlField.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    self.urlTextField = urlField;
    [view addSubview:urlField];
    y += 78.0;

    NSButton * embedCheckBox = [NSButton checkboxWithTitle:@"Embed a copy in this file (works offline)"
            target:self action:@selector(embedCheckBoxAction:)];
    embedCheckBox.controlSize = NSControlSizeSmall;
    embedCheckBox.font = [NSFont systemFontOfSize:11];
    embedCheckBox.frame = NSMakeRect(0, y, width, 18);
    embedCheckBox.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    self.embedCheckBox = embedCheckBox;
    [view addSubview:embedCheckBox];
    y += 20.0;

    self.embedSizeTextField = [self makeLabelWithString:@"" fontSize:10 color:[NSColor secondaryLabelColor]
            frame:NSMakeRect(18, y, width - 18, 28)];
    [view addSubview:self.embedSizeTextField];
    y += 32.0;

    self.checkButton = [self makeButtonWithTitle:@"Check Loaded" action:@selector(checkLoadedAction:)
            frame:NSMakeRect(fieldX, y, 100, 22)];
    [view addSubview:self.checkButton];
    y += 28.0;

    self.checkTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor secondaryLabelColor]
            frame:NSMakeRect(0, y, width, 44)];
    [view addSubview:self.checkTextField];

    return view;
}

//==================================================================================
//	buildPluginViewWithWidth:
//==================================================================================

- (void)buildPluginViewWithWidth:(CGFloat)width
{
    if (width < 200.0)
    {
        width = 200.0;
    }

    CGFloat margin = 8.0;
    CGFloat contentWidth = width - (margin * 2.0);
    CGFloat y = 8.0;

    ScriptEditorFlippedView * containerView = [[ScriptEditorFlippedView alloc] initWithFrame:NSMakeRect(0, 0, width, 580)];
    containerView.autoresizingMask = NSViewWidthSizable;

    // lay the controls out again when the panel is resized, so side-by-side menus do not overlap
    __weak ScriptElementEditor * weakSelf = self;
    containerView.widthChangedBlock = ^{ [weakSelf layoutPanel]; };

    // mode: inline code or library link
    NSSegmentedControl * modeControl = [NSSegmentedControl segmentedControlWithLabels:@[@"Inline code", @"Library link"]
            trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(modeAction:)];
    modeControl.controlSize = NSControlSizeSmall;
    modeControl.frame = NSMakeRect(margin, y, contentWidth, 22);
    modeControl.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    modeControl.selectedSegment = 0;
    self.modeControl = modeControl;
    [containerView addSubview:modeControl];
    y += 30.0;

    self.infoTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor labelColor]
            frame:NSMakeRect(margin, y, contentWidth, 30)];
    [containerView addSubview:self.infoTextField];
    y += 34.0;

    // buttons
    self.applyButton = [self makeButtonWithTitle:@"Apply" action:@selector(applyAction:)
            frame:NSMakeRect(margin, y, 60, 22)];
    [containerView addSubview:self.applyButton];

    self.revertButton = [self makeButtonWithTitle:@"Revert" action:@selector(revertAction:)
            frame:NSMakeRect(margin + 66, y, 60, 22)];
    [containerView addSubview:self.revertButton];

    self.runAgainButton = [self makeButtonWithTitle:@"Run Again" action:@selector(runAgainAction:)
            frame:NSMakeRect(margin + 132, y, 80, 22)];
    [containerView addSubview:self.runAgainButton];
    y += 30.0;

    self.openWindowButton = [self makeButtonWithTitle:@"Open in JavaScript Editor Window" action:@selector(openEditorWindowAction:)
            frame:NSMakeRect(margin, y, 220, 22)];
    [containerView addSubview:self.openWindowButton];
    y += 28.0;

    self.javaScriptButton = [self makeButtonWithTitle:@"Disable JavaScript" action:@selector(toggleJavaScriptAction:)
            frame:NSMakeRect(margin, y, 220, 22)];
    self.javaScriptButton.toolTip = @"Stops the drawing's scripts, so they stop changing shapes while you edit. Same as WebKit > Disable JavaScript.";
    [containerView addSubview:self.javaScriptButton];
    y += 28.0;

    self.windowPlaceholderTextField = [self makeLabelWithString:
            @"This script is open in its own editor window. Edits there appear here when the window is closed."
            fontSize:11 color:[NSColor secondaryLabelColor] frame:NSMakeRect(margin, y, contentWidth, 44)];
    self.windowPlaceholderTextField.hidden = YES;
    [containerView addSubview:self.windowPlaceholderTextField];

    self.statusTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor secondaryLabelColor]
            frame:NSMakeRect(margin, y, contentWidth, 16)];
    [containerView addSubview:self.statusTextField];
    y += 22.0;

    // code view (inline mode)
    NSScrollView * codeScrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(margin, y, contentWidth, 220)];
    codeScrollView.hasVerticalScroller = YES;
    codeScrollView.hasHorizontalScroller = NO;
    codeScrollView.borderType = NSBezelBorder;
    codeScrollView.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;

    NSSize contentSize = codeScrollView.contentSize;
    NSTextView * textView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, contentSize.width, contentSize.height)];
    textView.minSize = NSMakeSize(0, contentSize.height);
    textView.maxSize = NSMakeSize(FLT_MAX, FLT_MAX);
    textView.verticallyResizable = YES;
    textView.horizontallyResizable = NO;
    textView.autoresizingMask = NSViewWidthSizable;
    textView.textContainer.containerSize = NSMakeSize(contentSize.width, FLT_MAX);
    textView.textContainer.widthTracksTextView = YES;
    textView.richText = NO;
    textView.importsGraphics = NO;
    textView.allowsUndo = YES;
    textView.usesFindBar = YES;
    textView.automaticQuoteSubstitutionEnabled = NO;
    textView.automaticDashSubstitutionEnabled = NO;
    textView.automaticTextReplacementEnabled = NO;
    textView.automaticSpellingCorrectionEnabled = NO;
    textView.automaticLinkDetectionEnabled = NO;
    textView.continuousSpellCheckingEnabled = NO;
    textView.grammarCheckingEnabled = NO;
    textView.font = [NSFont fontWithName:@"Menlo" size:11] ?: [NSFont userFixedPitchFontOfSize:11];
    self.codeFont = textView.font;
    textView.textColor = [NSColor textColor];
    textView.backgroundColor = [NSColor textBackgroundColor];
    textView.delegate = self;
    codeScrollView.documentView = textView;
    self.codeTextView = textView;
    self.codeScrollView = codeScrollView;
    [containerView addSubview:codeScrollView];

    // library controls (library link mode), in the same place as the code view
    self.libraryView = [self buildLibraryViewWithFrame:NSMakeRect(margin, y, contentWidth, 260)];
    self.libraryView.hidden = YES;
    [containerView addSubview:self.libraryView];

    // editing aids (inline mode): the menus and the syntax message are placed by layoutPanel
    NSPopUpButton * snippetPopUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(margin, 0, 100, 22) pullsDown:NO];
    snippetPopUp.controlSize = NSControlSizeSmall;
    snippetPopUp.font = [NSFont systemFontOfSize:11];
    snippetPopUp.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    snippetPopUp.menu.delegate = self;
    [snippetPopUp addItemWithTitle:@"Insert Snippet"];
    self.snippetPopUp = snippetPopUp;
    [containerView addSubview:snippetPopUp];

    NSPopUpButton * idPopUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(margin, 0, 100, 22) pullsDown:NO];
    idPopUp.controlSize = NSControlSizeSmall;
    idPopUp.font = [NSFont systemFontOfSize:11];
    idPopUp.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    idPopUp.menu.delegate = self;
    [idPopUp addItemWithTitle:@"Insert Element ID"];
    self.idPopUp = idPopUp;
    [containerView addSubview:idPopUp];

    self.syntaxTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor secondaryLabelColor]
            frame:NSMakeRect(margin, 0, contentWidth, 30)];
    [containerView addSubview:self.syntaxTextField];

    y += 306.0;

    NSTextField * noteTextField = [self makeLabelWithString:
            @"Scripted SVG runs in macSVG and in web pages. Many other places that accept SVG remove scripts "
            "(image tags, WordPress media, GitHub, email), and script motion does not appear on the animation timeline. "
            "A library link needs an internet connection when the file is opened."
            fontSize:10 color:[NSColor tertiaryLabelColor] frame:NSMakeRect(margin, y, contentWidth, 84)];
    [containerView addSubview:noteTextField];
    self.noteTextField = noteTextField;

    self.pluginView = containerView;
    [self layoutPanel];
}

//==================================================================================
//	loadPluginViewInScrollView:
//==================================================================================

- (BOOL)loadPluginViewInScrollView:(NSScrollView *)scrollView
{
    if (self.pluginView == NULL)
    {
        [self buildPluginViewWithWidth:scrollView.contentSize.width];
    }

    [super loadPluginViewInScrollView:scrollView];
    
    return YES;
}

//==================================================================================
//	hrefAttributeNodeForElement:
//==================================================================================

- (NSXMLNode *)hrefAttributeNodeForElement:(NSXMLElement *)scriptElement
{
    return [scriptElement attributeForName:@"xlink:href"] ?: [scriptElement attributeForName:@"href"];
}

//==================================================================================
//	scriptCodeForElement:
//==================================================================================

- (NSString *)scriptCodeForElement:(NSXMLElement *)scriptElement
{
    NSMutableString * code = [NSMutableString string];

    for (NSXMLNode * childNode in scriptElement.children)
    {
        if (childNode.kind == NSXMLTextKind)
        {
            [code appendString:childNode.stringValue ?: @""];
        }
    }

    return code;
}

//==================================================================================
//	targetElement
//==================================================================================

// Undo can put a copy of the element into the document, so look it up each time
- (NSXMLElement *)targetElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    return (macsvgid != NULL) ? [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid] : NULL;
}

//==================================================================================
//	stateOfScriptElement:
//==================================================================================

- (NSArray *)stateOfScriptElement:(NSXMLElement *)scriptElement
{
    return @[[self hrefAttributeNodeForElement:scriptElement].stringValue ?: [NSNull null],
            [self scriptCodeForElement:scriptElement]];
}

//==================================================================================
//	isLibraryMode
//==================================================================================

- (BOOL)isLibraryMode
{
    return (self.modeControl.selectedSegment == 1);
}

//==================================================================================
//	layoutPanel
//==================================================================================

// Stacks the panel's controls from the top, so the buttons and menus stay in the
// small visible area and only the code view or the library fields fill the rest.

// the height a wrapping label needs for its text at the given width, never less than minimum
- (CGFloat)heightForLabel:(NSTextField *)label width:(CGFloat)width minimum:(CGFloat)minimum
{
    if (label.stringValue.length == 0)
    {
        return minimum;
    }
    CGFloat height = ceil([label.cell cellSizeForBounds:NSMakeRect(0, 0, width, 10000.0)].height);
    return MAX(height, minimum);
}

- (void)layoutPanel
{
    NSView * containerView = self.pluginView;

    if (containerView == NULL)
    {
        return;
    }

    [self updateJavaScriptButtons];

    [self ensureMessageObservers];

    CGFloat margin = 8.0;
    CGFloat width = containerView.bounds.size.width;
    CGFloat contentWidth = width - (margin * 2.0);
    BOOL libraryMode = [self isLibraryMode];
    CGFloat y = 8.0;

    self.modeControl.frame = NSMakeRect(margin, y, contentWidth, 22);
    y += 28.0;

    if (libraryMode == YES)
    {
        CGFloat infoHeight = [self heightForLabel:self.infoTextField width:contentWidth minimum:30.0];
        self.infoTextField.frame = NSMakeRect(margin, y, contentWidth, infoHeight);
        y += infoHeight + 4.0;
    }

    self.applyButton.frame = NSMakeRect(margin, y, 60, 22);
    self.revertButton.frame = NSMakeRect(margin + 66, y, 60, 22);
    self.runAgainButton.frame = NSMakeRect(margin + 132, y, 80, 22);
    y += 28.0;

    BOOL windowOpen = (self.editorWindow.isVisible == YES);

    if (libraryMode == NO)
    {
        self.openWindowButton.frame = NSMakeRect(margin, y, 220, 22);
        self.openWindowButton.title = windowOpen ? @"Show JavaScript Editor Window" : @"Open in JavaScript Editor Window";
        y += 28.0;

        self.javaScriptButton.frame = NSMakeRect(margin, y, 220, 22);
        y += 28.0;

        CGFloat halfWidth = (contentWidth - 6.0) / 2.0;
        self.snippetPopUp.frame = NSMakeRect(margin, y, halfWidth, 22);
        self.idPopUp.frame = NSMakeRect(margin + halfWidth + 6.0, y, halfWidth, 22);
        y += 28.0;
    }

    CGFloat statusHeight = [self heightForLabel:self.statusTextField width:contentWidth minimum:16.0];
    self.statusTextField.frame = NSMakeRect(margin, y, contentWidth, statusHeight);
    y += statusHeight + 4.0;

    if (libraryMode == NO)
    {
        CGFloat syntaxHeight = [self heightForLabel:self.syntaxTextField width:contentWidth minimum:16.0];
        self.syntaxTextField.frame = NSMakeRect(margin, y, contentWidth, syntaxHeight);
        y += syntaxHeight + 4.0;

        if (windowOpen)
        {
            CGFloat placeholderHeight = [self heightForLabel:self.windowPlaceholderTextField width:contentWidth minimum:44.0];
            self.windowPlaceholderTextField.frame = NSMakeRect(margin, y, contentWidth, placeholderHeight);
            y += placeholderHeight + 8.0;
        }
        else
        {
            self.codeScrollView.frame = NSMakeRect(margin, y, contentWidth, 220);
            y += 228.0;
        }
    }
    else
    {
        self.libraryView.frame = NSMakeRect(margin, y, contentWidth, 260);
        y += 268.0;
    }

    self.noteTextField.frame = NSMakeRect(margin, y, contentWidth, 84);
}

//==================================================================================
//	showModeLibrary:
//==================================================================================

- (void)showModeLibrary:(BOOL)libraryMode
{
    self.modeControl.selectedSegment = libraryMode ? 1 : 0;
    self.libraryView.hidden = !libraryMode;
    BOOL windowOpen = (self.editorWindow.isVisible == YES);
    self.codeScrollView.hidden = libraryMode || windowOpen;
    self.windowPlaceholderTextField.hidden = libraryMode || !windowOpen;
    self.openWindowButton.hidden = libraryMode;
    self.javaScriptButton.hidden = libraryMode;
    if (libraryMode)
    {
        [self.editorWindow close];
    }
    self.snippetPopUp.hidden = libraryMode;
    self.idPopUp.hidden = libraryMode;
    self.syntaxTextField.hidden = libraryMode;
    self.infoTextField.hidden = !libraryMode;

    if (libraryMode)
    {
        self.infoTextField.stringValue = @"This script loads a library from a URL. Other scripts can then use it.";
    }
    else
    {
        self.infoTextField.stringValue = @"Inline script. Click Apply to save your edits to the document.";
    }

    [self layoutPanel];
}

//==================================================================================
//	populateVersionPopUp
//==================================================================================

- (void)populateVersionPopUp
{
    [self.versionPopUp removeAllItems];

    NSDictionary * library = [self libraryNamed:self.libraryPopUp.titleOfSelectedItem];

    if (library != NULL)
    {
        [self.versionPopUp addItemsWithTitles:library[@"versions"]];
        self.versionPopUp.enabled = YES;
    }
    else
    {
        self.versionPopUp.enabled = NO;
    }
}

//==================================================================================
//	setURLFieldFromPopUps
//==================================================================================

- (void)setURLFieldFromPopUps
{
    NSDictionary * library = [self libraryNamed:self.libraryPopUp.titleOfSelectedItem];

    if (library != NULL)
    {
        self.urlTextField.stringValue = [self urlForLibrary:library version:self.versionPopUp.titleOfSelectedItem];
    }
}

//==================================================================================
//	selectPopUpsForURL:
//==================================================================================

- (void)selectPopUpsForURL:(NSString *)url
{
    NSString * version = NULL;
    NSDictionary * library = [self libraryMatchingURL:url version:&version];

    if (library != NULL)
    {
        [self.libraryPopUp selectItemWithTitle:library[@"name"]];
        [self populateVersionPopUp];
        [self.versionPopUp selectItemWithTitle:version];
    }
    else
    {
        [self.libraryPopUp selectItemWithTitle:kOtherURLTitle];
        [self populateVersionPopUp];
    }
}

//==================================================================================
//	loadCodeFromTargetElement
//==================================================================================

- (void)loadCodeFromTargetElement
{
    NSXMLElement * scriptElement = [self targetElement];

    if (scriptElement == NULL)
    {
        return;
    }

    self.pluginTargetXMLElement = scriptElement;

    // Every change of the document (Apply, Run Again, Undo) selects the same element again.
    // Keep the user's unapplied edits then, and the place of the insertion point.
    NSString * macsvgid = [scriptElement attributeForName:@"macsvgid"].stringValue;
    NSArray * state = [self stateOfScriptElement:scriptElement];
    if ([self keepsUnappliedCodeWhenSelecting:scriptElement])
    {
        return;
    }
    if ([macsvgid isEqualToString:self.loadedMacsvgid])
    {
        if ([state isEqualToArray:self.loadedState])
        {
            [self updateEditorWindowTitle];
            return;
        }
        if (self.codeIsEdited == YES)
        {
            self.loadedState = state;
            self.statusTextField.stringValue = @"The script in the document changed. Apply replaces it with your edits, Revert shows it.";
            return;
        }
    }

    self.loadedMacsvgid = macsvgid;
    self.loadedState = state;

    self.loadingCode = YES;

    NSString * scriptCode = [self scriptCodeForElement:scriptElement];
    NSString * embeddedName = NULL;
    NSString * embeddedVersion = NULL;
    [self parseEmbedMarkerInCode:scriptCode name:&embeddedName version:&embeddedVersion];
    self.embeddedLibraryName = embeddedName;
    self.embeddedLibraryVersion = embeddedVersion;

    // an embedded library is tens of kilobytes of minified code: keep it out of the code view
    self.codeTextView.string = (embeddedName != NULL) ? @"" : scriptCode;
    [self.codeUndoManager removeAllActions];     // they are for the old text
    if (embeddedName != NULL)
    {
        [self.editorWindow close];
    }
    self.openWindowButton.enabled = (embeddedName == NULL);
    [self updateEditorWindowTitle];
    [self.modeControl setEnabled:(embeddedName == NULL) forSegment:0];

    NSString * href = [self hrefAttributeNodeForElement:scriptElement].stringValue;

    if (embeddedName != NULL)
    {
        [self.libraryPopUp selectItemWithTitle:embeddedName];
        [self populateVersionPopUp];
        [self.versionPopUp selectItemWithTitle:embeddedVersion];
        [self setURLFieldFromPopUps];
        [self showModeLibrary:YES];
        self.infoTextField.stringValue = [NSString stringWithFormat:
                @"This script holds an embedded copy of %@ %@. Uncheck Embed and Apply to use a link instead.",
                embeddedName, embeddedVersion];
    }
    else if (href.length > 0)
    {
        self.urlTextField.stringValue = href;
        [self selectPopUpsForURL:href];
        [self showModeLibrary:YES];
    }
    else
    {
        // sensible starting choice if the user switches to library mode
        [self.libraryPopUp selectItemAtIndex:0];
        [self populateVersionPopUp];
        [self setURLFieldFromPopUps];
        [self showModeLibrary:NO];
    }

    self.checkTextField.stringValue = @"";
    self.embedCheckBox.state = (embeddedName != NULL) ? NSControlStateValueOn : NSControlStateValueOff;
    [self updateEmbedControls];
    self.loadingCode = NO;
    [self scheduleRuntimeCheck];

    [self applySyntaxColoring];
    [self scheduleSyntaxCheck];

    [self setCodeIsEdited:NO];
}

//==================================================================================
//	keepsUnappliedCodeWhenSelecting:
//==================================================================================

// The panel stays with its script while the user answers what to do with code that was not applied
- (BOOL)keepsUnappliedCodeWhenSelecting:(NSXMLElement *)scriptElement
{
    NSString * macsvgid = [scriptElement attributeForName:@"macsvgid"].stringValue;
    if ((self.loadedMacsvgid == NULL) || [macsvgid isEqualToString:self.loadedMacsvgid])
    {
        self.selectedMacsvgid = NULL;
        return NO;
    }

    NSXMLElement * loadedScript = [self.macSVGPluginCallbacks xmlElementForMacsvgid:self.loadedMacsvgid];
    if (loadedScript != NULL)
    {
        self.pluginTargetXMLElement = loadedScript;
        if (self.isAskingAboutCode || ([self unappliedText] != NULL))
        {
            self.selectedMacsvgid = macsvgid;
            if (self.isAskingAboutCode == NO)
            {
                // Not during a click in the outline, which ends in this mode
                SEL question = @selector(askAboutUnappliedCode);
                [NSObject cancelPreviousPerformRequestsWithTarget:self selector:question object:NULL];
                [self performSelector:question withObject:NULL afterDelay:0 inModes:@[NSDefaultRunLoopMode]];
            }
            return YES;
        }
        self.pluginTargetXMLElement = scriptElement;
    }
    self.selectedMacsvgid = NULL;
    return NO;
}

//==================================================================================
//	askAboutUnappliedCode
//==================================================================================

- (void)askAboutUnappliedCode
{
    if ((self.selectedMacsvgid == NULL) || self.isAskingAboutCode)
    {
        return;
    }

    NSString * macsvgid = self.selectedMacsvgid;
    self.isAskingAboutCode = YES;
    BOOL showsSelectedScript = YES;
    if ([self unappliedText] != NULL)
    {
        NSString * identifier = [[self targetElement] attributeForName:@"id"].stringValue;
        NSAlert * alert = [[NSAlert alloc] init];
        alert.messageText = (identifier.length > 0)
                ? [NSString stringWithFormat:@"Do you want to apply your changes to the script \u201c%@\u201d?", identifier]
                : @"Do you want to apply your changes to the script?";
        alert.informativeText = @"You selected another script. Your changes are not in the document yet. They are lost if you don\u2019t apply them.";
        [alert addButtonWithTitle:@"Apply"];
        [alert addButtonWithTitle:@"Cancel"];
        [alert addButtonWithTitle:@"Don\u2019t Apply"];
        NSModalResponse response = [alert runModal];

        if (response == NSAlertThirdButtonReturn)
        {
            [self setCodeIsEdited:NO];
        }
        else
        {
            showsSelectedScript = (response == NSAlertFirstButtonReturn) && [self applyUnappliedText];
        }
    }
    self.selectedMacsvgid = NULL;
    self.isAskingAboutCode = NO;

    NSXMLElement * selectedScript = [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
    if (showsSelectedScript == NO)
    {
        [self.macSVGPluginCallbacks selectXMLElement:[self targetElement]];
    }
    else if (selectedScript != NULL)
    {
        self.pluginTargetXMLElement = selectedScript;
        [self loadCodeFromTargetElement];
    }
}

//==================================================================================
//	setCodeIsEdited:
//==================================================================================

- (void)setCodeIsEdited:(BOOL)edited
{
    _codeIsEdited = edited;
    self.applyButton.enabled = edited;
    self.revertButton.enabled = edited;
    self.windowApplyButton.enabled = edited;
    self.windowRevertButton.enabled = edited;
    self.statusTextField.stringValue = edited ? @"Edited, not applied yet." : @"";
}

//==================================================================================
//	openEditorWindowAction:
//==================================================================================

// Opens the code in a separate, resizable window with line numbers.  The window's text view
// shares the panel's text storage, so the code is the same text in both places.

- (IBAction)openEditorWindowAction:(id)sender
{
    if (self.editorWindow.isVisible == YES)
    {
        [self.editorWindow makeKeyAndOrderFront:self];
        return;
    }

    if (self.editorWindow == NULL)
    {
        [self buildEditorWindow];
    }

    // a saved font size applies to the shared text, so the panel is restored when the window closes
    CGFloat fontSize = [[NSUserDefaults standardUserDefaults] doubleForKey:kEditorWindowFontSizeKey];
    [self setEditorFontSize:(fontSize >= 8.0) ? fontSize : 13.0];

    [self.editorWindow makeKeyAndOrderFront:self];
    [self.editorWindow makeFirstResponder:self.windowTextView];

    [self applySyntaxColoring];
    [self updateEditorWindowTitle];
    [self updateWindowPosition];
    [self showModeLibrary:NO];
    [self runSyntaxCheck];
}

//==================================================================================
//	buildEditorWindow
//==================================================================================

- (void)buildEditorWindow
{
    NSRect frame = NSMakeRect(0, 0, 820, 660);
    NSWindow * window = [[NSWindow alloc] initWithContentRect:frame
            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
            backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.minSize = NSMakeSize(780, 320);
    window.delegate = (id)self;
    [window center];
    [window setFrameAutosaveName:@"ScriptElementEditorWindow"];

    NSView * content = [[ScriptEditorFlippedView alloc] initWithFrame:frame];
    window.contentView = content;

    CGFloat margin = 10.0;
    // the window may have been restored to a saved size, so lay out for its actual width
    CGFloat width = content.bounds.size.width;
    CGFloat y = 10.0;

    // row 1: apply, revert, run again, insert menus
    self.windowApplyButton = [self makeButtonWithTitle:@"Apply" action:@selector(applyAction:)
            frame:NSMakeRect(margin, y, 64, 24)];
    self.windowApplyButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    self.windowApplyButton.enabled = self.codeIsEdited;
    [content addSubview:self.windowApplyButton];

    self.windowRevertButton = [self makeButtonWithTitle:@"Revert" action:@selector(revertAction:)
            frame:NSMakeRect(margin + 70, y, 64, 24)];
    self.windowRevertButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    self.windowRevertButton.enabled = self.codeIsEdited;
    [content addSubview:self.windowRevertButton];

    NSButton * runButton = [self makeButtonWithTitle:@"Run Again" action:@selector(runAgainAction:)
            frame:NSMakeRect(margin + 140, y, 84, 24)];
    runButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [content addSubview:runButton];

    NSPopUpButton * snippetPopUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(margin + 236, y, 150, 24) pullsDown:NO];
    snippetPopUp.controlSize = NSControlSizeSmall;
    snippetPopUp.font = [NSFont systemFontOfSize:11];
    snippetPopUp.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    snippetPopUp.menu.delegate = self;
    [snippetPopUp addItemWithTitle:@"Insert Snippet"];
    self.windowSnippetPopUp = snippetPopUp;
    [content addSubview:snippetPopUp];

    NSPopUpButton * idPopUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(margin + 392, y, 150, 24) pullsDown:NO];
    idPopUp.controlSize = NSControlSizeSmall;
    idPopUp.font = [NSFont systemFontOfSize:11];
    idPopUp.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    idPopUp.menu.delegate = self;
    [idPopUp addItemWithTitle:@"Insert Element ID"];
    self.windowIDPopUp = idPopUp;
    [content addSubview:idPopUp];

    self.windowJavaScriptButton = [self makeButtonWithTitle:@"Disable JavaScript" action:@selector(toggleJavaScriptAction:)
            frame:NSMakeRect(margin + 552, y, 150, 22)];
    self.windowJavaScriptButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    self.windowJavaScriptButton.toolTip = @"Stops the drawing's scripts, so they stop changing shapes while you edit. Same as WebKit > Disable JavaScript.";
    [content addSubview:self.windowJavaScriptButton];
    y += 32.0;

    // row 2: view options and the caret position
    NSButton * wrapCheckBox = [NSButton checkboxWithTitle:@"Wrap lines" target:self action:@selector(wrapAction:)];
    wrapCheckBox.controlSize = NSControlSizeSmall;
    wrapCheckBox.font = [NSFont systemFontOfSize:11];
    wrapCheckBox.frame = NSMakeRect(margin, y, 90, 20);
    wrapCheckBox.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    BOOL wrap = [[NSUserDefaults standardUserDefaults] objectForKey:kEditorWindowWrapKey]
            ? [[NSUserDefaults standardUserDefaults] boolForKey:kEditorWindowWrapKey] : YES;
    wrapCheckBox.state = wrap ? NSControlStateValueOn : NSControlStateValueOff;
    self.windowWrapCheckBox = wrapCheckBox;
    [content addSubview:wrapCheckBox];

    NSButton * smallerButton = [self makeButtonWithTitle:@"A−" action:@selector(smallerFontAction:)
            frame:NSMakeRect(margin + 96, y - 1, 36, 22)];
    smallerButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    smallerButton.toolTip = @"Smaller text";
    [content addSubview:smallerButton];

    NSButton * largerButton = [self makeButtonWithTitle:@"A+" action:@selector(largerFontAction:)
            frame:NSMakeRect(margin + 136, y - 1, 36, 22)];
    largerButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    largerButton.toolTip = @"Larger text";
    [content addSubview:largerButton];

    NSButton * goButton = [self makeButtonWithTitle:@"Go to Line…" action:@selector(goToLineAction:)
            frame:NSMakeRect(margin + 180, y - 1, 90, 22)];
    goButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    goButton.toolTip = @"Go to a line number (⌘L)";
    [content addSubview:goButton];

    NSButton * debugButton = [self makeButtonWithTitle:@"Debug in WebKit Inspector" action:@selector(debugInInspectorAction:)
            frame:NSMakeRect(margin + 280, y - 1, 190, 22)];
    debugButton.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    debugButton.toolTip = @"Opens the WebKit Inspector with its debugger on, then runs the applied script again";
    [content addSubview:debugButton];

    // the position label takes all the room right of the buttons and stays inside the window,
    // whatever its width; right aligned, and cut at the end only if there is really no room
    CGFloat positionLeft = margin + 480;
    self.windowPositionTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor secondaryLabelColor]
            frame:NSMakeRect(positionLeft, y + 1, MAX(100.0, width - margin - positionLeft), 16)];
    self.windowPositionTextField.alignment = NSTextAlignmentRight;
    self.windowPositionTextField.lineBreakMode = NSLineBreakByTruncatingTail;
    self.windowPositionTextField.usesSingleLineMode = YES;
    self.windowPositionTextField.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    [content addSubview:self.windowPositionTextField];
    y += 26.0;

    // row 3: messages (they wrap, and layoutWindowMessages sizes them and the code view)
    self.windowMessagesTop = y;
    self.windowSyntaxTextField = [self makeLabelWithString:self.syntaxTextField.stringValue fontSize:11
            color:self.syntaxTextField.textColor ?: [NSColor secondaryLabelColor]
            frame:NSMakeRect(margin, y, width - (margin * 2.0), 16)];
    [content addSubview:self.windowSyntaxTextField];
    y += 18.0;

    self.windowStatusTextField = [self makeLabelWithString:self.statusTextField.stringValue fontSize:11
            color:[NSColor secondaryLabelColor] frame:NSMakeRect(margin, y, width - (margin * 2.0), 16)];
    [content addSubview:self.windowStatusTextField];
    y += 22.0;
    self.windowSyntaxTextField.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    self.windowStatusTextField.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;

    // code view with line numbers, sharing the panel's text storage
    NSScrollView * scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, y, width, frame.size.height - y)];
    scrollView.hasVerticalScroller = YES;
    scrollView.hasHorizontalScroller = YES;
    scrollView.autohidesScrollers = YES;
    scrollView.borderType = NSNoBorder;
    scrollView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSLayoutManager * layoutManager = [[NSLayoutManager alloc] init];
    [self.codeTextView.textStorage addLayoutManager:layoutManager];
    NSTextContainer * textContainer = [[NSTextContainer alloc] initWithSize:NSMakeSize(scrollView.contentSize.width, FLT_MAX)];
    [layoutManager addTextContainer:textContainer];

    ScriptCodeTextView * textView = [[ScriptCodeTextView alloc] initWithFrame:
            NSMakeRect(0, 0, scrollView.contentSize.width, scrollView.contentSize.height) textContainer:textContainer];
    textView.commandOwner = self;
    textView.minSize = NSMakeSize(0, scrollView.contentSize.height);
    textView.maxSize = NSMakeSize(FLT_MAX, FLT_MAX);
    textView.verticallyResizable = YES;
    textView.autoresizingMask = NSViewWidthSizable;
    textView.richText = NO;
    textView.importsGraphics = NO;
    textView.allowsUndo = YES;
    textView.usesFindBar = YES;
    textView.incrementalSearchingEnabled = YES;
    textView.automaticQuoteSubstitutionEnabled = NO;
    textView.automaticDashSubstitutionEnabled = NO;
    textView.automaticTextReplacementEnabled = NO;
    textView.automaticSpellingCorrectionEnabled = NO;
    textView.automaticLinkDetectionEnabled = NO;
    textView.continuousSpellCheckingEnabled = NO;
    textView.grammarCheckingEnabled = NO;
    textView.textColor = [NSColor textColor];
    textView.backgroundColor = [NSColor textBackgroundColor];
    textView.insertionPointColor = [NSColor textColor];
    textView.textContainerInset = NSMakeSize(4, 6);
    textView.delegate = self;
    scrollView.documentView = textView;

    self.windowTextView = textView;
    self.windowScrollView = scrollView;
    [content addSubview:scrollView];

    scrollView.hasVerticalRuler = YES;
    scrollView.verticalRulerView = [[ScriptLineNumberRulerView alloc] initWithScrollView:scrollView textView:textView];
    scrollView.rulersVisible = YES;
    scrollView.clipsToBounds = YES;
    scrollView.verticalRulerView.clipsToBounds = YES;

    self.editorWindow = window;
    [self applyWrapSetting];
    [self layoutWindowMessages];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(layoutWindowMessages)
            name:NSWindowDidResizeNotification object:window];

    // mirror the panel's messages in the window
    [self ensureMessageObservers];

    // close the window together with the document it belongs to
    NSWindow * documentWindow = self.svgWebView.window;
    if (documentWindow != NULL)
    {
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(documentWindowWillClose:)
                name:NSWindowWillCloseNotification object:documentWindow];
    }
}

// Watches the panel's message labels, to mirror them in the editor window and to re-wrap the panel.
// Added once.

- (void)ensureMessageObservers
{
    if (self.windowObserversAdded)
    {
        return;
    }
    [self.statusTextField addObserver:self forKeyPath:@"stringValue" options:NSKeyValueObservingOptionNew context:NULL];
    [self.syntaxTextField addObserver:self forKeyPath:@"stringValue" options:NSKeyValueObservingOptionNew context:NULL];
    [self.syntaxTextField addObserver:self forKeyPath:@"textColor" options:NSKeyValueObservingOptionNew context:NULL];
    self.windowObserversAdded = YES;
}

- (void)dealloc
{
    if (self.windowObserversAdded)
    {
        [self.statusTextField removeObserver:self forKeyPath:@"stringValue"];
        [self.syntaxTextField removeObserver:self forKeyPath:@"stringValue"];
        [self.syntaxTextField removeObserver:self forKeyPath:@"textColor"];
    }
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// Sizes the two message rows to their wrapped text (empty rows take no room) and fits the
// code view below them.

- (void)layoutWindowMessages
{
    NSView * content = self.editorWindow.contentView;
    if ((content == NULL) || (self.windowScrollView == NULL))
    {
        return;
    }

    CGFloat margin = 10.0;
    CGFloat width = content.bounds.size.width - (margin * 2.0);
    CGFloat y = self.windowMessagesTop;

    for (NSTextField * label in @[self.windowSyntaxTextField, self.windowStatusTextField])
    {
        CGFloat height = 0.0;
        if (label.stringValue.length > 0)
        {
            height = ceil([label.cell cellSizeForBounds:NSMakeRect(0, 0, width, 10000.0)].height);
            height = MAX(height, 16.0);
        }
        label.hidden = (height == 0.0);
        label.frame = NSMakeRect(margin, y, width, height);
        y += (height > 0.0) ? (height + 3.0) : 0.0;
    }
    y += 4.0;

    self.windowScrollView.frame = NSMakeRect(0, y, content.bounds.size.width, MAX(content.bounds.size.height - y, 60.0));
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (object == self.statusTextField)
    {
        self.windowStatusTextField.stringValue = self.statusTextField.stringValue;
        [self layoutPanel];
    }
    else if (object == self.syntaxTextField)
    {
        self.windowSyntaxTextField.stringValue = self.syntaxTextField.stringValue;
        self.windowSyntaxTextField.textColor = self.syntaxTextField.textColor;
        [self layoutPanel];
    }
    [self layoutWindowMessages];
}

- (void)documentWindowWillClose:(NSNotification *)notification
{
    [self.editorWindow close];
}

//==================================================================================
//	windowDidBecomeKey:
//==================================================================================

// The document window points the Edit menu's Cut and Copy at its element commands, or disables
// them, so they do nothing in this window.  Make them standard (first responder) commands again.

- (void)windowDidBecomeKey:(NSNotification *)notification
{
    if (notification.object != self.editorWindow)
    {
        return;
    }

    [self updateJavaScriptButtons];     // the WebKit menu may have changed it

    NSMenu * mainMenu = NSApp.mainMenu;
    NSInteger editIndex = [mainMenu indexOfItemWithTitle:@"Edit"];
    if (editIndex < 0)
    {
        return;
    }

    NSMenu * editMenu = [mainMenu itemAtIndex:editIndex].submenu;
    NSDictionary * actions = @{@"Cut": @"cut:", @"Copy": @"copy:", @"Paste": @"paste:"};

    for (NSString * title in actions)
    {
        NSMenuItem * item = [editMenu itemWithTitle:title];
        item.target = NULL;
        item.action = NSSelectorFromString(actions[title]);
        item.enabled = YES;
    }
}

//==================================================================================
//	windowWillClose:
//==================================================================================

// Closing the window gives the code back to the panel, which was hidden while it was open.

- (void)windowWillClose:(NSNotification *)notification
{
    if (notification.object != self.editorWindow)
    {
        return;
    }

    [self clearBracketHighlight];

    [self applyCodeFont:[NSFont fontWithName:@"Menlo" size:11] ?: [NSFont userFixedPitchFontOfSize:11]];
    [self applySyntaxColoring];

    dispatch_async(dispatch_get_main_queue(), ^{
        [self showModeLibrary:[self isLibraryMode]];
    });
}

//==================================================================================
//	updateEditorWindowTitle
//==================================================================================

- (void)updateEditorWindowTitle
{
    if (self.editorWindow == NULL)
    {
        return;
    }

    NSString * identifier = [[self targetElement] attributeForName:@"id"].stringValue;
    NSString * name = identifier.length > 0 ? [NSString stringWithFormat:@"script id=\"%@\"", identifier] : @"script";
    NSString * documentName = self.svgWebView.window.title;

    self.editorWindow.title = (documentName.length > 0)
            ? [NSString stringWithFormat:@"%@ – %@", name, documentName] : name;
}

//==================================================================================
//	Right-click documentation lookup
//==================================================================================

// The libraries the editor can insert, with how to find each one's documentation.  searchSite is
// a site (with path) to search for a word; pageURL is opened as is when the site has no usable
// search (the Anime.js site now documents version 4, so its 3.2.2 documentation is on GitHub).
// hrefPattern and codePattern are regular expressions that tell whether a script uses the library.

- (NSArray *)documentationLibraries
{
    return @[
        @{@"name": @"SVG.js 3.2", @"searchSite": @"svgjs.dev/docs/3.2",
          @"hrefPattern": @"svg(\\.min)?\\.js|svgjs", @"codePattern": @"\\bSVG\\s*\\("},
        @{@"name": @"GSAP 3", @"searchSite": @"gsap.com/docs/v3",
          @"hrefPattern": @"gsap", @"codePattern": @"\\bgsap\\.|\\bTweenMax\\b|\\bTweenLite\\b"},
        @{@"name": @"D3", @"searchSite": @"d3js.org",
          @"hrefPattern": @"d3(\\.min)?\\.js|/d3@", @"codePattern": @"\\bd3\\."},
        @{@"name": @"Anime.js 3.2", @"pageURL": @"https://github.com/juliangarnier/anime/tree/v3.2.2/documentation",
          @"hrefPattern": @"anime", @"codePattern": @"\\banime\\s*\\(|\\banime\\."},
        @{@"name": @"Snap.svg", @"searchSite": @"snapsvg.io/docs",
          @"hrefPattern": @"snap\\.svg|snapsvg", @"codePattern": @"\\bSnap\\s*\\("}
    ];
}

// all script text and script addresses in the document, plus the code being edited
- (NSString *)allScriptTextForLibraryDetection:(NSString *)currentCode
{
    NSMutableString * text = [NSMutableString stringWithString:currentCode ?: @""];
    NSXMLDocument * xmlDocument = NULL;
    @try { xmlDocument = [self.macSVGDocument svgXmlDocument]; } @catch (NSException * e) { }
    NSArray * scripts = [xmlDocument nodesForXPath:@"//*[local-name()='script']" error:NULL];
    for (NSXMLElement * script in scripts)
    {
        NSString * code = script.stringValue ?: @"";
        if ([code hasPrefix:@"/* macSVG embedded library: "])
        {
            // The code of one library can look like the use of another, so take only its address
            NSArray * parts = [[code componentsSeparatedByString:@"\n"].firstObject componentsSeparatedByString:@" | "];
            [text appendFormat:@"\nHREF:%@", (parts.count > 1) ? parts[1] : @""];
            continue;
        }
        [text appendFormat:@"\n%@", code];
        NSString * href = [[script attributeForName:@"href"] stringValue] ?: [[script attributeForName:@"xlink:href"] stringValue];
        if (href.length > 0)
        {
            [text appendFormat:@"\nHREF:%@", href];
        }
    }
    return text;
}

- (BOOL)text:(NSString *)text matchesPattern:(NSString *)pattern
{
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:pattern
            options:NSRegularExpressionCaseInsensitive error:NULL];
    return (expression != NULL) && ([expression firstMatchInString:text options:0 range:NSMakeRange(0, text.length)] != NULL);
}

// the word to look up: the selection if it is a single identifier, otherwise the identifier at the
// clicked position (a right-click selects a whole run such as "ball.animate", so the click position
// is what says which part is meant)
- (NSString *)lookupWordInTextView:(NSTextView *)textView atIndex:(NSUInteger)charIndex
{
    NSString * string = textView.string;
    NSCharacterSet * wordCharacters = [NSCharacterSet characterSetWithCharactersInString:
            @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_$"];

    NSRange selected = textView.selectedRange;
    if ((selected.length > 0) && (selected.length <= 60) && (NSMaxRange(selected) <= string.length))
    {
        NSString * selectedText = [string substringWithRange:selected];
        if ([selectedText rangeOfCharacterFromSet:[wordCharacters invertedSet]].location == NSNotFound)
        {
            return selectedText;
        }
    }

    if (charIndex >= string.length)
    {
        return NULL;
    }
    NSUInteger start = charIndex;
    NSUInteger end = charIndex;
    while ((start > 0) && [wordCharacters characterIsMember:[string characterAtIndex:start - 1]])
    {
        start--;
    }
    while ((end < string.length) && [wordCharacters characterIsMember:[string characterAtIndex:end]])
    {
        end++;
    }
    if ((end == start) || ((end - start) > 60))
    {
        return NULL;
    }
    return [string substringWithRange:NSMakeRange(start, end - start)];
}

// A right-click selects only one part of a name such as stroke-width, so the whole name is found from the click.
// A hyphen can also be a minus sign (a-b), so the parts count as one name only if SVG has an attribute or element
// of that name, or if the text around it is that of an attribute (name=") or a CSS property (name:).
- (NSString *)hyphenatedNameInText:(NSString *)string atIndex:(NSUInteger)charIndex elements:(NSDictionary *)elements
{
    static NSRegularExpression * expression = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        expression = [NSRegularExpression regularExpressionWithPattern:
                @"(?<![\\w$.-])[A-Za-z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)+(?![\\w$-])" options:0 error:NULL];
    });
    if (charIndex >= string.length)
    {
        return NULL;
    }
    NSRange line = [string lineRangeForRange:NSMakeRange(charIndex, 0)];
    NSUInteger start = MAX(line.location, (charIndex > 100) ? charIndex - 100 : 0);
    NSUInteger end = MIN(NSMaxRange(line), charIndex + 100);
    NSRange found = NSMakeRange(NSNotFound, 0);
    for (NSTextCheckingResult * match in [expression matchesInString:string
            options:(NSMatchingWithTransparentBounds) range:NSMakeRange(start, end - start)])
    {
        // a click just after the name counts too, as it does for a single word
        if (charIndex >= match.range.location && charIndex <= NSMaxRange(match.range))
        {
            found = match.range;
        }
    }
    if (found.location == NSNotFound || found.length > 60)
    {
        return NULL;
    }
    NSString * name = [string substringWithRange:found];
    BOOL known = (elements[name] != NULL);
    for (NSString * elementName in elements)
    {
        NSDictionary * attributes = elements[elementName][@"attributes"];
        known = known || ([attributes isKindOfClass:[NSDictionary class]] && (attributes[name] != NULL));
    }
    NSString * after = [string substringWithRange:NSMakeRange(NSMaxRange(found), MIN(2, string.length - NSMaxRange(found)))];
    BOOL named = [after hasPrefix:@":"] || [after isEqualToString:@"=\""] || [after isEqualToString:@"='"];
    return (known || named) ? name : NULL;
}

- (NSMenu *)textView:(NSTextView *)view menu:(NSMenu *)menu forEvent:(NSEvent *)event atIndex:(NSUInteger)charIndex
{
    NSString * word = [self hyphenatedNameInText:view.string atIndex:charIndex elements:self.elementsDictionary]
            ?: [self lookupWordInTextView:view atIndex:charIndex];
    if (word == NULL)
    {
        return menu;
    }

    NSString * encodedWord = [word stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString * scriptText = [self allScriptTextForLibraryDetection:view.string];

    NSMutableArray * inUseItems = [NSMutableArray array];
    NSMutableArray * otherItems = [NSMutableArray array];

    for (NSDictionary * library in [self documentationLibraries])
    {
        NSString * name = library[@"name"];
        NSString * urlString = library[@"pageURL"];
        NSString * title = NULL;
        if (urlString == NULL)
        {
            NSString * query = [[NSString stringWithFormat:@"site:%@ %@", library[@"searchSite"], word]
                    stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
            urlString = [@"https://duckduckgo.com/?q=" stringByAppendingString:query];
            title = [NSString stringWithFormat:@"Search %@ documentation", name];
        }
        else
        {
            title = [NSString stringWithFormat:@"Open %@ documentation page", name];
        }

        BOOL inUse = [self text:scriptText matchesPattern:[@"(?-i)" stringByAppendingString:library[@"codePattern"]]] ||
                [self text:scriptText matchesPattern:[@"HREF:[^\\n]*(" stringByAppendingString:[library[@"hrefPattern"] stringByAppendingString:@")"]]];

        NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:inUse ? [title stringByAppendingString:@"  (used here)"] : title
                action:@selector(lookUpDocumentationAction:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = urlString;
        item.toolTip = urlString;
        [(inUse ? inUseItems : otherItems) addObject:item];
    }

    NSMenu * submenu = [[NSMenu alloc] initWithTitle:@"Look Up"];
    for (NSMenuItem * item in inUseItems)
    {
        [submenu addItem:item];
    }
    if ((inUseItems.count > 0) && (otherItems.count > 0))
    {
        [submenu addItem:[NSMenuItem separatorItem]];
    }
    for (NSMenuItem * item in otherItems)
    {
        [submenu addItem:item];
    }

    // plain JavaScript and the DOM
    [submenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem * mdnItem = [[NSMenuItem alloc] initWithTitle:@"Search MDN JavaScript and Web API documentation"
            action:@selector(lookUpDocumentationAction:) keyEquivalent:@""];
    mdnItem.target = self;
    mdnItem.representedObject = [@"https://developer.mozilla.org/en-US/search?q=" stringByAppendingString:encodedWord];
    [submenu addItem:mdnItem];

    // the SVG element or attribute of the same name
    NSMutableArray * svgItems = [NSMutableArray array];
    NSSet * missingPages = NULL;
    @try { missingPages = [(NSObject *)NSApp.delegate valueForKey:@"svgNamesWithoutMDNPage"]; } @catch (NSException * e) { }
    if (self.elementsDictionary[word] != NULL && ![missingPages containsObject:[@"Element/" stringByAppendingString:word]])
    {
        NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"SVG element <%@> (MDN)", word]
                action:@selector(lookUpDocumentationAction:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = [@"https://developer.mozilla.org/en-US/docs/Web/SVG/Element/" stringByAppendingString:encodedWord];
        [svgItems addObject:item];
    }
    BOOL isAttribute = NO;
    for (NSString * elementName in self.elementsDictionary)
    {
        NSDictionary * attributes = self.elementsDictionary[elementName][@"attributes"];
        if ([attributes isKindOfClass:[NSDictionary class]] && (attributes[word] != NULL))
        {
            isAttribute = YES;
            break;
        }
    }
    if (isAttribute && ![missingPages containsObject:[@"Attribute/" stringByAppendingString:word]])
    {
        NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"SVG attribute \u201c%@\u201d (MDN)", word]
                action:@selector(lookUpDocumentationAction:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = [@"https://developer.mozilla.org/en-US/docs/Web/SVG/Attribute/" stringByAppendingString:encodedWord];
        [svgItems addObject:item];
    }
    for (NSMenuItem * item in svgItems)
    {
        [submenu addItem:item];
    }

    NSMenuItem * lookUpItem = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"Look Up \u201c%@\u201d", word]
            action:NULL keyEquivalent:@""];
    lookUpItem.submenu = submenu;
    [menu insertItem:lookUpItem atIndex:0];
    [menu insertItem:[NSMenuItem separatorItem] atIndex:1];
    return menu;
}

- (void)lookUpDocumentationAction:(id)sender
{
    NSString * urlString = [(NSMenuItem *)sender representedObject];
    NSURL * url = (urlString.length > 0) ? [NSURL URLWithString:urlString] : NULL;
    if (url != NULL)
    {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
}

//==================================================================================
//	JavaScript on / off
//==================================================================================

// The same command as WebKit > Disable JavaScript / Enable JavaScript.  With JavaScript off the
// drawing's scripts stop, so they no longer overwrite a shape while you edit it.  Turning it on
// again reloads the drawing, as the timeline's reload button does, so the scripts start again.

- (id)webKitControllerOfDocument
{
    id windowController = [self.macSVGDocument windowControllers].firstObject;
    return [windowController respondsToSelector:NSSelectorFromString(@"svgWebKitController")]
            ? [windowController valueForKey:@"svgWebKitController"] : NULL;
}

- (void)updateJavaScriptButtons
{
    id webKitController = [self webKitControllerOfDocument];
    BOOL disabled = (webKitController != NULL) && [[webKitController valueForKey:@"javaScriptIsDisabled"] boolValue];
    NSString * title = disabled ? @"Enable JavaScript" : @"Disable JavaScript";
    self.javaScriptButton.title = title;
    self.windowJavaScriptButton.title = title;
}

- (IBAction)toggleJavaScriptAction:(id)sender
{
    id webKitController = [self webKitControllerOfDocument];
    SEL toggleSelector = NSSelectorFromString(@"disableJavaScriptAction:");
    if ((webKitController == NULL) || ([webKitController respondsToSelector:toggleSelector] == NO))
    {
        self.statusTextField.stringValue = @"JavaScript cannot be changed here. Try the WebKit menu.";
        return;
    }

    [webKitController performSelector:toggleSelector withObject:self];

    // keep the WebKit menu's wording in step
    BOOL disabled = [[webKitController valueForKey:@"javaScriptIsDisabled"] boolValue];
    id appDelegate = NSApp.delegate;
    NSMenuItem * menuItem = [appDelegate respondsToSelector:NSSelectorFromString(@"disableJavasScriptMenuItem")]
            ? [appDelegate valueForKey:@"disableJavasScriptMenuItem"] : NULL;
    menuItem.title = disabled ? @"Enable JavaScript" : @"Disable JavaScript";

    [self updateJavaScriptButtons];
    self.statusTextField.stringValue = disabled
            ? @"JavaScript is off: the drawing's scripts are stopped. Click Enable JavaScript to run them again."
            : @"JavaScript is on, and the drawing was reloaded so its scripts start again.";
}

//==================================================================================
//	debugInInspectorAction:
//==================================================================================

// Opens macSVG's WebKit Inspector with its debugger on, then loads the drawing again so the
// applied script runs under the debugger.  The Inspector shows the script in the document with
// real line numbers, and can pause on breakpoints, `debugger` statements and exceptions.
// This uses the same commands as the Show WebKit Inspector item of the SVG menu.

- (IBAction)debugInInspectorAction:(id)sender
{
    NSArray * windowControllers = [self.macSVGDocument windowControllers];
    id windowController = windowControllers.firstObject;
    id webKitController = [windowController respondsToSelector:NSSelectorFromString(@"svgWebKitController")]
            ? [windowController valueForKey:@"svgWebKitController"] : NULL;

    SEL showSelector = NSSelectorFromString(@"showWebKitInspectorAction:");
    SEL debugSelector = NSSelectorFromString(@"startDebuggingJavaScriptAction:");
    SEL isDebuggingSelector = NSSelectorFromString(@"webInspectorIsDebuggingJavaScript");

    if ((webKitController == NULL) || ([webKitController respondsToSelector:showSelector] == NO)
            || ([webKitController respondsToSelector:debugSelector] == NO))
    {
        self.statusTextField.stringValue = @"The WebKit Inspector is not available. Try Show WebKit Inspector in the SVG menu.";
        return;
    }

    id inspectorFlag = [webKitController valueForKey:@"webKitInspectorIsOpen"];
    if ([inspectorFlag boolValue] == NO)
    {
        [webKitController performSelector:showSelector withObject:self];
    }

    BOOL isDebugging = NO;
    if ([webKitController respondsToSelector:isDebuggingSelector])
    {
        typedef BOOL (*bool_send_type)(id, SEL);
        isDebugging = ((bool_send_type)objc_msgSend)(webKitController, isDebuggingSelector);
    }
    if (isDebugging == NO)
    {
        [webKitController performSelector:debugSelector withObject:self];
    }

    // run the inline scripts by name in the web view's copy, so the Inspector can show them
    @try { [webKitController setValue:@YES forKey:@"debugNamesForScripts"]; } @catch (NSException * e) { }

    // run the applied script again, now that the debugger is on
    [self updateDocumentViews];
    [self scheduleRuntimeCheck];

    self.statusTextField.stringValue = self.codeIsEdited
            ? @"Inspector opened. It debugs the applied script, so press Apply for your edits."
            : @"Inspector opened with the debugger on. In its Sources tab, click By Path and open the script named macsvg-<id>.js. Click a line number to set a breakpoint, then press Run Again here.";
}

//==================================================================================
//	view options
//==================================================================================

- (void)applyWrapSetting
{
    BOOL wrap = (self.windowWrapCheckBox.state == NSControlStateValueOn);
    NSTextView * textView = self.windowTextView;
    NSScrollView * scrollView = self.windowScrollView;

    scrollView.hasHorizontalScroller = !wrap;
    textView.horizontallyResizable = !wrap;
    textView.textContainer.widthTracksTextView = wrap;

    if (wrap)
    {
        textView.textContainer.containerSize = NSMakeSize(scrollView.contentSize.width, FLT_MAX);
        textView.frame = NSMakeRect(0, 0, scrollView.contentSize.width, textView.frame.size.height);
    }
    else
    {
        textView.textContainer.containerSize = NSMakeSize(FLT_MAX, FLT_MAX);
    }
}

- (IBAction)wrapAction:(id)sender
{
    [[NSUserDefaults standardUserDefaults] setBool:(self.windowWrapCheckBox.state == NSControlStateValueOn)
            forKey:kEditorWindowWrapKey];
    [self applyWrapSetting];
}

- (void)setEditorFontSize:(CGFloat)size
{
    size = MAX(8.0, MIN(36.0, size));
    [[NSUserDefaults standardUserDefaults] setDouble:size forKey:kEditorWindowFontSizeKey];
    [self applyCodeFont:[NSFont fontWithName:@"Menlo" size:size] ?: [NSFont userFixedPitchFontOfSize:size]];
    [self.windowScrollView.verticalRulerView setNeedsDisplay:YES];
}

// Sets the font of the shared text and of text typed or inserted later, in both text views.
- (void)applyCodeFont:(NSFont *)font
{
    self.codeFont = font;

    for (NSTextView * textView in @[self.codeTextView, self.windowTextView])
    {
        if (textView == NULL)
        {
            continue;
        }
        textView.font = font;
        NSMutableDictionary * attributes = [textView.typingAttributes mutableCopy];
        attributes[NSFontAttributeName] = font;
        attributes[NSForegroundColorAttributeName] = [NSColor textColor];
        textView.typingAttributes = attributes;
    }
}

- (IBAction)smallerFontAction:(id)sender
{
    [self setEditorFontSize:self.windowTextView.font.pointSize - 1.0];
}

- (IBAction)largerFontAction:(id)sender
{
    [self setEditorFontSize:self.windowTextView.font.pointSize + 1.0];
}

//==================================================================================
//	caret position and bracket matching
//==================================================================================

- (void)updateWindowPosition
{
    NSTextView * textView = self.windowTextView;

    if ((textView == NULL) || (self.editorWindow.isVisible == NO))
    {
        return;
    }

    NSString * text = textView.string;
    NSUInteger location = MIN(textView.selectedRange.location, text.length);
    NSUInteger line = 1;
    NSUInteger lineStart = 0;
    NSUInteger index = 0;

    while (index < location)
    {
        NSRange found = [text rangeOfString:@"\n" options:0 range:NSMakeRange(index, location - index)];
        if (found.location == NSNotFound)
        {
            break;
        }
        line++;
        lineStart = NSMaxRange(found);
        index = lineStart;
    }

    NSUInteger totalLines = 1;
    index = 0;
    while (index < text.length)
    {
        NSRange found = [text rangeOfString:@"\n" options:0 range:NSMakeRange(index, text.length - index)];
        if (found.location == NSNotFound)
        {
            break;
        }
        totalLines++;
        index = NSMaxRange(found);
    }

    self.windowPositionTextField.stringValue = [NSString stringWithFormat:@"Line %lu of %lu, column %lu",
            (unsigned long)line, (unsigned long)totalLines, (unsigned long)(location - lineStart + 1)];
}

- (void)clearBracketHighlight
{
    NSLayoutManager * layoutManager = self.windowTextView.layoutManager;
    NSUInteger length = self.windowTextView.string.length;

    for (NSValue * value in self.bracketHighlightRanges)
    {
        NSRange range = value.rangeValue;
        if (NSMaxRange(range) <= length)
        {
            [layoutManager removeTemporaryAttribute:NSBackgroundColorAttributeName forCharacterRange:range];
        }
    }
    self.bracketHighlightRanges = NULL;
}

- (void)highlightMatchingBracket
{
    [self clearBracketHighlight];

    NSTextView * textView = self.windowTextView;
    NSString * text = textView.string;
    NSRange selection = textView.selectedRange;

    if ((selection.length != 0) || (text.length == 0))
    {
        return;
    }

    NSString * openers = @"([{";
    NSString * closers = @")]}";

    // the bracket before the caret, else the one after it
    NSUInteger candidates[2] = {selection.location - 1, selection.location};
    for (int pass = 0; pass < 2; pass++)
    {
        if ((pass == 0) && (selection.location == 0))
        {
            continue;
        }
        NSUInteger position = candidates[pass];
        if (position >= text.length)
        {
            continue;
        }

        unichar character = [text characterAtIndex:position];
        NSRange openIndex = [openers rangeOfString:[NSString stringWithCharacters:&character length:1]];
        NSRange closeIndex = [closers rangeOfString:[NSString stringWithCharacters:&character length:1]];

        if ((openIndex.location == NSNotFound) && (closeIndex.location == NSNotFound))
        {
            continue;
        }

        BOOL forward = (openIndex.location != NSNotFound);
        unichar partner = forward ? [closers characterAtIndex:openIndex.location] : [openers characterAtIndex:closeIndex.location];
        NSInteger depth = 0;
        NSInteger step = forward ? 1 : -1;
        NSInteger limit = 50000;

        for (NSInteger scan = (NSInteger)position; (scan >= 0) && (scan < (NSInteger)text.length) && (limit-- > 0); scan += step)
        {
            unichar current = [text characterAtIndex:scan];
            if (current == character)
            {
                depth++;
            }
            else if (current == partner)
            {
                depth--;
                if (depth == 0)
                {
                    NSColor * color = [[NSColor systemYellowColor] colorWithAlphaComponent:0.45];
                    NSRange first = NSMakeRange(position, 1);
                    NSRange second = NSMakeRange((NSUInteger)scan, 1);
                    [textView.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:color forCharacterRange:first];
                    [textView.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:color forCharacterRange:second];
                    self.bracketHighlightRanges = @[[NSValue valueWithRange:first], [NSValue valueWithRange:second]];
                    return;
                }
            }
        }
        return;
    }
}

- (void)textViewDidChangeSelection:(NSNotification *)notification
{
    if (notification.object == self.windowTextView)
    {
        [self updateWindowPosition];
        [self highlightMatchingBracket];
    }
}

//==================================================================================
//	go to line
//==================================================================================

- (IBAction)goToLineAction:(id)sender
{
    NSTextView * textView = self.windowTextView;

    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = @"Go to Line";
    [alert addButtonWithTitle:@"Go"];
    [alert addButtonWithTitle:@"Cancel"];

    NSTextField * field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 120, 24)];
    field.placeholderString = @"Line number";
    alert.accessoryView = field;
    alert.window.initialFirstResponder = field;

    [alert beginSheetModalForWindow:self.editorWindow completionHandler:^(NSModalResponse response) {
        if (response != NSAlertFirstButtonReturn)
        {
            return;
        }

        NSInteger target = field.integerValue;
        NSString * text = textView.string;
        NSUInteger index = 0;
        NSInteger line = 1;

        while ((line < target) && (index < text.length))
        {
            NSRange found = [text rangeOfString:@"\n" options:0 range:NSMakeRange(index, text.length - index)];
            if (found.location == NSNotFound)
            {
                index = text.length;
                break;
            }
            index = NSMaxRange(found);
            line++;
        }

        textView.selectedRange = NSMakeRange(index, 0);
        [textView scrollRangeToVisible:NSMakeRange(index, 0)];
        [self.editorWindow makeFirstResponder:textView];
    }];
}

//==================================================================================
//	line editing: auto-indent, indent, outdent, comment
//==================================================================================

// Replaces the whole lines touched by the selection with transformed text.

- (void)transformSelectedLinesInTextView:(NSTextView *)textView withBlock:(NSString *(^)(NSString * line))block
{
    NSString * text = textView.string;
    NSRange selection = textView.selectedRange;
    NSRange lineRange = [text lineRangeForRange:selection];

    // a selection that ends just after a newline does not include the next line
    if ((selection.length > 0) && ([text characterAtIndex:NSMaxRange(selection) - 1] == '\n'))
    {
        lineRange = [text lineRangeForRange:NSMakeRange(selection.location, selection.length - 1)];
    }

    NSString * original = [text substringWithRange:lineRange];
    NSMutableString * result = [NSMutableString string];

    [original enumerateSubstringsInRange:NSMakeRange(0, original.length) options:NSStringEnumerationByLines | NSStringEnumerationSubstringNotRequired
            usingBlock:^(NSString * substring, NSRange substringRange, NSRange enclosingRange, BOOL * stop) {
        NSString * line = [original substringWithRange:enclosingRange];
        BOOL hasNewline = [line hasSuffix:@"\n"];
        NSString * body = hasNewline ? [line substringToIndex:line.length - 1] : line;
        [result appendString:block(body)];
        if (hasNewline)
        {
            [result appendString:@"\n"];
        }
    }];

    if ([result isEqualToString:original])
    {
        return;
    }

    if ([textView shouldChangeTextInRange:lineRange replacementString:result])
    {
        [textView replaceCharactersInRange:lineRange withString:result];
        [textView didChangeText];
        textView.selectedRange = NSMakeRange(lineRange.location, result.length);
    }
}

- (IBAction)indentSelectionAction:(id)sender
{
    [self transformSelectedLinesInTextView:self.windowTextView withBlock:^NSString *(NSString * line) {
        return (line.length > 0) ? [kEditorIndentUnit stringByAppendingString:line] : line;
    }];
}

- (IBAction)outdentSelectionAction:(id)sender
{
    [self transformSelectedLinesInTextView:self.windowTextView withBlock:^NSString *(NSString * line) {
        if ([line hasPrefix:kEditorIndentUnit])
        {
            return [line substringFromIndex:kEditorIndentUnit.length];
        }
        if ([line hasPrefix:@"\t"] || [line hasPrefix:@" "])
        {
            return [line substringFromIndex:1];
        }
        return line;
    }];
}

- (IBAction)toggleCommentAction:(id)sender
{
    NSTextView * textView = self.windowTextView;
    NSString * text = textView.string;
    NSRange lineRange = [text lineRangeForRange:textView.selectedRange];
    NSString * selectedLines = [text substringWithRange:lineRange];

    BOOL allCommented = YES;
    BOOL anyText = NO;

    for (NSString * line in [selectedLines componentsSeparatedByString:@"\n"])
    {
        NSString * trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (trimmed.length == 0)
        {
            continue;
        }
        anyText = YES;
        if ([trimmed hasPrefix:@"//"] == NO)
        {
            allCommented = NO;
        }
    }

    BOOL removing = (anyText && allCommented);

    [self transformSelectedLinesInTextView:textView withBlock:^NSString *(NSString * line) {
        NSUInteger indentLength = 0;
        while ((indentLength < line.length) && ([line characterAtIndex:indentLength] == ' ' || [line characterAtIndex:indentLength] == '\t'))
        {
            indentLength++;
        }
        NSString * indent = [line substringToIndex:indentLength];
        NSString * rest = [line substringFromIndex:indentLength];

        if (rest.length == 0)
        {
            return line;
        }
        if (removing)
        {
            if ([rest hasPrefix:@"// "])
            {
                rest = [rest substringFromIndex:3];
            }
            else if ([rest hasPrefix:@"//"])
            {
                rest = [rest substringFromIndex:2];
            }
            return [indent stringByAppendingString:rest];
        }
        return [[indent stringByAppendingString:@"// "] stringByAppendingString:rest];
    }];
}

// the window's text view only: Return keeps the indent, Tab and Shift-Tab indent and outdent
- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector
{
    if (textView != self.windowTextView)
    {
        return NO;
    }

    if (commandSelector == @selector(insertNewline:))
    {
        NSString * text = textView.string;
        NSRange selection = textView.selectedRange;
        NSRange lineRange = [text lineRangeForRange:NSMakeRange(selection.location, 0)];

        NSUInteger indentLength = 0;
        while ((lineRange.location + indentLength < selection.location)
                && ([text characterAtIndex:lineRange.location + indentLength] == ' '
                || [text characterAtIndex:lineRange.location + indentLength] == '\t'))
        {
            indentLength++;
        }
        NSString * indent = [text substringWithRange:NSMakeRange(lineRange.location, indentLength)];

        unichar before = 0;
        NSInteger back = (NSInteger)selection.location - 1;
        while ((back >= (NSInteger)lineRange.location) && ([text characterAtIndex:back] == ' '))
        {
            back--;
        }
        if (back >= (NSInteger)lineRange.location)
        {
            before = [text characterAtIndex:back];
        }

        unichar after = (NSMaxRange(selection) < text.length) ? [text characterAtIndex:NSMaxRange(selection)] : 0;
        BOOL opens = (before == '{') || (before == '(') || (before == '[');
        BOOL closesNext = (after == '}') || (after == ')') || (after == ']');

        NSString * insertion;
        NSUInteger caretOffset;

        if (opens && closesNext)
        {
            NSString * inner = [NSString stringWithFormat:@"\n%@%@", indent, kEditorIndentUnit];
            insertion = [NSString stringWithFormat:@"%@\n%@", inner, indent];
            caretOffset = inner.length;
        }
        else
        {
            insertion = [NSString stringWithFormat:@"\n%@%@", indent, opens ? kEditorIndentUnit : @""];
            caretOffset = insertion.length;
        }

        if ([textView shouldChangeTextInRange:selection replacementString:insertion])
        {
            [textView replaceCharactersInRange:selection withString:insertion];
            [textView didChangeText];
            textView.selectedRange = NSMakeRange(selection.location + caretOffset, 0);
            [textView scrollRangeToVisible:textView.selectedRange];
        }
        return YES;
    }

    if (commandSelector == @selector(insertTab:))
    {
        NSRange selection = textView.selectedRange;
        BOOL multiLine = (selection.length > 0)
                && ([[textView.string substringWithRange:selection] rangeOfString:@"\n"].location != NSNotFound);

        if (multiLine)
        {
            [self indentSelectionAction:textView];
        }
        else
        {
            [textView insertText:kEditorIndentUnit replacementRange:selection];
        }
        return YES;
    }

    if (commandSelector == @selector(insertBacktab:))
    {
        [self outdentSelectionAction:textView];
        return YES;
    }

    return NO;
}

//==================================================================================
//	markEdited
//==================================================================================

- (void)markEdited
{
    if (self.loadingCode == NO)
    {
        [self setCodeIsEdited:YES];
    }
}

//==================================================================================
//	undoManagerForTextView:
//==================================================================================

// Typing is not in the Undo list of the document, because the document can replace the code. The panel and the
// window show the same text, so they share the list.
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view
{
    if (self.codeUndoManager == NULL)
    {
        self.codeUndoManager = [[NSUndoManager alloc] init];
    }
    return self.codeUndoManager;
}

//==================================================================================
//	textDidChange:
//==================================================================================

- (void)textDidChange:(NSNotification *)notification
{
    // text inserted by other means (paste, dictation, accessibility) may carry another font
    NSTextStorage * storage = self.codeTextView.textStorage;
    NSFont * codeFont = self.codeFont;
    if ((codeFont != NULL) && (storage.length > 0))
    {
        NSRange effective;
        NSFont * firstFont = [storage attribute:NSFontAttributeName atIndex:0 effectiveRange:&effective];
        if ((effective.length != storage.length) || (firstFont.pointSize != codeFont.pointSize) || ([firstFont.fontName isEqualToString:codeFont.fontName] == NO))
        {
            NSRange selection = ((NSTextView *)notification.object).selectedRange;
            [storage addAttribute:NSFontAttributeName value:codeFont range:NSMakeRange(0, storage.length)];
            [storage addAttribute:NSForegroundColorAttributeName value:[NSColor textColor] range:NSMakeRange(0, storage.length)];
            ((NSTextView *)notification.object).selectedRange = selection;
        }
    }

    [self updateWindowPosition];
    [self applySyntaxColoring];
    [self scheduleSyntaxCheck];
    [self markEdited];
}

//==================================================================================
//	controlTextDidChange:
//==================================================================================

- (void)controlTextDidChange:(NSNotification *)notification
{
    if (notification.object == self.urlTextField)
    {
        // typing a URL that is not a known one switches the pickers to Other URL
        [self selectPopUpsForURL:self.urlTextField.stringValue];
        [self updateEmbedControls];
        [self markEdited];
    }
}

//==================================================================================
//	modeAction:
//==================================================================================

- (IBAction)modeAction:(id)sender
{
    [self showModeLibrary:[self isLibraryMode]];
    [self markEdited];
}

//==================================================================================
//	libraryPopUpAction:
//==================================================================================

- (IBAction)libraryPopUpAction:(id)sender
{
    [self populateVersionPopUp];

    if ([self libraryNamed:self.libraryPopUp.titleOfSelectedItem] != NULL)
    {
        [self setURLFieldFromPopUps];
    }
    // Other URL keeps the text in the URL field for the user to change

    [self updateEmbedControls];
    [self markEdited];
}

//==================================================================================
//	versionPopUpAction:
//==================================================================================

- (IBAction)versionPopUpAction:(id)sender
{
    [self setURLFieldFromPopUps];
    [self updateEmbedControls];
    [self markEdited];
}

//==================================================================================
//	beginEditForXMLElement:domElement:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement domElement:newPluginTargetDOMElement];

    [self loadCodeFromTargetElement];

    return result;
}

//==================================================================================
//	beginEditForXMLElement:domElement:attributeName:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
        attributeName:(NSString *)newAttributeName
        existingValue:(NSString *)existingValue
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement domElement:newPluginTargetDOMElement
            attributeName:newAttributeName existingValue:existingValue];

    [self loadCodeFromTargetElement];

    return result;
}

//==================================================================================
//	attributesDidChange
//==================================================================================

- (void)attributesDidChange
{
    [self loadCodeFromTargetElement];
}

//==================================================================================
//	removeAllChildrenOfElement:
//==================================================================================

- (void)removeAllChildrenOfElement:(NSXMLElement *)element
{
    while (element.childCount > 0)
    {
        [element removeChildAtIndex:0];
    }
}

//==================================================================================
//	hrefAttributeNameForElement:
//==================================================================================

// Uses xlink:href when the document declares the xlink prefix, as the SVG.js demo does,
// and plain href (SVG 2) otherwise, so the file stays well formed.

- (NSString *)hrefAttributeNameForElement:(NSXMLElement *)scriptElement
{
    NSXMLNode * existing = [self hrefAttributeNodeForElement:scriptElement];

    if (existing != NULL)
    {
        return existing.name;
    }

    NSXMLElement * rootElement = scriptElement.rootDocument.rootElement;

    if ([rootElement namespaceForPrefix:@"xlink"] != NULL)
    {
        return @"xlink:href";
    }

    return @"href";
}

//==================================================================================
//	changeScriptElement:toCopy:
//==================================================================================

// Changes the document in one Undo step and runs the scripts again
- (BOOL)changeScriptElement:(NSXMLElement *)scriptElement toCopy:(NSXMLElement *)changedCopy
{
    NSArray * oldState = self.loadedState;
    BOOL isChanged = ([[self stateOfScriptElement:changedCopy] isEqualToArray:[self stateOfScriptElement:scriptElement]] == NO);

    // The document tells this panel about the change, so it has to know the new state before
    self.loadedState = [self stateOfScriptElement:changedCopy];
    [self setCodeIsEdited:NO];

    if ([self.macSVGPluginCallbacks changeElementsToCopies:@[changedCopy] actionName:@"Edit Script"] == NO)
    {
        self.loadedState = oldState;
        [self setCodeIsEdited:YES];
        self.statusTextField.stringValue = @"The script in the document could not be changed.";
        return NO;
    }

    if (isChanged == NO)
    {
        [self updateDocumentViews];
    }
    [self scheduleRuntimeCheck];
    return YES;
}

//==================================================================================
//	applyAction:
//==================================================================================

- (IBAction)applyAction:(id)sender
{
    NSXMLElement * scriptElement = [self targetElement];

    if (scriptElement == NULL)
    {
        self.statusTextField.stringValue = @"The script is not in the document any more.";
        return;
    }

    if (self.downloadInProgress == YES)
    {
        return;
    }

    if (([self isLibraryMode] == YES) && (self.embedCheckBox.state == NSControlStateValueOn))
    {
        [self embedSelectedLibrary];
        return;
    }

    NSXMLElement * changedCopy = [scriptElement copy];

    if ([self isLibraryMode] == YES)
    {
        NSString * url = [self.urlTextField.stringValue stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];

        // a script with a link should not also hold code
        [self removeAllChildrenOfElement:changedCopy];

        NSXMLNode * hrefAttributeNode = [self hrefAttributeNodeForElement:changedCopy];
        if (hrefAttributeNode != NULL)
        {
            hrefAttributeNode.stringValue = url;
        }
        else
        {
            [changedCopy addAttribute:[NSXMLNode attributeWithName:[self hrefAttributeNameForElement:scriptElement] stringValue:url]];
        }
    }
    else
    {
        // switching from a link to inline code removes the link
        [changedCopy removeAttributeForName:@"xlink:href"];
        [changedCopy removeAttributeForName:@"href"];

        NSString * newCode = self.codeTextView.string;
        if ([newCode isEqualToString:[self scriptCodeForElement:changedCopy]] == NO)
        {
            [self removeAllChildrenOfElement:changedCopy];
            [self addCode:newCode toScriptElement:changedCopy];
        }
    }

    if ([self changeScriptElement:scriptElement toCopy:changedCopy] == NO)
    {
        return;
    }

    // a link or inline code replaces any embedded copy
    self.embeddedLibraryName = NULL;
    self.embeddedLibraryVersion = NULL;
    [self.modeControl setEnabled:YES forSegment:0];
    [self showModeLibrary:[self isLibraryMode]];

    self.statusTextField.stringValue = @"Applied.";

    if ([self isLibraryMode] == YES)
    {
        [self checkLoadedAfterDelay];
    }
}

//==================================================================================
//	unappliedText
//==================================================================================

- (NSString *)unappliedText
{
    NSXMLElement * scriptElement = [self targetElement];
    if ((self.codeIsEdited == NO) || (scriptElement == NULL))
    {
        return nil;
    }
    if ([self isLibraryMode])
    {
        NSString * url = self.urlTextField.stringValue;
        BOOL isLinked = (self.embedCheckBox.state == NSControlStateValueOff)
                && [url isEqualToString:[self hrefAttributeNodeForElement:scriptElement].stringValue];
        return isLinked ? nil : url;
    }
    // typed and taken back
    NSString * code = self.codeTextView.string;
    BOOL isInDocument = ([self hrefAttributeNodeForElement:scriptElement] == NULL)
            && [code isEqualToString:[self scriptCodeForElement:scriptElement]];
    return isInDocument ? nil : [code copy];
}

- (BOOL)applyUnappliedText
{
    [self applyAction:nil];
    return (self.codeIsEdited == NO);      // embedding a library first downloads it
}

//==================================================================================
//	revertAction:
//==================================================================================

- (IBAction)revertAction:(id)sender
{
    self.codeIsEdited = NO;
    self.loadedState = NULL;
    [self loadCodeFromTargetElement];
}

//==================================================================================
//	runAgainAction:
//==================================================================================

- (IBAction)runAgainAction:(id)sender
{
    // reloads the document in the web view, so scripts start again from the beginning
    BOOL wasEdited = self.codeIsEdited;

    [self updateDocumentViews];
    [self scheduleRuntimeCheck];

    if (wasEdited == YES)
    {
        self.statusTextField.stringValue = @"Ran the applied script. Edits above are not applied yet.";
    }
    else if ([self isLibraryMode] == YES)
    {
        [self checkLoadedAfterDelay];
    }
}

//==================================================================================
//	applySyntaxColoring
//==================================================================================

// Colours the code with temporary attributes, so the stored text, its undo history
// and the saved file are not affected.  One pass; the first alternative that
// matches at a position wins, so "//" inside a string stays part of the string.

- (void)applySyntaxColoring
{
    static NSRegularExpression * tokenExpression = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString * keywords = @"break|case|catch|class|const|continue|debugger|default|delete|do|else|export|extends|"
                "finally|for|function|if|import|in|instanceof|let|new|return|super|switch|this|throw|try|typeof|var|void|"
                "while|with|yield|async|await|of|true|false|null|undefined";
        NSString * pattern = [NSString stringWithFormat:
                @"(//[^\\n]*)|(/\\*[\\s\\S]*?\\*/)|(\"(?:\\\\.|[^\"\\\\\\n])*\")|('(?:\\\\.|[^'\\\\\\n])*')|(`(?:\\\\.|[^`\\\\])*`)|\\b(%@)\\b|(\\b\\d+(?:\\.\\d+)?\\b)", keywords];
        tokenExpression = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    });

    NSTextView * textView = self.codeTextView;
    NSArray * layoutManagers = textView.textStorage.layoutManagers;
    NSString * text = textView.string;
    NSRange fullRange = NSMakeRange(0, text.length);

    for (NSLayoutManager * layoutManager in layoutManagers)
    {
        [layoutManager removeTemporaryAttribute:NSForegroundColorAttributeName forCharacterRange:fullRange];
    }

    if (tokenExpression == NULL)
    {
        return;
    }

    NSArray * groupColors = @[
        [NSColor secondaryLabelColor],      // 1 line comment
        [NSColor secondaryLabelColor],      // 2 block comment
        [NSColor systemRedColor],           // 3 double quoted string
        [NSColor systemRedColor],           // 4 single quoted string
        [NSColor systemRedColor],           // 5 template string
        [NSColor systemPurpleColor],        // 6 keyword
        [NSColor systemBlueColor]           // 7 number
    ];

    [tokenExpression enumerateMatchesInString:text options:0 range:fullRange
            usingBlock:^(NSTextCheckingResult * match, NSMatchingFlags flags, BOOL * stop)
    {
        for (NSUInteger group = 1; group <= groupColors.count; group++)
        {
            NSRange groupRange = [match rangeAtIndex:group];
            if (groupRange.location != NSNotFound)
            {
                for (NSLayoutManager * layoutManager in layoutManagers)
                {
                    [layoutManager addTemporaryAttribute:NSForegroundColorAttributeName
                            value:groupColors[group - 1] forCharacterRange:groupRange];
                }
                break;
            }
        }
    }];
}

//==================================================================================
//	scheduleRuntimeCheck
//==================================================================================

// After the drawing reloads, the script has run.  Reads the errors that macSVG's web view
// collected (see SVGWebKitController) and shows them with the syntax message.  The check
// runs twice, because a linked library may load a moment after the page.

- (void)scheduleRuntimeCheck
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runRuntimeCheck) object:NULL];
    [self performSelector:@selector(runRuntimeCheck) withObject:NULL afterDelay:1.5];
    [self performSelector:@selector(runRuntimeCheck) withObject:NULL afterDelay:4.0];
}

//==================================================================================
//	runRuntimeCheck
//==================================================================================

- (void)runRuntimeCheck
{
    // edited code has not been run yet, so its syntax message is the current one
    if (([self isLibraryMode] == YES) || (self.codeIsEdited == YES) || (self.svgWebView == NULL))
    {
        return;
    }

    NSString * json = [self.svgWebView stringByEvaluatingJavaScriptFromString:
            @"JSON.stringify(window.__macSVGScriptErrors || null)"];

    if ((json.length == 0) || [json isEqualToString:@"null"])
    {
        return;
    }

    NSArray * errors = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
            options:0 error:NULL];

    if ([errors isKindOfClass:[NSArray class]] == NO)
    {
        return;
    }

    if (errors.count == 0)
    {
        // a library that has not arrived yet holds up the scripts after it
        if ([[self.svgWebView stringByEvaluatingJavaScriptFromString:@"document.readyState"] isEqualToString:@"loading"])
        {
            if ([self.syntaxTextField.stringValue hasPrefix:@"Syntax looks fine"] || [self.syntaxTextField.stringValue hasPrefix:@"Run-time"])
            {
                self.syntaxTextField.stringValue = @"Syntax looks fine. The drawing is still loading, so the script may not have run yet.";
                self.syntaxTextField.textColor = [NSColor secondaryLabelColor];
            }
            [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runRuntimeCheck) object:NULL];
            [self performSelector:@selector(runRuntimeCheck) withObject:NULL afterDelay:2.0];
            return;
        }

        // keep a syntax error that is already shown
        if ([self.syntaxTextField.stringValue hasPrefix:@"Syntax looks fine"] || [self.syntaxTextField.stringValue hasPrefix:@"Run-time"])
        {
            self.syntaxTextField.stringValue = @"Syntax looks fine. The script ran without errors.";
            self.syntaxTextField.textColor = [NSColor secondaryLabelColor];
        }
        return;
    }

    NSString * message = [errors.firstObject objectForKey:@"message"] ?: @"unknown error";
    NSString * text = [NSString stringWithFormat:@"Run-time error: %@", message];

    if (errors.count > 1)
    {
        text = [text stringByAppendingFormat:@" (and %lu more)", (unsigned long)(errors.count - 1)];
    }

    self.syntaxTextField.stringValue = text;
    self.syntaxTextField.textColor = [NSColor systemRedColor];
}

//==================================================================================
//	scheduleSyntaxCheck
//==================================================================================

- (void)scheduleSyntaxCheck
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSyntaxCheck) object:NULL];
    [self performSelector:@selector(runSyntaxCheck) withObject:NULL afterDelay:0.6];
}

//==================================================================================
//	runSyntaxCheck
//==================================================================================

// Parses the code with the Function constructor in the page's JavaScript engine.
// Creating a function compiles it but never runs it, so the check has no side effects.

- (void)runSyntaxCheck
{
    if ([self isLibraryMode] == YES)
    {
        return;
    }

    NSString * code = self.codeTextView.string;

    if ([code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0)
    {
        self.syntaxTextField.stringValue = @"";
        return;
    }

    NSData * jsonData = [NSJSONSerialization dataWithJSONObject:@[code] options:0 error:NULL];
    NSString * jsonArray = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];

    if (jsonArray == NULL)
    {
        return;
    }

    NSString * script = [NSString stringWithFormat:
            @"(function(a){try{new Function(a[0]);return '';}catch(e){return e.name+': '+e.message+'|'+(e.line||'');}})(%@)",
            jsonArray];

    NSString * answer = [self.svgWebView stringByEvaluatingJavaScriptFromString:script];

    if (answer.length == 0)
    {
        self.syntaxTextField.stringValue = @"Syntax looks fine.";
        self.syntaxTextField.textColor = [NSColor secondaryLabelColor];
        return;
    }

    NSArray * parts = [answer componentsSeparatedByString:@"|"];
    NSString * message = parts.firstObject;
    NSInteger line = (parts.count > 1) ? [parts[1] integerValue] : 0;

    if (line > 0)
    {
        // the engine counts the lines of the wrapper that the Function constructor adds
        NSInteger codeLine = line - SYNTAX_CHECK_LINE_OFFSET;
        if (codeLine < 1)
        {
            codeLine = 1;
        }
        message = [NSString stringWithFormat:@"%@ (line %ld)", message, (long)codeLine];
    }

    self.syntaxTextField.stringValue = message;
    self.syntaxTextField.textColor = [NSColor systemRedColor];
}

//==================================================================================
//	elementIDs
//==================================================================================

// Returns an array of dictionaries with "id" and "tag", in document order.

- (NSArray *)elementIDs
{
    NSMutableArray * result = [NSMutableArray array];
    NSXMLDocument * xmlDocument = [self.macSVGDocument svgXmlDocument];

    NSArray * elements = [xmlDocument nodesForXPath:@"//*[@id]" error:NULL];

    for (NSXMLElement * element in elements)
    {
        NSString * identifier = [element attributeForName:@"id"].stringValue;
        if (identifier.length > 0)
        {
            [result addObject:@{@"id": identifier, @"tag": element.name ?: @""}];
        }
    }

    return result;
}

//==================================================================================
//	linkedLibraryNames
//==================================================================================

// Names of the known libraries that a script element in the document links to.

- (NSSet *)linkedLibraryNames
{
    NSMutableSet * names = [NSMutableSet set];
    NSXMLDocument * xmlDocument = [self.macSVGDocument svgXmlDocument];

    NSArray * scripts = [xmlDocument nodesForXPath:@"//*[local-name()='script']" error:NULL];

    for (NSXMLElement * scriptElement in scripts)
    {
        NSString * href = [self hrefAttributeNodeForElement:scriptElement].stringValue;

        for (NSDictionary * library in self.knownLibraries)
        {
            NSArray * templateParts = [library[@"template"] componentsSeparatedByString:@"%@"];
            if ((href.length > 0) && [href hasPrefix:templateParts.firstObject] && [href hasSuffix:templateParts.lastObject])
            {
                [names addObject:library[@"name"]];
            }
        }
    }

    return names;
}

//==================================================================================
//	snippets
//==================================================================================

// Each snippet is for one library or, with no "library" key, plain JavaScript.
// ELEMENT_ID is replaced by an id from the document.

- (NSArray *)snippets
{
    return @[
        @{@"title": @"Animate with requestAnimationFrame",
          @"code": @"var el = document.getElementById('ELEMENT_ID');\n"
                    "function frame(time) {\n"
                    "  var angle = (time / 20) % 360;\n"
                    "  el.setAttribute('transform', 'rotate(' + angle + ' 240 180)');\n"
                    "  requestAnimationFrame(frame);\n"
                    "}\n"
                    "requestAnimationFrame(frame);\n"},
        @{@"title": @"Click handler",
          @"code": @"document.getElementById('ELEMENT_ID').addEventListener('click', function (event) {\n"
                    "  event.target.setAttribute('fill', '#e63946');\n"
                    "});\n"},
        @{@"title": @"Animate element", @"library": @"SVG.js",
          @"code": @"var el = SVG('#ELEMENT_ID');\n"
                    "el.animate({duration: 2000, ease: '<>'})\n"
                    "  .move(100, 50)\n"
                    "  .loop(Infinity, true);\n"},
        @{@"title": @"Bind data to circles", @"library": @"D3",
          @"code": @"var svg = d3.select('svg');\n"
                    "svg.selectAll('circle.dot')\n"
                    "  .data([30, 80, 45, 60])\n"
                    "  .enter().append('circle')\n"
                    "  .attr('class', 'dot')\n"
                    "  .attr('cx', function (d, i) { return 60 + i * 80; })\n"
                    "  .attr('cy', 180)\n"
                    "  .attr('r', function (d) { return d / 2; })\n"
                    "  .attr('fill', '#fca311');\n"},
        @{@"title": @"Tween element", @"library": @"GSAP",
          @"code": @"gsap.to('#ELEMENT_ID', {duration: 2, x: 100, rotation: 360, repeat: -1, yoyo: true, ease: 'power1.inOut'});\n"},
        @{@"title": @"Animate element", @"library": @"Anime.js",
          @"code": @"anime({targets: '#ELEMENT_ID', translateX: 100, rotate: '1turn', duration: 2000,\n"
                    "  loop: true, direction: 'alternate', easing: 'easeInOutSine'});\n"},
        @{@"title": @"Animate element", @"library": @"Snap.svg",
          @"code": @"var s = Snap('svg');\n"
                    "var el = s.select('#ELEMENT_ID');\n"
                    "el.animate({opacity: 0.3}, 2000);\n"}
    ];
}

//==================================================================================
//	menuNeedsUpdate:
//==================================================================================

// The Insert menus are rebuilt each time they open, so they match the document.

- (void)menuNeedsUpdate:(NSMenu *)menu
{
    if ((menu == self.idPopUp.menu) || (menu == self.windowIDPopUp.menu))
    {
        while (menu.numberOfItems > 1)
        {
            [menu removeItemAtIndex:1];
        }

        NSArray * ids = [self elementIDs];

        if (ids.count == 0)
        {
            NSMenuItem * emptyItem = [menu addItemWithTitle:@"No elements with an id" action:NULL keyEquivalent:@""];
            emptyItem.enabled = NO;
        }

        for (NSDictionary * entry in ids)
        {
            NSString * title = [NSString stringWithFormat:@"%@  (%@)", entry[@"id"], entry[@"tag"]];
            NSMenuItem * item = [menu addItemWithTitle:title action:@selector(insertIDMenuAction:) keyEquivalent:@""];
            item.target = self;
            item.representedObject = entry[@"id"];
        }
    }
    else if ((menu == self.snippetPopUp.menu) || (menu == self.windowSnippetPopUp.menu))
    {
        while (menu.numberOfItems > 1)
        {
            [menu removeItemAtIndex:1];
        }

        NSSet * linked = [self linkedLibraryNames];

        for (NSDictionary * snippet in [self snippets])
        {
            NSString * library = snippet[@"library"];

            if ((library != NULL) && ([linked containsObject:library] == NO))
            {
                continue;       // only offer library snippets for libraries the document links
            }

            NSString * title = (library != NULL) ? [NSString stringWithFormat:@"%@ (%@)", snippet[@"title"], library] : snippet[@"title"];
            NSMenuItem * item = [menu addItemWithTitle:title action:@selector(insertSnippetMenuAction:) keyEquivalent:@""];
            item.target = self;
            item.representedObject = snippet[@"code"];
        }
    }
}

//==================================================================================
//	insertTextAtCaret:
//==================================================================================

- (void)insertTextAtCaret:(NSString *)text
{
    NSTextView * textView = (self.editorWindow.isVisible == YES) ? self.windowTextView : self.codeTextView;
    NSRange range = textView.selectedRange;

    if ([textView shouldChangeTextInRange:range replacementString:text])
    {
        [textView replaceCharactersInRange:range withString:text];
        [textView didChangeText];
        [textView.window makeFirstResponder:textView];
    }
}

//==================================================================================
//	insertIDMenuAction:
//==================================================================================

- (void)insertIDMenuAction:(NSMenuItem *)sender
{
    NSString * identifier = sender.representedObject;
    BOOL usesSVGJS = [[self linkedLibraryNames] containsObject:@"SVG.js"];

    NSString * text = usesSVGJS
            ? [NSString stringWithFormat:@"SVG('#%@')", identifier]
            : [NSString stringWithFormat:@"document.getElementById('%@')", identifier];

    [self insertTextAtCaret:text];
    [self.idPopUp selectItemAtIndex:0];
    [self.windowIDPopUp selectItemAtIndex:0];
}

//==================================================================================
//	insertSnippetMenuAction:
//==================================================================================

- (void)insertSnippetMenuAction:(NSMenuItem *)sender
{
    NSString * code = sender.representedObject;
    NSString * identifier = [[self elementIDs].firstObject objectForKey:@"id"] ?: @"myShape";

    code = [code stringByReplacingOccurrencesOfString:@"ELEMENT_ID" withString:identifier];

    [self insertTextAtCaret:code];
    [self.snippetPopUp selectItemAtIndex:0];
    [self.windowSnippetPopUp selectItemAtIndex:0];
}

//==================================================================================
//	textView:completions:forPartialWordRange:indexOfSelectedItem:
//==================================================================================

// Press Esc (or F5) in the code view after typing the start of an id, for example
// after "#" or "getElementById('", to complete it from the ids in the document.

- (NSArray<NSString *> *)textView:(NSTextView *)textView completions:(NSArray<NSString *> *)words
        forPartialWordRange:(NSRange)charRange indexOfSelectedItem:(NSInteger *)index
{
    NSString * prefix = [textView.string substringWithRange:charRange];
    NSMutableArray * matches = [NSMutableArray array];

    for (NSDictionary * entry in [self elementIDs])
    {
        NSString * identifier = entry[@"id"];
        if ((prefix.length == 0) || [identifier hasPrefix:prefix])
        {
            [matches addObject:identifier];
        }
    }

    return matches;
}

//==================================================================================
//	addCode:toScriptElement:
//==================================================================================

// Stores code as CDATA, which keeps characters like < and & readable in the file.
// "]]>" cannot appear inside one CDATA section, so the code is split there into
// several adjacent sections (read back together, they give the same text).

- (void)addCode:(NSString *)code toScriptElement:(NSXMLElement *)scriptElement
{
    NSString * remaining = code;

    while (remaining.length > 0)
    {
        NSRange endRange = [remaining rangeOfString:@"]]>"];
        NSString * chunk = remaining;
        NSString * rest = @"";

        if (endRange.location != NSNotFound)
        {
            NSUInteger splitIndex = endRange.location + 2;      // after "]]", the ">" starts the next section
            chunk = [remaining substringToIndex:splitIndex];
            rest = [remaining substringFromIndex:splitIndex];
        }

        NSXMLNode * cdataNode = [[NSXMLNode alloc] initWithKind:NSXMLTextKind options:NSXMLNodeIsCDATA];
        cdataNode.stringValue = chunk;
        [scriptElement addChild:cdataNode];

        remaining = rest;
    }
}

//==================================================================================
//	parseEmbedMarkerInCode:name:version:
//==================================================================================

// An embedded copy starts with "/* macSVG embedded library: NAME VERSION | URL | sha256 HASH */".

- (BOOL)parseEmbedMarkerInCode:(NSString *)code name:(NSString **)nameOut version:(NSString **)versionOut
{
    NSString * head = (code.length > 400) ? [code substringToIndex:400] : code;
    head = [head stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    if ([head hasPrefix:kEmbedMarkerPrefix] == NO)
    {
        return NO;
    }

    NSString * afterPrefix = [head substringFromIndex:kEmbedMarkerPrefix.length];
    NSRange barRange = [afterPrefix rangeOfString:@" |"];

    if (barRange.location == NSNotFound)
    {
        return NO;
    }

    NSString * nameAndVersion = [afterPrefix substringToIndex:barRange.location];
    NSRange spaceRange = [nameAndVersion rangeOfString:@" " options:NSBackwardsSearch];

    if (spaceRange.location == NSNotFound)
    {
        return NO;
    }

    NSString * name = [nameAndVersion substringToIndex:spaceRange.location];
    NSString * version = [nameAndVersion substringFromIndex:spaceRange.location + 1];

    if ([self libraryNamed:name] == NULL)
    {
        return NO;
    }

    if (nameOut != NULL)
    {
        *nameOut = name;
    }
    if (versionOut != NULL)
    {
        *versionOut = version;
    }
    return YES;
}

//==================================================================================
//	updateEmbedControls
//==================================================================================

- (void)updateEmbedControls
{
    NSDictionary * library = [self libraryNamed:self.libraryPopUp.titleOfSelectedItem];

    if (library == NULL)
    {
        self.embedCheckBox.enabled = NO;
        self.embedCheckBox.state = NSControlStateValueOff;
        self.embedSizeTextField.stringValue = @"Embedding is only offered for the libraries in the list.";
        return;
    }

    self.embedCheckBox.enabled = YES;

    NSString * version = self.versionPopUp.titleOfSelectedItem;
    NSNumber * bytes = library[@"bytes"][version];
    double kilobytes = bytes.doubleValue / 1000.0;

    if (self.embedCheckBox.state == NSControlStateValueOn)
    {
        self.embedSizeTextField.stringValue = [NSString stringWithFormat:
                @"Adds about %.0f KB to the file. Needs no internet connection.", kilobytes];
    }
    else
    {
        self.embedSizeTextField.stringValue = [NSString stringWithFormat:
                @"Off: the file links to the library (about %.0f KB if embedded).", kilobytes];
    }
}

//==================================================================================
//	embedCheckBoxAction:
//==================================================================================

- (IBAction)embedCheckBoxAction:(id)sender
{
    [self updateEmbedControls];
    [self markEdited];
}

//==================================================================================
//	embedSelectedLibrary
//==================================================================================

// Asks first, then downloads the chosen library from its pinned URL, checks it against
// the SHA-256 fingerprint stored in this plug-in, and embeds it as inline script code.

- (void)embedSelectedLibrary
{
    NSXMLElement * scriptElement = [self targetElement];
    NSDictionary * library = [self libraryNamed:self.libraryPopUp.titleOfSelectedItem];
    NSString * version = self.versionPopUp.titleOfSelectedItem;

    if ((scriptElement == NULL) || (library == NULL) || (version == NULL))
    {
        return;
    }

    // already holds this exact copy: nothing to do
    if ([self.embeddedLibraryName isEqualToString:library[@"name"]] && [self.embeddedLibraryVersion isEqualToString:version])
    {
        [self setCodeIsEdited:NO];
        self.statusTextField.stringValue = @"Already embedded.";
        return;
    }

    NSString * urlString = [self urlForLibrary:library version:version];
    NSURL * url = [NSURL URLWithString:urlString];
    NSString * expectedHash = library[@"sha256"][version];
    double kilobytes = [library[@"bytes"][version] doubleValue] / 1000.0;

    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = [NSString stringWithFormat:@"Embed %@ %@ in this file?", library[@"name"], version];
    alert.informativeText = [NSString stringWithFormat:
            @"macSVG will download about %.0f KB from %@ and store it inside the SVG file, so the file works "
            "without an internet connection but becomes larger. The download is checked against a SHA-256 "
            "fingerprint stored in macSVG.", kilobytes, url.host];
    [alert addButtonWithTitle:@"Download and Embed"];
    [alert addButtonWithTitle:@"Cancel"];

    if ([alert runModal] != NSAlertFirstButtonReturn)
    {
        self.statusTextField.stringValue = @"Embedding cancelled.";
        return;
    }

    self.downloadInProgress = YES;
    self.stateBeforeDownload = [self stateOfScriptElement:scriptElement];
    self.applyButton.enabled = NO;
    self.statusTextField.stringValue = @"Downloading…";

    NSURLRequest * request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
            timeoutInterval:30.0];

    NSURLSessionDataTask * task = [[NSURLSession sharedSession] dataTaskWithRequest:request
            completionHandler:^(NSData * data, NSURLResponse * response, NSError * error)
    {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self finishDownloadedData:data response:response error:error
                    library:library version:version urlString:urlString expectedHash:expectedHash
                    forElement:scriptElement];
        });
    }];

    [task resume];
}

//==================================================================================
//	sha256HexForData:
//==================================================================================

- (NSString *)sha256HexForData:(NSData *)data
{
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);

    NSMutableString * hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int index = 0; index < CC_SHA256_DIGEST_LENGTH; index++)
    {
        [hex appendFormat:@"%02x", digest[index]];
    }
    return hex;
}

//==================================================================================
//	finishDownloadedData:response:error:library:version:urlString:expectedHash:forElement:
//==================================================================================

- (void)finishDownloadedData:(NSData *)data response:(NSURLResponse *)response error:(NSError *)error
        library:(NSDictionary *)library version:(NSString *)version urlString:(NSString *)urlString
        expectedHash:(NSString *)expectedHash forElement:(NSXMLElement *)oldScriptElement
{
    self.downloadInProgress = NO;
    self.applyButton.enabled = self.codeIsEdited;

    NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;

    if ((error != NULL) || (data == NULL) || (statusCode != 200))
    {
        self.statusTextField.stringValue = [NSString stringWithFormat:@"Download failed: %@",
                error.localizedDescription ?: [NSString stringWithFormat:@"HTTP status %ld", (long)statusCode]];
        return;
    }

    NSString * actualHash = [self sha256HexForData:data];

    if ([actualHash isEqualToString:expectedHash] == NO)
    {
        self.statusTextField.stringValue = @"The downloaded file did not match macSVG's stored fingerprint, so it was not embedded.";
        return;
    }

    NSString * source = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];

    if (source == NULL)
    {
        self.statusTextField.stringValue = @"The downloaded file is not valid UTF-8 text, so it was not embedded.";
        return;
    }

    // the user may have selected another element, or used Undo, while the download ran
    NSXMLElement * scriptElement = [self targetElement];
    if ((scriptElement == NULL) || ([[scriptElement attributeForName:@"macsvgid"].stringValue isEqualToString:
            [oldScriptElement attributeForName:@"macsvgid"].stringValue] == NO) ||
            ([[self stateOfScriptElement:scriptElement] isEqualToArray:self.stateBeforeDownload] == NO))
    {
        self.statusTextField.stringValue = @"The selection or document changed during the download. Nothing was embedded.";
        return;
    }

    NSXMLElement * changedCopy = [scriptElement copy];
    [self removeAllChildrenOfElement:changedCopy];
    [changedCopy removeAttributeForName:@"xlink:href"];
    [changedCopy removeAttributeForName:@"href"];

    NSString * marker = [NSString stringWithFormat:@"%@%@ %@ | %@ | sha256 %@ */\n",
            kEmbedMarkerPrefix, library[@"name"], version, urlString, actualHash];
    [self addCode:[marker stringByAppendingString:source] toScriptElement:changedCopy];

    if ([self changeScriptElement:scriptElement toCopy:changedCopy] == NO)
    {
        return;
    }

    // the document reload may not reload this panel, so record the new state here
    self.embeddedLibraryName = library[@"name"];
    self.embeddedLibraryVersion = version;
    [self.modeControl setEnabled:NO forSegment:0];
    self.infoTextField.stringValue = [NSString stringWithFormat:
            @"This script holds an embedded copy of %@ %@. Uncheck Embed and Apply to use a link instead.",
            library[@"name"], version];

    self.statusTextField.stringValue = [NSString stringWithFormat:@"Embedded %@ %@ (%.0f KB).",
            library[@"name"], version, data.length / 1000.0];

    [self checkLoadedAfterDelay];
}

//==================================================================================
//	checkLoadedAfterDelay
//==================================================================================

// A library loads asynchronously, so look a moment after the document reloads.

- (void)checkLoadedAfterDelay
{
    self.checkTextField.stringValue = @"Checking…";

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self checkLoadedAction:NULL];
    });
}

//==================================================================================
//	checkLoadedAction:
//==================================================================================

- (IBAction)checkLoadedAction:(id)sender
{
    NSDictionary * library = [self libraryNamed:self.libraryPopUp.titleOfSelectedItem];

    if (library == NULL)
    {
        self.checkTextField.stringValue = @"Loaded status is only checked for the libraries in the list.";
        return;
    }

    if (self.codeIsEdited == YES)
    {
        self.checkTextField.stringValue = @"Apply the link first, then check.";
        return;
    }

    NSString * globalName = library[@"global"];
    NSString * script = [NSString stringWithFormat:@"typeof %@ !== 'undefined' ? 'yes' : 'no'", globalName];
    NSString * answer = [self.svgWebView stringByEvaluatingJavaScriptFromString:script];

    if ([answer isEqualToString:@"yes"] == YES)
    {
        self.checkTextField.stringValue = [NSString stringWithFormat:@"Loaded: %@ is available to scripts.", globalName];
    }
    else
    {
        self.checkTextField.stringValue = [NSString stringWithFormat:
                @"Not loaded: %@ is not defined. The link may be wrong, there may be no network connection, "
                "or the page is still loading.", globalName];
    }
}

@end

#pragma clang diagnostic pop
