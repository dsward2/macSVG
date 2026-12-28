//
//  PointsAttributeEditor.m
//  PointsAttributeEditor
//
//  Created by Douglas Ward on 9/10/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "PointsAttributeEditor.h"
#import "PointsTableRowView.h"
#import "MacSVGPlugin/MacSVGPluginCallbacks.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "DOMSelectionControlsManager.h"
#import "SVGWebKitController.h"
#import "SVGPolylineEditor.h"
#import "DOMMouseEventsController.h"

@implementation PointsAttributeEditor

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
}

//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib
{
    [super awakeFromNib];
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
    }
    
    return self;
}

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"Points Attribute Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"polyline"] == YES)
    {
        result = self.pluginName;
    }
    else if ([elementName isEqualToString:@"polygon"] == YES)
    {
        result = self.pluginName;
    }

    return result;
}

//==================================================================================
//	isEditorForElement:elementName:attribute:
//==================================================================================

// return label if this editor can edit specified element and attribute
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName attribute:(NSString *)attributeName
{   
    NSString * result = NULL;

    if ([elementName isEqualToString:@"polyline"] == YES)
    {
        if ([attributeName isEqualToString:@"points"] == YES)
        {
            result = self.pluginName;
        }
    }
    else if ([elementName isEqualToString:@"polygon"] == YES)
    {
        if ([attributeName isEqualToString:@"points"] == YES)
        {
            result = self.pluginName;
        }
    }
    
    return result;
}

//==================================================================================
//	editorPriority:context:
//==================================================================================

- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context
{
    return 30;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

//==================================================================================
//	beginEditForXMLElement:domElement:attributeName:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement 
        attributeName:(NSString *)newAttributeName
        existingValue:(NSString *)existingValue
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement attributeName:newAttributeName
            existingValue:existingValue];

    self.pointsArray = [NSMutableArray array];

    [self loadPointsData];
    
    [pointsTableView reloadData];

    return result;
}

//==================================================================================
//	beginEditForXMLElement:domElement:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetElement
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetElement];

    self.pointsArray = [NSMutableArray array];

    [self loadPointsData];
    
    [pointsTableView reloadData];
    
    return result;
}

#pragma clang diagnostic pop

//==================================================================================
//	loadPointsData
//==================================================================================

- (void)loadPointsData
{
    NSXMLNode * pointsAttributeNode = [self.pluginTargetXMLElement attributeForName:@"points"];
    loadedPointsString = [pointsAttributeNode.stringValue copy];
    if (pointsAttributeNode != NULL)
    {
        //NSString * valuesAttributeValue = [valuesAttributeNode stringValue];
        //[valuesTextView setString:valuesAttributeValue];
        
        [self configurePointsTableView];
    }
    else
    {
        [self.pointsArray removeAllObjects];
    }
    loadedPointsArray = [[NSArray alloc] initWithArray:self.pointsArray copyItems:YES];
}

//==================================================================================
//	configurePointsTableView
//==================================================================================

