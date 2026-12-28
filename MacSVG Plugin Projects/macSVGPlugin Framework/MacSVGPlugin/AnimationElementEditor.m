//
//  AnimationElementEditor.m
//  MacSVGPlugin
//

#import "AnimationElementEditor.h"
#import "KeyValuesPopoverViewController.h"

@implementation AnimationElementEditor
{
    BOOL isAwake;

    // What the element had, and what the controls showed for it, when they were last set
    NSMutableDictionary<NSString *, NSString *> * shownAttributes;
    NSMutableDictionary<NSString *, NSString *> * shownControlValues;
    NSString * shownValuesString;
    NSString * shownKeyAttributes;
    NSInteger shownTabIndex;
}

//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib
{
    [super awakeFromNib];

    if (isAwake == NO)
    {
        isAwake = YES;
        self.keyValuesPopoverViewController.macSVGPlugin = self;
        repeatCountComboBox.dataSource = self;
    }
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self)
    {
        self.animationValuesArray = [NSMutableArray array];
        shownAttributes = [NSMutableDictionary dictionary];
        shownControlValues = [NSMutableDictionary dictionary];
        shownTabIndex = -1;
    }
    return self;
}

//==================================================================================
//	for subclasses
//==================================================================================

- (NSTabView *)animationTabView
{
    return NULL;
}

- (NSArray<NSString *> *)attributeNamesOfTab:(NSInteger)tabIndex
{
    return @[];
}

- (NSInteger)tabIndexOfElement:(NSXMLElement *)element
{
    return -1;
}

- (NSDictionary<NSString *, NSControl *> *)controlsForAttributes
{
    return @{@"calcMode": calcModePopUpButton, @"begin": beginTextField, @"dur": durTextField,
            @"repeatCount": repeatCountComboBox, @"from": fromTextField, @"to": toTextField};
}

- (void)selectTabForElement:(NSXMLElement *)element
{
    NSInteger tabIndex = [self tabIndexOfElement:element];
    if (tabIndex >= 0)
    {
        [self.animationTabView selectTabViewItemAtIndex:tabIndex];
    }
}

- (NSString *)valueOfAttribute:(NSString *)attributeName element:(NSXMLElement *)element
{
    return [element attributeForName:attributeName].stringValue ?: @"";
}

- (void)setValue:(NSString *)value ofAttribute:(NSString *)attributeName inCopy:(NSXMLElement *)elementCopy
{
    NSXMLNode * attributeNode = [elementCopy attributeForName:attributeName];
    if (value.length == 0)
    {
        [elementCopy removeAttributeForName:attributeName];
    }
    else if (attributeNode != NULL)
    {
        attributeNode.stringValue = value;
    }
    else
    {
        [elementCopy addAttribute:[NSXMLNode attributeWithName:attributeName stringValue:value]];
    }
}

- (NSString *)valuesStateOfElement:(NSXMLElement *)element
{
    return [self valueOfAttribute:@"values" element:element];
}

- (NSString *)stringForValuesRow:(NSArray<NSString *> *)rowArray
{
    return [[rowArray componentsJoinedByString:@" "]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSArray<NSString *> *)newValuesRow
{
    return @[@"0"];
}

- (BOOL)usesKeyPoints
{
    return NO;
}

//==================================================================================
//	targetElement
//==================================================================================

- (NSXMLElement *)targetElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    return (macsvgid == NULL) ? NULL : [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

//==================================================================================
//	beginEditForXMLElement:domElement:attributeName:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
        attributeName:(NSString *)newAttributeName
        existingValue:(NSString *)existingValue
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement attributeName:newAttributeName
            existingValue:existingValue];

    [self showElementAgain:YES];

    return result;
}

//==================================================================================
//	beginEditForXMLElement:domElement:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement];

    [self showElementAgain:YES];

    return result;
}

#pragma clang diagnostic pop

//==================================================================================
//	attributesDidChange
//==================================================================================

// Undo, the attributes table or this editor may have changed the element
- (void)attributesDidChange
{
    if ([self targetElement] != NULL)
    {
        [self showElementAgain:NO];
    }
}

