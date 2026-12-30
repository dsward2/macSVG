//
//  XMLAttributesTableController.m
//  macSVG
//
//  Created by Douglas Ward on 9/20/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "XMLAttributesTableController.h"
#import "MacSVGDocumentWindowController.h"
#import "MacSVGDocument.h"
#import "SVGWebKitController.h"
#import "SVGPathEditor.h"
#import "SVGPolylineEditor.h"
#import "SVGLineEditor.h"
#import "DOMMouseEventsController.h"
#import "ValidAttributesController.h"
#import "EditorUIFrameController.h"
#import "ValidAttributesController.h"
#import "XMLAttributesTableView.h"
#import "XMLAttributesTableRowView.h"
#import "macSVG-Swift.h"

@interface XMLAttributesTableController()
@property (strong) NSXMLElement * currentXmlElementForAttributesTable;
@property (assign) BOOL restoringSelection;
@property (weak) NSTextField * fieldWithOldValue;       // someone is typing there, and someone else changed the value
@end

@implementation XMLAttributesTableController

// all that changing an attribute needs from the window
- (id<MacSVGDocumentChanging>)documentChanging
{
    return macSVGDocumentWindowController;
}


//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.currentXmlElementForAttributesTable = NULL;
    self.xmlAttributesArray = NULL;
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) 
    {
        // Initialization code here.
        self.currentXmlElementForAttributesTable = NULL;
        self.xmlAttributesArray = [[NSMutableArray alloc] init];
    }
    
    return self;
}

//==================================================================================
//	connectToObjects:
//==================================================================================

- (void)connectToObjects:(MacSVGDocumentObjects *)objects
{
    macSVGDocumentWindowController = objects.windowController;
}

//==================================================================================
//	connectToPane:
//==================================================================================

- (void)connectToPane:(MacSVGAttributesPaneController *)pane
{
    XMLAttributesTableView * tableView = (XMLAttributesTableView *)pane.attributesTable;
    tableView.xmlAttributesTableController = self;
    self.xmlAttributesTableView = tableView;
    tableView.dataSource = self;
    tableView.delegate = self;
}

//==================================================================================
//	nameSort()
//==================================================================================

NSComparisonResult nameSort(id attribute1, id attribute2, void *context)
{
    NSString * name1 = attribute1[@"name"];
    NSString * name2 = attribute2[@"name"];

    return [name1 compare:name2];
}

//==================================================================================
//	abortEditing
//==================================================================================

- (void)abortEditing
{
    [self.xmlAttributesTableView abortEditing];
}

//==================================================================================
//	attributesOfElement:
//==================================================================================

- (NSArray *)attributesOfElement:(NSXMLElement *)element
{
    NSMutableArray * buildArray = [[NSMutableArray alloc] init];
    
    if (element != NULL)
    {
        if (element.kind == NSXMLElementKind)
        {
            NSXMLElement * selectedXmlElement = element;
            
            //this loop misses the 'xmlns' attributes in svg element
            NSArray * attributesArray = selectedXmlElement.attributes;
            
            for (NSXMLNode * attributeItem in attributesArray) 
            {
                NSString * attributeName =  attributeItem.name;
                NSString * attributeLocalName =  attributeItem.localName;
                NSString * attributeValue = attributeItem.stringValue;
                NSString * attributeURI = attributeItem.URI;
                
                if (attributeURI == NULL)
                {
                    attributeURI = @"";
                }
                
                NSXMLNodeKind nodeKind = attributeItem.kind;
                
                BOOL omitAttribute = NO;
                
                if (nodeKind != NSXMLAttributeKind)
                {
                    NSLog(@"buildAttributesTableForElement - nodeKind (%ld) != NSXMLAttributeKind", nodeKind);
                    omitAttribute = YES;
                }
                
                NSRange xmlnsRange = [attributeName rangeOfString:@"xmlns"];
                if (xmlnsRange.location != NSNotFound)
                {
                    NSLog(@"buildAttributesTableForElement - found xmlns namespace in attributes");
                    omitAttribute = YES;
                }
                
                if ([attributeName isEqualToString:@"macsvgid"] == YES)
                {
                    omitAttribute = YES;
                }
                else if ([attributeName isEqualToString:@"undoRedoParent"] == YES)
                {
                    omitAttribute = YES;
                }
                else if ([attributeName isEqualToString:@"undoRedoChildIndex"] == YES)
                {
                    omitAttribute = YES;
                }
                
                if (omitAttribute == NO)
                {
                    NSDictionary * attributeRecordDictionary = @{@"kind": @"NSXMLAttributeKind",
                            @"name": attributeName,
                            @"localName": attributeLocalName,
                            @"value": attributeValue,
                            @"uri": attributeURI};
                    
                    [buildArray addObject:attributeRecordDictionary];
                }
            }
            
/*
            NSArray * namespacesArray = [selectedXmlElement namespaces];
            
            for (NSXMLNode * namespaceItem in namespacesArray)
            {
                NSString * namespaceName =  [namespaceItem name];
                NSString * namespacePrefix =  [namespaceItem prefix];
                if ([namespacePrefix length] == 0)
                {
                    namespacePrefix = @"xmlns";
                    namespaceName = [NSString stringWithFormat:@"xmlns:%@", namespaceName];
                }
                NSString * namespaceLocalName =  [namespaceItem localName];
                NSString * namespaceValue = [namespaceItem stringValue];
                NSString * namespaceURI = [namespaceItem URI];
                
                NSDictionary * namespaceRecordDictionary = [[NSDictionary alloc] initWithObjectsAndKeys:
                        @"NSXMLNamespaceKind", @"kind",
                        namespaceName, @"name",
                        namespacePrefix, @"prefix",
                        namespaceLocalName, @"localName",
                        namespaceValue, @"value",
                        namespaceURI, @"uri",
                        nil];
                
                [buildArray addObject:namespaceRecordDictionary];
            }
*/
        }
    }
    
    return [buildArray sortedArrayUsingFunction:nameSort context:NULL];
}

