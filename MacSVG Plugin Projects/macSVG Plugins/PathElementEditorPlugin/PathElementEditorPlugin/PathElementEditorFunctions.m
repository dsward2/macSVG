//
//  PathElementEditorFunctions.m
//  PathElementEditor
//
//  Created by Douglas Ward on 8/7/16.
//
//

#import "PathElementEditorFunctions.h"
#import "PathElementEditor.h"
#import "PathSegment.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "DOMSelectionControlsManager.h"
#import "SVGWebKitController.h"
#import "DOMElement+Measurements.h"
#import "DOMMouseEventsController.h"
#import "SVGPathEditor.h"
#import <WebKit/WebKit.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSString * const SVGNamespace = @"http://www.w3.org/2000/svg";
static NSString * const VertexGroupID = @"_macsvg_multiVertexGroup";
static NSString * const CenterGroupID = @"_macsvg_rotationCenterGroup";

static NSString * const OutputSeparate = @"Separate paths";
static NSString * const OutputUse = @"<use> references";
static NSString * const OutputCombined = @"One combined path";

// The product of an SVG transform list, such as "translate(10,20) rotate(45)"
static CGAffineTransform SVGTransformFromString(NSString * transformString)
{
    CGAffineTransform total = CGAffineTransformIdentity;

    if (transformString.length == 0)
    {
        return total;
    }

    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:
            @"(matrix|translate|scale|rotate|skewX|skewY)\\s*\\(([^)]*)\\)" options:0 error:NULL];
    NSRegularExpression * numberExpression = [NSRegularExpression regularExpressionWithPattern:
            @"[-+]?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?" options:0 error:NULL];

    for (NSTextCheckingResult * match in [expression matchesInString:transformString options:0
            range:NSMakeRange(0, transformString.length)])
    {
        NSString * name = [transformString substringWithRange:[match rangeAtIndex:1]];
        NSString * arguments = [transformString substringWithRange:[match rangeAtIndex:2]];

        double value[6] = {0, 0, 0, 0, 0, 0};
        NSUInteger count = 0;
        for (NSTextCheckingResult * number in [numberExpression matchesInString:arguments options:0
                range:NSMakeRange(0, arguments.length)])
        {
            if (count < 6)
            {
                value[count++] = [arguments substringWithRange:number.range].doubleValue;
            }
        }

        CGAffineTransform item = CGAffineTransformIdentity;
        if ([name isEqualToString:@"matrix"] && (count == 6))
        {
            item = CGAffineTransformMake(value[0], value[1], value[2], value[3], value[4], value[5]);
        }
        else if ([name isEqualToString:@"translate"])
        {
            item = CGAffineTransformMakeTranslation(value[0], value[1]);
        }
        else if ([name isEqualToString:@"scale"])
        {
            item = CGAffineTransformMakeScale(value[0], (count > 1) ? value[1] : value[0]);
        }
        else if ([name isEqualToString:@"rotate"])
        {
            item = CGAffineTransformConcat(CGAffineTransformConcat(
                    CGAffineTransformMakeTranslation(-value[1], -value[2]),
                    CGAffineTransformMakeRotation(value[0] * M_PI / 180.0)),
                    CGAffineTransformMakeTranslation(value[1], value[2]));
        }
        else if ([name isEqualToString:@"skewX"])
        {
            item = CGAffineTransformMake(1, 0, tan(value[0] * M_PI / 180.0), 1, 0, 0);
        }
        else if ([name isEqualToString:@"skewY"])
        {
            item = CGAffineTransformMake(1, tan(value[0] * M_PI / 180.0), 0, 1, 0, 0);
        }

        // the rightmost item is applied to a point first
        total = CGAffineTransformConcat(item, total);
    }

    return total;
}

// apply "operation" about a center point
static CGAffineTransform TransformAboutPoint(CGAffineTransform operation, CGPoint center)
{
    return CGAffineTransformConcat(CGAffineTransformConcat(
            CGAffineTransformMakeTranslation(-center.x, -center.y), operation),
            CGAffineTransformMakeTranslation(center.x, center.y));
}

static BOOL TransformIsIdentity(CGAffineTransform t)
{
    return (fabs(t.a - 1) < 1e-9) && (fabs(t.b) < 1e-9) && (fabs(t.c) < 1e-9)
            && (fabs(t.d - 1) < 1e-9) && (fabs(t.tx) < 1e-9) && (fabs(t.ty) < 1e-9);
}

@implementation PathElementEditorFunctions
{
    NSString * inputSetupKey;       // which inputs currently have their default values
    NSString * editingMacsvgid;     // element the vertex selection belongs to
    BOOL marqueeActive;
    BOOL resumeSelecting;           // go back to selecting points after picking a center
    NSPoint marqueeStart;           // client coordinates
}

//==================================================================================
//	performPathFunction
//==================================================================================

- (void)performPathFunction
{
    NSString * functionTitle = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;
    
    if ([self.pathElementEditor isDrawingPath] && ([functionTitle isEqualToString:@"Close Path"] == NO))
    {
        NSTableView * pathTableView = self.pathElementEditor.pathTableView;
        NSInteger selectedRow = pathTableView.selectedRow;

        [self.pathElementEditor.macSVGPluginCallbacks setToolMode:toolModeArrowCursor];     // the path is finished

        if ((selectedRow >= 0) && (selectedRow < pathTableView.numberOfRows))
        {
            [pathTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:selectedRow] byExtendingSelection:NO];
        }
    }

    if ([functionTitle isEqualToString:@"Convert to Absolute Coordinates"] == YES)
    {
        [self convertToAbsoluteCoordinates];
    }

    if ([functionTitle isEqualToString:@"Convert to Relative Coordinates"] == YES)
    {
        [self convertToRelativeCoordinates];
    }

    if ([functionTitle isEqualToString:@"Split Path"] == YES)
    {
        [self splitPath];
    }

    if ([functionTitle isEqualToString:@"Close Path"] == YES)
    {
        [self closePathFunction];
    }

    if ([functionTitle isEqualToString:@"Radial Duplicate Path"] == YES)
    {
        [self radialDuplicatePath];
    }

    if ([functionTitle isEqualToString:@"Linear Duplicate Path"] == YES)
    {
        [self linearDuplicatePath];
    }

    if ([functionTitle isEqualToString:@"Transform Path Points"] == YES)
    {
        [self transformPathPoints:NO];
    }

    if ([functionTitle isEqualToString:@"Multi-Vertex Select"] == YES)
    {
        [self toggleMultiVertexSelect];
    }

    if ([functionTitle isEqualToString:@"Transform Selected Path Points"] == YES)
    {
        [self transformPathPoints:YES];
    }

    if ([functionTitle isEqualToString:@"Use Path in Clip-Path"] == YES)
    {
        [self usePathInClipPath];
    }

    if ([functionTitle isEqualToString:@"Use Path in AnimateMotion"] == YES)
    {
        [self usePathInAnimateMotion];
    }

    if ([functionTitle isEqualToString:@"Join Paths"] == YES)
    {
        [self joinPaths];
    }

    if ([functionTitle isEqualToString:@"Convert Curves to Absolute Cubic Bezier"] == YES)
    {
        [self convertCurvesToAbsoluteCubicBezier];
    }

    if ([functionTitle isEqualToString:@"Convert Path to Absolute Cubic Bezier"] == YES)
    {
        [self convertPathToAbsoluteCubicBezier];
    }

    if ([functionTitle isEqualToString:@"Scale Path Coordinates"] == YES)
    {
        [self scalePathCoordinates];
    }
    
    if ([functionTitle isEqualToString:@"Rotate Path Coordinates"] == YES)
    {
        [self rotatePathCoordinates];
    }
    
    if ([functionTitle isEqualToString:@"Reverse Path"] == YES)
    {
        [self reversePath];
    }

    if ([functionTitle isEqualToString:@"Flip Path Horizontally"] == YES)
    {
        [self flipPathHorizontally];
    }
    
    if ([functionTitle isEqualToString:@"Flip Path Vertically"] == YES)
    {
        [self flipPathVertically];
    }
    
    if ([functionTitle isEqualToString:@"Mirror Path Horizontally"] == YES)
    {
        [self mirrorPathHorizontally];
    }
    
    if ([functionTitle isEqualToString:@"Mirror Path Vertically"] == YES)
    {
        [self mirrorPathVertically];
    }
    if ([functionTitle isEqualToString:@"Rotate Path Segments Left"] == YES)
    {
        [self rotatePathSegmentsLeft];
    }
    if ([functionTitle isEqualToString:@"Rotate Path Segments Right"] == YES)
    {
        [self rotatePathSegmentsRight];
    }
}

//==================================================================================
//	setInputFieldsForFunction
//==================================================================================

