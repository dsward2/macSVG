//
//  TransformAttributeEditor.m
//  TransformAttributeEditor
//
//  Created by Douglas Ward on 1/26/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

//#define ENABLE
//#define SVG TRUE
//#define USE
//#define CG TRUE
//#define PLATFORM
//#define MAC TRUE

#import "TransformAttributeEditor.h"
#import "TransformDragMath.h"
#import <WebKit/WebKit.h>
#import "MacSVGDocumentWindowController.h"
#import "MacSVGDocument.h"
#import "DOMMouseEventsController.h"
#import "SVGWebKitController.h"
#import "DOMElement+Measurements.h"


#define transformToolModeNone 0
#define transformToolModeTranslate 1
#define transformToolModeScale 2
#define transformToolModeRotate 3
#define transformToolModeSkewX 4
#define transformToolModeSkewY 5
#define transformToolModeMatrix 6

#define PI 3.1415926535
#define radiansToDegrees 57.29577951308232		/* 180.0 / PI */
#define degreesToRadians 0.0174532925199433		/* PI / 180.0 */

#define svgNamespace @"http://www.w3.org/2000/svg"

#define TransformTableViewDataType @"NSMutableDictionary"


// mouseMode values
/*
enum {
    MOUSE_UNSPECIFIED = 0,
    MOUSE_DISENGAGED = 1,
    MOUSE_DRAGGING = 2,
    MOUSE_HOVERING = 3
};
*/

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"


@implementation TransformAttributeEditor

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) {
        // Initialization code here.
        
        /*
        mouseMode = MOUSE_DISENGAGED;
        clickPoint = NSMakePoint(0, 0);
        currentMousePoint = clickPoint;
        previousMousePoint = clickPoint;
        clickTarget = NULL;
        */
        
        selectionHandleClicked = NO;
        handle_orientation = NULL;
        settingToolButton = NO;

        self.transformsArray = [[NSMutableArray alloc] init];
        
        self.validElementsForTransformDictionary = @{@"rect": @"rect",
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
    }
    
    return self;
}

//==================================================================================
//	dealloc
//==================================================================================


- (void)dealloc 
{
    self.transformsArray = NULL;
    self.validElementsForTransformDictionary = NULL;
}

//==================================================================================
//	documentWindowIsClosing
//==================================================================================

- (void)documentWindowIsClosing
{
    [super documentWindowIsClosing];
    
    // The bindings between the text fields and the steppers go through this object, and keep it in memory
    [value1TextField unbind:@"value"];
    [value2TextField unbind:@"value"];
    [value3TextField unbind:@"value"];
    [value4TextField unbind:@"value"];
    [value5TextField unbind:@"value"];
    [value6TextField unbind:@"value"];
    [value1Stepper unbind:@"value"];
    [value2Stepper unbind:@"value"];
    [value3Stepper unbind:@"value"];
    [value4Stepper unbind:@"value"];
    [value5Stepper unbind:@"value"];
    [value6Stepper unbind:@"value"];
}

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"Transform Attribute Editor";
}


//==================================================================================
//	floatFromString:
//==================================================================================

-(float) floatFromString:(NSString *)valueString
{
    float floatValue = 0;
    
    NSMutableString * trimmedString = [[NSMutableString alloc] init];
    
    NSUInteger inputLength = valueString.length;
    for (int i = 0; i < inputLength; i++)
    {
        unichar aChar = [valueString characterAtIndex:i];
        
        BOOL validChar = YES;
        
        if (aChar < '0') validChar = NO;
        if (aChar > '9') validChar = NO;
        if (aChar == '.') validChar = YES;
        if (aChar == '-') validChar = YES;
        
        if (validChar == NO) 
        {
            break;
        }
        
        NSString * charString = [[NSString alloc] initWithFormat:@"%C", aChar];
        
        [trimmedString appendString:charString];
    }
    
    floatValue = trimmedString.floatValue;
    
    return floatValue;
}

//==================================================================================
//	allocFloatString:
//==================================================================================

- (NSMutableString *)allocFloatString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    return aString;
}

//==================================================================================
//	allocPxString:
//==================================================================================

- (NSMutableString *)allocPxString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    
    [aString appendString:@"px"];
    
    return aString;
}

//==================================================================================
//	transformPoint:targetElement:
//==================================================================================

-(NSPoint) transformPoint:(NSPoint)aMousePoint targetElement:(DOMElement *)targetElement
{
    NSPoint resultPoint = aMousePoint;
    
    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];
    resultPoint = [domMouseEventsController transformPoint:aMousePoint targetElement:targetElement];
    
    return resultPoint;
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
    
    if ([attributeName isEqualToString:@"transform"] == YES) 
    {
        result = self.pluginName;
    }

    return result;
}

//==================================================================================
//	editorPriority:context:
//==================================================================================

- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context
{
    NSInteger result = 10;
    
    NSXMLNode * attributeNameNode = [targetElement attributeForName:@"transform"];
    if (attributeNameNode != NULL)
    {
        result = 30;
    }
    
    return result;
}

//==================================================================================
//	loadPluginViewInScrollView:
//==================================================================================

- (BOOL)loadPluginViewInScrollView:(NSScrollView *)scrollView
{
    return [super loadPluginViewInScrollView:scrollView];
}

//==================================================================================
//	refreshTargetDOMElement
//==================================================================================

// The web view can be reloaded while this editor is open (for example by Undo), which replaces
// every DOM element. Point at the element in the page now showing, so edits are visible.
- (void)refreshTargetDOMElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;

    if (macsvgid.length == 0)
    {
        return;
    }

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;

    DOMElement * domElement = [svgWebKitController domElementForMacsvgid:macsvgid];

    if (domElement != NULL)
    {
        self.pluginTargetDOMElement = domElement;
    }
}

//==================================================================================
//	transformString
//==================================================================================

- (NSString *)transformString
{
    NSMutableString * newTransformString = [[NSMutableString alloc] init];
    
    NSUInteger functionCount = 0;
    
    for (NSMutableDictionary * transformDictionary in self.transformsArray)
    {
        if (functionCount > 0)
        {
            [newTransformString appendString:@" "];
        }
    
        NSString * functionString = transformDictionary[@"function"];
        NSString * xString = transformDictionary[@"x"];
        NSString * yString = transformDictionary[@"y"];
        NSString * degreesString = transformDictionary[@"degrees"];
        
        if ([functionString isEqualToString:@"translate"] == YES)
        {
            [newTransformString appendFormat:@"translate(%@ %@)", xString, yString];
        }
        else if ([functionString isEqualToString:@"rotate"] == YES)
        {
            [newTransformString appendFormat:@"rotate(%@", degreesString];
            
            if (xString != NULL)
            {
                if (xString.length > 0)
                {
                    if (yString != NULL)
                    {
                        if (yString.length > 0)
                        {
                            [newTransformString appendFormat:@" %@ %@", xString, yString];
                        }
                    }
                }
            }
            [newTransformString appendString:@")"];
        }
        else if ([functionString isEqualToString:@"scale"] == YES)
        {
            [newTransformString appendFormat:@"scale(%@", xString];
            
            if (yString != NULL)
            {
                if (yString.length > 0)
                {
                    [newTransformString appendFormat:@" %@", yString];
                }
            }
            [newTransformString appendString:@")"];
        }
        else if ([functionString isEqualToString:@"skewX"] == YES)
        {
            [newTransformString appendFormat:@"skewX(%@)", degreesString];
        }
        else if ([functionString isEqualToString:@"skewY"] == YES)
        {
            [newTransformString appendFormat:@"skewY(%@)", degreesString];
        }
        else if ([functionString isEqualToString:@"matrix"] == YES)
        {
            NSString * m1 = transformDictionary[@"m1"];
            NSString * m2 = transformDictionary[@"m2"];
            NSString * m3 = transformDictionary[@"m3"];
            NSString * m4 = transformDictionary[@"m4"];
            NSString * m5 = transformDictionary[@"m5"];
            NSString * m6 = transformDictionary[@"m6"];
            [newTransformString appendFormat:@"matrix(%@ %@ %@ %@ %@ %@)", 
                    m1, m2, m3, m4, m5, m6];
        }
        
        functionCount++;
    }
    
    return newTransformString;
}

//==================================================================================
//	numbersInString:
//==================================================================================

// Files made small have no spaces where a sign or a second point begins the next number: "1 0 0-1 .5.5"
- (NSArray<NSString *> *)numbersInString:(NSString *)string
{
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:
            @"\\G[\\s,]*([+-]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?)" options:0 error:NULL];
    NSMutableArray<NSString *> * numbers = [NSMutableArray array];
    __block NSUInteger end = 0;
    [expression enumerateMatchesInString:string options:0 range:NSMakeRange(0, string.length)
            usingBlock:^(NSTextCheckingResult * match, NSMatchingFlags flags, BOOL * stop)
    {
        [numbers addObject:[string substringWithRange:[match rangeAtIndex:1]]];
        end = NSMaxRange(match.range);
    }];

    // Something that is no number, such as a unit
    NSString * rest = [[string substringFromIndex:end] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return (rest.length == 0) ? numbers : @[];
}

//==================================================================================
//	transformStringForAttribute:
//==================================================================================

// the attribute as this editor would write it, for example with spaces instead of commas
- (NSString *)transformStringForAttribute:(NSString *)transformAttribute
{
    NSMutableArray * currentTransformsArray = self.transformsArray;
    self.transformsArray = [NSMutableArray array];
    [self parseTransformAttribute:transformAttribute];
    NSString * result = [self transformString];
    self.transformsArray = currentTransformsArray;
    return result;
}

//==================================================================================
//	setTransformAttribute
//==================================================================================

// Selecting a tool or an operation also calls this, so the attribute stays as it was written
// unless the operations are different now
-(void) setTransformAttribute
{
    NSString * newTransformString = [self transformString];
    
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    NSXMLElement * targetElement = [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
    NSString * oldTransformString = [targetElement attributeForName:@"transform"].stringValue;
    
    if ((oldTransformString == NULL) ||
            ([newTransformString isEqualToString:[self transformStringForAttribute:oldTransformString]] == NO))
    {
        [self refreshTargetDOMElement];
        [self.pluginTargetDOMElement setAttribute:@"transform" value:newTransformString];
        
        settingAttribute = YES;
        BOOL didChange = [self.macSVGPluginCallbacks setAttribute:@"transform" value:newTransformString
                ofElement:targetElement actionName:@"Transform" gesture:dragGesture];
        settingAttribute = NO;
        if (didChange == NO)
        {
            [self attributesDidChange];     // show what the element has
        }
    }

    [self.macSVGPluginCallbacks updateSelections]; // update selection rectangles and handles
    
    if (transformsTableView.selectedRow != -1)
    {
        [transformsTableView reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:transformsTableView.selectedRow]
                columnIndexes:[NSIndexSet indexSetWithIndex:0]];
    }
}

//==================================================================================
//	numberOfRowsInTableView
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return (self.transformsArray).count;
}

//==================================================================================
//    tableView:viewForTableColumn:row:
//==================================================================================

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSString * tableColumnIdentifier = tableColumn.identifier;
    
    NSTableCellView * tableCellView = (NSTableCellView *)[tableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

    NSString * resultString = @"";

    if (tableCellView != NULL)
    {
        resultString = [self tableView:tableView objectValueForTableColumn:tableColumn row:row];
    }
    
    tableCellView.textField.stringValue = resultString ?: @"";
    
    return (NSView *)tableCellView;
}


