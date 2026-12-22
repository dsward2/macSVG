//
//  ApprovedScriptsList.m
//  macSVG
//

#import "ApprovedScriptsList.h"
#import "ScriptNetworkPolicy.h"

@interface ApprovedScriptsList () <NSTableViewDataSource, NSTableViewDelegate>
@property (strong) NSWindow * sheet;
@property (strong) NSTableView * tableView;
@property (strong) NSTextField * emptyLabel;
@property (strong) NSButton * withdrawButton;
@property (copy) NSArray * scripts;
@end


@implementation ApprovedScriptsList

+ (void)showOnWindow:(NSWindow *)window
{
    ApprovedScriptsList * list = [[ApprovedScriptsList alloc] init];
    [list buildSheet];
    [list reload];

    // the block keeps the list, the target of the buttons, until the sheet has ended
    [window beginSheet:list.sheet completionHandler:^(NSModalResponse response) {
        list.tableView.dataSource = nil;
        list.tableView.delegate = nil;
        [list.sheet orderOut:nil];
    }];
}

- (void)reload
{
    self.scripts = [ScriptNetworkPolicy scriptsWithApprovedAddresses];
    [self.tableView reloadData];
    [self.tableView deselectAll:nil];
    self.emptyLabel.hidden = (self.scripts.count > 0);
    self.withdrawButton.enabled = NO;
}

- (void)withdrawAction:(id)sender
{
    NSArray * selected = [self.scripts objectsAtIndexes:self.tableView.selectedRowIndexes];
    [ScriptNetworkPolicy withdrawAddressesOfScripts:[selected valueForKey:@"identifier"]];
    [self reload];
}

- (void)doneAction:(id)sender
{
    [self.sheet.sheetParent endSheet:self.sheet];
}

//==================================================================================
//	table view
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return self.scripts.count;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
    self.withdrawButton.enabled = (self.tableView.numberOfSelectedRows > 0);
}

// Every address must be readable, so a row is as high as its longest text
- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
    NSTextField * label = [NSTextField wrappingLabelWithString:@""];
    label.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
    CGFloat height = 16;
    for (NSTableColumn * column in tableView.tableColumns)
    {
        label.stringValue = [self textForColumn:column.identifier script:self.scripts[row]];
        CGFloat width = MAX(column.width - 8, 20);      // the margins, and some room for the cell's own
        height = MAX(height, [label.cell cellSizeForBounds:NSMakeRect(0, 0, width, 10000)].height);
    }
    return ceil(height) + 8;
}

- (void)tableViewColumnDidResize:(NSNotification *)notification
{
    [self.tableView noteHeightOfRowsWithIndexesChanged:
            [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.tableView.numberOfRows)]];
}

- (NSString *)textForColumn:(NSString *)column script:(NSDictionary *)script
{
    if ([column isEqualToString:@"drawing"])
    {
        return script[@"document"] ?: @"Not recorded";
    }
    if ([column isEqualToString:@"summary"])
    {
        return script[@"summary"] ?: @"Not recorded";
    }
    if ([column isEqualToString:@"addresses"])
    {
        return [script[@"addresses"] componentsJoinedByString:@"\n"];
    }
    return [NSDateFormatter localizedStringFromDate:script[@"date"]
            dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle];
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSTableCellView * cell = [tableView makeViewWithIdentifier:tableColumn.identifier owner:nil];
    if (cell == nil)
    {
        cell = [[NSTableCellView alloc] init];
        cell.identifier = tableColumn.identifier;
        NSTextField * label = [NSTextField wrappingLabelWithString:@""];
        label.selectable = NO;      // a click selects the row
        label.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                forOrientation:NSLayoutConstraintOrientationHorizontal];
        [cell addSubview:label];
        cell.textField = label;
        [NSLayoutConstraint activateConstraints:@[
            [label.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:2],
            [label.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-2],
            [label.topAnchor constraintEqualToAnchor:cell.topAnchor constant:4],
            [label.bottomAnchor constraintEqualToAnchor:cell.bottomAnchor constant:-4]]];
    }
    cell.textField.stringValue = [self textForColumn:tableColumn.identifier script:self.scripts[row]];
    return cell;
}

//==================================================================================
//	the sheet
//==================================================================================

- (void)addColumn:(NSString *)identifier title:(NSString *)title width:(CGFloat)width
{
    NSTableColumn * column = [[NSTableColumn alloc] initWithIdentifier:identifier];
    column.title = title;
    column.width = width;
    column.minWidth = 80;
    [self.tableView addTableColumn:column];
}

- (void)buildSheet
{
    NSTextField * title = [NSTextField labelWithString:@"Scripts allowed to use the network"];
    title.font = [NSFont boldSystemFontOfSize:14];

    self.tableView = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 740, 220)];
    [self addColumn:@"drawing" title:@"Drawing" width:130];
    [self addColumn:@"summary" title:@"The AI app’s description" width:200];
    [self addColumn:@"addresses" title:@"May load from" width:250];
    [self addColumn:@"date" title:@"Approved" width:130];
    self.tableView.allowsMultipleSelection = YES;
    self.tableView.usesAlternatingRowBackgroundColors = YES;
    self.tableView.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.tableView setAccessibilityLabel:@"Scripts allowed to use the network"];

    NSScrollView * scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 760, 240)];
    scrollView.hasVerticalScroller = YES;
    scrollView.borderType = NSBezelBorder;
    scrollView.documentView = self.tableView;
    [scrollView setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];

    self.emptyLabel = [NSTextField labelWithString:@"No scripts have permission."];
    self.emptyLabel.textColor = [NSColor secondaryLabelColor];
    self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField * note = [NSTextField wrappingLabelWithString:
            @"Withdraw takes effect at once, also in open drawings. The script stays in its drawing, but macSVG no "
            @"longer lets it load from these addresses. To allow it again, ask the AI app to propose it again."];
    note.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
    note.textColor = [NSColor secondaryLabelColor];
    [note setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
            forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.withdrawButton = [NSButton buttonWithTitle:@"Withdraw" target:self action:@selector(withdrawAction:)];
    NSButton * done = [NSButton buttonWithTitle:@"Done" target:self action:@selector(doneAction:)];
    done.keyEquivalent = @"\r";
    NSStackView * buttons = [[NSStackView alloc] init];
    [buttons addView:self.withdrawButton inGravity:NSStackViewGravityLeading];
    [buttons addView:done inGravity:NSStackViewGravityTrailing];

    NSArray * views = @[title, scrollView, note, buttons];
    NSStackView * stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 10;
    stack.edgeInsets = NSEdgeInsetsMake(20, 20, 20, 20);
    for (NSView * view in views)
    {
        [view.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-40].active = YES;
    }
    [stack addSubview:self.emptyLabel];
    [self.emptyLabel.centerXAnchor constraintEqualToAnchor:scrollView.centerXAnchor].active = YES;
    [self.emptyLabel.centerYAnchor constraintEqualToAnchor:scrollView.centerYAnchor].active = YES;

    NSWindow * sheet = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 400)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    sheet.releasedWhenClosed = NO;
    sheet.contentView = stack;
    [sheet setContentSize:NSMakeSize(800, 400)];
    sheet.contentMinSize = NSMakeSize(600, 300);
    sheet.initialFirstResponder = self.tableView;
    self.sheet = sheet;
}

@end