//==================================================================================
//	buildAttributesTableForElement
//==================================================================================

- (void)buildAttributesTableForElement
{
    if (self.isKeepingElement)
    {
        return;
    }
    //NSInteger originalRowsCount = self.xmlAttributesArray.count;

    //NSXMLNode * nodeObject = xmlElementForAttributes;
    //NSXMLNodeKind nodeKind = [nodeObject kind];
    [self abortEditing];
    
    if (self.currentXmlElementForAttributesTable == NULL)
    {
        //NSIndexSet * emptyIndexSet = [NSIndexSet indexSet];
        //[self.xmlAttributesTableView selectRowIndexes:emptyIndexSet byExtendingSelection:NO];

        [macSVGDocumentWindowController.editorUIFrameController.attributeEditorController reloadData];
        [macSVGDocumentWindowController.editorUIFrameController.textEditorController reloadData];
    }
    
    NSArray * sortedArray = [self attributesOfElement:self.currentXmlElementForAttributesTable];

    [self.xmlAttributesArray setArray:sortedArray];
        
    [macSVGDocumentWindowController.editorUIFrameController.validAttributesController
            setValidAttributesForElement:self.currentXmlElementForAttributesTable];

    [self.xmlAttributesTableView reloadData];
    
    [self reloadData];    
}

//==================================================================================
//	removeAllTableRows
//==================================================================================

- (void)removeAllTableRows
{
    //[self.xmlAttributesTableView beginUpdates];

    @try {
        NSInteger rowCount = [self.xmlAttributesTableView.dataSource numberOfRowsInTableView:self.xmlAttributesTableView];
        NSIndexSet * allRowsIndexSet = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, rowCount)];
        [self.xmlAttributesTableView removeRowsAtIndexes:allRowsIndexSet withAnimation:NO]; // throws if row count changed
    } @catch (NSException *exception) {
        //
    } @finally {
        //
    }

    //[self.xmlAttributesTableView endUpdates];
}






//==================================================================================
//	tableView:rowViewForRow:
//==================================================================================

- (NSTableRowView *)tableView:(NSTableView *)tableView
                rowViewForRow:(NSInteger)row
{
    // from http://stackoverflow.com/questions/10910779/coloring-rows-in-view-based-nstableview
    static NSString* const kRowIdentifier = @"XMLAttributesTableRowView";
    
    //XMLAttributesTableRowView * rowView = [tableView makeViewWithIdentifier:kRowIdentifier owner:self];
    XMLAttributesTableRowView * rowView = [tableView makeViewWithIdentifier:kRowIdentifier owner:NULL];

    if (rowView == NULL)
    {
        rowView = [[XMLAttributesTableRowView alloc] initWithFrame:NSZeroRect];
        rowView.identifier = kRowIdentifier;
    }

    return rowView;
}







//==================================================================================
//	reloadData
//==================================================================================

