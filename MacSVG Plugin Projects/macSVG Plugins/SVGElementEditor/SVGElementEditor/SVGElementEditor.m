//
//  SVGElementEditor.m
//  SVGElementEditor
//
//  Created by Douglas Ward on 7/17/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "SVGElementEditor.h"

@implementation SVGElementEditor

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) {
        // Initialization code here.
    }
    
    return self;
}

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"SVG Element Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"svg"] == YES)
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
//	numericStringWithAttributeNode
//==================================================================================

- (NSString *)numericStringWithAttributeNode:(NSXMLNode *)attributeNode
{
    NSString * attributeString = attributeNode.stringValue;
    float attributeFloat = attributeString.floatValue;
    NSString * numericString = @"0";

    numericString = [NSString stringWithFormat:@"%f", attributeFloat];
    
    NSRange decimalPointRange = [numericString rangeOfString:@"."];
    if (decimalPointRange.location != NSNotFound)
    {
        NSInteger index = numericString.length - 1;
        BOOL continueTrim = YES;
        while (continueTrim == YES)
        {
            if ([numericString characterAtIndex:index] == '0')
            {
                index--;
            }
            else if ([numericString characterAtIndex:index] == '.')
            {
                index--;
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
            
            if (index < decimalPointRange.location)
            {
                continueTrim = NO;
            }
        }
        
        numericString = [numericString substringToIndex:index + 1];
    }
    

    return numericString;
}

//==================================================================================
//	scaleWidthHeightToViewBox:
//==================================================================================

- (void)scaleWidthHeightToViewBox:(float)scaleFactor
{
    NSString * viewBoxWidthString = viewBoxWidthTextField.stringValue;
    NSString * viewBoxHeightString = viewBoxHeightTextField.stringValue;
    
    if ((viewBoxWidthString.length > 0) && (viewBoxHeightString.length > 0))
    {
        float viewBoxWidth = viewBoxWidthString.floatValue;
        float viewBoxHeight = viewBoxHeightString.floatValue;
        
        float widthAttributeFloat = viewBoxWidth * scaleFactor;
        float heightAttributeFloat = viewBoxHeight * scaleFactor;
        
        NSInteger widthAttribute = widthAttributeFloat;
        NSInteger heightAttribute = heightAttributeFloat;
        
        if ((widthAttribute > 0) && (heightAttribute > 0))
        {
            NSString * widthAttributeString = [NSString stringWithFormat:@"%ld", (long)widthAttribute];
            NSString * heightAttributeString = [NSString stringWithFormat:@"%ld", (long)heightAttribute];
            
            widthAttributeTextField.stringValue = widthAttributeString;
            heightAttributeTextField.stringValue = heightAttributeString;
            
            [self updateAttributeValue];
        }
        else
        {
            NSBeep();
        }
    }
    else
    {
        NSBeep();
    }
}

//==================================================================================
//	scalePopUpButtonAction:
//==================================================================================

- (IBAction)scalePopUpButtonAction:(id)sender
{
    NSString * scaleSetting = scalePopUpButton.titleOfSelectedItem;
    
    if ([scaleSetting isEqualToString:@"Original Scale"] == YES)
    {
        // no action required
    }
    else if ([scaleSetting isEqualToString:@"12.5%"] == YES)
    {
        [self scaleWidthHeightToViewBox:0.125f];
    }
    else if ([scaleSetting isEqualToString:@"25%"] == YES)
    {
        [self scaleWidthHeightToViewBox:0.25f];
    }
    else if ([scaleSetting isEqualToString:@"50%"] == YES)
    {
        [self scaleWidthHeightToViewBox:0.5f];
    }
    else if ([scaleSetting isEqualToString:@"100%"] == YES)
    {
        [self scaleWidthHeightToViewBox:1.0f];
    }
    else if ([scaleSetting isEqualToString:@"200%"] == YES)
    {
        [self scaleWidthHeightToViewBox:2.0f];
    }
    else if ([scaleSetting isEqualToString:@"400%"] == YES)
    {
        [self scaleWidthHeightToViewBox:4.0f];
    }
    else if ([scaleSetting isEqualToString:@"800%"] == YES)
    {
        [self scaleWidthHeightToViewBox:8.0f];
    }
    else if ([scaleSetting isEqualToString:@"1600%"] == YES)
    {
        [self scaleWidthHeightToViewBox:16.0f];
    }
}

//==================================================================================
//	saveChangesButtonAction:
//==================================================================================

- (IBAction)saveChangesButtonAction:(id)sender
{
    [self updateAttributeValue];
    //[self scalePopUpButtonAction:self];
}

//==================================================================================
//	revertButtonAction:
//==================================================================================

- (IBAction)revertButtonAction:(id)sender
{
    [self loadSettingsForElement];
}

//==================================================================================
//	beginEditForXMLElement:domElement:
//==================================================================================

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement];

    [self loadSettingsForElement];
            
    return result;
}

