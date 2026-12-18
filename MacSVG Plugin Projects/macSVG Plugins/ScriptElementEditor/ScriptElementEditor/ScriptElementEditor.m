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

static NSString * const kOtherURLTitle = @"Other URL…";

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
                @"versions": @[@"3.2.4", @"3.2.0"]},
            @{@"name": @"D3", @"global": @"d3",
                @"template": @"https://cdn.jsdelivr.net/npm/d3@%@/dist/d3.min.js",
                @"versions": @[@"7.9.0", @"7.8.5"]},
            @{@"name": @"GSAP", @"global": @"gsap",
                @"template": @"https://cdn.jsdelivr.net/npm/gsap@%@/dist/gsap.min.js",
                @"versions": @[@"3.12.5", @"3.12.2"]},
            @{@"name": @"Anime.js", @"global": @"anime",
                @"template": @"https://cdn.jsdelivr.net/npm/animejs@%@/lib/anime.min.js",
                @"versions": @[@"3.2.2", @"3.2.1"]},
            @{@"name": @"Snap.svg", @"global": @"Snap",
                @"template": @"https://cdn.jsdelivr.net/npm/snapsvg@%@/dist/snap.svg-min.js",
                @"versions": @[@"0.5.1"]}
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

    NSView * containerView = [[ScriptEditorFlippedView alloc] initWithFrame:NSMakeRect(0, 0, width, 500)];
    containerView.autoresizingMask = NSViewWidthSizable;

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

    self.statusTextField = [self makeLabelWithString:@"" fontSize:11 color:[NSColor secondaryLabelColor]
            frame:NSMakeRect(margin, y, contentWidth, 16)];
    [containerView addSubview:self.statusTextField];
    y += 22.0;

    // code view (inline mode)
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
    self.codeScrollView = codeScrollView;
    [containerView addSubview:codeScrollView];

    // library controls (library link mode), in the same place as the code view
    self.libraryView = [self buildLibraryViewWithFrame:NSMakeRect(margin, y, contentWidth, 260)];
    self.libraryView.hidden = YES;
    [containerView addSubview:self.libraryView];
    y += 268.0;

    NSTextField * noteTextField = [self makeLabelWithString:
            @"Scripted SVG runs in macSVG and in web pages. Many other places that accept SVG remove scripts "
            "(image tags, WordPress media, GitHub, email), and script motion does not appear on the animation timeline. "
            "A library link needs an internet connection when the file is opened."
            fontSize:10 color:[NSColor tertiaryLabelColor] frame:NSMakeRect(margin, y, contentWidth, 84)];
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
//	isLibraryMode
//==================================================================================

- (BOOL)isLibraryMode
{
    return (self.modeControl.selectedSegment == 1);
}

//==================================================================================
//	showModeLibrary:
//==================================================================================

- (void)showModeLibrary:(BOOL)libraryMode
{
    self.modeControl.selectedSegment = libraryMode ? 1 : 0;
    self.libraryView.hidden = !libraryMode;
    self.codeScrollView.hidden = libraryMode;

    if (libraryMode)
    {
        self.infoTextField.stringValue = @"This script loads a library from a URL. Other scripts can then use it.";
    }
    else
    {
        self.infoTextField.stringValue = @"Inline script. Click Apply to save your edits to the document.";
    }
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

    NSString * href = [self hrefAttributeNodeForElement:scriptElement].stringValue;

    if (href.length > 0)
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
    self.loadingCode = NO;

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
//	textDidChange:
//==================================================================================

- (void)textDidChange:(NSNotification *)notification
{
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

    [self markEdited];
}

//==================================================================================
//	versionPopUpAction:
//==================================================================================

- (IBAction)versionPopUpAction:(id)sender
{
    [self setURLFieldFromPopUps];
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
//	applyAction:
//==================================================================================

- (IBAction)applyAction:(id)sender
{
    NSXMLElement * scriptElement = self.pluginTargetXMLElement;

    if (scriptElement == NULL)
    {
        return;
    }

    // Undo and Redo replace the document's XML, which leaves this panel holding an
    // element that is no longer in the document.  Do not write into it.
    if (scriptElement.rootDocument != [self.macSVGDocument svgXmlDocument])
    {
        self.statusTextField.stringValue = @"The document changed. Select the script element again.";
        return;
    }

    [self.macSVGPluginCallbacks pushUndoRedoDocumentChanges];

    if ([self isLibraryMode] == YES)
    {
        NSString * url = [self.urlTextField.stringValue stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];

        // a script with a link should not also hold code
        [self removeAllChildrenOfElement:scriptElement];

        NSString * attributeName = [self hrefAttributeNameForElement:scriptElement];
        [scriptElement removeAttributeForName:@"xlink:href"];
        [scriptElement removeAttributeForName:@"href"];
        [scriptElement addAttribute:[NSXMLNode attributeWithName:attributeName stringValue:url]];
    }
    else
    {
        NSString * newCode = self.codeTextView.string;

        // switching from a link to inline code removes the link
        [scriptElement removeAttributeForName:@"xlink:href"];
        [scriptElement removeAttributeForName:@"href"];

        // replace all children of the script element with one text node
        [self removeAllChildrenOfElement:scriptElement];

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
    }

    [self setCodeIsEdited:NO];

    [self updateDocumentViews];

    self.statusTextField.stringValue = @"Applied.";

    if ([self isLibraryMode] == YES)
    {
        [self checkLoadedAfterDelay];
    }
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
    else if ([self isLibraryMode] == YES)
    {
        [self checkLoadedAfterDelay];
    }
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