//==================================================================================
//	valueOfControl:
//==================================================================================

- (NSString *)valueOfControl:(NSControl *)control
{
    if ([control isKindOfClass:[NSPopUpButton class]])
    {
        return ((NSPopUpButton *)control).titleOfSelectedItem ?: @"";
    }
    return control.stringValue ?: @"";
}

//==================================================================================
//	showValue:inControl:
//==================================================================================

// A menu shows nothing if it does not have the value
- (void)showValue:(NSString *)value inControl:(NSControl *)control
{
    if ([control isKindOfClass:[NSPopUpButton class]])
    {
        NSPopUpButton * popUpButton = (NSPopUpButton *)control;
        [popUpButton selectItem:[popUpButton itemWithTitle:value] ?: [popUpButton itemWithTitle:@""]];
    }
    else
    {
        control.stringValue = value;
    }
}

//==================================================================================
//	showElementAgain:
//==================================================================================

// What is the same in the document stays, because someone may be editing it
- (void)showElementAgain:(BOOL)showAll
{
    NSXMLElement * element = [self targetElement];
    if (element != NULL)
    {
        self.pluginTargetXMLElement = element;
    }

    NSDictionary<NSString *, NSControl *> * controls = [self controlsForAttributes];
    for (NSString * key in controls)
    {
        NSString * value = [self valueOfAttribute:[self attributeNameForKey:key] element:element];
        if (showAll || ([value isEqualToString:shownAttributes[key]] == NO))
        {
            shownAttributes[key] = value;
            BOOL isTyped = ([[self valueOfControl:controls[key]] isEqualToString:shownControlValues[key]] == NO);
            if (showAll == NO && isTyped && [self keepsTypedValue])
            {
                continue;
            }
            [self showValue:value inControl:controls[key]];
            shownControlValues[key] = [self valueOfControl:controls[key]];
        }
    }

    NSString * values = [self valuesStateOfElement:element];
    BOOL valuesDiffer = (showAll || ([values isEqualToString:shownAttributes[@"values"]] == NO));
    if (valuesDiffer)
    {
        shownAttributes[@"values"] = values;
    }
    BOOL valuesAreTyped = ([[self valuesString] isEqualToString:shownValuesString] == NO);
    if (valuesDiffer && (showAll || valuesAreTyped == NO || [self keepsTypedValue] == NO))
    {
        NSInteger selectedRow = showAll ? -1 : valuesTableView.selectedRow;
        [self configureAnimationKeyValuesWithUseKeyPoints:self.usesKeyPoints];
        shownValuesString = [self valuesString];
        if (selectedRow >= 0 && selectedRow < self.animationValuesArray.count)
        {
            [valuesTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:selectedRow] byExtendingSelection:NO];
        }
    }

    NSString * keyAttributes = [self keyAttributesOfElement:element];
    if (showAll || ([keyAttributes isEqualToString:shownKeyAttributes] == NO))
    {
        shownKeyAttributes = keyAttributes;
        [self.keyValuesPopoverViewController forgetKeyValues];
    }

    NSInteger tabIndex = [self tabIndexOfElement:element];
    if (showAll)
    {
        [self selectTabForElement:element];
    }
    else if (tabIndex != shownTabIndex && tabIndex >= 0 && [self attributeNamesOfTab:[self selectedTabIndex]].count > 0)
    {
        [self.animationTabView selectTabViewItemAtIndex:tabIndex];
    }
    shownTabIndex = tabIndex;
}

// A subclass with two controls for one attribute has a key such as "rotate 2" for the second
- (NSString *)attributeNameForKey:(NSString *)key
{
    return [key componentsSeparatedByString:@" "].firstObject;
}

- (NSString *)keyAttributesOfElement:(NSXMLElement *)element
{
    NSMutableArray * values = [NSMutableArray array];
    for (NSString * attributeName in @[@"keyTimes", @"keySplines", @"keyPoints"])
    {
        [values addObject:[self valueOfAttribute:attributeName element:element]];
    }
    return [values componentsJoinedByString:@"|"];
}

