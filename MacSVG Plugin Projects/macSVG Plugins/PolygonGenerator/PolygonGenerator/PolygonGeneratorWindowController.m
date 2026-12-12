//
//  PolygonGeneratorWindowController.m
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "PolygonGeneratorWindowController.h"
#import "PolygonGenerator.h"

// Order matches the items of the Shape pop-up
typedef NS_ENUM(NSInteger, PolygonGeneratorShape) {
    PolygonShape,
    StarShape,
    GearShape,
    SpiralShape,
    HexagonGridShape,
    ArrowShape,
    DoubleArrowShape,
    CrossShape,
    HeartShape
};

@implementation PolygonGeneratorWindowController

- (void)prepareForDisplay
{
    NSPoint center = [polygonGenerator documentCenter];
    centerXTextField.stringValue = [NSString stringWithFormat:@"%g", center.x];
    centerYTextField.stringValue = [NSString stringWithFormat:@"%g", center.y];
    [self showShape];
}

- (NSArray *)defaultValuesForShape:(NSInteger)shape
{
    // the four size fields, from top to bottom
    switch (shape)
    {
        case StarShape:        return @[@"5", @"50", @"25", @""];
        case GearShape:        return @[@"12", @"50", @"40", @"12"];
        case SpiralShape:      return @[@"3", @"50", @"0", @""];
        case HexagonGridShape: return @[@"5", @"20", @"2", @"4"];
        case ArrowShape:       return @[@"40", @"120", @"20", @"60"];
        case DoubleArrowShape: return @[@"35", @"140", @"20", @"60"];
        case CrossShape:       return @[@"30", @"50", @"", @""];
        case HeartShape:       return @[@"90", @"100", @"", @""];
        default:               return @[@"6", @"50", @"25", @""];
    }
}

- (NSArray *)sizeFields
{
    return @[sidesTextField, radiusTextField, innerRadiusTextField, extraTextField];
}

// Labels and enables the fields for the selected shape
- (void)showShape
{
    NSInteger shape = shapePopUpButton.indexOfSelectedItem;
    currentShape = shape;

    sidesLabel.stringValue = @[@"Sides:", @"Points:", @"Teeth:", @"Turns:", @"Columns:",
            @"Head length:", @"Head length:", @"Arm width:", @"Height:"][shape];
    radiusLabel.stringValue = @[@"Radius:", @"Radius:", @"Outer radius:", @"Outer radius:", @"Cell radius:",
            @"Length:", @"Length:", @"Radius:", @"Width:"][shape];
    innerRadiusLabel.stringValue = @[@"Inner radius:", @"Inner radius:", @"Root radius:", @"Start radius:", @"Gap:",
            @"Shaft width:", @"Shaft width:", @"", @""][shape];
    innerRadiusTextField.enabled = (shape != PolygonShape);

    BOOL hasInner = (shape != CrossShape && shape != HeartShape);
    innerRadiusLabel.hidden = !hasInner;
    innerRadiusTextField.hidden = !hasInner;

    BOOL isArrow = (shape == ArrowShape || shape == DoubleArrowShape);
    BOOL hasExtra = (shape == GearShape || shape == HexagonGridShape || isArrow);
    extraLabel.stringValue = isArrow ? @"Head width:" :
            ((shape == HexagonGridShape) ? @"Rows:" : @"Hole radius:");
    extraLabel.hidden = !hasExtra;
    extraTextField.hidden = !hasExtra;

    fillTextField.enabled = (shape != SpiralShape);    // a spiral is an open line
}

- (IBAction)shapePopUpButtonAction:(id)sender
{
    if (valuesForShape == NULL)
    {
        valuesForShape = [NSMutableDictionary dictionary];
    }
    valuesForShape[@(currentShape)] = [[self sizeFields] valueForKey:@"stringValue"];

    NSInteger shape = shapePopUpButton.indexOfSelectedItem;
    NSArray * values = valuesForShape[@(shape)];
    if (values == NULL)
    {
        values = [self defaultValuesForShape:shape];
    }
    NSArray * fields = [self sizeFields];
    for (NSInteger i = 0; i < (NSInteger)fields.count; i++)
    {
        [fields[i] setStringValue:values[i]];
    }

    [self showShape];
}

// Returns NO unless the whole field is one finite number
- (BOOL)readNumber:(double *)value fromTextField:(NSTextField *)textField
{
    NSString * string = [textField.stringValue stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSScanner * scanner = [NSScanner scannerWithString:string];
    return [scanner scanDouble:value] && scanner.atEnd && isfinite(*value);
}

- (void)showError:(NSString *)message
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = message;
    [alert runModal];
}

