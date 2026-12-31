//
//  CoordinatesAttributeEditor.m
//  CoordinatesAttributeEditor
//
//  Created by Douglas Ward on 7/30/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "CoordinatesAttributeEditor.h"
#import "WebKit/WebKit.h"

#define svgNamespace @"http://www.w3.org/2000/svg"

//==================================================================================
//	ProportionalLinkView
//==================================================================================

// A bracket with a link symbol, from the middle of the upper field to the middle of the lower field
@interface ProportionalLinkView : NSView
@end

@implementation ProportionalLinkView

- (void)drawRect:(NSRect)dirtyRect
{
    [NSColor.secondaryLabelColor set];
    NSBezierPath * bracket = [NSBezierPath bezierPath];
    [bracket moveToPoint:NSMakePoint(0, 0.5)];
    [bracket lineToPoint:NSMakePoint(4.5, 0.5)];
    [bracket lineToPoint:NSMakePoint(4.5, NSHeight(self.bounds) - 0.5)];
    [bracket lineToPoint:NSMakePoint(0, NSHeight(self.bounds) - 0.5)];
    [bracket stroke];
}

@end


@implementation CoordinatesAttributeEditor


//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.previousValue1 = NULL;
    self.previousValue2 = NULL;
    self.previousValue3 = NULL;
    self.previousValue4 = NULL;
    self.previousValue5 = NULL;
    self.previousValue6 = NULL;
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
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib
{
    [super awakeFromNib];

    [stepper1 setMinValue:-FLT_MAX];
    [stepper1 setValueWraps:NO];
    [stepper1 setMaxValue:FLT_MAX];
    
    [stepper2 setMinValue:-FLT_MAX];
    [stepper2 setValueWraps:NO];
    [stepper2 setMaxValue:FLT_MAX];
    
    [stepper3 setMinValue:-FLT_MAX];
    [stepper3 setValueWraps:NO];
    [stepper3 setMaxValue:FLT_MAX];
    
    [stepper4 setMinValue:-FLT_MAX];
    [stepper4 setValueWraps:NO];
    [stepper4 setMaxValue:FLT_MAX];
    
    [stepper5 setMinValue:-FLT_MAX];
    [stepper5 setValueWraps:NO];
    [stepper5 setMaxValue:FLT_MAX];
    
    [stepper6 setMinValue:-FLT_MAX];
    [stepper6 setValueWraps:NO];
    [stepper6 setMaxValue:FLT_MAX];
    
    self.previousValue1 = @"";
    self.previousValue2 = @"";
    self.previousValue3 = @"";
    self.previousValue4 = @"";
    self.previousValue5 = @"";
    self.previousValue6 = @"";

    [self addProportionalLinkView];
}

//==================================================================================
//	addProportionalLinkView
//==================================================================================

- (void)addProportionalLinkView
{
    if (proportionalLinkView != NULL)
    {
        return;
    }

    NSRect upperFrame = stepper3.frame;
    NSRect lowerFrame = stepper4.frame;
    proportionalLinkView = [[ProportionalLinkView alloc] initWithFrame:NSMakeRect(NSMaxX(upperFrame) + 1,
            NSMidY(lowerFrame), 17, NSMidY(upperFrame) - NSMidY(lowerFrame))];
    proportionalLinkView.autoresizingMask = stepper3.autoresizingMask;
    
    NSImage * linkImage = [NSImage imageWithSystemSymbolName:@"link" accessibilityDescription:NULL];
    NSImageView * linkImageView = [NSImageView imageViewWithImage:[linkImage imageWithSymbolConfiguration:
            [NSImageSymbolConfiguration configurationWithPointSize:8 weight:NSFontWeightSemibold]]];
    linkImageView.contentTintColor = NSColor.secondaryLabelColor;
    linkImageView.frame = NSMakeRect(6, 0, 11, NSHeight(proportionalLinkView.bounds));
    linkImageView.accessibilityElement = NO;
    [proportionalLinkView addSubview:linkImageView];
    
    proportionalLinkView.accessibilityElement = YES;
    proportionalLinkView.accessibilityRole = NSAccessibilityImageRole;
    [stepper3.superview addSubview:proportionalLinkView];
    
    proportionalWidthHeightCheckboxButton.target = self;
    proportionalWidthHeightCheckboxButton.action = @selector(updateProportionalLinkView);
    [self updateProportionalLinkView];
}

//==================================================================================
//	updateProportionalLinkView
//==================================================================================

// Fields 3 and 4 change together only when they are a size, not for the x2 and y2 of a line
- (void)updateProportionalLinkView
{
    NSString * name3 = label3.stringValue;
    NSString * name4 = label4.stringValue;
    BOOL isSize = ([name3 isEqualToString:@"width"] && [name4 isEqualToString:@"height"])
            || ([name3 isEqualToString:@"rx"] && [name4 isEqualToString:@"ry"]);
    
    proportionalLinkView.hidden = (proportionalWidthHeightCheckboxButton.state == NSControlStateValueOff)
            || (isSize == NO) || (attribute4.hidden == YES);
    
    NSString * description = [NSString stringWithFormat:@"%@ and %@ change together", name3, name4];
    proportionalLinkView.toolTip = description;
    proportionalLinkView.accessibilityLabel = description;
}

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"Coordinates Attribute Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    return result;
}

//==================================================================================
//	isEditorForElement:elementName:attribute:
//==================================================================================

