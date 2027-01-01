//
//  JSUtilityManagerController.m
//  macSVG
//

#import "JSUtilityManagerController.h"
#import "JSUtilityLibrary.h"
#import "JSUtilityRunner.h"
#import "JSCodeEditorView.h"
#import "JSUtilityExamplesView.h"
#import "MacSVGDocumentWindowController.h"

@interface JSUtilityManagerController () <NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate,
        NSSearchFieldDelegate, NSSplitViewDelegate>

@property (strong) NSArray<NSDictionary *> * allUtilities;
@property (strong) NSArray<NSDictionary *> * shownUtilities;
@property (strong) NSDictionary * currentUtility;       // the one in the editor
@property (assign) BOOL dirty;
@property (assign) BOOL loadingEditor;
@property (strong) NSDictionary * validUtility;         // the editor's text, if it is a valid utility

@property (strong) NSSearchField * searchField;
@property (strong) NSTableView * tableView;
@property (strong) NSTextField * nameLabel;
@property (strong) NSTextField * summaryLabel;
@property (strong) NSTextField * pathLabel;
@property (strong) NSSegmentedControl * viewSwitch;      // Examples or Source
@property (strong) JSUtilityExamplesView * examplesView;
@property (strong) JSCodeEditorView * editorView;
@property (strong) NSTextField * statusLabel;
@property (strong) NSButton * duplicateButton;
@property (strong) NSButton * deleteButton;
@property (strong) NSButton * revealButton;
@property (strong) NSButton * revertButton;
@property (strong) NSButton * saveButton;
@property (strong) NSButton * runButton;

@end

// whether the right side shows the source of the utility instead of its examples; kept for the next time
static NSString * const kShowsSourceKey = @"JSUtilityManagerShowsSource";

@implementation JSUtilityManagerController

+ (instancetype)sharedController
{
    static JSUtilityManagerController * controller = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        controller = [[JSUtilityManagerController alloc] init];
    });
    return controller;
}

#pragma mark - window

- (NSButton *)buttonWithTitle:(NSString *)title action:(SEL)action x:(CGFloat)x width:(CGFloat)width
        rightAnchored:(BOOL)right
{
    NSButton * button = [NSButton buttonWithTitle:title target:self action:action];
    button.frame = NSMakeRect(x, 10, width, 24);
    button.autoresizingMask = right ? (NSViewMinXMargin | NSViewMaxYMargin) : (NSViewMaxXMargin | NSViewMaxYMargin);
    return button;
}

