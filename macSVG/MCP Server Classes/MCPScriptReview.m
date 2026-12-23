//
//  MCPScriptReview.m
//  macSVG
//

#import "MCPScriptReview.h"
#import <JavaScriptCore/JavaScriptCore.h>

static const NSUInteger kMaxCodeLength = 100000;
static const NSUInteger kMaxComparedLines = 4000000;     // old lines times new lines

@implementation MCPScriptProposal
@end


@interface MCPScriptReview ()
@property (strong) NSWindow * sheet;
@property (strong) NSButton * saveFirstCheckbox;
@end


@implementation MCPScriptReview

//==================================================================================
//	checking the code
//==================================================================================

+ (NSString *)problemWithCode:(NSString *)code
{
    if ([code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0)
    {
        return @"The script is empty.";
    }
    if (code.length > kMaxCodeLength)
    {
        return [NSString stringWithFormat:@"The script is longer than %lu characters, too long to review.",
                (unsigned long)kMaxCodeLength];
    }

    // Characters that are invisible, or reorder text on screen, could make the code
    // the user reads differ from the code that runs.  Lone line and paragraph separators
    // end a // comment without looking as if they do.
    NSMutableCharacterSet * hidden = [NSMutableCharacterSet characterSetWithRange:NSMakeRange(0, 0x20)];
    [hidden removeCharactersInString:@"\t\n"];
    [hidden addCharactersInRange:NSMakeRange(0x7f, 0x21)];
    [hidden formUnionWithCharacterSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0x200b, 5)]];
    [hidden addCharactersInRange:NSMakeRange(0x2028, 7)];
    [hidden addCharactersInRange:NSMakeRange(0x2060, 0x10)];
    [hidden addCharactersInRange:NSMakeRange(0xad, 1)];
    [hidden addCharactersInRange:NSMakeRange(0x61c, 1)];
    [hidden addCharactersInRange:NSMakeRange(0x115f, 2)];
    [hidden addCharactersInRange:NSMakeRange(0x180b, 4)];
    [hidden addCharactersInRange:NSMakeRange(0x3164, 1)];
    [hidden addCharactersInRange:NSMakeRange(0xffa0, 1)];
    [hidden addCharactersInRange:NSMakeRange(0xfeff, 1)];
    [hidden addCharactersInRange:NSMakeRange(0xfff9, 7)];
    [hidden addCharactersInRange:NSMakeRange(0xe0000, 0x1000)];
    NSRange found = [code rangeOfCharacterFromSet:hidden];
    if (found.location != NSNotFound)
    {
        uint32_t character = [code characterAtIndex:found.location];
        if (found.length == 2)
        {
            character = CFStringGetLongCharacterForSurrogatePair(character, [code characterAtIndex:found.location + 1]);
        }
        return [NSString stringWithFormat:@"The script contains an invisible or control character (U+%04X). "
                @"Write it as a \\u escape instead.", character];
    }

    return [self syntaxProblemInCode:code];
}

// parses the code and never runs it, in an engine that is not connected to any page
+ (NSString *)syntaxProblemInCode:(NSString *)code
{
    JSContext * context = [[JSContext alloc] init];
    JSStringRef script = JSStringCreateWithCFString((__bridge CFStringRef)code);
    JSValueRef exception = NULL;
    BOOL valid = JSCheckScriptSyntax(context.JSGlobalContextRef, script, NULL, 1, &exception);
    JSStringRelease(script);

    if (valid)
    {
        return nil;
    }
    if (exception == NULL)
    {
        return @"The script has a syntax error.";
    }
    JSValue * error = [JSValue valueWithJSValueRef:exception inContext:context];
    return [NSString stringWithFormat:@"The script has a syntax error at line %d: %@",
            [error[@"line"] toInt32], [error toString]];
}

// A plain text search, to point the user at lines worth reading.  Code can avoid it.
+ (NSArray *)notableFeaturesInCode:(NSString *)code
{
    NSArray * features = @[
        @[@"\\bfetch\\b|XMLHttpRequest|WebSocket|EventSource|sendBeacon|RTCPeerConnection|\\bimport\\s*\\(|importScripts|prefetch|preconnect",
                @"mentions the network"],
        @[@"\\beval\\b|\\bFunction\\s*\\(|set(Timeout|Interval)\\s*\\(\\s*['\"`]", @"runs text as code"],
        @[@"https?:|wss?:|['\"`]//", @"contains a web address"],
        @[@"\\b(Image|Audio|Worker)\\s*\\(|createElement|\\binnerHTML\\b|insertAdjacentHTML|\\bhref\\b|\\bsrc\\b",
                @"can create elements or change links"],
        @[@"\\bdocument\\.cookie\\b|localStorage|sessionStorage|indexedDB", @"stores data"],
        @[@"while\\s*\\(\\s*(true|1)\\s*\\)|for\\s*\\(\\s*;\\s*;", @"contains an endless loop"]];

    NSMutableArray * result = [NSMutableArray array];
    for (NSArray * feature in features)
    {
        if ([code rangeOfString:feature[0] options:NSRegularExpressionSearch].location != NSNotFound)
        {
            [result addObject:feature[1]];
        }
    }
    return result;
}

