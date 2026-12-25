//
//  AnimateMotionElementEditor.h
//  AnimateMotionElementEditor
//
//  Created by Douglas Ward on 8/26/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/AnimationElementEditor.h>

@interface AnimateMotionElementEditor : AnimationElementEditor
{
    IBOutlet NSTabView * animateMotionTabView;
    IBOutlet NSTextField * pathTextField;
    IBOutlet NSComboBox * pathRotateComboBox;
    IBOutlet NSPopUpButton * mpathPopUpButton;
    IBOutlet NSComboBox * mpathRotateComboBox;
}

@end