//==================================================================================
//	tableView:objectValueForTableColumn:rowIndex
//==================================================================================

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    id objectValue = NULL;
    NSDictionary * transformDictionary = (self.transformsArray)[rowIndex];
    
    if (transformDictionary != NULL)
    {
        NSString * transformFunction = transformDictionary[@"function"];
        
        NSString * transformValues = @"";
        
        if ([transformFunction isEqualToString:@"translate"] == YES) 
        {
            NSString * xString = transformDictionary[@"x"];
            NSString * yString = transformDictionary[@"y"];
            transformValues = [NSString stringWithFormat:@"%@ %@",
                    xString, yString];
        }
        else if ([transformFunction isEqualToString:@"scale"] == YES) 
        {
            NSString * xString = transformDictionary[@"x"];
            NSString * yString = transformDictionary[@"y"];
            if (yString == NULL)
            {
                transformValues = [NSString stringWithFormat:@"%@",
                        xString];
            }
            else
            {
                transformValues = [NSString stringWithFormat:@"%@ %@",
                        xString, yString];
            }
        }
        else if ([transformFunction isEqualToString:@"rotate"] == YES) 
        {
            NSString * degreesString = transformDictionary[@"degrees"];
            NSString * xString = transformDictionary[@"x"];
            NSString * yString = transformDictionary[@"y"];
            if (xString == NULL)
            {
                transformValues = [NSString stringWithFormat:@"%@",
                        degreesString];
            }
            else
            {
                transformValues = [NSString stringWithFormat:@"%@ %@ %@",
                        degreesString, xString, yString];
            }
        }
        else if ([transformFunction isEqualToString:@"skewX"] == YES) 
        {
            NSString * degreesString = transformDictionary[@"degrees"];
            transformValues = degreesString;
        }
        else if ([transformFunction isEqualToString:@"skewY"] == YES) 
        {
            NSString * degreesString = transformDictionary[@"degrees"];
            transformValues = degreesString;
        }
        else if ([transformFunction isEqualToString:@"matrix"] == YES)
        {
            NSString * m1String = transformDictionary[@"m1"];
            NSString * m2String = transformDictionary[@"m2"];
            NSString * m3String = transformDictionary[@"m3"];
            NSString * m4String = transformDictionary[@"m4"];
            NSString * m5String = transformDictionary[@"m5"];
            NSString * m6String = transformDictionary[@"m6"];
            
            if (m1String == NULL) m1String = @"0";
            if (m2String == NULL) m2String = @"0";
            if (m3String == NULL) m3String = @"0";
            if (m4String == NULL) m4String = @"0";
            if (m5String == NULL) m5String = @"0";
            if (m6String == NULL) m6String = @"0";
            
            transformValues = [NSString stringWithFormat:@"%@ %@ %@ %@ %@ %@", m1String, m2String, m3String, m4String, m5String ,m6String];
        }
        
        objectValue = [NSString stringWithFormat:@"%@(%@)", transformFunction, transformValues];
    } 
    
    return objectValue;
}

//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib 
{
    [super awakeFromNib];

    [transformsTableView registerForDraggedTypes:@[TransformTableViewDataType]];
    
    translateToolButton.image = NULL;
    scaleToolButton.image = NULL;
    rotateToolButton.image = NULL;
    skewXToolButton.image = NULL;
    skewYToolButton.image = NULL;
    
    value1Stepper.minValue = -10000;
    value1Stepper.maxValue = 10000;
    value1Stepper.floatValue = 0;
    value1Stepper.increment = 1;

    value2Stepper.minValue = -10000;
    value2Stepper.maxValue = 10000;
    value2Stepper.floatValue = 0;
    value2Stepper.increment = 1;

    value3Stepper.minValue = -10000;
    value3Stepper.maxValue = 10000;
    value3Stepper.floatValue = 0;
    value3Stepper.increment = 1;

    value4Stepper.minValue = -10000;
    value4Stepper.maxValue = 10000;
    value4Stepper.floatValue = 0;
    value4Stepper.increment = 1;

    value5Stepper.minValue = -10000;
    value5Stepper.maxValue = 10000;
    value5Stepper.floatValue = 0;
    value5Stepper.increment = 1;

    value6Stepper.minValue = -10000;
    value6Stepper.maxValue = 10000;
    value6Stepper.floatValue = 0;
    value6Stepper.increment = 1;

    [self makeMatrixGrid];
    [self makeProportionalScaleCheckbox];
}

//==================================================================================
//	makeProportionalScaleCheckbox
//==================================================================================

- (void)makeProportionalScaleCheckbox
{
    if (proportionalScaleCheckbox != NULL)
    {
        return;
    }

    proportionalScaleCheckbox = [NSButton checkboxWithTitle:@"Proportional x/y" target:self
            action:@selector(proportionalScaleCheckboxAction:)];
    proportionalScaleCheckbox.controlSize = NSControlSizeSmall;
    proportionalScaleCheckbox.font = [NSFont systemFontOfSize:[NSFont systemFontSizeForControlSize:NSControlSizeSmall]];
    proportionalScaleCheckbox.state = NSControlStateValueOn;
    [proportionalScaleCheckbox sizeToFit];
    [proportionalScaleCheckbox setFrameOrigin:NSMakePoint(NSMinX(value3TextField.frame), NSMinY(value3TextField.frame))];
    proportionalScaleCheckbox.autoresizingMask = NSViewMaxXMargin | NSViewMinYMargin;
    [value3TextField.superview addSubview:proportionalScaleCheckbox];

    proportionalLinkView = [[ProportionalLinkView alloc] initBesideUpperControl:value1Stepper lowerControl:value2Stepper];
    [proportionalLinkView setUpperName:@"x" lowerName:@"y"];
    [self showProportionalScale:NO];
}

- (void)showProportionalScale:(BOOL)isScale
{
    proportionalScaleCheckbox.hidden = (isScale == NO);
    proportionalLinkView.hidden = (isScale == NO) || (proportionalScaleCheckbox.state == NSControlStateValueOff);
    if (isScale == YES)
    {
        // A step through 0 does not lose the proportion
        NSPoint scale = NSMakePoint(value1TextField.doubleValue, value2TextField.doubleValue);
        if (((scale.x != 0) && (scale.y != 0)) || NSEqualPoints(scaleProportion, NSZeroPoint))
        {
            scaleProportion = scale;
        }
    }
}

- (IBAction)proportionalScaleCheckboxAction:(id)sender
{
    [self showProportionalScale:YES];
}

//==================================================================================
//	linkScaleFieldsForTransformDictionary:
//==================================================================================

// After x or y was edited, scales the other field too. Dragging a handle in the drawing does not come here.
- (void)linkScaleFieldsForTransformDictionary:(NSDictionary *)transformDictionary
{
    if (([transformDictionary[@"function"] isEqualToString:@"scale"] == NO) ||
            (proportionalScaleCheckbox.state == NSControlStateValueOff) ||
            (value1TextField.stringValue.length == 0) || (value2TextField.stringValue.length == 0))
    {
        return;
    }

    NSString * previousXString = transformDictionary[@"x"];
    NSString * previousYString = transformDictionary[@"y"];
    if (previousYString.length == 0)
    {
        previousYString = previousXString;      // scale(2) is scale(2 2)
    }
    double x = value1TextField.doubleValue;
    double y = value2TextField.doubleValue;
    BOOL xChanged = (value1TextField.floatValue != previousXString.floatValue);
    BOOL yChanged = (value2TextField.floatValue != previousYString.floatValue);

    if ((xChanged == YES) && (yChanged == NO))
    {
        y = [ProportionalLinkView valueLinkedToValue:x startValue:scaleProportion.x
                linkedStartValue:scaleProportion.y linkedValue:y];
        value2TextField.stringValue = [self allocFloatString:y];
        value2Stepper.doubleValue = y;
    }
    else if ((yChanged == YES) && (xChanged == NO))
    {
        x = [ProportionalLinkView valueLinkedToValue:y startValue:scaleProportion.y
                linkedStartValue:scaleProportion.x linkedValue:x];
        value1TextField.stringValue = [self allocFloatString:x];
        value1Stepper.doubleValue = x;
    }
}

//==================================================================================
//	tableView:writeRowsWithIndexes:toPasteboard
//==================================================================================

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-implementations"
- (BOOL)tableView:(NSTableView *)tableView writeRowsWithIndexes:(NSIndexSet *)rowIndexes toPasteboard:(NSPasteboard*)pboard
{
    // Copy the row numbers to the pasteboard.
    //NSData *data = [NSKeyedArchiver archivedDataWithRootObject:rowIndexes];
    
    // archivedDataWithRootObject:requiringSecureCoding:error:
    NSError * archivedDataError = NULL;
    NSData * data = [NSKeyedArchiver archivedDataWithRootObject:rowIndexes requiringSecureCoding:NO error:&archivedDataError];

    [pboard declareTypes:@[TransformTableViewDataType] owner:self];

    [pboard setData:data forType:TransformTableViewDataType];
    
    return YES;
}
#pragma clang diagnostic pop

//==================================================================================
//	tableView:acceptDrop:row:dropOperation
//==================================================================================

- (BOOL)tableView:(NSTableView*)tableView 
        acceptDrop:(id <NSDraggingInfo>)info 
        row:(NSInteger)row
        dropOperation:(NSTableViewDropOperation)operation
{
    //this is the code that handles dnd ordering - my table doesn't need to accept drops from outside! Hooray!
    NSPasteboard * pboard = [info draggingPasteboard];
    NSData * rowData = [pboard dataForType:TransformTableViewDataType];

    //NSIndexSet * rowIndexes = [NSKeyedUnarchiver unarchiveObjectWithData:rowData];
    
    // unarchivedObjectOfClass:fromData:error:
    NSError * archiveDataError = NULL;
    NSIndexSet * rowIndexes = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSIndexSet class] fromData:rowData error:&archiveDataError];

    NSInteger from = rowIndexes.firstIndex;

    NSMutableDictionary * traveller = (self.transformsArray)[from];
    
    NSInteger length = (self.transformsArray).count;
    //NSMutableArray * replacement = [NSMutableArray new];

    NSInteger i;
    for (i = 0; i <= length; i++)
    {
        if (i == row)
        {
            if (from > row)
            {
                [self.transformsArray insertObject:traveller atIndex:row];
                [self.transformsArray removeObjectAtIndex:(from + 1)];
            }
            else
            {
                [self.transformsArray insertObject:traveller atIndex:row];
                [self.transformsArray removeObjectAtIndex:from];
            }
        }
    }
    
    [transformsTableView reloadData];
    
    [self setTransformAttribute];
    
    return YES;
}


//==================================================================================
//	tableView:validateDrop:proposedRow:proposedDropOperation:
//==================================================================================

- (NSDragOperation)tableView:(NSTableView*)tableView 
        validateDrop:(id <NSDraggingInfo>)info 
        proposedRow:(NSInteger)row
        proposedDropOperation:(NSTableViewDropOperation)operation
{
    return NSDragOperationEvery;
}

//==================================================================================
//	addPluginSelectionHandlesWithDOMElement:handlesGroup:
//==================================================================================

-(void) addPluginSelectionHandlesWithDOMElement:(DOMElement *)aDomElement
        handlesGroup:(DOMElement *)newSelectionHandlesGroup
{
    NSUInteger rowCount = transformsTableView.numberOfRows;
    #pragma unused(rowCount)
    NSUInteger transformsArrayCount = (self.transformsArray).count;
    #pragma unused(transformsArrayCount)

    NSInteger selectedRow = transformsTableView.selectedRow;
    
    if (selectedRow != -1)
    {
        NSMutableDictionary * selectedTransformDictionary =
                (self.transformsArray)[selectedRow];
        
        NSString * selectedFunction = selectedTransformDictionary[@"function"];
        
        if ([selectedFunction isEqualToString:@"translate"] == YES)
        {
        }
        else if ([selectedFunction isEqualToString:@"scale"] == YES)
        {
        }
        else if ([selectedFunction isEqualToString:@"rotate"] == YES)
        {
            [self addRotationSelectionHandlesWithDOMElement:aDomElement
                    handlesGroup:newSelectionHandlesGroup];
        }
        else if ([selectedFunction isEqualToString:@"skewX"] == YES)
        {
        }
        else if ([selectedFunction isEqualToString:@"skewY"] == YES)
        {
        }
        else if ([selectedFunction isEqualToString:@"matrix"] == YES)
        {
        }
    }
}

