//
//  PolygonGeneratorWindowController.h
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

@class PolygonGenerator;

@interface PolygonGeneratorWindowController : NSWindowController <NSWindowDelegate, NSTextFieldDelegate>
{
    IBOutlet PolygonGenerator * polygonGenerator;
    IBOutlet NSPopUpButton * shapePopUpButton;
    IBOutlet NSTextField * sidesLabel;
    IBOutlet NSTextField * sidesTextField;
    IBOutlet NSTextField * radiusLabel;
    IBOutlet NSTextField * radiusTextField;
    IBOutlet NSTextField * innerRadiusLabel;
    IBOutlet NSTextField * innerRadiusTextField;
    IBOutlet NSTextField * extraLabel;
    IBOutlet NSTextField * extraTextField;
    IBOutlet NSTextField * centerXTextField;
    IBOutlet NSTextField * centerYTextField;
    IBOutlet NSTextField * rotationTextField;
    IBOutlet NSTextField * fillTextField;
    IBOutlet NSTextField * strokeTextField;
    IBOutlet NSTextField * strokeWidthTextField;

    WebView * previewWebView;     // created in code, to the right of the fields
    NSInteger currentShape;
    NSMutableDictionary * valuesForShape;    // each shape keeps its own size settings
}

- (void)prepareForDisplay;

- (IBAction)shapePopUpButtonAction:(id)sender;
- (IBAction)generateButtonAction:(id)sender;
- (IBAction)cancelButtonAction:(id)sender;

@end
