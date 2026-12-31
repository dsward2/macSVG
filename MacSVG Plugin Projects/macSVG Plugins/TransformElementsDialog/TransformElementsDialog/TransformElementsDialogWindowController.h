//
//  TransformElementsDialogWindowController.h
//  TransformElementsDialog
//
//  Created by Douglas Ward on 8/10/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>

@class TransformElementsDialog;
@class ProportionalLinkView;

@interface TransformElementsDialogWindowController : NSWindowController <NSTextFieldDelegate>
{
    __weak IBOutlet TransformElementsDialog * transformElementsDialog;
    
    IBOutlet NSPopUpButton * transformPopUpButton;
    
    IBOutlet NSTextField * textLabel1;
    IBOutlet NSTextField * textLabel2;
    IBOutlet NSTextField * textLabel3;
    
    IBOutlet NSTextField * textValue1;
    IBOutlet NSTextField * textValue2;
    IBOutlet NSTextField * textValue3;

    IBOutlet NSTextField * transformNotes;
    
    IBOutlet NSButton * applyButton;
    IBOutlet NSButton * cancelButton;

    NSButton * proportionalCheckbox;                // for Scale: x and y change together
    ProportionalLinkView * proportionalLinkView;
    NSPoint scaleProportion;                        // the x and y that give the proportion
}

- (IBAction)transformPopUpButtonAction:(id)sender;
- (IBAction)applyButtonAction:(id)sender;
- (IBAction)cancelButtonAction:(id)sender;

@end