- (void)setNextKeyViews
{
    [self showProportionalScale:NO];     // beginScaleTransform shows it again

    value1TextField.nextKeyView = NULL;
    value2TextField.nextKeyView = NULL;
    value3TextField.nextKeyView = NULL;
    value4TextField.nextKeyView = NULL;
    value5TextField.nextKeyView = NULL;
    value6TextField.nextKeyView = NULL;

    if (value6TextField.hidden == NO)
    {
        value1TextField.nextKeyView = value2TextField;
        value2TextField.nextKeyView = value3TextField;
        value3TextField.nextKeyView = value4TextField;
        value4TextField.nextKeyView = value5TextField;
        value5TextField.nextKeyView = value6TextField;
        value6TextField.nextKeyView = value1TextField;
    }
    else if (value5TextField.hidden == NO)
    {
        value1TextField.nextKeyView = value2TextField;
        value2TextField.nextKeyView = value3TextField;
        value3TextField.nextKeyView = value4TextField;
        value4TextField.nextKeyView = value5TextField;
        value5TextField.nextKeyView = value1TextField;
    }
    else if (value4TextField.hidden == NO)
    {
        value1TextField.nextKeyView = value2TextField;
        value2TextField.nextKeyView = value3TextField;
        value3TextField.nextKeyView = value4TextField;
        value4TextField.nextKeyView = value1TextField;
    }
    else if (value3TextField.hidden == NO)
    {
        value1TextField.nextKeyView = value2TextField;
        value2TextField.nextKeyView = value3TextField;
        value3TextField.nextKeyView = value1TextField;
    }
    else if (value2TextField.hidden == NO)
    {
        value1TextField.nextKeyView = value2TextField;
        value2TextField.nextKeyView = value1TextField;
    }
    
    if (value1TextField.hidden == NO)
    {
        transformsTableView.nextKeyView = value1TextField;
    }
    else
    {
        transformsTableView.nextKeyView = NULL;
    }
}

//==================================================================================
//	beginTranslateTransform
//==================================================================================

