//
//  JSCodeEditorView.m
//  macSVG
//

#import "JSCodeEditorView.h"

#pragma mark - line numbers

@interface JSLineNumberRulerView : NSRulerView
@end

@implementation JSLineNumberRulerView

- (instancetype)initWithScrollView:(NSScrollView *)scrollView textView:(NSTextView *)textView
{
    self = [super initWithScrollView:scrollView orientation:NSVerticalRuler];
    if (self != nil)
    {
        self.clientView = textView;
        self.ruleThickness = 36.0;
        self.clipsToBounds = YES;       // or macOS draws its edge line above and below the editor too
        scrollView.contentView.postsBoundsChangedNotifications = YES;
        NSNotificationCenter * center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(contentChanged:)
                name:NSViewBoundsDidChangeNotification object:scrollView.contentView];
        [center addObserver:self selector:@selector(contentChanged:)
                name:NSTextDidChangeNotification object:textView];
        [center addObserver:self selector:@selector(contentChanged:)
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
    for (NSUInteger i = 0; i < text.length; i++)
    {
        if ([text characterAtIndex:i] == '\n')
        {
            lineCount++;
        }
    }
    CGFloat digits = [[NSString stringWithFormat:@"%lu", (unsigned long)lineCount] length];
    CGFloat thickness = MAX(32.0, digits * 8.0 + 18.0);
    if (thickness != self.ruleThickness)
    {
        // the text area runs under the line numbers, so text at its left edge has to move with them
        NSClipView * clipView = self.scrollView.contentView;
        BOOL atLeftEdge = (clipView.bounds.origin.x <= 0.5 - self.ruleThickness);
        self.ruleThickness = thickness;
        if (atLeftEdge)
        {
            [self.scrollView tile];
            [clipView scrollToPoint:NSMakePoint(-thickness, clipView.bounds.origin.y)];
            [self.scrollView reflectScrolledClipView:clipView];
        }
    }
    [self setNeedsDisplay:YES];
}

- (void)drawHashMarksAndLabelsInRect:(NSRect)rect
{
    NSTextView * textView = (NSTextView *)self.clientView;
    NSLayoutManager * layoutManager = textView.layoutManager;
    NSString * text = textView.string;

    // the ruler can be taller than the text area, because it runs under the horizontal scroller
    NSRect usable = NSIntersectionRect(self.bounds, [self convertRect:self.scrollView.contentView.bounds
            fromView:self.scrollView.contentView]);
    [NSBezierPath clipRect:usable];

    [[NSColor colorWithWhite:0.5 alpha:0.08] setFill];
    NSRectFill(self.bounds);
    [[NSColor separatorColor] setFill];
    NSRectFill(NSMakeRect(NSMaxX(self.bounds) - 1.0, NSMinY(self.bounds), 1.0, NSHeight(self.bounds)));

    NSDictionary * attributes = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [NSColor secondaryLabelColor]};

    NSRect visibleRect = self.scrollView.contentView.bounds;
    NSPoint origin = textView.textContainerOrigin;
    NSRange glyphRange = [layoutManager glyphRangeForBoundingRect:visibleRect inTextContainer:textView.textContainer];
    NSRange charRange = [layoutManager characterRangeForGlyphRange:glyphRange actualGlyphRange:NULL];

    NSUInteger firstLineStart = [text lineRangeForRange:NSMakeRange(MIN(charRange.location, text.length), 0)].location;
    NSUInteger lineNumber = 1;
    for (NSUInteger i = 0; i < firstLineStart; i++)
    {
        if ([text characterAtIndex:i] == '\n')
        {
            lineNumber++;
        }
    }

    NSUInteger index = firstLineStart;
    while (index < text.length)
    {
        NSRange lineRange = [text lineRangeForRange:NSMakeRange(index, 0)];
        NSUInteger glyphIndex = [layoutManager glyphIndexForCharacterAtIndex:index];
        NSRect fragment = [layoutManager lineFragmentRectForGlyphAtIndex:glyphIndex effectiveRange:NULL];
        [self drawNumber:lineNumber atFragmentRect:fragment origin:origin attributes:attributes];
        index = NSMaxRange(lineRange);
        lineNumber++;
        if (index > NSMaxRange(charRange))
        {
            break;
        }
    }

    if ((index >= text.length) && ((text.length == 0) || ([text characterAtIndex:text.length - 1] == '\n')))
    {
        NSRect extra = layoutManager.extraLineFragmentRect;
        if (NSIsEmptyRect(extra) == NO)
        {
            [self drawNumber:lineNumber atFragmentRect:extra origin:origin attributes:attributes];
        }
    }
}