- (void)buildWindow
{
    NSRect frame = NSMakeRect(0, 0, 960, 600);
    NSWindow * window = [[NSWindow alloc] initWithContentRect:frame
            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
                    | NSWindowStyleMaskMiniaturizable)
            backing:NSBackingStoreBuffered defer:NO];
    window.title = @"JavaScript Utilities";
    window.minSize = NSMakeSize(860, 440);
    window.releasedWhenClosed = NO;
    window.delegate = self;
    self.window = window;

    NSView * content = window.contentView;
    CGFloat barHeight = 44;

    // buttons: the file commands on the left, the editing commands and Done on the right, kept in place
    // by constraints so that none can be pushed out of view
    NSButton * newButton = [NSButton buttonWithTitle:@"New…" target:self action:@selector(newAction:)];
    self.duplicateButton = [NSButton buttonWithTitle:@"Duplicate" target:self action:@selector(duplicateAction:)];
    self.deleteButton = [NSButton buttonWithTitle:@"Delete…" target:self action:@selector(deleteAction:)];
    self.revealButton = [NSButton buttonWithTitle:@"Show in Finder" target:self action:@selector(revealAction:)];
    NSButton * guideButton = [NSButton buttonWithTitle:@"Guide" target:self action:@selector(guideAction:)];
    self.revertButton = [NSButton buttonWithTitle:@"Revert" target:self action:@selector(revertAction:)];
    self.saveButton = [NSButton buttonWithTitle:@"Save" target:self action:@selector(saveAction:)];
    self.saveButton.keyEquivalent = @"s";
    self.saveButton.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    self.runButton = [NSButton buttonWithTitle:@"Run…" target:self action:@selector(runAction:)];
    NSButton * doneButton = [NSButton buttonWithTitle:@"Done" target:self action:@selector(doneAction:)];
    doneButton.keyEquivalent = @"\033";

    NSArray * leftButtons = @[newButton, self.duplicateButton, self.deleteButton, self.revealButton, guideButton];
    NSArray * rightButtons = @[self.revertButton, self.saveButton, self.runButton, doneButton];
    for (NSButton * button in [leftButtons arrayByAddingObjectsFromArray:rightButtons])
    {
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [content addSubview:button];
        [button.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-10].active = YES;
        [button.widthAnchor constraintGreaterThanOrEqualToConstant:70].active = YES;
    }
    NSButton * previous = nil;
    for (NSButton * button in leftButtons)
    {
        [button.leadingAnchor constraintEqualToAnchor:(previous ? previous.trailingAnchor : content.leadingAnchor)
                constant:previous ? 6 : 12].active = YES;
        previous = button;
    }
    previous = nil;
    for (NSButton * button in rightButtons.reverseObjectEnumerator)
    {
        [button.trailingAnchor constraintEqualToAnchor:(previous ? previous.leadingAnchor : content.trailingAnchor)
                constant:previous ? -6 : -12].active = YES;
        previous = button;
    }
    [guideButton.trailingAnchor constraintLessThanOrEqualToAnchor:self.revertButton.leadingAnchor constant:-12].active = YES;

    NSSplitView * split = [[NSSplitView alloc] initWithFrame:NSMakeRect(0, barHeight, NSWidth(frame), NSHeight(frame) - barHeight)];
    split.vertical = YES;
    split.dividerStyle = NSSplitViewDividerStyleThin;
    split.delegate = self;
    split.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [content addSubview:split];

    // left: search and list
    NSView * left = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 280, NSHeight(split.frame))];
    self.searchField = [[NSSearchField alloc] initWithFrame:NSMakeRect(8, NSHeight(left.frame) - 32, 264, 24)];
    self.searchField.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    self.searchField.placeholderString = @"Search utilities";
    self.searchField.delegate = self;
    [left addSubview:self.searchField];

    NSScrollView * tableScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 280, NSHeight(left.frame) - 40)];
    tableScroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    tableScroll.hasVerticalScroller = YES;
    self.tableView = [[NSTableView alloc] initWithFrame:tableScroll.bounds];
    NSTableColumn * nameColumn = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    nameColumn.title = @"Name";
    nameColumn.width = 150;
    nameColumn.minWidth = 80;
    nameColumn.resizingMask = NSTableColumnAutoresizingMask;
    nameColumn.sortDescriptorPrototype = nil;
    NSTableColumn * kindColumn = [[NSTableColumn alloc] initWithIdentifier:@"kind"];
    kindColumn.title = @"Source";
    kindColumn.width = 80;
    kindColumn.minWidth = 76;
    kindColumn.maxWidth = 100;
    [self.tableView addTableColumn:nameColumn];
    [self.tableView addTableColumn:kindColumn];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 22;
    self.tableView.doubleAction = @selector(runAction:);
    self.tableView.target = self;
    self.tableView.columnAutoresizingStyle = NSTableViewFirstColumnOnlyAutoresizingStyle;
    tableScroll.documentView = self.tableView;
    [left addSubview:tableScroll];

    // right: details and editor
    NSView * right = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 680, NSHeight(split.frame))];
    CGFloat top = NSHeight(right.frame);
    self.nameLabel = [NSTextField labelWithString:@""];
    self.nameLabel.font = [NSFont boldSystemFontOfSize:15];
    self.viewSwitch = [NSSegmentedControl segmentedControlWithLabels:@[@"Examples", @"Source"]
            trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(viewSwitchChanged:)];
    self.viewSwitch.accessibilityLabel = @"Show";
    [self.viewSwitch setToolTip:@"What the utility makes, with a few settings" forSegment:0];
    [self.viewSwitch setToolTip:@"The JavaScript of the utility" forSegment:1];
    [self.viewSwitch sizeToFit];
    CGFloat switchWidth = NSWidth(self.viewSwitch.frame);
    [self.viewSwitch setFrameOrigin:NSMakePoint(668 - switchWidth, top - 8 - NSHeight(self.viewSwitch.frame))];
    self.viewSwitch.autoresizingMask = NSViewMinXMargin | NSViewMinYMargin;
    [right addSubview:self.viewSwitch];

    self.nameLabel.frame = NSMakeRect(12, top - 30, 656 - switchWidth - 12, 20);
    self.nameLabel.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    self.nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [right addSubview:self.nameLabel];

    self.summaryLabel = [NSTextField wrappingLabelWithString:@""];
    self.summaryLabel.frame = NSMakeRect(12, top - 76, 656, 44);
    self.summaryLabel.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    self.summaryLabel.cell.truncatesLastVisibleLine = YES;
    self.summaryLabel.textColor = [NSColor secondaryLabelColor];
    [right addSubview:self.summaryLabel];

    self.pathLabel = [NSTextField labelWithString:@""];
    self.pathLabel.font = [NSFont systemFontOfSize:10];
    self.pathLabel.textColor = [NSColor tertiaryLabelColor];
    self.pathLabel.frame = NSMakeRect(12, top - 94, 656, 14);
    self.pathLabel.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    self.pathLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [right addSubview:self.pathLabel];

    self.editorView = [[JSCodeEditorView alloc] initWithFrame:NSMakeRect(12, 52, 656, top - 52 - 102)];
    self.editorView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    __weak typeof(self) weakSelf = self;
    self.editorView.changeHandler = ^{
        [weakSelf editorChanged];
    };
    [right addSubview:self.editorView];

    self.examplesView = [[JSUtilityExamplesView alloc] initWithFrame:self.editorView.frame];
    self.examplesView.autoresizingMask = self.editorView.autoresizingMask;
    [right addSubview:self.examplesView];

    self.statusLabel = [NSTextField wrappingLabelWithString:@""];
    self.statusLabel.frame = NSMakeRect(12, 8, 656, 38);
    self.statusLabel.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    self.statusLabel.maximumNumberOfLines = 2;
    self.statusLabel.font = [NSFont systemFontOfSize:12];
    [right addSubview:self.statusLabel];

    [split addSubview:left];
    [split addSubview:right];
    [split setHoldingPriority:NSLayoutPriorityDefaultHigh + 1 forSubviewAtIndex:0];
    [split adjustSubviews];

    // last, so that the saved size of the window stretches the views, which are laid out for the first size
    if ([window setFrameUsingName:@"JSUtilityManagerWindow"] == NO)
    {
        [window center];
    }
    [window setFrameAutosaveName:@"JSUtilityManagerWindow"];
}

