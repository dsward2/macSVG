//
//  XMLAttributesTableController.h
//  macSVG
//
//  Created by Douglas Ward on 9/20/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGPanelProtocols.h"

@class MacSVGDocumentWindowController;
@class XMLAttributesTableView;

@interface XMLAttributesTableController : NSObject <NSTableViewDelegate, NSTableViewDataSource, NSTextFieldDelegate, NSControlTextEditingDelegate,
        MacSVGAttributesTableEditing>
{
    IBOutlet MacSVGDocumentWindowController * macSVGDocumentWindowController;

}

@property (weak) IBOutlet XMLAttributesTableView * xmlAttributesTableView;
@property (assign) NSInteger textMovement;

@property (strong) NSMutableArray * xmlAttributesArray;

- (void)reloadView;
- (void)reloadData;

- (IBAction)tableCellChanged:(id)sender;

- (void)buildAttributesTableForElement;

@property (copy) NSXMLElement *xmlElementForAttributesTable;
- (void)unsetXmlElementForAttributesTable;

- (NSString *)selectedAttributeName;
- (void)selectAttributeWithName:(NSString *)attributeName;

- (void)removeAllTableRows;

@end