// return label if this editor can edit specified element and attribute
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName attribute:(NSString *)attributeName
{   
    NSString * result = NULL;
    
    BOOL validElement = NO;
    BOOL validAttribute = NO;

    if ([attributeName isEqualToString:@"x"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"y"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"width"] == YES) 
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"height"] == YES) 
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"r"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"rx"] == YES) 
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"ry"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"cx"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"cy"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"x1"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"y1"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"x2"] == YES)
    {
        validAttribute = YES;
    }
    else if ([attributeName isEqualToString:@"y2"] == YES)
    {
        validAttribute = YES;
    }

    if (validAttribute == YES)
    {
        NSDictionary * elementsWithAttribute = [self elementsWithAttribute:attributeName];
        if (elementsWithAttribute[elementName] != NULL)
        {
            validElement = YES;
        }
        
        if (validElement == YES)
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
//	updateXMLAttributes
//==================================================================================

- (void)updateXMLAttributes
{
    NSString * elementName = (self.pluginTargetXMLElement).name;
    changedAttributes = [NSMutableDictionary dictionary];

    if ([elementName isEqualToString:@"rect"] == YES)
    {
        [self updateRectXMLElement];
    }
    
    if ([elementName isEqualToString:@"circle"] == YES)
    {
        [self updateCircleXMLElement];
    }
    
    if ([elementName isEqualToString:@"ellipse"] == YES)
    {
        [self updateEllipseXMLElement];
    }
    
    if ([elementName isEqualToString:@"line"] == YES)
    {
        [self updateLineXMLElement];
    }
    
    if ([elementName isEqualToString:@"text"] == YES)
    {
        [self updateTextXMLElement];
    }
    
    if ([elementName isEqualToString:@"image"] == YES)
    {
        [self updateImageXMLElement];
    }
    
    if ([elementName isEqualToString:@"svg"] == YES)
    {
        [self updateSVGXMLElement];
    }
    
    if ([elementName isEqualToString:@"use"] == YES)
    {
        [self updateUseXMLElement];
    }
    if ([elementName isEqualToString:@"foreignObject"] == YES)
    {
        [self updateUseXMLElement];
    }
    
    [self retainPreviousValues];

    // An empty value removes the attribute. attributesDidChange shows the new values.
    NSArray * attributeNames = changedAttributes.allKeys;
    [changedAttributes removeObjectsForKeys:[changedAttributes allKeysForObject:@""]];
    [self.macSVGPluginCallbacks setAttributes:attributeNames values:changedAttributes
            ofElement:[self targetElement] actionName:@"Set Coordinates" gesture:self.mouseGesture];
}

//==================================================================================
//	changeAttribute:to:unit:field:
//==================================================================================

// Only for a field that was edited. The others can show a value less exactly than it is written, such as a list
// of numbers or an unknown unit, or a default value for an attribute that the element does not have.
- (void)changeAttribute:(NSString *)attributeName to:(float)number unit:(NSString *)unitString field:(NSInteger)field
{
    NSString * previousValue = [self valueForKey:[NSString stringWithFormat:@"previousValue%ld", (long)field]];
    if (((number == previousValue.floatValue) && [unitString isEqualToString:previousUnits[field - 1]]) || (isfinite(number) == NO))
    {
        return;
    }
    changedAttributes[attributeName] = [[self numericStringWithFloat:number] stringByAppendingString:unitString];
}

//==================================================================================
//	targetElement
//==================================================================================

- (NSXMLElement *)targetElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    return [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
}

//==================================================================================
//	coordinatesOfElement:
//==================================================================================

- (NSDictionary *)coordinatesOfElement:(NSXMLElement *)element
{
    NSMutableDictionary * result = [NSMutableDictionary dictionary];
    for (NSString * attributeName in @[@"x", @"y", @"width", @"height", @"r", @"rx", @"ry", @"cx", @"cy",
            @"x1", @"y1", @"x2", @"y2"])
    {
        result[attributeName] = [element attributeForName:attributeName].stringValue;
    }
    return result;
}

//==================================================================================
//	attributesDidChange
//==================================================================================

// Undo, the attributes table or a drag in the drawing may have changed the values. If not, keep the fields,
// because someone may be typing there.
- (void)attributesDidChange
{
    NSXMLElement * targetElement = [self targetElement];
    if ((targetElement != NULL) && ([[self coordinatesOfElement:targetElement] isEqual:loadedCoordinates] == NO))
    {
        self.pluginTargetXMLElement = targetElement;
        [self loadFieldsForElement:targetElement];
    }
}

//==================================================================================
//	updateRectXMLElement
//==================================================================================

- (void)updateRectXMLElement
{
    float x = attribute1.floatValue;
    float y = attribute2.floatValue;
    float width = attribute3.floatValue;
    float height = attribute4.floatValue;
    float rx = attribute5.floatValue;
    float ry = attribute6.floatValue;

    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;
    NSString * unit3String = unit3.titleOfSelectedItem;
    NSString * unit4String = unit4.titleOfSelectedItem;
    NSString * unit5String = unit5.titleOfSelectedItem;
    NSString * unit6String = unit6.titleOfSelectedItem;
    
    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    if (unit4String == NULL)
    {
        unit4String = @"";
    }
    if (unit5String == NULL)
    {
        unit5String = @"";
    }
    if (unit6String == NULL)
    {
        unit6String = @"";
    }
    
    if (proportionalWidthHeightCheckboxButton.state != 0)
    {
        float previousWidth = (self.previousValue3).floatValue;
        float previousHeight = (self.previousValue4).floatValue;
        
        BOOL widthChanged = (width != previousWidth);
        BOOL heightChanged = (height != previousHeight);
        BOOL bothChanged = (widthChanged && heightChanged);
        
        if (bothChanged == NO)
        {
            if (widthChanged == YES)
            {
                float ratio = width / previousWidth;
                height = height * ratio;
                NSString * newHeightString = [self numericStringWithFloat:height];
                attribute4.stringValue = newHeightString;
                stepper4.floatValue = height;
            }
            else if (heightChanged == YES)
            {
                float ratio = height / previousHeight;
                width = width * ratio;
                NSString * newWidthString = [self numericStringWithFloat:width];
                attribute3.stringValue = newWidthString;
                stepper3.floatValue = width;
            }
        }
    }
    
    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    if (unit4String == NULL)
    {
        unit4String = @"";
    }
    if (unit5String == NULL)
    {
        unit5String = @"";
    }
    if (unit6String == NULL)
    {
        unit6String = @"";
    }
    
    [self changeAttribute:@"x" to:x unit:unit1String field:1];
    [self changeAttribute:@"y" to:y unit:unit2String field:2];
    [self changeAttribute:@"width" to:width unit:unit3String field:3];
    [self changeAttribute:@"height" to:height unit:unit4String field:4];
    
    [self changeAttribute:@"rx" to:rx unit:unit5String field:5];
    [self changeAttribute:@"ry" to:ry unit:unit6String field:6];
    if ((rx == 0) && (ry == 0) && ((changedAttributes[@"rx"] != NULL) || (changedAttributes[@"ry"] != NULL)))
    {
        // no rounded corners, so remove both
        changedAttributes[@"rx"] = @"";
        changedAttributes[@"ry"] = @"";
    }
}

//==================================================================================
//	updateCircleXMLElement
//==================================================================================

- (void)updateCircleXMLElement
{
    float cx = attribute1.floatValue;
    float cy = attribute2.floatValue;
    float r = attribute3.floatValue;

    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;
    NSString * unit3String = unit3.titleOfSelectedItem;

    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    
    [self changeAttribute:@"cx" to:cx unit:unit1String field:1];
    [self changeAttribute:@"cy" to:cy unit:unit2String field:2];
    [self changeAttribute:@"r" to:r unit:unit3String field:3];

}

//==================================================================================
//	updateEllipseXMLElement
//==================================================================================

- (void)updateEllipseXMLElement
{
    float cx = attribute1.floatValue;
    float cy = attribute2.floatValue;
    float rx = attribute3.floatValue;
    float ry = attribute4.floatValue;

    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;
    NSString * unit3String = unit3.titleOfSelectedItem;
    NSString * unit4String = unit4.titleOfSelectedItem;

    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    if (unit4String == NULL)
    {
        unit4String = @"";
    }

    if (proportionalWidthHeightCheckboxButton.state != 0)
    {
        float previousRx = (self.previousValue3).floatValue;
        float previousRy = (self.previousValue4).floatValue;
        
        BOOL rxChanged = (rx != previousRx);
        BOOL ryChanged = (ry != previousRy);
        BOOL bothChanged = (rxChanged && ryChanged);
        
        if (bothChanged == NO)
        {
            if (rxChanged == YES)
            {
                float ratio = rx / previousRx;
                ry = ry * ratio;
                NSString * newRyString = [self numericStringWithFloat:ry];
                attribute4.stringValue = newRyString;
                stepper4.floatValue = ry;
            }
            else if (ryChanged == YES)
            {
                float ratio = ry / previousRy;
                rx = rx * ratio;
                NSString * newRxString = [self numericStringWithFloat:rx];
                attribute3.stringValue = newRxString;
                stepper3.floatValue = rx;
            }
        }
    }

    [self changeAttribute:@"cx" to:cx unit:unit1String field:1];
    [self changeAttribute:@"cy" to:cy unit:unit2String field:2];
    [self changeAttribute:@"rx" to:rx unit:unit3String field:3];
    [self changeAttribute:@"ry" to:ry unit:unit4String field:4];
}

//==================================================================================
//	updateLineXMLElement
//==================================================================================

- (void)updateLineXMLElement
{
    float x1 = attribute1.floatValue;
    float y1 = attribute2.floatValue;
    float x2 = attribute3.floatValue;
    float y2 = attribute4.floatValue;
    
    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;
    NSString * unit3String = unit3.titleOfSelectedItem;
    NSString * unit4String = unit4.titleOfSelectedItem;

    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    if (unit4String == NULL)
    {
        unit4String = @"";
    }

    [self changeAttribute:@"x1" to:x1 unit:unit1String field:1];
    [self changeAttribute:@"y1" to:y1 unit:unit2String field:2];
    [self changeAttribute:@"x2" to:x2 unit:unit3String field:3];
    [self changeAttribute:@"y2" to:y2 unit:unit4String field:4];
}

//==================================================================================
//	updateTextXMLElement
//==================================================================================

- (void)updateTextXMLElement
{
    float x = attribute1.floatValue;
    float y = attribute2.floatValue;

    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;

    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }

    [self changeAttribute:@"x" to:x unit:unit1String field:1];
    [self changeAttribute:@"y" to:y unit:unit2String field:2];
}

