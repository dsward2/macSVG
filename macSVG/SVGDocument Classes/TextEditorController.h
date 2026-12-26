//
//  TextEditorController.h
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>

@class EditorUIFrameController;
@class MacSVGAttributesPaneController;

@interface TextEditorController : NSObject
{
    IBOutlet EditorUIFrameController * editorUIFrameController;
    NSView * textEditorView;
    NSTextView * textEditorTextView;
}

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here

-(void)setEnabled:(BOOL)enabled;
-(void)reloadData;

- (IBAction)saveChangesButtonAction:(id)sender;
- (IBAction)revertButtonAction:(id)sender;

@end