- (void)reloadData 
{
    //[self abortEditing];
    
    //[self.xmlAttributesTableView setNeedsDisplay:YES];
    
    NSIndexSet * selectedRowIndexes = [self.xmlAttributesTableView selectedRowIndexes];

    //[self.xmlAttributesTableView reloadData];     // not good with view-based table, changes selected row
    
    //[self.xmlAttributesTableView noteNumberOfRowsChanged];

    [self.xmlAttributesTableView setNeedsDisplayInRect:self.xmlAttributesTableView.bounds];
    
    //[self.xmlAttributesTableView lockFocus];
    //[self.xmlAttributesTableView drawRect:self.xmlAttributesTableView.bounds];  // fast update redraw the table
    //[self.xmlAttributesTableView unlockFocus];
    
    // fast update redraw the attribute name/value cells
    NSRect tableVisibleRect = self.xmlAttributesTableView.visibleRect;
    NSRange visibleRowsRange = [self.xmlAttributesTableView rowsInRect:tableVisibleRect];
    for (NSInteger i = 0; i < visibleRowsRange.length; i++)
    {
        NSTableRowView * tableRowView = [self.xmlAttributesTableView rowViewAtRow:i makeIfNecessary:NO];
        if (tableRowView != NULL)
        {
            if (i < self.xmlAttributesArray.count)
            {
                NSDictionary * attributeRecordDictionary = (self.xmlAttributesArray)[i];
                NSString * attributeName = [attributeRecordDictionary objectForKey:@"name"];
                NSString * attributeValue = [attributeRecordDictionary objectForKey:@"value"];
            
                NSTextField * attributeNameTextField = [tableRowView viewAtColumn:0];
                attributeNameTextField.stringValue = attributeName;

                NSTextField * attributeValueTextField = [tableRowView viewAtColumn:1];
                attributeValueTextField.stringValue = attributeValue;
                
                tableRowView.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
                
                BOOL rowIsSelected = [selectedRowIndexes containsIndex:i];
                tableRowView.selected = rowIsSelected;
            }
            else
            {
                NSLog(@"XMLAttributesTableController reloadData - error on row %ld, xmlAttributesArray.count %ld", i, self.xmlAttributesArray.count);
            }
        }
        else
        {
            // tableRowView was not allocated.
        }
    }

    EditorUIFrameController * editorUIFrameController =
            macSVGDocumentWindowController.editorUIFrameController;
    [editorUIFrameController reloadData];
    
    //[self.xmlAttributesTableView selectRowIndexes:selectedRowIndexes byExtendingSelection:NO];
}

//==================================================================================
//	reloadView
//==================================================================================

- (void)reloadView
{
    if (self.isKeepingElement)
    {
        return;
    }
    
    NSString * selectedAttributeName = [self selectedAttributeName];

    [self abortEditing];

    [self buildAttributesTableForElement];
    [self reloadData];
    
    // Reloading the table view deselects the row without a notification, so the editors still show the attribute
    if (selectedAttributeName != nil)
    {
        [self selectRowOfShownAttribute:selectedAttributeName];
    }
}

//==================================================================================
//	showChangesOfOthersInElement:
//==================================================================================

// The field in which someone is typing, with its row and column, or nil
- (NSTextField *)editedFieldAtRow:(NSInteger *)row column:(NSInteger *)column
{
    NSTextView * editor = (NSTextView *)self.xmlAttributesTableView.window.firstResponder;
    if ([editor isKindOfClass:[NSTextView class]] == NO || editor.isFieldEditor == NO ||
            [(id)editor.delegate isKindOfClass:[NSTextField class]] == NO)
    {
        return nil;
    }
    NSTextField * field = (NSTextField *)editor.delegate;
    if ([field isDescendantOf:self.xmlAttributesTableView] == NO)
    {
        return nil;
    }
    *row = [self.xmlAttributesTableView rowForView:field];
    *column = [self.xmlAttributesTableView columnForView:field];
    return (*row >= 0 && *row < self.xmlAttributesArray.count) ? field : nil;
}

