//
//  GradientEditorPopoverViewController.m
//  ColorAttributeEditor
//
//  Created by Douglas Ward on 9/12/13.
//
//

#import "GradientEditorPopoverViewController.h"
#import "ColorAttributeEditor.h"
#import "WebColorsTableViewController.h"

@interface GradientEditorPopoverViewController ()

@end

NSComparisonResult colorStopsSort(id element1, id element2, void *context);

@implementation GradientEditorPopoverViewController

//==================================================================================
//	initWithNibName
//==================================================================================

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if (self) {
        // Initialization code here.
    }
    return self;
}

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.gradientsArray = NULL;
    self.colorStopsArray = NULL;

    gradientPreviewWebView.downloadDelegate = NULL;
    gradientPreviewWebView.frameLoadDelegate = NULL;
    gradientPreviewWebView.policyDelegate = NULL;
    gradientPreviewWebView.UIDelegate = NULL;
    gradientPreviewWebView.resourceLoadDelegate = NULL;
}

//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib
{
    [super awakeFromNib];
    
    if (self.gradientsArray == NULL)
    {
        self.gradientsArray = [NSMutableArray array];
    }
    
    if (self.colorStopsArray == NULL)
    {
        self.colorStopsArray = [NSMutableArray array];
    }
    
    [gradientPreviewWebView.mainFrame.frameView setAllowsScrolling:NO];
    [gradientPreviewWebView setEditable:NO];
}

//==================================================================================
//	popoverWillShow:
//==================================================================================

- (void)popoverWillShow:(NSNotification *)notification
{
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
//	defsElementForXMLDocument
//==================================================================================

// Adds the gradient to the defs element, or adds a defs element with the gradient
- (void)addGradientElement:(NSXMLElement *)gradientElement actionName:(NSString *)actionName
{
    NSXMLDocument * xmlDocument = colorAttributeEditor.svgXmlDocument;
    NSXMLElement * rootElement = [xmlDocument rootElement];

    NSArray * styleElementsArray = [rootElement elementsForName:@"defs"];
    
    if (styleElementsArray.count > 0)
    {
        NSXMLElement * defsElement = styleElementsArray[0];
        [colorAttributeEditor.macSVGPluginCallbacks addElement:gradientElement parent:defsElement
                index:defsElement.childCount actionName:actionName];
    }
    else
    {
        NSDictionary * drawableObjectsDictionary = @{@"rect": @"rect",
                @"circle": @"circle",
                @"ellipse": @"ellipse",
                @"text": @"text",
                @"image": @"image",
                @"line": @"line",
                @"polyline": @"polyline",
                @"polygon": @"polygon",
                @"path": @"path",
                @"use": @"use",
                @"g": @"g",
                @"foreignObject": @"foreignObject"};

        // determine a good insertion point for the defs element
        NSArray * nodesArray = rootElement.children;
        NSInteger nodeIndex = 0;
        for (NSXMLNode * aNode in nodesArray)
        {
            NSXMLNodeKind nodeKind = aNode.kind;
            
            if (nodeKind == NSXMLElementKind)
            {
                NSXMLElement * aElement = (NSXMLElement *)aNode;
                NSString * elementName = aElement.name;
                
                if (drawableObjectsDictionary[elementName] != NULL)
                {
                    break;
                }
            }
            nodeIndex++;
        }
        
        if (nodeIndex > 0) nodeIndex--;
        
        NSXMLElement * defsElement = [[NSXMLElement alloc] initWithName:@"defs"];
        
        NSXMLNode * idAttribute = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
        idAttribute.name = @"id";
        idAttribute.stringValue = @"svg_document_defs";
        
        [defsElement addAttribute:idAttribute];
        
        [colorAttributeEditor assignMacsvgidsForNode:defsElement];
        [defsElement addChild:gradientElement];
        
        [colorAttributeEditor.macSVGPluginCallbacks addElement:defsElement parent:rootElement
                index:nodeIndex actionName:actionName];
    }
}

//==================================================================================
//	numberOfRowsInGradientsTableView
//==================================================================================

- (NSInteger)numberOfRowsInGradientsTableView
{
    NSInteger result = 0;
    
    result = (self.gradientsArray).count;
    
    return result;
}

//==================================================================================
//	numberOfRowsInColorStopsTableView
//==================================================================================

- (NSInteger)numberOfRowsInColorStopsTableView
{
    NSInteger result = 0;
    
    result = (self.colorStopsArray).count;
    
    return result;
}

//==================================================================================
//	numberOfRowsInTableView:
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    NSInteger result = 0;
    
    if (aTableView == gradientElementsTableView)
    {
        result = [self numberOfRowsInGradientsTableView];
    }
    else if (aTableView == colorStopElementsTableView)
    {
        result = [self numberOfRowsInColorStopsTableView];
    }
    
    return result;
}

//==================================================================================
//	stringValueForGradientsColumn:rowIndex:
//==================================================================================

- (NSString *)stringValueForGradientsTableColumn:(NSTableColumn *)aTableColumn rowIndex:(NSInteger)rowIndex
{
    NSString * result = @"Missing Result";

    if ((self.gradientsArray).count > 0)
    {
        NSXMLElement * gradientElement = (self.gradientsArray)[rowIndex];

        NSString * tableColumnTitle= aTableColumn.identifier;
        
        if ([tableColumnTitle isEqualToString:@"gradientID"] == YES)
        {
            NSXMLNode * gradientElementIDNode = [gradientElement attributeForName:@"id"];
            NSString * gradientElementIDString = gradientElementIDNode.stringValue;
            result = gradientElementIDString;
        }
        else if ([tableColumnTitle isEqualToString:@"gradientType"] == YES)
        {
            NSString * gradientTagName = gradientElement.name;
            result = gradientTagName;
        }
    }
    
    return result;
}

//==================================================================================
//	stringValueForColorStopsTableColumn:rowIndex:
//==================================================================================

- (NSString *)stringValueForColorStopsTableColumn:(NSTableColumn *)aTableColumn rowIndex:(NSInteger)rowIndex
{
    NSString * result = @"Missing Result";

    if ((self.colorStopsArray).count > 0)
    {
        NSXMLElement * colorStopElement = (self.colorStopsArray)[rowIndex];

        NSString * tableColumnTitle= aTableColumn.identifier;
        
        if ([tableColumnTitle isEqualToString:@"stopIndex"] == YES)
        {
            result = [NSString stringWithFormat:@"%ld", (rowIndex + 1)];
        }
        else if ([tableColumnTitle isEqualToString:@"stopID"] == YES)
        {
            NSXMLNode * colorStopElementIDNode = [colorStopElement attributeForName:@"id"];
            NSString * colorStopElementIDString = colorStopElementIDNode.stringValue;
            if (colorStopElementIDString == NULL)
            {
                colorStopElementIDString = @"";
            }
            result = colorStopElementIDString;
        }
        else if ([tableColumnTitle isEqualToString:@"stopOffset"] == YES)
        {
            NSXMLNode * colorStopElementOffsetNode = [colorStopElement attributeForName:@"offset"];
            NSString * colorStopElementOffsetString = colorStopElementOffsetNode.stringValue;
            if (colorStopElementOffsetString == NULL)
            {
                colorStopElementOffsetString = @"";
            }
            result = colorStopElementOffsetString;
        }
        else if ([tableColumnTitle isEqualToString:@"stopColor"] == YES)
        {
            NSXMLNode * colorStopElementColorNode = [colorStopElement attributeForName:@"stop-color"];
            NSString * colorStopElementColorString = colorStopElementColorNode.stringValue;
            if (colorStopElementColorString == NULL)
            {
                colorStopElementColorString = @"";
            }
            result = colorStopElementColorString;
        }
        else if ([tableColumnTitle isEqualToString:@"stopOpacity"] == YES)
        {
            NSXMLNode * colorStopElementOpacityNode = [colorStopElement attributeForName:@"stop-opacity"];
            NSString * colorStopElementOpacityString = colorStopElementOpacityNode.stringValue;
            if (colorStopElementOpacityString == NULL)
            {
                colorStopElementOpacityString = @"";
            }
            result = colorStopElementOpacityString;
        }
    }
    
    return result;
}


//==================================================================================
//	tableView:objectValueForTableColumn:row:
//==================================================================================

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    NSString * result = @"Missing Result";
    
    if (aTableView == gradientElementsTableView)
    {
        result = [self stringValueForGradientsTableColumn:aTableColumn rowIndex:rowIndex];
    }
    else if (aTableView == colorStopElementsTableView)
    {
        result = [self stringValueForColorStopsTableColumn:aTableColumn rowIndex:rowIndex];
    }
    
    return result;
}

