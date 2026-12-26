//
//  TextEditorController.m
//  macSVG
//
//  Created by Douglas Ward on 1/1/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "TextEditorController.h"
#import "EditorUIFrameController.h"
#import "XMLAttributesTableController.h"
#import "MacSVGDocumentWindowController.h"
#import "MacSVGDocument.h"
#import "macSVG-Swift.h"



@implementation TextEditorController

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
    textEditorView = pane.textEditorView;
    textEditorTextView = pane.textEditorTextView;

    pane.textEditorSaveButton.target = self;
    pane.textEditorSaveButton.action = @selector(saveChangesButtonAction:);
    pane.textEditorRevertButton.target = self;
    pane.textEditorRevertButton.action = @selector(revertButtonAction:);
}


-(void)reloadData
{
    [textEditorTextView setRichText:NO];
    [textEditorTextView setContinuousSpellCheckingEnabled:NO];
    [textEditorTextView setGrammarCheckingEnabled:NO];
    
    [textEditorTextView setSmartInsertDeleteEnabled:NO];
    [textEditorTextView setAutomaticQuoteSubstitutionEnabled:NO];
    [textEditorTextView setAutomaticLinkDetectionEnabled:NO];
    [textEditorTextView setAutomaticDashSubstitutionEnabled:NO];
    [textEditorTextView setAutomaticDataDetectionEnabled:NO];
    [textEditorTextView setAutomaticSpellingCorrectionEnabled:NO];
    [textEditorTextView setAutomaticTextReplacementEnabled:NO];
    
    [textEditorTextView setUsesFindPanel:YES];

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            editorUIFrameController.macSVGDocumentWindowController;

    BOOL textContentFound = NO;

    if (macSVGDocumentWindowController != NULL)
    {
        XMLAttributesTableController * xmlAttributesTableController =
                macSVGDocumentWindowController.xmlAttributesTableController;
        if (xmlAttributesTableController != NULL)
        {
            NSXMLElement * xmlElementForAttributes = 
                    xmlAttributesTableController.xmlElementForAttributesTable;

            if (xmlElementForAttributes != NULL)
            {
                //NSString * textContentString = [xmlElementForAttributes stringValue];
                //[textEditorTextView setString:textContentString];
                
                NSMutableString * textString = [[NSMutableString alloc] init];
                
                NSArray * childrenArray = xmlElementForAttributes.children;
                for (NSXMLNode * childNode in childrenArray)
                {
                    NSXMLNodeKind nodeKind = childNode.kind;
                    
                    switch (nodeKind) 
                    {
                        case NSXMLInvalidKind:
                            break;

                        case NSXMLDocumentKind:
                            break;

                        case NSXMLElementKind:
                            break;

                        case NSXMLAttributeKind:
                            break;

                        case NSXMLNamespaceKind:
                            break;

                        case NSXMLProcessingInstructionKind:
                            break;

                        case NSXMLCommentKind:
                        {
                            // Save leaves the comments of other elements in place
                            if ([self isCodeElement:xmlElementForAttributes])
                            {
                                [textString appendString:childNode.stringValue];
                            }
                            break;
                        }
                        case NSXMLTextKind:
                        {
                            NSString * nodeString = childNode.stringValue;
                            [textString appendString:nodeString];
                            break;
                        }
                        case NSXMLDTDKind:
                            break;

                        case NSXMLEntityDeclarationKind:
                            break;

                        case NSXMLAttributeDeclarationKind:
                            break;

                        case NSXMLElementDeclarationKind:
                            break;

                        case NSXMLNotationDeclarationKind:
                            break;

                        default:
                            break;
                    }
                }
                
                //[textEditorTextView setString:textString];
                
                NSAttributedString * attributedTextString = [[NSAttributedString alloc] initWithString:textString];
                
                [editorUIFrameController removeTypingFromUndoInTextView:textEditorTextView];
                NSTextStorage *storage = textEditorTextView.textStorage;
                [storage beginEditing];
                [storage setAttributedString:attributedTextString];
                [storage endEditing];
                
                textContentFound = YES;
            }
        }
    }
    
    if (textContentFound == NO)
    {
        [editorUIFrameController removeTypingFromUndoInTextView:textEditorTextView];
        textEditorTextView.string = @"";
    }
}


-(void)setEnabled:(BOOL)enabled
{
    if (enabled == YES)
    {
        if (textEditorView.superview == NULL) 
        {
            NSView * attributeEditorFrameView = editorUIFrameController.editorPanelFrameView;
            NSRect frameRect = attributeEditorFrameView.frame;
            textEditorView.frame = frameRect;
            textEditorView.bounds = frameRect;
            
            textEditorTextView.textStorage.font = [NSFont fontWithName:@"Courier" size:11];
        
            [attributeEditorFrameView addSubview:textEditorView];
            
            [self reloadData];
        }
    }
    else
    {
        [textEditorView removeFromSuperview];
    }
}



- (IBAction)saveChangesButtonAction:(id)sender
{
    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            editorUIFrameController.macSVGDocumentWindowController;
    NSXMLElement * element = macSVGDocumentWindowController.xmlAttributesTableController.xmlElementForAttributesTable;

    if (element == nil)
    {
        return;
    }

    // The text view uses the same string again when it is edited
    NSXMLElement * changedElement = [self copyOfElement:element withText:[textEditorTextView.string copy]];
    NSError * error = nil;
    MacSVGEditCommandList * commands = [[MacSVGEditCommandList alloc]
            initWithElement:element shownAs:nil changedTo:changedElement error:&error];

    if (commands == nil)
    {
        NSLog(@"Change Text is not possible: %@", error);
        NSBeep();
    }
    else if (commands.isEmpty == NO &&
            [macSVGDocumentWindowController changeWithEditCommands:commands actionName:@"Change Text"] == NO)
    {
        NSBeep();       // the text stays in the editor
    }
}


- (BOOL)isCodeElement:(NSXMLElement *)element
{
    return [@[@"script", @"style"] containsObject:element.name];
}


// A script or style element gets the text as its only content. In other elements, the text replaces the present
// texts, behind the child elements and comments.
- (NSXMLElement *)copyOfElement:(NSXMLElement *)element withText:(NSString *)text
{
    NSXMLElement * changedElement = [element copy];
    BOOL isCode = [self isCodeElement:element];

    for (NSXMLNode * childNode in changedElement.children)
    {
        if (isCode || childNode.kind == NSXMLTextKind)
        {
            [childNode detach];
        }
    }

    if (text.length > 0)
    {
        NSXMLNode * textNode = [[NSXMLNode alloc] initWithKind:NSXMLTextKind
                options:(isCode ? NSXMLNodeIsCDATA : NSXMLNodeOptionsNone)];
        textNode.stringValue = text;
        [changedElement addChild:textNode];
    }
    return changedElement;
}


- (IBAction)revertButtonAction:(id)sender
{
    [self reloadData];
}



@end
