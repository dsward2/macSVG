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
@property (copy) NSString * valueOfOthers;      // the present value, if it is different and the text here was typed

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
    attributeEditorScrollView = pane.attributeEditorScrollView;
    attributeEditorTextView = pane.attributeEditorTextView;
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
    // A complete copy of a shared document has other objects for the same elements
    NSXMLElement * element = editorUIFrameController.xmlAttributesTableController.xmlElementForAttributesTable;
    if (element != self.shownElement && [[element attributeForName:@"macsvgid"].stringValue
            isEqualToString:[self.shownElement attributeForName:@"macsvgid"].stringValue])
    {
        self.shownElement = element;
    }
    
    NSString * value = [self.shownElement attributeForName:self.shownAttributeName].stringValue ?: @"";
    if ([value isEqualToString:self.valueOfOthers])
    {
        return;
    }
    if (editorUIFrameController.isShowingChangesOfOthers && self.typedText != nil && [value isEqualToString:self.shownValue] == NO)
    {
        self.valueOfOthers = value;
        [editorUIFrameController didKeepTypedValue];
        return;
    }
    if ([value isEqualToString:self.shownValue] == NO)      // otherwise leave alone what someone is typing
    {
        [self showValue:value];
    }
}

//==================================================================================
//	typedText
//==================================================================================

-(NSString *)typedText
{
    BOOL hasTypedText = self.shownAttributeName != nil && [editorUIFrameController.editorArea isShowingEditor:attributeEditorScrollView] &&
            [attributeEditorTextView.string isEqualToString:self.shownValue] == NO;
    return hasTypedText ? [attributeEditorTextView.string copy] : nil;
}

//==================================================================================
//	showValue:
//==================================================================================

-(void)showValue:(NSString *)value
{
    self.shownValue = value ?: @"";
    if (self.valueOfOthers != nil)
    {
        self.valueOfOthers = nil;
        [editorUIFrameController.editorArea hideNoticeAboutValue];
    }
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
    MacSVGEditorArea * editorArea = editorUIFrameController.editorArea;
    
    if (enabled == YES)
    {
        if ([editorArea isShowingEditor:attributeEditorScrollView] == NO)
        {
            [editorArea showEditor:attributeEditorScrollView textEditor:self];
            [self reloadData];
        }
    }
    else
    {
        [editorArea hideEditor:attributeEditorScrollView];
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