//==================================================================================
//	makeColorSwatchImage:
//==================================================================================

- (NSImage *)makeColorSwatchImage:(NSString *)colorString
{
    NSSize imageSize = NSMakeSize(58, 17);
    NSImage * colorSwatchImage = [[NSImage alloc] initWithSize:imageSize];

    float redFloat = 0.0f;
    float greenFloat = 1.0f;
    float blueFloat = 0.0f;

    NSInteger colorStringLength = colorString.length;
    if (colorString.length > 0)
    {
        unichar firstChar = [colorString characterAtIndex:0];
        if (firstChar == '#')
        {
            NSRange hexRange;
            hexRange.location = 0;
            hexRange.length = 0;

            if (colorStringLength == 4)
            {
                // short-form hex specification
                hexRange.location = 1;
                hexRange.length = 3;
            }
            
            if (colorStringLength == 7)
            {
                // check for full-length hex specification
                hexRange.location = 1;
                hexRange.length = 6;
            }
            
            if (hexRange.location > 0)
            {
                BOOL validColorChars = YES;

                for (NSUInteger i = hexRange.location; i < hexRange.length; i++)
                {
                    unichar colorChar = [colorString characterAtIndex:i];

                    BOOL validColorChar = NO;
                    
                    if ((colorChar >= '0') && (colorChar <= '9'))
                    {
                        validColorChar = YES;
                    }
                    else if ((colorChar >= 'A') && (colorChar <= 'F'))
                    {
                        validColorChar = YES;
                    }
                    else if ((colorChar >= 'a') && (colorChar <= 'f'))
                    {
                        validColorChar = YES;
                    }
                    
                    if (validColorChar == NO)
                    {
                        validColorChars = NO;
                    }
                }
                
                if (validColorChars == YES)
                {
                    NSString * redString = @"00";
                    NSString * greenString = @"00";
                    NSString * blueString = @"00";
                    
                    if (colorStringLength == 4)
                    {
                        unichar redChar = [colorString characterAtIndex:1];
                        unichar greenChar = [colorString characterAtIndex:2];
                        unichar blueChar = [colorString characterAtIndex:1];
                        
                        redString = [NSString stringWithFormat:@"%C%C", redChar, redChar];
                        greenString = [NSString stringWithFormat:@"%C%C", greenChar, greenChar];
                        blueString = [NSString stringWithFormat:@"%C%C", blueChar, blueChar];
                    }
                    
                    if (colorStringLength == 7)
                    {
                        NSRange redRange = NSMakeRange(1, 2);
                        NSRange greenRange = NSMakeRange(3, 2);
                        NSRange blueRange = NSMakeRange(5, 2);
                        
                        redString = [colorString substringWithRange:redRange];
                        greenString = [colorString substringWithRange:greenRange];
                        blueString = [colorString substringWithRange:blueRange];
                    }
                    
                    NSString * hexRedString = [NSString stringWithFormat:@"0x%@", redString];
                    NSString * hexGreenString = [NSString stringWithFormat:@"0x%@", greenString];
                    NSString * hexBlueString = [NSString stringWithFormat:@"0x%@", blueString];
                    
                    NSScanner* redScanner = [NSScanner scannerWithString:hexRedString];
                    unsigned int redInt;
                    [redScanner scanHexInt: &redInt];
                    
                    NSScanner* greenScanner = [NSScanner scannerWithString:hexGreenString];
                    unsigned int greenInt;
                    [greenScanner scanHexInt: &greenInt];
                    
                    NSScanner* blueScanner = [NSScanner scannerWithString:hexBlueString];
                    unsigned int blueInt;
                    [blueScanner scanHexInt: &blueInt];
                    
                    redFloat = (float)redInt / 255.0f;
                    greenFloat = (float)greenInt / 255.0f;
                    blueFloat = (float)blueInt / 255.0f;
                }
            }
        }
        else
        {
            // try web color lookup
            NSArray * webColorsArray = colorAttributeEditor.webColorsTableViewController.webColorsArray;
            
            for (NSDictionary * webColorDictionary in webColorsArray)
            {
                NSString * webColorName = webColorDictionary[@"name"];
                if ([colorString isEqualToString:webColorName] == YES)
                {
                    NSString * rgbColorString = webColorDictionary[@"rgb"];
                    
                    NSArray * rgbArray = [rgbColorString componentsSeparatedByString:@","];
                    
                    NSString * redString = rgbArray[0];
                    NSString * greenString = rgbArray[1];
                    NSString * blueString = rgbArray[2];
                    
                    NSInteger redInt = redString.integerValue;
                    NSInteger greenInt = greenString.integerValue;
                    NSInteger blueInt = blueString.integerValue;

                    redFloat = (float)redInt / 255.0f;
                    greenFloat = (float)greenInt / 255.0f;
                    blueFloat = (float)blueInt / 255.0f;
                    
                    break;
                }
            }
        }
    }

    [colorSwatchImage lockFocus];
    
    NSColor * swatchColor = [NSColor colorWithCalibratedRed:redFloat green:greenFloat blue:blueFloat alpha:1.0f];
    [swatchColor set];
    
    NSRect imageRect = NSMakeRect(0, 0, 58, 17);

    NSRectFill(imageRect);
    
    NSColor * borderColor = [NSColor blackColor];
    [borderColor set];
    [NSBezierPath strokeRect:imageRect];
    
    [colorSwatchImage unlockFocus];
    
    return colorSwatchImage;
}

//==================================================================================
//	viewForColorStopsColumn:rowIndex:
//==================================================================================

- (NSView *)viewForColorStopsColumn:(NSTableColumn *)aTableColumn rowIndex:(NSInteger)rowIndex
{
    NSView * resultView = NULL;

    if ((self.colorStopsArray).count > 0)
    {
        NSXMLElement * colorStopElement = (self.colorStopsArray)[rowIndex];

        NSString * tableColumnIdentifier= aTableColumn.identifier;
        
        if ([tableColumnIdentifier isEqualToString:@"stopIndex"] == YES)
        {
            NSTableCellView * cellView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSString * rowIndexString = [NSString stringWithFormat:@"%ld", (rowIndex + 1)];
            
            cellView.textField.stringValue = rowIndexString;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"stopID"] == YES)
        {
            NSTableCellView * cellView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSXMLNode * colorStopIDNode = [colorStopElement attributeForName:@"id"];
            NSString * colorStopIDString = colorStopIDNode.stringValue;
            
            cellView.textField.stringValue = colorStopIDString ?: @"";
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"stopOffset"] == YES)
        {
            NSTableCellView * cellView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSXMLNode * offsetNode = [colorStopElement attributeForName:@"offset"];
            NSString * offsetString = offsetNode.stringValue;

            if (offsetString == NULL)
            {
                offsetString = @"0%";
            }

            cellView.textField.stringValue = offsetString;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"stopColor"] == YES)
        {
            NSTableCellView * cellView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSXMLNode * stopColorNode = [colorStopElement attributeForName:@"stop-color"];
            NSString * stopColorString = stopColorNode.stringValue;

            if (stopColorString == NULL)
            {
                stopColorString = @"0%";
            }

            NSImage * colorImage = [self makeColorSwatchImage:stopColorString];
            cellView.imageView.objectValue = colorImage;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"stopOpacity"] == YES)
        {
            NSTableCellView * cellView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSXMLNode * opacityNode = [colorStopElement attributeForName:@"stop-opacity"];
            NSString * opacityString = opacityNode.stringValue;
            
            if (opacityString == NULL)
            {
                opacityString = @"";
            }

            cellView.textField.stringValue = opacityString ?: @"";

            resultView = cellView;
        }
        else
        {
            resultView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];
        }
    }
    
    return resultView;
}

//==================================================================================
//	viewForGradientColumn:rowIndex:
//==================================================================================

- (NSView *)viewForGradientColumn:(NSTableColumn *)aTableColumn rowIndex:(NSInteger)rowIndex
{
    NSView * resultView = NULL;

    if ((self.gradientsArray).count > 0)
    {
        NSXMLElement * gradientElement = (self.gradientsArray)[rowIndex];

        NSString * tableColumnIdentifier= aTableColumn.identifier;
        
        if ([tableColumnIdentifier isEqualToString:@"gradientID"] == YES)
        {
            //NSTableCellView * cellView = [gradientElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [gradientElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSString * gradientIDString = @"";
            NSXMLNode * gradientIDNode = [gradientElement attributeForName:@"id"];
            if (gradientIDNode != NULL)
            {
                gradientIDString = gradientIDNode.stringValue;
            }
            else
            {
                // gradient id missing
                NSLog(@"gradient id missing");
            }
            
            cellView.textField.stringValue = gradientIDString;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"gradientType"] == YES)
        {
            //NSTableCellView * cellView = [gradientElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [gradientElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSString * gradientTagNameString = gradientElement.name;
            
            cellView.textField.stringValue = gradientTagNameString;
            
            resultView = cellView;
        }
        else
        {
            //resultView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            resultView = [colorStopElementsTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];
        }
    }
    
    return resultView;
}