-(void) beginTranslateTransform
{
    if (transformsTableView.selectedRow == -1)
    {
        [self selectExistingTransformRowForFunction:@"translate"];
    }

    NSInteger selectedRow = transformsTableView.selectedRow;
    
    BOOL makeNewTranslateItem = NO;
    
    NSString * xString = @"0";
    NSString * yString = @"0";
    
    if (selectedRow == -1)
    {
        makeNewTranslateItem = YES;
    }
    else
    {
        NSMutableDictionary * selectedTransformDictionary =
                (self.transformsArray)[selectedRow];
        
        NSString * selectedFunction = selectedTransformDictionary[@"function"];
        
        if ([selectedFunction isEqualToString:@"translate"] == YES)
        {
            xString = selectedTransformDictionary[@"x"];
            yString = selectedTransformDictionary[@"y"];
        }
        else
        {
            // current selection is not a translate, so append a new translate function
            makeNewTranslateItem = YES;
        }
    }
    
    if (makeNewTranslateItem == YES)
    {
        // no row selected, create a new item for the command
        NSMutableDictionary * newTransformDictionary =   [[NSMutableDictionary alloc] init];
        
        newTransformDictionary[@"function"] = @"translate";
        newTransformDictionary[@"x"] = xString;
        newTransformDictionary[@"y"] = yString;
        
        selectedRow = [self insertionRowForFunction:@"translate"];
        
        //[transformsArray addObject:newTransformDictionary];
        [self.transformsArray insertObject:newTransformDictionary atIndex:selectedRow];
        
        [transformsTableView reloadData];
        
        //selectedRow = [transformsArray count] - 1;
        
        //NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        //[transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
    
    [label1TextField setHidden:NO];
    label1TextField.stringValue = @"x:";

    [value1TextField setHidden:NO];
    value1TextField.stringValue = xString;
    [value1Stepper setHidden:NO];
    value1Stepper.doubleValue = xString.doubleValue;
    
    [label2TextField setHidden:NO];
    label2TextField.stringValue = @"y:";

    [value2TextField setHidden:NO];
    value2TextField.stringValue = yString;
    [value2Stepper setHidden:NO];
    value2Stepper.doubleValue = yString.doubleValue;

    [label3TextField setHidden:YES];
    label3TextField.stringValue = @"";

    [value3TextField setHidden:YES];
    value3TextField.stringValue = @"";
    [value3Stepper setHidden:YES];
    value3Stepper.doubleValue = 0;

    [label4TextField setHidden:YES];
    label4TextField.stringValue = @"";

    [value4TextField setHidden:YES];
    value4TextField.stringValue = @"";
    [value4Stepper setHidden:YES];
    value4Stepper.doubleValue = 0;

    [label5TextField setHidden:YES];
    label5TextField.stringValue = @"";

    [value5TextField setHidden:YES];
    value5TextField.stringValue = @"";
    [value5Stepper setHidden:YES];
    value5Stepper.doubleValue = 0;

    [label6TextField setHidden:YES];
    label6TextField.stringValue = @"";

    [value6TextField setHidden:YES];
    value6TextField.stringValue = @"";
    [value6Stepper setHidden:YES];
    value6Stepper.doubleValue = 0;

    [self setNextKeyViews];
    
    functionButton.hidden = YES;
    
    [self setTransformAttribute];
    
    if (makeNewTranslateItem == YES)
    {
        NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        [transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
}

//==================================================================================
//	beginScaleTransform
//==================================================================================

-(void) beginScaleTransform
{
    if (transformsTableView.selectedRow == -1)
    {
        [self selectExistingTransformRowForFunction:@"scale"];
    }

    NSInteger selectedRow = transformsTableView.selectedRow;
    
    BOOL makeNewScaleItem = NO;

    NSString * xString = @"1";
    NSString * yString = @"1";
    
    if (selectedRow == -1)
    {
        makeNewScaleItem = YES;
    }
    else
    {
        NSMutableDictionary * selectedTransformDictionary =
                (self.transformsArray)[selectedRow];
        
        NSString * selectedFunction = selectedTransformDictionary[@"function"];
        
        if ([selectedFunction isEqualToString:@"scale"] == YES)
        {
            xString = selectedTransformDictionary[@"x"];
            yString = selectedTransformDictionary[@"y"];
            
            if (xString == NULL)
            {
                if (yString != NULL)
                {
                    xString = [yString copy];
                }
                else
                {
                    xString = @"1";
                }
            }
            
            if (yString == NULL)
            {
                if (xString != NULL)
                {
                    yString = [xString copy];
                }
                else
                {
                    yString = @"1";
                }
            }
        }
        else
        {
            // current selection is not a scale, so append a new scale function
            makeNewScaleItem = YES;
        }
    }
    
    if (makeNewScaleItem == YES)
    {
        // no row selected, create a new item for the command
        NSMutableDictionary * newTransformDictionary =   [[NSMutableDictionary alloc] init];
        
        newTransformDictionary[@"function"] = @"scale";
        newTransformDictionary[@"x"] = xString;
        newTransformDictionary[@"y"] = yString;
        
        selectedRow = [self insertionRowForFunction:@"scale"];
        
        //[transformsArray addObject:newTransformDictionary];
        [self.transformsArray insertObject:newTransformDictionary atIndex:selectedRow];

        [transformsTableView reloadData];
        
        //selectedRow = [transformsArray count] - 1;
        
        //NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        
        //[transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }

    if ([xString isEqualToString:@"inf"] == YES)
    {
        yString = @"1";
    }
    
    if ([yString isEqualToString:@"inf"] == YES)
    {
        yString = @"1";
    }
    
    [label1TextField setHidden:NO];
    label1TextField.stringValue = @"x";

    [value1TextField setHidden:NO];
    value1TextField.stringValue = xString;
    [value1Stepper setHidden:NO];
    value1Stepper.doubleValue = xString.doubleValue;

    [label2TextField setHidden:NO];
    label2TextField.stringValue = @"y";

    [value2TextField setHidden:NO];
    value2TextField.stringValue = yString;
    [value2Stepper setHidden:NO];
    value2Stepper.doubleValue = yString.doubleValue;

    [label3TextField setHidden:YES];
    label3TextField.stringValue = @"";

    [value3TextField setHidden:YES];
    value3TextField.stringValue = @"";
    [value3Stepper setHidden:YES];
    value3Stepper.doubleValue = 0;

    [label4TextField setHidden:YES];
    label4TextField.stringValue = @"";

    [value4TextField setHidden:YES];
    value4TextField.stringValue = @"";
    [value4Stepper setHidden:YES];
    value4Stepper.doubleValue = 0;

    [label5TextField setHidden:YES];
    label5TextField.stringValue = @"";

    [value5TextField setHidden:YES];
    value5TextField.stringValue = @"";
    [value5Stepper setHidden:YES];
    value5Stepper.doubleValue = 0;

    [label6TextField setHidden:YES];
    label6TextField.stringValue = @"";

    [value6TextField setHidden:YES];
    value6TextField.stringValue = @"";
    [value6Stepper setHidden:YES];
    value6Stepper.doubleValue = 0;

    [self setNextKeyViews];
    [self showProportionalScale:YES];

    functionButton.hidden = YES;

    [self setTransformAttribute];
    
    if (makeNewScaleItem == YES)
    {
        NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        [transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
}

//==================================================================================
//	addRotationSelectionHandlesWithDOMElement:handlesGroup:
//==================================================================================

-(void) addRotationSelectionHandlesWithDOMElement:(DOMElement *)aDomElement
        handlesGroup:(DOMElement *)newSelectionHandlesGroup
{
    NSInteger selectedRow = transformsTableView.selectedRow;
    
    if (selectedRow != -1)
    {
        NSDictionary * rotateTransformDictionary =
                (self.transformsArray)[selectedRow];
        
        NSString * selectedFunction = rotateTransformDictionary[@"function"];
        
        if ([selectedFunction isEqualToString:@"rotate"] == YES)
        {
            // for rotate transforms, add editing handle for center of rotation
            //NSString * degreesString = rotateTransformDictionary[@"degrees"];
            NSString * xString = rotateTransformDictionary[@"x"];
            NSString * yString = rotateTransformDictionary[@"y"];
            
            if (xString == NULL)
            {
                xString = @"0";
            }
            
            if (yString == NULL)
            {
                yString = @"0";
            }
    
            // this rotation does not move its center, but the handle is drawn with the
            // element's whole transform list, so undo the operations which follow
            CGAffineTransform followingMatrix = TransformDragMatrixForRange(self.transformsArray,
                    selectedRow + 1, self.transformsArray.count);
            
            if (TransformDragCanInvert(followingMatrix) == NO)
            {
                return;
            }
            
            CGPoint handlePoint = CGPointApplyAffineTransform(
                    CGPointMake(xString.floatValue, yString.floatValue),
                    TransformDragInvert(followingMatrix));
            
            float x = handlePoint.x;
            float y = handlePoint.y;
            
            NSString * handleName = @"_macsvg_center_of_rotation";

            [self.macSVGPluginCallbacks addPluginSelectionHandleWithDOMElement:aDomElement
                handlesGroup:newSelectionHandlesGroup
                x:x y:y handleName:handleName
                pluginName:self.pluginName];
        }
    }
}

//==================================================================================
//	beginRotateTransform
//==================================================================================

-(void) beginRotateTransform
{
    if (transformsTableView.selectedRow == -1)
    {
        [self selectExistingTransformRowForFunction:@"rotate"];
    }

    NSInteger selectedRow = transformsTableView.selectedRow;
    
    BOOL makeNewRotateItem = NO;

    NSMutableDictionary * rotateTransformDictionary = NULL;

    NSString * degreesString = @"0";
    NSString * xString = @"0";
    NSString * yString = @"0";
    
    if (selectedRow == -1)
    {
        makeNewRotateItem = YES;
    }
    else
    {
        rotateTransformDictionary =
                (self.transformsArray)[selectedRow];
        
        NSString * selectedFunction = rotateTransformDictionary[@"function"];
        
        if ([selectedFunction isEqualToString:@"rotate"] == YES)
        {
            degreesString = rotateTransformDictionary[@"degrees"];
            xString = rotateTransformDictionary[@"x"];
            yString = rotateTransformDictionary[@"y"];
            
            if (xString == NULL)
            {
                xString = @"0";
            }
            
            if (yString == NULL)
            {
                yString = @"0";
            }
        }
        else
        {
            // current selection is not a rotate, so append a new rotate function
            makeNewRotateItem = YES;
        }
    }
    
    if (makeNewRotateItem == YES)
    {
        // no row selected, create a new item for the command
        rotateTransformDictionary =   [[NSMutableDictionary alloc] init];
        
        // the new operation is not in the array yet, so the operations which will
        // follow it are those after the selected row
        NSInteger insertionRow = [self insertionRowForFunction:@"rotate"];
        NSPoint center = [self rotationCenterForRow:insertionRow - 1];
        
        NSString * centerXString = [self allocFloatString:center.x];
        NSString * centerYString = [self allocFloatString:center.y];
        
        rotateTransformDictionary[@"function"] = @"rotate";
        rotateTransformDictionary[@"degrees"] = degreesString;
        rotateTransformDictionary[@"x"] = centerXString;
        rotateTransformDictionary[@"y"] = centerYString;
        
        xString = centerXString;
        yString = centerYString;
        
        selectedRow = insertionRow;
        
        [self.transformsArray insertObject:rotateTransformDictionary atIndex:selectedRow];

        [transformsTableView reloadData];
        
        //NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        
        //[transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
    
    [label1TextField setHidden:NO];
    label1TextField.stringValue = @"degrees";

    [value1TextField setHidden:NO];
    value1TextField.stringValue = degreesString;
    [value1Stepper setHidden:NO];
    value1Stepper.doubleValue = degreesString.doubleValue;

    [label2TextField setHidden:NO];
    label2TextField.stringValue = @"x";

    [value2TextField setHidden:NO];
    value2TextField.stringValue = xString;
    [value2Stepper setHidden:NO];
    value2Stepper.doubleValue = xString.doubleValue;

    [label3TextField setHidden:NO];
    label3TextField.stringValue = @"y";

    [value3TextField setHidden:NO];
    value3TextField.stringValue = yString;
    [value3Stepper setHidden:NO];
    value3Stepper.doubleValue = yString.doubleValue;

    [label4TextField setHidden:YES];
    label4TextField.stringValue = @"";

    [value4TextField setHidden:YES];
    value4TextField.stringValue = @"";
    [value4Stepper setHidden:YES];
    value4Stepper.doubleValue = 0;

    [label5TextField setHidden:YES];
    label5TextField.stringValue = @"";

    [value5TextField setHidden:YES];
    value5TextField.stringValue = @"";
    [value5Stepper setHidden:YES];
    value5Stepper.doubleValue = 0;

    [label6TextField setHidden:YES];
    label6TextField.stringValue = @"";

    [value6TextField setHidden:YES];
    value6TextField.stringValue = @"";
    [value6Stepper setHidden:YES];
    value6Stepper.doubleValue = 0;

    [self setNextKeyViews];

    functionButton.hidden = NO;
    functionButton.title = @"Set Rotation at Center";
    NSRect buttonFrame = functionButton.frame;
    buttonFrame.origin.y = value4TextField.frame.origin.y - 8.0f;
    functionButton.frame = buttonFrame;

    [self setTransformAttribute];

    if (makeNewRotateItem == YES)
    {
        NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        [transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
}


//==================================================================================
//	beginSkewXTransform
//==================================================================================

-(void) beginSkewXTransform
{
    if (transformsTableView.selectedRow == -1)
    {
        [self selectExistingTransformRowForFunction:@"skewX"];
    }

    NSInteger selectedRow = transformsTableView.selectedRow;
    
    BOOL makeNewSkewXItem = NO;

    NSMutableDictionary * skewXTransformDictionary = NULL;

    NSString * degreesString = @"0";
    
    if (selectedRow == -1)
    {
        makeNewSkewXItem = YES;
    }
    else
    {
        skewXTransformDictionary =
                (self.transformsArray)[selectedRow];
        
        NSString * selectedFunction = skewXTransformDictionary[@"function"];
        
        if ([selectedFunction isEqualToString:@"skewX"] == YES)
        {
            degreesString = skewXTransformDictionary[@"degrees"];
        }
        else
        {
            // current selection is not a translate, so append a new translate function
            makeNewSkewXItem = YES;
        }
    }
    
    if (makeNewSkewXItem == YES)
    {
        // no row selected, create a new item for the command
        skewXTransformDictionary =   [[NSMutableDictionary alloc] init];
        
        skewXTransformDictionary[@"function"] = @"skewX";
        skewXTransformDictionary[@"degrees"] = degreesString;
        
        selectedRow = [self insertionRowForFunction:@"skewX"];
        
        //[transformsArray addObject:skewXTransformDictionary];
        [self.transformsArray insertObject:skewXTransformDictionary atIndex:selectedRow];

        [transformsTableView reloadData];
        
        //selectedRow = [transformsArray count] - 1;
        
        //NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        
        //[transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
    
    [label1TextField setHidden:NO];
    label1TextField.stringValue = @"degrees";

    [value1TextField setHidden:NO];
    value1TextField.stringValue = degreesString;
    [value1Stepper setHidden:NO];
    value1Stepper.doubleValue = degreesString.doubleValue;

    [label2TextField setHidden:YES];
    label2TextField.stringValue = @"";

    [value2TextField setHidden:YES];
    value2TextField.stringValue = @"";
    [value2Stepper setHidden:YES];
    value2Stepper.doubleValue = 0;

    [label3TextField setHidden:YES];
    label3TextField.stringValue = @"";

    [value3TextField setHidden:YES];
    value3TextField.stringValue = @"";
    [value3Stepper setHidden:YES];
    value3Stepper.doubleValue = 0;

    [label4TextField setHidden:YES];
    label4TextField.stringValue = @"";

    [value4TextField setHidden:YES];
    value4TextField.stringValue = @"";
    [value4Stepper setHidden:YES];
    value4Stepper.doubleValue = 0;

    [label5TextField setHidden:YES];
    label5TextField.stringValue = @"";

    [value5TextField setHidden:YES];
    value5TextField.stringValue = @"";
    [value5Stepper setHidden:YES];
    value5Stepper.doubleValue = 0;

    [label6TextField setHidden:YES];
    label6TextField.stringValue = @"";

    [value6TextField setHidden:YES];
    value6TextField.stringValue = @"";
    [value6Stepper setHidden:YES];
    value6Stepper.doubleValue = 0;

    [self setNextKeyViews];

    functionButton.hidden = YES;

    [self setTransformAttribute];

    if (makeNewSkewXItem == YES)
    {
        NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        [transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
}

//==================================================================================
//	beginSkewYTransform
//==================================================================================

-(void) beginSkewYTransform
{
    if (transformsTableView.selectedRow == -1)
    {
        [self selectExistingTransformRowForFunction:@"skewY"];
    }

    NSInteger selectedRow = transformsTableView.selectedRow;
    
    BOOL makeNewSkewYItem = NO;

    NSMutableDictionary * skewYTransformDictionary = NULL;

    NSString * degreesString = @"0";
    
    if (selectedRow == -1)
    {
        makeNewSkewYItem = YES;
    }
    else
    {
        skewYTransformDictionary =
                (self.transformsArray)[selectedRow];
        
        NSString * selectedFunction = skewYTransformDictionary[@"function"];
        
        if ([selectedFunction isEqualToString:@"skewY"] == YES)
        {
            degreesString = skewYTransformDictionary[@"degrees"];
        }
        else
        {
            // current selection is not a translate, so append a new translate function
            makeNewSkewYItem = YES;
        }
    }
    
    if (makeNewSkewYItem == YES)
    {
        // no row selected, create a new item for the command
        skewYTransformDictionary =   [[NSMutableDictionary alloc] init];
        
        skewYTransformDictionary[@"function"] = @"skewY";
        skewYTransformDictionary[@"degrees"] = degreesString;
        
        selectedRow = [self insertionRowForFunction:@"skewY"];
        
        [self.transformsArray insertObject:skewYTransformDictionary atIndex:selectedRow];

        [transformsTableView reloadData];
        
        //NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        
        //[transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
    
    [label1TextField setHidden:NO];
    label1TextField.stringValue = @"degrees";

    [value1TextField setHidden:NO];
    value1TextField.stringValue = degreesString;
    [value1Stepper setHidden:NO];
    value1Stepper.doubleValue = degreesString.doubleValue;

    [label2TextField setHidden:YES];
    label2TextField.stringValue = @"";

    [value2TextField setHidden:YES];
    value2TextField.stringValue = @"";
    [value2Stepper setHidden:YES];
    value2Stepper.doubleValue = 0;

    [label3TextField setHidden:YES];
    label3TextField.stringValue = @"";

    [value3TextField setHidden:YES];
    value3TextField.stringValue = @"";
    [value3Stepper setHidden:YES];
    value3Stepper.doubleValue = 0;

    [label4TextField setHidden:YES];
    label4TextField.stringValue = @"";

    [value4TextField setHidden:YES];
    value4TextField.stringValue = @"";
    [value4Stepper setHidden:YES];
    value4Stepper.doubleValue = 0;

    [label5TextField setHidden:YES];
    label5TextField.stringValue = @"";

    [value5TextField setHidden:YES];
    value5TextField.stringValue = @"";
    [value5Stepper setHidden:YES];
    value5Stepper.doubleValue = 0;

    [label6TextField setHidden:YES];
    label6TextField.stringValue = @"";

    [value6TextField setHidden:YES];
    value6TextField.stringValue = @"";
    [value6Stepper setHidden:YES];
    value6Stepper.doubleValue = 0;

    [self setNextKeyViews];

    functionButton.hidden = YES;

    [self setTransformAttribute];

    if (makeNewSkewYItem == YES)
    {
        NSIndexSet * rowIndex = [[NSIndexSet alloc] initWithIndex:selectedRow];
        [transformsTableView selectRowIndexes:rowIndex byExtendingSelection:NO];
    }
}


//==================================================================================
//	matrix grid
//==================================================================================

// matrix(a b c d e f) stands for these rows:  a c e / b d f / 0 0 1
- (NSArray<NSArray<NSString *> *> *)matrixRows
{
    return @[@[@"m1", @"m3", @"m5"], @[@"m2", @"m4", @"m6"]];
}

- (void)makeMatrixGrid
{
    NSDictionary<NSString *, NSString *> * names = @{@"m1": @"a", @"m2": @"b", @"m3": @"c", @"m4": @"d", @"m5": @"e", @"m6": @"f"};
    NSFont * font = [NSFont systemFontOfSize:[NSFont systemFontSizeForControlSize:NSControlSizeSmall]];
    NSMutableDictionary<NSString *, NSTextField *> * fields = [NSMutableDictionary dictionary];
    NSMutableArray<NSArray<NSView *> *> * rows = [NSMutableArray array];

    for (NSArray<NSString *> * keys in self.matrixRows)
    {
        NSMutableArray<NSView *> * row = [NSMutableArray array];
        for (NSString * key in keys)
        {
            NSTextField * label = [NSTextField labelWithString:names[key]];
            label.font = font;
            NSTextField * field = [NSTextField textFieldWithString:@""];
            field.font = font;
            field.controlSize = NSControlSizeSmall;
            field.alignment = NSTextAlignmentRight;
            field.cell.scrollable = YES;
            field.cell.sendsActionOnEndEditing = YES;
            field.target = self;
            field.action = @selector(matrixFieldAction:);
            field.identifier = key;
            field.accessibilityLabel = [NSString stringWithFormat:@"Matrix value %@", names[key]];
            [field.widthAnchor constraintEqualToConstant:52].active = YES;
            fields[key] = field;
            [row addObjectsFromArray:@[label, field]];
        }
        [rows addObject:row];
    }

    NSMutableArray<NSView *> * lastRow = [NSMutableArray array];
    for (NSString * number in @[@"0", @"0", @"1"])
    {
        NSTextField * label = [NSTextField labelWithString:number];
        label.font = font;
        label.textColor = NSColor.secondaryLabelColor;
        [lastRow addObjectsFromArray:@[NSGridCell.emptyContentView, label]];
    }
    [rows addObject:lastRow];

    NSGridView * grid = [NSGridView gridViewWithViews:rows];
    grid.rowSpacing = 5;
    grid.columnSpacing = 3;
    grid.rowAlignment = NSGridRowAlignmentFirstBaseline;
    for (NSInteger column = 1; column < 6; column += 2)
    {
        [grid columnAtIndex:column].xPlacement = NSGridCellPlacementTrailing;
    }
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    grid.hidden = YES;

    NSView * box = value1TextField.superview;
    [box addSubview:grid];
    [NSLayoutConstraint activateConstraints:@[
            [grid.topAnchor constraintEqualToAnchor:box.topAnchor constant:10],
            [grid.centerXAnchor constraintEqualToAnchor:box.centerXAnchor]]];
    matrixGrid = grid;
    matrixFields = fields;

    NSArray<NSString *> * keys = [self.matrixRows valueForKeyPath:@"@unionOfArrays.self"];
    [keys enumerateObjectsUsingBlock:^(NSString * key, NSUInteger index, BOOL * stop)
    {
        fields[key].nextKeyView = fields[keys[(index + 1) % keys.count]];
    }];
}

// The selected matrix. If nothing is selected, the first one, so that it shows without a click.
- (NSInteger)matrixRow
{
    NSInteger selectedRow = transformsTableView.selectedRow;
    for (NSUInteger row = 0; row < self.transformsArray.count; row++)
    {
        if ((selectedRow == -1 || selectedRow == (NSInteger)row) &&
                [(self.transformsArray)[row][@"function"] isEqualToString:@"matrix"])
        {
            return row;
        }
    }
    return -1;
}

- (void)updateMatrixGrid
{
    NSInteger row = self.matrixRow;
    matrixGrid.hidden = (row == -1);
    if (row == -1)
    {
        return;
    }

    for (NSView * view in value1TextField.superview.subviews)
    {
        view.hidden = (view != matrixGrid);     // the fields of the other operations
    }
    NSDictionary * matrixDictionary = (self.transformsArray)[row];
    for (NSString * key in matrixFields)
    {
        matrixFields[key].stringValue = matrixDictionary[key];
        matrixFields[key].toolTip = matrixDictionary[key];      // long numbers do not fit
    }
    transformsTableView.nextKeyView = matrixFields[@"m1"];
}

- (IBAction)matrixFieldAction:(NSTextField *)sender
{
    NSInteger row = self.matrixRow;
    if (row == -1)
    {
        return;
    }
    NSMutableDictionary * matrixDictionary = (self.transformsArray)[row];
    NSArray<NSString *> * numbers = [self numbersInString:sender.stringValue];
    if (numbers.count != 1)
    {
        NSBeep();
        sender.stringValue = matrixDictionary[sender.identifier];
        return;
    }
    sender.stringValue = numbers.firstObject;
    if ([numbers.firstObject isEqualToString:matrixDictionary[sender.identifier]] == NO)
    {
        matrixDictionary[sender.identifier] = numbers.firstObject;
        sender.toolTip = numbers.firstObject;
        [self setTransformAttribute];
        [transformsTableView reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:row]
                columnIndexes:[NSIndexSet indexSetWithIndex:0]];
    }
}

//==================================================================================
//	parentMatrixForDOMElement:
//==================================================================================

// transform from the coordinates of the element's parent to page coordinates
- (CGAffineTransform)parentMatrixForDOMElement:(DOMElement *)domElement
{
    CGAffineTransform matrix = TransformDragIdentity();

    [domElement.parentElement getMacSVGCTM:&matrix];

    return matrix;
}

//==================================================================================
//	selectionBoundsForTargetElement
//==================================================================================

// the rectangle on which the selection handles are drawn, in the element's coordinates
- (NSRect)selectionBoundsForTargetElement
{
    DOMElement * element = self.pluginTargetDOMElement;

    NSRect bounds = [self.webKitInterface bBoxForDOMElement:element];

    if ([element.nodeName isEqualToString:@"use"] == YES)
    {
        bounds.origin.x += [element getAttribute:@"x"].floatValue;
        bounds.origin.y += [element getAttribute:@"y"].floatValue;
    }
    else if ([element.nodeName isEqualToString:@"foreignObject"] == YES)
    {
        bounds = NSMakeRect([element getAttribute:@"x"].floatValue, [element getAttribute:@"y"].floatValue,
                [element getAttribute:@"width"].floatValue, [element getAttribute:@"height"].floatValue);
    }

    return bounds;
}

//==================================================================================
//	insertionRowForFunction:
//==================================================================================

// Where a new operation goes, so that the list reads translate, rotate, skew, scale whatever
// order the tools are used in: before the first operation that belongs after it. A new
// operation has no effect yet, so it can go anywhere without moving the element.
- (NSInteger)insertionRowForFunction:(NSString *)function
{
    NSDictionary * ranks = @{@"translate": @1, @"rotate": @2, @"skewX": @3, @"skewY": @3, @"scale": @4};
    NSInteger rank = [ranks[function] integerValue];

    for (NSUInteger row = 0; row < self.transformsArray.count; row++)
    {
        // a matrix has no rank, so it does not affect the position
        if ([ranks[(self.transformsArray)[row][@"function"]] integerValue] > rank)
        {
            return row;
        }
    }

    return self.transformsArray.count;
}

//==================================================================================
//	rotationCenterForRow:
//==================================================================================

// center of the element, in the coordinates used by the rotate operation at this row
- (NSPoint)rotationCenterForRow:(NSInteger)row
{
    NSRect bounds = [self selectionBoundsForTargetElement];

    CGAffineTransform followingMatrix = TransformDragMatrixForRange(self.transformsArray,
            row + 1, self.transformsArray.count);

    return CGPointApplyAffineTransform(CGPointMake(NSMidX(bounds), NSMidY(bounds)), followingMatrix);
}

//==================================================================================
//	beginTransformDrag
//==================================================================================

// record the state at mouse down, which stays fixed during the drag
- (void)beginTransformDrag
{
    transformDragActive = NO;
    draggingRotationCenter = NO;

    NSInteger row = transformsTableView.selectedRow;

    if ((row < 0) || (row >= self.transformsArray.count))
    {
        return;
    }

    NSDictionary * transformDictionary = (self.transformsArray)[row];
    NSString * function = transformDictionary[@"function"];

    NSDictionary * modeFunctions = @{@(transformToolModeTranslate): @"translate",
            @(transformToolModeScale): @"scale", @(transformToolModeRotate): @"rotate",
            @(transformToolModeSkewX): @"skewX", @(transformToolModeSkewY): @"skewY"};

    if ([function isEqualToString:modeFunctions[@(currentTransformToolMode)]] == NO)
    {
        return;
    }

    // only translate can be dragged without a selection handle
    if ((selectionHandleClicked == NO) && (currentTransformToolMode != transformToolModeTranslate))
    {
        return;
    }

    CGAffineTransform precedingMatrix = TransformDragMatrixForRange(self.transformsArray, 0, row);
    CGAffineTransform operationToPage = TransformDragConcat(precedingMatrix,
            [self parentMatrixForDOMElement:self.pluginTargetDOMElement]);

    if (TransformDragCanInvert(operationToPage) == NO)
    {
        return;
    }

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];

    dragRow = row;
    dragStartDictionary = [transformDictionary copy];
    dragPageToOperation = TransformDragInvert(operationToPage);
    dragStartPoint = CGPointApplyAffineTransform([domMouseEventsController clickMousePagePoint],
            dragPageToOperation);

    NSRect bounds = [self selectionBoundsForTargetElement];
    CGPoint handlePoint = CGPointMake(NSMidX(bounds), NSMidY(bounds));

    NSString * orientation = handle_orientation.lowercaseString;

    if ([orientation hasSuffix:@"left"] == YES) handlePoint.x = NSMinX(bounds);
    if ([orientation hasSuffix:@"right"] == YES) handlePoint.x = NSMaxX(bounds);
    if ([orientation hasPrefix:@"top"] == YES) handlePoint.y = NSMinY(bounds);
    if ([orientation hasPrefix:@"bottom"] == YES) handlePoint.y = NSMaxY(bounds);

    CGAffineTransform followingMatrix = TransformDragMatrixForRange(self.transformsArray,
            row + 1, self.transformsArray.count);
    dragHandlePoint = CGPointApplyAffineTransform(handlePoint, followingMatrix);

    // the top and bottom handles change only the y scale, left and right only the x scale
    dragChangesX = !([orientation isEqualToString:@"top"] || [orientation isEqualToString:@"bottom"]);
    dragChangesY = !([orientation isEqualToString:@"left"] || [orientation isEqualToString:@"right"]);

    DOMElement * clickTarget = (DOMElement *)[domMouseEventsController clickTarget];

    if ([[clickTarget getAttribute:@"_macsvg_handle_name"] isEqualToString:@"_macsvg_center_of_rotation"] == YES)
    {
        draggingRotationCenter = YES;
    }
    else if (selectionHandleClicked == YES)
    {
        // other plug-in handles are not draggable
        if ([[clickTarget getAttribute:@"_macsvg_handle_orientation"] isEqualToString:@"plugin"] == YES)
        {
            return;
        }
    }

    transformDragActive = YES;
}

//==================================================================================
//	handleTransformDrag
//==================================================================================

- (void)handleTransformDrag
{
    if ((transformDragActive == NO) || (dragRow != transformsTableView.selectedRow))
    {
        return;
    }

    if ((self.validElementsForTransformDictionary)[self.pluginTargetDOMElement.nodeName] == NULL)
    {
        return;
    }

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];

    CGPoint point = CGPointApplyAffineTransform([domMouseEventsController currentMousePagePoint],
            dragPageToOperation);

    NSMutableDictionary * transformDictionary = (self.transformsArray)[dragRow];

    if (draggingRotationCenter == YES)
    {
        float centerX = TransformDragValue(dragStartDictionary, @"x", 0) + point.x - dragStartPoint.x;
        float centerY = TransformDragValue(dragStartDictionary, @"y", 0) + point.y - dragStartPoint.y;

        NSString * xString = [self allocFloatString:centerX];
        NSString * yString = [self allocFloatString:centerY];

        transformDictionary[@"x"] = xString;
        transformDictionary[@"y"] = yString;

        value2TextField.stringValue = xString;
        value3TextField.stringValue = yString;

        [self setTransformAttribute];
    }
    else
    {
        NSDictionary * newValues = TransformDragSolve(dragStartDictionary, dragHandlePoint,
                dragChangesX, dragChangesY, dragStartPoint, point);

        if (newValues.count > 0)
        {
            for (NSString * key in newValues)
            {
                transformDictionary[key] = [self allocFloatString:[newValues[key] floatValue]];
            }

            if (newValues[@"degrees"] != NULL)
            {
                value1TextField.stringValue = transformDictionary[@"degrees"];
            }
            else
            {
                if (newValues[@"x"] != NULL) value1TextField.stringValue = transformDictionary[@"x"];
                if (newValues[@"y"] != NULL) value2TextField.stringValue = transformDictionary[@"y"];
                scaleProportion = NSMakePoint(value1TextField.doubleValue, value2TextField.doubleValue);
            }

            [self setTransformAttribute];
        }
    }
}

//==================================================================================
//	updateAnimateTransformCenterFromX:y:toXString:yString:
//==================================================================================

- (void)updateAnimateTransformCenterFromX:(float)oldCenterOfRotationX y:(float)oldCenterOfRotationY
        toXString:(NSString *)xString yString:(NSString *)yString
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    NSXMLElement * targetElement = [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];

        // If the selected element (rect, circle, etc.) contains a animateTransform child with type=rotate and matching center-of-rotation,
        // update the animateTransform values to use the new center-of-rotation.

        for (NSXMLNode * aChildNode in targetElement.children)
        {
            if (aChildNode.kind == NSXMLElementKind)
            {
                NSXMLElement * aChildElement = (NSXMLElement *)aChildNode;
                NSString * elementName = aChildElement.name;
                if ([elementName isEqualToString:@"animateTransform"] == YES)
                {
                    NSXMLElement * animateTransformElement = aChildElement;
                    NSXMLNode * typeAttributeNode = [animateTransformElement attributeForName:@"type"];
                    if (typeAttributeNode != NULL)
                    {
                        NSString * typeAttributeString = typeAttributeNode.stringValue;
                        if ([typeAttributeString isEqualToString:@"rotate"] == YES)
                        {
                            NSXMLNode * valuesAttributeNode = [animateTransformElement attributeForName:@"values"];
                            if (valuesAttributeNode != NULL)
                            {
                                NSString * valuesAttributeString = valuesAttributeNode.stringValue;

                                NSMutableArray * valueRowsArray = [[valuesAttributeString componentsSeparatedByString:@";"] mutableCopy];
                                
                                NSMutableString * newValuesString = [NSMutableString string];
                                BOOL centerFound = NO;
                                
                                for (NSString * aValuesRowString in valueRowsArray)
                                {
                                    NSString * aValuesString = aValuesRowString;
                                
                                    NSCharacterSet * whitespaceSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];
                                    NSString * trimmedValuesString = [aValuesString stringByTrimmingCharactersInSet:whitespaceSet];

                                    NSInteger aValuesStringLength = trimmedValuesString.length;
                                
                                    if (aValuesStringLength > 0)
                                    {
                                        NSMutableString * filteredValuesString = [NSMutableString string];
                                        
                                        unichar prevChar = ' ';
                                        
                                        for (NSInteger i = 0; i < aValuesStringLength; i++)
                                        {
                                            unichar aChar = [trimmedValuesString characterAtIndex:i];
                                            NSString * aCharString = [NSString stringWithFormat:@"%C", aChar];
                                            
                                            if (aChar == ' ')
                                            {
                                                if (prevChar != ' ')
                                                {
                                                    [filteredValuesString appendString:aCharString];
                                                }
                                            }
                                            else
                                            {
                                                [filteredValuesString appendString:aCharString];
                                            }
                                            
                                            prevChar = aChar;
                                        }
                                    
                                        NSArray * valueItemsArray = [filteredValuesString componentsSeparatedByString:@" "];
                                        
                                        if (valueItemsArray.count == 3)
                                        {
                                            NSString * degreesString = [valueItemsArray objectAtIndex:0];
                                            NSString * centerOfRotationXString = [valueItemsArray objectAtIndex:1];
                                            NSString * centerOfRotationYString = [valueItemsArray objectAtIndex:2];
                                            
                                            float centerOfRotationX = centerOfRotationXString.floatValue;
                                            float centerOfRotationY = centerOfRotationYString.floatValue;
                                            
                                            if (centerOfRotationX == oldCenterOfRotationX)
                                            {
                                                if (centerOfRotationY == oldCenterOfRotationY)
                                                {
                                                    aValuesString = [NSString stringWithFormat:@"%@ %@ %@", degreesString, xString, yString];
                                                    centerFound = YES;
                                                }
                                            }
                                        }
                                        
                                        if (newValuesString.length > 0)
                                        {
                                            [newValuesString appendString:@" "];
                                        }
                                        
                                        [newValuesString appendString:aValuesString];
                                        [newValuesString appendString:@";"];
                                    }
                                }
                                
                                if (centerFound == YES)
                                {
                                    [self.macSVGPluginCallbacks setAttribute:@"values" value:newValuesString
                                            ofElement:animateTransformElement actionName:@"Transform" gesture:dragGesture];
                                }
                                
                                break;
                            }
                        }
                    }
                }
            }
        }
}

//==================================================================================
//	calculateViewingScale
//==================================================================================

-(void)calculateViewingScale
{
    domElementCurrentScale = 1.0f;
    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length > 0)
    {
        DOMNode * svgElementNode = [svgElementsList item:0];
        DOMElement * svgElement = (DOMElement *)svgElementNode;
        domElementCurrentScale = [self.webKitInterface currentScaleForSvgElement:svgElementNode];
        
        NSString * viewBoxAttribute = [svgElement getAttribute:@"viewBox"];
        
        if (viewBoxAttribute != NULL)
        {
            NSArray * viewBoxValuesArray = [viewBoxAttribute componentsSeparatedByString:@" "];

            float viewBoxMinX = 0;
            float viewBoxMinY = 0;
            float viewBoxWidth = 0;
            float viewBoxHeight = 0;
            
            BOOL viewBoxValuesSet = NO;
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
                
                if (viewBoxWidth > 0)
                {
                    if (viewBoxHeight > 0)
                    {
                        viewBoxValuesSet = YES;
                    }
                }
            }
            
            if (viewBoxValuesSet == YES)
            {
                NSString * widthAttribute = [svgElement getAttribute:@"width"];
                
                if (widthAttribute != NULL)
                {
                    NSString * heightAttribute = [svgElement getAttribute:@"height"];
                    if (heightAttribute != NULL)
                    {
                        float width = widthAttribute.floatValue;
                        float height = heightAttribute.floatValue;
                        
                        if ((width > 0) && (height > 0))
                        {
                            float widthScale = width / viewBoxWidth;
                            float heightScale = height / viewBoxHeight;
                            
                            if (widthScale == heightScale)
                            {
                                domElementCurrentScale = widthScale;
                            }
                        }
                    }
                }
            }
        }
    }
}

//==================================================================================
//	handleMouseDownEvent:
//==================================================================================

-(void) handleMouseDownEvent:(DOMEvent *)event
{
    [self refreshTargetDOMElement];

    [self calculateViewingScale];

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];
    
    // for selecting elements or to initiate dragging for element creation
    [domMouseEventsController setMouseMode:MOUSE_DRAGGING];
    
    DOMElement * eventTargetElement = event.target;     // will be a handle in the web view if the event is intended for this plugin

    [event preventDefault];
    [event stopPropagation];
        
    selectionHandleClicked = NO;
    handle_orientation = NULL;
    NSString * classAttribute = [eventTargetElement getAttribute:@"class"];
    if ([classAttribute isEqualToString:@"_macsvg_selectionHandle"] == YES)
    {
        selectionHandleClicked = YES;
        handle_orientation = NULL;
        NSString * newHandleOrientation = [eventTargetElement getAttribute:@"_macsvg_handle_orientation"];
        
        if ([newHandleOrientation isEqualToString:@"top"] == YES)
        {
            handle_orientation = @"top";
        }
        else if ([newHandleOrientation isEqualToString:@"left"] == YES)
        {
            handle_orientation = @"left";
        }
        else if ([newHandleOrientation isEqualToString:@"bottom"] == YES)
        {
            handle_orientation = @"bottom";
        }
        else if ([newHandleOrientation isEqualToString:@"right"] == YES)
        {
            handle_orientation = @"right";
        }
        else if ([newHandleOrientation isEqualToString:@"topLeft"] == YES)
        {
            handle_orientation = @"topLeft";
        }
        else if ([newHandleOrientation isEqualToString:@"topRight"] == YES)
        {
            handle_orientation = @"topRight";
        }
        else if ([newHandleOrientation isEqualToString:@"bottomLeft"] == YES)
        {
            handle_orientation = @"bottomLeft";
        }
        else if ([newHandleOrientation isEqualToString:@"bottomRight"] == YES)
        {
            handle_orientation = @"bottomRight";
        }
        
        //NSLog(@"handleMouseDownEvent - handle_orientation=%@", handle_orientation);
    }
    
    // everything until the mouse button is released is one Undo step
    dragGesture = [[NSObject alloc] init];

    switch (currentTransformToolMode) 
    {
        case transformToolModeNone:
            break;
        case transformToolModeTranslate:
        {
            [self beginTranslateTransform];
            break;
        }
        case transformToolModeScale:
        {
            if (selectionHandleClicked == YES)
            {
                [self beginScaleTransform];
            }
            break;
        }
        case transformToolModeRotate:
        {
            if (selectionHandleClicked == YES)
            {
                [self beginRotateTransform];
            }
            break;
        }
        case transformToolModeSkewX:
        {
            if (selectionHandleClicked == YES)
            {
                [self beginSkewXTransform];
            }
            break;
        }
        case transformToolModeSkewY:
        {
            if (selectionHandleClicked == YES)
            {
                [self beginSkewYTransform];
            }
            break;
        }
        default:
        break;
    }

    [self beginTransformDrag];

    [self.macSVGPluginCallbacks updateDOMSelectionRectsAndHandles];
}

//==================================================================================
//	handleMouseMoveEvent:
//==================================================================================

-(void) handleMouseMoveEvent:(DOMEvent *)event
{
    // handle dragging events

    [event preventDefault];
    [event stopPropagation];

    [self handleTransformDrag];
}

//==================================================================================
//	handleMouseUpEvent:
//==================================================================================

-(void) handleMouseUpEvent:(DOMEvent *)event
{
    switch (currentTransformToolMode) 
    {
        case transformToolModeTranslate:
        case transformToolModeRotate:
        case transformToolModeScale:
        case transformToolModeSkewX:
        case transformToolModeSkewY:
        {
            break;
        }
        default:
        {
            break;
        }
    }

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];
    
    // for selecting elements or to initiate dragging for element creation

    if ([domMouseEventsController mouseMode] == MOUSE_DRAGGING)
    {
        [domMouseEventsController setMouseMode:MOUSE_DISENGAGED];
    }

    [event preventDefault];
    [event stopPropagation];
        
    if ((transformDragActive == YES) && (draggingRotationCenter == YES) && (dragRow < self.transformsArray.count))
    {
        // Not during the drag, because a change to an animation can load the page again
        NSDictionary * transformDictionary = (self.transformsArray)[dragRow];
        [self updateAnimateTransformCenterFromX:TransformDragValue(dragStartDictionary, @"x", 0)
                y:TransformDragValue(dragStartDictionary, @"y", 0)
                toXString:transformDictionary[@"x"] yString:transformDictionary[@"y"]];
    }
        
    selectionHandleClicked = NO;
    handle_orientation = NULL;
    transformDragActive = NO;
    dragGesture = NULL;
}

//==================================================================================
//	handlePluginEvent
//==================================================================================

-(void) handlePluginEvent:(DOMEvent *)event
{
    // Our callback from WebKit
    NSString * eventType = event.type;
    
    DOMNode * targetNode = self.pluginTargetDOMElement;
    
    DOMElement * targetElement = (DOMElement *)targetNode;
    NSString * tagName = targetElement.tagName;
    #pragma unused(tagName)

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];
    NSInteger mouseMode = [domMouseEventsController mouseMode];

    if ([eventType isEqualToString:@"dblclick"] == YES) // use mouseUp instead
    {
        //
    }
    else if ([eventType isEqualToString:@"mousedown"] == YES)
    {
        [self handleMouseDownEvent:event];
    }
    else if ([eventType isEqualToString:@"mousemove"] == YES)
    {
        if (mouseMode == MOUSE_DRAGGING)
        {
            [self handleMouseMoveEvent:event];
        }
    }
    else if ([eventType isEqualToString:@"mouseup"] == YES)
    {
        [self handleMouseUpEvent:event];
    }
    else if ([eventType isEqualToString:@"focus"] == YES)
    {
        //
    }
    else if ([eventType isEqualToString:@"blur"] == YES)
    {
        //
    }
    else if ([eventType isEqualToString:@"keydown"] == YES)
    {
        //
    }
    else if ([eventType isEqualToString:@"keypress"] == YES)
    {
        //
    }
    else if ([eventType isEqualToString:@"keyup"] == YES)
    {   //
    }
}

//==================================================================================
//	parseTransformAttribute
//==================================================================================

- (void)parseTransformAttribute:(NSString *)transformAttribute
{
    NSArray * transformComponentsArray = [transformAttribute componentsSeparatedByString:@")"];
    if (transformComponentsArray.count > 0)
    {
        for (NSString * aTransform in transformComponentsArray)
        {
            NSArray * aTransformComponentsArray = [aTransform componentsSeparatedByString:@"("];
            if (aTransformComponentsArray.count == 2)
            {
                NSCharacterSet * whitespaceCharacterSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];

                NSString * untrimmedCommandString = aTransformComponentsArray[0];
                NSMutableCharacterSet * separatorCharacterSet = [whitespaceCharacterSet mutableCopy];
                [separatorCharacterSet addCharactersInString:@","];
                NSString * commandString = [untrimmedCommandString 
                        stringByTrimmingCharactersInSet:separatorCharacterSet];

                BOOL validCommand = NO;
                //NSUInteger expectedParameters = 0;
                
                if ([commandString isEqualToString:@"translate"] == YES)
                {
                    validCommand = YES;
                }
                else if ([commandString isEqualToString:@"scale"] == YES)
                {
                    validCommand = YES;
                }
                else if ([commandString isEqualToString:@"rotate"] == YES)
                {
                    validCommand = YES;
                }
                else if ([commandString isEqualToString:@"matrix"] == YES)
                {
                    validCommand = YES;
                }
                else if ([commandString isEqualToString:@"skewX"] == YES)
                {
                    validCommand = YES;
                }
                else if ([commandString isEqualToString:@"skewY"] == YES)
                {
                    validCommand = YES;
                }
                
                if (validCommand == YES)
                {
                    NSMutableArray * valuesArray = [[self numbersInString:aTransformComponentsArray[1]] mutableCopy];
                    
                    if (([commandString isEqualToString:@"translate"] == YES) && (valuesArray.count == 1))
                    {
                        [valuesArray addObject:@"0"];
                    }
                    
                    //NSLog(@"Found transform command %@ values:\n%@", commandString, valuesArray);
                    
                    NSMutableDictionary * transformDictionary = [[NSMutableDictionary alloc] init];
                    
                    NSString * functionString = [[NSString alloc] initWithString:commandString];
                    transformDictionary[@"function"] = functionString;
                    
                    NSUInteger valuesCount = valuesArray.count;
                    BOOL validValues = NO;
                    
                    if ([commandString isEqualToString:@"translate"] == YES)
                    {
                        if (valuesCount == 2)
                        {
                            validValues = YES;
                            NSString * xString = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"x"] = xString;
                            
                            NSString * yString = [[NSString alloc] initWithString:valuesArray[1]];
                            transformDictionary[@"y"] = yString;
                        }
                    }
                    else if ([commandString isEqualToString:@"scale"] == YES)
                    {
                        if (valuesCount == 1)
                        {
                            validValues = YES;
                            NSString * xString = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"x"] = xString;
                        }
                        else if (valuesCount == 2)
                        {
                            validValues = YES;
                            NSString * xString = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"x"] = xString;
                            
                            NSString * yString = [[NSString alloc] initWithString:valuesArray[1]];
                            transformDictionary[@"y"] = yString;
                        }
                    }
                    else if ([commandString isEqualToString:@"rotate"] == YES)
                    {
                        if (valuesCount == 1)
                        {
                            validValues = YES;
                            NSString * degreesString = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"degrees"] = degreesString;
                        }
                        else if (valuesCount == 3)
                        {
                            validValues = YES;
                            NSString * degreesString = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"degrees"] = degreesString;

                            NSString * xString = [[NSString alloc] initWithString:valuesArray[1]];
                            transformDictionary[@"x"] = xString;
                            
                            NSString * yString = [[NSString alloc] initWithString:valuesArray[2]];
                            transformDictionary[@"y"] = yString;
                        }
                    }
                    else if ([commandString isEqualToString:@"matrix"] == YES)
                    {
                        if (valuesCount == 6)
                        {
                            validValues = YES;
                            NSString * m1String = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"m1"] = m1String;

                            NSString * m2String = [[NSString alloc] initWithString:valuesArray[1]];
                            transformDictionary[@"m2"] = m2String;

                            NSString * m3String = [[NSString alloc] initWithString:valuesArray[2]];
                            transformDictionary[@"m3"] = m3String;

                            NSString * m4String = [[NSString alloc] initWithString:valuesArray[3]];
                            transformDictionary[@"m4"] = m4String;

                            NSString * m5String = [[NSString alloc] initWithString:valuesArray[4]];
                            transformDictionary[@"m5"] = m5String;

                            NSString * m6String = [[NSString alloc] initWithString:valuesArray[5]];
                            transformDictionary[@"m6"] = m6String;
                        }
                    }
                    else if ([commandString isEqualToString:@"skewX"] == YES)
                    {
                        if (valuesCount == 1)
                        {
                            validValues = YES;
                            NSString * xString = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"degrees"] = xString;
                        }
                    }
                    else if ([commandString isEqualToString:@"skewY"] == YES)
                    {
                        if (valuesCount == 1)
                        {
                            validValues = YES;
                            NSString * yString = [[NSString alloc] initWithString:valuesArray[0]];
                            transformDictionary[@"degrees"] = yString;
                        }
                    }
                    
                    if (validValues == YES)
                    {
                        [self.transformsArray addObject:transformDictionary];
                    }
                }
            }
        }
    }
}