//==================================================================================
//	updateImageXMLElement
//==================================================================================

- (void)updateImageXMLElement
{
    float x = attribute1.floatValue;
    float y = attribute2.floatValue;
    float width = attribute3.floatValue;
    float height = attribute4.floatValue;

    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;
    NSString * unit3String = unit3.titleOfSelectedItem;
    NSString * unit4String = unit4.titleOfSelectedItem;

    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    if (unit4String == NULL)
    {
        unit4String = @"";
    }

    if (proportionalWidthHeightCheckboxButton.state != 0)
    {
        float previousWidth = (self.previousValue3).floatValue;
        float previousHeight = (self.previousValue4).floatValue;
        
        BOOL widthChanged = (width != previousWidth);
        BOOL heightChanged = (height != previousHeight);
        BOOL bothChanged = (widthChanged && heightChanged);
        
        if (bothChanged == NO)
        {
            if (widthChanged == YES)
            {
                float ratio = width / previousWidth;
                height = height * ratio;
                NSString * newHeightString = [self numericStringWithFloat:height];
                attribute4.stringValue = newHeightString;
                stepper4.floatValue = height;
            }
            else if (heightChanged == YES)
            {
                float ratio = height / previousHeight;
                width = width * ratio;
                NSString * newWidthString = [self numericStringWithFloat:width];
                attribute3.stringValue = newWidthString;
                stepper3.floatValue = width;
            }
        }
    }
    
    [self changeAttribute:@"x" to:x unit:unit1String field:1];
    [self changeAttribute:@"y" to:y unit:unit2String field:2];
    [self changeAttribute:@"width" to:width unit:unit3String field:3];
    [self changeAttribute:@"height" to:height unit:unit4String field:4];

}

//==================================================================================
//	updateUseXMLElement
//==================================================================================

- (void)updateUseXMLElement
{
    float x = attribute1.floatValue;
    float y = attribute2.floatValue;
    float width = attribute3.floatValue;
    float height = attribute4.floatValue;

    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;
    NSString * unit3String = unit3.titleOfSelectedItem;
    NSString * unit4String = unit4.titleOfSelectedItem;

    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    if (unit4String == NULL)
    {
        unit4String = @"";
    }

    if (proportionalWidthHeightCheckboxButton.state != 0)
    {
        float previousWidth = (self.previousValue3).floatValue;
        float previousHeight = (self.previousValue4).floatValue;
        
        BOOL widthChanged = (width != previousWidth);
        BOOL heightChanged = (height != previousHeight);
        BOOL bothChanged = (widthChanged && heightChanged);
        
        if (bothChanged == NO)
        {
            if (widthChanged == YES)
            {
                float ratio = width / previousWidth;
                height = height * ratio;
                NSString * newHeightString = [self numericStringWithFloat:height];
                attribute4.stringValue = newHeightString;
                stepper4.floatValue = height;
            }
            else if (heightChanged == YES)
            {
                float ratio = height / previousHeight;
                width = width * ratio;
                NSString * newWidthString = [self numericStringWithFloat:width];
                attribute3.stringValue = newWidthString;
                stepper3.floatValue = width;
            }
        }
    }
    
    [self changeAttribute:@"x" to:x unit:unit1String field:1];
    [self changeAttribute:@"y" to:y unit:unit2String field:2];
    [self changeAttribute:@"width" to:width unit:unit3String field:3];
    [self changeAttribute:@"height" to:height unit:unit4String field:4];
}

//==================================================================================
//	updateImageXMLElement
//==================================================================================