- (void)configurePointsTableView
{
    self.pointsArray = [NSMutableArray array];

    /*
    pointsTableView.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;

    while(pointsTableView.tableColumns.count > 0)
    {
        [pointsTableView removeTableColumn:pointsTableView.tableColumns.lastObject];
    }
    
    pointsTableView.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    
    NSTableColumn * indexTableColumn = [[NSTableColumn alloc] initWithIdentifier:@"#"];
    indexTableColumn.title = @"#";
    indexTableColumn.width = 30.0f;
    indexTableColumn.minWidth = 30.0f;
    indexTableColumn.maxWidth = 100.0f;
    [pointsTableView addTableColumn:indexTableColumn];
    
    CGFloat tableWidth = pointsTableView.bounds.size.width - 30.0f;

    CGFloat columnWidth = tableWidth / 2.0f;

    NSTableColumn * xTableColumn = [[NSTableColumn alloc] initWithIdentifier:@"x"];
    xTableColumn.title = @"x";
    xTableColumn.width = columnWidth;
    xTableColumn.minWidth = 60.0f;
    xTableColumn.maxWidth = 100.0f;
    [pointsTableView addTableColumn:xTableColumn];

    NSTableColumn * yTableColumn = [[NSTableColumn alloc] initWithIdentifier:@"y"];
    yTableColumn.title = @"y";
    yTableColumn.width = columnWidth;
    yTableColumn.minWidth = 60.0f;
    yTableColumn.maxWidth = 100.0f;
    [pointsTableView addTableColumn:yTableColumn];
    */

    NSXMLElement * animateMotionElement = self.pluginTargetXMLElement;

    NSXMLNode * pointsAttributeNode = [animateMotionElement attributeForName:@"points"];
    if (pointsAttributeNode != NULL)
    {
        NSString * pointsAttributeString = pointsAttributeNode.stringValue;
        
        if (pointsAttributeString.length > 0)
        {
            NSCharacterSet * pointsDelimitersCharacterSet = [NSCharacterSet characterSetWithCharactersInString:@", ;\t\n\r"];
            NSMutableArray * pointsValuesArray = [[pointsAttributeString
                    componentsSeparatedByCharactersInSet:pointsDelimitersCharacterSet] mutableCopy];
            [pointsValuesArray removeObject:@""];   // for example between the comma and the space in "10, 20"

            NSInteger pointsValuesArrayCount = pointsValuesArray.count;
            
            for (NSInteger i = 0; i + 1 < pointsValuesArrayCount; i+=2)
            {
                NSString * xString = pointsValuesArray[i];
                NSString * yString = pointsValuesArray[i + 1];
                
                NSMutableDictionary * pointDictionary = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                        xString, @"x",
                        yString, @"y",
                        NULL];

                [self.pointsArray addObject:pointDictionary];
            }
        }
    }
    
    [pointsTableView reloadData];
    
    pointsTableView.rowHeight = 14.0f;
}

//==================================================================================
//	numberOfRowsInTableView:
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return (self.pointsArray).count;
}

//==================================================================================
//	itemTextFieldUpdated:
//==================================================================================

- (IBAction)itemTextFieldUpdated:(id)sender
{
    NSInteger rowIndex = [pointsTableView rowForView:sender];
    NSInteger columnIndex = [pointsTableView columnForView:sender];
    
    NSString * stringValue = [sender stringValue];
    
    stringValue = [stringValue copy];
    
    if ((rowIndex >= 0) && (rowIndex < (NSInteger)(self.pointsArray).count))
    {
        NSMutableDictionary * pointDictionary = (self.pointsArray)[rowIndex];
        
        if (columnIndex == 1)   // x column
        {
            pointDictionary[@"x"] = stringValue;
        }
        else if (columnIndex == 2)  // y column
        {
            pointDictionary[@"y"] = stringValue;
        }
        
        NSTextField * textField = sender;
        textField.backgroundColor = [NSColor clearColor];
    }
    else
    {
        NSBeep();
    }
}

//==================================================================================
//	controlTextDidEndEditing:
//==================================================================================

- (void)controlTextDidEndEditing:(NSNotification *)aNotification
{
    id sender = aNotification.object;
    
    [self itemTextFieldUpdated:sender];
}

//==================================================================================
//	controlTextDidBeginEditing:
//==================================================================================

- (void)controlTextDidBeginEditing:(NSNotification *)aNotification
{
    id sender = aNotification.object;
    
    NSTextField * textField = sender;
    textField.backgroundColor = [NSColor whiteColor];
}

//==================================================================================
//	control:textShouldBeginEditing:
//==================================================================================

- (BOOL)control:(NSControl *)control textShouldBeginEditing:(NSText *)fieldEditor
{
    return YES;
}

//==================================================================================
//	control:textShouldEndEditing:
//==================================================================================

- (BOOL)control:(NSControl *)control textShouldEndEditing:(NSText *)fieldEditor
{
    return YES;
}

//==================================================================================
//	tableView:rowViewForRow:
//==================================================================================