//==================================================================================
//	buildTransformsArrayForElement
//==================================================================================

- (void)buildTransformsArrayForElement
{
    [self.transformsArray removeAllObjects];

    if (self.pluginTargetXMLElement != NULL)
    {
        NSXMLNode * transformAttributeNode = [self.pluginTargetXMLElement attributeForName:@"transform"];
        
        if (transformAttributeNode != NULL)
        {
            NSString * transformAttribute = transformAttributeNode.stringValue;
            
            [self parseTransformAttribute:transformAttribute];
        }
    }
    
    [transformsTableView reloadData];
}

//==================================================================================
//	beginEditForXMLElement:domElement:attributeName:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
        attributeName:(NSString *)newAttributeName existingValue:(NSString *)existingValue
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement attributeName:newAttributeName
            existingValue:existingValue];
    
    translateToolButton.state = NSControlStateValueOff;
    scaleToolButton.state = NSControlStateValueOff;
    rotateToolButton.state = NSControlStateValueOff;
    skewXToolButton.state = NSControlStateValueOff;
    skewYToolButton.state = NSControlStateValueOff;

    [self.transformsArray removeAllObjects];

    [label1TextField setHidden:YES];
    label1TextField.stringValue = @"";

    [value1TextField setHidden:YES];
    value1TextField.stringValue = @"";
    [value1Stepper setHidden:YES];
    value1Stepper.floatValue = 0;
    
    [label2TextField setHidden:YES];
    label2TextField.stringValue = @"";

    [value2TextField setHidden:YES];
    value2TextField.stringValue = @"";
    [value2Stepper setHidden:YES];
    value2Stepper.floatValue = 0;

    [label3TextField setHidden:YES];
    label3TextField.stringValue = @"";

    [value3TextField setHidden:YES];
    value3TextField.stringValue = @"";
    [value3Stepper setHidden:YES];
    value3Stepper.floatValue = 0;

    [label4TextField setHidden:YES];
    label4TextField.stringValue = @"";

    [value4TextField setHidden:YES];
    value4TextField.stringValue = @"";
    [value4Stepper setHidden:YES];
    value4Stepper.floatValue = 0;

    [label5TextField setHidden:YES];
    label5TextField.stringValue = @"";

    [value5TextField setHidden:YES];
    value5TextField.stringValue = @"";
    [value5Stepper setHidden:YES];
    value5Stepper.floatValue = 0;

    [label6TextField setHidden:YES];
    label6TextField.stringValue = @"";

    [value6TextField setHidden:YES];
    value6TextField.stringValue = @"";
    [value6Stepper setHidden:YES];
    value6Stepper.floatValue = 0;

    functionButton.hidden = YES;
    [self showProportionalScale:NO];
    scaleProportion = NSZeroPoint;

    //[transformsTableView deselectAll:self];

    [self buildTransformsArrayForElement];
    [self updateMatrixGrid];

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
            
    return result;
}