- (void)showChangesOfOthersInElement:(NSXMLElement *)element
{
    EditorUIFrameController * editorUIFrameController = macSVGDocumentWindowController.editorUIFrameController;
    XMLAttributesTableView * tableView = self.xmlAttributesTableView;
    self.currentXmlElementForAttributesTable = element;
    
    NSArray * oldAttributes = [self.xmlAttributesArray copy];
    NSArray * newAttributes = [self attributesOfElement:element];
    if ([oldAttributes isEqualToArray:newAttributes])
    {
        return;
    }
    
    NSInteger editedRow = -1;
    NSInteger editedColumn = -1;
    NSTextField * editedField = [self editedFieldAtRow:&editedRow column:&editedColumn];
    NSArray * oldNames = [oldAttributes valueForKey:@"name"];
    NSArray * newNames = [newAttributes valueForKey:@"name"];
    
    if (editedField != nil && [newNames containsObject:oldNames[editedRow]] == NO)
    {
        if ([editorUIFrameController.typingKeeper hasTypingInField:editedField])
        {
            [editorUIFrameController didLoseTypedText:editedField.currentEditor.string];
        }
        [editedField abortEditing];
        editedField = nil;
    }
    
    [self.xmlAttributesArray setArray:newAttributes];
    if ([oldNames isEqualToArray:newNames] == NO)
    {
        // Both lists are sorted, so the other rows keep their order
        NSIndexSet * removedRows = [oldNames indexesOfObjectsPassingTest:^BOOL(id name, NSUInteger index, BOOL * stop) {
            return [newNames containsObject:name] == NO;
        }];
        NSIndexSet * addedRows = [newNames indexesOfObjectsPassingTest:^BOOL(id name, NSUInteger index, BOOL * stop) {
            return [oldNames containsObject:name] == NO;
        }];
        self.restoringSelection = YES;
        [tableView beginUpdates];
        [tableView removeRowsAtIndexes:removedRows withAnimation:NSTableViewAnimationEffectNone];
        [tableView insertRowsAtIndexes:addedRows withAnimation:NSTableViewAnimationEffectNone];
        [tableView endUpdates];
        self.restoringSelection = NO;
        
        [editorUIFrameController.validAttributesController setValidAttributesForElement:element];
    }
    
    [tableView enumerateAvailableRowViewsUsingBlock:^(NSTableRowView * rowView, NSInteger row) {
        if (row < 0 || row >= newAttributes.count)
        {
            return;
        }
        NSArray * texts = @[newAttributes[row][@"name"], newAttributes[row][@"value"]];
        for (NSInteger column = 0; column < 2; column++)
        {
            NSTextField * field = [rowView viewAtColumn:column];
            if (field != editedField)
            {
                field.stringValue = texts[column];
            }
        }
        rowView.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
        rowView.selected = [tableView isRowSelected:row];
    }];
    
    if (editedField == nil || editedColumn != 1)
    {
        return;     // the row of a name that someone edits is still there, so the name is the same
    }
    NSString * oldValue = oldAttributes[editedRow][@"value"];
    NSString * newValue = newAttributes[[newNames indexOfObject:oldNames[editedRow]]][@"value"];
    if ([newValue isEqualToString:oldValue])
    {
        return;
    }
    if ([editorUIFrameController.typingKeeper hasTypingInField:editedField])
    {
        self.fieldWithOldValue = editedField;
        [editorUIFrameController didKeepTypedValue];
    }
    else
    {
        editedField.currentEditor.string = newValue;
        [editedField.currentEditor selectAll:nil];
    }
}

//==================================================================================
//	xmlElementForAttributesTable
//==================================================================================

- (NSXMLElement *)xmlElementForAttributesTable
{
    return self.currentXmlElementForAttributesTable;
}

//==================================================================================
//	setXmlElementForAttributesTable
//==================================================================================

- (void)setXmlElementForAttributesTable:(NSXMLElement *)selectedElement
{
    if (self.isKeepingElement)
    {
        return;
    }
    
    [self abortEditing];

    //NSLog(@"setXmlElementForAttributesTable - %@", selectedElement);

    if (selectedElement == NULL)
    {
        NSLog(@"setXmlElementForAttributesTable NULL - use unsetXmlElementForAttributesTable instead");
    }
    else
    {
        if (selectedElement.kind != NSXMLElementKind)
        {
            NSLog(@"setXmlElementForAttributesTable selectedElement != NSXMLElementKind");
        }
    }
    
    self.currentXmlElementForAttributesTable = selectedElement;

    NSIndexSet * emptyIndexSet = [NSIndexSet indexSet];
    [self.xmlAttributesTableView selectRowIndexes:emptyIndexSet byExtendingSelection:NO];
    
    [self buildAttributesTableForElement];
    
    [macSVGDocumentWindowController.editorUIFrameController.attributeEditorController reloadData];
    [macSVGDocumentWindowController.editorUIFrameController.textEditorController reloadData];
}

