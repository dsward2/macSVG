//
//  TextElementEditor.m
//  TextElementEditor
//
//  Created by Douglas Ward on 7/29/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "TextElementEditor.h"
#import "TextStylesPopoverViewController.h"
#import "TextPathPopoverViewController.h"
#import "TspanPopoverViewController.h"


#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


@implementation TextElementEditor

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
}

//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib
{
    [super awakeFromNib];

    // Typing is undone in the document, so the text view must not add Undo steps of its own
    textContentTextView.allowsUndo = NO;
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
    return @"Text Element Editor";
}

//==================================================================================
//	loadPluginViewInScrollView:
//==================================================================================

- (BOOL)loadPluginViewInScrollView:(NSScrollView *)scrollView
{
    BOOL result = [super loadPluginViewInScrollView:scrollView];
        
    return result;
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"text"] == YES)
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

    if ([elementName isEqualToString:@"text"] == YES)
    {
        if ([attributeName isEqualToString:@"font-family"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"font-size"] == YES)
        {
            result = self.pluginName;
        }
        else if ([attributeName isEqualToString:@"text-anchor"] == YES)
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
//	svgXmlDocument
//==================================================================================

/*
- (NSXMLDocument *) svgXmlDocument;
{
    return svgXmlDocument;
}
*/

//==================================================================================
//	macSVGPluginCallbacks
//==================================================================================

/*
- (MacSVGPluginCallbacks *) macSVGPluginCallbacks;
{
    return macSVGPluginCallbacks;
}
*/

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
//	activeXMLDocument
//==================================================================================


- (NSXMLDocument *)activeXMLDocument
{
    return self.svgXmlDocument;
}


//==================================================================================
//	numericStringWithFloat
//==================================================================================

- (NSString *)numericStringWithFloat:(float)floatValue
{
    NSString * numericString = @"0";

    numericString = [NSString stringWithFormat:@"%f", floatValue];
    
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
//	numericStringWithAttributeString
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
//	textElementContent:
//==================================================================================

- (NSString *)textElementContent
{
    return textContentTextView.string;
}

//==================================================================================
//	browseFontsButton:
//==================================================================================

- (NSButton *)browseFontsButton
{
    return browseFontsButton;
}

//==================================================================================
//	setFontName:newStyleElements:
//==================================================================================

// Sets the font, and adds the <style> elements that it needs to the first <defs> of the document, in one Undo step
- (void)setFontName:(NSString *)fontName newStyleElements:(NSArray<NSXMLElement *> *)styleElements
{
    if (fontName.length == 0)
    {
        NSBeep();
        return;
    }

    id gesture = [[NSObject alloc] init];
    if ((styleElements.count > 0) && ([self addStyleElements:styleElements gesture:gesture] == NO))
    {
        return;
    }
    [self.macSVGPluginCallbacks setAttribute:@"font-family" value:fontName ofElement:[self targetElement]
            actionName:@"Set Font" gesture:gesture];
}

//==================================================================================
//	addStyleElements:gesture:
//==================================================================================

- (BOOL)addStyleElements:(NSArray<NSXMLElement *> *)styleElements gesture:(id)gesture
{
    NSXMLElement * rootElement = [self.svgXmlDocument rootElement];
    NSXMLElement * oldDefsElement = [rootElement elementsForName:@"defs"].firstObject;
    NSXMLElement * defsElement = [oldDefsElement copy];
    if (defsElement == NULL)
    {
        defsElement = [[NSXMLElement alloc] initWithName:@"defs"];
        [defsElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:@"svg_document_defs"]];
    }
    for (NSXMLElement * styleElement in styleElements)
    {
        [defsElement addChild:styleElement];
    }
    [self assignMacsvgidsForNode:defsElement];

    if (oldDefsElement != NULL)
    {
        return [self.macSVGPluginCallbacks changeElementsToCopies:@[defsElement] actionName:@"Set Font" gesture:gesture];
    }
    return [self.macSVGPluginCallbacks addElement:defsElement parent:rootElement
            index:[self indexForDefsElementInRootElement:rootElement] actionName:@"Set Font" gesture:gesture];
}

//==================================================================================
//	indexForDefsElementInRootElement:
//==================================================================================

// A good place for a new <defs>, before the first element that can be seen
- (NSInteger)indexForDefsElementInRootElement:(NSXMLElement *)rootElement
{
    NSArray * drawableElementNames = @[@"rect", @"circle", @"ellipse", @"text", @"image", @"line", @"polyline",
            @"polygon", @"path", @"use", @"g", @"foreignObject"];

    NSInteger nodeIndex = 0;
    for (NSXMLNode * aNode in rootElement.children)
    {
        if ((aNode.kind == NSXMLElementKind) && [drawableElementNames containsObject:aNode.name])
        {
            break;
        }
        nodeIndex++;
    }
    return MAX(nodeIndex - 1, 0);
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
                
                if (((valueChar < '0') || (valueChar > '9')) && (valueChar != '.') && (valueChar != '-'))
                {
                    allNumericValue = NO;
                    break;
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
//	findAllTspanElements
//==================================================================================

 -(NSArray *)findAllTspanElements
 {       
    NSArray * resultArray = NULL;
    
    NSString * xpathQuery = @".//tspan";
    
    NSError * error = NULL;
    resultArray = [[self targetElement] nodesForXPath:xpathQuery error:&error];
    
    return resultArray;
}

//==================================================================================
//	targetElement
//==================================================================================

// Undo can put a copy of the element into the document, so look it up each time
- (NSXMLElement *)targetElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    return (macsvgid == NULL) ? NULL : [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
}

//==================================================================================
//	selectedTspanElement
//==================================================================================

- (NSXMLElement *)selectedTspanElement
{
    NSArray * tspanElementsArray = [self findAllTspanElements];
    for (NSXMLElement * aTspanElement in tspanElementsArray)
    {
        if ([[aTspanElement attributeForName:@"macsvgid"].stringValue isEqualToString:selectedTspanMacsvgid])
        {
            return aTspanElement;
        }
    }
    return tspanElementsArray.firstObject;
}

//==================================================================================
//	tspanPopUpButtonAction:
//==================================================================================

- (IBAction)tspanPopUpButtonAction:(id)sender
{
    NSArray * tspanElementsArray = [self findAllTspanElements];
    NSInteger tspanIndex = tspanPopUpButton.indexOfSelectedItem;
    if ((tspanIndex >= 0) && (tspanIndex < tspanElementsArray.count))
    {
        selectedTspanMacsvgid = [tspanElementsArray[tspanIndex] attributeForName:@"macsvgid"].stringValue;
    }
    typingGesture = NULL;
    [self showElementAgain:YES];
}

//==================================================================================
//	newTspanButtonAction:
//==================================================================================

// Puts the text into a new tspan element. If there is only text that is in a tspan already, adds a tspan with
// a new text.
- (IBAction)newTspanButtonAction:(id)sender
{
    NSXMLElement * changedCopy = [[self targetElement] copy];
    if (changedCopy == NULL)
    {
        NSBeep();
        return;
    }
    NSXMLElement * parentElement = [changedCopy elementsForName:@"textPath"].firstObject ?: changedCopy;
    [parentElement normalizeAdjacentTextNodesPreservingCDATA:YES];

    NSXMLNode * textNode = NULL;
    for (NSXMLNode * aChildNode in parentElement.children)
    {
        if ((aChildNode.kind == NSXMLTextKind) && ([aChildNode.stringValue stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]].length > 0))
        {
            textNode = aChildNode;
            break;
        }
    }

    NSString * idString = [self.macSVGPluginCallbacks uniqueIDForElementTagName:@"tspan" pendingIDs:NULL];
    NSXMLElement * newTspanElement = [[NSXMLElement alloc] initWithName:@"tspan"];
    [newTspanElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:idString]];
    [self assignMacsvgidsForNode:newTspanElement];
    for (NSString * attributeName in @[@"dx", @"dy", @"rotate"])
    {
        [newTspanElement addAttribute:[NSXMLNode attributeWithName:attributeName stringValue:@"0"]];
    }

    if (textNode != NULL)
    {
        [parentElement replaceChildAtIndex:textNode.index withNode:newTspanElement];
        [newTspanElement addChild:textNode];
    }
    else
    {
        [newTspanElement addChild:[NSXMLNode textWithStringValue:[NSString stringWithFormat:@"%@ tspan text", idString]]];
        [parentElement addChild:newTspanElement];
    }

    NSString * oldTspanMacsvgid = selectedTspanMacsvgid;
    selectedTspanMacsvgid = [newTspanElement attributeForName:@"macsvgid"].stringValue;
    if ([self.macSVGPluginCallbacks changeElementsToCopies:@[changedCopy] actionName:@"New tspan"] == NO)
    {
        selectedTspanMacsvgid = oldTspanMacsvgid;
    }
}

//==================================================================================
//	editTSpanButtonAction:
//==================================================================================

- (IBAction)editTspanButtonAction:(id)sender
{
    NSButton *targetButton = (NSButton *)sender;
    
    NSXMLElement * tspanElement = [self selectedTspanElement];
    if (tspanElement == NULL)
    {
        NSBeep();
        return;
    }
    
    [tspanPopoverViewController loadSettingsForTspan:tspanElement textElement:[self targetElement]];
    
    // configure the preferred position of the popover
    [tspanPopover showRelativeToRect:targetButton.bounds
            ofView:sender preferredEdge:NSMaxYEdge];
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
//	beginEditForXMLElement:domElement:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement];
    
    [self showElementAgain:YES];

    return result;
}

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
//	showElementAgain:
//==================================================================================

// Shows what is different in the document now, or everything. The rest stays, because someone may be typing there.
- (void)showElementAgain:(BOOL)showAll
{
    NSXMLElement * targetElement = [self targetElement];
    if (isChangingText)
    {
        showAll = NO;
    }
    if (targetElement != NULL)
    {
        self.pluginTargetXMLElement = targetElement;
    }

    BOOL hasTextPath = ([targetElement elementsForName:@"textPath"].count > 0);
    editTextpathButton.title = hasTextPath ? @"Edit textPath" : @"New textPath";
    [editTextpathButton setEnabled:([self findAllPathElements].count > 0)];

    [self showTspanElements];

    NSString * textString = [self editedTextOfElement:[self textContainerElement]];
    if (showAll || ([textString isEqualToString:shownText] == NO))
    {
        shownText = textString;
        typingGesture = NULL;
        if ([textContentTextView.string isEqualToString:textString] == NO)
        {
            textContentTextView.string = textString;
        }
    }

    NSString * fontFamilyString = [targetElement attributeForName:@"font-family"].stringValue ?: @"";
    if (showAll || ([fontFamilyString isEqualToString:shownFontFamily] == NO))
    {
        shownFontFamily = fontFamilyString;
        fontFamilyTextField.stringValue = fontFamilyString;
    }

    NSXMLNode * fontSizeAttributeNode = [targetElement attributeForName:@"font-size"];
    NSString * fontSizeString = fontSizeAttributeNode.stringValue ?: @"";
    if (showAll || ([fontSizeString isEqualToString:shownFontSize] == NO))
    {
        shownFontSize = fontSizeString;
        if (fontSizeString.length > 0)
        {
            fontSizeTextField.stringValue = [self numericStringWithAttributeNode:fontSizeAttributeNode];
            [fontSizeUnitsPopUpButton selectItemWithTitle:[self unitForAttributeNode:fontSizeAttributeNode]];
            fontSizeStepper.floatValue = fontSizeTextField.floatValue;
        }
        else
        {
            fontSizeTextField.stringValue = @"";
            [fontSizeUnitsPopUpButton selectItemWithTitle:@"px"];
            fontSizeStepper.floatValue = 16;    // the size of text without the attribute
        }
        shownFontSizeInFields = [self fontSizeInFields];
    }

    NSString * textAnchorString = [targetElement attributeForName:@"text-anchor"].stringValue ?: @"";
    [textAnchorPopUpButton selectItemWithTitle:textAnchorString.capitalizedString];
}

//==================================================================================
//	showTspanElements
//==================================================================================

- (void)showTspanElements
{
    NSArray * tspanElementsArray = [self findAllTspanElements];
    BOOL hasTspan = (tspanElementsArray.count > 0);

    [tspanPopUpButton removeAllItems];
    if (hasTspan == NO)
    {
        [tspanPopUpButton addItemWithTitle:@"No tspan elements defined"];
    }
    for (NSXMLElement * aTspanElement in tspanElementsArray)
    {
        // addItemWithTitle: of the button would remove another item with the same title
        NSString * tspanIDString = [aTspanElement attributeForName:@"id"].stringValue ?: @"tspan ID Missing";
        [tspanPopUpButton.menu addItemWithTitle:tspanIDString action:NULL keyEquivalent:@""];
    }
    NSXMLElement * selectedTspanElement = [self selectedTspanElement];
    if (selectedTspanElement != NULL)
    {
        [tspanPopUpButton selectItemAtIndex:[tspanElementsArray indexOfObjectIdenticalTo:selectedTspanElement]];
    }

    [tspanPopUpButton setEnabled:hasTspan];
    [editTspanButton setEnabled:hasTspan];
}

// -------------------------------------------------------------------------------
//  browseFontsButtonAction:
// -------------------------------------------------------------------------------
- (IBAction)browseFontsButtonAction:(id)sender
{
    NSButton *targetButton = (NSButton *)sender;
    
    // configure the preferred position of the popover
    [fontPopover showRelativeToRect:targetButton.bounds ofView:sender preferredEdge:NSMaxYEdge];
}

// -------------------------------------------------------------------------------
//  fontSizeStepperAction:
// -------------------------------------------------------------------------------

- (IBAction)fontSizeStepperAction:(id)sender
{
    float fontSizeFloat = fontSizeStepper.floatValue;

    NSString * fontSizeAttributeString = [self numericStringWithFloat:fontSizeFloat];
    
    fontSizeTextField.stringValue = fontSizeAttributeString;

    [self applyFontSize];
}

// -------------------------------------------------------------------------------
//  textStylesButtonAction:
// -------------------------------------------------------------------------------

- (IBAction)textStylesButtonAction:(id)sender
{
    NSButton *targetButton = (NSButton *)sender;
    
    [textStylesPopoverViewController loadTextStyles];
    
    // configure the preferred position of the popover
    [textStylesPopover showRelativeToRect:targetButton.bounds ofView:sender preferredEdge:NSMaxYEdge];
}

// -------------------------------------------------------------------------------
//  editTextPathButtonAction:
// -------------------------------------------------------------------------------

- (IBAction)editTextPathButtonAction:(id)sender
{
    NSButton *targetButton = (NSButton *)sender;
    
    [textPathPopoverViewController loadSettingsForTextElement:[self targetElement]];
    
    // configure the preferred position of the popover
    [textPathPopover showRelativeToRect:targetButton.bounds ofView:sender preferredEdge:NSMaxYEdge];
}

// -------------------------------------------------------------------------------
//  updateTextElementAction:
// -------------------------------------------------------------------------------

// The units of the shadows in the other windows use this action too, but there is nothing to change until Done
- (IBAction)updateTextElementAction:(id)sender
{
    if (sender == fontSizeUnitsPopUpButton)
    {
        [self applyFontSize];
    }
    else if (sender == textAnchorPopUpButton)
    {
        NSString * textAnchorString = textAnchorPopUpButton.titleOfSelectedItem.lowercaseString;
        [self.macSVGPluginCallbacks setAttribute:@"text-anchor"
                value:(textAnchorString.length > 0) ? textAnchorString : NULL
                ofElement:[self targetElement] actionName:@"Set Text Anchor" gesture:NULL];
    }
}

// -------------------------------------------------------------------------------
//  applyFontFamily
// -------------------------------------------------------------------------------

- (void)applyFontFamily
{
    NSString * fontFamilyString = fontFamilyTextField.stringValue;
    if ([fontFamilyString isEqualToString:shownFontFamily] == NO)
    {
        [self.macSVGPluginCallbacks setAttribute:@"font-family"
                value:(fontFamilyString.length > 0) ? fontFamilyString : NULL
                ofElement:[self targetElement] actionName:@"Set Font" gesture:NULL];
    }
}

// -------------------------------------------------------------------------------
//  fontSizeInFields
// -------------------------------------------------------------------------------

- (NSString *)fontSizeInFields
{
    NSString * numberString = fontSizeTextField.stringValue;
    if (numberString.length == 0)
    {
        return @"";
    }
    return [numberString stringByAppendingString:fontSizeUnitsPopUpButton.titleOfSelectedItem ?: @""];
}

// -------------------------------------------------------------------------------
//  applyFontSize
// -------------------------------------------------------------------------------

- (void)applyFontSize
{
    // The fields can show the size in another way than the document, so look if they were changed
    NSString * fontSizeString = [self fontSizeInFields];
    if ([fontSizeString isEqualToString:shownFontSizeInFields] == NO)
    {
        [self.macSVGPluginCallbacks setAttribute:@"font-size"
                value:(fontSizeString.length > 0) ? fontSizeString : NULL
                ofElement:[self targetElement] actionName:@"Set Font Size" gesture:self.mouseGesture];
    }
}

// -------------------------------------------------------------------------------
//  applyText
// -------------------------------------------------------------------------------

// Changes only the text that the text view shows
- (void)applyText
{
    NSString * textString = [textContentTextView.string copy];
    NSXMLElement * textContainerElement = [self textContainerElement];
    if ((textContainerElement == NULL) || [textString isEqualToString:shownText])
    {
        return;
    }

    NSXMLElement * changedCopy = [textContainerElement copy];
    NSXMLNode * textNode = [self editedTextNodeOfElement:changedCopy];
    if (textString.length == 0)
    {
        [textNode detach];
    }
    else if (textNode != NULL)
    {
        textNode.stringValue = textString;
    }
    else
    {
        [changedCopy insertChild:[NSXMLNode textWithStringValue:textString] atIndex:0];
    }

    if (typingGesture == NULL)
    {
        typingGesture = [[NSObject alloc] init];
    }

    // The window shows the document again, which can take this panel away for a moment
    NSWindow * window = textContentTextView.window;
    BOOL isTyping = (window.firstResponder == textContentTextView);
    NSString * oldText = shownText;
    shownText = textString;
    isChangingText = YES;
    if ([self.macSVGPluginCallbacks changeElementsToCopies:@[changedCopy] actionName:@"Edit Text"
            gesture:typingGesture] == NO)
    {
        shownText = oldText;
    }
    isChangingText = NO;

    if (isTyping && (textContentTextView.window == window) && (window.firstResponder != textContentTextView))
    {
        NSArray<NSValue *> * selectedRanges = textContentTextView.selectedRanges;
        [window makeFirstResponder:textContentTextView];
        textContentTextView.selectedRanges = selectedRanges;
    }
}

// -------------------------------------------------------------------------------
//  editedTextNodeOfElement:
// -------------------------------------------------------------------------------

- (NSXMLNode *)editedTextNodeOfElement:(NSXMLElement *)element
{
    for (NSXMLNode * aChildNode in element.children)
    {
        if (aChildNode.kind == NSXMLTextKind)
        {
            return aChildNode;
        }
    }
    return NULL;
}

- (NSString *)editedTextOfElement:(NSXMLElement *)element
{
    return [self editedTextNodeOfElement:element].stringValue ?: @"";
}

// -------------------------------------------------------------------------------
//  textContainerElement
// -------------------------------------------------------------------------------

// The element whose text is edited: the selected tspan, or the first element that has a text
- (NSXMLElement *)textContainerElement
{
    NSXMLElement * targetElement = [self targetElement];
    return [self selectedTspanElement] ?: [self elementWithTextInElement:targetElement]
            ?: [targetElement elementsForName:@"textPath"].firstObject ?: targetElement;
}

- (NSXMLElement *)elementWithTextInElement:(NSXMLElement *)element
{
    if ([self editedTextNodeOfElement:element] != NULL)
    {
        return element;
    }
    for (NSXMLNode * aChildNode in element.children)
    {
        // not <title> or <animate>
        if ((aChildNode.kind == NSXMLElementKind) && [@[@"textPath", @"tspan", @"a"] containsObject:aChildNode.name])
        {
            NSXMLElement * resultElement = [self elementWithTextInElement:(NSXMLElement *)aChildNode];
            if (resultElement != NULL)
            {
                return resultElement;
            }
        }
    }
    return NULL;
}

// -------------------------------------------------------------------------------
//  controlTextDidEndEditing:
// -------------------------------------------------------------------------------

- (void)controlTextDidEndEditing:(NSNotification *)obj;
{
    if (obj.object == fontFamilyTextField)
    {
        [self applyFontFamily];
    }
    else if (obj.object == fontSizeTextField)
    {
        [self applyFontSize];
    }
}

// -------------------------------------------------------------------------------
//  textView:shouldChangeTextInRange:replacementString:
// -------------------------------------------------------------------------------

// Typing at one place is one Undo step
- (BOOL)textView:(NSTextView *)textView shouldChangeTextInRange:(NSRange)affectedCharRange
        replacementString:(NSString *)replacementString
{
    if ((textView == textContentTextView) && (NSMaxRange(affectedCharRange) != typingLocation))
    {
        typingGesture = NULL;
    }
    return YES;
}

// -------------------------------------------------------------------------------
//  textDidChange:
// -------------------------------------------------------------------------------

- (void)textDidChange:(NSNotification *)aNotification
{
    // Wait for the rest of a character that takes several keys
    if (textContentTextView.hasMarkedText == NO)
    {
        [self applyText];
        typingLocation = NSMaxRange(textContentTextView.selectedRange);
    }
}

// -------------------------------------------------------------------------------
//  textDidEndEditing:
// -------------------------------------------------------------------------------

- (void)textDidEndEditing:(NSNotification *)aNotification
{
    if (isChangingText == NO)
    {
        [self applyText];
        typingGesture = NULL;
    }
}

@end


#pragma clang diagnostic pop
