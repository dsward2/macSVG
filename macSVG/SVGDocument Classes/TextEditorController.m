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



@interface TextEditorController ()

@property (copy) NSString * shownText;
@property (copy) NSString * textOfOthers;       // the present text, if someone else changed it while one was typed here

@end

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
    textEditorScrollView = pane.textEditorScrollView;
    textEditorTextView = pane.textEditorTextView;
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

    self.textOfOthers = nil;
    self.shownText = [self textOfElement:macSVGDocumentWindowController.xmlAttributesTableController.xmlElementForAttributesTable];

    [editorUIFrameController removeTypingFromUndoInTextView:textEditorTextView];
    NSTextStorage *storage = textEditorTextView.textStorage;
    [storage beginEditing];
    [storage setAttributedString:[[NSAttributedString alloc] initWithString:self.shownText]];
    [storage endEditing];
}


// The texts between the child elements. The comments are only in the text of a script or style, because Save
// leaves those of other elements in place.
-(NSString *)textOfElement:(NSXMLElement *)element
{
    NSMutableString * text = [NSMutableString string];
    for (NSXMLNode * childNode in element.children)
    {
        if (childNode.kind == NSXMLTextKind || (childNode.kind == NSXMLCommentKind && [self isCodeElement:element]))
        {
            [text appendString:childNode.stringValue ?: @""];
        }
    }
    return text;
}


-(NSString *)typedText
{
    BOOL hasTypedText = [editorUIFrameController.editorArea isShowingEditor:textEditorScrollView] &&
            [textEditorTextView.string isEqualToString:self.shownText ?: @""] == NO;
    return hasTypedText ? [textEditorTextView.string copy] : nil;
}


-(void)textDidChangeByOthers
{
    NSString * text = [self textOfElement:editorUIFrameController.xmlAttributesTableController.xmlElementForAttributesTable];
    if ([text isEqualToString:self.textOfOthers ?: self.shownText])
    {
        return;
    }
    if (self.typedText != nil)
    {
        self.textOfOthers = text;
        [editorUIFrameController didKeepTypedValue];
        return;
    }
    NSRange selection = textEditorTextView.selectedRange;
    [self reloadData];
    textEditorTextView.selectedRange = NSIntersectionRange(selection, NSMakeRange(0, textEditorTextView.string.length));
}


-(void)setEnabled:(BOOL)enabled
{
    MacSVGEditorArea * editorArea = editorUIFrameController.editorArea;
    
    if (enabled == YES)
    {
        if ([editorArea isShowingEditor:textEditorScrollView] == NO)
        {
            textEditorTextView.textStorage.font = [NSFont fontWithName:@"Courier" size:11];
            [editorArea showEditor:textEditorScrollView textEditor:self];
            [self reloadData];
        }
    }
    else
    {
        [editorArea hideEditor:textEditorScrollView];
    }
}



- (IBAction)saveChangesButtonAction:(id)sender
{
    if (self.textOfOthers == nil)
    {
        [self saveText];
        return;
    }

    XMLAttributesTableController * tableController = editorUIFrameController.xmlAttributesTableController;
    NSString * macsvgid = [tableController.xmlElementForAttributesTable attributeForName:@"macsvgid"].stringValue;
    
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = @"Do you want to replace the text of someone else?";
    alert.informativeText = [NSString stringWithFormat:@"This text was changed after you started typing. It is now:\n\n%@",
            (self.textOfOthers.length > 300) ? [[self.textOfOthers substringToIndex:300] stringByAppendingString:@"…"] : self.textOfOthers];
    [alert addButtonWithTitle:@"Replace"];
    [alert addButtonWithTitle:@"Cancel"];
    [alert beginSheetModalForWindow:editorUIFrameController.macSVGDocumentWindowController.window completionHandler:^(NSModalResponse response) {
        // Someone can have deleted the element in the meantime
        if (response == NSAlertFirstButtonReturn && macsvgid != nil &&
                [macsvgid isEqualToString:[tableController.xmlElementForAttributesTable attributeForName:@"macsvgid"].stringValue])
        {
            [self saveText];
        }
    }];
}


- (void)saveText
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
    else
    {
        self.shownText = [self textOfElement:macSVGDocumentWindowController.xmlAttributesTableController.xmlElementForAttributesTable];
        self.textOfOthers = nil;
        [editorUIFrameController.editorArea hideNoticeAboutValue];
    }
}


- (BOOL)isCodeElement:(NSXMLElement *)element
{
    return [@[@"script", @"style"] containsObject:element.name];
}


// A script or style element gets the text as its only content. In other elements, the texts between the child
// elements and comments keep their places. A first text goes behind them.
- (NSXMLElement *)copyOfElement:(NSXMLElement *)element withText:(NSString *)text
{
    NSXMLElement * changedElement = [element copy];
    BOOL isCode = [self isCodeElement:element];

    NSMutableArray<NSXMLNode *> * textNodes = [NSMutableArray array];
    for (NSXMLNode * childNode in changedElement.children)
    {
        if (isCode)
        {
            [childNode detach];
        }
        else if (childNode.kind == NSXMLTextKind)
        {
            [textNodes addObject:childNode];
        }
    }

    if (textNodes.count > 0)
    {
        NSMutableArray<NSString *> * oldTexts = [NSMutableArray array];
        for (NSXMLNode * textNode in textNodes)
        {
            [oldTexts addObject:textNode.stringValue ?: @""];
        }
        NSArray<NSString *> * newTexts = [MacSVGElementText piecesFromPieces:oldTexts changedTo:text];
        [textNodes enumerateObjectsUsingBlock:^(NSXMLNode * textNode, NSUInteger index, BOOL * stop) {
            if (newTexts[index].length == 0)
            {
                [textNode detach];
            }
            else if ([newTexts[index] isEqualToString:oldTexts[index]] == NO)
            {
                textNode.stringValue = newTexts[index];
            }
        }];
    }
    else if (text.length > 0)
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
    [editorUIFrameController.editorArea hideNoticeAboutValue];
    [self reloadData];
}



@end
