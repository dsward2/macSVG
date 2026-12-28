//
//  PointsAttributeEditor.h
//  PointsAttributeEditor
//
//  Created by Douglas Ward on 9/10/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/MacSVGPlugin.h>

@interface PointsAttributeEditor : MacSVGPlugin <NSTextFieldDelegate>
{
    IBOutlet NSTableView * pointsTableView;

    IBOutlet NSButton * cancelButton;
    IBOutlet NSButton * applyChangesButton;

    IBOutlet NSButton * highlightSelectedPointCheckbox;
    IBOutlet NSColorWell * highlightColorWell;
    IBOutlet NSButton * highlightUseCustomStrokeWidthCheckbox;
    IBOutlet NSTextField * highlightStrokeWidthTextField;

    NSString * loadedPointsString;     // the attribute that the rows were made from
    NSArray * loadedPointsArray;       // the rows without changes that are not applied yet
}
@property (strong) NSMutableArray * pointsArray;

- (IBAction)cancelButtonAction:(id)sender;
- (IBAction)applyChangesButtonAction:(id)sender;

- (IBAction)addPointsRow:(id)sender;
- (IBAction)deletePointsRow:(id)sender;

@end