- (NSInteger)selectedTabIndex
{
    NSTabViewItem * tabViewItem = self.animationTabView.selectedTabViewItem;
    return (tabViewItem == NULL) ? -1 : [self.animationTabView indexOfTabViewItem:tabViewItem];
}

//==================================================================================
//	configureAnimationKeyValuesWithUseKeyPoints:
//==================================================================================

- (void)configureAnimationKeyValuesWithUseKeyPoints:(BOOL)useKeyPoints
{
    [super configureAnimationKeyValuesWithUseKeyPoints:useKeyPoints];

    if ([self.pluginTargetXMLElement attributeForName:@"values"] == NULL)
    {
        [self.animationValuesArray removeAllObjects];
    }
    [valuesTableView reloadData];
}

//==================================================================================
//	valuesString
//==================================================================================

- (NSArray<NSString *> *)valuesStringsArray
{
    NSMutableArray<NSString *> * result = [NSMutableArray array];
    for (NSArray<NSString *> * rowArray in self.animationValuesArray)
    {
        NSString * rowString = [self stringForValuesRow:rowArray];
        if (rowString.length > 0)
        {
            [result addObject:rowString];
        }
    }
    return result;
}

- (NSString *)valuesString
{
    return [[self valuesStringsArray] componentsJoinedByString:@";"];
}

//==================================================================================
//	table of values
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return self.animationValuesArray.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSString * cellViewIdentifier = [tableColumn.identifier stringByAppendingString:@"CellView"];
    NSTableCellView * tableCellView = [tableView makeViewWithIdentifier:cellViewIdentifier owner:NULL];
    NSTextField * textField = tableCellView.textField;

    // The first column has the row number
    NSInteger itemIndex = [tableView.tableColumns indexOfObjectIdenticalTo:tableColumn] - 1;
    NSString * resultString = @"";
    if (itemIndex < 0)
    {
        resultString = [NSString stringWithFormat:@"%ld", (row + 1)];
        textField.editable = NO;
    }
    else
    {
        textField.editable = YES;
        textField.delegate = self;
        textField.target = self;
        textField.action = @selector(itemTextFieldUpdated:);

        if (row < self.animationValuesArray.count)
        {
            NSArray<NSString *> * rowArray = self.animationValuesArray[row];
            if (itemIndex < rowArray.count)
            {
                resultString = rowArray[itemIndex];
            }
        }
    }
    textField.stringValue = resultString;

    return tableCellView;
}

- (IBAction)itemTextFieldUpdated:(id)sender
{
    // -1 if the row is gone
    NSInteger rowIndex = [valuesTableView rowForView:sender];
    NSInteger itemIndex = [valuesTableView columnForView:sender] - 1;
    if (rowIndex < 0 || itemIndex < 0 || rowIndex >= self.animationValuesArray.count)
    {
        return;
    }

    NSString * stringValue = [sender stringValue];
    NSMutableArray<NSString *> * rowArray = self.animationValuesArray[rowIndex];
    if (itemIndex >= rowArray.count && stringValue.length == 0)
    {
        return;
    }
    while (rowArray.count <= itemIndex)
    {
        [rowArray addObject:@"0"];
    }
    rowArray[itemIndex] = [stringValue copy];
}

// Pressing a button does not end the editing of a cell
- (void)endEditingOfValues
{
    NSWindow * window = valuesTableView.window;
    if ([window.firstResponder isKindOfClass:[NSTextView class]])
    {
        id editedControl = ((NSTextView *)window.firstResponder).delegate;
        if ([editedControl isKindOfClass:[NSView class]] && [editedControl isDescendantOf:valuesTableView])
        {
            [window makeFirstResponder:valuesTableView];
        }
    }
}

- (void)controlTextDidBeginEditing:(NSNotification *)aNotification
{
    NSTextField * textField = aNotification.object;
    if ([textField isDescendantOf:valuesTableView])
    {
        textField.backgroundColor = [NSColor textBackgroundColor];
    }
}