- (void)setInputFieldsForFunction
{
    BOOL hideValue1 = YES;
    BOOL hideValue2 = YES;
    BOOL hideValue3 = YES;

    NSString * functionTitle = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;
    
    // these two older functions use all of the text fields; their defaults are set
    // once, so that the values stay when the same function and element are shown again
    BOOL scaleCoordinates = [functionTitle isEqualToString:@"Scale Path Coordinates"];
    BOOL rotateCoordinates = [functionTitle isEqualToString:@"Rotate Path Coordinates"];

    if (scaleCoordinates || rotateCoordinates)
    {
        hideValue1 = NO;
        hideValue2 = NO;
        hideValue3 = scaleCoordinates;

        self.pathElementEditor.pathFunctionLabel1.stringValue = scaleCoordinates ? @"Scale x:" : @"Center x:";
        self.pathElementEditor.pathFunctionLabel2.stringValue = scaleCoordinates ? @"Scale y:" : @"Center y:";
        self.pathElementEditor.pathFunctionLabel3.stringValue = @"Degrees:";

        NSArray * fields = @[self.pathElementEditor.pathFunctionValue1,
                self.pathElementEditor.pathFunctionValue2, self.pathElementEditor.pathFunctionValue3];
        NSArray * defaults = scaleCoordinates ? @[@"1", @"1"] : @[@"1", @"1", @"0.0"];
        NSString * setupKey = [NSString stringWithFormat:@"%@/%@", functionTitle, editingMacsvgid];

        // if another function has used any of these fields, start them all again
        BOOL reused = NO;
        for (NSUInteger i = 0; i < defaults.count; i++)
        {
            reused = reused || ([((NSTextField *)fields[i]).identifier isEqualToString:setupKey] == NO);
        }

        for (NSUInteger i = 0; reused && (i < defaults.count); i++)
        {
            NSTextField * field = fields[i];
            field.stringValue = defaults[i];
            field.identifier = setupKey;
        }
    }

    self.pathElementEditor.pathFunctionLabel1.hidden = hideValue1;
    self.pathElementEditor.pathFunctionValue1.hidden = hideValue1;

    // these functions have their own inputs
    self.choicePopUpButton.hidden = YES;
    self.extraLabel.hidden = YES;
    self.extraValue.hidden = YES;
    self.statusLabel.hidden = YES;

    self.pathElementEditor.pathFunctionLabel2.hidden = hideValue2;
    self.pathElementEditor.pathFunctionValue2.hidden = hideValue2;

    self.pathElementEditor.pathFunctionLabel3.hidden = hideValue3;
    self.pathElementEditor.pathFunctionValue3.hidden = hideValue3;

    if ([functionTitle isEqualToString:@"Join Paths"] == YES)
    {
        [self showChoiceWithLabel:@"Join with:" items:[self elementItemsWithTagNames:@[@"path"]]];
    }
    else if ([functionTitle isEqualToString:@"Radial Duplicate Path"] == YES)
    {
        [self showChoiceWithLabel:@"Make:" items:@[@[OutputSeparate, OutputSeparate],
                @[OutputUse, OutputUse], @[OutputCombined, OutputCombined]]];

        NSRect bounds = [self boundsOfPointKeys:nil];
        [self showRow:2 label:@"Copies:" value:@"6" key:functionTitle];
        [self showRow:3 label:@"Sweep \u00b0:" value:@"360" key:functionTitle];
        [self showRow:4 label:@"Center x,y:" value:[NSString stringWithFormat:@"%@, %@",
                [self numberString:NSMidX(bounds)], [self numberString:NSMaxY(bounds)]] key:functionTitle];
    }
    else if ([functionTitle isEqualToString:@"Linear Duplicate Path"] == YES)
    {
        [self showChoiceWithLabel:@"Make:" items:@[@[OutputSeparate, OutputSeparate],
                @[OutputUse, OutputUse], @[OutputCombined, OutputCombined]]];

        // far enough that the copies do not overlap
        NSRect bounds = [self boundsOfPointKeys:nil];
        CGFloat size = (bounds.size.width > 0) ? bounds.size.width : bounds.size.height;
        [self showRow:2 label:@"Copies:" value:@"5" key:functionTitle];
        [self showRow:3 label:@"Direction \u00b0:" value:@"0" key:functionTitle];
        [self showRow:4 label:@"Spacing:" value:[self numberString:(size > 0) ? ceil(size * 1.1) : 20.0]
                key:functionTitle];
    }
    else if (([functionTitle isEqualToString:@"Transform Path Points"] == YES)
            || ([functionTitle isEqualToString:@"Transform Selected Path Points"] == YES))
    {
        NSMutableArray * operations = [NSMutableArray arrayWithArray:@[@[@"Translate", @"Translate"],
                @[@"Scale", @"Scale"], @[@"Rotate", @"Rotate"], @[@"Skew", @"Skew"]]];
        if ([functionTitle isEqualToString:@"Transform Path Points"] == YES)
        {
            [operations addObject:@[@"Apply transform attribute", @"Apply"]];
        }
        [self showChoiceWithLabel:@"Operation:" items:operations];

        NSString * operation = self.choicePopUpButton.selectedItem.representedObject;
        NSString * key = [functionTitle stringByAppendingString:operation];

        if ([operation isEqualToString:@"Translate"])
        {
            [self showRow:2 label:@"Move x:" value:@"10" key:key];
            [self showRow:3 label:@"Move y:" value:@"0" key:key];
        }
        else if ([operation isEqualToString:@"Scale"])
        {
            [self showRow:2 label:@"Scale x:" value:@"1.5" key:key];
            [self showRow:3 label:@"Scale y:" value:@"1.5" key:key];
        }
        else if ([operation isEqualToString:@"Rotate"])
        {
            [self showRow:2 label:@"Degrees:" value:@"45" key:key];
        }
        else if ([operation isEqualToString:@"Skew"])
        {
            [self showRow:2 label:@"Skew x \u00b0:" value:@"15" key:key];
            [self showRow:3 label:@"Skew y \u00b0:" value:@"0" key:key];
        }

        if (([operation isEqualToString:@"Translate"] == NO) && ([operation isEqualToString:@"Apply"] == NO))
        {
            // left empty, the center of the affected points is used
            [self showRow:4 label:@"Center x,y:" value:@"" key:[functionTitle stringByAppendingString:@"/center"]];
        }

        if ([functionTitle isEqualToString:@"Transform Selected Path Points"] == YES)
        {
            [self updateStatus];
        }
    }
    else if ([functionTitle isEqualToString:@"Multi-Vertex Select"] == YES)
    {
        [self updateStatus];
    }
    else if ([functionTitle isEqualToString:@"Use Path in Clip-Path"] == YES)
    {
        [self showChoiceWithLabel:@"Clip:" items:[self elementItemsWithTagNames:[self drawableTagNames]]];
    }
    else if ([functionTitle isEqualToString:@"Use Path in AnimateMotion"] == YES)
    {
        [self showChoiceWithLabel:@"Move:" items:[self elementItemsWithTagNames:[self drawableTagNames]]];
        [self showRow:2 label:@"Seconds:" value:@"3" key:functionTitle];
        [self showRow:3 label:@"Rotate:" value:@"auto" key:functionTitle];
    }

    [self updateCenterControls];
}

//==================================================================================
//	choicePopUpButtonAction:
//==================================================================================

- (void)choicePopUpButtonAction:(id)sender
{
    [self setInputFieldsForFunction];
}

//==================================================================================
//	showChoiceWithLabel:items:
//==================================================================================

// each item is @[title, representedObject]

- (void)showChoiceWithLabel:(NSString *)label items:(NSArray *)items
{
    if (self.choicePopUpButton == nil)
    {
        NSTextField * textField = self.pathElementEditor.pathFunctionValue1;
        NSRect frame = textField.frame;
        frame.origin.y -= 2.0;
        frame.size.height = 24.0;
        frame.size.width = MAX(frame.size.width, 130.0);

        NSPopUpButton * popUpButton = [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO];
        popUpButton.controlSize = NSControlSizeSmall;
        popUpButton.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
        popUpButton.autoresizingMask = textField.autoresizingMask;
        popUpButton.target = self;
        popUpButton.action = @selector(choicePopUpButtonAction:);
        [textField.superview addSubview:popUpButton];
        self.choicePopUpButton = popUpButton;
    }

    id previousChoice = self.choicePopUpButton.selectedItem.representedObject;
    [self.choicePopUpButton removeAllItems];

    for (NSArray * item in items)
    {
        // added through the menu so that equal titles are all listed
        NSMenuItem * menuItem = [[NSMenuItem alloc] initWithTitle:item[0] action:nil keyEquivalent:@""];
        menuItem.representedObject = item[1];
        [self.choicePopUpButton.menu addItem:menuItem];

        if ([item[1] isEqual:previousChoice])
        {
            [self.choicePopUpButton selectItem:menuItem];
        }
    }

    self.pathElementEditor.pathFunctionLabel1.stringValue = label;
    self.pathElementEditor.pathFunctionLabel1.hidden = NO;
    self.choicePopUpButton.hidden = NO;
}

//==================================================================================
//	showRow:label:value:key:
//==================================================================================

- (void)showRow:(NSInteger)row label:(NSString *)labelString value:(NSString *)defaultValue key:(NSString *)key
{
    NSTextField * label = self.pathElementEditor.pathFunctionLabel2;
    NSTextField * value = self.pathElementEditor.pathFunctionValue2;

    if (row == 3)
    {
        label = self.pathElementEditor.pathFunctionLabel3;
        value = self.pathElementEditor.pathFunctionValue3;
    }
    else if (row == 4)
    {
        if (self.extraValue == nil)
        {
            NSTextField * label3 = self.pathElementEditor.pathFunctionLabel3;
            NSTextField * value3 = self.pathElementEditor.pathFunctionValue3;
            CGFloat spacing = self.pathElementEditor.pathFunctionValue2.frame.origin.y - value3.frame.origin.y;

            self.extraLabel = [NSTextField labelWithString:@""];
            self.extraLabel.font = label3.font;
            self.extraLabel.alignment = NSTextAlignmentRight;
            self.extraLabel.frame = NSOffsetRect(label3.frame, 0, -spacing);
            self.extraLabel.autoresizingMask = label3.autoresizingMask;
            [label3.superview addSubview:self.extraLabel];

            self.extraValue = [[NSTextField alloc] initWithFrame:NSOffsetRect(value3.frame, 0, -spacing)];
            self.extraValue.font = value3.font;
            self.extraValue.autoresizingMask = value3.autoresizingMask;
            [value3.superview addSubview:self.extraValue];
        }
        label = self.extraLabel;
        value = self.extraValue;
    }

    // keep what the user typed while the same inputs are showing
    NSString * setupKey = [NSString stringWithFormat:@"%@/%ld/%@", key, (long)row, editingMacsvgid];
    if ([value.identifier isEqualToString:setupKey] == NO)
    {
        value.stringValue = defaultValue;
        value.identifier = setupKey;
    }

    label.stringValue = labelString;
    label.hidden = NO;
    value.hidden = NO;
}

//==================================================================================
//	updateStatus
//==================================================================================

