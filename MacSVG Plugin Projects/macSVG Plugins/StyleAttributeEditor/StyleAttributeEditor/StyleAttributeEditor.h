//
//  StyleAttributeEditor.h
//  StyleAttributeEditor
//
//  Created by Douglas Ward on 1/2/17.
//  Copyright © 2017 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/MacSVGPlugin.h>

@interface StyleAttributeEditor : MacSVGPlugin <NSTableViewDelegate, NSTableViewDataSource, NSTextFieldDelegate>
{
    IBOutlet NSTableView * stylePropertiesTableView;

    IBOutlet NSButton * cancelButton;
    IBOutlet NSButton * applyChangesButton;
    IBOutlet NSComboBox * propertyNameComboBox;
    IBOutlet NSComboBox * propertyValueComboBox;

    NSString * loadedStyleString;      // the attribute that the rows were made from
    NSArray * loadedStylePropertiesArray;      // the rows without changes that are not applied yet
}
@property (strong) NSMutableArray * stylePropertiesArray;
@property (strong) NSDictionary * cssPropertiesDictionary;

@property (strong) NSArray * styleNamesComboArray;
@property (strong) NSArray * styleValuesComboArray;

@property (strong) NSMutableArray * webColorsArray;

- (IBAction)cancelButtonAction:(id)sender;
- (IBAction)applyChangesButtonAction:(id)sender;

- (IBAction)addStylePropertyRow:(id)sender;
- (IBAction)deleteStylePropertyRow:(id)sender;


@end