// gives the description the height it needs, and the editor the rest
- (void)layoutDetails
{
    NSView * right = self.editorView.superview;
    CGFloat width = NSWidth(right.frame) - 24;
    CGFloat top = NSHeight(right.frame) - 32;       // under the name
    if (right == nil || width < 50)
    {
        return;
    }
    CGFloat needed = ceil([self.summaryLabel.cell cellSizeForBounds:NSMakeRect(0, 0, width, 10000)].height);
    CGFloat available = top - 52 - 26 - 100;        // leaves the editor at least 100
    CGFloat height = MAX(44, MIN(needed, available));
    self.summaryLabel.frame = NSMakeRect(12, top - height, width, height);
    self.summaryLabel.toolTip = (needed > height) ? self.summaryLabel.stringValue : nil;
    self.pathLabel.frame = NSMakeRect(12, top - height - 18, width, 14);
    self.editorView.frame = NSMakeRect(12, 52, width, MAX(0, top - height - 26 - 52));
    self.examplesView.frame = self.editorView.frame;
}

- (void)splitViewDidResizeSubviews:(NSNotification *)notification
{
    [self layoutDetails];
}

#pragma mark - examples or source

- (BOOL)showsSource
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:kShowsSourceKey];
}

- (void)viewSwitchChanged:(id)sender
{
    [[NSUserDefaults standardUserDefaults] setBool:(self.viewSwitch.selectedSegment == 1) forKey:kShowsSourceKey];
    [self updateShownView];
    if ([self showsSource])
    {
        [self.window makeFirstResponder:self.editorView.textView];
    }
}