- (void)updateStatus
{
    if (self.statusLabel == nil)
    {
        NSTextField * value3 = self.pathElementEditor.pathFunctionValue3;
        NSView * view = value3.superview;

        self.statusLabel = [NSTextField wrappingLabelWithString:@""];
        self.statusLabel.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
        self.statusLabel.textColor = NSColor.secondaryLabelColor;
        self.statusLabel.frame = NSMakeRect(12, 2, view.bounds.size.width - 24, 42);
        self.statusLabel.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
        [view addSubview:self.statusLabel];
    }

    NSString * functionTitle = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;
    BOOL multiVertex = [functionTitle isEqualToString:@"Multi-Vertex Select"];
    BOOL selected = [functionTitle isEqualToString:@"Transform Selected Path Points"];

    NSUInteger count = self.selectedPointKeys.count;
    NSString * countString = [NSString stringWithFormat:@"%lu point%@ selected.",
            (unsigned long)count, (count == 1) ? @"" : @"s"];

    NSString * text = @"";
    if (multiVertex)
    {
        text = [self isSelectingVertices]
                ? [countString stringByAppendingString:@" Click points or drag a box. Perform again to finish."]
                : @"Perform Function to start selecting points on the canvas.";
    }
    else if (selected)
    {
        text = (count > 0) ? countString : @"Select points with Multi-Vertex Select.";
    }

    // one line under the inputs of Transform Selected Path Points, more room otherwise
    NSRect statusFrame = self.statusLabel.frame;
    statusFrame.size.height = selected ? 16.0 : 42.0;
    self.statusLabel.frame = statusFrame;

    self.statusLabel.stringValue = text;
    self.statusLabel.hidden = !(multiVertex || selected);

    // the automatic center follows the selection
    if (selected)
    {
        [self updateCenterMarker];
    }
}

//==================================================================================
//	drawableTagNames
//==================================================================================

- (NSArray *)drawableTagNames
{
    return @[@"path", @"rect", @"circle", @"ellipse", @"line", @"polyline", @"polygon", @"text", @"image", @"use", @"g"];
}

//==================================================================================
//	elementItemsWithTagNames:
//==================================================================================

// the other elements in the document that can be chosen for a function

- (NSArray *)elementItemsWithTagNames:(NSArray *)tagNames
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSMutableArray * items = [NSMutableArray array];
    NSMutableDictionary * counts = [NSMutableDictionary dictionary];

    for (NSXMLElement * element in [pathElement.rootDocument.rootElement nodesForXPath:@".//*" error:NULL])
    {
        NSString * tagName = element.localName;
        if ([tagNames containsObject:tagName] == NO)
        {
            continue;
        }

        NSInteger number = [counts[tagName] integerValue] + 1;
        counts[tagName] = @(number);

        NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
        if (macsvgid == nil)
        {
            continue;
        }

        BOOL excluded = NO;
        for (NSXMLNode * node = pathElement; node != nil; node = node.parent)
        {
            excluded = excluded || (node == element);       // the path and its ancestors
        }
        for (NSXMLNode * node = element.parent; node.kind == NSXMLElementKind; node = node.parent)
        {
            excluded = excluded || [@[@"defs", @"clipPath", @"mask", @"pattern", @"marker", @"symbol"]
                    containsObject:((NSXMLElement *)node).localName];
        }
        if (excluded)
        {
            continue;
        }

        NSString * title = [element attributeForName:@"id"].stringValue;
        title = (title.length > 0) ? [NSString stringWithFormat:@"%@ (%@)", title, tagName]
                : [NSString stringWithFormat:@"%@ %ld (no id)", tagName, (long)number];

        [items addObject:@[title, macsvgid]];
    }

    return items;
}

//==================================================================================
//	convertToAbsoluteCoordinates
//==================================================================================

- (void)convertToAbsoluteCoordinates
{
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertToAbsoluteCoordinates:self.pathElementEditor.pluginTargetXMLElement];

    [self changePathSegments:pathSegmentsArray];
}


//==================================================================================
//	convertCurvesToAbsoluteCubicBezier
//==================================================================================

- (void)convertCurvesToAbsoluteCubicBezier
{
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertCurvesToAbsoluteCubicBezier:self.pathElementEditor.pluginTargetXMLElement];

    [self changePathSegments:pathSegmentsArray];
}

//==================================================================================
//	convertPathToAbsoluteCubicBezier
//==================================================================================

- (void)convertPathToAbsoluteCubicBezier
{
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertPathToAbsoluteCubicBezier:self.pathElementEditor.pluginTargetXMLElement];

    [self changePathSegments:pathSegmentsArray];
}

//==================================================================================
//	convertToRelativeCoordinates
//==================================================================================

- (void)convertToRelativeCoordinates
{
    NSMutableArray * pathSegmentsArray = [self pathSegmentsForElement:self.pathElementEditor.pluginTargetXMLElement];

    NSMutableArray * relativeSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertToRelativeCoordinatesWithPathSegmentsArray:pathSegmentsArray];

    [self changePathSegments:relativeSegmentsArray];
}

//==================================================================================
//	pathSegmentsForElement:
//==================================================================================

- (NSMutableArray *)pathSegmentsForElement:(NSXMLElement *)pathElement
{
    NSString * pathString = [pathElement attributeForName:@"d"].stringValue;

    if (pathString.length == 0)
    {
        return [NSMutableArray array];
    }

    return [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathString];
}

//==================================================================================
//	setPathSegments:forElement:
//==================================================================================

// for a copy of the path, see copyOfDocument

- (void)setPathSegments:(NSArray *)pathSegmentsArray forElement:(NSXMLElement *)pathElement
{
    NSString * pathString = [self.pathElementEditor.macSVGPluginCallbacks
            pathStringWithPathSegmentsArray:pathSegmentsArray];

    [self setAttribute:@"d" value:pathString forElement:pathElement];
}

//==================================================================================
//	changePathSegments:
//==================================================================================

// For the path in the document; the Undo step has the name of the function. The path is written again
// even if only its spelling changes, such as a first command "m" that becomes "M".

- (void)changePathSegments:(NSMutableArray *)pathSegmentsArray
{
    [self.pathElementEditor.macSVGPluginCallbacks setAttribute:@"d"
            value:[self.pathElementEditor.macSVGPluginCallbacks pathStringWithPathSegmentsArray:pathSegmentsArray]
            ofElement:[self.pathElementEditor pathElement]
            actionName:(self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem gesture:NULL];
}

//==================================================================================
//	copyOfDocument, elementLike:inDocument: and changeDocumentToCopy:
//==================================================================================

// A function that changes several elements changes them in a copy first. Then changeDocumentToCopy:
// makes the same changes in the document, in one Undo step.

- (NSXMLDocument *)copyOfDocument
{
    NSXMLElement * rootElement = self.pathElementEditor.pluginTargetXMLElement.rootDocument.rootElement;
    return [NSXMLDocument documentWithRootElement:[rootElement copy]];
}

- (NSXMLElement *)elementLike:(NSXMLElement *)element inDocument:(NSXMLDocument *)document
{
    NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
    for (NSXMLElement * otherElement in [document nodesForXPath:@"//*" error:NULL])
    {
        if ([[otherElement attributeForName:@"macsvgid"].stringValue isEqualToString:macsvgid])
        {
            return otherElement;
        }
    }
    return nil;
}

- (void)changeDocumentToCopy:(NSXMLDocument *)changedDocument
{
    [self.pathElementEditor.macSVGPluginCallbacks changeElementsToCopies:@[changedDocument.rootElement]
            actionName:(self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem];
}

//==================================================================================
//	showPathFunctionMessage:
//==================================================================================

- (void)showPathFunctionMessage:(NSString *)message
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;
    alert.informativeText = message;

    NSWindow * window = self.pathElementEditor.pathFunctionsPopupButton.window;
    if (window != NULL)
    {
        [alert beginSheetModalForWindow:window completionHandler:nil];
    }
    else
    {
        [alert runModal];
    }
}

//==================================================================================
//	closePathFunction
//==================================================================================

- (void)closePathFunction
{
    // while a path is being drawn, do the same as the "Close Path" button
    if ([self.pathElementEditor.macSVGPluginCallbacks currentToolMode] == toolModePath)
    {
        [self.pathElementEditor closePath];
        return;
    }

    // otherwise only add the command, so that no point of the path is moved
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSString * pathString = [[pathElement attributeForName:@"d"].stringValue
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];

    if ([pathString hasSuffix:@"Z"] || [pathString hasSuffix:@"z"])
    {
        [self showPathFunctionMessage:@"This path is already closed."];
        return;
    }

    if ([self pathSegmentsForElement:pathElement].count < 2)
    {
        [self showPathFunctionMessage:@"A path needs at least two segments before it can be closed."];
        return;
    }

    NSMutableArray * segments = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:[pathString stringByAppendingString:@" Z"]];

    [self changePathSegments:segments];
}

//==================================================================================
//	splitPath
//==================================================================================

- (void)splitPath
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSXMLElement * parentElement = (NSXMLElement *)pathElement.parent;
    NSInteger selectedRow = (self.pathElementEditor.pathTableView).selectedRow;

    NSArray * splitArrays = nil;
    if ((selectedRow > 0) && (parentElement.kind == NSXMLElementKind))
    {
        splitArrays = [self.pathElementEditor.macSVGPluginCallbacks
                splitPathSegmentsArray:[self pathSegmentsForElement:pathElement] atIndex:selectedRow];
    }

    if (splitArrays == nil)
    {
        [self showPathFunctionMessage:@"Select the segment in the table that should start the second path. Each of the two paths must have something to draw."];
        return;
    }

    // the new path gets the same attributes, apart from its identity and path data
    NSXMLElement * newPathElement = [[NSXMLElement alloc] initWithName:pathElement.name];
    for (NSXMLNode * attribute in pathElement.attributes)
    {
        NSString * name = attribute.name;
        if (([name isEqualToString:@"id"] == NO) && ([name isEqualToString:@"macsvgid"] == NO)
                && ([name isEqualToString:@"d"] == NO))
        {
            [newPathElement addAttribute:[attribute copy]];
        }
    }

    NSString * newID = [self.pathElementEditor.macSVGPluginCallbacks
            uniqueIDForElementTagName:@"path" pendingIDs:NULL];
    [newPathElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:newID]];
    [newPathElement addAttribute:[NSXMLNode attributeWithName:@"macsvgid"
            stringValue:[NSProcessInfo processInfo].globallyUniqueString]];

    NSXMLDocument * changedDocument = [self copyOfDocument];
    pathElement = [self elementLike:pathElement inDocument:changedDocument];

    [self setPathSegments:splitArrays[0] forElement:pathElement];
    [self setPathSegments:splitArrays[1] forElement:newPathElement];

    [(NSXMLElement *)pathElement.parent insertChild:newPathElement atIndex:pathElement.index + 1];

    [self changeDocumentToCopy:changedDocument];
}

