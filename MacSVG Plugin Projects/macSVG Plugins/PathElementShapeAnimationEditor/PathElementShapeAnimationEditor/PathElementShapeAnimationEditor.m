//
//  PathElementShapeAnimationEditor.m
//  PathElementShapeAnimationEditor
//
//  Created by Douglas Ward on 8/14/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "PathElementShapeAnimationEditor.h"
#import "AnimatePopoverViewController.h"
#import "AnimationPathsPopoverViewController.h"

@implementation PathElementShapeAnimationEditor


//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) {
        // Initialization code here.
    }
    
    return self;
}

//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib
{
    [super awakeFromNib];
}

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"Path Element Shape Animation Editor";
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;
    if ([elementName isEqualToString:@"path"] == YES)
    {
        result = self.pluginName;
    }
    else if ([elementName isEqualToString:@"animate"] == YES)
    {
        if (aElement != NULL)
        {
            NSXMLElement * parentElement = (NSXMLElement *)aElement.parent;
            NSString * parentElementName = parentElement.name;
            if ([parentElementName isEqualToString:@"path"] == YES)
            {
                result = self.pluginName;
            }
        }
    }
    return result;
}

//==================================================================================
//	isEditorForElement:elementName:attribute:
//==================================================================================

// return label if this editor can edit specified element and attribute
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName attribute:(NSString *)attributeName
{
    return NULL;
}

//==================================================================================
//	editorPriority:context:
//==================================================================================

- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context
{
    NSInteger result = 10;
    
    NSString * targetElementName = targetElement.name;
    
    if ([targetElementName isEqualToString:@"path"] == YES)
    {
        NSArray * animateElementsArray = [targetElement elementsForName:@"animate"];
        
        for (NSXMLElement * aAnimateElement in animateElementsArray)
        {
            NSXMLNode * animateAttributeNameNode = [aAnimateElement attributeForName:@"attributeName"];
            if (animateAttributeNameNode != NULL)
            {
                NSString * animateAttributeNameString = animateAttributeNameNode.stringValue;
                
                if ([animateAttributeNameString isEqualToString:@"d"] == YES)
                {
                    // animate element for path shape found
                    result = 40;
                }
            }
        }
    }
    
    return result;
}

//==================================================================================
//	loadPluginViewInScrollView:
//==================================================================================

- (BOOL)loadPluginViewInScrollView:(NSScrollView *)scrollView
{
    BOOL result = [super loadPluginViewInScrollView:scrollView];
        
    return result;
}


#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

//==================================================================================
//	beginEditForXMLElement:domElement:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement];

    [self attributesDidChange];     // shows the elements, and selects the same one if it is still there
    
    return result;
}

#pragma clang diagnostic pop

//==================================================================================
//	attributesDidChange
//==================================================================================

// Undo, the attributes table or this editor may have changed the elements. The selected row stays selected.
- (void)attributesDidChange
{
    NSString * selectedMacsvgid = selectedAnimateMacsvgid;

    [self.animateElementsTableView reloadData];

    [self selectAnimateElementWithMacsvgid:selectedMacsvgid];
}

//==================================================================================
//	selectAnimateElementWithMacsvgid:
//==================================================================================

- (void)selectAnimateElementWithMacsvgid:(NSString *)macsvgid
{
    NSArray<NSXMLElement *> * animateElements = [self animateElements];
    NSMutableIndexSet * rowIndexes = [NSMutableIndexSet indexSet];
    for (NSInteger i = 0; i < animateElements.count; i++)
    {
        if ([[animateElements[i] attributeForName:@"macsvgid"].stringValue isEqualToString:macsvgid])
        {
            [rowIndexes addIndex:i];
        }
    }
    [self.animateElementsTableView selectRowIndexes:rowIndexes byExtendingSelection:NO];

    [self rememberSelectedAnimateElement];
    [self enableButtons];
}

- (void)rememberSelectedAnimateElement
{
    selectedAnimateMacsvgid = [[self animateElementAtCount:self.animateElementsTableView.selectedRow]
            attributeForName:@"macsvgid"].stringValue;
}

//==================================================================================
//	addAnimateElementButtonAction:
//==================================================================================

- (IBAction)addAnimateElementButtonAction:(id)sender
{
    NSButton *targetButton = (NSButton *)sender;
    
    // configure the preferred position of the popover
    [animatePopover showRelativeToRect:targetButton.bounds ofView:sender preferredEdge:NSMaxYEdge];

    [animatePopoverViewController loadSettingsForNewAnimateElement];
}

//==================================================================================
//	editAnimateElementButtonAction:
//==================================================================================