//==================================================================================
//	unsetXmlElementForAttributesTable
//==================================================================================

- (void)unsetXmlElementForAttributesTable
{
    [macSVGDocumentWindowController.svgWebKitController.domMouseEventsController.svgPathEditor resetPathSegmentsArray];
    [macSVGDocumentWindowController.svgWebKitController.domMouseEventsController.svgPolylineEditor resetPolylinePointsArray];
    [macSVGDocumentWindowController.svgWebKitController.domMouseEventsController.svgLineEditor resetLinePoints];

    if (self.isKeepingElement)
    {
        return;
    }
    
    [self abortEditing];

    self.currentXmlElementForAttributesTable = NULL;
    
    NSIndexSet * emptyIndexSet = [NSIndexSet indexSet];
    [self.xmlAttributesTableView selectRowIndexes:emptyIndexSet byExtendingSelection:NO];
    
    [self buildAttributesTableForElement];
}

//==================================================================================
//	numberOfRowsInTableView
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return (self.xmlAttributesArray).count;
}

//==================================================================================
//	tableView:viewForTableColumn:row:
//==================================================================================

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSString * tableColumnIdentifier = tableColumn.identifier;
    
    NSString * textFieldIdentifier = [tableColumnIdentifier stringByAppendingString:@"TextField"];

    //NSTextField * resultView = (NSTextField *)[tableView makeViewWithIdentifier:textFieldIdentifier owner:self];
    NSTextField * resultView = (NSTextField *)[tableView makeViewWithIdentifier:textFieldIdentifier owner:NULL];

    //NSLog(@"tableView: viewForTableColumn:%@ row:%ld %@", tableColumnIdentifier, row, resultView);

    NSString * resultString = @"";

    if (resultView != NULL)
    {
        if (row < (self.xmlAttributesArray).count)
        {

            NSDictionary * attributeRecordDictionary = (self.xmlAttributesArray)[row];
            
            if ([textFieldIdentifier isEqualToString:@"AttributeColumnTextField"] == YES)
            {
                //resultView.delegate = self;
                resultView.editable = (macSVGDocumentWindowController.editorState.isViewOnly == NO);
                resultView.selectable = YES;    // to copy it
                resultString = attributeRecordDictionary[@"name"];
            }
            else if ([textFieldIdentifier isEqualToString:@"ValueColumnTextField"] == YES)
            {
                //resultView.delegate = self;
                resultView.editable = (macSVGDocumentWindowController.editorState.isViewOnly == NO);
                resultView.selectable = YES;    // to copy it
                resultString = attributeRecordDictionary[@"value"];
            }
        }
    }

    resultView.stringValue = resultString ?: @"";

    resultView.delegate = self;
    resultView.target = self;
    resultView.action = @selector(tableCellChanged:);

    return (NSView *)resultView;
}

//==================================================================================
//	tableView:objectValueForTableColumn:rowIndex
//==================================================================================

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    id objectValue = NULL;
    NSDictionary * attributeRecordDictionary = (self.xmlAttributesArray)[rowIndex];
    
    if (attributeRecordDictionary != NULL)
    {
        if ([aTableColumn.identifier isEqualToString:@"AttributeColumn"] == YES)
        {
            objectValue = attributeRecordDictionary[@"name"];
        } 
        else if ([aTableColumn.identifier isEqualToString:@"ValueColumn"] == YES)
        {
            objectValue = attributeRecordDictionary[@"value"];
        } 
    } 
    
    return objectValue;
}

//==================================================================================
//    changing the document
//==================================================================================

// Another default namespace would make other elements of the drawing, and a document with a prefix that is not
// declared cannot be read or shown
- (BOOL)canUseAttributeName:(NSString *)name
{
    NSXMLElement * element = self.currentXmlElementForAttributesTable;
    NSString * prefix = [NSXMLNode prefixForName:name];
    return element != nil && [name isEqualToString:@"xmlns"] == NO &&
            (prefix.length == 0 || [prefix isEqualToString:@"xml"] || [prefix isEqualToString:@"xmlns"] ||
            [element resolveNamespaceForName:name] != nil);
}

