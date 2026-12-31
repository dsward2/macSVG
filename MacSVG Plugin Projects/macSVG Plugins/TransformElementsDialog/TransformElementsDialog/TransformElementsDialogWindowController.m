//
//  TransformElementsDialogWindowController.m
//  TransformElementsDialog
//
//  Created by Douglas Ward on 8/10/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "TransformElementsDialogWindowController.h"
#import "TransformElementsDialog.h"
#import "MacSVGPlugin/MacSVGPluginCallbacks.h"
#import <JavaScriptCore/JavaScriptCore.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface TransformElementsDialogWindowController ()

@property (strong) DOMElement * domElement;     // of the element that is being changed

@end

@implementation TransformElementsDialogWindowController

- (void)windowDidLoad {
    [super windowDidLoad];
    
    // Implement this method to handle any initialization after your window controller's window has been loaded from its nib file.
}


//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib
{
    [self makeProportionalCheckbox];
    [self configureTextFields];
}

//==================================================================================
//	makeProportionalCheckbox
//==================================================================================

- (void)makeProportionalCheckbox
{
    if (proportionalCheckbox != NULL)
    {
        return;
    }

    // Scale does not use the third field
    proportionalCheckbox = [NSButton checkboxWithTitle:@"Proportional x/y" target:self
            action:@selector(updateProportionalLinkView)];
    proportionalCheckbox.state = NSControlStateValueOn;
    [proportionalCheckbox sizeToFit];
    [proportionalCheckbox setFrameOrigin:NSMakePoint(NSMinX(textValue3.frame), NSMinY(textValue3.frame) + 1)];
    proportionalCheckbox.autoresizingMask = textValue3.autoresizingMask;
    [textValue3.superview addSubview:proportionalCheckbox];

    proportionalLinkView = [[ProportionalLinkView alloc] initBesideUpperControl:textValue1 lowerControl:textValue2];
    [proportionalLinkView setUpperName:@"Scale x" lowerName:@"Scale y"];
    textValue1.delegate = self;
    textValue2.delegate = self;
}

- (void)updateProportionalLinkView
{
    BOOL isScale = [transformPopUpButton.titleOfSelectedItem isEqualToString:@"Scale"];
    proportionalCheckbox.hidden = (isScale == NO);
    proportionalLinkView.hidden = (isScale == NO) || (proportionalCheckbox.state == NSControlStateValueOff);
    scaleProportion = NSMakePoint(textValue1.doubleValue, textValue2.doubleValue);
}

//==================================================================================
//	controlTextDidChange:
//==================================================================================

- (void)controlTextDidChange:(NSNotification *)notification
{
    NSTextField * field = notification.object;
    if (proportionalLinkView.hidden || (field.stringValue.length == 0))
    {
        return;
    }
    BOOL xChanged = (field == textValue1);
    NSTextField * linkedField = xChanged ? textValue2 : textValue1;
    double value = [ProportionalLinkView valueLinkedToValue:field.doubleValue
            startValue:(xChanged ? scaleProportion.x : scaleProportion.y)
            linkedStartValue:(xChanged ? scaleProportion.y : scaleProportion.x) linkedValue:linkedField.doubleValue];
    linkedField.stringValue = [NSString stringWithFormat:@"%.6g", value];
}

//==================================================================================
//	transformPopUpButtonAction:
//==================================================================================

- (IBAction)transformPopUpButtonAction:(id)sender
{
    [self configureTextFields];
}

//==================================================================================
//	configureTextFields
//==================================================================================

