//
//  ValidAttributesController.h
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "MacSVGDocumentObjects.h"

@class EditorUIFrameController;
@class MacSVGAttributesPaneController;

@interface ValidAttributesController : NSObject <NSTableViewDelegate, NSTableViewDataSource, MacSVGDocumentObject>
{
    __weak EditorUIFrameController * editorUIFrameController;
    NSScrollView * validAttributesScrollView;
}

@property (weak) NSTableView * validAttributesTableView;

@property (strong)NSArray * attributeKeysArray;
@property (strong)NSMutableDictionary * attributesDictionary;

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here

-(void)setEnabled:(BOOL)enabled;
-(void)setValidAttributesForElement:(NSXMLElement *)xmlElement;

@end