//==================================================================================
//	comparing with the previous code
//==================================================================================

// Returns @[mark, line] pairs, where the mark is " ", "+" or "-"
+ (NSArray *)changesFrom:(NSArray *)oldLines to:(NSArray *)newLines
{
    NSUInteger oldCount = oldLines.count;
    NSUInteger newCount = newLines.count;
    NSUInteger start = 0;
    while (start < oldCount && start < newCount && [oldLines[start] isEqualToString:newLines[start]])
    {
        start++;
    }
    NSUInteger oldEnd = oldCount;
    NSUInteger newEnd = newCount;
    while (oldEnd > start && newEnd > start && [oldLines[oldEnd - 1] isEqualToString:newLines[newEnd - 1]])
    {
        oldEnd--;
        newEnd--;
    }

    NSMutableArray * result = [NSMutableArray array];
    for (NSUInteger i = 0; i < start; i++)
    {
        [result addObject:@[@" ", newLines[i]]];
    }

    // longest common subsequence of the middle; very large changes are shown as a full replacement
    NSUInteger rows = oldEnd - start;
    NSUInteger columns = newEnd - start;
    uint32_t * lengths = (rows > 0 && columns > 0 && (rows + 1) * (columns + 1) <= kMaxComparedLines)
            ? calloc((rows + 1) * (columns + 1), sizeof(uint32_t)) : NULL;
    #define LENGTH(r, c) lengths[(r) * (columns + 1) + (c)]
    if (lengths != NULL)
    {
        for (NSUInteger r = rows; r-- > 0;)
        {
            for (NSUInteger c = columns; c-- > 0;)
            {
                LENGTH(r, c) = [oldLines[start + r] isEqualToString:newLines[start + c]]
                        ? LENGTH(r + 1, c + 1) + 1 : MAX(LENGTH(r + 1, c), LENGTH(r, c + 1));
            }
        }
    }
    NSUInteger r = 0;
    NSUInteger c = 0;
    while (r < rows || c < columns)
    {
        if (lengths != NULL && r < rows && c < columns && [oldLines[start + r] isEqualToString:newLines[start + c]])
        {
            [result addObject:@[@" ", newLines[start + c]]];
            r++;
            c++;
        }
        else if (r < rows && (c >= columns || lengths == NULL || LENGTH(r + 1, c) >= LENGTH(r, c + 1)))
        {
            [result addObject:@[@"-", oldLines[start + r++]]];
        }
        else
        {
            [result addObject:@[@"+", newLines[start + c++]]];
        }
    }
    #undef LENGTH
    free(lengths);

    for (NSUInteger i = newEnd; i < newCount; i++)
    {
        [result addObject:@[@" ", newLines[i]]];
    }
    return result;
}

+ (NSAttributedString *)displayTextForProposal:(MCPScriptProposal *)proposal
{
    NSArray * newLines = [proposal.code componentsSeparatedByString:@"\n"];
    BOOL isChange = (proposal.previousCode != nil);
    NSArray * changes = [self changesFrom:isChange ? [proposal.previousCode componentsSeparatedByString:@"\n"] : newLines
            to:newLines];

    NSMutableParagraphStyle * paragraph = [[NSMutableParagraphStyle alloc] init];
    paragraph.headIndent = 52;      // wrapped lines stay clear of the line numbers
    NSFont * font = [NSFont userFixedPitchFontOfSize:12];
    NSMutableAttributedString * text = [[NSMutableAttributedString alloc] init];
    NSUInteger lineNumber = 0;

    for (NSArray * change in changes)
    {
        NSString * mark = change[0];
        BOOL removed = [mark isEqualToString:@"-"];
        NSString * number = removed ? @"    " : [NSString stringWithFormat:@"%4lu", (unsigned long)++lineNumber];

        NSMutableDictionary * attributes = [@{NSFontAttributeName: font, NSParagraphStyleAttributeName: paragraph,
                NSForegroundColorAttributeName: [NSColor textColor]} mutableCopy];
        if (removed)
        {
            attributes[NSBackgroundColorAttributeName] = [[NSColor systemRedColor] colorWithAlphaComponent:0.2];
        }
        else if ([mark isEqualToString:@"+"])
        {
            attributes[NSBackgroundColorAttributeName] = [[NSColor systemGreenColor] colorWithAlphaComponent:0.2];
        }

        NSMutableDictionary * marginAttributes = [attributes mutableCopy];
        marginAttributes[NSForegroundColorAttributeName] = [NSColor secondaryLabelColor];
        [text appendAttributedString:[[NSAttributedString alloc]
                initWithString:[NSString stringWithFormat:@"%@ %@ ", number, mark] attributes:marginAttributes]];
        [text appendAttributedString:[[NSAttributedString alloc]
                initWithString:[change[1] stringByAppendingString:@"\n"] attributes:attributes]];
    }
    return text;
}