- (void)configureTextFields
{
    BOOL hideValue1 = YES;
    BOOL hideValue2 = YES;
    BOOL hideValue3 = YES;

    NSString * transformName = transformPopUpButton.titleOfSelectedItem;
    
    if ([transformName isEqualToString:@"Translate"] == YES)
    {
        hideValue1 = NO;
        hideValue2 = NO;

        textLabel1.stringValue = @"Transform x:";
        textValue1.stringValue = @"0.0";
        
        textLabel2.stringValue = @"Transform y:";
        textValue2.stringValue = @"0.0";
        
        transformNotes.stringValue = @"Selected elements will be translated normally.";
    }

    if ([transformName isEqualToString:@"Scale"] == YES)
    {
        hideValue1 = NO;
        hideValue2 = NO;

        textLabel1.stringValue = @"Scale x:";
        textValue1.stringValue = @"1.0";
        
        textLabel2.stringValue = @"Scale y:";
        textValue2.stringValue = @"1.0";

        transformNotes.stringValue = @"Scaling will be applied to 'stroke-width' attributes using the X scale factor.  Scaling will also apply to the 'font-size' attribute for 'text' elements.";
    }

    if ([transformName isEqualToString:@"Rotate"] == YES)
    {
        hideValue1 = NO;
        hideValue2 = NO;
        hideValue3 = NO;

        NSMutableArray * selectedElementsArray = (transformElementsDialog.macSVGPluginCallbacks).selectedElementsArray;
        
        CGPoint centerPoint = [self centerPointForElements:selectedElementsArray];

        textLabel1.stringValue = @"Center x:";
        textValue1.stringValue = [NSString stringWithFormat:@"%f", centerPoint.x];
        
        textLabel2.stringValue = @"Center y:";
        textValue2.stringValue = [NSString stringWithFormat:@"%f", centerPoint.y];
        
        textLabel3.stringValue = @"Degrees:";
        textValue3.stringValue = @"0.0";

        transformNotes.stringValue = @"'rect' and 'ellipse' elements will be converted to 'path' elements before rotation.  'text' and 'image' elements will not be rotated.";
    }

    textLabel1.hidden = hideValue1;
    textValue1.hidden = hideValue1;

    textLabel2.hidden = hideValue2;
    textValue2.hidden = hideValue2;

    textLabel3.hidden = hideValue3;
    textValue3.hidden = hideValue3;

    [self updateProportionalLinkView];
}

//==================================================================================
//	cancelButtonAction:
//==================================================================================

- (IBAction)cancelButtonAction:(id)sender
{
    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseCancel];
    
    [self.window close];
}

//==================================================================================
//	applyButtonAction:
//==================================================================================

- (IBAction)applyButtonAction:(id)sender;
{
    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseOK];
    
    [self.window close];
    
    NSString * transformName = transformPopUpButton.titleOfSelectedItem;
    float value1 = textValue1.floatValue;
    float value2 = textValue2.floatValue;
    float value3 = textValue3.floatValue;

    // Change copies, then make one Undo step of what is different
    NSMutableArray<NSXMLElement *> * changedCopies = [NSMutableArray array];
    for (NSDictionary * selectedElement in (transformElementsDialog.macSVGPluginCallbacks).selectedElementsArray)
    {
        NSXMLElement * element = [selectedElement[@"xmlElement"] copy];
        self.domElement = selectedElement[@"domElement"];

        if ([transformName isEqualToString:@"Translate"] && (value1 != 0 || value2 != 0))
        {
            [self translateElement:element x:value1 y:value2];
        }
        else if ([transformName isEqualToString:@"Scale"] && (value1 != 1 || value2 != 1))
        {
            [self scaleElement:element xScale:value1 yScale:value2];
        }
        else if ([transformName isEqualToString:@"Rotate"] && (value3 != 0))
        {
            [self rotateElement:element centerPoint:CGPointMake(value1, value2) degrees:value3];
        }
        else
        {
            continue;
        }
        [changedCopies addObject:element];
    }
    self.domElement = nil;
    [transformElementsDialog.macSVGPluginCallbacks changeElementsToCopies:changedCopies
            actionName:[transformName stringByAppendingString:@" Elements"]];
}

//==================================================================================
//	attributes
//==================================================================================

// In user units, also for a value such as 50% or 2em
- (float)floatOfAttribute:(NSString *)attributeName element:(NSXMLElement *)element
{
    NSString * string = [element attributeForName:attributeName].stringValue;
    NSTextCheckingResult * length = [self lengthsInString:string].firstObject;
    double value = (length != nil) ? [self userUnitsOfLength:length inString:string attribute:attributeName index:0] : 0;
    return isfinite(value) ? value : string.floatValue;
}

// Numbers with their units. An attribute of a text can have several.
- (NSArray<NSTextCheckingResult *> *)lengthsInString:(NSString *)string
{
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:
            @"([-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?)(%|[A-Za-z]+)?" options:0 error:NULL];
    return (string != nil) ? [expression matchesInString:string options:0 range:NSMakeRange(0, string.length)] : @[];
}

- (NSString *)unitOfLength:(NSTextCheckingResult *)length inString:(NSString *)string
{
    NSRange range = [length rangeAtIndex:2];
    return (range.location != NSNotFound) ? [string substringWithRange:range] : @"";
}

