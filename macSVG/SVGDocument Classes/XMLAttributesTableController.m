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
//	buildAttributesTableForElement
//==================================================================================

- (void)buildAttributesTableForElement
{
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
    
    NSMutableArray * buildArray = [[NSMutableArray alloc] init];
    
    if (self.currentXmlElementForAttributesTable != NULL)
    {
        if ((self.currentXmlElementForAttributesTable).kind == NSXMLElementKind)
        {
            NSXMLElement * selectedXmlElement = self.currentXmlElementForAttributesTable;
            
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
    
    NSArray * sortedArray = [buildArray sortedArrayUsingFunction:nameSort context:NULL];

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
    NSString * selectedAttributeName = [self selectedAttributeName];

    [self abortEditing];

    [self buildAttributesTableForElement];
    [self reloadData];
    
    // Reloading the table view deselects the row without a notification, so the editors still show the attribute
    if (selectedAttributeName != nil)
    {
        self.restoringSelection = YES;
        [self selectAttributeWithName:selectedAttributeName];
        self.restoringSelection = NO;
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
    [self abortEditing];

    self.currentXmlElementForAttributesTable = NULL;
    
    [macSVGDocumentWindowController.svgWebKitController.domMouseEventsController.svgPathEditor resetPathSegmentsArray];
    [macSVGDocumentWindowController.svgWebKitController.domMouseEventsController.svgPolylineEditor resetPolylinePointsArray];
    [macSVGDocumentWindowController.svgWebKitController.domMouseEventsController.svgLineEditor resetLinePoints];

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
                resultView.editable = YES;
                resultString = attributeRecordDictionary[@"name"];
            }
            else if ([textFieldIdentifier isEqualToString:@"ValueColumnTextField"] == YES)
            {
                //resultView.delegate = self;
                resultView.editable = YES;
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
    return [self.documentChanging changeWithEditCommands:
            [[MacSVGEditCommandList alloc] initWithElement:element attribute:name value:value] actionName:actionName];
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

        //NSIndexSet * xmlAttributesSelectedRowIndexes = [NSIndexSet indexSetWithIndex:rowIndex];
        //[self.xmlAttributesTableView selectRowIndexes:xmlAttributesSelectedRowIndexes byExtendingSelection:NO];

        //[self.xmlAttributesTableView editColumn:tableColumnIndex row:rowIndex withEvent:NULL select:NO];
	}
}

//==================================================================================
//	addAttributeAction:
//==================================================================================

- (IBAction)addAttributeAction:(id)sender
{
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
            
    NSTableView * validAttributesTableView = validAttributesController.validAttributesTableView;
    
    if (validAttributesTableView.superview != NULL)
    {
        // Valid Attributes list is visible, check for a selection there
        NSInteger selectedRow = validAttributesTableView.selectedRow;

        if (selectedRow != -1)
        {
            NSArray * attributeKeysArray = validAttributesController.attributeKeysArray;
            NSMutableDictionary * attributesDictionary = validAttributesController.attributesDictionary;
            
            NSString * aAttributeName = attributeKeysArray[selectedRow];
            NSMutableDictionary * aAttributeDictionary = attributesDictionary[aAttributeName];
            
            if (aAttributeName != NULL)
            {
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
        }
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


@end