- (IBAction)generateButtonAction:(id)sender
{
    NSInteger shape = shapePopUpButton.indexOfSelectedItem;
    double count, radius, inner = 0, extra = 0, centerX, centerY, rotation, strokeWidth;

    BOOL countIsNumber = [self readNumber:&count fromTextField:sidesTextField];
    BOOL radiusIsValid = [self readNumber:&radius fromTextField:radiusTextField] && radius > 0;
    BOOL innerIsNumber = (shape == PolygonShape || shape == CrossShape || shape == HeartShape) ||
            [self readNumber:&inner fromTextField:innerRadiusTextField];
    BOOL extraIsNumber = extraTextField.hidden || [self readNumber:&extra fromTextField:extraTextField];
    BOOL countIsWhole = countIsNumber && count == floor(count);

    NSString * error = NULL;
    switch (shape)
    {
        case SpiralShape:
            if (!countIsNumber || count < 0.25 || count > 100)
                error = @"Turns must be a number from 0.25 to 100.";
            break;
        case HexagonGridShape:
            if (!countIsWhole || count < 1 || count > 100 || !extraIsNumber || extra != floor(extra) ||
                    extra < 1 || extra > 100)
                error = @"Columns and Rows must be whole numbers from 1 to 100.";
            else if (count * extra > 2500)
                error = @"A grid can have at most 2500 hexagons.";
            break;
        case ArrowShape:
        case DoubleArrowShape:
            if (!countIsNumber || count <= 0)
                error = @"Head length must be a number greater than zero.";
            break;
        case CrossShape:
            if (!countIsNumber || count <= 0)
                error = @"Arm width must be a number greater than zero.";
            break;
        case HeartShape:
            if (!countIsNumber || count <= 0)
                error = @"Height must be a number greater than zero.";
            break;
        default:
            if (!countIsWhole || count < 3 || count > 360)
                error = [NSString stringWithFormat:@"%@ must be a whole number from 3 to 360.",
                        @[@"Sides", @"Points", @"Teeth"][shape]];
            break;
    }

    if (error == NULL && !radiusIsValid)
    {
        error = [NSString stringWithFormat:@"%@ must be a number greater than zero.",
                [radiusLabel.stringValue stringByReplacingOccurrencesOfString:@":" withString:@""]];
    }
    if (error == NULL)
    {
        if (shape == StarShape && (!innerIsNumber || inner <= 0))
            error = @"Inner radius must be a number greater than zero.";
        else if (shape == GearShape && (!innerIsNumber || inner <= 0 || inner >= radius))
            error = @"Root radius must be greater than zero and less than the outer radius.";
        else if (shape == GearShape && (!extraIsNumber || extra < 0 || extra >= inner))
            error = @"Hole radius must be zero or more, and less than the root radius.";
        else if (shape == SpiralShape && (!innerIsNumber || inner < 0 || inner >= radius))
            error = @"Start radius must be zero or more, and less than the outer radius.";
        else if (shape == HexagonGridShape && (!innerIsNumber || inner < 0))
            error = @"Gap must be zero or a positive number.";
        else if (shape == ArrowShape && count > radius)
            error = @"Head length cannot be more than the length.";
        else if (shape == DoubleArrowShape && count * 2 > radius)
            error = @"Head length cannot be more than half the length.";
        else if ((shape == ArrowShape || shape == DoubleArrowShape) && (!innerIsNumber || inner <= 0))
            error = @"Shaft width must be a number greater than zero.";
        else if ((shape == ArrowShape || shape == DoubleArrowShape) && (!extraIsNumber || extra < inner))
            error = @"Head width must be a number no less than the shaft width.";
        else if (shape == CrossShape && count >= radius * 2)
            error = @"Arm width must be less than twice the radius.";
    }
    if (error == NULL && (![self readNumber:&centerX fromTextField:centerXTextField] ||
            ![self readNumber:&centerY fromTextField:centerYTextField] ||
            ![self readNumber:&rotation fromTextField:rotationTextField]))
    {
        error = @"Center X, Center Y and Rotation must be numbers.";
    }
    if (error == NULL && (![self readNumber:&strokeWidth fromTextField:strokeWidthTextField] || strokeWidth < 0))
    {
        error = @"Stroke width must be zero or a positive number.";
    }
    if (error != NULL)
    {
        [self showError:error];
        return;
    }

    NSString * fill = fillTextField.stringValue.length > 0 ? fillTextField.stringValue : @"none";
    NSString * stroke = strokeTextField.stringValue.length > 0 ? strokeTextField.stringValue : @"none";
    NSString * strokeWidthString = [NSString stringWithFormat:@"%g", strokeWidth];
    NSPoint center = NSMakePoint(centerX, centerY);

    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseOK];

    [self.window close];

    if (shape == GearShape)
    {
        NSString * path = [PolygonGenerator gearPathStringWithTeeth:(NSInteger)count center:center
                radius:radius rootRadius:inner holeRadius:extra rotation:rotation];
        [polygonGenerator createPathWithPathString:path evenOdd:(extra > 0) fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
    else if (shape == SpiralShape)
    {
        NSString * path = [PolygonGenerator spiralPathStringWithTurns:count center:center
                radius:radius startRadius:inner rotation:rotation];
        [polygonGenerator createPathWithPathString:path evenOdd:NO fill:@"none" stroke:stroke
                strokeWidth:strokeWidthString];
    }
    else if (shape == HexagonGridShape)
    {
        NSArray * cells = [PolygonGenerator hexagonGridPointsStringsWithColumns:(NSInteger)count
                rows:(NSInteger)extra center:center radius:radius gap:inner rotation:rotation];
        [polygonGenerator createGroupWithPointsStrings:cells fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
    else if (shape == ArrowShape || shape == DoubleArrowShape)
    {
        NSString * points = [PolygonGenerator arrowPointsStringWithCenter:center length:radius headLength:count
                shaftWidth:inner headWidth:extra doubleHeaded:(shape == DoubleArrowShape) rotation:rotation];
        [polygonGenerator createPolygonWithPoints:points fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
    else if (shape == CrossShape)
    {
        NSString * points = [PolygonGenerator crossPointsStringWithCenter:center radius:radius
                armWidth:count rotation:rotation];
        [polygonGenerator createPolygonWithPoints:points fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
    else if (shape == HeartShape)
    {
        NSString * path = [PolygonGenerator heartPathStringWithCenter:center width:radius
                height:count rotation:rotation];
        [polygonGenerator createPathWithPathString:path evenOdd:NO fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
    else
    {
        NSString * points = [PolygonGenerator pointsStringForSides:(NSInteger)count star:(shape == StarShape)
                center:center radius:radius innerRadius:inner rotation:rotation];
        [polygonGenerator createPolygonWithPoints:points fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
}

- (IBAction)cancelButtonAction:(id)sender
{
    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseCancel];

    [self.window close];
}

@end