- (NSTableRowView *)tableView:(NSTableView *)tableView
                rowViewForRow:(NSInteger)row
{
    // from http://stackoverflow.com/questions/10910779/coloring-rows-in-view-based-nstableview
    static NSString* const kRowIdentifier = @"PointsTableRowView";
    
    //PointsTableRowView * rowView = [tableView makeViewWithIdentifier:kRowIdentifier owner:self];
    PointsTableRowView * rowView = [tableView makeViewWithIdentifier:kRowIdentifier owner:NULL];

    if (rowView == NULL)
    {
        // Size doesn't matter, the table will set it
        rowView = [[PointsTableRowView alloc] initWithFrame:NSZeroRect];

        // This seemingly magical line enables your view to be found
        // next time "makeViewWithIdentifier" is called.
        rowView.identifier = kRowIdentifier; 
    }

    // Can customize properties here. Note that customizing
    // 'backgroundColor' isn't going to work at this point since the table
    // will reset it later. Use 'didAddRow' to customize if desired.

    return rowView;
}

//==================================================================================
//	tableView:viewForTableColumn:row:
//==================================================================================

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    //NSTextField * resultView = [tableView makeViewWithIdentifier:tableColumn.identifier owner:self];
    
    NSString * tableCellIndentifier = [NSString stringWithFormat:@"%@Cell", tableColumn.identifier];
    
    NSTableCellView * resultView = [tableView makeViewWithIdentifier:tableCellIndentifier owner:NULL];

    NSString * resultString = @"";

    if (row < (self.pointsArray).count)
    {
        NSString * tableColumnIdentifier = tableColumn.identifier;
        
        if ([tableColumnIdentifier isEqualToString:@"#"] == YES)
        {
            resultString = [NSString stringWithFormat:@"%ld", (row + 1)];
            resultView.textField.editable = NO;
        }
        else
        {
            resultView.textField.editable = YES;
            resultView.textField.delegate = self;
        
            NSMutableDictionary * pointDictionary = (self.pointsArray)[row];

            if ([tableColumnIdentifier isEqualToString:@"x"] == YES)
            {
                resultString = pointDictionary[@"x"];
            }
            else if ([tableColumnIdentifier isEqualToString:@"y"] == YES)
            {
                resultString = pointDictionary[@"y"];
            }
        }
    }

    resultView.textField.stringValue = resultString ?: @"";
    
    return resultView;
}

//==================================================================================
//	tableViewSelectionDidChange:
//==================================================================================

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
	id aTableView = aNotification.object;
	if (aTableView == pointsTableView)
	{
        [self refreshSelectedRow];
    }
}

//==================================================================================
//	refreshSelectedRow
//==================================================================================

- (void)refreshSelectedRow
{
    NSInteger rowIndex = pointsTableView.selectedRow;

    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];

    DOMSelectionControlsManager * domSelectionControlsManager =
            macSVGDocumentWindowController.svgXMLDOMSelectionManager.domSelectionControlsManager;
    
    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];
    SVGPolylineEditor * svgPolylineEditor = [domMouseEventsController svgPolylineEditor];
    
    if (rowIndex >= 0)
    {
        if (highlightSelectedPointCheckbox.state == YES)
        {
            svgPolylineEditor.polylinePointIndex = rowIndex;
            
            domSelectionControlsManager.segmentStrokeWidth =
                    (highlightStrokeWidthTextField.stringValue).floatValue;
            domSelectionControlsManager.segmentStrokeHexColor =
                    [self hexColorFromColorWell:highlightColorWell];

            [self highlightPolylinePoint];
        }
        else
        {
            [self removeHighlightPolylinePoint];
        }
    }
    else
    {
        svgPolylineEditor.polylinePointIndex = -1;
        
        [self removeHighlightPolylinePoint];
    }
}

//==================================================================================
//	highlightPolylinePoint
//==================================================================================