//==================================================================================
//	transformChainForElement:
//==================================================================================

// the transforms applied to an element, outermost first

- (NSString *)transformChainForElement:(NSXMLElement *)element
{
    NSMutableString * result = [NSMutableString string];

    for (NSXMLNode * node = element; node.kind == NSXMLElementKind; node = node.parent)
    {
        NSString * transform = [(NSXMLElement *)node attributeForName:@"transform"].stringValue;
        if (transform.length > 0)
        {
            [result insertString:[transform stringByAppendingString:@";"] atIndex:0];
        }
    }

    return result;
}

//==================================================================================
//	joinPaths
//==================================================================================

- (void)joinPaths
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSString * otherMacsvgid = self.choicePopUpButton.selectedItem.representedObject;
    NSXMLElement * otherElement = nil;
    if (otherMacsvgid != nil)
    {
        otherElement = [self.pathElementEditor.macSVGPluginCallbacks xmlElementForMacsvgid:otherMacsvgid];
    }

    if ((otherElement == nil) || (otherElement == pathElement) || (otherElement.parent == nil))
    {
        [self showPathFunctionMessage:@"Choose another path to join with."];
        return;
    }

    if ([[self transformChainForElement:pathElement] isEqualToString:[self transformChainForElement:otherElement]] == NO)
    {
        [self showPathFunctionMessage:@"The two paths have different transforms, so joining them would move one of them."];
        return;
    }

    for (NSXMLNode * childNode in otherElement.children)
    {
        if (childNode.kind == NSXMLElementKind)
        {
            [self showPathFunctionMessage:@"The other path has child elements, such as animations, which joining would delete."];
            return;
        }
    }

    NSString * otherID = [otherElement attributeForName:@"id"].stringValue;
    if (otherID.length > 0)
    {
        NSString * document = pathElement.rootDocument.rootElement.XMLString;
        if (([document containsString:[NSString stringWithFormat:@"#%@\"", otherID]] == YES)
                || ([document containsString:[NSString stringWithFormat:@"#%@)", otherID]] == YES))
        {
            [self showPathFunctionMessage:@"The other path is referenced by another element, and joining would delete it."];
            return;
        }
    }

    NSMutableArray * joinedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            joinPathSegmentsArray:[self pathSegmentsForElement:pathElement]
            secondPathSegmentsArray:[self pathSegmentsForElement:otherElement]];

    NSXMLDocument * changedDocument = [self copyOfDocument];

    [self setPathSegments:joinedSegmentsArray forElement:[self elementLike:pathElement inDocument:changedDocument]];
    [[self elementLike:otherElement inDocument:changedDocument] detach];

    [self changeDocumentToCopy:changedDocument];

    [self setInputFieldsForFunction];
}

//==================================================================================
//	numberString:
//==================================================================================

- (NSString *)numberString:(double)value
{
    NSString * result = [NSString stringWithFormat:@"%.4f", value];
    while ([result hasSuffix:@"0"])
    {
        result = [result substringToIndex:result.length - 1];
    }
    if ([result hasSuffix:@"."])
    {
        result = [result substringToIndex:result.length - 1];
    }
    return [result isEqualToString:@"-0"] ? @"0" : result;
}

//==================================================================================
//	transformString:
//==================================================================================

- (NSString *)transformString:(CGAffineTransform)t
{
    return [NSString stringWithFormat:@"matrix(%@,%@,%@,%@,%@,%@)",
            [self numberString:t.a], [self numberString:t.b], [self numberString:t.c],
            [self numberString:t.d], [self numberString:t.tx], [self numberString:t.ty]];
}

//==================================================================================
//	setAttribute:value:forElement:
//==================================================================================

- (void)setAttribute:(NSString *)name value:(NSString *)value forElement:(NSXMLElement *)element
{
    [element removeAttributeForName:name];
    if (value != nil)
    {
        [element addAttribute:[NSXMLNode attributeWithName:name stringValue:value]];
    }
}

//==================================================================================
//	assignNewIdentityToElement:
//==================================================================================

// give a copied element, and its descendants, their own id and macsvgid

- (void)assignNewIdentityToElement:(NSXMLElement *)element pendingIDs:(NSMutableArray *)pendingIDs
{
    NSString * newID = [self.pathElementEditor.macSVGPluginCallbacks
            uniqueIDForElementTagName:element.localName pendingIDs:pendingIDs];
    [pendingIDs addObject:newID];

    [self setAttribute:@"id" value:newID forElement:element];
    [self setAttribute:@"macsvgid" value:[NSProcessInfo processInfo].globallyUniqueString forElement:element];

    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [self assignNewIdentityToElement:(NSXMLElement *)child pendingIDs:pendingIDs];
        }
    }
}

//==================================================================================
//	newElementWithName:
//==================================================================================

- (NSXMLElement *)newElementWithName:(NSString *)name
{
    NSXMLElement * element = [[NSXMLElement alloc] initWithName:name];
    [self assignNewIdentityToElement:element pendingIDs:[NSMutableArray array]];
    return element;
}

//==================================================================================
//	identifierForElement:
//==================================================================================

- (NSString *)identifierForElement:(NSXMLElement *)element
{
    NSString * identifier = [element attributeForName:@"id"].stringValue;
    if (identifier.length == 0)
    {
        identifier = [self.pathElementEditor.macSVGPluginCallbacks
                uniqueIDForElementTagName:element.localName pendingIDs:NULL];
        [self setAttribute:@"id" value:identifier forElement:element];
    }
    return identifier;
}

//==================================================================================
//	declareXLinkNamespaceInDocument:
//==================================================================================

- (void)declareXLinkNamespaceInDocument:(NSXMLDocument *)document
{
    NSXMLElement * rootElement = document.rootElement;
    if (([rootElement namespaceForPrefix:@"xlink"] == nil) && ([rootElement attributeForName:@"xmlns:xlink"] == nil))
    {
        [rootElement addNamespace:[NSXMLNode namespaceWithName:@"xlink" stringValue:@"http://www.w3.org/1999/xlink"]];
    }
}

//==================================================================================
//	transformOfElement: and transformChainOfElement:
//==================================================================================

- (CGAffineTransform)transformOfElement:(NSXMLElement *)element
{
    return SVGTransformFromString([element attributeForName:@"transform"].stringValue);
}

// from the element's own coordinates to the root's, not counting the root
- (CGAffineTransform)transformChainOfElement:(NSXMLElement *)element
{
    CGAffineTransform total = CGAffineTransformIdentity;
    for (NSXMLNode * node = element; node.kind == NSXMLElementKind; node = node.parent)
    {
        total = CGAffineTransformConcat(total, [self transformOfElement:(NSXMLElement *)node]);
    }
    return total;
}

//==================================================================================
//	chosenElement
//==================================================================================

