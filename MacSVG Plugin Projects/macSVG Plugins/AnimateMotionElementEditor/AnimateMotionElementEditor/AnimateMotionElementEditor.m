//
//  AnimateMotionElementEditor.m
//  AnimateMotionElementEditor
//
//  Created by Douglas Ward on 8/26/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "AnimateMotionElementEditor.h"

@implementation AnimateMotionElementEditor

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"AnimateMotion Element Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"animateMotion"] == YES)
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

    if ([elementName isEqualToString:@"animateMotion"] == YES)
    {
        if ([attributeName isEqualToString:@"values"] == YES)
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
    }
    
    return result;
}

//==================================================================================
//	editorPriority:context:
//==================================================================================

- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context
{
    return 30;
}

//==================================================================================
//	tabs
//==================================================================================

- (NSTabView *)animationTabView
{
    return animateMotionTabView;
}

- (NSArray<NSString *> *)attributeNamesOfTab:(NSInteger)tabIndex
{
    switch (tabIndex)
    {
        case 0: return @[@"from", @"to"];
        case 1: return @[@"values"];
        case 2: return @[@"path"];
        case 3: return @[@"mpath"];
        default: return @[];
    }
}

// If there are several, the animation uses the first of these
- (NSInteger)tabIndexOfElement:(NSXMLElement *)element
{
    if ([self valueOfAttribute:@"mpath" element:element].length > 0)
    {
        return 3;
    }
    if ([element attributeForName:@"path"] != NULL)
    {
        return 2;
    }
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
    result[@"path"] = pathTextField;
    result[@"mpath"] = mpathPopUpButton;
    result[@"rotate"] = pathRotateComboBox;
    result[@"rotate 2"] = mpathRotateComboBox;      // the same attribute, on the mpath tab
    return result;
}

//==================================================================================
//	table of values
//==================================================================================

- (NSArray<NSString *> *)newValuesRow
{
    return @[@"0", @"0"];
}

- (BOOL)usesKeyPoints
{
    return YES;
}

//==================================================================================
//	showElementAgain:
//==================================================================================

- (void)showElementAgain:(BOOL)showAll
{
    [self loadMpathOptions];
    [super showElementAgain:showAll];
}

//==================================================================================
//	hrefNodeOfMpathElement:
//==================================================================================

- (NSXMLNode *)hrefNodeOfMpathElement:(NSXMLElement *)mpathElement
{
    return [mpathElement attributeForName:@"href"] ?: [mpathElement attributeForName:@"xlink:href"];
}

//==================================================================================
//	valueOfAttribute:element:
//==================================================================================

// For "mpath", the id in an <mpath xlink:href="#id"/> child element
- (NSString *)valueOfAttribute:(NSString *)attributeName element:(NSXMLElement *)element
{
    if ([attributeName isEqualToString:@"mpath"] == NO)
    {
        return [super valueOfAttribute:attributeName element:element];
    }

    NSString * result = [self hrefNodeOfMpathElement:[element elementsForName:@"mpath"].firstObject].stringValue ?: @"";
    result = [result stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([result hasPrefix:@"url("] && [result hasSuffix:@")"])
    {
        result = [result substringWithRange:NSMakeRange(4, result.length - 5)];
    }
    return [result hasPrefix:@"#"] ? [result substringFromIndex:1] : result;
}

//==================================================================================
//	setValue:ofAttribute:inCopy:
//==================================================================================

- (void)setValue:(NSString *)value ofAttribute:(NSString *)attributeName inCopy:(NSXMLElement *)elementCopy
{
    if ([attributeName isEqualToString:@"mpath"] == NO)
    {
        [super setValue:value ofAttribute:attributeName inCopy:elementCopy];
        return;
    }

    NSArray<NSXMLElement *> * mpathElementsArray = [elementCopy elementsForName:@"mpath"];
    if (value.length == 0)
    {
        for (NSXMLElement * aMpathElement in mpathElementsArray)
        {
            [aMpathElement detach];
        }
        return;
    }

    NSString * href = [@"#" stringByAppendingString:value];
    NSXMLElement * mpathElement = mpathElementsArray.firstObject;
    NSXMLNode * hrefNode = [self hrefNodeOfMpathElement:mpathElement];
    if (hrefNode != NULL)
    {
        hrefNode.stringValue = href;
        return;
    }
    if (mpathElement == NULL)
    {
        mpathElement = [[NSXMLElement alloc] initWithName:@"mpath"];
        [self assignMacsvgidsForNode:mpathElement];
        [elementCopy addChild:mpathElement];
    }
    // Uses xlink:href only if the document declares the xlink prefix, so that the file stays well formed
    BOOL hasXlink = ([[self.targetElement.rootDocument rootElement] namespaceForPrefix:@"xlink"] != NULL);
    [mpathElement addAttribute:[NSXMLNode attributeWithName:(hasXlink ? @"xlink:href" : @"href") stringValue:href]];
}

//==================================================================================
//	loadMpathOptions
//==================================================================================

// The menu also has the path that the element uses if there is no such path in the document
- (void)loadMpathOptions
{
    NSString * selectedPathID = mpathPopUpButton.titleOfSelectedItem ?: @"";
    NSString * usedPathID = [self valueOfAttribute:@"mpath" element:[self targetElement]];

    [mpathPopUpButton removeAllItems];
    [mpathPopUpButton addItemWithTitle:@""];

    for (NSXMLElement * aPathElement in [self findAllPathElements])
    {
        NSString * pathID = [aPathElement attributeForName:@"id"].stringValue;
        if (pathID.length > 0)
        {
            [mpathPopUpButton addItemWithTitle:pathID];
        }
    }
    if (usedPathID.length > 0 && [mpathPopUpButton itemWithTitle:usedPathID] == NULL)
    {
        [mpathPopUpButton addItemWithTitle:usedPathID];
    }

    [mpathPopUpButton selectItemWithTitle:
            ([mpathPopUpButton itemWithTitle:selectedPathID] != NULL) ? selectedPathID : usedPathID];
}

//==================================================================================
//	findAllPathElements
//==================================================================================

 -(NSArray *)findAllPathElements
 {       
    NSArray * resultArray = NULL;
    
    NSXMLElement * rootElement = [self.svgXmlDocument rootElement];
    
    NSString * xpathQuery = @".//path";
    
    NSError * error = NULL;
    resultArray = [rootElement nodesForXPath:xpathQuery error:&error];
    
    return resultArray;
}

//==================================================================================
//	rotate
//==================================================================================

- (NSInteger)numberOfItemsInComboBox:(NSComboBox *)aComboBox
{
    return (aComboBox == pathRotateComboBox || aComboBox == mpathRotateComboBox) ? 4 : [super numberOfItemsInComboBox:aComboBox];
}

- (id)comboBox:(NSComboBox *)aComboBox objectValueForItemAtIndex:(NSInteger)index
{
    if (aComboBox == pathRotateComboBox || aComboBox == mpathRotateComboBox)
    {
        NSArray * items = @[@"", @"auto", @"auto-reverse", @"0"];
        return (index >= 0 && index < items.count) ? items[index] : @"";
    }
    return [super comboBox:aComboBox objectValueForItemAtIndex:index];
}

@end