// The examples are those of the text in the editor, saved or not. They run only while they are shown.
- (void)updateShownView
{
    BOOL source = [self showsSource];
    self.viewSwitch.selectedSegment = source ? 1 : 0;
    self.editorView.hidden = (source == NO);
    self.examplesView.hidden = source;
    if (source || self.window.visible == NO)
    {
        [self.examplesView clear];
    }
    else if (self.validUtility != nil)
    {
        [self.examplesView showExamplesOfUtility:self.validUtility];
    }
    else
    {
        [self.examplesView showText:(self.currentUtility == nil) ? @"" :
                @"There are no examples while the source has an error. Click Source to correct it."];
    }
}

- (void)windowWillClose:(NSNotification *)notification
{
    [self.examplesView clear];
}

#pragma mark - list

- (void)showManagerWindow
{
    if (self.window == nil)
    {
        [self buildWindow];
    }
    [self reloadList];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [self updateShownView];
}

- (void)windowDidBecomeKey:(NSNotification *)notification
{
    if (self.dirty == NO)
    {
        [self reloadList];
    }
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
    return [self confirmLeavingEditor];
}

// reads the folders again and keeps the same utility selected, if it is still there
- (void)reloadList
{
    NSString * selectedPath = self.currentUtility[@"path"];
    self.allUtilities = [[JSUtilityLibrary sharedLibrary] utilities];
    [self applyFilterSelectingPath:selectedPath];
}