- (NSXMLElement *)chosenElement
{
    NSString * macsvgid = self.choicePopUpButton.selectedItem.representedObject;
    NSXMLElement * element = nil;
    if (macsvgid != nil)
    {
        element = [self.pathElementEditor.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
    }
    if (element == nil)
    {
        [self showPathFunctionMessage:@"Choose another element. There may be none in this document yet."];
    }
    return element;
}

//==================================================================================
//	boundsOfPointKeys:
//==================================================================================

// bounds of the named points, or of all of the path's points and handles

- (NSRect)boundsOfPointKeys:(NSSet *)keys
{
    NSArray * points = [self.pathElementEditor.macSVGPluginCallbacks
            pointsForPathSegmentsArray:[self pathSegmentsForElement:self.pathElementEditor.pluginTargetXMLElement]];

    CGFloat minX = HUGE_VAL, minY = HUGE_VAL, maxX = -HUGE_VAL, maxY = -HUGE_VAL;
    for (NSDictionary * point in points)
    {
        if ((keys != nil) && ([keys containsObject:point[@"key"]] == NO))
        {
            continue;
        }
        minX = MIN(minX, [point[@"x"] doubleValue]);
        maxX = MAX(maxX, [point[@"x"] doubleValue]);
        minY = MIN(minY, [point[@"y"] doubleValue]);
        maxY = MAX(maxY, [point[@"y"] doubleValue]);
    }

    return (minX > maxX) ? NSZeroRect : NSMakeRect(minX, minY, maxX - minX, maxY - minY);
}

//==================================================================================
//	radialDuplicatePath
//==================================================================================

- (void)radialDuplicatePath
{
    NSXMLElement * parentElement = (NSXMLElement *)self.pathElementEditor.pluginTargetXMLElement.parent;

    NSString * output = self.choicePopUpButton.selectedItem.representedObject;
    NSInteger copies = self.pathElementEditor.pathFunctionValue2.integerValue;
    double sweep = self.pathElementEditor.pathFunctionValue3.doubleValue;

    CGPoint center = CGPointZero;
    BOOL validCenter = [self parsePoint:&center fromString:self.extraValue.stringValue];

    if ((copies < 2) || (copies > 360) || (sweep == 0) || (validCenter == NO) || (parentElement.kind != NSXMLElementKind))
    {
        [self showPathFunctionMessage:@"Enter 2 to 360 copies, a sweep angle other than zero, and the center as x, y."];
        return;
    }

    // a full circle must not put the last copy on top of the first
    double step = (fabs(sweep) >= 360.0) ? sweep / copies : sweep / (copies - 1);

    [self duplicatePathCopies:copies output:output
            transform:^CGAffineTransform(NSInteger i) {
                return TransformAboutPoint(CGAffineTransformMakeRotation(step * i * M_PI / 180.0), center);
            }
            attribute:^NSString *(NSInteger i) {
                return [NSString stringWithFormat:@"rotate(%@ %@ %@)",
                        [self numberString:step * i], [self numberString:center.x], [self numberString:center.y]];
            }];
}

//==================================================================================
//	linearDuplicatePath
//==================================================================================

- (void)linearDuplicatePath
{
    NSString * output = self.choicePopUpButton.selectedItem.representedObject;
    NSInteger copies = self.pathElementEditor.pathFunctionValue2.integerValue;
    double direction = self.pathElementEditor.pathFunctionValue3.doubleValue * M_PI / 180.0;
    double spacing = self.extraValue.stringValue.doubleValue;

    if ((copies < 2) || (copies > 360) || (spacing == 0)
            || (self.pathElementEditor.pluginTargetXMLElement.parent.kind != NSXMLElementKind))
    {
        [self showPathFunctionMessage:@"Enter 2 to 360 copies and a spacing other than zero."];
        return;
    }

    CGVector offset = CGVectorMake(spacing * cos(direction), spacing * sin(direction));

    [self duplicatePathCopies:copies output:output
            transform:^CGAffineTransform(NSInteger i) {
                return CGAffineTransformMakeTranslation(offset.dx * i, offset.dy * i);
            }
            attribute:^NSString *(NSInteger i) {
                return [NSString stringWithFormat:@"translate(%@ %@)",
                        [self numberString:offset.dx * i], [self numberString:offset.dy * i]];
            }];
}

//==================================================================================
//	duplicatePathCopies:output:transform:attribute:
//==================================================================================

// "transform" and "attribute" give the placement of copy i, where 0 is the original

- (void)duplicatePathCopies:(NSInteger)copies output:(NSString *)output
        transform:(CGAffineTransform (^)(NSInteger))transformForCopy
        attribute:(NSString * (^)(NSInteger))attributeForCopy
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;

    NSString * ownTransform = [pathElement attributeForName:@"transform"].stringValue;
    CGAffineTransform own = [self transformOfElement:pathElement];

    if ([output isEqualToString:OutputCombined])
    {
        NSMutableArray * segments = [self pathSegmentsForElement:pathElement];
        NSArray * originalSegments = [self pathSegmentsForElement:pathElement];

        for (NSInteger i = 1; i < copies; i++)
        {
            [segments addObjectsFromArray:[self.pathElementEditor.macSVGPluginCallbacks
                    transformPathSegmentsArray:originalSegments transform:transformForCopy(i) selectedKeys:nil]];
        }

        [self changePathSegments:segments];
    }
    else
    {
        BOOL useReferences = [output isEqualToString:OutputUse];
        NSString * pathID = nil;

        if (useReferences)
        {
            if (fabs((own.a * own.d) - (own.b * own.c)) < 1e-9)
            {
                [self showPathFunctionMessage:@"The path's transform can not be inverted, so it can not be reused."];
                return;
            }
        }

        NSXMLDocument * changedDocument = [self copyOfDocument];
        pathElement = [self elementLike:pathElement inDocument:changedDocument];
        NSXMLElement * parentElement = (NSXMLElement *)pathElement.parent;

        if (useReferences)
        {
            pathID = [self identifierForElement:pathElement];
            [self declareXLinkNamespaceInDocument:changedDocument];
        }

        NSMutableArray * pendingIDs = [NSMutableArray array];
        NSUInteger insertIndex = pathElement.index + 1;

        for (NSInteger i = 1; i < copies; i++)
        {
            NSString * placement = attributeForCopy(i);
            NSXMLElement * newElement = nil;

            if (useReferences)
            {
                newElement = [[NSXMLElement alloc] initWithName:@"use"];
                [self assignNewIdentityToElement:newElement pendingIDs:pendingIDs];
                [self setAttribute:@"xlink:href" value:[@"#" stringByAppendingString:pathID] forElement:newElement];

                // the reference already includes the path's own transform, so place it around that
                NSString * transform = placement;
                if (TransformIsIdentity(own) == NO)
                {
                    transform = [self transformString:CGAffineTransformConcat(CGAffineTransformConcat(
                            CGAffineTransformInvert(own), transformForCopy(i)), own)];
                }
                [self setAttribute:@"transform" value:transform forElement:newElement];
            }
            else
            {
                newElement = [pathElement copy];
                [self assignNewIdentityToElement:newElement pendingIDs:pendingIDs];
                NSString * transform = (ownTransform.length > 0)
                        ? [NSString stringWithFormat:@"%@ %@", ownTransform, placement] : placement;
                [self setAttribute:@"transform" value:transform forElement:newElement];
            }

            [parentElement insertChild:newElement atIndex:insertIndex];
            insertIndex++;
        }

        [self changeDocumentToCopy:changedDocument];
    }
}

//==================================================================================
//	transformPathPoints:
//==================================================================================

- (void)transformPathPoints:(BOOL)selectedOnly
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSString * operation = self.choicePopUpButton.selectedItem.representedObject;
    double value1 = self.pathElementEditor.pathFunctionValue2.doubleValue;
    double value2 = self.pathElementEditor.pathFunctionValue3.doubleValue;

    NSSet * keys = nil;
    if (selectedOnly)
    {
        if (self.selectedPointKeys.count == 0)
        {
            [self showPathFunctionMessage:@"Select one or more points with Multi-Vertex Select first."];
            return;
        }
        keys = [self.selectedPointKeys copy];
    }

    NSRect bounds = [self boundsOfPointKeys:keys];
    CGPoint center = CGPointMake(NSMidX(bounds), NSMidY(bounds));

    if ([self usesCenterField] && (self.extraValue.stringValue.length > 0)
            && ([self parsePoint:&center fromString:self.extraValue.stringValue] == NO))
    {
        [self showPathFunctionMessage:@"Enter the center as x, y, or leave it empty."];
        return;
    }

    CGAffineTransform transform = CGAffineTransformIdentity;
    NSArray * changedAttributes = @[@"d"];

    if ([operation isEqualToString:@"Translate"])
    {
        transform = CGAffineTransformMakeTranslation(value1, value2);
    }
    else if ([operation isEqualToString:@"Scale"])
    {
        transform = TransformAboutPoint(CGAffineTransformMakeScale(value1, value2), center);
    }
    else if ([operation isEqualToString:@"Rotate"])
    {
        transform = TransformAboutPoint(CGAffineTransformMakeRotation(value1 * M_PI / 180.0), center);
    }
    else if ([operation isEqualToString:@"Skew"])
    {
        transform = TransformAboutPoint(CGAffineTransformMake(1, tan(value2 * M_PI / 180.0),
                tan(value1 * M_PI / 180.0), 1, 0, 0), center);
    }
    else if ([operation isEqualToString:@"Apply"])
    {
        transform = [self transformOfElement:pathElement];

        BOOL animated = NO;
        for (NSXMLNode * child in pathElement.children)
        {
            animated = animated || [child.localName isEqualToString:@"animateTransform"];
        }

        if (([pathElement attributeForName:@"transform"] == nil) || animated)
        {
            [self showPathFunctionMessage:animated ? @"This path's transform is animated, so it can not be applied to the points."
                    : @"This path has no transform attribute to apply."];
            return;
        }
        changedAttributes = @[@"d", @"transform"];      // the transform is removed
    }

    NSArray * segments = [self.pathElementEditor.macSVGPluginCallbacks
            transformPathSegmentsArray:[self pathSegmentsForElement:pathElement]
            transform:transform selectedKeys:keys];

    [self.pathElementEditor.macSVGPluginCallbacks setAttributes:changedAttributes
            values:@{@"d": [self.pathElementEditor.macSVGPluginCallbacks pathStringWithPathSegmentsArray:segments]}
            ofElement:pathElement actionName:(self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem gesture:NULL];

    // while selecting points, the canvas shows them and not the selection handles
    [self webViewReloaded];
}

//==================================================================================
//	usePathInClipPath
//==================================================================================

- (void)usePathInClipPath
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSXMLElement * target = [self chosenElement];
    if (target == nil)
    {
        return;
    }

    // clip path coordinates are those of the clipped element
    CGAffineTransform targetChain = [self transformChainOfElement:target];
    if (fabs((targetChain.a * targetChain.d) - (targetChain.b * targetChain.c)) < 1e-9)
    {
        [self showPathFunctionMessage:@"The element's transform can not be inverted."];
        return;
    }
    CGAffineTransform mapping = CGAffineTransformConcat(
            [self transformChainOfElement:(NSXMLElement *)pathElement.parent],
            CGAffineTransformInvert(targetChain));

    NSXMLDocument * changedDocument = [self copyOfDocument];
    pathElement = [self elementLike:pathElement inDocument:changedDocument];
    target = [self elementLike:target inDocument:changedDocument];

    NSString * pathID = [self identifierForElement:pathElement];
    [self declareXLinkNamespaceInDocument:changedDocument];

    NSXMLElement * clipPathElement = [self newElementWithName:@"clipPath"];
    NSXMLElement * useElement = [self newElementWithName:@"use"];
    [self setAttribute:@"xlink:href" value:[@"#" stringByAppendingString:pathID] forElement:useElement];
    if (TransformIsIdentity(mapping) == NO)
    {
        [self setAttribute:@"transform" value:[self transformString:mapping] forElement:useElement];
    }
    [clipPathElement addChild:useElement];

    NSXMLElement * rootElement = changedDocument.rootElement;
    NSXMLElement * defsElement = [rootElement elementsForName:@"defs"].firstObject;
    if (defsElement == nil)
    {
        defsElement = [self newElementWithName:@"defs"];
        [rootElement insertChild:defsElement atIndex:0];
    }
    [defsElement addChild:clipPathElement];

    [self setAttribute:@"clip-path"
            value:[NSString stringWithFormat:@"url(#%@)", [clipPathElement attributeForName:@"id"].stringValue]
            forElement:target];

    [self changeDocumentToCopy:changedDocument];
}

//==================================================================================
//	usePathInAnimateMotion
//==================================================================================