//==================================================================================
//	attributesDidChange
//==================================================================================

// Undo, the attributes table or another editor may have changed the transform
- (void)attributesDidChange
{
    if (settingAttribute == NO)
    {
        [self beginEditForXMLElement:self.pluginTargetXMLElement domElement:self.pluginTargetDOMElement
                attributeName:@"transform" existingValue:@""];
    }
}

//==================================================================================
//	copyTextFieldValuesToTransformDictionary:
//==================================================================================

- (void)copyTextFieldValuesToTransformDictionary:(NSMutableDictionary *)transformDictionary
{
    NSString * value1String = value1TextField.stringValue;
    NSString * value2String = value2TextField.stringValue;
    NSString * value3String = value3TextField.stringValue;
    NSString * value4String = value4TextField.stringValue;
    NSString * value5String = value5TextField.stringValue;
    NSString * value6String = value6TextField.stringValue;
    
    NSString * function = transformDictionary[@"function"];
    
    if ([function isEqualToString:@"translate"] == YES)
    {
        NSString * xString = [[NSString alloc] initWithString:value1String];
        transformDictionary[@"x"] = xString;
        
        NSString * yString = [[NSString alloc] initWithString:value2String];
        transformDictionary[@"y"] = yString;
    }
    else if ([function isEqualToString:@"scale"] == YES)
    {
        NSString * xString = [[NSString alloc] initWithString:value1String];
        transformDictionary[@"x"] = xString;
        
        NSString * yString = [[NSString alloc] initWithString:value2String];
        transformDictionary[@"y"] = yString;
    }
    else if ([function isEqualToString:@"rotate"] == YES)
    {
        NSString * degreesString = [[NSString alloc] initWithString:value1String];
        transformDictionary[@"degrees"] = degreesString;
        
        NSString * xString = [[NSString alloc] initWithString:value2String];
        transformDictionary[@"x"] = xString;
        
        NSString * yString = [[NSString alloc] initWithString:value3String];
        transformDictionary[@"y"] = yString;
    }
    else if ([function isEqualToString:@"skewX"] == YES)
    {
        NSString * degreesString = [[NSString alloc] initWithString:value1String];
        transformDictionary[@"degrees"] = degreesString;
    }
    else if ([function isEqualToString:@"skewY"] == YES)
    {
        NSString * degreesString = [[NSString alloc] initWithString:value1String];
        transformDictionary[@"degrees"] = degreesString;
    }
    else if ([function isEqualToString:@"matrix"] == YES)
    {
        NSString * m1String = [[NSString alloc] initWithString:value1String];
        transformDictionary[@"m1"] = m1String;

        NSString * m2String = [[NSString alloc] initWithString:value2String];
        transformDictionary[@"m2"] = m2String;

        NSString * m3String = [[NSString alloc] initWithString:value3String];
        transformDictionary[@"m3"] = m3String;

        NSString * m4String = [[NSString alloc] initWithString:value4String];
        transformDictionary[@"m4"] = m4String;

        NSString * m5String = [[NSString alloc] initWithString:value5String];
        transformDictionary[@"m5"] = m5String;

        NSString * m6String = [[NSString alloc] initWithString:value6String];
        transformDictionary[@"m6"] = m6String;
    }

    NSIndexSet * rowIndexSet = [NSIndexSet indexSetWithIndex:transformsTableView.selectedRow];

    [transformsTableView reloadData];
    
    [transformsTableView selectRowIndexes:rowIndexSet byExtendingSelection:NO];
    
    [self setTransformAttribute];
}