- (void)applyFilterSelectingPath:(NSString *)path
{
    NSString * query = self.searchField.stringValue;
    NSMutableArray * shown = [NSMutableArray array];
    for (NSDictionary * utility in self.allUtilities)
    {
        if ((query.length == 0) || ([utility[@"name"] rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound)
                || ([utility[@"summary"] rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound))
        {
            [shown addObject:utility];
        }
    }
    self.shownUtilities = shown;
    [self.tableView reloadData];

    NSInteger row = -1;
    for (NSUInteger i = 0; i < shown.count; i++)
    {
        if ([shown[i][@"path"] isEqualToString:path ?: @""])
        {
            row = (NSInteger)i;
            break;
        }
    }
    if ((row < 0) && (shown.count > 0) && ((path == nil) || (self.dirty == NO)))
    {
        row = 0;
    }

    if (row >= 0)
    {
        [self.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        NSDictionary * fresh = shown[row];
        if ((self.dirty == NO) || (self.currentUtility == nil))
        {
            [self loadUtilityIntoEditor:fresh];
        }
    }
    else
    {
        [self.tableView deselectAll:nil];
        if (self.dirty == NO)
        {
            [self loadUtilityIntoEditor:nil];
        }
    }
}

- (void)controlTextDidChange:(NSNotification *)notification
{
    if (notification.object == self.searchField)
    {
        if ([self confirmLeavingEditor])
        {
            [self applyFilterSelectingPath:self.currentUtility[@"path"]];
        }
    }
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return (NSInteger)self.shownUtilities.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    NSTextField * field = [tableView makeViewWithIdentifier:column.identifier owner:self];
    if (field == nil)
    {
        field = [NSTextField labelWithString:@""];
        field.identifier = column.identifier;
        field.lineBreakMode = NSLineBreakByTruncatingTail;
    }
    NSDictionary * utility = self.shownUtilities[row];
    BOOL broken = (utility[@"error"] != nil);
    if ([column.identifier isEqualToString:@"name"])
    {
        field.stringValue = utility[@"name"];
        field.toolTip = utility[@"name"];     // the whole name, when the column is too narrow for it
        field.textColor = broken ? [NSColor systemRedColor] : [NSColor labelColor];
    }
    else
    {
        field.stringValue = broken ? @"Error" : ([utility[@"builtIn"] boolValue] ? @"Built-in" : @"Mine");
        field.textColor = broken ? [NSColor systemRedColor] : [NSColor secondaryLabelColor];
    }
    return field;
}

- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row
{
    NSDictionary * target = self.shownUtilities[row];
    if ([target[@"path"] isEqualToString:self.currentUtility[@"path"] ?: @""])
    {
        return YES;
    }
    return [self confirmLeavingEditor];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
    NSInteger row = self.tableView.selectedRow;
    NSDictionary * target = (row >= 0) ? self.shownUtilities[row] : nil;
    if ((target != nil) && ([target[@"path"] isEqualToString:self.currentUtility[@"path"] ?: @""] == NO))
    {
        [self loadUtilityIntoEditor:target];
    }
}

#pragma mark - editor

- (void)loadUtilityIntoEditor:(NSDictionary *)utility
{
    self.loadingEditor = YES;
    self.currentUtility = utility;
    self.dirty = NO;
    self.editorView.code = utility[@"source"] ?: @"";
    self.editorView.editable = (utility != nil) && ([utility[@"builtIn"] boolValue] == NO);
    self.loadingEditor = NO;

    self.nameLabel.stringValue = utility ? utility[@"name"] : @"No utility selected";
    self.summaryLabel.stringValue = utility ? utility[@"summary"] : @"Choose a utility in the list, or click New to write one.";
    self.pathLabel.stringValue = utility ? ([utility[@"builtIn"] boolValue]
            ? @"Built-in utility (read only). Duplicate it to make your own copy to edit."
            : utility[@"path"]) : @"";
    [self layoutDetails];
    [self validateEditor];
    [self updateButtons];
}

- (void)editorChanged
{
    if (self.loadingEditor)
    {
        return;
    }
    self.dirty = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(validateEditor) object:nil];
    [self performSelector:@selector(validateEditor) withObject:nil afterDelay:0.4];
    [self updateButtons];
}

// shows whether the text in the editor is a valid utility
- (void)validateEditor
{
    if (self.currentUtility == nil)
    {
        self.validUtility = nil;
        self.statusLabel.stringValue = @"";
        [self updateButtons];
        [self updateShownView];
        return;
    }

    NSString * problem = nil;
    NSDictionary * utility = [[JSUtilityLibrary sharedLibrary] utilityFromSource:self.editorView.code
            path:self.currentUtility[@"path"] builtIn:[self.currentUtility[@"builtIn"] boolValue] error:&problem];
    self.validUtility = utility;

    if (utility != nil)
    {
        NSUInteger count = [utility[@"parameters"] count];
        self.statusLabel.textColor = [NSColor systemGreenColor];
        self.statusLabel.stringValue = [NSString stringWithFormat:@"Valid utility “%@” with %lu option%@.%@",
                utility[@"name"], (unsigned long)count, (count == 1) ? @"" : @"s",
                self.dirty ? @" Not saved yet." : @""];
    }
    else
    {
        self.statusLabel.textColor = [NSColor systemRedColor];
        self.statusLabel.stringValue = problem ?: @"Not a valid utility.";
    }
    [self updateButtons];
    [self updateShownView];
}

- (void)updateButtons
{
    BOOL hasUtility = (self.currentUtility != nil);
    BOOL builtIn = [self.currentUtility[@"builtIn"] boolValue];
    self.duplicateButton.enabled = hasUtility;
    self.deleteButton.enabled = hasUtility && (builtIn == NO);
    self.revealButton.enabled = hasUtility;
    self.saveButton.enabled = hasUtility && (builtIn == NO) && self.dirty;
    self.revertButton.enabled = hasUtility && (builtIn == NO) && self.dirty;
    self.runButton.enabled = (self.validUtility != nil);
}

// Asks what to do with unsaved changes. Returns NO if the user cancels.
- (BOOL)confirmLeavingEditor
{
    if (self.dirty == NO)
    {
        return YES;
    }
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = [NSString stringWithFormat:@"Save changes to “%@”?", self.currentUtility[@"name"]];
    alert.informativeText = @"Your changes will be lost if you don't save them.";
    [alert addButtonWithTitle:@"Save"];
    [alert addButtonWithTitle:@"Don't Save"];
    [alert addButtonWithTitle:@"Cancel"];
    NSModalResponse response = [alert runModal];
    if (response == NSAlertFirstButtonReturn)
    {
        return [self saveCurrent];
    }
    if (response == NSAlertSecondButtonReturn)
    {
        self.dirty = NO;
        return YES;
    }
    return NO;
}

#pragma mark - actions

- (BOOL)saveCurrent
{
    if ((self.currentUtility == nil) || [self.currentUtility[@"builtIn"] boolValue])
    {
        return YES;
    }
    NSError * error = nil;
    if ([self.editorView.code writeToFile:self.currentUtility[@"path"] atomically:YES
            encoding:NSUTF8StringEncoding error:&error] == NO)
    {
        [[NSAlert alertWithError:error] runModal];
        return NO;
    }
    self.dirty = NO;
    NSString * path = self.currentUtility[@"path"];
    self.currentUtility = nil;                  // so that the list reloads the saved file
    self.allUtilities = [[JSUtilityLibrary sharedLibrary] utilities];
    [self applyFilterSelectingPath:path];
    return YES;
}

- (IBAction)saveAction:(id)sender
{
    [self saveCurrent];
}

- (IBAction)revertAction:(id)sender
{
    NSDictionary * saved = nil;
    for (NSDictionary * utility in [[JSUtilityLibrary sharedLibrary] utilities])
    {
        if ([utility[@"path"] isEqualToString:self.currentUtility[@"path"]])
        {
            saved = utility;
        }
    }
    self.dirty = NO;
    [self loadUtilityIntoEditor:saved];
}

- (void)selectPath:(NSString *)path
{
    self.dirty = NO;
    self.currentUtility = nil;
    self.searchField.stringValue = @"";
    self.allUtilities = [[JSUtilityLibrary sharedLibrary] utilities];
    [self applyFilterSelectingPath:path];
}

- (NSString *)askForNameWithMessage:(NSString *)message defaultName:(NSString *)defaultName
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = message;
    alert.informativeText = @"The name appears in the list. The utility is stored as a .js file in your Utilities folder.";
    [alert addButtonWithTitle:@"Create"];
    [alert addButtonWithTitle:@"Cancel"];
    NSTextField * field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 280, 24)];
    field.stringValue = defaultName;
    alert.accessoryView = field;
    alert.window.initialFirstResponder = field;
    if ([alert runModal] != NSAlertFirstButtonReturn)
    {
        return nil;
    }
    NSString * name = [field.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return (name.length > 0) ? name : nil;
}