- (BOOL)setAttribute:(NSString *)name value:(NSString *)value actionName:(NSString *)actionName
{
    NSXMLElement * element = self.currentXmlElementForAttributesTable;
    if (value != nil && [self canUseAttributeName:name] == NO)
    {
        return NO;
    }
    BOOL changed = [self.documentChanging changeWithEditCommands:
            [[MacSVGEditCommandList alloc] initWithElement:element attribute:name value:value] actionName:actionName];
    if (changed == NO && value != nil)
    {
        // If the window says that someone else holds the element, the typed value can be copied there
        [macSVGDocumentWindowController.editorUIFrameController.editorArea showRefusals:@[] texts:@[value]];
    }
    return changed;
}

- (BOOL)renameAttribute:(NSString *)name to:(NSString *)newName
{
    NSXMLElement * element = self.currentXmlElementForAttributesTable;
    if ([self canUseAttributeName:newName] == NO || [element attributeForName:newName] != nil)
    {
        return NO;      // do not overwrite the other attribute
    }
    return [self.documentChanging changeWithEditCommands:
            [[MacSVGEditCommandList alloc] initWithElement:element renameAttribute:name to:newName] actionName:@"Rename Attribute"];
}

//==================================================================================
//    tableCellChanged:
//==================================================================================

- (IBAction)tableCellChanged:(id)sender
{
    //NSLog(@"XMLAttributesTableController tableCellChanged");

    NSTextField * cellTextField = sender;

    NSInteger rowIndex = [self.xmlAttributesTableView rowForView:cellTextField];

    if (rowIndex >= 0 && rowIndex < self.xmlAttributesArray.count)
    {
        NSString * attributeName = self.xmlAttributesArray[rowIndex][@"name"];
        NSString * attributeValue = self.xmlAttributesArray[rowIndex][@"value"];
        NSString * newText = cellTextField.stringValue;
        BOOL nameWasEdited = (cellTextField.tag == 0);
        
        if ([newText isEqualToString:(nameWasEdited ? attributeName : attributeValue)] == NO)
        {
            BOOL changed = nameWasEdited ? [self renameAttribute:attributeName to:newText] :
                    [self setAttribute:attributeName value:newText actionName:@"Change Attribute"];
            if (changed == NO)
            {
                NSBeep();
                self.textMovement = 0;
                [self reloadView];      // shows the old text again
            }
            else if (nameWasEdited)
            {
                attributeName = newText;
            }
        }

        // The table is sorted by name, so another name can have another row
        [self selectAttributeWithName:attributeName];
        rowIndex = self.xmlAttributesTableView.selectedRow;
        if ([[self selectedAttributeName] isEqualToString:attributeName] == NO)
        {
            return;     // the table does not list namespaces
        }

        if ((self.textMovement == NSTabTextMovement) || (self.textMovement == NSBacktabTextMovement))
        {
            NSInteger editColumnIndex = 0;
            if (cellTextField.tag == 0)
            {
                editColumnIndex = 1;
            }
                        
            NSTextField * nextTextField = [self.xmlAttributesTableView viewAtColumn:editColumnIndex row:rowIndex makeIfNecessary:YES];
            
            cellTextField.nextKeyView = nextTextField;

            //[nextTextField becomeFirstResponder];
            [nextTextField.window makeFirstResponder:nextTextField];

            [self.xmlAttributesTableView editColumn:editColumnIndex row:rowIndex withEvent:nil select:YES];

            self.textMovement = 0;

            //NSLog(@"editColumn:%ld row:%ld", editColumnIndex, rowIndex);
        }
    }
}

//==================================================================================
//	tableViewSelectionDidChange:
//==================================================================================

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
    //NSLog(@"XMLAttributesTableController tableViewSelectionDidChange");
    if (self.restoringSelection)
    {
        return;
    }
    
	id notificationObject = aNotification.object;
	if (notificationObject == self.xmlAttributesTableView)
	{
        NSInteger rowIndex = (self.xmlAttributesTableView).selectedRow;
        //NSInteger tableColumnIndex = [self.xmlAttributesTableView selectedColumn];

		//[self buildAttributesTableForElement];
		[self reloadData];
        [self showEditorsForRow:rowIndex];

        //NSIndexSet * xmlAttributesSelectedRowIndexes = [NSIndexSet indexSetWithIndex:rowIndex];
        //[self.xmlAttributesTableView selectRowIndexes:xmlAttributesSelectedRowIndexes byExtendingSelection:NO];

        //[self.xmlAttributesTableView editColumn:tableColumnIndex row:rowIndex withEvent:NULL select:NO];
	}
}

//==================================================================================
//	showEditorsForRow:
//==================================================================================

