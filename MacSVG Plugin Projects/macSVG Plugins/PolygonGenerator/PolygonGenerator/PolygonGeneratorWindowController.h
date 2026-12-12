//
//  PolygonGeneratorWindowController.h
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>

@class PolygonGenerator;

@interface PolygonGeneratorWindowController : NSWindowController <NSWindowDelegate>
{
    IBOutlet PolygonGenerator * polygonGenerator;
    IBOutlet NSPopUpButton * shapePopUpButton;
    IBOutlet NSTextField * sidesLabel;
    IBOutlet NSTextField * sidesTextField;
    IBOutlet NSTextField * radiusTextField;
    IBOutlet NSTextField * innerRadiusTextField;
    IBOutlet NSTextField * centerXTextField;
    IBOutlet NSTextField * centerYTextField;
    IBOutlet NSTextField * rotationTextField;
    IBOutlet NSTextField * fillTextField;
    IBOutlet NSTextField * strokeTextField;
    IBOutlet NSTextField * strokeWidthTextField;
}

- (void)prepareForDisplay;

- (IBAction)shapePopUpButtonAction:(id)sender;
- (IBAction)generateButtonAction:(id)sender;
- (IBAction)cancelButtonAction:(id)sender;

@end