// The page knows what a percentage or em is. Not a number if it does not know the attribute.
- (double)userUnitsOfLength:(NSTextCheckingResult *)length inString:(NSString *)string
        attribute:(NSString *)attributeName index:(NSUInteger)index
{
    NSString * unit = [self unitOfLength:length inString:string];
    if ((unit.length == 0) || [unit isEqualToString:@"px"])
    {
        return [string substringWithRange:[length rangeAtIndex:1]].doubleValue;
    }

    JSContextRef context = transformElementsDialog.svgWebView.mainFrame.globalContext;
    JSObjectRef element = (context != NULL) ? [self.domElement JSObject] : NULL;
    if (element == NULL)
    {
        return NAN;
    }
    JSValue * value = [JSValue valueWithJSValueRef:element inContext:[JSContext contextWithJSGlobalContextRef:(JSGlobalContextRef)context]][attributeName];
    value = value.isObject ? value[@"baseVal"] : nil;
    if (value.isObject && [value hasProperty:@"numberOfItems"])
    {
        value = (index < value[@"numberOfItems"].toUInt32) ? [value invokeMethod:@"getItem" withArguments:@[@(index)]] : nil;
    }
    return value.isObject ? value[@"value"].toDouble : NAN;
}

- (void)setAttribute:(NSString *)attributeName string:(NSString *)value element:(NSXMLElement *)element
{
    NSXMLNode * attributeNode = [element attributeForName:attributeName];
    if (attributeNode != NULL)
    {
        attributeNode.stringValue = value;
    }
    else
    {
        [element addAttribute:[NSXMLNode attributeWithName:attributeName stringValue:value]];
    }
}

// An attribute that is missing counts as zero, and is only added if it becomes something else
- (void)setAttribute:(NSString *)attributeName value:(float)value element:(NSXMLElement *)element
{
    if (value != [self floatOfAttribute:attributeName element:element])
    {
        [self setAttribute:attributeName string:[transformElementsDialog allocPxString:value] element:element];
    }
}

// Each length keeps its unit
- (void)changeLengthsOfAttribute:(NSString *)attributeName element:(NSXMLElement *)element
        withBlock:(double (^)(double number, double userUnits))block
{
    NSString * string = [element attributeForName:attributeName].stringValue;
    NSArray<NSTextCheckingResult *> * lengths = [self lengthsInString:string];
    NSMutableString * result = [string mutableCopy];
    for (NSInteger i = (NSInteger)lengths.count - 1; i >= 0; i--)
    {
        NSTextCheckingResult * length = lengths[i];
        double number = [string substringWithRange:[length rangeAtIndex:1]].doubleValue;
        double userUnits = [self userUnitsOfLength:length inString:string attribute:attributeName index:i];
        double newNumber = block(number, userUnits);
        if (isfinite(newNumber) && ((float)newNumber != (float)number))
        {
            // the unit px was always added to a single number
            NSString * unit = [self unitOfLength:length inString:string];
            BOOL losesUnit = (number == 0) && (userUnits == 0);     // 0% does not tell how much one percent is
            BOOL addsPx = (losesUnit || (unit.length == 0)) && (lengths.count == 1);
            [result replaceCharactersInRange:losesUnit ? length.range : [length rangeAtIndex:1] withString:addsPx ?
                    [transformElementsDialog allocPxString:newNumber] : [transformElementsDialog allocFloatString:newNumber]];
        }
    }
    if ((result != nil) && ([result isEqualToString:string] == NO))
    {
        [self setAttribute:attributeName string:result element:element];
    }
}

- (void)addToAttribute:(NSString *)attributeName distance:(float)distance element:(NSXMLElement *)element
{
    if ([element attributeForName:attributeName] == NULL)
    {
        [self setAttribute:attributeName value:distance element:element];
        return;
    }
    [self changeLengthsOfAttribute:attributeName element:element withBlock:^double(double number, double userUnits)
    {
        if (number == userUnits)
        {
            return number + distance;
        }
        return number * (userUnits + distance) / userUnits;     // not finite, and left alone, if the page does not know it
    }];
}

- (void)multiplyAttributes:(NSArray<NSString *> *)attributeNames by:(float)factor element:(NSXMLElement *)element
{
    for (NSString * attributeName in attributeNames)
    {
        [self changeLengthsOfAttribute:attributeName element:element withBlock:^double(double number, double userUnits)
        {
            return number * factor;
        }];
    }
}

