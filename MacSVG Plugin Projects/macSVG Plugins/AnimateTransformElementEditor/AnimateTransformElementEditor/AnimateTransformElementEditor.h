//
//  AnimateTransformElementEditor.h
//  AnimateTransformElementEditor
//
//  Created by Douglas Ward on 9/1/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/AnimationElementEditor.h>

@interface AnimateTransformElementEditor : AnimationElementEditor
{
    IBOutlet NSPopUpButton * typePopUpButton;
    IBOutlet NSStepper * durStepper;
    IBOutlet NSTabView * animateTransformTabView;
}

- (IBAction)typePopupButtonAction:(id)sender;

- (IBAction)attributeDurStepperAction:(id)sender;

@end