- (void)drawNumber:(NSUInteger)number atFragmentRect:(NSRect)fragment origin:(NSPoint)origin
        attributes:(NSDictionary *)attributes
{
    NSString * label = [NSString stringWithFormat:@"%lu", (unsigned long)number];
    NSPoint point = [self convertPoint:NSMakePoint(0, fragment.origin.y + origin.y) fromView:self.clientView];
    NSSize size = [label sizeWithAttributes:attributes];
    [label drawAtPoint:NSMakePoint(NSMaxX(self.bounds) - size.width - 6.0,
            point.y + (fragment.size.height - size.height) / 2.0) withAttributes:attributes];
}

@end

#pragma mark - text view

// A text view that handles the standard editing keys itself, because the document window turns the
// Edit menu's Cut and Copy into element commands.
@interface JSCodeTextView : NSTextView
@end

@implementation JSCodeTextView

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
    if (self.window.firstResponder != self)
    {
        return [super performKeyEquivalent:event];
    }
    NSEventModifierFlags flags = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    NSString * key = event.charactersIgnoringModifiers.lowercaseString;

    if (flags == (NSEventModifierFlagCommand | NSEventModifierFlagShift) && [key isEqualToString:@"z"])
    {
        [self.undoManager redo];
        return YES;
    }
    if (flags == NSEventModifierFlagCommand)
    {
        if ([key isEqualToString:@"x"] && self.selectedRange.length > 0) { [self cut:self]; return YES; }
        if ([key isEqualToString:@"c"] && self.selectedRange.length > 0) { [self copy:self]; return YES; }
        if ([key isEqualToString:@"v"]) { [self paste:self]; return YES; }
        if ([key isEqualToString:@"a"]) { [self selectAll:self]; return YES; }
        if ([key isEqualToString:@"z"]) { [self.undoManager undo]; return YES; }
    }
    return [super performKeyEquivalent:event];
}

@end

#pragma mark - editor

@interface JSCodeEditorView () <NSTextViewDelegate>
@property (strong) JSCodeTextView * codeTextView;
@end

@implementation JSCodeEditorView

- (NSTextView *)textView
{
    return self.codeTextView;
}

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.hasVerticalScroller = YES;
        self.hasHorizontalScroller = YES;
        self.borderType = NSBezelBorder;

        NSSize size = self.contentSize;
        JSCodeTextView * textView = [[JSCodeTextView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
        textView.minSize = NSMakeSize(0, size.height);
        textView.maxSize = NSMakeSize(FLT_MAX, FLT_MAX);
        textView.verticallyResizable = YES;
        textView.horizontallyResizable = YES;
        textView.autoresizingMask = NSViewNotSizable;
        textView.textContainer.widthTracksTextView = NO;
        textView.textContainer.containerSize = NSMakeSize(FLT_MAX, FLT_MAX);
        textView.richText = NO;
        textView.allowsUndo = YES;
        textView.automaticQuoteSubstitutionEnabled = NO;
        textView.automaticDashSubstitutionEnabled = NO;
        textView.automaticTextReplacementEnabled = NO;
        textView.automaticSpellingCorrectionEnabled = NO;
        textView.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
        textView.delegate = self;
        self.documentView = textView;
        self.codeTextView = textView;

        self.verticalRulerView = [[JSLineNumberRulerView alloc] initWithScrollView:self textView:textView];
        self.hasVerticalRuler = YES;
        self.rulersVisible = YES;
    }
    return self;
}

- (NSString *)code
{
    return self.codeTextView.string;
}

- (void)setCode:(NSString *)code
{
    self.codeTextView.string = code ?: @"";
    [self.codeTextView.undoManager removeAllActions];
    [self applySyntaxColoring];
    [self.verticalRulerView setNeedsDisplay:YES];
}

