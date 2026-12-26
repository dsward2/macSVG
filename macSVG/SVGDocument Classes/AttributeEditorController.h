//
//  AttributeEditorController.h
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGDocumentObjects.h"

@class EditorUIFrameController;
@class MacSVGAttributesPaneController;

@interface AttributeEditorController : NSObject <MacSVGDocumentObject>
{
    __weak EditorUIFrameController * editorUIFrameController;
    NSView * attributeEditorView;
    NSTextView * attributeEditorTextView;
}

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here

-(void)setEnabled:(BOOL)enabled;
-(void)reloadData;
-(void)attributesDidChange;     // shows the new value, for example after Undo

- (IBAction)saveChangesButtonAction:(id)sender;
- (IBAction)revertButtonAction:(id)sender;

@end