- (void)usePathInAnimateMotion
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSXMLElement * target = [self chosenElement];
    if (target == nil)
    {
        return;
    }

    double seconds = self.pathElementEditor.pathFunctionValue2.doubleValue;
    NSString * rotate = [self.pathElementEditor.pathFunctionValue3.stringValue
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];

    for (NSXMLNode * child in target.children)
    {
        if ([child.localName isEqualToString:@"animateMotion"])
        {
            [self showPathFunctionMessage:@"That element already has an animateMotion. Delete it first."];
            return;
        }
    }

    CGAffineTransform targetParent = [self transformChainOfElement:(NSXMLElement *)target.parent];
    if ((seconds <= 0) || (fabs((targetParent.a * targetParent.d) - (targetParent.b * targetParent.c)) < 1e-9))
    {
        [self showPathFunctionMessage:@"Enter a duration in seconds greater than zero."];
        return;
    }

    // center of the element, in its parent's coordinates
    DOMElement * targetDOMElement = [self.pathElementEditor.macSVGPluginCallbacks
            domElementForMacsvgid:[target attributeForName:@"macsvgid"].stringValue];
    NSRect box;
    if ([targetDOMElement getMacSVGBBox:&box] == NO)
    {
        [self showPathFunctionMessage:@"The size of that element could not be measured."];
        return;
    }
    CGPoint center = CGPointMake(NSMidX(box), NSMidY(box));
    center = CGPointApplyAffineTransform(center, [self transformOfElement:target]);

    NSXMLDocument * changedDocument = [self copyOfDocument];
    pathElement = [self elementLike:pathElement inDocument:changedDocument];
    target = [self elementLike:target inDocument:changedDocument];

    NSXMLElement * motionElement = [self newElementWithName:@"animateMotion"];
    [self setAttribute:@"begin" value:@"0s" forElement:motionElement];
    [self setAttribute:@"dur" value:[[self numberString:seconds] stringByAppendingString:@"s"] forElement:motionElement];
    [self setAttribute:@"repeatCount" value:@"indefinite" forElement:motionElement];
    if (rotate.length > 0)
    {
        [self setAttribute:@"rotate" value:rotate forElement:motionElement];
    }

    // motion coordinates are those of the element's parent; mpath uses only the d attribute
    CGAffineTransform mapping = CGAffineTransformConcat([self transformChainOfElement:pathElement],
            CGAffineTransformInvert(targetParent));
    if (TransformIsIdentity(mapping) && TransformIsIdentity([self transformOfElement:pathElement]))
    {
        NSString * pathID = [self identifierForElement:pathElement];
        [self declareXLinkNamespaceInDocument:changedDocument];

        NSXMLElement * mpathElement = [self newElementWithName:@"mpath"];
        [self setAttribute:@"xlink:href" value:[@"#" stringByAppendingString:pathID] forElement:mpathElement];
        [motionElement addChild:mpathElement];
    }
    else
    {
        NSArray * segments = [self.pathElementEditor.macSVGPluginCallbacks
                transformPathSegmentsArray:[self pathSegmentsForElement:pathElement]
                transform:mapping selectedKeys:nil];
        [self setAttribute:@"path" value:[self.pathElementEditor.macSVGPluginCallbacks
                pathStringWithPathSegmentsArray:segments] forElement:motionElement];
    }

    // center the element on the path
    NSString * centering = [NSString stringWithFormat:@"translate(%@,%@)",
            [self numberString:-center.x], [self numberString:-center.y]];
    NSString * targetTransform = [target attributeForName:@"transform"].stringValue;
    [self setAttribute:@"transform" value:(targetTransform.length > 0)
            ? [NSString stringWithFormat:@"%@ %@", centering, targetTransform] : centering forElement:target];

    [target addChild:motionElement];

    [self changeDocumentToCopy:changedDocument];
}

#pragma mark - Multi-Vertex Select

//==================================================================================
//	window and DOM helpers
//==================================================================================

- (MacSVGDocumentWindowController *)windowController
{
    return [self.pathElementEditor.macSVGDocument macSVGDocumentWindowController];
}

- (DOMSelectionControlsManager *)selectionControlsManager
{
    return [self windowController].svgXMLDOMSelectionManager.domSelectionControlsManager;
}

- (BOOL)isSelectingVertices
{
    return self.multiVertexMode && ([self.pathElementEditor.macSVGPluginCallbacks currentToolMode] == toolModePlugin);
}

//==================================================================================
//	beginEditingElement, endEditingElement and webViewReloaded
//==================================================================================

- (void)beginEditingElement
{
    NSString * macsvgid = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    if ([macsvgid isEqualToString:editingMacsvgid] == NO)
    {
        editingMacsvgid = macsvgid;
        self.selectedPointKeys = [NSMutableSet set];
        self.multiVertexMode = NO;
    }
    [self webViewReloaded];
}

- (void)endEditingElement
{
    self.pickingCenter = NO;
    [[self selectionControlsManager] removeMacsvgTopGroupChildByID:CenterGroupID];
    [[self selectionControlsManager] removeMacsvgTopGroupChildByID:VertexGroupID];
}

- (void)webViewReloaded
{
    self.pickingCenter = NO;

    if ([self isSelectingVertices])
    {
        [self hideEditingHandles];
        [self drawVertexOverlay];
    }
    [self updateCenterControls];
}

- (void)hideEditingHandles
{
    [[self selectionControlsManager] removeDOMSelectionRectsAndHandles];
    [[self windowController].svgWebKitController.domMouseEventsController.svgPathEditor removePathHandles];
}

// the reverse of hideEditingHandles
- (void)restoreEditingHandles
{
    [[self selectionControlsManager] makeDOMSelectionRects];

    // name the element here; the selection manager has none after the handles were removed
    NSString * macsvgid = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    [[self selectionControlsManager] makeDOMSelectionHandles:
            [self.pathElementEditor.macSVGPluginCallbacks domElementForMacsvgid:macsvgid]];
    [self updateCenterMarker];
}

//==================================================================================
//	toggleMultiVertexSelect
//==================================================================================

- (void)toggleMultiVertexSelect
{
    if ([self isSelectingVertices])
    {
        // the selection is kept for Transform Selected Path Points
        self.multiVertexMode = NO;
        [[self selectionControlsManager] removeMacsvgTopGroupChildByID:VertexGroupID];
        [self.pathElementEditor.macSVGPluginCallbacks setToolMode:toolModeArrowCursor];
        [self restoreEditingHandles];
    }
    else
    {
        self.multiVertexMode = YES;
        [self.pathElementEditor.macSVGPluginCallbacks beginPluginEditorToolMode];
        [self hideEditingHandles];
        [self drawVertexOverlay];
    }
    [self updateStatus];
}

//==================================================================================
//	drawVertexOverlay
//==================================================================================

- (DOMElement *)svgElementNamed:(NSString *)name attributes:(NSDictionary *)attributes
{
    DOMDocument * domDocument = ((WebView *)[self.pathElementEditor.macSVGPluginCallbacks svgWebView]).mainFrame.DOMDocument;
    DOMElement * element = [domDocument createElementNS:SVGNamespace qualifiedName:name];
    for (NSString * key in attributes)
    {
        [element setAttributeNS:NULL qualifiedName:key value:[attributes[key] description]];
    }
    return element;
}

- (DOMElement *)drawVertexOverlay
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    DOMSelectionControlsManager * manager = [self selectionControlsManager];
    [manager removeMacsvgTopGroupChildByID:VertexGroupID];

    NSArray * points = [self.pathElementEditor.macSVGPluginCallbacks
            pointsForPathSegmentsArray:[self pathSegmentsForElement:pathElement]];

    // forget points that no longer exist
    [self.selectedPointKeys intersectSet:[NSSet setWithArray:[points valueForKey:@"key"]]];

    NSString * chain = [self transformString:[self transformChainOfElement:pathElement]];
    DOMElement * group = [self svgElementNamed:@"g" attributes:@{@"id": VertexGroupID, @"transform": chain}];
    [manager setMacsvgTopGroupChild:group];

    float scale = [self.pathElementEditor.macSVGPluginCallbacks maxScaleForDOMElementHandles:group];
    NSString * lineWidth = [self numberString:scale];

    // lines from each Bezier control point to its anchor
    NSPoint previousEnd = NSZeroPoint;
    NSDictionary * control1 = nil;
    for (NSDictionary * point in points)
    {
        NSPoint location = NSMakePoint([point[@"x"] doubleValue], [point[@"y"] doubleValue]);
        NSString * kind = point[@"kind"];

        NSMutableArray * anchors = [NSMutableArray array];
        if ([kind isEqualToString:@"c1"])
        {
            control1 = point;
            [anchors addObject:@[[NSValue valueWithPoint:previousEnd], point]];
        }
        else if ([kind isEqualToString:@"c2"])
        {
            control1 = nil;
        }
        else
        {
            // c2, or a quadratic's single control point, also joins the end point
            for (NSDictionary * other in points)
            {
                if ([other[@"segment"] isEqual:point[@"segment"]] && [other[@"kind"] isEqualToString:@"c2"])
                {
                    [anchors addObject:@[[NSValue valueWithPoint:location], other]];
                }
            }
            if (control1 != nil)
            {
                [anchors addObject:@[[NSValue valueWithPoint:location], control1]];
                control1 = nil;
            }
            previousEnd = location;
        }

        for (NSArray * line in anchors)
        {
            NSPoint anchor = [line[0] pointValue];
            [group appendChild:[self svgElementNamed:@"line" attributes:@{@"x1": @(anchor.x), @"y1": @(anchor.y),
                    @"x2": line[1][@"x"], @"y2": line[1][@"y"], @"stroke": @"#7070ff", @"stroke-width": lineWidth,
                    @"pointer-events": @"none"}]];
        }
    }

    for (NSDictionary * point in points)
    {
        BOOL anchor = [point[@"kind"] isEqualToString:@"p"];
        BOOL selected = [self.selectedPointKeys containsObject:point[@"key"]];
        [group appendChild:[self svgElementNamed:@"circle" attributes:@{@"cx": point[@"x"], @"cy": point[@"y"],
                @"r": [self numberString:(anchor ? 5.0 : 3.5) * scale],
                @"fill": selected ? @"#ff2020" : (anchor ? @"#ffffff" : @"#c0c0ff"),
                @"stroke": selected ? @"#800000" : @"#2020c0", @"stroke-width": lineWidth,
                @"pointer-events": @"none"}]];
    }

    return group;
}