- (void)updateSVGXMLElement
{
    float x = attribute1.floatValue;
    float y = attribute2.floatValue;
    float width = attribute3.floatValue;
    float height = attribute4.floatValue;

    NSString * unit1String = unit1.titleOfSelectedItem;
    NSString * unit2String = unit2.titleOfSelectedItem;
    NSString * unit3String = unit3.titleOfSelectedItem;
    NSString * unit4String = unit4.titleOfSelectedItem;

    if (unit1String == NULL)
    {
        unit1String = @"";
    }
    if (unit2String == NULL)
    {
        unit2String = @"";
    }
    if (unit3String == NULL)
    {
        unit3String = @"";
    }
    if (unit4String == NULL)
    {
        unit4String = @"";
    }

    if (proportionalWidthHeightCheckboxButton.state != 0)
    {
        float previousWidth = (self.previousValue3).floatValue;
        float previousHeight = (self.previousValue4).floatValue;
        
        BOOL widthChanged = (width != previousWidth);
        BOOL heightChanged = (height != previousHeight);
        BOOL bothChanged = (widthChanged && heightChanged);
        
        if (bothChanged == NO)
        {
            if (widthChanged == YES)
            {
                float ratio = width / previousWidth;
                height = height * ratio;
                NSString * newHeightString = [self numericStringWithFloat:height];
                attribute4.stringValue = newHeightString;
                stepper4.floatValue = height;
            }
            else if (heightChanged == YES)
            {
                float ratio = height / previousHeight;
                width = width * ratio;
                NSString * newWidthString = [self numericStringWithFloat:width];
                attribute3.stringValue = newWidthString;
                stepper3.floatValue = width;
            }
        }
    }
    
    [self changeAttribute:@"x" to:x unit:unit1String field:1];
    [self changeAttribute:@"y" to:y unit:unit2String field:2];
    [self changeAttribute:@"width" to:width unit:unit3String field:3];
    [self changeAttribute:@"height" to:height unit:unit4String field:4];

}


//==================================================================================
//	updateStepperValue:withAttributeNode:
//==================================================================================

- (void)updateStepperValue:(NSStepper *)aStepper withTextField:(NSTextField *)aTextField
{
    float floatValue = aTextField.floatValue;
    aStepper.floatValue = floatValue;
}

//==================================================================================
//	attributeControlAction:
//==================================================================================

- (IBAction)attributeControlAction:(id)sender
{
    [self updateStepperValue:stepper1 withTextField:attribute1];
    [self updateStepperValue:stepper2 withTextField:attribute2];
    [self updateStepperValue:stepper3 withTextField:attribute3];
    [self updateStepperValue:stepper4 withTextField:attribute4];
    [self updateStepperValue:stepper5 withTextField:attribute5];
    [self updateStepperValue:stepper6 withTextField:attribute6];
    
    [self updateXMLAttributes];
}

//==================================================================================
//	incrementAttributeTextField:withStepper:
//==================================================================================

- (void)incrementAttributeTextField:(NSTextField *)aTextField withStepper:(NSStepper *)stepper
{
    double stepperValue = stepper.floatValue;
    
    aTextField.floatValue = stepperValue;

    [self updateXMLAttributes];
}

//==================================================================================
//	stepper1Action:
//==================================================================================

- (IBAction)stepper1Action:(id)sender
{
    [self incrementAttributeTextField:attribute1 withStepper:sender];
}

//==================================================================================
//	stepper2Action:
//==================================================================================

- (IBAction)stepper2Action:(id)sender
{
    [self incrementAttributeTextField:attribute2 withStepper:sender];
}

//==================================================================================
//	stepper3Action:
//==================================================================================

- (IBAction)stepper3Action:(id)sender
{
    [self incrementAttributeTextField:attribute3 withStepper:sender];
}

//==================================================================================
//	stepper4Action:
//==================================================================================

- (IBAction)stepper4Action:(id)sender
{
    [self incrementAttributeTextField:attribute4 withStepper:sender];
}

//==================================================================================
//	stepper5Action:
//==================================================================================

- (IBAction)stepper5Action:(id)sender
{
    [self incrementAttributeTextField:attribute5 withStepper:sender];
}

//==================================================================================
//	stepper6Action:
//==================================================================================

- (IBAction)stepper6Action:(id)sender
{
    [self incrementAttributeTextField:attribute6 withStepper:sender];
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
                    BOOL isLeadingSign = ((i == 0) && ((valueChar == '-') || (valueChar == '+')));
                    if ((valueChar != '.') && (isLeadingSign == NO))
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

    viewBoxMinX = 0;
    viewBoxMinY = 0;
    viewBoxWidth = 640;
    viewBoxHeight = 744;

    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length > 0)
    {
        DOMNode * svgElementNode = [svgElementsList item:0];
        DOMElement * svgElement = (DOMElement *)svgElementNode;
        
        NSString * viewBoxAttribute = [svgElement getAttribute:@"viewBox"];
        if (viewBoxAttribute != NULL)
        {
            NSArray * viewBoxValuesArray = [viewBoxAttribute componentsSeparatedByString:@" "];

            if (viewBoxValuesArray.count == 4)
            {
                NSString * viewBoxMinXString = viewBoxValuesArray[0];
                NSString * viewBoxMinYString = viewBoxValuesArray[1];
                NSString * viewBoxWidthString = viewBoxValuesArray[2];
                NSString * viewBoxHeightString = viewBoxValuesArray[3];
                
                viewBoxMinX = viewBoxMinXString.floatValue;
                viewBoxMinY = viewBoxMinYString.floatValue;
                viewBoxWidth = viewBoxWidthString.floatValue;
                viewBoxHeight = viewBoxHeightString.floatValue;
            }
        }
    }
    
    [self loadFieldsForElement:newPluginTargetXMLElement];
    
    return result;
}

#pragma clang diagnostic pop

//==================================================================================
//	loadFieldsForElement:
//==================================================================================

