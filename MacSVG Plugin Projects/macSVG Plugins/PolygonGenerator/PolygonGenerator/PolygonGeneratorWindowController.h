//
//  PolygonGeneratorWindowController.h
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

@class PolygonGenerator;

@interface PolygonGeneratorWindowController : NSWindowController <NSWindowDelegate, NSTextFieldDelegate, WKNavigationDelegate>
{
    __weak IBOutlet PolygonGenerator * polygonGenerator;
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

    NSMutableArray * steppers;    // NSStepper next to each numeric field; the field is in stepperFields
    NSMutableArray * stepperFields;
    NSColorWell * fillColorWell;
    NSColorWell * strokeColorWell;
    BOOL previewLoaded;           // the preview page has finished loading
    NSButton * previewHandButton;
    WKWebView * previewWebView;     // created in code, to the right of the fields
    NSTextField * countsLabel;      // under the preview: how many path commands or points the shape has
    NSInteger currentShape;
    NSMutableDictionary * valuesForShape;    // each shape keeps its own size settings
}

- (void)prepareForDisplay;

- (IBAction)shapePopUpButtonAction:(id)sender;
- (IBAction)generateButtonAction:(id)sender;
- (IBAction)cancelButtonAction:(id)sender;

@end
