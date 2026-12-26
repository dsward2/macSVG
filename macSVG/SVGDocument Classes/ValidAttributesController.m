//
//  ValidAttributesController.m
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "ValidAttributesController.h"
#import "MacSVGAppDelegate.h"
#import "SVGDTDData.h"
#import "EditorUIFrameController.h"
#import "macSVG-Swift.h"

@interface ValidAttributesController ()
@property (strong) MacSVGValidAttributesList * list;
@property (strong, readwrite) NSDictionary * attributesDictionary;
@end

@implementation ValidAttributesController

//==================================================================================
//	connectToObjects:
//==================================================================================

- (void)connectToObjects:(MacSVGDocumentObjects *)objects
{
    editorUIFrameController = objects.editorUIFrameController;
}

//==================================================================================
//	connectToPane:
//==================================================================================

- (void)connectToPane:(MacSVGAttributesPaneController *)pane
{
    self.list = pane.validAttributesList;
    validAttributesView = pane.validAttributesView;
}

//==================================================================================
//	setEnabled
//==================================================================================

-(void)setEnabled:(BOOL)enabled
{
    MacSVGEditorArea * editorArea = editorUIFrameController.editorArea;
    
    if (enabled == YES)
    {
        [editorArea showEditor:validAttributesView textEditor:nil];
    }
    else
    {
        [editorArea hideEditor:validAttributesView];
    }
}

//==================================================================================
//	setValidAttributesForElement:
//==================================================================================

-(void)setValidAttributesForElement:(NSXMLElement *)xmlElement
{
    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    NSDictionary * elementDictionary = nil;
    if (xmlElement.name != nil)
    {
        elementDictionary = macSVGAppDelegate.svgDtdData.elementsDictionary[xmlElement.name];
    }
    
    self.attributesDictionary = elementDictionary[@"attributes"] ?: @{};    // empty for an element that is not in the DTD
    [self.list setAttributes:self.attributesDictionary];
}

//==================================================================================
//	selectedAttributeName
//==================================================================================

- (NSString *)selectedAttributeName
{
    return self.list.selectedAttributeName;
}

//==================================================================================
//	listIsFocused
//==================================================================================

- (BOOL)listIsFocused
{
    return self.list.isFocused;
}

@end