- (void)controlTextDidEndEditing:(NSNotification *)aNotification
{
    NSTextField * textField = aNotification.object;
    if ([textField isDescendantOf:valuesTableView])
    {
        [self itemTextFieldUpdated:textField];
        textField.backgroundColor = [NSColor clearColor];
    }
}

- (IBAction)addValuesRow:(id)sender
{
    [self endEditingOfValues];

    // Adds a copy after the selected row, or after the last one
    NSInteger rowIndex = valuesTableView.selectedRow;
    if (rowIndex < 0 || rowIndex >= self.animationValuesArray.count)
    {
        rowIndex = (NSInteger)self.animationValuesArray.count - 1;
    }
    NSArray<NSString *> * newRow = (rowIndex >= 0) ? self.animationValuesArray[rowIndex] : [self newValuesRow];

    [self.animationValuesArray insertObject:[newRow mutableCopy] atIndex:(rowIndex + 1)];
    [valuesTableView reloadData];
    [valuesTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:(rowIndex + 1)] byExtendingSelection:NO];
}

- (IBAction)deleteValuesRow:(id)sender
{
    [self endEditingOfValues];

    NSInteger rowIndex = valuesTableView.selectedRow;
    if (rowIndex < 0 || rowIndex >= self.animationValuesArray.count)
    {
        NSBeep();
        return;
    }

    [self.animationValuesArray removeObjectAtIndex:rowIndex];
    [valuesTableView reloadData];

    rowIndex = MIN(rowIndex, (NSInteger)self.animationValuesArray.count - 1);
    if (rowIndex >= 0)
    {
        [valuesTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:rowIndex] byExtendingSelection:NO];
    }
}

//==================================================================================
//	repeatCount
//==================================================================================

- (NSInteger)numberOfItemsInComboBox:(NSComboBox *)aComboBox
{
    return (aComboBox == repeatCountComboBox) ? 3 : 0;
}

- (id)comboBox:(NSComboBox *)aComboBox objectValueForItemAtIndex:(NSInteger)index
{
    NSArray * items = @[@"", @"0", @"indefinite"];
    return (aComboBox == repeatCountComboBox && index >= 0 && index < items.count) ? items[index] : @"";
}

//==================================================================================
//	editKeyValuesButtonAction:
//==================================================================================

- (IBAction)editKeyValuesButtonAction:(id)sender
{
    NSButton * targetButton = (NSButton *)sender;

    [self endEditingOfValues];

    NSInteger validRowsCount = [self.keyValuesPopoverViewController validRowsCount:self.animationValuesArray];
    [self.keyValuesPopoverViewController loadKeyValuesDataForValidRowsCount:validRowsCount];

    [self.keyValuesPopover showRelativeToRect:targetButton.bounds ofView:targetButton preferredEdge:NSMaxYEdge];
}

//==================================================================================
//	cancelButtonAction:
//==================================================================================

// Shows the document again instead of what was edited here
- (IBAction)cancelButtonAction:(id)sender
{
    NSInteger tabIndex = [self selectedTabIndex];
    [self showElementAgain:YES];
    if (tabIndex >= 0 && [self attributeNamesOfTab:tabIndex].count == 0)
    {
        [self.animationTabView selectTabViewItemAtIndex:tabIndex];
    }
}

//==================================================================================
//	editedValuesOfTab:
//==================================================================================

// What a tab has now. The table of values is not in controlsForAttributes.
- (NSDictionary<NSString *, NSString *> *)valuesOfTab:(NSInteger)tabIndex
{
    NSDictionary<NSString *, NSControl *> * controls = [self controlsForAttributes];
    NSMutableDictionary<NSString *, NSString *> * result = [NSMutableDictionary dictionary];
    for (NSString * attributeName in [self attributeNamesOfTab:tabIndex])
    {
        result[attributeName] = [attributeName isEqualToString:@"values"] ? [self valuesString] :
                [self valueOfControl:controls[attributeName]];
    }
    return result;
}

- (NSString *)shownValueOfAttribute:(NSString *)attributeName
{
    return ([attributeName isEqualToString:@"values"] ? shownValuesString : shownControlValues[attributeName]) ?: @"";
}