- (void)loadFieldsForElement:(NSXMLElement *)targetXMLElement
{
    NSString * elementName = targetXMLElement.name;
    loadedCoordinates = [self coordinatesOfElement:targetXMLElement];
    
    NSArray * steppers = @[stepper1, stepper2, stepper3, stepper4, stepper5, stepper6];
    for (NSStepper * aStepper in steppers)
    {
        aStepper.minValue = -FLT_MAX;
    }
    
    if ([elementName isEqualToString:@"rect"] == YES)
    {
        [self setRectAttributes:targetXMLElement];
    }
    
    if ([elementName isEqualToString:@"circle"] == YES)
    {
        [self setCircleAttributes:targetXMLElement];
    }
    
    if ([elementName isEqualToString:@"ellipse"] == YES)
    {
        [self setEllipseAttributes:targetXMLElement];
    }
    
    if ([elementName isEqualToString:@"line"] == YES)
    {
        [self setLineAttributes:targetXMLElement];
    }
    
    if ([elementName isEqualToString:@"text"] == YES)
    {
        [self setTextAttributes:targetXMLElement];
    }
    
    if ([elementName isEqualToString:@"image"] == YES)
    {
        [self setImageAttributes:targetXMLElement];
    }
    
    if ([elementName isEqualToString:@"svg"] == YES)
    {
        [self setSVGAttributes:targetXMLElement];
    }
    
    if ([elementName isEqualToString:@"use"] == YES)
    {
        [self setUseAttributes:targetXMLElement];
    }
    if ([elementName isEqualToString:@"foreignObject"] == YES)
    {
        [self setUseAttributes:targetXMLElement];
    }
    
    NSArray * labels = @[label1, label2, label3, label4, label5, label6];
    NSSet * nonNegativeNames = [NSSet setWithObjects:@"width", @"height", @"r", @"rx", @"ry", nil];
    for (NSUInteger i = 0; i < steppers.count; i++)
    {
        if ([nonNegativeNames containsObject:[labels[i] stringValue]] == YES)
        {
            ((NSStepper *)steppers[i]).minValue = 0;
        }
    }
    
    [self retainPreviousValues];
    [self updateProportionalLinkView];
}

//==================================================================================
//	numericStringWithFloat
//==================================================================================

- (NSString *)numericStringWithFloat:(float)floatValue
{
    NSString * numericString = @"0";

    numericString = [NSString stringWithFormat:@"%.3f", floatValue];    // round off small errors
    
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
//	setStepper:attributeNode:
//==================================================================================

- (void)setStepper:(NSStepper *)aStepper attributeNode:(NSXMLNode *)attributeNode
{
    NSString * attributeString = attributeNode.stringValue;
    float attributeFloat = attributeString.floatValue;
    aStepper.floatValue = attributeFloat;
}

//==================================================================================
//	setRectAttributes
//==================================================================================

- (void)setRectAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * xAttributeString = @"0";
    NSString * xUnit = @"px";
    NSXMLNode * xAttributeNode = [targetXMLElement attributeForName:@"x"];
    if (xAttributeNode != NULL)
    {
        xAttributeString = [self numericStringWithAttributeNode:xAttributeNode];
        xUnit = [self unitForAttributeNode:xAttributeNode];
    }
    
    NSString * yAttributeString = @"0";
    NSString * yUnit = @"px";
    NSXMLNode * yAttributeNode = [targetXMLElement attributeForName:@"y"];
    if (yAttributeNode != NULL)
    {
        yAttributeString = [self numericStringWithAttributeNode:yAttributeNode];
        yUnit = [self unitForAttributeNode:yAttributeNode];
    }
    
    NSString * widthAttributeString = @"0";
    NSString * widthUnit = @"px";
    NSXMLNode * widthAttributeNode = [targetXMLElement attributeForName:@"width"];
    if (widthAttributeNode != NULL)
    {
        widthAttributeString = [self numericStringWithAttributeNode:widthAttributeNode];
        widthUnit = [self unitForAttributeNode:widthAttributeNode];
    }
    
    NSString * heightAttributeString = @"0";
    NSString * heightUnit = @"px";
    NSXMLNode * heightAttributeNode = [targetXMLElement attributeForName:@"height"];
    if (heightAttributeNode != NULL)
    {
        heightAttributeString = [self numericStringWithAttributeNode:heightAttributeNode];
        heightUnit = [self unitForAttributeNode:heightAttributeNode];
    }
    
    NSString * rxAttributeString = @"0";
    NSString * rxUnit = @"px";
    NSXMLNode * rxAttributeNode = [targetXMLElement attributeForName:@"rx"];
    if (rxAttributeNode != NULL)
    {
        rxAttributeString = [self numericStringWithAttributeNode:rxAttributeNode];
        rxUnit = [self unitForAttributeNode:rxAttributeNode];
    }
    
    NSString * ryAttributeString = @"0";
    NSString * ryUnit = @"px";
    NSXMLNode * ryAttributeNode = [targetXMLElement attributeForName:@"ry"];
    if (ryAttributeNode != NULL)
    {
        ryAttributeString = [self numericStringWithAttributeNode:ryAttributeNode];
        ryUnit = [self unitForAttributeNode:ryAttributeNode];
    }
    
    label1.stringValue = @"x";
    [label1 setHidden:NO];
    attribute1.stringValue = xAttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:xUnit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:xAttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"y";
    [label2 setHidden:NO];
    attribute2.stringValue = yAttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:yUnit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:yAttributeNode];
    [stepper2 setHidden:NO];
    
    label3.stringValue = @"width";
    [label3 setHidden:NO];
    attribute3.stringValue = widthAttributeString;
    [attribute3 setHidden:NO];
    [unit3 selectItemWithTitle:widthUnit];
    [unit3 setHidden:NO];
    [self setStepper:stepper3 attributeNode:widthAttributeNode];
    [stepper3 setHidden:NO];
    
    label4.stringValue = @"height";
    [label4 setHidden:NO];
    attribute4.stringValue = heightAttributeString;
    [attribute4 setHidden:NO];
    [unit4 selectItemWithTitle:heightUnit];
    [unit4 setHidden:NO];
    [self setStepper:stepper4 attributeNode:heightAttributeNode];
    [stepper4 setHidden:NO];

    label5.stringValue = @"rx";
    [label5 setHidden:NO];
    attribute5.stringValue = rxAttributeString;
    [attribute5 setHidden:NO];
    [unit5 selectItemWithTitle:rxUnit];
    [unit5 setHidden:NO];
    [self setStepper:stepper5 attributeNode:rxAttributeNode];
    [stepper5 setHidden:NO];
    
    label6.stringValue = @"ry";
    [label6 setHidden:NO];
    attribute6.stringValue = ryAttributeString;
    [attribute6 setHidden:NO];
    [unit6 selectItemWithTitle:ryUnit];
    [unit6 setHidden:NO];
    [self setStepper:stepper6 attributeNode:ryAttributeNode];
    [stepper6 setHidden:NO];
}

//==================================================================================
//	setCircleAttributes
//==================================================================================

