//
//  ScriptElementEditor.m
//  ScriptElementEditor
//
//  Created by Douglas Ward and Claude on 12/18/26.
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "ScriptElementEditor.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// A view whose origin is at the top left, so the panel can be laid out from the top.
@interface ScriptEditorFlippedView : NSView
@end

@implementation ScriptEditorFlippedView
- (BOOL)isFlipped
{
    return YES;
}
@end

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
//	makeLabelWithString:fontSize:color:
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

    NSView * containerView = [[ScriptEditorFlippedView alloc] initWithFrame:NSMakeRect(0, 0, width, 470)];
    containerView.autoresizingMask = NSViewWidthSizable;

    self.infoTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor labelColor]
            frame:NSMakeRect(margin, y, contentWidth, 30)];
    [containerView addSubview:self.infoTextField];
    y += 34.0;

    // buttons
    self.applyButton = [self makeButtonWithTitle:@"Apply" action:@selector(applyAction:)
            frame:NSMakeRect(margin, y, 60, 22)];
    self.applyButton.keyEquivalent = @"";
    [containerView addSubview:self.applyButton];

    self.revertButton = [self makeButtonWithTitle:@"Revert" action:@selector(revertAction:)
            frame:NSMakeRect(margin + 66, y, 60, 22)];
    [containerView addSubview:self.revertButton];

    self.runAgainButton = [self makeButtonWithTitle:@"Run Again" action:@selector(runAgainAction:)
            frame:NSMakeRect(margin + 132, y, 80, 22)];
    [containerView addSubview:self.runAgainButton];
    y += 30.0;

    self.statusTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor secondaryLabelColor]
            frame:NSMakeRect(margin, y, contentWidth, 16)];
    [containerView addSubview:self.statusTextField];
    y += 22.0;

    // code view
    NSScrollView * codeScrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(margin, y, contentWidth, 260)];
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
    textView.textColor = [NSColor textColor];
    textView.backgroundColor = [NSColor textBackgroundColor];
    textView.delegate = self;
    codeScrollView.documentView = textView;
    self.codeTextView = textView;
    [containerView addSubview:codeScrollView];
    y += 268.0;

    NSTextField * noteTextField = [self makeLabelWithString:
            @"Scripted SVG runs in macSVG and in web pages. Many other places that accept SVG remove scripts "
            "(image tags, WordPress media, GitHub, email), and script motion does not appear on the animation timeline."
            fontSize:10 color:[NSColor tertiaryLabelColor] frame:NSMakeRect(margin, y, contentWidth, 70)];
    [containerView addSubview:noteTextField];

    self.pluginView = containerView;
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

    BOOL result = [super loadPluginViewInScrollView:scrollView];
    
    return YES;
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
//	loadCodeFromTargetElement
//==================================================================================

- (void)loadCodeFromTargetElement
{
    NSXMLElement * scriptElement = self.pluginTargetXMLElement;

    if (scriptElement == NULL)
    {
        return;
    }

    // a document reload (Apply, Run Again) selects the same element again;
    // keep the user's unapplied edits in that case
    if ((scriptElement == self.loadedElement) && (self.codeIsEdited == YES))
    {
        return;
    }

    self.loadedElement = scriptElement;

    self.loadingCode = YES;
    self.codeTextView.string = [self scriptCodeForElement:scriptElement];
    self.loadingCode = NO;

    NSString * href = [scriptElement attributeForName:@"xlink:href"].stringValue
            ?: [scriptElement attributeForName:@"href"].stringValue;

    if (href.length > 0)
    {
        self.infoTextField.stringValue = [NSString stringWithFormat:
                @"This script loads a library from:\n%@\nChange the link in the attributes table.", href];
    }
    else
    {
        self.infoTextField.stringValue = @"Inline script. Click Apply to save your edits to the document.";
    }

    [self setCodeIsEdited:NO];
}

//==================================================================================
//	setCodeIsEdited:
//==================================================================================

- (void)setCodeIsEdited:(BOOL)edited
{
    _codeIsEdited = edited;
    self.applyButton.enabled = edited;
    self.revertButton.enabled = edited;
    self.statusTextField.stringValue = edited ? @"Edited, not applied yet." : @"";
}

//==================================================================================
//	textDidChange:
//==================================================================================

- (void)textDidChange:(NSNotification *)notification
{
    if (self.loadingCode == NO)
    {
        [self setCodeIsEdited:YES];
    }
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
//	applyAction:
//==================================================================================

- (IBAction)applyAction:(id)sender
{
    NSXMLElement * scriptElement = self.pluginTargetXMLElement;

    if (scriptElement == NULL)
    {
        return;
    }

    NSString * newCode = self.codeTextView.string;

    [self.macSVGPluginCallbacks pushUndoRedoDocumentChanges];

    // replace all children of the script element with one text node
    while (scriptElement.childCount > 0)
    {
        [scriptElement removeChildAtIndex:0];
    }

    if (newCode.length > 0)
    {
        if ([newCode containsString:@"]]>"] == NO)
        {
            // CDATA keeps characters like < and & readable in the file
            NSXMLNode * cdataNode = [[NSXMLNode alloc] initWithKind:NSXMLTextKind options:NSXMLNodeIsCDATA];
            cdataNode.stringValue = newCode;
            [scriptElement addChild:cdataNode];
        }
        else
        {
            // "]]>" cannot appear inside CDATA, so store the code as escaped text
            [scriptElement addChild:[NSXMLNode textWithStringValue:newCode]];
        }
    }

    [self setCodeIsEdited:NO];

    [self updateDocumentViews];

    self.statusTextField.stringValue = @"Applied.";
}

//==================================================================================
//	revertAction:
//==================================================================================

- (IBAction)revertAction:(id)sender
{
    self.codeIsEdited = NO;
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

    if (wasEdited == YES)
    {
        self.statusTextField.stringValue = @"Ran the applied script. Edits above are not applied yet.";
    }
}

@end

#pragma clang diagnostic pop