- (BOOL)isTabEdited:(NSInteger)tabIndex
{
    NSDictionary<NSString *, NSString *> * values = [self valuesOfTab:tabIndex];
    for (NSString * attributeName in values)
    {
        if ([values[attributeName] isEqualToString:[self shownValueOfAttribute:attributeName]] == NO)
        {
            return YES;
        }
    }
    return NO;
}

- (BOOL)isTabEmpty:(NSInteger)tabIndex
{
    return ([[[self valuesOfTab:tabIndex].allValues componentsJoinedByString:@""] length] == 0);
}

//==================================================================================
//	tabIndexToApply
//==================================================================================

// The tab whose attributes are to be written, or -1 to leave them all as they are
- (NSInteger)tabIndexToApply
{
    NSInteger selectedTabIndex = [self selectedTabIndex];
    BOOL isAnimationTab = ([self attributeNamesOfTab:selectedTabIndex].count > 0);

    if (isAnimationTab && ([self isTabEdited:selectedTabIndex] ||
            (selectedTabIndex != shownTabIndex && [self isTabEmpty:selectedTabIndex] == NO)))
    {
        return selectedTabIndex;
    }
    if (shownTabIndex >= 0 && [self isTabEdited:shownTabIndex])
    {
        return shownTabIndex;
    }
    if (isAnimationTab == NO)
    {
        for (NSInteger tabIndex = self.animationTabView.numberOfTabViewItems - 1; tabIndex >= 0; tabIndex--)
        {
            if ([self isTabEdited:tabIndex])
            {
                return tabIndex;
            }
        }
    }
    return -1;
}

//==================================================================================
//	applyChangesButtonAction:
//==================================================================================

- (IBAction)applyChangesButtonAction:(id)sender
{
    [self endEditingOfValues];

    NSXMLElement * element = [self targetElement];
    if (element == NULL)
    {
        NSBeep();
        return;
    }
    NSXMLElement * elementCopy = [element copy];

    NSInteger tabCount = self.animationTabView.numberOfTabViewItems;
    NSMutableSet<NSString *> * tabAttributes = [NSMutableSet set];
    for (NSInteger tabIndex = 0; tabIndex < tabCount; tabIndex++)
    {
        [tabAttributes addObjectsFromArray:[self attributeNamesOfTab:tabIndex]];
    }

    [self setGeneralAttributesInCopy:elementCopy exceptAttributes:tabAttributes];

    NSInteger tabIndexToApply = [self tabIndexToApply];
    if (tabIndexToApply >= 0)
    {
        NSDictionary<NSString *, NSString *> * values = [self valuesOfTab:tabIndexToApply];
        BOOL isOtherTab = (tabIndexToApply != shownTabIndex);
        for (NSString * attributeName in [self attributeNamesOfTab:tabIndexToApply])
        {
            [tabAttributes removeObject:attributeName];
            if ([values[attributeName] isEqualToString:[self shownValueOfAttribute:attributeName]] == NO)
            {
                [self setValue:values[attributeName] ofAttribute:attributeName inCopy:elementCopy];
            }
        }
        if ([self isTabEmpty:tabIndexToApply] == NO)
        {
            // Otherwise, the animation could use these instead
            for (NSString * attributeName in tabAttributes)
            {
                [self setValue:@"" ofAttribute:attributeName inCopy:elementCopy];
            }
        }

        [self setKeyAttributesInCopy:elementCopy];
        [self removeWrongKeyTimesInCopy:elementCopy tabIndex:tabIndexToApply isOtherTab:isOtherTab];
    }
    else
    {
        [self setKeyAttributesInCopy:elementCopy];
    }

    if ([self.macSVGPluginCallbacks changeElementsToCopies:@[elementCopy] actionName:@"Edit Animation"])
    {
        [self.keyValuesPopoverViewController forgetKeyValues];
        [self showElementAgain:YES keepTab:YES];
    }
}