- (void)showEditorsForRow:(NSInteger)rowIndex      // -1 for the element
{
    EditorUIFrameController * editorUIFrameController =
            macSVGDocumentWindowController.editorUIFrameController;
            
    NSString * elementName = @"";
    NSString * attributeName = @"";
    
    if (self.currentXmlElementForAttributesTable != NULL)
    {
        elementName = (self.currentXmlElementForAttributesTable).name;
    
        if (rowIndex != -1)
        {
            NSMutableDictionary * attributeRecordDictionary =
                    (self.xmlAttributesArray)[rowIndex];
            
            attributeName = attributeRecordDictionary[@"name"];
        }
    }
    
    if (macSVGDocumentWindowController.creatingNewElement == NO)
    {
        [editorUIFrameController
                setValidEditorsForXMLNode:self.currentXmlElementForAttributesTable
                elementName:elementName
                attributeName:attributeName context:@"attribute"];
    }
}

// The table and the editors are different when the document can only be viewed
- (void)reloadForEditingChange
{
    [self reloadView];
    [self showEditorsForRow:self.xmlAttributesTableView.selectedRow];
}

//==================================================================================
//	addAttributeAction:
//==================================================================================

- (IBAction)addAttributeAction:(id)sender
{
    if ([macSVGDocumentWindowController refusesEditing])
    {
        return;
    }
    [self abortEditing];

    int index = 1;
    NSString * newAttributeName = NULL;
    NSString * defaultValue = @"0";

    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
    NSXMLDocument * svgXmlDocument = macSVGDocument.svgXmlDocument;
    NSXMLElement * rootElement = [svgXmlDocument rootElement];
    #pragma unused(rootElement)
    
    BOOL continueSearch = YES;

    EditorUIFrameController * editorUIFrameController =
            macSVGDocumentWindowController.editorUIFrameController;
            
    ValidAttributesController * validAttributesController = 
            editorUIFrameController.validAttributesController;
            
    NSString * aAttributeName = validAttributesController.selectedAttributeName;
    if (aAttributeName != NULL)
    {
        NSDictionary * aAttributeDictionary = validAttributesController.attributesDictionary[aAttributeName];
        
        // match was found for attribute name
        newAttributeName = aAttributeName;

        MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
                        
        NSArray * aDefaultValueArray = aAttributeDictionary[@"default_value"];
        if (aDefaultValueArray != NULL)
        {
            if (aDefaultValueArray.count > 0)
            {
                NSString * aDefaultValue = aDefaultValueArray[0];
                                        
                if ([aDefaultValue isEqualToString:@"#IMPLIED"] == YES)
                {
                    NSArray * valuesArray = aAttributeDictionary[@"attribute_type"];
                    
                    if (valuesArray.count > 0)
                    {
                        // first item from list of valid values
                        defaultValue = valuesArray[0];
                        
                        if ([defaultValue isEqualToString:@"ID"] == YES)
                        {
                            NSString * elementName = (self.currentXmlElementForAttributesTable).name;
                            defaultValue = [macSVGDocument uniqueIDForElementTagName:elementName pendingIDs:NULL];
                        }
                    }
                }
                else
                {
                    defaultValue = aDefaultValue;
                }
            }
        }

        if ([defaultValue isEqualToString:@"CDATA"] == YES)
        {
            defaultValue = @"";
        }
        
        continueSearch = NO;
    }
    
    // add a generic attribute name
    while (continueSearch == YES)
    {
        newAttributeName = [[NSString alloc] 
                initWithFormat:@"new_attribute_%d", index];
        
        BOOL matchFound = NO;
        
        for (NSDictionary * aAttributeDictionary in self.xmlAttributesArray)
        {
            NSString * aAttributeName= aAttributeDictionary[@"name"];
        
            if ([newAttributeName isEqualToString:aAttributeName] == YES)
            {
                matchFound = YES;
            }
        }
        
        if (matchFound == NO)
        {
            continueSearch = NO;
        }
        else
        {
            index++;
        }
    }

    // If the element already has the attribute, only select it: it keeps its value
    if ([self.currentXmlElementForAttributesTable attributeForName:newAttributeName] == nil &&
            [self setAttribute:newAttributeName value:defaultValue actionName:@"Add Attribute"] == NO)
    {
        NSBeep();
        return;
    }
    [self selectAttributeWithName:newAttributeName];
}

//==================================================================================
//	deleteAttributeAction:
//==================================================================================