- (void)setCircleAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * cxAttributeString = @"100";
    NSString * cxUnit = @"px";
    NSXMLNode * cxAttributeNode = [targetXMLElement attributeForName:@"cx"];
    if (cxAttributeNode != NULL)
    {
        cxAttributeString = [self numericStringWithAttributeNode:cxAttributeNode];
        cxUnit = [self unitForAttributeNode:cxAttributeNode];
    }
    
    NSString * cyAttributeString = @"100";
    NSString * cyUnit = @"px";
    NSXMLNode * cyAttributeNode = [targetXMLElement attributeForName:@"cy"];
    if (cyAttributeNode != NULL)
    {
        cyAttributeString = [self numericStringWithAttributeNode:cyAttributeNode];
        cyUnit = [self unitForAttributeNode:cyAttributeNode];
    }
    
    NSString * rAttributeString = @"50";
    NSString * rUnit = @"px";
    NSXMLNode * rAttributeNode = [targetXMLElement attributeForName:@"r"];
    if (rAttributeNode != NULL)
    {
        rAttributeString = [self numericStringWithAttributeNode:rAttributeNode];
        rUnit = [self unitForAttributeNode:rAttributeNode];
    }
    
    label1.stringValue = @"cx";
    [label1 setHidden:NO];
    attribute1.stringValue = cxAttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:cxUnit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:cxAttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"cy";
    [label2 setHidden:NO];
    attribute2.stringValue = cyAttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:cyUnit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:cyAttributeNode];
    [stepper2 setHidden:NO];
    
    label3.stringValue = @"r";
    [label3 setHidden:NO];
    attribute3.stringValue = rAttributeString;
    [attribute3 setHidden:NO];
    [unit3 selectItemWithTitle:rUnit];
    [unit3 setHidden:NO];
    [self setStepper:stepper3 attributeNode:rAttributeNode];
    [stepper3 setHidden:NO];
    
    [label4 setHidden:YES];
    [attribute4 setHidden:YES];
    [unit4 setHidden:YES];
    [stepper4 setHidden:YES];

    [label5 setHidden:YES];
    [attribute5 setHidden:YES];
    [unit5 setHidden:YES];
    [stepper5 setHidden:YES];
    
    [label6 setHidden:YES];
    [attribute6 setHidden:YES];
    [unit6 setHidden:YES];
    [stepper6 setHidden:YES];
}

//==================================================================================
//	setEllipseAttributes
//==================================================================================

- (void)setEllipseAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * cxAttributeString = @"100";
    NSString * cxUnit = @"px";
    NSXMLNode * cxAttributeNode = [targetXMLElement attributeForName:@"cx"];
    if (cxAttributeNode != NULL)
    {
        cxAttributeString = [self numericStringWithAttributeNode:cxAttributeNode];
        cxUnit = [self unitForAttributeNode:cxAttributeNode];
    }
    
    NSString * cyAttributeString = @"100";
    NSString * cyUnit = @"px";
    NSXMLNode * cyAttributeNode = [targetXMLElement attributeForName:@"cy"];
    if (cyAttributeNode != NULL)
    {
        cyAttributeString = [self numericStringWithAttributeNode:cyAttributeNode];
        cyUnit = [self unitForAttributeNode:cyAttributeNode];
    }
    
    NSString * rxAttributeString = @"50";
    NSString * rxUnit = @"px";
    NSXMLNode * rxAttributeNode = [targetXMLElement attributeForName:@"rx"];
    if (rxAttributeNode != NULL)
    {
        rxAttributeString = [self numericStringWithAttributeNode:rxAttributeNode];
        rxUnit = [self unitForAttributeNode:rxAttributeNode];
    }
    
    NSString * ryAttributeString = @"50";
    NSString * ryUnit = @"px";
    NSXMLNode * ryAttributeNode = [targetXMLElement attributeForName:@"ry"];
    if (ryAttributeNode != NULL)
    {
        ryAttributeString = [self numericStringWithAttributeNode:ryAttributeNode];
        ryUnit = [self unitForAttributeNode:ryAttributeNode];
    }
    
    label1.stringValue = @"cx";
    [label1 setHidden:NO];
    attribute1.stringValue = cxAttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:cxUnit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:cxAttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"cy";
    [label2 setHidden:NO];
    attribute2.stringValue = cyAttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:cyUnit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:cyAttributeNode];
    [stepper2 setHidden:NO];
    
    label3.stringValue = @"rx";
    [label3 setHidden:NO];
    attribute3.stringValue = rxAttributeString;
    [attribute3 setHidden:NO];
    [unit3 selectItemWithTitle:rxUnit];
    [unit3 setHidden:NO];
    [self setStepper:stepper3 attributeNode:rxAttributeNode];
    [stepper3 setHidden:NO];
    
    label4.stringValue = @"ry";
    [label4 setHidden:NO];
    attribute4.stringValue = ryAttributeString;
    [attribute4 setHidden:NO];
    [unit4 selectItemWithTitle:ryUnit];
    [unit4 setHidden:NO];
    [self setStepper:stepper4 attributeNode:ryAttributeNode];
    [stepper4 setHidden:NO];

    [label5 setHidden:YES];
    [attribute5 setHidden:YES];
    [unit5 setHidden:YES];
    [stepper5 setHidden:YES];
    
    [label6 setHidden:YES];
    [attribute6 setHidden:YES];
    [unit6 setHidden:YES];
    [stepper6 setHidden:YES];
}


//==================================================================================
//	setLineAttributes
//==================================================================================

- (void)setLineAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * x1AttributeString = @"50";
    NSString * x1Unit = @"px";
    NSXMLNode * x1AttributeNode = [targetXMLElement attributeForName:@"x1"];
    if (x1AttributeNode != NULL)
    {
        x1AttributeString = [self numericStringWithAttributeNode:x1AttributeNode];
        x1Unit = [self unitForAttributeNode:x1AttributeNode];
    }
    
    NSString * y1AttributeString = @"50";
    NSString * y1Unit = @"px";
    NSXMLNode * y1AttributeNode = [targetXMLElement attributeForName:@"y1"];
    if (y1AttributeNode != NULL)
    {
        y1AttributeString = [self numericStringWithAttributeNode:y1AttributeNode];
        y1Unit = [self unitForAttributeNode:y1AttributeNode];
    }
    
    NSString * x2AttributeString = @"100";
    NSString * x2Unit = @"px";
    NSXMLNode * x2AttributeNode = [targetXMLElement attributeForName:@"x2"];
    if (x2AttributeNode != NULL)
    {
        x2AttributeString = [self numericStringWithAttributeNode:x2AttributeNode];
        x2Unit = [self unitForAttributeNode:x2AttributeNode];
    }
    
    NSString * y2AttributeString = @"100";
    NSString * y2Unit = @"px";
    NSXMLNode * y2AttributeNode = [targetXMLElement attributeForName:@"y2"];
    if (y2AttributeNode != NULL)
    {
        y2AttributeString = [self numericStringWithAttributeNode:y2AttributeNode];
        y2Unit = [self unitForAttributeNode:y2AttributeNode];
    }
    
    label1.stringValue = @"x1";
    [label1 setHidden:NO];
    attribute1.stringValue = x1AttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:x1Unit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:x1AttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"y1";
    [label2 setHidden:NO];
    attribute2.stringValue = y1AttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:y1Unit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:y1AttributeNode];
    [stepper2 setHidden:NO];
    
    label3.stringValue = @"x2";
    [label3 setHidden:NO];
    attribute3.stringValue = x2AttributeString;
    [attribute3 setHidden:NO];
    [unit3 selectItemWithTitle:x2Unit];
    [unit3 setHidden:NO];
    [self setStepper:stepper3 attributeNode:x2AttributeNode];
    [stepper3 setHidden:NO];
    
    label4.stringValue = @"y2";
    [label4 setHidden:NO];
    attribute4.stringValue = y2AttributeString;
    [attribute4 setHidden:NO];
    [unit4 selectItemWithTitle:y2Unit];
    [unit4 setHidden:NO];
    [self setStepper:stepper4 attributeNode:y2AttributeNode];
    [stepper4 setHidden:NO];

    [label5 setHidden:YES];
    [attribute5 setHidden:YES];
    [unit5 setHidden:YES];
    [stepper5 setHidden:YES];
    
    [label6 setHidden:YES];
    [attribute6 setHidden:YES];
    [unit6 setHidden:YES];
    [stepper6 setHidden:YES];
}