- (BOOL)isElement:(NSXMLElement *)element oneOf:(NSArray<NSString *> *)elementNames
{
    return [elementNames containsObject:element.name];
}

//==================================================================================
//	changePathOfElement:withBlock:
//==================================================================================

- (void)changePathOfElement:(NSXMLElement *)element
        withBlock:(NSMutableArray * (^)(MacSVGPluginCallbacks * callbacks, NSMutableArray * pathSegmentsArray))block
{
    NSString * pathString = [element attributeForName:@"d"].stringValue;
    if (pathString.length > 0)
    {
        MacSVGPluginCallbacks * callbacks = transformElementsDialog.macSVGPluginCallbacks;
        NSMutableArray * pathSegmentsArray = block(callbacks, [callbacks buildPathSegmentsArrayWithPathString:pathString]);
        [self setAttribute:@"d" string:[callbacks pathStringWithPathSegmentsArray:pathSegmentsArray] element:element];
    }
}

//==================================================================================
//	changePointsOfElement:withBlock:
//==================================================================================

- (void)changePointsOfElement:(NSXMLElement *)element withBlock:(CGPoint (^)(CGPoint point))block
{
    NSCharacterSet * delimitersCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@", \t\n\r"];
    NSMutableArray * numbers = [[[element attributeForName:@"points"].stringValue
            componentsSeparatedByCharactersInSet:delimitersCharacterSet] mutableCopy];
    [numbers removeObject:@""];

    NSMutableArray * points = [NSMutableArray array];
    for (NSUInteger i = 0; i + 1 < numbers.count; i += 2)
    {
        CGPoint point = block(CGPointMake([numbers[i] floatValue], [numbers[i + 1] floatValue]));
        [points addObject:[NSString stringWithFormat:@"%@,%@",
                [transformElementsDialog allocFloatString:point.x], [transformElementsDialog allocFloatString:point.y]]];
    }
    if (points.count > 0)
    {
        [self setAttribute:@"points" string:[points componentsJoinedByString:@" "] element:element];
    }
}

//==================================================================================
//	translateElement:x:y:
//==================================================================================

- (void)translateElement:(NSXMLElement *)element x:(float)xTranslate y:(float)yTranslate
{
    if ([self isElement:element oneOf:@[@"path"]])
    {
        [self changePathOfElement:element withBlock:^(MacSVGPluginCallbacks * callbacks, NSMutableArray * pathSegmentsArray)
        {
            return [callbacks translatePathCoordinatesWithPathSegmentsArray:pathSegmentsArray x:xTranslate y:yTranslate];
        }];
    }
    else if ([self isElement:element oneOf:@[@"polyline", @"polygon"]])
    {
        [self changePointsOfElement:element withBlock:^(CGPoint point)
        {
            return CGPointMake((float)point.x + xTranslate, (float)point.y + yTranslate);
        }];
    }
    else if ([self isElement:element oneOf:@[@"rect", @"text", @"image", @"foreignObject"]])
    {
        [self addToAttribute:@"x" distance:xTranslate element:element];
        [self addToAttribute:@"y" distance:yTranslate element:element];
    }
    else if ([self isElement:element oneOf:@[@"circle", @"ellipse"]])
    {
        [self addToAttribute:@"cx" distance:xTranslate element:element];
        [self addToAttribute:@"cy" distance:yTranslate element:element];
    }
    else if ([self isElement:element oneOf:@[@"line"]])
    {
        [self addToAttribute:@"x1" distance:xTranslate element:element];
        [self addToAttribute:@"y1" distance:yTranslate element:element];
        [self addToAttribute:@"x2" distance:xTranslate element:element];
        [self addToAttribute:@"y2" distance:yTranslate element:element];
    }
}

//==================================================================================
//	scaleElement:xScale:yScale:
//==================================================================================