- (void)highlightPolylinePoint
{
    if (highlightSelectedPointCheckbox.state == YES)
    {
        NSInteger selectedRow = pointsTableView.selectedRow;
        
        if (selectedRow != -1)
        {
            NSWindow * keyWindow = NSApp.keyWindow;
            id firstResponder = keyWindow.firstResponder;
            if (firstResponder != pointsTableView)
            {
                [keyWindow makeFirstResponder:pointsTableView];
            }

            MacSVGDocumentWindowController * macSVGDocumentWindowController = [self.macSVGDocument macSVGDocumentWindowController];
            
            DOMSelectionControlsManager * domSelectionControlsManager =
                    macSVGDocumentWindowController.svgXMLDOMSelectionManager.domSelectionControlsManager;
            
            domSelectionControlsManager.segmentStrokeWidth = 0;
            if (highlightUseCustomStrokeWidthCheckbox.state == YES)
            {
                domSelectionControlsManager.segmentStrokeWidth = (highlightStrokeWidthTextField.stringValue).floatValue;
            }
    
            domSelectionControlsManager.segmentStrokeHexColor = [self hexColorFromColorWell:highlightColorWell];

            [domSelectionControlsManager highlightPolylinePoint];
        }
    }
}

//==================================================================================
//	removeHighlightPolylinePoint
//==================================================================================

- (void)removeHighlightPolylinePoint
{
    NSInteger selectedRow = pointsTableView.selectedRow;

    if (selectedRow != -1)
    {
        MacSVGDocumentWindowController * macSVGDocumentWindowController =
                [self.macSVGDocument macSVGDocumentWindowController];
        
        DOMSelectionControlsManager * domSelectionControlsManager =
                macSVGDocumentWindowController.svgXMLDOMSelectionManager.domSelectionControlsManager;
        
        [domSelectionControlsManager removeDOMPolylinePointHighlight];
    }
}

//==================================================================================
//	hexColorFromColorWell
//==================================================================================

