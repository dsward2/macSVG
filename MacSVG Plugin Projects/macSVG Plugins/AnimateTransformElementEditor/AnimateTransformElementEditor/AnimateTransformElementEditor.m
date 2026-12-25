//
//  AnimateTransformElementEditor.m
//  AnimateTransformElementEditor
//
//  Created by Douglas Ward on 9/1/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "AnimateTransformElementEditor.h"

@implementation AnimateTransformElementEditor

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"AnimateTransform Element Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"animateTransform"] == YES)
    {
        result = self.pluginName;
    }

    return result;
}

//==================================================================================
//	isEditorForElement:elementName:attribute:
//==================================================================================

// return label if this editor can edit specified element and attribute
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName attribute:(NSString *)attributeName
{   
    NSString * result = NULL;

    if ([elementName isEqualToString:@"animateTransform"] == YES)
    {
        if ([attributeName isEqualToString:@"type"] == YES)
        {
            result = self.pluginName;
        }
        if ([attributeName isEqualToString:@"repeatCount"] == YES)
        {
            result = self.pluginName;
        }
        if ([attributeName isEqualToString:@"calcMode"] == YES)
        {
            result = self.pluginName;
        }
        if ([attributeName isEqualToString:@"dur"] == YES)
        {
            //result = self.pluginName;
        }
        if ([attributeName isEqualToString:@"values"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"begin"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"from"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"to"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"keyTimes"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"keySplines"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"keyPoints"] == YES)
        {
            result = self.pluginName;
        }
    }
    
    return result;
}

//==================================================================================
//	editorPriority:context:
//==================================================================================

- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context
{
    //return 30;
    return 20;
}

//==================================================================================
//	tabs
//==================================================================================

- (NSTabView *)animationTabView
{
    return animateTransformTabView;
}

- (NSArray<NSString *> *)attributeNamesOfTab:(NSInteger)tabIndex
{
    switch (tabIndex)
    {
        case 0: return @[@"from", @"to"];
        case 1: return @[@"values"];
        default: return @[];
    }
}

- (NSInteger)tabIndexOfElement:(NSXMLElement *)element
{
    if ([element attributeForName:@"values"] != NULL)
    {
        return 1;
    }
    return ([element attributeForName:@"from"] != NULL || [element attributeForName:@"to"] != NULL) ? 0 : -1;
}

//==================================================================================
//	controlsForAttributes
//==================================================================================

- (NSDictionary<NSString *, NSControl *> *)controlsForAttributes
{
    NSMutableDictionary * result = [[super controlsForAttributes] mutableCopy];
    result[@"type"] = typePopUpButton;
    return result;
}

//==================================================================================
//	showElementAgain:
//==================================================================================

- (void)showElementAgain:(BOOL)showAll
{
    [super showElementAgain:showAll];
    durStepper.doubleValue = durTextField.stringValue.doubleValue;
}

//==================================================================================
//	columnTitles
//==================================================================================

// The numbers of one value for the selected type
- (NSArray<NSString *> *)columnTitles
{
    NSString * typeString = typePopUpButton.titleOfSelectedItem;
    if ([typeString isEqualToString:@"rotate"])
    {
        return @[@"degrees", @"center x", @"center y"];
    }
    if ([typeString isEqualToString:@"skewX"])
    {
        return @[@"x"];
    }
    if ([typeString isEqualToString:@"skewY"])
    {
        return @[@"y"];
    }
    return @[@"x", @"y"];
}

//==================================================================================
//	configureValuesTableView
//==================================================================================

