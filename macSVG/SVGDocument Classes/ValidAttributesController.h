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

// Fills the list of valid attributes, and shows it in the editor area.
@interface ValidAttributesController : NSObject <MacSVGDocumentObject>
{
    __weak EditorUIFrameController * editorUIFrameController;
    NSView * validAttributesView;
}

// The attribute that is selected in the list, or nil. It counts even while another editor is shown.
@property (readonly) NSString * selectedAttributeName;
@property (readonly) BOOL listIsFocused;

// The attributes of the element from SVGDTDData, by name
@property (strong, readonly) NSDictionary * attributesDictionary;

- (void)connectToPane:(MacSVGAttributesPaneController *)pane;     // called once, before the other methods here

-(void)setEnabled:(BOOL)enabled;
-(void)setValidAttributesForElement:(NSXMLElement *)xmlElement;

@end
