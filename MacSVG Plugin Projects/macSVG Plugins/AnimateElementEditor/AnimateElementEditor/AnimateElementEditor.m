//
//  AnimateElementEditor.m
//  AnimateElementEditor
//
//  Created by Douglas Ward on 9/4/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "AnimateElementEditor.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGHelpManager.h"

@implementation AnimateElementEditor

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"Animate Element Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"animate"] == YES)
    {
        result = self.pluginName;
    }

    return result;
}

//==================================================================================
//	isEditorForElement:elementName:attribute:
//==================================================================================

// The attributes of <animate> have their own editors
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName attribute:(NSString *)attributeName
{
    return NULL;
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
    return animateElementTabView;
}

- (NSArray<NSString *> *)attributeNamesOfTab:(NSInteger)tabIndex
{
    switch (tabIndex)
    {
        case 1: return @[@"from", @"to"];
        case 2: return @[@"values"];
        default: return @[];
    }
}

- (NSInteger)tabIndexOfElement:(NSXMLElement *)element
{
    if ([element attributeForName:@"values"] != NULL)
    {
        return 2;
    }
    return ([element attributeForName:@"from"] != NULL || [element attributeForName:@"to"] != NULL) ? 1 : -1;
}

- (void)selectTabForElement:(NSXMLElement *)element
{
    // The first tab has the general attributes. Stays there until another one is selected.
    NSInteger tabIndex = [self tabIndexOfElement:element];
    NSTabViewItem * selectedTabViewItem = animateElementTabView.selectedTabViewItem;
    if (tabIndex < 0 || selectedTabViewItem == NULL || [animateElementTabView indexOfTabViewItem:selectedTabViewItem] == 0)
    {
        tabIndex = 0;
    }
    [animateElementTabView selectTabViewItemAtIndex:tabIndex];
}

//==================================================================================
//	controlsForAttributes
//==================================================================================

- (NSDictionary<NSString *, NSControl *> *)controlsForAttributes
{
    NSMutableDictionary * result = [[super controlsForAttributes] mutableCopy];
    result[@"attributeName"] = attributeNameComboBox;
    result[@"attributeType"] = attributeTypePopUpButton;
    return result;
}

//==================================================================================
//	configureAnimationKeyValuesWithUseKeyPoints:
//==================================================================================

// A value can have spaces, such as in viewBox or stroke-dasharray, so each row has only one item
- (void)configureAnimationKeyValuesWithUseKeyPoints:(BOOL)useKeyPoints
{
    [super configureAnimationKeyValuesWithUseKeyPoints:useKeyPoints];

    [self.animationValuesArray removeAllObjects];
    NSCharacterSet * whitespaceSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString * values = [self valueOfAttribute:@"values" element:self.pluginTargetXMLElement];
    for (NSString * value in [values componentsSeparatedByString:@";"])
    {
        NSString * trimmedValue = [value stringByTrimmingCharactersInSet:whitespaceSet];
        if (trimmedValue.length > 0)
        {
            [self.animationValuesArray addObject:[NSMutableArray arrayWithObject:trimmedValue]];
        }
    }
    [valuesTableView reloadData];
}

//==================================================================================
//	attributeName
//==================================================================================

- (NSInteger)numberOfItemsInComboBox:(NSComboBox *)comboBox
{
    return (comboBox == attributeNameComboBox) ? [self filteredParentAttributeNames].count : [super numberOfItemsInComboBox:comboBox];
}

- (id)comboBox:(NSComboBox *)aComboBox objectValueForItemAtIndex:(NSInteger)index
{
    if (aComboBox == attributeNameComboBox)
    {
        NSArray * attributeNames = [self filteredParentAttributeNames];
        return (index >= 0 && index < attributeNames.count) ? attributeNames[index] : @"";
    }
    return [super comboBox:aComboBox objectValueForItemAtIndex:index];
}

//==================================================================================
//	filteredParentAttributeNames
//==================================================================================

- (NSArray *)filteredParentAttributeNames
{
    NSMutableArray * result = NULL;

    NSXMLElement * parentElement = (NSXMLElement *)self.pluginTargetXMLElement.parent;
    
    if (parentElement != NULL)
    {
        NSArray * parentAttributesArray = [parentElement attributes];
        
        for (NSXMLNode * attributeNode in parentAttributesArray)
        {
            if (attributeNode.kind == NSXMLAttributeKind)
            {
                NSString * attributeName = [attributeNode name];
                
                if (result == NULL)
                {
                    result = [NSMutableArray array];
                }
                
                BOOL addItem = YES;
                
                if ([attributeName isEqualToString:@"macsvgid"] == YES)
                {
                    addItem = NO;
                }
                else
                {
                    addItem = [self attributeIsAnimatable:attributeName];
                }
                
                if (addItem == YES)
                {
                    [result addObject:attributeName];
                }
            }
        }
        
        NSArray * sortedArray = [result sortedArrayUsingFunction:attributeNameSort context:NULL];
        
        result = [sortedArray mutableCopy];
    }
    
    return result;
}

//==================================================================================
//	directoryListingSort()
//==================================================================================

NSComparisonResult attributeNameSort(id name1, id name2, void *context)
{
    NSComparisonResult sortResult = NSOrderedSame;

    sortResult = [name1 compare:name2];

    return sortResult;
}

//==================================================================================
//	attributeIsAnimatable:
//==================================================================================

- (BOOL)attributeIsAnimatable:(NSString *)attributeName
{
    BOOL result = NO;

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];

    for (NSDictionary * attributeHelpDictionary in macSVGDocumentWindowController.svgHelpManager.attributesHelpArray)
    {
        NSString * aAttributeName = attributeHelpDictionary[@"attributeName"];
        
        if ([attributeName isEqualToString:aAttributeName])
        {
            NSString * attributeAnimatableString = [attributeHelpDictionary objectForKey:@"attributeAnimatable"];
            
            if ([attributeAnimatableString isEqualToString:@"1"] == YES)
            {
                result = YES;
            }
            
            break;
        }
    }
    
    return result;
}

@end