#pragma clang diagnostic pop

//==================================================================================
//	loadSettingsForElement
//==================================================================================

- (void) loadSettingsForElement
{
    [scalePopUpButton selectItemAtIndex:0];
    loadedAttributes = [self sizeAttributesOfElement:self.pluginTargetXMLElement];
    
    BOOL viewBoxValuesSet = NO;
    
    NSXMLNode * viewBoxAttributeNode = [self.pluginTargetXMLElement attributeForName:@"viewBox"];
    if (viewBoxAttributeNode != NULL)
    {
        NSArray * viewBoxValuesArray = [self viewBoxValues:viewBoxAttributeNode.stringValue];
        
        if (viewBoxValuesArray.count == 4)
        {
            NSString * viewBoxMinX = viewBoxValuesArray[0];
            NSString * viewBoxMinY = viewBoxValuesArray[1];
            NSString * viewBoxWidth = viewBoxValuesArray[2];
            NSString * viewBoxHeight = viewBoxValuesArray[3];
            
            viewBoxMinXTextField.stringValue = viewBoxMinX;
            viewBoxMinYTextField.stringValue = viewBoxMinY;
            viewBoxWidthTextField.stringValue = viewBoxWidth;
            viewBoxHeightTextField.stringValue = viewBoxHeight;
            
            viewBoxValuesSet = YES;
        }
    }
    
    if (viewBoxValuesSet == NO)
    {
        viewBoxMinXTextField.stringValue = @"";
        viewBoxMinYTextField.stringValue = @"";
        viewBoxWidthTextField.stringValue = @"";
        viewBoxHeightTextField.stringValue = @"";
    }

    NSXMLNode * widthAttributeNode = [self.pluginTargetXMLElement attributeForName:@"width"];
    if (widthAttributeNode != NULL)
    {
        NSString * widthValueString = [self numericStringWithAttributeNode:widthAttributeNode];
        
        if (widthValueString.length > 0)
        {
            widthAttributeTextField.stringValue = widthValueString;
            
            NSString * widthUnitString = [self unitForAttributeNode:widthAttributeNode];
            [widthUnitPopUpButton selectItemWithTitle:widthUnitString];
        }
    }
    else
    {
        widthAttributeTextField.stringValue = @"";
        [widthUnitPopUpButton selectItemWithTitle:@""];
    }

    NSXMLNode * heightAttributeNode = [self.pluginTargetXMLElement attributeForName:@"height"];
    if (heightAttributeNode != NULL)
    {
        NSString * heightValueString = [self numericStringWithAttributeNode:heightAttributeNode];
        
        if (heightValueString.length > 0)
        {
            heightAttributeTextField.stringValue = heightValueString;
            
            NSString * heightUnitString = [self unitForAttributeNode:heightAttributeNode];
            [heightUnitPopUpButton selectItemWithTitle:heightUnitString];
        }
    }
    else
    {
        heightAttributeTextField.stringValue = @"";
        [heightUnitPopUpButton selectItemWithTitle:@""];
    }

    shownControlValues = [self controlValues];
}

//==================================================================================
//	attributeString:endsWithSuffix:
//==================================================================================