//==================================================================================
//	setTextAttributes
//==================================================================================

- (void)setTextAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * xAttributeString = @"0";
    NSString * xUnit = @"px";
    NSXMLNode * xAttributeNode = [targetXMLElement attributeForName:@"x"];
    if (xAttributeNode != NULL)
    {
        xAttributeString = [self numericStringWithAttributeNode:xAttributeNode];
        xUnit = [self unitForAttributeNode:xAttributeNode];
    }
    
    NSString * yAttributeString = @"0";
    NSString * yUnit = @"px";
    NSXMLNode * yAttributeNode = [targetXMLElement attributeForName:@"y"];
    if (yAttributeNode != NULL)
    {
        yAttributeString = [self numericStringWithAttributeNode:yAttributeNode];
        yUnit = [self unitForAttributeNode:yAttributeNode];
    }
    
    label1.stringValue = @"x";
    [label1 setHidden:NO];
    attribute1.stringValue = xAttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:xUnit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:xAttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"y";
    [label2 setHidden:NO];
    attribute2.stringValue = yAttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:yUnit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:yAttributeNode];
    [stepper2 setHidden:NO];
    
    [label3 setHidden:YES];
    [attribute3 setHidden:YES];
    [unit3 setHidden:YES];
    [stepper3 setHidden:YES];
    
    [label4 setHidden:YES];
    [attribute4 setHidden:YES];
    [unit4 setHidden:YES];
    [stepper4 setHidden:YES];

    [label5 setHidden:YES];
    [attribute5 setHidden:YES];
    [unit5 setHidden:YES];
    [stepper5 setHidden:YES];
    
    [label6 setHidden:YES];
    [attribute6 setHidden:YES];
    [unit6 setHidden:YES];
    [stepper6 setHidden:YES];
}

//==================================================================================
//	setImageAttributes
//==================================================================================

- (void)setImageAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * xAttributeString = @"0";
    NSString * xUnit = @"px";
    NSXMLNode * xAttributeNode = [targetXMLElement attributeForName:@"x"];
    if (xAttributeNode != NULL)
    {
        xAttributeString = [self numericStringWithAttributeNode:xAttributeNode];
        xUnit = [self unitForAttributeNode:xAttributeNode];
    }
    
    NSString * yAttributeString = @"0";
    NSString * yUnit = @"px";
    NSXMLNode * yAttributeNode = [targetXMLElement attributeForName:@"y"];
    if (yAttributeNode != NULL)
    {
        yAttributeString = [self numericStringWithAttributeNode:yAttributeNode];
        yUnit = [self unitForAttributeNode:yAttributeNode];
    }
    
    NSString * widthAttributeString = @"0";
    NSString * widthUnit = @"px";
    NSXMLNode * widthAttributeNode = [targetXMLElement attributeForName:@"width"];
    if (widthAttributeNode != NULL)
    {
        widthAttributeString = [self numericStringWithAttributeNode:widthAttributeNode];
        widthUnit = [self unitForAttributeNode:widthAttributeNode];
    }
    
    NSString * heightAttributeString = @"0";
    NSString * heightUnit = @"px";
    NSXMLNode * heightAttributeNode = [targetXMLElement attributeForName:@"height"];
    if (heightAttributeNode != NULL)
    {
        heightAttributeString = [self numericStringWithAttributeNode:heightAttributeNode];
        heightUnit = [self unitForAttributeNode:heightAttributeNode];
    }
    
    
    label1.stringValue = @"x";
    [label1 setHidden:NO];
    attribute1.stringValue = xAttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:xUnit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:xAttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"y";
    [label2 setHidden:NO];
    attribute2.stringValue = yAttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:yUnit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:yAttributeNode];
    [stepper2 setHidden:NO];
    
    label3.stringValue = @"width";
    [label3 setHidden:NO];
    attribute3.stringValue = widthAttributeString;
    [attribute3 setHidden:NO];
    [unit3 selectItemWithTitle:widthUnit];
    [unit3 setHidden:NO];
    [self setStepper:stepper3 attributeNode:widthAttributeNode];
    [stepper3 setHidden:NO];
    
    label4.stringValue = @"height";
    [label4 setHidden:NO];
    attribute4.stringValue = heightAttributeString;
    [attribute4 setHidden:NO];
    [unit4 selectItemWithTitle:heightUnit];
    [unit4 setHidden:NO];
    [self setStepper:stepper4 attributeNode:heightAttributeNode];
    [stepper4 setHidden:NO];

    [label5 setHidden:YES];
    [attribute5 setHidden:YES];
    [unit5 setHidden:YES];
    [stepper5 setHidden:YES];
    
    [label6 setHidden:YES];
    [attribute6 setHidden:YES];
    [unit6 setHidden:YES];
    [stepper6 setHidden:YES];
}

//==================================================================================
//	setSVGAttributes
//==================================================================================