- (NSString *)hexColorFromColorWell:(NSColorWell *)aColorWell
{
    NSColor * aColor = aColorWell.color;
    
    NSString * hexColor = [self hexadecimalValueOfAnNSColor:aColor];
    
    return hexColor;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

//==================================================================================
//	updateEditForXMLElement:domElement:info:updatePathLength:
//==================================================================================

- (void)updateEditForXMLElement:(NSXMLElement *)xmlElement domElement:(DOMElement *)domElement info:(id)infoData updatePathLength:(BOOL)updatePathLength
{
    [self loadPointsData];
    
    [pointsTableView reloadData];
}

#pragma clang diagnostic pop

//==================================================================================
//	hexadecimalValueOfAnNSColor
//==================================================================================

-(NSString *)hexadecimalValueOfAnNSColor:(NSColor *)aColor
{
    CGFloat redFloatValue, greenFloatValue, blueFloatValue;
    int redIntValue, greenIntValue, blueIntValue;
    NSString *redHexValue, *greenHexValue, *blueHexValue;

    // Convert the NSColor to the RGB color space before we can access its components
    //NSColor * convertedColor = [aColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    NSColor * convertedColor = [aColor colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];

    if(convertedColor)
    {
        // Get the red, green, and blue components of the color
        [convertedColor getRed:&redFloatValue green:&greenFloatValue blue:&blueFloatValue alpha:NULL];

        // Convert the components to numbers (unsigned decimal integer) between 0 and 255
        redIntValue = redFloatValue * 255.99999f;
        greenIntValue = greenFloatValue * 255.99999f;
        blueIntValue = blueFloatValue * 255.99999f;

        // Convert the numbers to hex strings
        redHexValue=[NSString stringWithFormat:@"%02x", redIntValue]; 
        greenHexValue=[NSString stringWithFormat:@"%02x", greenIntValue];
        blueHexValue=[NSString stringWithFormat:@"%02x", blueIntValue];

        // Concatenate the red, green, and blue components' hex strings together with a "#"
        return [NSString stringWithFormat:@"#%@%@%@", redHexValue, greenHexValue, blueHexValue];
    }
    return nil;
}

//==================================================================================
//	cancelButtonAction
//==================================================================================

- (IBAction)cancelButtonAction:(id)sender
{
}

//==================================================================================
//	applyChangesButtonAction:
//==================================================================================

- (IBAction)applyChangesButtonAction:(id)sender
{
    [self endEditingInTable:pointsTableView];

    NSMutableString * pointsString = [NSMutableString string];
    NSInteger indexOfObject = 0;
    for (NSMutableDictionary * pointDictionary in self.pointsArray)
    {
        NSString * xString = pointDictionary[@"x"];
        NSString * yString = pointDictionary[@"y"];

        if (indexOfObject > 0)
        {
            [pointsString appendString:@" "];
        }

        [pointsString appendString:xString];
        [pointsString appendString:@","];
        [pointsString appendString:yString];
        
        indexOfObject++;
    }

    loadedPointsString = (pointsString.length > 0) ? [pointsString copy] : NULL;
    loadedPointsArray = [[NSArray alloc] initWithArray:self.pointsArray copyItems:YES];
    [self.macSVGPluginCallbacks setAttribute:@"points" value:loadedPointsString
            ofElement:[self targetElement] actionName:@"Edit Points" gesture:NULL];
}

//==================================================================================
//	endEditingInTable:
//==================================================================================

// Take over a value that is still being typed
- (void)endEditingInTable:(NSTableView *)tableView
{
    NSResponder * firstResponder = tableView.window.firstResponder;
    if ([firstResponder isKindOfClass:[NSTextView class]] == YES)
    {
        id textDelegate = ((NSTextView *)firstResponder).delegate;
        if (([textDelegate isKindOfClass:[NSView class]] == YES) && ([textDelegate isDescendantOf:tableView] == YES))
        {
            [tableView.window makeFirstResponder:tableView];
        }
    }
}

//==================================================================================
//	targetElement
//==================================================================================

// Undo can put a copy of the element into the document, so look it up each time
- (NSXMLElement *)targetElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    return [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
}

//==================================================================================
//	attributesDidChange
//==================================================================================

// Undo, the attributes table or a drag in the drawing may have changed the points. If not, keep the rows,
// because they can have changes that are not applied yet.
- (void)attributesDidChange
{
    NSXMLElement * targetElement = [self targetElement];
    NSString * pointsString = [targetElement attributeForName:@"points"].stringValue;
    if ((targetElement != NULL) && (pointsString != loadedPointsString) && ([pointsString isEqualToString:loadedPointsString] == NO))
    {
        self.pluginTargetXMLElement = targetElement;
        if (([self.pointsArray isEqualToArray:loadedPointsArray] == NO) && [self keepsTypedValue])
        {
            loadedPointsString = [pointsString copy];
            return;
        }
        [self loadPointsData];
        [pointsTableView reloadData];
    }
}

//==================================================================================
//	addPointsRow:
//==================================================================================

- (IBAction)addPointsRow:(id)sender
{
    NSInteger selectedRow = pointsTableView.selectedRow;
    
    NSMutableDictionary * newPointDictionary = NULL;
    
    if (selectedRow >= 0)
    {
        newPointDictionary = [(self.pointsArray)[selectedRow] mutableCopy];
    }
    else
    {
        newPointDictionary = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                @"0", @"x",
                @"0", @"y",
                NULL];
    }
    
    [self.pointsArray insertObject:newPointDictionary atIndex:(selectedRow + 1)];
    
    [pointsTableView reloadData];
    
    NSIndexSet * rowIndexSet = [NSIndexSet indexSetWithIndex:(selectedRow + 1)];
    [pointsTableView selectRowIndexes:rowIndexSet byExtendingSelection:NO];
}

//==================================================================================
//	deletePointsRow:
//==================================================================================

- (IBAction)deletePointsRow:(id)sender
{
    NSInteger selectedRow = pointsTableView.selectedRow;

    if (selectedRow >= 0)
    {
        [self.pointsArray removeObjectAtIndex:selectedRow];
        
        [pointsTableView reloadData];
    }
}

//==================================================================================
//	highlightSelectedPointCheckboxAction:
//==================================================================================

-(IBAction)highlightSelectedPointCheckboxAction:(id)sender
{
    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self.macSVGDocument macSVGDocumentWindowController];

    id svgWebKitController = macSVGDocumentWindowController.svgWebKitController;
    id domMouseEventsController = [svgWebKitController domMouseEventsController];
    SVGPolylineEditor * svgPolylineEditor = [domMouseEventsController svgPolylineEditor];
    
    svgPolylineEditor.highlightSelectedPoint = highlightSelectedPointCheckbox.state;
    
    [self refreshSelectedRow];
}





@end
