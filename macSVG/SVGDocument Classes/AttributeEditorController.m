//
//  AttributeEditorController.m
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "AttributeEditorController.h"
#import "EditorUIFrameController.h"
#import "XMLAttributesTableController.h"
#import "XMLAttributesTableView.h"
#import "MacSVGDocumentWindowController.h"
#import "MacSVGDocument.h"
#import "macSVG-Swift.h"

@interface AttributeEditorController ()

// What the editor shows. After a change, the table has no selected row although the editor is still open.
@property (weak) NSXMLElement * shownElement;
@property (copy) NSString * shownAttributeName;
@property (copy) NSString * shownValue;

@end

@implementation AttributeEditorController

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
}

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
    attributeEditorView = pane.attributeEditorView;
    attributeEditorTextView = pane.attributeEditorTextView;

    pane.attributeEditorSaveButton.target = self;
    pane.attributeEditorSaveButton.action = @selector(saveChangesButtonAction:);
    pane.attributeEditorRevertButton.target = self;
    pane.attributeEditorRevertButton.action = @selector(revertButtonAction:);
}

//==================================================================================
//	reloadData
//==================================================================================

-(void)reloadData
{
    [attributeEditorTextView setRichText:NO];
    [attributeEditorTextView setContinuousSpellCheckingEnabled:NO];
    [attributeEditorTextView setGrammarCheckingEnabled:NO];
    
    // such as curly quotation marks, which would change what an attribute means
    [attributeEditorTextView setSmartInsertDeleteEnabled:NO];
    [attributeEditorTextView setAutomaticQuoteSubstitutionEnabled:NO];
    [attributeEditorTextView setAutomaticLinkDetectionEnabled:NO];
    [attributeEditorTextView setAutomaticDashSubstitutionEnabled:NO];
    [attributeEditorTextView setAutomaticDataDetectionEnabled:NO];
    [attributeEditorTextView setAutomaticSpellingCorrectionEnabled:NO];
    [attributeEditorTextView setAutomaticTextReplacementEnabled:NO];

    [attributeEditorTextView setUsesFindPanel:YES];

    XMLAttributesTableController * xmlAttributesTableController =
            editorUIFrameController.macSVGDocumentWindowController.xmlAttributesTableController;
    
    XMLAttributesTableView * xmlAttributesTableView = xmlAttributesTableController.xmlAttributesTableView;
    
    [xmlAttributesTableView abortEditing];
    
    NSInteger selectedRow = xmlAttributesTableView.selectedRow;
    NSDictionary * attributeDictionary = (selectedRow != -1) ? xmlAttributesTableController.xmlAttributesArray[selectedRow] : nil;
    
    self.shownElement = (attributeDictionary != nil) ? [xmlAttributesTableController xmlElementForAttributesTable] : nil;
    self.shownAttributeName = attributeDictionary[@"name"];
    [self showValue:attributeDictionary[@"value"]];
}

//==================================================================================
//	attributesDidChange
//==================================================================================

-(void)attributesDidChange
{
    if (self.shownAttributeName == nil)
    {
        return;
    }
    NSString * value = [self.shownElement attributeForName:self.shownAttributeName].stringValue ?: @"";
    if ([value isEqualToString:self.shownValue] == NO)      // otherwise leave alone what someone is typing
    {
        [self showValue:value];
    }
}

//==================================================================================
//	showValue:
//==================================================================================

-(void)showValue:(NSString *)value
{
    self.shownValue = value ?: @"";
    if ([attributeEditorTextView.string isEqualToString:self.shownValue] == NO)
    {
        [editorUIFrameController removeTypingFromUndoInTextView:attributeEditorTextView];
        attributeEditorTextView.string = self.shownValue;
    }
}

//==================================================================================
//	setEnabled
//==================================================================================

-(void)setEnabled:(BOOL)enabled
{
    if (enabled == YES)
    {
        if (attributeEditorView.superview == NULL) 
        {
            NSView * attributeEditorFrameView = editorUIFrameController.editorPanelFrameView;
            NSRect frameRect = attributeEditorFrameView.frame;
            attributeEditorView.frame = frameRect;
            attributeEditorView.bounds = frameRect;
        
            [attributeEditorFrameView addSubview:attributeEditorView];
            
            [self reloadData];
        }
    }
    else
    {
        [attributeEditorView removeFromSuperview];
    }
}

//==================================================================================
//	saveChangesButtonAction
//==================================================================================

- (IBAction)saveChangesButtonAction:(id)sender
{
    if (self.shownAttributeName == nil)
    {
        return;
    }

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            editorUIFrameController.macSVGDocumentWindowController;
    NSXMLElement * element = self.shownElement;
    BOOL changed = NO;

    if (element == [macSVGDocumentWindowController.xmlAttributesTableController xmlElementForAttributesTable] &&
            [element attributeForName:self.shownAttributeName] != nil)
    {
        // The text view uses the same string again when it is edited
        NSString * newValue = [attributeEditorTextView.string copy];
        changed = [macSVGDocumentWindowController changeWithEditCommands:[[MacSVGEditCommandList alloc]
                initWithElement:element attribute:self.shownAttributeName value:newValue] actionName:@"Change Attribute"];
    }

    if (changed == NO)
    {
        NSBeep();       // the text stays in the editor
    }
}

//==================================================================================
//	revertButtonAction
//==================================================================================

- (IBAction)revertButtonAction:(id)sender
{
    if (self.shownAttributeName == nil)
    {
        [self reloadData];
        return;
    }
    [self showValue:[self.shownElement attributeForName:self.shownAttributeName].stringValue];
}


@end