- (IBAction)editAnimateElementButtonAction:(id)sender
{
    NSButton *targetButton = (NSButton *)sender;

    NSXMLElement * animateElement = [self animateElementAtCount:self.animateElementsTableView.selectedRow];
    if (animateElement == NULL)
    {
        NSBeep();
        return;
    }

    // configure the preferred position of the popover
    [animatePopover showRelativeToRect:targetButton.bounds ofView:sender preferredEdge:NSMaxYEdge];

    [animatePopoverViewController loadSettingsForAnimateElement:animateElement];
}

//==================================================================================
//	deleteAnimateElementButtonAction:
//==================================================================================

- (IBAction)deleteAnimateElementButtonAction:(id)sender
{
    NSInteger rowIndex = self.animateElementsTableView.selectedRow;
    NSXMLElement * animateElement = [self animateElementAtCount:rowIndex];
    if (animateElement == NULL)
    {
        NSBeep();
        return;
    }

    NSXMLElement * changedCopy = [[self pathElement] copy];
    [changedCopy removeChildAtIndex:animateElement.index];
    if ([self.macSVGPluginCallbacks changeElementsToCopies:@[changedCopy] actionName:@"Remove Animation"] == NO)
    {
        return;     // for example because the path is locked
    }

    // select the next one, or the last one
    NSInteger nextRowIndex = MIN(rowIndex, (NSInteger)[self animateElements].count - 1);
    [self.animateElementsTableView reloadData];
    [self selectAnimateElementWithMacsvgid:
            [[self animateElementAtCount:nextRowIndex] attributeForName:@"macsvgid"].stringValue];
}

//==================================================================================
//	manageAnimationPathButtonAction:
//==================================================================================

- (IBAction)manageAnimationPathButtonAction:(id)sender
{
    NSXMLElement * pathElement = [self pathElement];
    NSXMLElement * animateElement = [self animateElementAtCount:self.animateElementsTableView.selectedRow];
    if (pathElement == NULL || animateElement == NULL)
    {
        NSBeep();
        return;
    }

    [animationPathsPopoverViewController loadSettingsForMasterPathElement:pathElement animateElement:animateElement];

    // configure the preferred position of the popover
    NSButton * targetButton = (NSButton *)sender;
    [animationPathsPopover showRelativeToRect:targetButton.bounds ofView:sender preferredEdge:NSMaxYEdge];
}

//==================================================================================
//	setAttributes:ofAnimateElementWithMacsvgid:
//==================================================================================

// An empty value removes the attribute. Other attributes stay as they are.
- (BOOL)setAttributes:(NSDictionary<NSString *, NSString *> *)attributes ofAnimateElementWithMacsvgid:(NSString *)macsvgid
{
    NSXMLElement * animateElement = (macsvgid == NULL) ? NULL :
            [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];

    NSMutableDictionary<NSString *, NSString *> * values = [NSMutableDictionary dictionary];
    for (NSString * attributeName in attributes)
    {
        if (attributes[attributeName].length > 0)
        {
            values[attributeName] = attributes[attributeName];
        }
    }
    return [self.macSVGPluginCallbacks setAttributes:[attributes.allKeys sortedArrayUsingSelector:@selector(compare:)]
            values:values ofElement:animateElement actionName:@"Edit Animation" gesture:nil];
}

//==================================================================================
//	pathElement
//==================================================================================

// The path in the document now. Undo can replace the element that the editor was opened for.
- (NSXMLElement *)pathElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    NSXMLElement * element = (macsvgid == NULL) ? NULL : [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];

    if ([element.name isEqualToString:@"animate"])
    {
        element = (element.parent.kind == NSXMLElementKind) ? (NSXMLElement *)element.parent : NULL;
    }
    return [element.name isEqualToString:@"path"] ? element : NULL;
}

//==================================================================================
//	animateElements
//==================================================================================

// The <animate> elements that change the shape of the path
- (NSArray<NSXMLElement *> *)animateElements
{
    NSMutableArray<NSXMLElement *> * result = [NSMutableArray array];
    for (NSXMLElement * animateElement in [[self pathElement] elementsForName:@"animate"])
    {
        if ([[animateElement attributeForName:@"attributeName"].stringValue isEqualToString:@"d"])
        {
            [result addObject:animateElement];
        }
    }
    return result;
}

//==================================================================================
//	numberOfRowsInTableView:
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    NSInteger result = 0;
    
    if (aTableView == self.animateElementsTableView)
    {
        result = [self animateElements].count;
    }
    
    return result;
}