//==================================================================================
//	center of rotation, scaling and skewing
//==================================================================================

// "x, y" or "x y"
- (BOOL)parsePoint:(CGPoint *)point fromString:(NSString *)string
{
    NSScanner * scanner = [NSScanner scannerWithString:
            [string stringByReplacingOccurrencesOfString:@"," withString:@" "]];
    scanner.locale = nil;

    double x = 0, y = 0;
    if (([scanner scanDouble:&x] == NO) || ([scanner scanDouble:&y] == NO) || (scanner.atEnd == NO))
    {
        return NO;
    }
    *point = CGPointMake(x, y);
    return YES;
}

// the function uses the "Center x,y" field
- (BOOL)usesCenterField
{
    NSString * functionTitle = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;

    if ([functionTitle isEqualToString:@"Radial Duplicate Path"])
    {
        return YES;
    }

    if ([functionTitle isEqualToString:@"Transform Path Points"]
            || [functionTitle isEqualToString:@"Transform Selected Path Points"])
    {
        return [@[@"Scale", @"Rotate", @"Skew"] containsObject:self.choicePopUpButton.selectedItem.representedObject];
    }

    return NO;
}

// this older function has separate "Center x" and "Center y" fields
- (BOOL)usesSeparateCenterFields
{
    return [(self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem
            isEqualToString:@"Rotate Path Coordinates"];
}

- (BOOL)usesSpacingFields
{
    return [(self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem
            isEqualToString:@"Linear Duplicate Path"];
}

- (CGPoint)pathCenter
{
    NSRect bounds = [self boundsOfPointKeys:nil];
    return CGPointMake(NSMidX(bounds), NSMidY(bounds));
}

// the point shown by the crosshair, in the path's coordinates: the center that the
// function would use now, or where Linear Duplicate Path puts the first copy
- (BOOL)getCurrentCenter:(CGPoint *)center
{
    if ([self usesSpacingFields])
    {
        double direction = self.pathElementEditor.pathFunctionValue3.doubleValue * M_PI / 180.0;
        double spacing = self.extraValue.stringValue.doubleValue;
        CGPoint middle = [self pathCenter];
        *center = CGPointMake(middle.x + spacing * cos(direction), middle.y + spacing * sin(direction));
        return YES;
    }

    if ([self usesSeparateCenterFields])
    {
        *center = CGPointMake(self.pathElementEditor.pathFunctionValue1.doubleValue,
                self.pathElementEditor.pathFunctionValue2.doubleValue);
        return YES;
    }

    if ([self usesCenterField] == NO)
    {
        return NO;
    }

    if (self.extraValue.stringValue.length > 0)
    {
        return [self parsePoint:center fromString:self.extraValue.stringValue];
    }

    BOOL selectedOnly = [(self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem
            isEqualToString:@"Transform Selected Path Points"];
    if (selectedOnly && (self.selectedPointKeys.count == 0))
    {
        return NO;
    }

    NSRect bounds = [self boundsOfPointKeys:(selectedOnly ? self.selectedPointKeys : nil)];
    *center = CGPointMake(NSMidX(bounds), NSMidY(bounds));
    return YES;
}

- (void)updateCenterControls
{
    BOOL separate = [self usesSeparateCenterFields];
    BOOL spacing = [self usesSpacingFields];
    BOOL usesCenter = separate || spacing || [self usesCenterField];

    if ((usesCenter == NO) && [self isPickingCenter])
    {
        [self finishPickingCenter];
    }

    if (usesCenter && (self.pickCenterButton == nil))
    {
        NSButton * button = [NSButton buttonWithTitle:@"\u2316" target:self action:@selector(pickCenterButtonAction:)];
        button.bezelStyle = NSBezelStyleSmallSquare;
        button.toolTip = @"Set the center by clicking on the canvas";
        [button setAccessibilityLabel:@"Set center on canvas"];
        [self.pathElementEditor.pathFunctionValue2.superview addSubview:button];
        self.pickCenterButton = button;
    }
    self.pickCenterButton.hidden = !usesCenter;

    if (usesCenter)
    {
        NSTextField * field = separate ? self.pathElementEditor.pathFunctionValue2 : self.extraValue;
        NSRect frame = field.frame;
        CGFloat x = MIN(NSMaxX(frame) + 3.0, field.superview.bounds.size.width - 24.0);
        self.pickCenterButton.frame = NSMakeRect(x, frame.origin.y, 22.0, frame.size.height);
        self.pickCenterButton.autoresizingMask = field.autoresizingMask;

        self.pickCenterButton.toolTip = spacing ? @"Click where the center of the next copy should go"
                : @"Set the center by clicking on the canvas";
        [self.pickCenterButton setAccessibilityLabel:spacing ? @"Set next copy on canvas" : @"Set center on canvas"];

        // redraw the marker as the center is typed
        NSArray * fields = separate
                ? @[self.pathElementEditor.pathFunctionValue1, self.pathElementEditor.pathFunctionValue2]
                : (spacing ? @[self.pathElementEditor.pathFunctionValue3, self.extraValue] : @[self.extraValue]);
        for (NSTextField * textField in fields)
        {
            [[NSNotificationCenter defaultCenter] removeObserver:self
                    name:NSControlTextDidChangeNotification object:textField];
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(centerTextDidChange:)
                    name:NSControlTextDidChangeNotification object:textField];
        }
    }

    [self updateCenterMarker];
}

- (void)centerTextDidChange:(NSNotification *)notification
{
    [self updateCenterMarker];
}

// a crosshair on the canvas at the center
- (void)updateCenterMarker
{
    DOMSelectionControlsManager * manager = [self selectionControlsManager];
    [manager removeMacsvgTopGroupChildByID:CenterGroupID];

    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    BOOL separate = [self usesSeparateCenterFields];

    if (pathElement == nil)
    {
        return;
    }

    if ([self usesCenterField])
    {
        NSRect bounds = [self boundsOfPointKeys:nil];
        BOOL selectedOnly = [(self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem
                isEqualToString:@"Transform Selected Path Points"];
        if (selectedOnly)
        {
            bounds = [self boundsOfPointKeys:self.selectedPointKeys];
        }
        self.extraValue.placeholderString = (selectedOnly && (self.selectedPointKeys.count == 0)) ? @"auto"
                : [NSString stringWithFormat:@"auto: %.0f, %.0f", NSMidX(bounds), NSMidY(bounds)];
    }
    else if ((separate == NO) && ([self usesSpacingFields] == NO))
    {
        return;
    }

    CGPoint center = CGPointZero;
    if ([self getCurrentCenter:&center] == NO)
    {
        return;
    }

    NSString * chain = [self transformString:[self transformChainOfElement:pathElement]];
    DOMElement * group = [self svgElementNamed:@"g" attributes:@{@"id": CenterGroupID, @"transform": chain,
            @"pointer-events": @"none"}];
    [manager setMacsvgTopGroupChild:group];

    float scale = [self.pathElementEditor.macSVGPluginCallbacks maxScaleForDOMElementHandles:group];
    double arm = 11.0 * scale;

    if ([self usesSpacingFields])
    {
        CGPoint middle = [self pathCenter];
        [group appendChild:[self svgElementNamed:@"line" attributes:@{@"x1": @(middle.x), @"y1": @(middle.y),
                @"x2": @(center.x), @"y2": @(center.y), @"stroke": @"#e000a0",
                @"stroke-dasharray": [self numberString:4.0 * scale],
                @"stroke-width": [self numberString:scale]}]];
    }

    [group appendChild:[self svgElementNamed:@"circle" attributes:@{@"cx": @(center.x), @"cy": @(center.y),
            @"r": [self numberString:6.0 * scale], @"fill": @"none", @"stroke": @"#e000a0",
            @"stroke-width": [self numberString:1.5 * scale]}]];
    [group appendChild:[self svgElementNamed:@"line" attributes:@{@"x1": @(center.x - arm), @"y1": @(center.y),
            @"x2": @(center.x + arm), @"y2": @(center.y), @"stroke": @"#e000a0",
            @"stroke-width": [self numberString:scale]}]];
    [group appendChild:[self svgElementNamed:@"line" attributes:@{@"x1": @(center.x), @"y1": @(center.y - arm),
            @"x2": @(center.x), @"y2": @(center.y + arm), @"stroke": @"#e000a0",
            @"stroke-width": [self numberString:scale]}]];
}

- (BOOL)isPickingCenter
{
    return self.pickingCenter && ([self.pathElementEditor.macSVGPluginCallbacks currentToolMode] == toolModePlugin);
}

- (void)pickCenterButtonAction:(id)sender
{
    if ([self isPickingCenter])
    {
        [self finishPickingCenter];
        return;
    }

    resumeSelecting = [self isSelectingVertices];
    [self.pathElementEditor.macSVGPluginCallbacks beginPluginEditorToolMode];
    self.pickingCenter = YES;
    if (resumeSelecting == NO)
    {
        [self hideEditingHandles];
    }
    [self updateCenterMarker];
}

- (void)finishPickingCenter
{
    self.pickingCenter = NO;

    // go back to whatever the canvas was doing before
    if (resumeSelecting)
    {
        [self drawVertexOverlay];
    }
    else
    {
        [self.pathElementEditor.macSVGPluginCallbacks setToolMode:toolModeArrowCursor];
        [self restoreEditingHandles];
    }
}

- (void)handleCenterPickEvent:(DOMEvent *)event
{
    NSString * type = event.type;
    if (([type isEqualToString:@"mousedown"] || [type isEqualToString:@"mouseup"]) == NO)
    {
        return;
    }
    [event preventDefault];

    // the point is taken on mouseup, so the whole click is used up here
    DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
    if ([type isEqualToString:@"mousedown"] || (mouseEvent.button != 0))
    {
        return;
    }

    [self updateCenterMarker];
    DOMElement * group = [[self selectionControlsManager] getMacsvgTopGroupChildByID:CenterGroupID createIfNew:NO];
    if (group == nil)
    {
        // no center yet, so draw an empty group to get the matrix
        NSString * chain = [self transformString:[self transformChainOfElement:self.pathElementEditor.pluginTargetXMLElement]];
        group = [self svgElementNamed:@"g" attributes:@{@"id": CenterGroupID, @"transform": chain}];
        [[self selectionControlsManager] setMacsvgTopGroupChild:group];
    }

    CGAffineTransform toClient;
    if ([self getClientTransform:&toClient ofElement:group] == NO)
    {
        return;
    }

    NSPoint mouse = NSMakePoint(mouseEvent.clientX, mouseEvent.clientY);
    CGPoint center = CGPointApplyAffineTransform(NSPointToCGPoint(mouse), CGAffineTransformInvert(toClient));

    // a click near one of the path's points means that point exactly
    double best = 8.0;
    for (NSDictionary * point in [self.pathElementEditor.macSVGPluginCallbacks
            pointsForPathSegmentsArray:[self pathSegmentsForElement:self.pathElementEditor.pluginTargetXMLElement]])
    {
        CGPoint location = CGPointMake([point[@"x"] doubleValue], [point[@"y"] doubleValue]);
        CGPoint onScreen = CGPointApplyAffineTransform(location, toClient);
        double distance = hypot(onScreen.x - mouse.x, onScreen.y - mouse.y);
        if (distance <= best)
        {
            best = distance;
            center = location;
        }
    }

    NSString * xString = [self numberString:round(center.x * 100.0) / 100.0];
    NSString * yString = [self numberString:round(center.y * 100.0) / 100.0];

    if ([self usesSpacingFields])
    {
        CGPoint middle = [self pathCenter];
        double degrees = atan2(center.y - middle.y, center.x - middle.x) * 180.0 / M_PI;
        double distance = hypot(center.x - middle.x, center.y - middle.y);
        self.pathElementEditor.pathFunctionValue3.stringValue = [self numberString:round(degrees * 10.0) / 10.0];
        self.extraValue.stringValue = [self numberString:round(distance * 100.0) / 100.0];
    }
    else if ([self usesSeparateCenterFields])
    {
        self.pathElementEditor.pathFunctionValue1.stringValue = xString;
        self.pathElementEditor.pathFunctionValue2.stringValue = yString;
    }
    else
    {
        self.extraValue.stringValue = [NSString stringWithFormat:@"%@, %@", xString, yString];
    }

    [self finishPickingCenter];
    [self updateCenterMarker];
}

// the matrix from an element's coordinates to the web view's client coordinates, including zoom
- (BOOL)getClientTransform:(CGAffineTransform *)transform ofElement:(DOMElement *)element
{
    return [element getMacSVGScreenCTM:transform];
}

//==================================================================================
//	handleMultiVertexEvent:
//==================================================================================

- (void)handleMultiVertexEvent:(DOMEvent *)event
{
    NSString * type = event.type;
    BOOL down = [type isEqualToString:@"mousedown"];
    BOOL move = [type isEqualToString:@"mousemove"];
    BOOL up = [type isEqualToString:@"mouseup"];

    if (!(down || move || up))
    {
        return;
    }

    DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
    [event preventDefault];

    if ((down && (mouseEvent.button != 0)) || ((move || up) && (marqueeActive == NO)))
    {
        return;
    }

    DOMElement * group = [[self selectionControlsManager] getMacsvgTopGroupChildByID:VertexGroupID createIfNew:NO];
    if (group == nil)
    {
        group = [self drawVertexOverlay];
    }

    CGAffineTransform toClient;
    if ([self getClientTransform:&toClient ofElement:group] == NO)
    {
        return;
    }

    // getScreenCTM already includes the canvas zoom, so client coordinates are used as they are
    NSPoint mouse = NSMakePoint(mouseEvent.clientX, mouseEvent.clientY);

    NSArray * points = [self.pathElementEditor.macSVGPluginCallbacks
            pointsForPathSegmentsArray:[self pathSegmentsForElement:self.pathElementEditor.pluginTargetXMLElement]];

    NSPoint (^clientPoint)(NSDictionary *) = ^NSPoint(NSDictionary * point) {
        return NSPointFromCGPoint(CGPointApplyAffineTransform(
                CGPointMake([point[@"x"] doubleValue], [point[@"y"] doubleValue]), toClient));
    };

    if (down)
    {
        NSString * hitKey = nil;
        double best = 8.0;
        for (NSDictionary * point in points)
        {
            NSPoint location = clientPoint(point);
            double distance = hypot(location.x - mouse.x, location.y - mouse.y);
            if (distance <= best)       // later points are drawn on top
            {
                best = distance;
                hitKey = point[@"key"];
            }
        }

        if (hitKey != nil)
        {
            if ([self.selectedPointKeys containsObject:hitKey])
            {
                [self.selectedPointKeys removeObject:hitKey];
            }
            else
            {
                [self.selectedPointKeys addObject:hitKey];
            }
            [self drawVertexOverlay];
            [self updateStatus];
        }
        else
        {
            marqueeActive = YES;
            marqueeStart = mouse;
        }
        return;
    }

    NSRect box = NSMakeRect(MIN(mouse.x, marqueeStart.x), MIN(mouse.y, marqueeStart.y),
            fabs(mouse.x - marqueeStart.x), fabs(mouse.y - marqueeStart.y));

    if (up)
    {
        marqueeActive = NO;
        if ((box.size.width < 3) && (box.size.height < 3))
        {
            [self.selectedPointKeys removeAllObjects];      // a click on empty space
        }
        else
        {
            for (NSDictionary * point in points)
            {
                if (NSPointInRect(clientPoint(point), box))
                {
                    [self.selectedPointKeys addObject:point[@"key"]];
                }
            }
        }
        [self drawVertexOverlay];
        [self updateStatus];
        return;
    }

    // show the box while dragging, as a screen-aligned rectangle
    group = [self drawVertexOverlay];
    CGAffineTransform fromClient = CGAffineTransformInvert(toClient);
    NSMutableString * corners = [NSMutableString string];
    CGPoint clientCorners[4] = {
        CGPointMake(NSMinX(box), NSMinY(box)), CGPointMake(NSMaxX(box), NSMinY(box)),
        CGPointMake(NSMaxX(box), NSMaxY(box)), CGPointMake(NSMinX(box), NSMaxY(box))};
    for (int i = 0; i < 4; i++)
    {
        CGPoint corner = CGPointApplyAffineTransform(clientCorners[i], fromClient);
        [corners appendFormat:@"%f,%f ", corner.x, corner.y];
    }
    float scale = [self.pathElementEditor.macSVGPluginCallbacks maxScaleForDOMElementHandles:group];
    [group appendChild:[self svgElementNamed:@"polygon" attributes:@{@"points": corners,
            @"fill": @"rgba(80,80,255,0.12)", @"stroke": @"#2020c0",
            @"stroke-width": [self numberString:scale], @"pointer-events": @"none"}]];
}

//==================================================================================
//	reversePath
//==================================================================================

- (void)reversePath
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * reversedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            reversePathWithPathSegmentsArray:pathSegmentsArray];
    
    [self changePathSegments:reversedSegmentsArray];
}


//==================================================================================
//	mirrorPathHorizontally
//==================================================================================

- (void)mirrorPathHorizontally
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            mirrorPathHorizontallyWithPathSegmentsArray:pathSegmentsArray];
    
    for (PathSegment * flippedSegment in flippedSegmentsArray)
    {
        [pathSegmentsArray addObject:flippedSegment];
    }

    [self changePathSegments:pathSegmentsArray];
}