- (void)scaleElement:(NSXMLElement *)element xScale:(float)xScale yScale:(float)yScale
{
    NSArray * xAttributes = @[];
    NSArray * yAttributes = @[];

    if ([self isElement:element oneOf:@[@"path"]])
    {
        // A path begins with a moveto, which is absolute in any case
        NSString * pathString = [element attributeForName:@"d"].stringValue;
        NSArray<NSTextCheckingResult *> * numbers = [self lengthsInString:pathString];
        if (numbers.count < 2)
        {
            return;
        }
        CGPoint pathStart = CGPointMake([pathString substringWithRange:[numbers[0] rangeAtIndex:1]].doubleValue,
                [pathString substringWithRange:[numbers[1] rangeAtIndex:1]].doubleValue);

        [self changePathOfElement:element withBlock:^(MacSVGPluginCallbacks * callbacks, NSMutableArray * pathSegmentsArray)
        {
            // This keeps the start of the path in place. All other elements are scaled from 0,0.
            NSMutableArray * scaledArray = [callbacks scalePathCoordinatesWithPathSegmentsArray:pathSegmentsArray scaleX:xScale scaleY:yScale];
            return [callbacks translatePathCoordinatesWithPathSegmentsArray:scaledArray
                    x:pathStart.x * (xScale - 1) y:pathStart.y * (yScale - 1)];
        }];
    }
    else if ([self isElement:element oneOf:@[@"polyline", @"polygon"]])
    {
        [self changePointsOfElement:element withBlock:^(CGPoint point)
        {
            return CGPointMake((float)point.x * xScale, (float)point.y * yScale);
        }];
    }
    else if ([self isElement:element oneOf:@[@"rect", @"image", @"foreignObject"]])
    {
        xAttributes = @[@"x", @"width"];
        yAttributes = @[@"y", @"height"];
    }
    else if ([self isElement:element oneOf:@[@"circle"]])
    {
        xAttributes = @[@"cx", @"r"];
        yAttributes = @[@"cy"];
    }
    else if ([self isElement:element oneOf:@[@"ellipse"]])
    {
        xAttributes = @[@"cx", @"rx"];
        yAttributes = @[@"cy", @"ry"];
    }
    else if ([self isElement:element oneOf:@[@"line"]])
    {
        xAttributes = @[@"x1", @"x2"];
        yAttributes = @[@"y1", @"y2"];
    }
    else if ([self isElement:element oneOf:@[@"text"]])
    {
        xAttributes = @[@"x", @"font-size"];
        yAttributes = @[@"y"];
    }
    else
    {
        return;
    }
    [self multiplyAttributes:[xAttributes arrayByAddingObject:@"stroke-width"] by:xScale element:element];
    [self multiplyAttributes:yAttributes by:yScale element:element];
}

//==================================================================================
//	rotateElement:centerPoint:degrees:
//==================================================================================

- (void)rotateElement:(NSXMLElement *)element centerPoint:(CGPoint)centerPoint degrees:(float)degrees
{
    if ([self isElement:element oneOf:@[@"rect"]])
    {
        [self convertRectToPath:element];
    }
    else if ([self isElement:element oneOf:@[@"ellipse"]])
    {
        [self convertEllipseToPath:element];
    }

    if ([self isElement:element oneOf:@[@"path"]])
    {
        [self changePathOfElement:element withBlock:^(MacSVGPluginCallbacks * callbacks, NSMutableArray * pathSegmentsArray)
        {
            return [callbacks rotatePathCoordinatesWithPathSegmentsArray:pathSegmentsArray
                    x:centerPoint.x y:centerPoint.y degrees:degrees];
        }];
    }
    else if ([self isElement:element oneOf:@[@"polyline", @"polygon"]])
    {
        [self changePointsOfElement:element withBlock:^(CGPoint point)
        {
            return [self rotatePoint:point centerPoint:centerPoint degrees:degrees];
        }];
    }
    else if ([self isElement:element oneOf:@[@"circle"]])
    {
        [self rotateAttribute:@"cx" and:@"cy" element:element centerPoint:centerPoint degrees:degrees];
    }
    else if ([self isElement:element oneOf:@[@"line"]])
    {
        [self rotateAttribute:@"x1" and:@"y1" element:element centerPoint:centerPoint degrees:degrees];
        [self rotateAttribute:@"x2" and:@"y2" element:element centerPoint:centerPoint degrees:degrees];
    }
}

- (void)rotateAttribute:(NSString *)xName and:(NSString *)yName element:(NSXMLElement *)element
        centerPoint:(CGPoint)centerPoint degrees:(float)degrees
{
    CGPoint point = CGPointMake([self floatOfAttribute:xName element:element], [self floatOfAttribute:yName element:element]);
    CGPoint rotatedPoint = [self rotatePoint:point centerPoint:centerPoint degrees:degrees];
    [self setAttribute:xName value:rotatedPoint.x element:element];
    [self setAttribute:yName value:rotatedPoint.y element:element];
}

//==================================================================================
//	converting to paths
//==================================================================================