- (void)showElementAgain:(BOOL)showAll keepTab:(BOOL)keepTab
{
    NSInteger tabIndex = [self selectedTabIndex];
    NSInteger selectedRow = valuesTableView.selectedRow;
    [self showElementAgain:showAll];
    if (keepTab && tabIndex >= 0)
    {
        [self.animationTabView selectTabViewItemAtIndex:tabIndex];
    }
    if (selectedRow >= 0 && selectedRow < self.animationValuesArray.count)
    {
        [valuesTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:selectedRow] byExtendingSelection:NO];
    }
}

//==================================================================================
//	setGeneralAttributesInCopy:exceptAttributes:
//==================================================================================

- (void)setGeneralAttributesInCopy:(NSXMLElement *)elementCopy exceptAttributes:(NSSet<NSString *> *)tabAttributes
{
    NSDictionary<NSString *, NSControl *> * controls = [self controlsForAttributes];
    for (NSString * key in [controls.allKeys sortedArrayUsingSelector:@selector(compare:)])
    {
        NSString * value = [self valueOfControl:controls[key]];
        NSString * attributeName = [self attributeNameForKey:key];
        if ([tabAttributes containsObject:attributeName] == NO && [value isEqualToString:shownControlValues[key]] == NO)
        {
            [self setValue:value ofAttribute:attributeName inCopy:elementCopy];
        }
    }
}

//==================================================================================
//	setKeyAttributesInCopy:
//==================================================================================

// The key values are only for the element that was selected when their window opened
- (void)setKeyAttributesInCopy:(NSXMLElement *)elementCopy
{
    KeyValuesPopoverViewController * keyValuesController = self.keyValuesPopoverViewController;
    NSString * macsvgid = [elementCopy attributeForName:@"macsvgid"].stringValue;
    if (macsvgid == NULL || [keyValuesController.macsvgidOfKeyValues isEqualToString:macsvgid] == NO)
    {
        return;
    }

    NSArray * attributeNames = self.usesKeyPoints ? @[@"keyTimes", @"keySplines", @"keyPoints"] : @[@"keyTimes", @"keySplines"];
    for (NSString * attributeName in attributeNames)
    {
        NSMutableArray<NSString *> * items = [NSMutableArray array];
        for (NSDictionary * keyValuesDictionary in keyValuesController.keyValuesArray)
        {
            NSString * item = keyValuesDictionary[attributeName];
            if (item.length > 0)
            {
                [items addObject:item];
            }
        }
        // No semicolon at the end, which some browsers do not accept
        [self setValue:[items componentsJoinedByString:@";"] ofAttribute:attributeName inCopy:elementCopy];
    }
}

//==================================================================================
//	removeWrongKeyTimesInCopy:tabIndex:isOtherTab:
//==================================================================================

- (NSInteger)itemsCountOfAttribute:(NSString *)attributeName element:(NSXMLElement *)element
{
    NSInteger result = 0;
    for (NSString * item in [[self valueOfAttribute:attributeName element:element] componentsSeparatedByString:@";"])
    {
        if ([item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length > 0)
        {
            result++;
        }
    }
    return result;
}

// An animation does not run if it has another number of key times than values
- (void)removeWrongKeyTimesInCopy:(NSXMLElement *)elementCopy tabIndex:(NSInteger)tabIndex isOtherTab:(BOOL)isOtherTab
{
    NSInteger keyTimesCount = [self itemsCountOfAttribute:@"keyTimes" element:elementCopy];
    if (keyTimesCount == 0)
    {
        return;
    }

    NSInteger expectedCount = keyTimesCount;
    NSArray<NSString *> * attributeNames = [self attributeNamesOfTab:tabIndex];
    if ([attributeNames containsObject:@"values"])
    {
        expectedCount = [self itemsCountOfAttribute:@"values" element:elementCopy];
    }
    else if ([attributeNames containsObject:@"from"])
    {
        expectedCount = 2;
    }
    else if (isOtherTab)
    {
        expectedCount = [self itemsCountOfAttribute:@"keyPoints" element:elementCopy];     // for a path
    }

    if (keyTimesCount != expectedCount)
    {
        for (NSString * attributeName in @[@"keyTimes", @"keySplines", @"keyPoints"])
        {
            [self setValue:@"" ofAttribute:attributeName inCopy:elementCopy];
        }
    }
}

@end