- (BOOL)editable
{
    return self.codeTextView.editable;
}

- (void)setEditable:(BOOL)editable
{
    self.codeTextView.editable = editable;
    self.codeTextView.backgroundColor = editable ? [NSColor textBackgroundColor]
            : [NSColor colorWithWhite:0.5 alpha:0.06];
}

- (void)goToLine:(NSUInteger)line
{
    NSString * text = self.codeTextView.string;
    NSUInteger index = 0;
    for (NSUInteger current = 1; (current < line) && (index < text.length); current++)
    {
        NSRange range = [text lineRangeForRange:NSMakeRange(index, 0)];
        index = NSMaxRange(range);
    }
    NSRange lineRange = [text lineRangeForRange:NSMakeRange(MIN(index, text.length), 0)];
    [self.codeTextView setSelectedRange:NSMakeRange(lineRange.location, 0)];
    [self.codeTextView scrollRangeToVisible:lineRange];
}

- (void)textDidChange:(NSNotification *)notification
{
    [self applySyntaxColoring];
    if (self.changeHandler != nil)
    {
        self.changeHandler();
    }
}

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)selector
{
    // keep the indentation of the line when Return is pressed
    if (selector == @selector(insertNewline:))
    {
        NSString * text = textView.string;
        NSRange selection = textView.selectedRange;
        NSRange line = [text lineRangeForRange:NSMakeRange(selection.location, 0)];
        NSUInteger end = line.location;
        while ((end < NSMaxRange(line)) && (end < selection.location)
                && ([text characterAtIndex:end] == ' ' || [text characterAtIndex:end] == '\t'))
        {
            end++;
        }
        NSString * indent = [text substringWithRange:NSMakeRange(line.location, end - line.location)];
        [textView insertText:[@"\n" stringByAppendingString:indent] replacementRange:textView.selectedRange];
        return YES;
    }
    if (selector == @selector(insertTab:))
    {
        [textView insertText:@"    " replacementRange:textView.selectedRange];
        return YES;
    }
    return NO;
}

- (void)applySyntaxColoring
{
    static NSRegularExpression * expression = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString * keywords = @"break|case|catch|class|const|continue|debugger|default|delete|do|else|export|extends|"
                "finally|for|function|if|import|in|instanceof|let|new|return|super|switch|this|throw|try|typeof|var|void|"
                "while|with|yield|async|await|of|true|false|null|undefined";
        NSString * pattern = [NSString stringWithFormat:
                @"(//[^\\n]*)|(/\\*[\\s\\S]*?\\*/)|(\"(?:\\\\.|[^\"\\\\\\n])*\")|('(?:\\\\.|[^'\\\\\\n])*')|(`(?:\\\\.|[^`\\\\])*`)|\\b(%@)\\b|(\\b\\d+(?:\\.\\d+)?\\b)", keywords];
        expression = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    });

    NSTextView * textView = self.codeTextView;
    NSArray * layoutManagers = textView.textStorage.layoutManagers;
    NSString * text = textView.string;
    NSRange full = NSMakeRange(0, text.length);
    for (NSLayoutManager * layoutManager in layoutManagers)
    {
        [layoutManager removeTemporaryAttribute:NSForegroundColorAttributeName forCharacterRange:full];
    }

    NSArray * colors = @[[NSColor secondaryLabelColor], [NSColor secondaryLabelColor], [NSColor systemRedColor],
        [NSColor systemRedColor], [NSColor systemRedColor], [NSColor systemPurpleColor], [NSColor systemBlueColor]];

    [expression enumerateMatchesInString:text options:0 range:full
            usingBlock:^(NSTextCheckingResult * match, NSMatchingFlags flags, BOOL * stop)
    {
        for (NSUInteger group = 1; group <= colors.count; group++)
        {
            NSRange range = [match rangeAtIndex:group];
            if (range.location != NSNotFound)
            {
                for (NSLayoutManager * layoutManager in layoutManagers)
                {
                    [layoutManager addTemporaryAttribute:NSForegroundColorAttributeName
                            value:colors[group - 1] forCharacterRange:range];
                }
                break;
            }
        }
    }];
}

@end
