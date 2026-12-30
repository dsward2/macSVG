//
//  XMLAttributesTableController.h
//  macSVG
//
//  Created by Douglas Ward on 9/20/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGPanelProtocols.h"
#import "MacSVGDocumentObjects.h"

@class MacSVGDocumentWindowController;
@class XMLAttributesTableView;
@class MacSVGAttributesPaneController;

@interface XMLAttributesTableController : NSObject <NSTableViewDelegate, NSTableViewDataSource, NSTextFieldDelegate, NSControlTextEditingDelegate,
        MacSVGAttributesTableEditing, MacSVGDocumentObject>
{
    __weak MacSVGDocumentWindowController * macSVGDocumentWindowController;

}

@property (weak) XMLAttributesTableView * xmlAttributesTableView;
@property (assign) NSInteger textMovement;

@property (strong) NSMutableArray * xmlAttributesArray;

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here

- (void)reloadView;
- (void)reloadForEditingChange;     // after a change of isViewOnly
- (void)abortEditing;
- (void)reloadData;

- (IBAction)tableCellChanged:(id)sender;

- (void)buildAttributesTableForElement;

@property (copy) NSXMLElement *xmlElementForAttributesTable;
- (void)unsetXmlElementForAttributesTable;

// The changes of others, without an interruption of what someone is typing here. While isKeepingElement is YES, the
// methods above leave the table and the editors as they are.
@property (assign) BOOL isKeepingElement;
- (void)showChangesOfOthersInElement:(NSXMLElement *)element;

- (NSString *)selectedAttributeName;
- (void)selectAttributeWithName:(NSString *)attributeName;
- (void)selectRowOfShownAttribute:(NSString *)attributeName;     // does not change the editor

- (void)removeAllTableRows;

@end
