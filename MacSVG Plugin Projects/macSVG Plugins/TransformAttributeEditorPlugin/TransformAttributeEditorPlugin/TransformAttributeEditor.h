//
//  TransformAttributeEditor.h
//  TransformAttributeEditor
//
//  Created by Douglas Ward on 1/26/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "MacSVGPlugin/MacSVGPlugin.h"

@class DOMEvent;
@class DOMNode;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface TransformAttributeEditor : MacSVGPlugin <NSTableViewDelegate, NSTableViewDataSource>
{
    IBOutlet NSButton * translateToolButton;
    IBOutlet NSButton * scaleToolButton;
    IBOutlet NSButton * rotateToolButton;
    IBOutlet NSButton * skewXToolButton;
    IBOutlet NSButton * skewYToolButton;
    
    IBOutlet NSTextField * label1TextField;
    IBOutlet NSTextField * label2TextField;
    IBOutlet NSTextField * label3TextField;
    IBOutlet NSTextField * label4TextField;
    IBOutlet NSTextField * label5TextField;
    IBOutlet NSTextField * label6TextField;
    
    IBOutlet NSTextField * value1TextField;
    IBOutlet NSTextField * value2TextField;
    IBOutlet NSTextField * value3TextField;
    IBOutlet NSTextField * value4TextField;
    IBOutlet NSTextField * value5TextField;
    IBOutlet NSTextField * value6TextField;
    
    IBOutlet NSStepper * value1Stepper;
    IBOutlet NSStepper * value2Stepper;
    IBOutlet NSStepper * value3Stepper;
    IBOutlet NSStepper * value4Stepper;
    IBOutlet NSStepper * value5Stepper;
    IBOutlet NSStepper * value6Stepper;

    IBOutlet NSButton * functionButton;

    NSButton * proportionalScaleCheckbox;           // for a scale: x and y change together
    ProportionalLinkView * proportionalLinkView;
    NSPoint scaleProportion;                        // the x and y that give the proportion
    
    IBOutlet NSTableView * transformsTableView;

    NSGridView * matrixGrid;
    NSDictionary<NSString *, NSTextField *> * matrixFields;     // by the keys of a matrix in transformsArray
        
    NSUInteger currentTransformToolMode;
    BOOL selectingExistingRow;
    
    BOOL selectionHandleClicked;
    NSString * handle_orientation;  // static string, e.g. @"topLeft"
    id dragGesture;         // the same object from mouse down to mouse up, for one Undo step
    BOOL settingAttribute;
    
    // state of a handle drag, recorded at mouse down
    BOOL transformDragActive;
    BOOL draggingRotationCenter;
    NSInteger dragRow;
    NSDictionary * dragStartDictionary;
    CGAffineTransform dragPageToOperation;
    CGPoint dragStartPoint;
    CGPoint dragHandlePoint;
    BOOL dragChangesX;
    BOOL dragChangesY;
    
    float domElementCurrentScale;    // acquired from callWebScriptMethod:@"currentScale"

    
    BOOL settingToolButton;
}

@property(strong) NSMutableArray * transformsArray;
@property(strong) NSDictionary * validElementsForTransformDictionary;


- (void) handlePluginEvent:(DOMEvent *)event;
- (void)notifyHostOfTransformToolMode;
- (void)selectExistingTransformRowForFunction:(NSString *)function;
- (NSInteger)currentTransformToolModeNumber;
- (void)selectTransformToolMode:(NSInteger)mode;

- (IBAction)transformToolTextFieldAction:(id)sender;
- (IBAction)transformToolStepperAction:(id)sender;
- (IBAction)transformToolButtonAction:(id)sender;
- (IBAction)transformToolDeleteButtonAction:(id)sender;

- (IBAction)functionButtonAction:(id)sender;

@end

#pragma clang diagnostic pop