//==================================================================================
//	animateElementAtCount:
//==================================================================================

- (NSXMLElement *)animateElementAtCount:(NSInteger)countIndex
{
    NSArray<NSXMLElement *> * animateElements = [self animateElements];
    return (countIndex >= 0 && countIndex < animateElements.count) ? animateElements[countIndex] : NULL;
}

//==================================================================================
//	animateElementsTableViewObjectValueForTableColumn:row:
//==================================================================================

- (id)animateElementsTableViewObjectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    NSString * result = @"Missing Result";
    
    NSString * tableColumnTitle= aTableColumn.identifier;
    
    if ([tableColumnTitle isEqualToString:@"AnimateIndex"] == YES)
    {
        NSString * rowIndexString = [NSString stringWithFormat:@"%ld", (rowIndex + 1)];
        result = rowIndexString;
    }
    else if ([tableColumnTitle isEqualToString:@"AnimateID"] == YES)
    {
        NSXMLElement * animateElement = [self animateElementAtCount:rowIndex];

        if (animateElement != NULL)
        {
            NSXMLNode * idAttributeNode = [animateElement attributeForName:@"id"];
            NSString * idAttributeString = idAttributeNode.stringValue;
            result = idAttributeString;
        }
    }
    
    return result;
}

//==================================================================================
//    tableView:viewForTableColumn:row:
//==================================================================================

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSString * tableColumnIdentifier = tableColumn.identifier;
    
    //NSTableCellView * tableCellView = (NSTableCellView *)[tableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
    NSTableCellView * tableCellView = (NSTableCellView *)[tableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

    NSString * resultString = @"";

    if (tableCellView != NULL)
    {
        resultString = [self tableView:tableView objectValueForTableColumn:tableColumn row:row];
    }
    
    tableCellView.textField.stringValue = resultString ?: @"";
    
    return (NSView *)tableCellView;
}

//==================================================================================
//	tableView:objectValueForTableColumn:row:
//==================================================================================

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    NSString * result = @"Missing Result";
    
    if (aTableView == self.animateElementsTableView)
    {
        result = [self animateElementsTableViewObjectValueForTableColumn:aTableColumn row:rowIndex];
    }
    
    return result;
}

//==================================================================================
//	tableViewSelectionDidChange:
//==================================================================================

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
	id aTableView = aNotification.object;
    if (aTableView == self.animateElementsTableView)
    {
        [self rememberSelectedAnimateElement];
        [self enableButtons];
    }
}

//==================================================================================
//	addAnimateElementWithAttributes:
//==================================================================================

// Adds the element with all its attributes in one Undo step, and selects its row
- (BOOL)addAnimateElementWithAttributes:(NSDictionary<NSString *, NSString *> *)attributes
{
    NSXMLElement * pathElement = [self pathElement];
    if (pathElement == NULL)
    {
        NSBeep();
        return NO;
    }

    NSString * macsvgid = (self.macSVGPluginCallbacks).newMacsvgid;
    NSXMLElement * newAnimateElement = [[NSXMLElement alloc] initWithName:@"animate"];
    [newAnimateElement addAttribute:[NSXMLNode attributeWithName:@"macsvgid" stringValue:macsvgid]];
    [newAnimateElement addAttribute:[NSXMLNode attributeWithName:@"attributeName" stringValue:@"d"]];
    [newAnimateElement addAttribute:[NSXMLNode attributeWithName:@"values"
            stringValue:[pathElement attributeForName:@"d"].stringValue ?: @""]];
    for (NSString * attributeName in [attributes.allKeys sortedArrayUsingSelector:@selector(compare:)])
    {
        if (attributes[attributeName].length > 0)
        {
            [newAnimateElement addAttribute:[NSXMLNode attributeWithName:attributeName stringValue:attributes[attributeName]]];
        }
    }

    if ([self.macSVGPluginCallbacks addElement:newAnimateElement parent:pathElement index:pathElement.childCount
            actionName:@"Add Animation"] == NO)
    {
        return NO;
    }

    [self.animateElementsTableView reloadData];
    [self selectAnimateElementWithMacsvgid:macsvgid];
    return YES;
}

//==================================================================================
//	enableButtons
//==================================================================================

-(void)enableButtons
{
    BOOL isSelected = ([self animateElementAtCount:self.animateElementsTableView.selectedRow] != NULL);

    [addAnimateElementButton setEnabled:([self pathElement] != NULL)];
    [editAnimateElementButton setEnabled:isSelected];
    [deleteAnimateElementButton setEnabled:isSelected];
    [managePathsForAnimateButton setEnabled:isSelected];
}

@end