- (void)convertElement:(NSXMLElement *)element toPath:(NSString *)pathString removingAttributes:(NSArray<NSString *> *)attributeNames
{
    element.name = @"path";
    for (NSString * attributeName in attributeNames)
    {
        [element removeAttributeForName:attributeName];
    }
    [self setAttribute:@"d" string:pathString element:element];
}

- (void)convertRectToPath:(NSXMLElement *)rectElement
{
    float x = [self floatOfAttribute:@"x" element:rectElement];
    float y = [self floatOfAttribute:@"y" element:rectElement];
    float width = [self floatOfAttribute:@"width" element:rectElement];
    float height = [self floatOfAttribute:@"height" element:rectElement];

    NSString * pathString = [NSString stringWithFormat:@"M %f,%f L %f,%f L %f,%f L %f,%f L %f,%f Z",
            x, y,
            (x + width), y,
            (x + width), (y + height),
            x, (y + height),
            x, y];
    [self convertElement:rectElement toPath:pathString removingAttributes:@[@"x", @"y", @"width", @"height"]];
}

// Four cubic curves
- (void)convertEllipseToPath:(NSXMLElement *)ellipseElement
{
    float cx = [self floatOfAttribute:@"cx" element:ellipseElement];
    float cy = [self floatOfAttribute:@"cy" element:ellipseElement];
    float rx = [self floatOfAttribute:@"rx" element:ellipseElement];
    float ry = [self floatOfAttribute:@"ry" element:ellipseElement];

    // This distance of the control points comes closest to an ellipse
    float controlX = rx * 0.5522848f;
    float controlY = ry * 0.5522848f;

    NSString * pathString = [NSString stringWithFormat:@"M %f,%f C %f,%f %f,%f %f,%f C %f,%f %f,%f %f,%f C %f,%f %f,%f %f,%f C %f,%f %f,%f %f,%f Z",
            cx, cy - ry,    // moveto top of ellipse
            cx + controlX, cy - ry, cx + rx, cy - controlY, cx + rx, cy,    // top right curve
            cx + rx, cy + controlY, cx + controlX, cy + ry, cx, cy + ry,    // bottom right curve
            cx - controlX, cy + ry, cx - rx, cy + controlY, cx - rx, cy,    // bottom left curve
            cx - rx, cy - controlY, cx - controlX, cy - ry, cx, cy - ry     // top left curve
            ];
    [self convertElement:ellipseElement toPath:pathString removingAttributes:@[@"cx", @"cy", @"rx", @"ry"]];
}

//==================================================================================
//	rotatePoint:centerPoint:degrees:
//==================================================================================

- (CGPoint)rotatePoint:(CGPoint)aPoint centerPoint:(CGPoint)centerPoint degrees:(float)degrees
{
    double radians = degrees * (M_PI / 180.0f);

    float s = sinf(radians);
    float c = cosf(radians);

    CGPoint translatePoint = aPoint;
    translatePoint.x -= centerPoint.x;
    translatePoint.y -= centerPoint.y;
    
    float rotX = (translatePoint.x * c) - (translatePoint.y * s);
    float rotY = (translatePoint.x * s) + (translatePoint.y * c);
    
    CGPoint result = CGPointZero;
    result.x = rotX + centerPoint.x;
    result.y = rotY + centerPoint.y;
    
    return result;
}

//==================================================================================
//	centerPointForElements:
//==================================================================================

- (CGPoint)centerPointForElements:(NSMutableArray *)selectedElements
{
    NSRect unionRect = NSZeroRect;

    for (NSMutableDictionary * selectedElementDictionary in selectedElements)
    {
        DOMNode * selectedDOMNode = selectedElementDictionary[@"domElement"];
    
        if (selectedDOMNode.nodeType == DOM_ELEMENT_NODE)
        {
            DOMElement * selectedDOMElement = (DOMElement *)selectedDOMNode;
            
            NSRect boundingBox = [transformElementsDialog.webKitInterface bBoxForDOMElement:selectedDOMElement];
            
            if (NSIsEmptyRect(boundingBox) == NO)
            {
                if (NSIsEmptyRect(unionRect) == YES)
                {
                    unionRect = boundingBox;
                }
                else
                {
                    unionRect = NSUnionRect(unionRect, boundingBox);
                }
            }
        }
    }

    CGPoint centerPoint = CGPointMake(NSMidX(unionRect), NSMidY(unionRect));
            
    return centerPoint;
}


@end


#pragma clang diagnostic pop
