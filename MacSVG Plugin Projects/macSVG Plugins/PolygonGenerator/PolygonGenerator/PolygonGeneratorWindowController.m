//
//  PolygonGeneratorWindowController.m
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "PolygonGeneratorWindowController.h"
#import "PolygonGenerator.h"

@implementation PolygonGeneratorWindowController

- (void)prepareForDisplay
{
    NSPoint center = [polygonGenerator documentCenter];
    centerXTextField.stringValue = [NSString stringWithFormat:@"%g", center.x];
    centerYTextField.stringValue = [NSString stringWithFormat:@"%g", center.y];
    [self shapePopUpButtonAction:self];
}

- (BOOL)isStar
{
    return shapePopUpButton.indexOfSelectedItem == 1;
}

- (IBAction)shapePopUpButtonAction:(id)sender
{
    innerRadiusTextField.enabled = [self isStar];
    sidesLabel.stringValue = [self isStar] ? @"Points:" : @"Sides:";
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
    double sides, radius, innerRadius = 0, centerX, centerY, rotation, strokeWidth;

    if (![self readNumber:&sides fromTextField:sidesTextField] || sides != floor(sides) || sides < 3 || sides > 360)
    {
        [self showError:[self isStar] ? @"Points must be a whole number from 3 to 360."
                : @"Sides must be a whole number from 3 to 360."];
        return;
    }
    if (![self readNumber:&radius fromTextField:radiusTextField] || radius <= 0)
    {
        [self showError:@"Radius must be a number greater than zero."];
        return;
    }
    if ([self isStar] && (![self readNumber:&innerRadius fromTextField:innerRadiusTextField] || innerRadius <= 0))
    {
        [self showError:@"Inner radius must be a number greater than zero."];
        return;
    }
    if (![self readNumber:&centerX fromTextField:centerXTextField] ||
            ![self readNumber:&centerY fromTextField:centerYTextField] ||
            ![self readNumber:&rotation fromTextField:rotationTextField])
    {
        [self showError:@"Center X, Center Y and Rotation must be numbers."];
        return;
    }
    if (![self readNumber:&strokeWidth fromTextField:strokeWidthTextField] || strokeWidth < 0)
    {
        [self showError:@"Stroke width must be zero or a positive number."];
        return;
    }

    NSString * fill = fillTextField.stringValue.length > 0 ? fillTextField.stringValue : @"none";
    NSString * stroke = strokeTextField.stringValue.length > 0 ? strokeTextField.stringValue : @"none";

    NSString * points = [PolygonGenerator pointsStringForSides:(NSInteger)sides star:[self isStar]
            center:NSMakePoint(centerX, centerY) radius:radius innerRadius:innerRadius rotation:rotation];

    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseOK];

    [self.window close];

    [polygonGenerator createPolygonWithPoints:points fill:fill stroke:stroke
            strokeWidth:[NSString stringWithFormat:@"%g", strokeWidth]];
}

- (IBAction)cancelButtonAction:(id)sender
{
    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseCancel];

    [self.window close];
}

@end
