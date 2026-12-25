//
//  AnimationElementEditor.h
//  MacSVGPlugin
//
//  The common part of the editors for <animate>, <animateMotion> and <animateTransform>. The panel shows the
//  attributes of the element. "Apply Changes" writes only what was edited, in one Undo step.
//

#import <Cocoa/Cocoa.h>
#import "MacSVGPlugin/MacSVGPlugin.h"

@interface AnimationElementEditor : MacSVGPlugin <NSTextFieldDelegate, NSComboBoxDataSource, NSComboBoxDelegate>
{
    IBOutlet NSPopUpButton * calcModePopUpButton;
    IBOutlet NSTextField * beginTextField;
    IBOutlet NSTextField * durTextField;
    IBOutlet NSComboBox * repeatCountComboBox;

    IBOutlet NSTextField * fromTextField;
    IBOutlet NSTextField * toTextField;

    IBOutlet NSTableView * valuesTableView;
    IBOutlet NSButton * addValuesRowButton;
    IBOutlet NSButton * deleteValuesRowButton;

    IBOutlet NSButton * cancelButton;
    IBOutlet NSButton * applyChangesButton;
}

- (IBAction)cancelButtonAction:(id)sender;
- (IBAction)applyChangesButtonAction:(id)sender;
- (IBAction)editKeyValuesButtonAction:(id)sender;
- (IBAction)addValuesRow:(id)sender;
- (IBAction)deleteValuesRow:(id)sender;
- (IBAction)itemTextFieldUpdated:(id)sender;

// The element in the document now. Undo can replace the element that the editor was opened for.
- (NSXMLElement *)targetElement;

// Shows the element again: everything, or only what is different in the document since it was shown
- (void)showElementAgain:(BOOL)showAll;

// For subclasses to override

// The tab view with a tab for each way to describe the animation
@property (readonly) NSTabView * animationTabView;

// The attributes on a tab, such as "from" and "to". Empty for a tab that has only general attributes.
// "mpath" stands for the id of the path in the <mpath> child element.
- (NSArray<NSString *> *)attributeNamesOfTab:(NSInteger)tabIndex;

// The tab for what the element uses now, or -1
- (NSInteger)tabIndexOfElement:(NSXMLElement *)element;

// The controls for attributes that are not in the table of values. Keys are attribute names.
- (NSDictionary<NSString *, NSControl *> *)controlsForAttributes;

// Selects the tab when another element is shown
- (void)selectTabForElement:(NSXMLElement *)element;

- (NSString *)valueOfAttribute:(NSString *)attributeName element:(NSXMLElement *)element;
- (void)setValue:(NSString *)value ofAttribute:(NSString *)attributeName inCopy:(NSXMLElement *)elementCopy;

// Changes if the table of values has to be made again
- (NSString *)valuesStateOfElement:(NSXMLElement *)element;

// One row of the table of values as text for the "values" attribute, or an empty string to leave the row out
- (NSString *)stringForValuesRow:(NSArray<NSString *> *)rowArray;
- (NSArray<NSString *> *)newValuesRow;

@property (readonly) BOOL usesKeyPoints;

@end
