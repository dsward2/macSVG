//
//  AnimatePopoverViewController.m
//  PathElementShapeAnimationEditor
//
//  Created by Douglas Ward on 8/15/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "AnimatePopoverViewController.h"
#import "PathElementShapeAnimationEditor.h"
#import "MacSVGPlugin/MacSVGPluginCallbacks.h"

@interface AnimatePopoverViewController ()

@end

@implementation AnimatePopoverViewController

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if (self) {
        // Initialization code here.
        createNewAnimateElement = NO;
    }
    return self;
}

//==================================================================================
//	cancelButtonAction
//==================================================================================

- (IBAction)cancelButtonAction:(id)sender
{
    createNewAnimateElement = NO;

    [animatePopover performClose:self];

}

//==================================================================================
//	trimmedStringForTextField
//==================================================================================

- (NSString *)trimmedStringForTextField:(NSTextField *)aTextField
{
    NSCharacterSet * whitespaceSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];

    NSString * result = aTextField.stringValue;
    
    result = [result stringByTrimmingCharactersInSet:whitespaceSet];
    
    return result;
}

//==================================================================================
//	formatBeginString:
//==================================================================================

// Times separated by semicolons. A number gets a unit, other times such as "an1.end + 2s" stay as they are.
- (NSString *)formatBeginString:(NSString *)beginString
{
    NSMutableArray<NSString *> * times = [NSMutableArray array];
    for (NSString * aTimeString in [beginString componentsSeparatedByString:@";"])
    {
        NSString * trimmedTimeString = [aTimeString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmedTimeString.length > 0)
        {
            [times addObject:[self formatDurationString:trimmedTimeString]];
        }
    }
    return [times componentsJoinedByString:@"; "];
}

//==================================================================================
//	formatDurationString:
//==================================================================================

// Only a number gets the unit, not values such as "2min" or "indefinite"
- (NSString *)formatDurationString:(NSString *)durationString
{
    NSScanner * scanner = [NSScanner scannerWithString:durationString];
    double duration = 0;
    if ([scanner scanDouble:&duration] && scanner.isAtEnd)
    {
        return [durationString stringByAppendingString:@"s"];
    }
    return durationString;
}

//==================================================================================
//	doneButtonAction
//==================================================================================

- (IBAction)doneButtonAction:(id)sender
{
    NSDictionary<NSString *, NSString *> * fieldValues = [self fieldValues];
    NSMutableDictionary<NSString *, NSString *> * attributes = [NSMutableDictionary dictionary];

    // For an existing element, only what was edited
    for (NSString * attributeName in fieldValues)
    {
        if (createNewAnimateElement || ([fieldValues[attributeName] isEqualToString:shownFieldValues[attributeName]] == NO))
        {
            attributes[attributeName] = fieldValues[attributeName];
        }
    }

    if (attributes[@"begin"].length > 0)
    {
        attributes[@"begin"] = [self formatBeginString:attributes[@"begin"]];
    }
    if (attributes[@"dur"].length > 0)
    {
        attributes[@"dur"] = [self formatDurationString:attributes[@"dur"]];
    }

    BOOL isDone = createNewAnimateElement ?
            [pathElementShapeAnimationEditor addAnimateElementWithAttributes:attributes] :
            [pathElementShapeAnimationEditor setAttributes:attributes ofAnimateElementWithMacsvgid:animateMacsvgid];

    if (isDone)
    {
        createNewAnimateElement = NO;
        [animatePopover performClose:self];
    }
}

//==================================================================================
//	fieldValues
//==================================================================================

- (NSDictionary<NSString *, NSString *> *)fieldValues
{
    // The first button is "Indefinite", the second is for the value in the field
    NSString * repeatCountString = (repeatCountMatrix.selectedColumn == 1) ?
            [self trimmedStringForTextField:repeatCountTextField] : @"indefinite";

    return @{@"id": [self trimmedStringForTextField:animateElementIDTextField],
            @"begin": [self trimmedStringForTextField:beginAtTimesTextField],
            @"dur": [self trimmedStringForTextField:durationTextField],
            @"repeatCount": repeatCountString,
            @"fill": fillPopUpButton.titleOfSelectedItem ?: @""};
}

//==================================================================================
//	loadSettingsForNewAnimateElement
//==================================================================================

-(void)loadSettingsForNewAnimateElement
{
    createNewAnimateElement = YES;

    NSString * idString =
            [pathElementShapeAnimationEditor.macSVGPluginCallbacks
            uniqueIDForElementTagName:@"animate" pendingIDs:NULL];
    //NSString * idString = @"UnknownID";
    animateElementIDTextField.stringValue = idString;

    NSString * beginString = @"0s";
    beginAtTimesTextField.stringValue = beginString;

    NSString * durString = @"1";
    durationTextField.stringValue = durString;

    [repeatCountMatrix selectCellAtRow:0 column:0];

    NSString * repeatCountString = @"0";
    repeatCountTextField.stringValue = repeatCountString;

    NSString * fillString = @"freeze";
    [fillPopUpButton selectItemWithTitle:fillString];
}

//==================================================================================
//	loadSettingsForAnimateElement:
//==================================================================================

-(void)loadSettingsForAnimateElement:(NSXMLElement *)animateElement
{
    createNewAnimateElement = NO;
    animateMacsvgid = [animateElement attributeForName:@"macsvgid"].stringValue;

    animateElementIDTextField.stringValue = [animateElement attributeForName:@"id"].stringValue ?: @"";
    beginAtTimesTextField.stringValue = [animateElement attributeForName:@"begin"].stringValue ?: @"";
    durationTextField.stringValue = [animateElement attributeForName:@"dur"].stringValue ?: @"";

    NSString * repeatCountString = [animateElement attributeForName:@"repeatCount"].stringValue ?: @"";
    BOOL isIndefinite = [repeatCountString isEqualToString:@"indefinite"];
    [repeatCountMatrix selectCellAtRow:0 column:(isIndefinite ? 0 : 1)];
    repeatCountTextField.stringValue = isIndefinite ? @"" : repeatCountString;

    NSString * fillString = [animateElement attributeForName:@"fill"].stringValue ?: @"";
    [fillPopUpButton selectItem:[fillPopUpButton itemWithTitle:fillString]];

    shownFieldValues = [self fieldValues];
}

@end