//==================================================================================
//	transformToolTextFieldAction
//==================================================================================

- (IBAction)transformToolTextFieldAction:(id)sender;
{
    NSInteger selectedRow = transformsTableView.selectedRow;

    // Hiding a field ends its editing, also when the list is being made again
    if ((selectedRow != -1) && (selectedRow < (NSInteger)self.transformsArray.count))
    {
        NSMutableDictionary * transformDictionary = (self.transformsArray)[selectedRow];

        [self linkScaleFieldsForTransformDictionary:transformDictionary];
        [self copyTextFieldValuesToTransformDictionary:transformDictionary];
    }    
}

//==================================================================================
//    transformToolStepperAction
//==================================================================================
- (IBAction)transformToolStepperAction:(id)sender;
{
    [self transformToolTextFieldAction:self];

    /*
    NSInteger selectedRow = transformsTableView.selectedRow;

    if (selectedRow != -1)
    {
        NSTextField * selectedTextField = NULL;
        
        if (sender == value1Stepper)
        {
            selectedTextField = value1TextField;
        }
        else if (sender == value2Stepper)
        {
            selectedTextField = value2TextField;
        }
        else if (sender == value3Stepper)
        {
            selectedTextField = value3TextField;
        }
        else if (sender == value4Stepper)
        {
            selectedTextField = value4TextField;
        }
        else if (sender == value5Stepper)
        {
            selectedTextField = value5TextField;
        }
        else if (sender == value6Stepper)
        {
            selectedTextField = value6TextField;
        }
        
        if (selectedTextField != NULL)
        {
            NSString * oldValue = selectedTextField.stringValue;
            
            float oldValueFloat = oldValue.floatValue;
            float newValueFloat =

            NSStepper * aStepper = sender;
            if (aStepper)

        
            NSMutableDictionary * transformDictionary = (self.transformsArray)[selectedRow];

            [self copyTextFieldValuesToTransformDictionary:transformDictionary];
        }
    }
    */
}