- (void)configureValuesTableView
{
    while (valuesTableView.tableColumns.count > 0)
    {
        [valuesTableView removeTableColumn:valuesTableView.tableColumns.lastObject];
    }

    valuesTableView.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;

    NSTableColumn * indexTableColumn = [[NSTableColumn alloc] initWithIdentifier:@"rowNumber"];
    indexTableColumn.title = @"#";
    indexTableColumn.width = 30.0f;
    indexTableColumn.minWidth = 30.0f;
    indexTableColumn.maxWidth = 100.0f;
    [valuesTableView addTableColumn:indexTableColumn];

    NSArray<NSString *> * columnTitles = [self columnTitles];
    float columnWidth = (valuesTableView.bounds.size.width - 30.0f) / columnTitles.count;
    for (NSInteger i = 0; i < columnTitles.count; i++)
    {
        NSTableColumn * tableColumn = [[NSTableColumn alloc]
                initWithIdentifier:[NSString stringWithFormat:@"column%ld", (i + 1)]];
        tableColumn.title = columnTitles[i];
        tableColumn.width = columnWidth;
        tableColumn.minWidth = 60.0f;
        tableColumn.maxWidth = 100.0f;
        [valuesTableView addTableColumn:tableColumn];
    }

    valuesTableView.rowHeight = 14.0f;
    [valuesTableView reloadData];
}

//==================================================================================
//	table of values
//==================================================================================

- (void)configureAnimationKeyValuesWithUseKeyPoints:(BOOL)useKeyPoints
{
    [super configureAnimationKeyValuesWithUseKeyPoints:useKeyPoints];
    [self configureValuesTableView];
}

- (NSString *)valuesStateOfElement:(NSXMLElement *)element
{
    return [NSString stringWithFormat:@"%@ %@", [self valueOfAttribute:@"type" element:element],
            [super valuesStateOfElement:element]];
}

// A value can have fewer numbers than there are columns, such as only the degrees of a rotation
- (NSString *)stringForValuesRow:(NSArray<NSString *> *)rowArray
{
    NSMutableArray<NSString *> * items = [NSMutableArray array];
    for (NSString * item in rowArray)
    {
        if (items.count < [self columnTitles].count)
        {
            [items addObject:[item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
        }
    }
    while (items.count > 0 && items.lastObject.length == 0)
    {
        [items removeLastObject];
    }
    if (items.count == 2 && [self columnTitles].count == 3)
    {
        [items addObject:@"0"];     // a rotation has a center with x and y, or none
    }
    for (NSInteger i = 0; i < items.count; i++)
    {
        if (items[i].length == 0)
        {
            items[i] = @"0";
        }
    }
    return [items componentsJoinedByString:@" "];
}

- (NSArray<NSString *> *)newValuesRow
{
    NSMutableArray<NSString *> * result = [NSMutableArray array];
    while (result.count < [self columnTitles].count)
    {
        [result addObject:@"0"];
    }
    return result;
}

//==================================================================================
//	typePopupButtonAction:
//==================================================================================

- (IBAction)typePopupButtonAction:(id)sender
{
    [self configureValuesTableView];
}

//==================================================================================
//    attributeDurStepperAction:
//==================================================================================

- (IBAction)attributeDurStepperAction:(id)sender
{
    NSString * durValueString = durTextField.stringValue;
    
    NSString * timeUnit = @"";
    
    NSRange hTimeUnitRange;
    NSRange minTimeUnitRange;
    NSRange sTimeUnitRange;

    hTimeUnitRange = [durValueString rangeOfString:@"h"];
    minTimeUnitRange = [durValueString rangeOfString:@"min"];
    sTimeUnitRange = [durValueString rangeOfString:@"s"];
    
    if (hTimeUnitRange.location != NSNotFound)
    {
        timeUnit = @"h";
        durValueString = [durValueString stringByReplacingCharactersInRange:hTimeUnitRange withString:@""];
    }
    else if (minTimeUnitRange.location != NSNotFound)
    {
        timeUnit = @"min";
        durValueString = [durValueString stringByReplacingCharactersInRange:minTimeUnitRange withString:@""];
    }
    else if (sTimeUnitRange.location != NSNotFound)
    {
        timeUnit = @"s";
        durValueString = [durValueString stringByReplacingCharactersInRange:sTimeUnitRange withString:@""];
    }
    
    NSNumberFormatter * numberFormatter = [[NSNumberFormatter alloc] init];
    NSNumber * aNumber = [numberFormatter numberFromString:durValueString];
    
    if (aNumber != NULL)
    {
        NSString * newDurValue = [NSString stringWithFormat:@"%@%@", durStepper.stringValue, timeUnit];
    
        durTextField.stringValue = newDurValue;
    }
}

@end