- (BOOL)attributeString:(NSString *)attributeString endsWithSuffix:(NSString *)suffix
{
    BOOL result = NO;

    NSInteger attributeStringLength = attributeString.length;
    NSInteger suffixLength = suffix.length;
    
    if (attributeStringLength > suffixLength)
    {
        NSRange unitRange = [attributeString rangeOfString:suffix];
        
        if (unitRange.location == (attributeStringLength - suffixLength))
        {
            BOOL allNumericValue = YES;
            
            for (NSInteger i = 0; i < unitRange.location; i++)
            {
                unichar valueChar = [attributeString characterAtIndex:i];
                
                if ((valueChar < '0') || (valueChar > '9'))
                {
                    if (valueChar != '.')
                    {
                        allNumericValue = NO;
                        break;
                    }
                }
            }
            
            if (allNumericValue == YES)
            {
                result = YES;
            }
        }
    }
    
    return result;
}

//==================================================================================
//	unitForAttributeNode:
//==================================================================================

- (NSString *)unitForAttributeNode:(NSXMLNode *)attributeNode
{
    NSString * attributeString = attributeNode.stringValue;

    NSString * resultUnit = NULL;

    if ([self attributeString:attributeString endsWithSuffix:@"em"] == YES)
    {
        resultUnit = @"em";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"ex"] == YES)
    {
        resultUnit = @"ex";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"px"] == YES)
    {
        resultUnit = @"px";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"pt"] == YES)
    {
        resultUnit = @"pt";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"pc"] == YES)
    {
        resultUnit = @"pc";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"cm"] == YES)
    {
        resultUnit = @"cm";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"mm"] == YES)
    {
        resultUnit = @"mm";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"in"] == YES)
    {
        resultUnit = @"in";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"h"] == YES)
    {
        resultUnit = @"h";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"min"] == YES)
    {
        resultUnit = @"min";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"s"] == YES)
    {
        resultUnit = @"s";
    }
    else if ([self attributeString:attributeString endsWithSuffix:@"%"] == YES)
    {
        resultUnit = @"%";
    }

    if (resultUnit == NULL)
    {
        resultUnit = @"";
    }
    
    return resultUnit;
}


//==================================================================================
//	viewBoxValues:
//==================================================================================

- (NSArray *)viewBoxValues:(NSString *)viewBoxString
{
    NSCharacterSet * delimitersCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@", \t\n\r"];
    NSMutableArray * result = [[viewBoxString componentsSeparatedByCharactersInSet:delimitersCharacterSet] mutableCopy];
    [result removeObject:@""];
    return result;
}

//==================================================================================
//	sizeAttributesOfElement:
//==================================================================================

- (NSArray *)sizeAttributesOfElement:(NSXMLElement *)element
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSString * attributeName in @[@"viewBox", @"width", @"height"])
    {
        [result addObject:[element attributeForName:attributeName].stringValue ?: [NSNull null]];
    }
    return result;
}

//==================================================================================
//	targetElement
//==================================================================================

// Undo can put a copy of the element into the document, so look it up each time
- (NSXMLElement *)targetElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    return [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
}

//==================================================================================
//	attributesDidChange
//==================================================================================

// Undo, the attributes table or another editor may have changed the size. If not, keep the fields,
// because they can have changes that are not saved yet.
- (void)attributesDidChange
{
    NSXMLElement * targetElement = [self targetElement];
    if ((targetElement != NULL) && ([[self sizeAttributesOfElement:targetElement] isEqual:loadedAttributes] == NO))
    {
        self.pluginTargetXMLElement = targetElement;
        NSArray * oldAttributes = loadedAttributes;
        NSArray * oldControlValues = [self controlValues];
        NSIndexSet * typedControls = [self typedControls];
        [self loadSettingsForElement];

        // the viewBox has four fields, width and height have a number and a unit
        for (NSUInteger attributeIndex = 0; attributeIndex < 3; attributeIndex++)
        {
            NSRange range = (attributeIndex == 0) ? NSMakeRange(0, 4) : NSMakeRange(2 + attributeIndex * 2, 2);
            BOOL isTyped = [typedControls intersectsIndexesInRange:range];
            BOOL isUnchanged = [oldAttributes[attributeIndex] isEqual:loadedAttributes[attributeIndex]];
            if (isTyped && (isUnchanged || [self keepsTypedValue]))
            {
                [typedControls enumerateIndexesInRange:range options:0 usingBlock:^(NSUInteger index, BOOL * stop)
                {
                    [self setValue:oldControlValues[index] ofControl:self.sizeControls[index]];
                }];
            }
        }
    }
}