- (IBAction)deleteAttributeAction:(id)sender
{
    if ([macSVGDocumentWindowController refusesEditing])
    {
        return;
    }
    [self abortEditing];
    
    NSString * attributeName = [self selectedAttributeName];    // the table allows only one selected row
    if (attributeName == nil)
    {
        return;
    }
    
    [self.xmlAttributesTableView selectRowIndexes:[NSIndexSet indexSet] byExtendingSelection:NO];
    if ([self setAttribute:attributeName value:nil actionName:@"Delete Attribute"] == NO)
    {
        NSBeep();
    }
}

//==================================================================================
//	selectedAttributeName
//==================================================================================

- (NSString *)selectedAttributeName
{
    NSString * result = NULL;

    NSInteger selectedRow = self.xmlAttributesTableView.selectedRow;
    
    if (selectedRow >= 0)
    {
        NSDictionary * attributeDictionary = [self.xmlAttributesArray objectAtIndex:selectedRow];
        
        result = [attributeDictionary objectForKey:@"name"];
    }
    
    return result;
}

//==================================================================================
//	selectAttributeWithName:
//==================================================================================

// The editors already show the attribute
- (void)selectRowOfShownAttribute:(NSString *)attributeName
{
    self.restoringSelection = YES;
    [self selectAttributeWithName:attributeName];
    self.restoringSelection = NO;
}

- (void)selectAttributeWithName:(NSString *)attributeName
{
    for (NSDictionary * attributeDictionary in self.xmlAttributesArray)
    {
        NSString * aAttributeName = [attributeDictionary objectForKey:@"name"];
        
        if ([aAttributeName isEqualToString:attributeName] == YES)
        {
            NSInteger rowIndex = [self.xmlAttributesArray indexOfObject:attributeDictionary];
            
            NSIndexSet * rowIndexSet = [NSIndexSet indexSetWithIndex:rowIndex];
            
            [self.xmlAttributesTableView selectRowIndexes:rowIndexSet byExtendingSelection:NO];
            
            break;
        }
    }
}

//==================================================================================
//	controlTextDidEndEditing:
//==================================================================================

- (void)controlTextDidEndEditing:(NSNotification *)aNotification
{
    //NSLog(@"XMLAttributesTableController controlTextDidEndEditing");
    
    //id sender = aNotification.object;
    //NSTextField * textField = sender;

    NSInteger rowIndex = self.xmlAttributesTableView.selectedRow;

    if (rowIndex >= 0)
    {
        NSDictionary * endEditingDictionary = aNotification.userInfo;
        
        NSNumber * textMovementNumber = [endEditingDictionary objectForKey:@"NSTextMovement"];
        NSInteger textMovement = textMovementNumber.integerValue;
        

        self.textMovement = textMovement;
        
        self.fieldWithOldValue = nil;
    }
    else
    {
        // editing did not end properly
        NSBeep();
    }
}

//==================================================================================
//	controlTextDidBeginEditing:
//==================================================================================

- (void)controlTextDidBeginEditing:(NSNotification *)aNotification
{
    //NSLog(@"XMLAttributesTableController controlTextDidBeginEditing");

    //id sender = aNotification.object;
    
    //NSTextField * textField = sender;
    //textField.backgroundColor = [NSColor whiteColor];
}

//==================================================================================
//	control:textShouldBeginEditing:
//==================================================================================

- (BOOL)control:(NSControl *)control textShouldBeginEditing:(NSText *)fieldEditor
{
    //NSLog(@"XMLAttributesTableController textShouldBeginEditing");

    return YES;
}

//==================================================================================
//	control:textShouldEndEditing:
//==================================================================================

- (BOOL)control:(NSControl *)control textShouldEndEditing:(NSText *)fieldEditor
{
    //NSLog(@"XMLAttributesTableController textShouldEndEditing");

    return YES;
}


//==================================================================================
//	control:textView:doCommandBySelector:
//==================================================================================

// The Esc key shows the value of someone else, not the one from before the typing
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector
{
    NSInteger row = [self.xmlAttributesTableView rowForView:control];
    if (commandSelector != @selector(cancelOperation:) || control != self.fieldWithOldValue ||
            row < 0 || row >= self.xmlAttributesArray.count)
    {
        return NO;
    }
    self.fieldWithOldValue = nil;
    [control abortEditing];
    control.stringValue = self.xmlAttributesArray[row][@"value"];
    [control.window makeFirstResponder:self.xmlAttributesTableView];
    [macSVGDocumentWindowController.editorUIFrameController.editorArea hideNoticeAboutValue];
    return YES;
}


@end