//==================================================================================
//	the sheet
//==================================================================================

+ (NSTextField *)labelWithString:(NSString *)string font:(NSFont *)font color:(NSColor *)color
{
    NSTextField * label = [NSTextField wrappingLabelWithString:string];
    label.font = font;
    label.textColor = color;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
            forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

+ (void)showProposal:(MCPScriptProposal *)proposal onWindow:(NSWindow *)window
        completion:(void (^)(MCPScriptDecision decision, BOOL saveFirst))completion
{
    MCPScriptReview * review = [[MCPScriptReview alloc] init];
    [review buildSheetForProposal:proposal];

    [NSApp requestUserAttention:NSInformationalRequest];

    // the block keeps the review, the target of the buttons, until the sheet has ended
    [window beginSheet:review.sheet completionHandler:^(NSModalResponse response) {
        MCPScriptDecision decision = MCPScriptDeclined;
        if (response == MCPScriptInsertAndRun || response == MCPScriptInsertWithoutRunning)
        {
            decision = (MCPScriptDecision)response;
        }
        BOOL saveFirst = (review.saveFirstCheckbox.state == NSControlStateValueOn);
        [review.sheet orderOut:nil];
        completion(decision, saveFirst);
    }];
}

- (NSButton *)buttonWithTitle:(NSString *)title decision:(MCPScriptDecision)decision
{
    NSButton * button = [NSButton buttonWithTitle:title target:self action:@selector(decisionAction:)];
    button.tag = decision;
    return button;
}

- (void)decisionAction:(NSButton *)sender
{
    [self.sheet.sheetParent endSheet:self.sheet returnCode:sender.tag];
}

- (void)buildSheetForProposal:(MCPScriptProposal *)proposal
{
    NSFont * smallFont = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
    NSFont * regularFont = [NSFont systemFontOfSize:[NSFont systemFontSize]];
    NSMutableArray * views = [NSMutableArray array];

    NSString * title = (proposal.previousCode == nil)
            ? [NSString stringWithFormat:@"Add this script to “%@”?", proposal.documentName]
            : [NSString stringWithFormat:@"Change the script “%@” in “%@”?", proposal.scriptName ?: @"script",
                    proposal.documentName];
    [views addObject:[MCPScriptReview labelWithString:title font:[NSFont boldSystemFontOfSize:14]
            color:[NSColor labelColor]]];
    [views addObject:[MCPScriptReview labelWithString:
            @"An AI app wrote this code. Read it before you insert it. Scripts also run in web pages that show this "
            @"drawing, where macSVG cannot limit their use of the network."
            font:regularFont color:[NSColor labelColor]]];

    if (proposal.summary.length > 0)
    {
        [views addObject:[MCPScriptReview labelWithString:
                [NSString stringWithFormat:@"The AI app’s description: “%@”", proposal.summary]
                font:regularFont color:[NSColor secondaryLabelColor]]];
    }
    if (proposal.libraryURL != nil)
    {
        [views addObject:[MCPScriptReview labelWithString:
                [NSString stringWithFormat:@"Also adds a link to %@: %@", proposal.libraryName, proposal.libraryURL]
                font:regularFont color:[NSColor labelColor]]];
    }

    if (proposal.networkAddresses.count == 0)
    {
        [views addObject:[MCPScriptReview labelWithString:
                @"Network: none. In macSVG, this document will load only the addresses it links to."
                font:regularFont color:[NSColor labelColor]]];
    }
    else
    {
        NSMutableString * network = [NSMutableString stringWithString:
                @"Network: inserting this script lets it load data from"];
        for (NSString * address in proposal.networkAddresses)
        {
            [network appendFormat:@"\n    %@%@", address,
                    [address hasSuffix:@"/"] ? @"  (and everything below it)" : @""];
        }
        [network appendString:@"\nThose sites could also receive information from the drawing. "
                @"Other addresses stay blocked in macSVG."];
        NSTextField * label = [MCPScriptReview labelWithString:network
                font:[NSFont boldSystemFontOfSize:[NSFont systemFontSize]] color:[NSColor labelColor]];
        label.selectable = YES;
        [views addObject:label];
    }

    NSArray * features = [MCPScriptReview notableFeaturesInCode:proposal.code];
    if (features.count > 0)
    {
        [views addObject:[MCPScriptReview labelWithString:
                [NSString stringWithFormat:@"Look closely: this code %@. (A simple text search, which can miss things.)",
                        [features componentsJoinedByString:@"; "]]
                font:regularFont color:[NSColor systemOrangeColor]]];
    }

    if (proposal.otherScriptCount > 0)
    {
        NSString * others = (proposal.otherScriptCount == 1) ? @"1 other script, which will also run"
                : [NSString stringWithFormat:@"%lu other scripts, which will also run",
                        (unsigned long)proposal.otherScriptCount];
        [views addObject:[MCPScriptReview labelWithString:
                [NSString stringWithFormat:@"JavaScript is off in this document’s window. Insert and Run turns it on, "
                        @"and the document has %@.", others]
                font:regularFont color:[NSColor systemOrangeColor]]];
    }

    NSScrollView * scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 680, 320)];
    scrollView.hasVerticalScroller = YES;
    scrollView.borderType = NSBezelBorder;
    NSTextView * textView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 660, 320)];
    textView.editable = NO;
    textView.richText = YES;
    textView.verticallyResizable = YES;
    textView.autoresizingMask = NSViewWidthSizable;
    textView.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    textView.textContainer.widthTracksTextView = YES;
    [textView setAccessibilityLabel:@"Proposed script"];
    [textView.textStorage setAttributedString:[MCPScriptReview displayTextForProposal:proposal]];
    scrollView.documentView = textView;
    [scrollView setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [scrollView.heightAnchor constraintGreaterThanOrEqualToConstant:160].active = YES;
    [views addObject:scrollView];

    NSUInteger lineCount = [proposal.code componentsSeparatedByString:@"\n"].count;
    NSString * status = [NSString stringWithFormat:
            @"%lu %@. The syntax is valid; that does not show that the code is safe.",
            (unsigned long)lineCount, (lineCount == 1) ? @"line" : @"lines"];
    if (proposal.previousCode != nil)
    {
        status = [status stringByAppendingString:@" Green lines are new, red lines are removed."];
    }
    [views addObject:[MCPScriptReview labelWithString:status font:smallFont color:[NSColor secondaryLabelColor]]];

    if (proposal.hasUnsavedChanges)
    {
        if (proposal.canSaveFirst)
        {
            self.saveFirstCheckbox = [NSButton checkboxWithTitle:
                    @"Save the document first (an endless loop could freeze macSVG)" target:nil action:NULL];
            [views addObject:self.saveFirstCheckbox];
        }
        else
        {
            [views addObject:[MCPScriptReview labelWithString:
                    @"This document has never been saved. An endless loop could freeze macSVG and lose it. "
                    @"To be safe, decline, save, and ask for the script again."
                    font:smallFont color:[NSColor systemOrangeColor]]];
        }
    }

    // no button answers to Return, so that typing when the sheet appears cannot approve a script
    NSButton * decline = [self buttonWithTitle:@"Decline" decision:MCPScriptDeclined];
    decline.keyEquivalent = @"\e";
    NSButton * insertOff = [self buttonWithTitle:@"Insert with JavaScript Off" decision:MCPScriptInsertWithoutRunning];
    insertOff.toolTip = @"Turns off JavaScript in this document’s window, then inserts the script. "
            @"WebKit > Enable JavaScript runs it. It also runs when the file is opened again or exported.";
    NSButton * insertAndRun = [self buttonWithTitle:@"Insert and Run" decision:MCPScriptInsertAndRun];

    NSStackView * buttons = [[NSStackView alloc] init];
    [buttons addView:decline inGravity:NSStackViewGravityLeading];
    [buttons addView:insertOff inGravity:NSStackViewGravityTrailing];
    [buttons addView:insertAndRun inGravity:NSStackViewGravityTrailing];
    [views addObject:buttons];

    NSStackView * stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 10;
    stack.edgeInsets = NSEdgeInsetsMake(20, 20, 20, 20);
    for (NSView * view in views)
    {
        [view.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-40].active = YES;
    }

    NSWindow * sheet = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 720, 580)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    sheet.releasedWhenClosed = NO;
    sheet.contentView = stack;
    [sheet setContentSize:NSMakeSize(720, 580)];
    sheet.contentMinSize = NSMakeSize(560, 440);
    sheet.initialFirstResponder = textView;
    self.sheet = sheet;
}

@end