//==================================================================================
//	sizeControls
//==================================================================================

- (NSArray<NSControl *> *)sizeControls
{
    return @[viewBoxMinXTextField, viewBoxMinYTextField, viewBoxWidthTextField, viewBoxHeightTextField,
            widthAttributeTextField, widthUnitPopUpButton, heightAttributeTextField, heightUnitPopUpButton];
}

- (NSArray<NSString *> *)controlValues
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSControl * control in self.sizeControls)
    {
        BOOL isPopUp = [control isKindOfClass:[NSPopUpButton class]];
        [result addObject:(isPopUp ? ((NSPopUpButton *)control).titleOfSelectedItem : control.stringValue) ?: @""];
    }
    return result;
}

- (void)setValue:(NSString *)value ofControl:(NSControl *)control
{
    if ([control isKindOfClass:[NSPopUpButton class]] == YES)
    {
        [(NSPopUpButton *)control selectItemWithTitle:value];
    }
    else
    {
        control.stringValue = value;
    }
}

// The controls with a change that is not saved yet. macSVG itself keeps the text of a field that is being edited.
- (NSIndexSet *)typedControls
{
    NSArray * values = [self controlValues];
    return [self.sizeControls indexesOfObjectsPassingTest:^BOOL(NSControl * control, NSUInteger index, BOOL * stop)
    {
        return (control.currentEditor == NULL) && ([values[index] isEqualToString:self->shownControlValues[index]] == NO);
    }];
}

//==================================================================================
//	lengthWithTextField:unitPopUpButton:attributeNode:
//==================================================================================

- (NSString *)lengthWithTextField:(NSTextField *)textField unitPopUpButton:(NSPopUpButton *)unitPopUpButton
        attributeNode:(NSXMLNode *)attributeNode
{
    NSString * numberString = textField.stringValue;
    NSString * unitString = unitPopUpButton.titleOfSelectedItem ?: @"";
    if (numberString.length == 0)
    {
        return NULL;
    }

    // The field can show a value less exactly than it is written. Then keep it, unless it was edited.
    if ((attributeNode != NULL) && [numberString isEqualToString:[self numericStringWithAttributeNode:attributeNode]] &&
            [unitString isEqualToString:[self unitForAttributeNode:attributeNode]])
    {
        return attributeNode.stringValue;
    }
    return [numberString stringByAppendingString:unitString];
}

//==================================================================================
//	updateAttributeValue
//==================================================================================

- (void)updateAttributeValue
{
    NSXMLElement * targetElement = [self targetElement];
    NSMutableDictionary * values = [NSMutableDictionary dictionary];

    NSString * viewBoxString = [targetElement attributeForName:@"viewBox"].stringValue;
    NSArray * newViewBoxValues = @[viewBoxMinXTextField.stringValue, viewBoxMinYTextField.stringValue,
            viewBoxWidthTextField.stringValue, viewBoxHeightTextField.stringValue];
    if (([newViewBoxValues containsObject:@""] == NO) &&
            ([newViewBoxValues isEqual:[self viewBoxValues:viewBoxString]] == NO))
    {
        viewBoxString = [newViewBoxValues componentsJoinedByString:@" "];
    }
    values[@"viewBox"] = viewBoxString;

    values[@"width"] = [self lengthWithTextField:widthAttributeTextField unitPopUpButton:widthUnitPopUpButton
            attributeNode:[targetElement attributeForName:@"width"]];
    values[@"height"] = [self lengthWithTextField:heightAttributeTextField unitPopUpButton:heightUnitPopUpButton
            attributeNode:[targetElement attributeForName:@"height"]];

    loadedAttributes = @[values[@"viewBox"] ?: [NSNull null], values[@"width"] ?: [NSNull null],
            values[@"height"] ?: [NSNull null]];
    shownControlValues = [self controlValues];
    [self.macSVGPluginCallbacks setAttributes:@[@"viewBox", @"width", @"height"] values:values
            ofElement:targetElement actionName:@"Change Size" gesture:NULL];
}

@end