//==================================================================================
//	tableView:viewForTableColumn:row:
//==================================================================================

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSView * resultView = NULL;
    
    if (tableView == gradientElementsTableView)
    {
        resultView = [self viewForGradientColumn:tableColumn rowIndex:row];
    }
    else if (tableView == colorStopElementsTableView)
    {
        resultView = [self viewForColorStopsColumn:tableColumn rowIndex:row];
    }
    else
    {
        NSLog(@"GradientEditorPopoverViewController viewForTableColumn view error");
    }
    
    return resultView;
}

//==================================================================================
//	loadXML
//==================================================================================

- (void)loadXML:(NSString *)xmlString
{
    NSData * xmlData = [xmlString dataUsingEncoding:NSUTF8StringEncoding];
    
    NSURL * baseURL = NULL;
    
    NSString * mimeType = @"image/svg+xml";

    [gradientPreviewWebView.mainFrame loadData:xmlData
            MIMEType:mimeType	
            textEncodingName:@"UTF-8" 
            baseURL:baseURL];
}

//==================================================================================
//	loadGradientTextFields
//==================================================================================

- (void)loadGradientTextFields
{
    loadedGradientAttributes = [self attributesOfElement:[self selectedGradientElement]];

    NSInteger rowIndex = gradientElementsTableView.selectedRow;
    
    if (rowIndex != -1)
    {
        if ((self.gradientsArray).count > 0)
        {
            NSXMLElement * gradientElement = (self.gradientsArray)[rowIndex];

            [self loadPresetOptionsForGradientElement:gradientElement];
            
            NSString * elementName = gradientElement.name;
            gradientTypeTextField.stringValue = elementName;
            
            NSString * idString = @"";
            NSXMLNode * idNode = [gradientElement attributeForName:@"id"];
            if (idNode != NULL)
            {
                idString = idNode.stringValue;
            }
            gradientIDTextField.stringValue = idString;
            
            
            if ([elementName isEqualToString:@"radialGradient"] == YES)
            {
                gradientX1Label.stringValue = @"cx";
                NSString * cxString = @"";
                NSXMLNode * cxNode = [gradientElement attributeForName:@"cx"];
                if (cxNode != NULL)
                {
                    cxString = cxNode.stringValue;
                }
                gradientX1TextField.stringValue = cxString;
                
                gradientY1Label.stringValue = @"cy";
                NSString * cyString = @"";
                NSXMLNode * cyNode = [gradientElement attributeForName:@"cy"];
                if (cyNode != NULL)
                {
                    cyString = cyNode.stringValue;
                }
                gradientY1TextField.stringValue = cyString;
                
                gradientX2Label.stringValue = @"fx";
                NSString * fxString = @"";
                NSXMLNode * fxNode = [gradientElement attributeForName:@"fx"];
                if (fxNode != NULL)
                {
                    fxString = fxNode.stringValue;
                }
                gradientX2TextField.stringValue = fxString;
                
                gradientY2Label.stringValue = @"fy";
                NSString * fyString = @"";
                NSXMLNode * fyNode = [gradientElement attributeForName:@"fy"];
                if (fyNode != NULL)
                {
                    fyString = fyNode.stringValue;
                }
                gradientY2TextField.stringValue = fyString;

                NSString * rString = @"";
                NSXMLNode * rNode = [gradientElement attributeForName:@"r"];
                if (rNode != NULL)
                {
                    rString = rNode.stringValue;
                }
                gradientRTextField.stringValue = rString;
                [gradientRTextField setHidden:NO];
                
                [gradientRLabel setHidden:NO];
            }
            else
            {
                gradientX1Label.stringValue = @"x1";
                NSString * x1String = @"";
                NSXMLNode * x1Node = [gradientElement attributeForName:@"x1"];
                if (x1Node != NULL)
                {
                    x1String = x1Node.stringValue;
                }
                gradientX1TextField.stringValue = x1String;
                
                gradientY1Label.stringValue = @"y1";
                NSString * y1String = @"";
                NSXMLNode * y1Node = [gradientElement attributeForName:@"y1"];
                if (y1Node != NULL)
                {
                    y1String = y1Node.stringValue;
                }
                gradientY1TextField.stringValue = y1String;
                
                gradientX2Label.stringValue = @"x2";
                NSString * x2String = @"";
                NSXMLNode * x2Node = [gradientElement attributeForName:@"x2"];
                if (x2Node != NULL)
                {
                    x2String = x2Node.stringValue;
                }
                gradientX2TextField.stringValue = x2String;
                
                gradientY2Label.stringValue = @"y2";
                NSString * y2String = @"";
                NSXMLNode * y2Node = [gradientElement attributeForName:@"y2"];
                if (y2Node != NULL)
                {
                    y2String = y2Node.stringValue;
                }
                gradientY2TextField.stringValue = y2String;

                gradientRTextField.stringValue = @"";
                [gradientRTextField setHidden:YES];
                
                [gradientRLabel setHidden:YES];
            }
        }
        
        [newColorStopButton setEnabled:YES];
        [applyGradientButton setEnabled:YES];
    }
    else
    {
        gradientTypeTextField.stringValue = @"";
        gradientIDTextField.stringValue = @"";
        gradientX1TextField.stringValue = @"";
        gradientY1TextField.stringValue = @"";
        gradientX2TextField.stringValue = @"";
        gradientY2TextField.stringValue = @"";
        gradientRTextField.stringValue = @"";
        [self loadPresetOptionsForGradientElement:NULL];
        
        [newColorStopButton setEnabled:NO];
        [applyGradientButton setEnabled:NO];
    }
}

//==================================================================================
//	loadPresetsMenu:
//==================================================================================

- (void)loadPresetOptionsForGradientElement:(NSXMLElement *)gradientElement
{
    [presetsPopUpButton removeAllItems];
    
    [presetsPopUpButton addItemWithTitle:@"Presets"];
    NSMenuItem * presetsItem = [presetsPopUpButton itemWithTitle:@"Presets"];
    [presetsItem setEnabled:NO];
    [presetsPopUpButton selectItemAtIndex:0];

    if (gradientElement != NULL)
    {
        NSString * elementName = gradientElement.name;

        if ([elementName isEqualToString:@"linearGradient"] == YES)
        {
            [presetsPopUpButton addItemWithTitle:@"Top-to-Bottom"];
            [presetsPopUpButton addItemWithTitle:@"Left-to-Right"];
            [presetsPopUpButton addItemWithTitle:@"Top Left-to-Bottom Right"];
            [presetsPopUpButton addItemWithTitle:@"Bottom Left-to-Top Right"];
        }
        else if ([elementName isEqualToString:@"radialGradient"] == YES)
        {
            [presetsPopUpButton addItemWithTitle:@"Center"];
            [presetsPopUpButton addItemWithTitle:@"Top"];
            [presetsPopUpButton addItemWithTitle:@"Bottom"];
            [presetsPopUpButton addItemWithTitle:@"Left"];
            [presetsPopUpButton addItemWithTitle:@"Right"];
            [presetsPopUpButton addItemWithTitle:@"Top Left"];
            [presetsPopUpButton addItemWithTitle:@"Top Right"];
            [presetsPopUpButton addItemWithTitle:@"Bottom Left"];
            [presetsPopUpButton addItemWithTitle:@"Bottom Right"];
        }
    }
}

//==================================================================================
//	presetsPopUpButtonAction
//==================================================================================