- (void)createFileNamed:(NSString *)name source:(NSString *)source
{
    NSURL * url = [JSUtilityLibrary newUserFileURLForName:name];
    NSError * error = nil;
    if ([source writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:&error] == NO)
    {
        [[NSAlert alertWithError:error] runModal];
        return;
    }
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kShowsSourceKey];     // it is there to be edited
    [self selectPath:url.path];
    [self.window makeFirstResponder:self.editorView.textView];
}

- (IBAction)newAction:(id)sender
{
    if ([self confirmLeavingEditor] == NO)
    {
        return;
    }
    NSString * name = [self askForNameWithMessage:@"Name for the new utility:" defaultName:@"My Utility"];
    if (name != nil)
    {
        [self createFileNamed:name source:[JSUtilityLibrary templateSourceForName:name]];
    }
}

- (IBAction)duplicateAction:(id)sender
{
    if (self.currentUtility == nil)
    {
        return;
    }
    NSString * name = [self askForNameWithMessage:@"Name for the copy:"
            defaultName:[self.currentUtility[@"name"] stringByAppendingString:@" Copy"]];
    if (name == nil)
    {
        return;
    }

    // put the new name in the first name: '...' of the code
    NSString * source = self.editorView.code;
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:@"name\\s*:\\s*(['\"])(.*?)\\1"
            options:0 error:NULL];
    NSTextCheckingResult * match = [expression firstMatchInString:source options:0 range:NSMakeRange(0, source.length)];
    if (match != nil)
    {
        NSString * escaped = [name stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
        escaped = [escaped stringByReplacingOccurrencesOfString:@"'" withString:@"\\'"];
        NSString * quote = [source substringWithRange:[match rangeAtIndex:1]];
        if ([quote isEqualToString:@"\""])
        {
            escaped = [name stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
        }
        NSString * replacement = [NSString stringWithFormat:@"name: %@%@%@", quote, escaped, quote];
        source = [source stringByReplacingCharactersInRange:match.range withString:replacement];
    }
    if (self.dirty && ([self.currentUtility[@"builtIn"] boolValue] == NO))
    {
        // the copy has the text in the editor, and the original keeps its saved file
        self.dirty = NO;
    }
    [self createFileNamed:name source:source];
}

- (IBAction)deleteAction:(id)sender
{
    if ((self.currentUtility == nil) || [self.currentUtility[@"builtIn"] boolValue])
    {
        return;
    }
    NSAlert * alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = [NSString stringWithFormat:@"Move “%@” to the Trash?", self.currentUtility[@"name"]];
    alert.informativeText = @"The file is moved to the Trash, where you can get it back.";
    [alert addButtonWithTitle:@"Move to Trash"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] != NSAlertFirstButtonReturn)
    {
        return;
    }
    NSError * error = nil;
    NSURL * url = [NSURL fileURLWithPath:self.currentUtility[@"path"]];
    if ([[NSFileManager defaultManager] trashItemAtURL:url resultingItemURL:nil error:&error] == NO)
    {
        [[NSAlert alertWithError:error] runModal];
        return;
    }
    [self selectPath:nil];
}

- (IBAction)revealAction:(id)sender
{
    if (self.currentUtility != nil)
    {
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:self.currentUtility[@"path"]]]];
    }
}

- (IBAction)doneAction:(id)sender
{
    [self.window performClose:sender];
}

- (IBAction)guideAction:(id)sender
{
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://macsvg.org/user-guide/javascript-utilities/"]];
}

- (IBAction)runAction:(id)sender
{
    if (self.validUtility == nil)
    {
        return;
    }

    MacSVGDocumentWindowController * windowController = nil;
    for (NSWindow * window in NSApp.orderedWindows)
    {
        if ([window.windowController isKindOfClass:[MacSVGDocumentWindowController class]])
        {
            windowController = (MacSVGDocumentWindowController *)window.windowController;
            break;
        }
    }
    if (windowController == nil)
    {
        NSAlert * alert = [[NSAlert alloc] init];
        alert.messageText = @"No document is open";
        alert.informativeText = @"Open an SVG document, then run the utility on it.";
        [alert beginSheetModalForWindow:self.window completionHandler:nil];
        return;
    }

    // runs the text in the editor, saved or not
    [windowController.window makeKeyAndOrderFront:nil];
    [JSUtilityRunner runUtility:self.validUtility forWindowController:windowController];
}

@end
