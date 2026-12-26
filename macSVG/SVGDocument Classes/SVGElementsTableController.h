//
//  SVGElementsTableController.h
//  macSVG
//
//  Created by Douglas Ward on 11/17/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "MacSVGDocumentObjects.h"

@class MacSVGDocumentWindowController;

@interface SVGElementsTableController : NSObject <NSTableViewDelegate, NSTableViewDataSource, NSXMLParserDelegate, MacSVGDocumentObject>
{
    __weak MacSVGDocumentWindowController * macSVGDocumentWindowController;  
    NSPopUpButton * elementCategoriesPopUpButton;
    
	BOOL isElementItem;
}
@property(weak) NSTableView * elementsTableView;

- (void)connectToTableView:(NSTableView *)tableView categoriesPopUpButton:(NSPopUpButton *)popUpButton;
@property(strong) NSMutableArray * svgElementsArray;
@property(strong) NSMutableDictionary * svgElementsDictionary;

@property(strong) NSMutableString * currentElementName;
@property(strong) NSMutableString * recordElementName;
@property(strong) NSDictionary * currentElementAttributes;
@property(strong) NSMutableDictionary * parserRecordDictionary;

- (void)loadElementsData;
- (IBAction)elementCategoriesPopUpButtonAction:(id)sender;

@end