- (void)setSVGAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * xAttributeString = @"0";
    NSString * xUnit = @"px";
    NSXMLNode * xAttributeNode = [targetXMLElement attributeForName:@"x"];
    if (xAttributeNode != NULL)
    {
        xAttributeString = [self numericStringWithAttributeNode:xAttributeNode];
        xUnit = [self unitForAttributeNode:xAttributeNode];
    }
    
    NSString * yAttributeString = @"0";
    NSString * yUnit = @"px";
    NSXMLNode * yAttributeNode = [targetXMLElement attributeForName:@"y"];
    if (yAttributeNode != NULL)
    {
        yAttributeString = [self numericStringWithAttributeNode:yAttributeNode];
        yUnit = [self unitForAttributeNode:yAttributeNode];
    }
    
    NSString * widthAttributeString = @"0";
    NSString * widthUnit = @"px";
    NSXMLNode * widthAttributeNode = [targetXMLElement attributeForName:@"width"];
    if (widthAttributeNode != NULL)
    {
        widthAttributeString = [self numericStringWithAttributeNode:widthAttributeNode];
        widthUnit = [self unitForAttributeNode:widthAttributeNode];
    }
    
    NSString * heightAttributeString = @"0";
    NSString * heightUnit = @"px";
    NSXMLNode * heightAttributeNode = [targetXMLElement attributeForName:@"height"];
    if (heightAttributeNode != NULL)
    {
        heightAttributeString = [self numericStringWithAttributeNode:heightAttributeNode];
        heightUnit = [self unitForAttributeNode:heightAttributeNode];
    }
    
    label1.stringValue = @"x";
    [label1 setHidden:NO];
    attribute1.stringValue = xAttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:xUnit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:xAttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"y";
    [label2 setHidden:NO];
    attribute2.stringValue = yAttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:yUnit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:yAttributeNode];
    [stepper2 setHidden:NO];
    
    label3.stringValue = @"width";
    [label3 setHidden:NO];
    attribute3.stringValue = widthAttributeString;
    [attribute3 setHidden:NO];
    [unit3 selectItemWithTitle:widthUnit];
    [unit3 setHidden:NO];
    [self setStepper:stepper3 attributeNode:widthAttributeNode];
    [stepper3 setHidden:NO];
    
    label4.stringValue = @"height";
    [label4 setHidden:NO];
    attribute4.stringValue = heightAttributeString;
    [attribute4 setHidden:NO];
    [unit4 selectItemWithTitle:heightUnit];
    [unit4 setHidden:NO];
    [self setStepper:stepper4 attributeNode:heightAttributeNode];
    [stepper4 setHidden:NO];

    [label5 setHidden:YES];
    [attribute5 setHidden:YES];
    [unit5 setHidden:YES];
    [stepper5 setHidden:YES];
    
    [label6 setHidden:YES];
    [attribute6 setHidden:YES];
    [unit6 setHidden:YES];
    [stepper6 setHidden:YES];
}


//==================================================================================
//	setUseAttributes
//==================================================================================

- (void)setUseAttributes:(NSXMLElement *)targetXMLElement
{
    NSString * xAttributeString = @"0";
    NSString * xUnit = @"px";
    NSXMLNode * xAttributeNode = [targetXMLElement attributeForName:@"x"];
    if (xAttributeNode != NULL)
    {
        xAttributeString = [self numericStringWithAttributeNode:xAttributeNode];
        xUnit = [self unitForAttributeNode:xAttributeNode];
    }
    
    NSString * yAttributeString = @"0";
    NSString * yUnit = @"px";
    NSXMLNode * yAttributeNode = [targetXMLElement attributeForName:@"y"];
    if (yAttributeNode != NULL)
    {
        yAttributeString = [self numericStringWithAttributeNode:yAttributeNode];
        yUnit = [self unitForAttributeNode:yAttributeNode];
    }
    
    NSString * widthAttributeString = @"0";
    NSString * widthUnit = @"px";
    NSXMLNode * widthAttributeNode = [targetXMLElement attributeForName:@"width"];
    if (widthAttributeNode != NULL)
    {
        widthAttributeString = [self numericStringWithAttributeNode:widthAttributeNode];
        widthUnit = [self unitForAttributeNode:widthAttributeNode];
    }
    
    NSString * heightAttributeString = @"0";
    NSString * heightUnit = @"px";
    NSXMLNode * heightAttributeNode = [targetXMLElement attributeForName:@"height"];
    if (heightAttributeNode != NULL)
    {
        heightAttributeString = [self numericStringWithAttributeNode:heightAttributeNode];
        heightUnit = [self unitForAttributeNode:heightAttributeNode];
    }
    
    label1.stringValue = @"x";
    [label1 setHidden:NO];
    attribute1.stringValue = xAttributeString;
    [attribute1 setHidden:NO];
    [unit1 selectItemWithTitle:xUnit];
    [unit1 setHidden:NO];
    [self setStepper:stepper1 attributeNode:xAttributeNode];
    [stepper1 setHidden:NO];
    
    label2.stringValue = @"y";
    [label2 setHidden:NO];
    attribute2.stringValue = yAttributeString;
    [attribute2 setHidden:NO];
    [unit2 selectItemWithTitle:yUnit];
    [unit2 setHidden:NO];
    [self setStepper:stepper2 attributeNode:yAttributeNode];
    [stepper2 setHidden:NO];
    
    label3.stringValue = @"width";
    [label3 setHidden:NO];
    attribute3.stringValue = widthAttributeString;
    [attribute3 setHidden:NO];
    [unit3 selectItemWithTitle:widthUnit];
    [unit3 setHidden:NO];
    [self setStepper:stepper3 attributeNode:widthAttributeNode];
    [stepper3 setHidden:NO];
    
    label4.stringValue = @"height";
    [label4 setHidden:NO];
    attribute4.stringValue = heightAttributeString;
    [attribute4 setHidden:NO];
    [unit4 selectItemWithTitle:heightUnit];
    [unit4 setHidden:NO];
    [self setStepper:stepper4 attributeNode:heightAttributeNode];
    [stepper4 setHidden:NO];

    [label5 setHidden:YES];
    [attribute5 setHidden:YES];
    [unit5 setHidden:YES];
    [stepper5 setHidden:YES];
    
    [label6 setHidden:YES];
    [attribute6 setHidden:YES];
    [unit6 setHidden:YES];
    [stepper6 setHidden:YES];
}

//==================================================================================
//	retainPreviousValues
//==================================================================================

- (void)retainPreviousValues
{
    self.previousValue1 = [NSString stringWithString:attribute1.stringValue];
    self.previousValue2 = [NSString stringWithString:attribute2.stringValue];
    self.previousValue3 = [NSString stringWithString:attribute3.stringValue];
    self.previousValue4 = [NSString stringWithString:attribute4.stringValue];
    self.previousValue5 = [NSString stringWithString:attribute5.stringValue];
    self.previousValue6 = [NSString stringWithString:attribute6.stringValue];

    NSMutableArray * units = [NSMutableArray array];
    for (NSPopUpButton * unit in @[unit1, unit2, unit3, unit4, unit5, unit6])
    {
        [units addObject:unit.titleOfSelectedItem ?: @""];
    }
    previousUnits = units;
}


@end
