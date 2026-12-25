//
//  AnimateElementEditor.h
//  AnimateElementEditor
//
//  Created by Douglas Ward on 9/4/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/AnimationElementEditor.h>

@interface AnimateElementEditor : AnimationElementEditor
{
    IBOutlet NSPopUpButton * attributeTypePopUpButton;
    IBOutlet NSComboBox * attributeNameComboBox;
    IBOutlet NSTabView * animateElementTabView;
}

@end