//==================================================================================
//	tableViewSelectionDidChange:
//==================================================================================

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
    //NSLog(@"TransformAttributeEditor - tableViewSelectionDidChange");

	id aTableView = aNotification.object;
	if ((aTableView == transformsTableView) && (selectingExistingRow == NO))
	{
        NSUInteger rowCount = transformsTableView.numberOfRows;
        #pragma unused(rowCount)
        NSUInteger transformsArrayCount = (self.transformsArray).count;
        #pragma unused(transformsArrayCount)
    
        NSInteger selectedRow = transformsTableView.selectedRow;
        
        if (selectedRow != -1)
        {
            NSMutableDictionary * selectedTransformDictionary =
                    (self.transformsArray)[selectedRow];
            
            NSString * selectedFunction = selectedTransformDictionary[@"function"];
            
            if ([selectedFunction isEqualToString:@"translate"] == YES)
            {
                [self selectToolButton:translateToolButton];
            }
            else if ([selectedFunction isEqualToString:@"scale"] == YES)
            {
                [self selectToolButton:scaleToolButton];
            }
            else if ([selectedFunction isEqualToString:@"rotate"] == YES)
            {
                [self selectToolButton:rotateToolButton];
            }
            else if ([selectedFunction isEqualToString:@"skewX"] == YES)
            {
                [self selectToolButton:skewXToolButton];
            }
            else if ([selectedFunction isEqualToString:@"skewY"] == YES)
            {
                [self selectToolButton:skewYToolButton];
            }
            else if ([selectedFunction isEqualToString:@"matrix"] == YES)
            {
                // There is no tool for a matrix, only its numbers
                currentTransformToolMode = transformToolModeMatrix;
                translateToolButton.state = NSControlStateValueOff;
                scaleToolButton.state = NSControlStateValueOff;
                rotateToolButton.state = NSControlStateValueOff;
                skewXToolButton.state = NSControlStateValueOff;
                skewYToolButton.state = NSControlStateValueOff;
                
                [self updateMatrixGrid];
                [self setTransformAttribute];
                [self.macSVGPluginCallbacks updateDOMSelectionRectsAndHandles];
                
                [self notifyHostOfTransformToolMode];
            }

            [self.macSVGDocument beginPluginEditorToolMode];
        }
	}
}


//==================================================================================
//	selectExistingTransformRowForFunction:
//==================================================================================

// Selects the first transform of this kind, so that the tools edit it instead of adding another one.
// The selected row is left alone if it is already of this kind, or if there is none.
- (void)selectExistingTransformRowForFunction:(NSString *)function
{
    NSInteger selectedRow = transformsTableView.selectedRow;

    if ((selectedRow >= 0) && (selectedRow < self.transformsArray.count))
    {
        if ([(self.transformsArray)[selectedRow][@"function"] isEqualToString:function] == YES)
        {
            return;
        }
    }

    for (NSUInteger row = 0; row < self.transformsArray.count; row++)
    {
        if ([(self.transformsArray)[row][@"function"] isEqualToString:function] == YES)
        {
            selectingExistingRow = YES;     // the caller sets up the tool for this row
            [transformsTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
            selectingExistingRow = NO;
            return;
        }
    }
}

//==================================================================================
//	selectToolButton:
//==================================================================================

- (void)selectToolButton:(id)sender
{
    if (settingToolButton == NO)
    {
        settingToolButton = YES;

        if (sender == translateToolButton)
        {
            currentTransformToolMode = transformToolModeTranslate;
            translateToolButton.state = NSControlStateValueOn;
            scaleToolButton.state = NSControlStateValueOff;
            rotateToolButton.state = NSControlStateValueOff;
            skewXToolButton.state = NSControlStateValueOff;
            skewYToolButton.state = NSControlStateValueOff;
            
            [self beginTranslateTransform];
        }
        else if (sender == scaleToolButton)
        {
            currentTransformToolMode = transformToolModeScale;
            translateToolButton.state = NSControlStateValueOff;
            scaleToolButton.state = NSControlStateValueOn;
            rotateToolButton.state = NSControlStateValueOff;
            skewXToolButton.state = NSControlStateValueOff;
            skewYToolButton.state = NSControlStateValueOff;
            
            [self beginScaleTransform];
        }
        else if (sender == rotateToolButton)
        {
            currentTransformToolMode = transformToolModeRotate;
            translateToolButton.state = NSControlStateValueOff;
            scaleToolButton.state = NSControlStateValueOff;
            rotateToolButton.state = NSControlStateValueOn;
            skewXToolButton.state = NSControlStateValueOff;
            skewYToolButton.state = NSControlStateValueOff;

            [self beginRotateTransform];
        }
        else if (sender == skewXToolButton)
        {
            currentTransformToolMode = transformToolModeSkewX;
            translateToolButton.state = NSControlStateValueOff;
            scaleToolButton.state = NSControlStateValueOff;
            rotateToolButton.state = NSControlStateValueOff;
            skewXToolButton.state = NSControlStateValueOn;
            skewYToolButton.state = NSControlStateValueOff;
            
            [self beginSkewXTransform];
        }
        else if (sender == skewYToolButton)
        {
            currentTransformToolMode = transformToolModeSkewY;
            translateToolButton.state = NSControlStateValueOff;
            scaleToolButton.state = NSControlStateValueOff;
            rotateToolButton.state = NSControlStateValueOff;
            skewXToolButton.state = NSControlStateValueOff;
            skewYToolButton.state = NSControlStateValueOn;
            
            [self beginSkewYTransform];
        }

        [self updateMatrixGrid];
        [self.macSVGPluginCallbacks updateDOMSelectionRectsAndHandles];

        settingToolButton = NO;
        
        [self notifyHostOfTransformToolMode];
    }
}

//==================================================================================
//	notifyHostOfTransformToolMode
//==================================================================================

// tells the host app which transform mode is current, so the palette tool can show the matching icon
- (void)notifyHostOfTransformToolMode
{
    SEL modeChangedSelector = NSSelectorFromString(@"transformToolModeDidChange:");
    if ([self.macSVGDocument respondsToSelector:modeChangedSelector] == YES)
    {
        #pragma clang diagnostic push
        #pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [self.macSVGDocument performSelector:modeChangedSelector withObject:@(currentTransformToolMode)];
        #pragma clang diagnostic pop
    }
}

//==================================================================================
//	currentTransformToolModeNumber
//==================================================================================

- (NSInteger)currentTransformToolModeNumber
{
    return (NSInteger)currentTransformToolMode;
}

//==================================================================================
//	selectTransformToolMode:
//==================================================================================

// called by the host app's palette tool; 1 = translate, 2 = scale, 3 = rotate, 4 = skewX, 5 = skewY
- (void)selectTransformToolMode:(NSInteger)mode
{
    // the palette tool edits an existing transform of the chosen kind, whichever row is selected.
    // (The editor's own buttons still add one after a selected row of a different kind.)
    NSArray * modeFunctions = @[@"translate", @"scale", @"rotate", @"skewX", @"skewY"];

    if ((mode >= transformToolModeTranslate) && (mode <= transformToolModeSkewY))
    {
        [self selectExistingTransformRowForFunction:modeFunctions[mode - transformToolModeTranslate]];
    }

    switch (mode)
    {
        case transformToolModeTranslate:
            [self selectToolButton:translateToolButton];
            break;
        case transformToolModeScale:
            [self selectToolButton:scaleToolButton];
            break;
        case transformToolModeRotate:
            [self selectToolButton:rotateToolButton];
            break;
        case transformToolModeSkewX:
            [self selectToolButton:skewXToolButton];
            break;
        case transformToolModeSkewY:
            [self selectToolButton:skewYToolButton];
            break;
        default:
            break;
    }
}

//==================================================================================
//	transformToolButtonAction:
//==================================================================================

- (IBAction)transformToolButtonAction:(id)sender
{
    [self selectToolButton:sender];
    
    //[transformsTableView reloadData];
    
    [self.macSVGDocument beginPluginEditorToolMode];
}

//==================================================================================
//	transformToolDeleteButtonAction:
//==================================================================================

- (IBAction)transformToolDeleteButtonAction:(id)sender;
{
    NSInteger selectedRow = transformsTableView.selectedRow;
    
    if (selectedRow != -1)
    {
        [self.transformsArray removeObjectAtIndex:selectedRow];
    
        [transformsTableView reloadData];
        
        [self setTransformAttribute];
        [self updateMatrixGrid];
    }
}

//==================================================================================
//	functionButtonAction:
//==================================================================================

- (IBAction)functionButtonAction:(id)sender
{
     NSInteger selectedRow = transformsTableView.selectedRow;

    if (selectedRow != -1)
    {
        NSMutableDictionary * transformDictionary = (self.transformsArray)[selectedRow];
        NSString * functionString = transformDictionary[@"function"];
        
        if ([functionString isEqualToString:@"rotate"] == YES)
        {
            NSPoint center = [self rotationCenterForRow:selectedRow];

            value2TextField.stringValue = [self allocFloatString:center.x];
            value3TextField.stringValue = [self allocFloatString:center.y];

            [self copyTextFieldValuesToTransformDictionary:transformDictionary];

            [transformsTableView reloadData];
        }
    }    

}


@end

#pragma clang diagnostic pop