//==================================================================================
//	mirrorPathVertically
//==================================================================================

- (void)mirrorPathVertically
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            mirrorPathVerticallyWithPathSegmentsArray:pathSegmentsArray];
    
    for (PathSegment * flippedSegment in flippedSegmentsArray)
    {
        [pathSegmentsArray addObject:flippedSegment];
    }

    [self changePathSegments:pathSegmentsArray];
}

//==================================================================================
//	flipPathHorizontally
//==================================================================================

- (void)flipPathHorizontally
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            flipPathHorizontallyWithPathSegmentsArray:pathSegmentsArray];
    
    [self changePathSegments:flippedSegmentsArray];
}


//==================================================================================
//	flipPathVertically
//==================================================================================

- (void)flipPathVertically
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            flipPathVerticallyWithPathSegmentsArray:pathSegmentsArray];
    
    [self changePathSegments:flippedSegmentsArray];
}

//==================================================================================
//	scalePathCoordinates
//==================================================================================

- (void)scalePathCoordinates
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    float scaleX = (self.pathElementEditor.pathFunctionValue1).floatValue;
    float scaleY = (self.pathElementEditor.pathFunctionValue2).floatValue;
    
    NSMutableArray * scaledSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            scalePathCoordinatesWithPathSegmentsArray:pathSegmentsArray
            scaleX:scaleX scaleY:scaleY];
    
    [self changePathSegments:scaledSegmentsArray];
}

//==================================================================================
//	rotatePathCoordinates
//==================================================================================

- (void)rotatePathCoordinates
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    float rotateX = (self.pathElementEditor.pathFunctionValue1).floatValue;
    float rotateY = (self.pathElementEditor.pathFunctionValue2).floatValue;
    float degrees = (self.pathElementEditor.pathFunctionValue3).floatValue;
    
    NSMutableArray * rotatedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            rotatePathCoordinatesWithPathSegmentsArray:pathSegmentsArray
            x:rotateX y:rotateY degrees:degrees];
    
    [self changePathSegments:rotatedSegmentsArray];
}

//==================================================================================
//	rotatePathSegmentsLeft
//==================================================================================

- (void)rotatePathSegmentsLeft
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * rotatedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            rotateSegmentsWithPathSegmentsArray:pathSegmentsArray offset:-1];
    
    [self changePathSegments:rotatedSegmentsArray];
}

//==================================================================================
//	rotatePathSegmentsRight
//==================================================================================

- (void)rotatePathSegmentsRight
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * rotatedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            rotateSegmentsWithPathSegmentsArray:pathSegmentsArray offset:1];
    
    [self changePathSegments:rotatedSegmentsArray];
}



@end

#pragma clang diagnostic pop