- (IBAction)presetsPopUpButtonAction:(id)sender
{
    NSString * presetValue = presetsPopUpButton.titleOfSelectedItem;
    
    if ([presetValue isEqualToString:@"Top-to-Bottom"] == YES)
    {
        gradientX1TextField.stringValue = @"0%";
        gradientY1TextField.stringValue = @"0%";
        gradientX2TextField.stringValue = @"0%";
        gradientY2TextField.stringValue = @"100%";
    }
    else if ([presetValue isEqualToString:@"Left-to-Right"] == YES)
    {
        gradientX1TextField.stringValue = @"0%";
        gradientY1TextField.stringValue = @"0%";
        gradientX2TextField.stringValue = @"100%";
        gradientY2TextField.stringValue = @"0%";
    }
    else if ([presetValue isEqualToString:@"Top Left-to-Bottom Right"] == YES)
    {
        gradientX1TextField.stringValue = @"0%";
        gradientY1TextField.stringValue = @"0%";
        gradientX2TextField.stringValue = @"100%";
        gradientY2TextField.stringValue = @"100%";
    }
    else if ([presetValue isEqualToString:@"Bottom Left-to-Top Right"] == YES)
    {
        gradientX1TextField.stringValue = @"0%";
        gradientY1TextField.stringValue = @"100%";
        gradientX2TextField.stringValue = @"100%";
        gradientY2TextField.stringValue = @"0%";
    }
    else if ([presetValue isEqualToString:@"Center"] == YES)
    {
        gradientX1TextField.stringValue = @"50%";    // cx
        gradientY1TextField.stringValue = @"50%";    // cy
        gradientX2TextField.stringValue = @"50%";    // fx
        gradientY2TextField.stringValue = @"50%";    // fy
        gradientRTextField.stringValue = @"50%";     // r
    }
    else if ([presetValue isEqualToString:@"Top"] == YES)
    {
        gradientX1TextField.stringValue = @"50%";    // cx
        gradientY1TextField.stringValue = @"0%";     // cy
        gradientX2TextField.stringValue = @"50%";    // fx
        gradientY2TextField.stringValue = @"0%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    else if ([presetValue isEqualToString:@"Bottom"] == YES)
    {
        gradientX1TextField.stringValue = @"50%";    // cx
        gradientY1TextField.stringValue = @"100%";     // cy
        gradientX2TextField.stringValue = @"50%";    // fx
        gradientY2TextField.stringValue = @"100%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    else if ([presetValue isEqualToString:@"Left"] == YES)
    {
        gradientX1TextField.stringValue = @"0%";    // cx
        gradientY1TextField.stringValue = @"50%";     // cy
        gradientX2TextField.stringValue = @"0%";    // fx
        gradientY2TextField.stringValue = @"50%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    else if ([presetValue isEqualToString:@"Right"] == YES)
    {
        gradientX1TextField.stringValue = @"100%";    // cx
        gradientY1TextField.stringValue = @"50%";     // cy
        gradientX2TextField.stringValue = @"100%";    // fx
        gradientY2TextField.stringValue = @"50%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    else if ([presetValue isEqualToString:@"Top Left"] == YES)
    {
        gradientX1TextField.stringValue = @"0%";    // cx
        gradientY1TextField.stringValue = @"0%";     // cy
        gradientX2TextField.stringValue = @"0%";    // fx
        gradientY2TextField.stringValue = @"0%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    else if ([presetValue isEqualToString:@"Top Right"] == YES)
    {
        gradientX1TextField.stringValue = @"100%";    // cx
        gradientY1TextField.stringValue = @"0%";     // cy
        gradientX2TextField.stringValue = @"100%";    // fx
        gradientY2TextField.stringValue = @"0%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    else if ([presetValue isEqualToString:@"Bottom Left"] == YES)
    {
        gradientX1TextField.stringValue = @"0%";    // cx
        gradientY1TextField.stringValue = @"100%";     // cy
        gradientX2TextField.stringValue = @"0%";    // fx
        gradientY2TextField.stringValue = @"100%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    else if ([presetValue isEqualToString:@"Bottom Right"] == YES)
    {
        gradientX1TextField.stringValue = @"100%";    // cx
        gradientY1TextField.stringValue = @"100%";     // cy
        gradientX2TextField.stringValue = @"100%";    // fx
        gradientY2TextField.stringValue = @"100%";    // fy
        gradientRTextField.stringValue = @"100%";     // r
    }
    
    [self saveGradientFields:YES actionName:@"Edit Gradient" gesture:NULL];
    
    [presetsPopUpButton selectItemAtIndex:0];
    NSMenuItem * topMenuItem = [presetsPopUpButton itemAtIndex:0];
    [topMenuItem setEnabled:NO];
}

//==================================================================================
//	loadColorStopTextFields
//==================================================================================

- (void)loadColorStopTextFields
{
    loadedColorStopAttributes = [self attributesOfElement:[self selectedColorStopElement]];

    NSInteger rowIndex = colorStopElementsTableView.selectedRow;
    
    if (rowIndex != -1)
    {
        if ((self.colorStopsArray).count > 0)
        {
            NSXMLElement * colorStopElement = (self.colorStopsArray)[rowIndex];
            
            NSString * idString = @"";
            NSXMLNode * idNode = [colorStopElement attributeForName:@"id"];
            if (idNode != NULL)
            {
                idString = idNode.stringValue;
            }
            colorStopIDTextField.stringValue = idString;
            
            NSString * offsetString = @"";
            NSXMLNode * offsetNode = [colorStopElement attributeForName:@"offset"];
            if (offsetNode != NULL)
            {
                offsetString = offsetNode.stringValue;
            }
            colorStopOffsetTextField.stringValue = offsetString;
            
            NSString * colorString = @"";
            NSXMLNode * colorNode = [colorStopElement attributeForName:@"stop-color"];
            if (colorNode != NULL)
            {
                colorString = colorNode.stringValue;
            }
            colorStopColorComboBox.stringValue = colorString;
            
            NSString * opacityString = @"";
            NSXMLNode * opacityNode = [colorStopElement attributeForName:@"stop-opacity"];
            if (opacityNode != NULL)
            {
                opacityString = opacityNode.stringValue;
            }
            colorStopOpacityTextField.stringValue = opacityString;
            
            [self updateColorWell];
        }
    }
    else
    {
        colorStopIDTextField.stringValue = @"";
        colorStopOffsetTextField.stringValue = @"";
        colorStopColorComboBox.stringValue = @"";
        colorStopOpacityTextField.stringValue = @"";
        colorStopColorWell.color = [NSColor whiteColor];
    }
}

//==================================================================================
//	gradientPreviewTableViewSelectionDidChange
//==================================================================================

- (void)gradientPreviewTableViewSelectionDidChange
{
    [self loadGradientTextFields];
    
    [colorStopElementsTableView deselectAll:self];

    [self loadColorStopTextFields];

    [self loadColorStopsData];
    
    [self updateGradientPreview];
}

//==================================================================================
//	updateGradientPreview
//==================================================================================

- (void)updateGradientPreview
{
    NSString * gradientXML = [self makeGradientPreviewSVG];
    
    [self loadXML:gradientXML];
}

//==================================================================================
//	colorStopsTableViewSelectionDidChange
//==================================================================================

- (void)colorStopsTableViewSelectionDidChange
{
    NSInteger rowIndex = colorStopElementsTableView.selectedRow;
    
    if (rowIndex != -1)
    {
        [deleteColorStopButton setEnabled:YES];
    }
    else
    {
        [deleteColorStopButton setEnabled:NO];
    }

    [self loadColorStopTextFields];
}

//==================================================================================
//	selectedGradientElement
//==================================================================================

- (NSXMLElement *)selectedGradientElement
{
    NSInteger rowIndex = gradientElementsTableView.selectedRow;
    return ((rowIndex >= 0) && (rowIndex < self.gradientsArray.count)) ? self.gradientsArray[rowIndex] : NULL;
}

//==================================================================================
//	selectedColorStopElement
//==================================================================================

- (NSXMLElement *)selectedColorStopElement
{
    NSInteger rowIndex = colorStopElementsTableView.selectedRow;
    return ((rowIndex >= 0) && (rowIndex < self.colorStopsArray.count)) ? self.colorStopsArray[rowIndex] : NULL;
}

//==================================================================================
//	macsvgidOfElement:
//==================================================================================

- (NSString *)macsvgidOfElement:(NSXMLElement *)element
{
    return [element attributeForName:@"macsvgid"].stringValue;
}

//==================================================================================
//	elementInArray:withMacsvgid:
//==================================================================================

- (NSXMLElement *)elementInArray:(NSArray *)elements withMacsvgid:(NSString *)macsvgid
{
    for (NSXMLElement * element in elements)
    {
        if ((macsvgid != NULL) && ([[self macsvgidOfElement:element] isEqualToString:macsvgid] == YES))
        {
            return element;
        }
    }
    return NULL;
}

//==================================================================================
//	attributesOfElement:
//==================================================================================

- (NSDictionary *)attributesOfElement:(NSXMLElement *)element
{
    NSMutableDictionary * result = [NSMutableDictionary dictionary];
    for (NSXMLNode * attributeNode in element.attributes)
    {
        result[attributeNode.name] = attributeNode.stringValue;
    }
    return result;
}

//==================================================================================
//	setAttribute:value:ofElement:
//==================================================================================

// For a copy of an element of the document. An empty field means that the attribute is not there.
- (void)setAttribute:(NSString *)attributeName value:(NSString *)value ofElement:(NSXMLElement *)element
{
    NSXMLNode * attributeNode = [element attributeForName:attributeName];
    if (value.length == 0)
    {
        if (attributeNode.stringValue.length > 0)
        {
            [element removeAttributeForName:attributeName];
        }
    }
    else if (attributeNode != NULL)
    {
        attributeNode.stringValue = value;
    }
    else
    {
        [element addAttribute:[NSXMLNode attributeWithName:attributeName stringValue:value]];
    }
}

//==================================================================================
//	saveGradientFields:actionName:gesture:
//==================================================================================

// Changes the document if the fields are different, those of the selected color stop, and if gradientFields is YES
// those of the selected gradient too
- (void)saveGradientFields:(BOOL)gradientFields actionName:(NSString *)actionName gesture:(id)gesture
{
    NSXMLElement * gradientElement = [[self selectedGradientElement] copy];
    if (gradientElement == NULL)
    {
        return;
    }
    
    if (gradientFields == YES)
    {
        NSString * idString = gradientIDTextField.stringValue;
        if ((idString.length == 0) && ([gradientElement attributeForName:@"id"] != NULL))
        {
            idString = [colorAttributeEditor.macSVGPluginCallbacks
                    uniqueIDForElementTagName:gradientElement.name pendingIDs:@[]];
        }
        [self setAttribute:@"id" value:idString ofElement:gradientElement];
        
        BOOL isRadial = [gradientElement.name isEqualToString:@"radialGradient"];
        [self setAttribute:(isRadial ? @"cx" : @"x1") value:gradientX1TextField.stringValue ofElement:gradientElement];
        [self setAttribute:(isRadial ? @"cy" : @"y1") value:gradientY1TextField.stringValue ofElement:gradientElement];
        [self setAttribute:(isRadial ? @"fx" : @"x2") value:gradientX2TextField.stringValue ofElement:gradientElement];
        [self setAttribute:(isRadial ? @"fy" : @"y2") value:gradientY2TextField.stringValue ofElement:gradientElement];
        if (isRadial == YES)
        {
            [self setAttribute:@"r" value:gradientRTextField.stringValue ofElement:gradientElement];
        }
    }
    
    NSXMLElement * colorStopElement = [self elementInArray:[gradientElement elementsForName:@"stop"]
            withMacsvgid:[self macsvgidOfElement:[self selectedColorStopElement]]];
    if (colorStopElement != NULL)
    {
        NSString * oldOffset = [colorStopElement attributeForName:@"offset"].stringValue ?: @"";
        [self setAttribute:@"id" value:colorStopIDTextField.stringValue ofElement:colorStopElement];
        [self setAttribute:@"offset" value:colorStopOffsetTextField.stringValue ofElement:colorStopElement];
        [self setAttribute:@"stop-color" value:colorStopColorComboBox.stringValue ofElement:colorStopElement];
        [self setAttribute:@"stop-opacity" value:colorStopOpacityTextField.stringValue ofElement:colorStopElement];
        loadedColorStopAttributes = [self attributesOfElement:colorStopElement];
        
        if ([oldOffset isEqualToString:colorStopOffsetTextField.stringValue] == NO)
        {
            [self sortColorStopsOfElement:gradientElement];
        }
    }
    
    [self changeGradientElementToCopy:gradientElement actionName:actionName gesture:gesture];
}

//==================================================================================
//	changeGradientElementToCopy:actionName:gesture:
//==================================================================================

- (void)changeGradientElementToCopy:(NSXMLElement *)gradientElement actionName:(NSString *)actionName gesture:(id)gesture
{
    [colorAttributeEditor.macSVGPluginCallbacks changeElementsToCopies:@[gradientElement] actionName:actionName
            gesture:gesture];
    [self documentDidChange];
}

//==================================================================================
//	documentDidChange
//==================================================================================

// The document can have other elements now, so look for the selected ones again. Keeps the fields if their
// attributes are the same, because someone may be typing there.
- (void)documentDidChange
{
    NSString * gradientMacsvgid = [self macsvgidOfElement:[self selectedGradientElement]];
    NSString * colorStopMacsvgid = [self macsvgidOfElement:[self selectedColorStopElement]];
    
    isReloadingTables = YES;
    [self.gradientsArray setArray:[self findAllGradientElements]];
    [gradientElementsTableView reloadData];
    [self selectElement:[self elementInArray:self.gradientsArray withMacsvgid:gradientMacsvgid]
            ofArray:self.gradientsArray inTableView:gradientElementsTableView];

    [self loadColorStopsData];
    [self selectElement:[self elementInArray:self.colorStopsArray withMacsvgid:colorStopMacsvgid]
            ofArray:self.colorStopsArray inTableView:colorStopElementsTableView];
    isReloadingTables = NO;
    
    [deleteColorStopButton setEnabled:([self selectedColorStopElement] != NULL)];

    if ([[self attributesOfElement:[self selectedGradientElement]] isEqual:loadedGradientAttributes] == NO)
    {
        [self loadGradientTextFields];
    }
    if ([[self attributesOfElement:[self selectedColorStopElement]] isEqual:loadedColorStopAttributes] == NO)
    {
        [self loadColorStopTextFields];
    }
    [self updateGradientPreview];
}

//==================================================================================
//	selectElement:ofArray:inTableView:
//==================================================================================

- (void)selectElement:(NSXMLElement *)element ofArray:(NSArray *)elements inTableView:(NSTableView *)tableView
{
    NSUInteger rowIndex = (element != NULL) ? [elements indexOfObjectIdenticalTo:element] : NSNotFound;
    if (rowIndex == NSNotFound)
    {
        [tableView deselectAll:self];
    }
    else if (tableView.selectedRow != rowIndex)
    {
        [tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:rowIndex] byExtendingSelection:NO];
    }
}

//==================================================================================
//	sortColorStopsOfElement:
//==================================================================================

// For a copy of a gradient of the document. The nodes between the stops stay where they are.
- (void)sortColorStopsOfElement:(NSXMLElement *)gradientElement
{
    NSArray * colorStops = [gradientElement elementsForName:@"stop"];
    NSArray * sortedColorStops = [self sortedColorStops:colorStops];
    if ([sortedColorStops isEqualToArray:colorStops] == YES)
    {
        return;
    }
    
    NSMutableArray * copies = [NSMutableArray array];
    for (NSXMLElement * colorStop in sortedColorStops)
    {
        [copies addObject:[colorStop copy]];
    }
    for (NSUInteger i = 0; i < colorStops.count; i++)
    {
        [gradientElement replaceChildAtIndex:((NSXMLElement *)colorStops[i]).index withNode:copies[i]];
    }
}

//==================================================================================
//	sortedColorStops:
//==================================================================================

- (NSArray *)sortedColorStops:(NSArray *)colorStops
{
    return [colorStops sortedArrayWithOptions:NSSortStable usingComparator:^(id element1, id element2) {
        return colorStopsSort(element1, element2, NULL);
    }];
}

//==================================================================================
//	selectionShouldChangeInTableView:
//==================================================================================

- (BOOL)selectionShouldChangeInTableView:(NSTableView *)aTableView
{
    [self saveGradientFields:(aTableView == gradientElementsTableView) actionName:@"Edit Gradient" gesture:NULL];
    return YES;
}

//==================================================================================
//	tableViewSelectionDidChange:
//==================================================================================

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
    if (isReloadingTables == YES)
    {
        return;
    }

	id aTableView = aNotification.object;
    if (aTableView == gradientElementsTableView)
    {
        [self gradientPreviewTableViewSelectionDidChange];
    }
    else if (aTableView == colorStopElementsTableView)
    {
        [self colorStopsTableViewSelectionDidChange];
    }
}

//==================================================================================
//	findAllLinearGradientElements
//==================================================================================

 -(NSArray *)findAllLinearGradientElements
 {       
    NSArray * resultArray = NULL;
    
    NSXMLDocument * svgXmlDocument = colorAttributeEditor.svgXmlDocument;
    NSXMLElement * rootElement = [svgXmlDocument rootElement];
    
    NSString * xpathQuery = @".//linearGradient";
    
    NSError * error = NULL;
    resultArray = [rootElement nodesForXPath:xpathQuery error:&error];
    
    return resultArray;
}

//==================================================================================
//	findAllRadialGradientElements
//==================================================================================

 -(NSArray *)findAllRadialGradientElements
 {       
    NSArray * resultArray = NULL;
    
    NSXMLDocument * svgXmlDocument = colorAttributeEditor.svgXmlDocument;
    NSXMLElement * rootElement = [svgXmlDocument rootElement];
    
    NSString * xpathQuery = @".//radialGradient";
    
    NSError * error = NULL;
    resultArray = [rootElement nodesForXPath:xpathQuery error:&error];
    
    return resultArray;
}

//==================================================================================
//	findAllGradientElements
//==================================================================================

 -(NSArray *)findAllGradientElements
{
    NSArray * linearGradientsArray = [self findAllLinearGradientElements];
    NSArray * radialGradientsArray = [self findAllRadialGradientElements];
    
    NSArray * mergeGradientsArray = [NSArray arrayWithArray:linearGradientsArray];
    mergeGradientsArray = [mergeGradientsArray arrayByAddingObjectsFromArray:radialGradientsArray];
    
    return mergeGradientsArray;
}

//==================================================================================
//	loadGradientsData
//==================================================================================

 -(void)loadGradientsData
{
    [self.gradientsArray removeAllObjects];
    [gradientElementsTableView deselectAll:self];

    gradientTypeTextField.stringValue = @"";
    gradientIDTextField.stringValue = @"";
    gradientX1TextField.stringValue = @"";
    gradientY1TextField.stringValue = @"";
    gradientX2TextField.stringValue = @"";
    gradientY2TextField.stringValue = @"";
    gradientRTextField.stringValue = @"";
    colorStopIDTextField.stringValue = @"";
    colorStopOffsetTextField.stringValue = @"";
    colorStopColorComboBox.stringValue = @"";
    colorStopOpacityTextField.stringValue = @"";
    colorStopColorWell.color = [NSColor whiteColor];

    
    NSArray * gradientElementsArray = [self findAllGradientElements];
    [self.gradientsArray addObjectsFromArray:gradientElementsArray];
    [gradientElementsTableView reloadData];

    NSXMLElement * targetElement = colorAttributeEditor.pluginTargetXMLElement;
    NSString * activeAttributeName = colorAttributeEditor.activeAttributeName;      // typically fill or stroke
    
    NSXMLNode * attributeNode = [targetElement attributeForName:activeAttributeName];
    if (attributeNode != NULL)
    {
        NSString * attributeValue = attributeNode.stringValue;
        
        if (attributeValue.length > 1)
        {
            BOOL validGradientIDFound = NO;
            NSInteger foundGradientIndex = 0;
            
            unichar firstChar = [attributeValue characterAtIndex:0];
            
            if (firstChar == '#')
            {
                NSInteger extractLength = attributeValue.length - 1;
                NSRange extractURLRange = NSMakeRange(1, extractLength);
                NSString * idString = [attributeValue substringWithRange:extractURLRange];
                
                for (NSXMLElement * aGradientElement in self.gradientsArray)
                {
                    NSXMLNode * gradientIDNode = [aGradientElement attributeForName:@"id"];
                    NSString * gradientIDString = gradientIDNode.stringValue;
                    
                    if ([idString isEqualToString:gradientIDString] == YES)
                    {
                        validGradientIDFound = YES;
                        foundGradientIndex = [self.gradientsArray indexOfObject:aGradientElement];
                        break;
                    }
                }
            }
            else
            {
                NSRange urlRange = [attributeValue rangeOfString:@"url(#"];
                if (urlRange.location == 0)
                {
                    NSInteger extractLength = attributeValue.length - 6;
                    NSRange extractURLRange = NSMakeRange(5, extractLength);
                    NSString * idString = [attributeValue substringWithRange:extractURLRange];
                    
                    for (NSXMLElement * aGradientElement in self.gradientsArray)
                    {
                        NSXMLNode * gradientIDNode = [aGradientElement attributeForName:@"id"];
                        NSString * gradientIDString = gradientIDNode.stringValue;
                        
                        if ([idString isEqualToString:gradientIDString] == YES)
                        {
                            validGradientIDFound = YES;
                            foundGradientIndex = [self.gradientsArray indexOfObject:aGradientElement];
                            break;
                        }
                    }
                }
            }
            
            if (validGradientIDFound == YES)
            {
                NSIndexSet * indexSet = [NSIndexSet indexSetWithIndex:foundGradientIndex];
                [gradientElementsTableView selectRowIndexes:indexSet byExtendingSelection:NO];
            }
        }
    }

}

//==================================================================================
//	loadColorStopsData
//==================================================================================

 -(void)loadColorStopsData
{
    NSArray * colorStops = [[self selectedGradientElement] elementsForName:@"stop"];
    [self.colorStopsArray setArray:((colorStops != NULL) ? [self sortedColorStops:colorStops] : @[])];
    
    [colorStopElementsTableView reloadData];
}

//==================================================================================
//	colorStopsSort()
//==================================================================================

NSComparisonResult colorStopsSort(id element1, id element2, void *context)
{
    NSComparisonResult sortResult = NSOrderedSame;

    NSXMLElement * colorStopElement1 = element1;
    NSXMLElement * colorStopElement2 = element2;

    NSString * offsetString1 = @"";
    NSString * offsetString2 = @"";

    float offsetFloat1 = 0;
    float offsetFloat2 = 0;

    NSXMLNode * offsetAttribute1 = [colorStopElement1 attributeForName:@"offset"];
    if (offsetAttribute1 != NULL)
    {
        offsetString1 = offsetAttribute1.stringValue;
        offsetFloat1 = offsetString1.floatValue;
    }

    NSXMLNode * offsetAttribute2 = [colorStopElement2 attributeForName:@"offset"];
    if (offsetAttribute2 != NULL)
    {
        offsetString2 = offsetAttribute2.stringValue;
        offsetFloat2 = offsetString2.floatValue;
    }

    //sortResult = [offsetString1 compare:offsetString2];
    if (offsetFloat1 > offsetFloat2)
    {
        sortResult = (NSComparisonResult)NSOrderedDescending;
    }
    else if (offsetFloat1 < offsetFloat2)
    {
        sortResult = (NSComparisonResult)NSOrderedAscending;
    }
    else
    {
        sortResult = (NSComparisonResult)NSOrderedSame;
    }

    return sortResult;
}

//==================================================================================
//	newLinearGradientButtonAction
//==================================================================================

- (IBAction)newLinearGradientButtonAction:(id)sender
{
    [self addNewGradientWithTagName:@"linearGradient" attributeNames:@[@"x1", @"y1", @"x2", @"y2"]
            values:@[@"0%", @"0%", @"0%", @"100%"] actionName:@"New Linear Gradient"];
}

//==================================================================================
//	newRadialGradientButtonAction
//==================================================================================

- (IBAction)newRadialGradientButtonAction:(id)sender
{
    [self addNewGradientWithTagName:@"radialGradient" attributeNames:@[@"cx", @"cy", @"fx", @"fy", @"r"]
            values:@[@"50%", @"50%", @"50%", @"50%", @"50%"] actionName:@"New Radial Gradient"];
}

//==================================================================================
//	addNewGradientWithTagName:attributeNames:values:actionName:
//==================================================================================

- (void)addNewGradientWithTagName:(NSString *)tagName attributeNames:(NSArray *)attributeNames values:(NSArray *)values
        actionName:(NSString *)actionName
{
    NSMutableArray * pendingIDs = [NSMutableArray array];
    
    NSXMLElement * gradientElement = [self newElementWithTagName:tagName attributeNames:attributeNames values:values
            pendingIDs:pendingIDs];
    [gradientElement addChild:[self newElementWithTagName:@"stop" attributeNames:@[@"offset", @"stop-color"]
            values:@[@"0%", @"white"] pendingIDs:pendingIDs]];
    [gradientElement addChild:[self newElementWithTagName:@"stop" attributeNames:@[@"offset", @"stop-color"]
            values:@[@"100%", @"black"] pendingIDs:pendingIDs]];
    [colorAttributeEditor assignMacsvgidsForNode:gradientElement];
    
    [self addGradientElement:gradientElement actionName:actionName];
    [self documentDidChange];
    
    [self selectElement:[self elementInArray:self.gradientsArray withMacsvgid:[self macsvgidOfElement:gradientElement]]
            ofArray:self.gradientsArray inTableView:gradientElementsTableView];
}

//==================================================================================
//	newElementWithTagName:attributeNames:values:pendingIDs:
//==================================================================================

- (NSXMLElement *)newElementWithTagName:(NSString *)tagName attributeNames:(NSArray *)attributeNames values:(NSArray *)values
        pendingIDs:(NSMutableArray *)pendingIDs
{
    NSXMLElement * element = [[NSXMLElement alloc] initWithName:tagName];
    
    NSString * idString = [colorAttributeEditor.macSVGPluginCallbacks
            uniqueIDForElementTagName:tagName pendingIDs:pendingIDs];
    [pendingIDs addObject:idString];
    [self setAttribute:@"id" value:idString ofElement:element];
    
    for (NSUInteger i = 0; i < attributeNames.count; i++)
    {
        [self setAttribute:attributeNames[i] value:values[i] ofElement:element];
    }
    return element;
}

//==================================================================================
//	newColorStopButtonAction
//==================================================================================

- (IBAction)newColorStopButtonAction:(id)sender
{
    NSXMLElement * gradientElement = [[self selectedGradientElement] copy];
    if (gradientElement == NULL)
    {
        return;
    }
    
    NSXMLElement * newColorStopElement = [[NSXMLElement alloc] init];
    newColorStopElement.name = @"stop";
    
    NSString * colorStopID =
            [colorAttributeEditor.macSVGPluginCallbacks
            uniqueIDForElementTagName:@"stop" pendingIDs:NULL];
    NSXMLNode * colorStopIDNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    colorStopIDNode.name = @"id";
    colorStopIDNode.stringValue = colorStopID;
    [newColorStopElement addAttribute:colorStopIDNode];
    
    [colorAttributeEditor assignMacsvgidsForNode:newColorStopElement];
    
    NSXMLNode * colorStopColorNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    colorStopColorNode.name = @"stop-color";
    colorStopColorNode.stringValue = @"red";
    [newColorStopElement addAttribute:colorStopColorNode];

    float colorStopOffset = 50.0f;

    BOOL usePercentage = NO;
    
    NSInteger colorStopArrayCount = (self.colorStopsArray).count;
    if (colorStopArrayCount > 1)
    {
        float largestInterval = 0.0f;
        float lesserValue = 0.0f;
        float greaterValue = 0.0f;
        BOOL intervalUsePercentage = NO;
        
        for (NSInteger i = 1; i < colorStopArrayCount; i++)
        {
            NSXMLElement * colorStop1Element = (self.colorStopsArray)[(i - 1)];
            NSXMLElement * colorStop2Element = (self.colorStopsArray)[i];
            
            float offset1 = 0.0f;
            float offset2 = 100.0f;
            
            NSXMLNode * offset1Node = [colorStop1Element attributeForName:@"offset"];
            NSString * offset1String = offset1Node.stringValue;
            offset1 = offset1String.floatValue;
            
            NSXMLNode * offset2Node = [colorStop2Element attributeForName:@"offset"];
            NSString * offset2String = offset2Node.stringValue;
            offset2 = offset2String.floatValue;
            
            NSRange percentageRange = [offset1String rangeOfString:@"%"];
            if (percentageRange.location != NSNotFound)
            {
                percentageRange = [offset1String rangeOfString:@"%"];
                if (percentageRange.location != NSNotFound)
                {
                    intervalUsePercentage = YES;
                }
            }
            
            float offsetDifference = offset2 - offset1;
            if (offsetDifference > largestInterval)
            {
                largestInterval = offsetDifference;
                lesserValue = offset1;
                greaterValue = offset2;
                usePercentage = intervalUsePercentage;
            }
        }
        
        colorStopOffset = lesserValue + (largestInterval / 2.0f);
    }
    else if (colorStopArrayCount == 1)
    {
        NSXMLElement * colorStop1Element = (self.colorStopsArray)[0];
        
        float offset1 = 0.0f;
        
        NSXMLNode * offset1Node = [colorStop1Element attributeForName:@"offset"];
        NSString * offset1String = offset1Node.stringValue;
        offset1 = offset1String.floatValue;
        
        NSRange percentageRange = [offset1String rangeOfString:@"%"];
        if (percentageRange.location != NSNotFound)
        {
            usePercentage = YES;
        }
        
        if (offset1 == 0)
        {
            colorStopOffset = 100;
        }
        else
        {
            colorStopOffset = 0;
        }
    }
    else if (colorStopArrayCount == 0)
    {
        colorStopOffset = 0;
        usePercentage = YES;
    }
    
    NSString * colorStopOffsetString = [self numericStringWithFloat:colorStopOffset];
    if (usePercentage == YES)
    {
        colorStopOffsetString = [colorStopOffsetString stringByAppendingString:@"%"];
    }
    NSXMLNode * colorStopOffsetNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    colorStopOffsetNode.name = @"offset";
    colorStopOffsetNode.stringValue = colorStopOffsetString;
    [newColorStopElement addAttribute:colorStopOffsetNode];

    [gradientElement addChild:newColorStopElement];
    [self sortColorStopsOfElement:gradientElement];
    [self changeGradientElementToCopy:gradientElement actionName:@"Add Color Stop" gesture:NULL];
    
    [self selectElement:[self elementInArray:self.colorStopsArray withMacsvgid:[self macsvgidOfElement:newColorStopElement]]
            ofArray:self.colorStopsArray inTableView:colorStopElementsTableView];
}

//==================================================================================
//	deleteColorStopButtonAction
//==================================================================================

- (IBAction)deleteColorStopButtonAction:(id)sender
{
    NSXMLElement * gradientElement = [[self selectedGradientElement] copy];
    NSXMLElement * colorStopElement = [self elementInArray:[gradientElement elementsForName:@"stop"]
            withMacsvgid:[self macsvgidOfElement:[self selectedColorStopElement]]];
    if (colorStopElement != NULL)
    {
        [colorStopElement detach];
        [self changeGradientElementToCopy:gradientElement actionName:@"Delete Color Stop" gesture:NULL];
    }
}

//==================================================================================
//	gradientTextFieldAction
//==================================================================================

- (IBAction)gradientTextFieldAction:(id)sender
{
    [self saveGradientFields:YES actionName:@"Edit Gradient" gesture:NULL];
}

//==================================================================================
//	colorStopTextFieldAction
//==================================================================================

- (IBAction)colorStopTextFieldAction:(id)sender
{
    [self saveGradientFields:NO actionName:@"Edit Color Stop" gesture:NULL];
    [self updateColorWell];
}

//==================================================================================
//	updateColorWell
//==================================================================================

- (void)updateColorWell
{
    NSString * colorTextString = colorStopColorComboBox.stringValue;
    
    NSUInteger colorTextLength = colorTextString.length;

    if (colorTextLength > 0)
    {
        unichar firstCharacter = [colorTextString characterAtIndex:0];
                
        if (firstCharacter == '#') 
        {
            NSRange hexRange;
            hexRange.location = 0;
            hexRange.length = 0;

            if (colorTextLength == 4)
            {
                // short-form hex specification
                hexRange.location = 1;
                hexRange.length = 3;
            }
            
            if (colorTextLength == 7)
            {
                // check for full-length hex specification
                hexRange.location = 1;
                hexRange.length = 6;
            }
            
            if (hexRange.location > 0)
            {
                BOOL validColorChars = YES;

                for (NSUInteger i = hexRange.location; i < hexRange.length; i++)
                {
                    unichar colorChar = [colorTextString characterAtIndex:i];

                    BOOL validColorChar = NO;
                    
                    if ((colorChar >= '0') && (colorChar <= '9'))
                    {
                        validColorChar = YES;
                    }
                    else if ((colorChar >= 'A') && (colorChar <= 'F'))
                    {
                        validColorChar = YES;
                    }
                    else if ((colorChar >= 'a') && (colorChar <= 'f'))
                    {
                        validColorChar = YES;
                    }
                    
                    if (validColorChar == NO)
                    {
                        validColorChars = NO;
                    }
                }
                
                if (validColorChars == YES)
                {
                    NSString * redString = @"00";
                    NSString * greenString = @"00";
                    NSString * blueString = @"00";
                    
                    if (colorTextLength == 4)
                    {
                        unichar redChar = [colorTextString characterAtIndex:1];
                        unichar greenChar = [colorTextString characterAtIndex:2];
                        unichar blueChar = [colorTextString characterAtIndex:1];
                        
                        redString = [NSString stringWithFormat:@"%C%C", redChar, redChar];
                        greenString = [NSString stringWithFormat:@"%C%C", greenChar, greenChar];
                        blueString = [NSString stringWithFormat:@"%C%C", blueChar, blueChar];
                    }
                    
                    if (colorTextLength == 7)
                    {
                        NSRange redRange = NSMakeRange(1, 2);
                        NSRange greenRange = NSMakeRange(3, 2);
                        NSRange blueRange = NSMakeRange(5, 2);
                        
                        redString = [colorTextString substringWithRange:redRange];
                        greenString = [colorTextString substringWithRange:greenRange];
                        blueString = [colorTextString substringWithRange:blueRange];
                    }
                    
                    NSString * hexRedString = [NSString stringWithFormat:@"0x%@", redString];
                    NSString * hexGreenString = [NSString stringWithFormat:@"0x%@", greenString];
                    NSString * hexBlueString = [NSString stringWithFormat:@"0x%@", blueString];
                    
                    NSScanner* redScanner = [NSScanner scannerWithString:hexRedString];
                    unsigned int redInt;
                    [redScanner scanHexInt: &redInt];
                    
                    NSScanner* greenScanner = [NSScanner scannerWithString:hexGreenString];
                    unsigned int greenInt;
                    [greenScanner scanHexInt: &greenInt];
                    
                    NSScanner* blueScanner = [NSScanner scannerWithString:hexBlueString];
                    unsigned int blueInt;
                    [blueScanner scanHexInt: &blueInt];
                    
                    float redFloat = (float)redInt / 255.0f;
                    float greenFloat = (float)greenInt / 255.0f;
                    float blueFloat = (float)blueInt / 255.0f;
                    
                    NSColor * colorWellColor = [NSColor colorWithCalibratedRed:redFloat green:greenFloat blue:blueFloat alpha:1];
                    
                    colorStopColorWell.color = colorWellColor;
                }
            }
        }
    }

    NSInteger webColorsArrayCount = (colorAttributeEditor.webColorsTableViewController.webColorsArray).count;
    for (NSInteger i = 0; i < webColorsArrayCount; i++)
    {
        NSDictionary * colorDictionary = (colorAttributeEditor.webColorsTableViewController.webColorsArray)[i];
        NSString * colorName = colorDictionary[@"name"];
        
        if ([colorName isEqualToString:colorTextString] == YES)
        {
            NSString * colorRGB = colorDictionary[@"rgb"];
            
            NSArray * channelsArray = [colorRGB componentsSeparatedByString:@","];
            NSString * redString = channelsArray[0];
            NSString * greenString = channelsArray[1];
            NSString * blueString = channelsArray[2];
            
            int redInt = redString.intValue;
            int greenInt = greenString.intValue;
            int blueInt = blueString.intValue;
            
            float redFloat = ((float)redInt / 255.0f);
            float greenFloat = ((float)greenInt / 255.0f);
            float blueFloat = ((float)blueInt / 255.0f);
            
            NSColor * wellColor = [NSColor colorWithCalibratedRed:redFloat green:greenFloat blue:blueFloat alpha:1.0f];
            
            colorStopColorWell.color = wellColor;

            break;
        }
    }
}

//==================================================================================
//	colorStopColorWellAction
//==================================================================================

- (IBAction)colorStopColorWellAction:(id)sender
{
    NSColor * wellColor = colorStopColorWell.color;
    
    CGFloat redFloat = 0;
    CGFloat greenFloat = 0;
    CGFloat blueFloat = 0;
    CGFloat alphaFloat = 0;
    
    [wellColor getRed:&redFloat green:&greenFloat blue:&blueFloat alpha:&alphaFloat];
    
    int redInt = redFloat * 255.0f;
    int greenInt = greenFloat * 255.0f;
    int blueInt = blueFloat * 255.0f;
    
    NSString * colorString = [[NSString alloc] initWithFormat:@"#%02x%02x%02x",
            redInt, greenInt, blueInt];
    
    colorStopColorComboBox.stringValue = colorString;
    
    // setting the color well again would disturb the color panel
    [self saveGradientFields:NO actionName:@"Edit Color Stop" gesture:colorAttributeEditor.mouseGesture];
}

//==================================================================================
//	applyButtonAction
//==================================================================================

- (IBAction)applyButtonAction:(id)sender
{
    NSXMLElement * gradientElement = [self selectedGradientElement];
    if (gradientElement == NULL)
    {
        return;
    }
    if ((gradientIDTextField.stringValue.length == 0) && ([gradientElement attributeForName:@"id"] == NULL))
    {
        gradientIDTextField.stringValue = [colorAttributeEditor.macSVGPluginCallbacks
                uniqueIDForElementTagName:gradientElement.name pendingIDs:@[]];
    }

    // one Undo step for both
    id gesture = [[NSObject alloc] init];
    [self saveGradientFields:YES actionName:@"Apply Gradient" gesture:gesture];
    [colorAttributeEditor setGradientElement:[self selectedGradientElement] gesture:gesture];
}

//==================================================================================
//	doneButtonAction
//==================================================================================

- (IBAction)doneButtonAction:(id)sender
{
    [gradientEditorPopover performClose:self];
}

//==================================================================================
//	svgHeaderString
//==================================================================================

- (NSString *)svgHeaderString
{
    // width and height attributes should match dimensions in NIB file

    NSString * headerString =
@"<?xml version=\"1.0\" encoding=\"utf-8\"?>\n\
<!DOCTYPE svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \n\
\"http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd\">\n\
<svg xmlns=\"http://www.w3.org/2000/svg\"\n\
xmlns:xlink=\"http://www.w3.org/1999/xlink\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"\n\
xmlns:cc=\"http://web.resource.org/cc/\"\n\
xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"\n\
xmlns:sodipodi=\"http://sodipodi.sourceforge.net/DTD/sodipodi-0.dtd\"\n\
xmlns:inkscape=\"http://www.inkscape.org/namespaces/inkscape\"\n\
version=\"1.1\" baseProfile=\"full\" width=\"118px\"\n\
height=\"118px\" viewBox=\"0 0 118 118\" preserveAspectRatio=\"xMidYMid meet\">";
    return headerString;
}

//==================================================================================
//	makeGradientPreviewSVG
//==================================================================================

- (NSString *)makeGradientPreviewSVG
{
    NSString * xmlDocString = @"No gradient selected";
    
    NSInteger rowIndex = gradientElementsTableView.selectedRow;
    
    if (rowIndex != -1)
    {
        if ((self.gradientsArray).count > 0)
        {
            NSXMLElement * gradientElement = (self.gradientsArray)[rowIndex];

            NSXMLNode * gradientIDAttributeNode = [gradientElement attributeForName:@"id"];
            NSString * gradientIDString = gradientIDAttributeNode.stringValue;

            NSString * gradientString = gradientElement.XMLString;
            
            NSString * headerString = [self svgHeaderString];
            
            NSString * rectElementString = [NSString
                    stringWithFormat:@"<rect x=\"0px\" y=\"0px\" width=\"118px\" height=\"118px\" fill=\"url(#%@)\" />",
                    gradientIDString];
            
            NSString * previewString = [NSString stringWithFormat:@"<g id=\"previewContainer\"><defs>%@</defs>%@</g>",
                    gradientString, rectElementString];
            
            NSString * footerString = @"</svg>";
            
            xmlDocString = [[NSString alloc] initWithFormat:@"%@%@%@",
                    headerString, previewString, footerString];
        }
    }
    else
    {
        NSString * headerString = [self svgHeaderString];
        
        NSString * rectElementString = @"<rect x=\"0px\" y=\"0px\" width=\"118px\" height=\"118px\" fill=\"white\" /><text font-size=\"14px\" fill=\"black\" text-anchor=\"middle\" x=\"59\" y=\"30\">No gradient</text><text font-size=\"14px\" fill=\"black\" text-anchor=\"middle\" x=\"59\" y=\"50\">selected</text>";
        
        NSString * previewString = [NSString stringWithFormat:@"<g id=\"previewContainer\">%@</g>",
                rectElementString];
        
        NSString * footerString = @"</svg>";
        
        xmlDocString = [[NSString alloc] initWithFormat:@"%@%@%@",
                headerString, previewString, footerString];
    }
    
    return xmlDocString;
}


//==================================================================================
//	numberOfItemsInComboBox
//==================================================================================

- (NSInteger)numberOfItemsInComboBox:(NSComboBox *)aComboBox
{
    NSInteger result = 0;
    
    if (aComboBox == colorStopColorComboBox)
    {
        NSArray * webColorsArray = colorAttributeEditor.webColorsTableViewController.webColorsArray;
        NSInteger webColorsArrayCount = webColorsArray.count;
        result = webColorsArrayCount;
    }
    
    return result;
}

//==================================================================================
//	objectValueForItemAtIndex
//==================================================================================

- (id)comboBox:(NSComboBox *)aComboBox objectValueForItemAtIndex:(NSInteger)index
{
    NSString * result = @"Missing Item";
    
    if (aComboBox == colorStopColorComboBox)
    {
        NSArray * webColorsArray = colorAttributeEditor.webColorsTableViewController.webColorsArray;
        NSDictionary * webColorDictionary = webColorsArray[index];
        NSString * colorName = webColorDictionary[@"name"];
        result = colorName;
    }
    
    return result;
}



@end
