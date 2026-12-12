//
//  PathElementEditorFunctions.m
//  PathElementEditor
//
//  Created by Douglas Ward on 8/7/16.
//
//

#import "PathElementEditorFunctions.h"
#import "PathElementEditor.h"
#import "PathSegment.h"

@implementation PathElementEditorFunctions

//==================================================================================
//	performPathFunction
//==================================================================================

- (void)performPathFunction
{
    NSString * functionTitle = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;
    
    if ([functionTitle isEqualToString:@"Convert to Absolute Coordinates"] == YES)
    {
        [self convertToAbsoluteCoordinates];
    }

    if ([functionTitle isEqualToString:@"Convert to Relative Coordinates"] == YES)
    {
        [self convertToRelativeCoordinates];
    }

    if ([functionTitle isEqualToString:@"Split Path"] == YES)
    {
        [self splitPath];
    }

    if ([functionTitle isEqualToString:@"Join Paths"] == YES)
    {
        [self joinPaths];
    }

    if ([functionTitle isEqualToString:@"Convert Curves to Absolute Cubic Bezier"] == YES)
    {
        [self convertCurvesToAbsoluteCubicBezier];
    }

    if ([functionTitle isEqualToString:@"Convert Path to Absolute Cubic Bezier"] == YES)
    {
        [self convertPathToAbsoluteCubicBezier];
    }

    if ([functionTitle isEqualToString:@"Scale Path Coordinates"] == YES)
    {
        [self scalePathCoordinates];
    }
    
    if ([functionTitle isEqualToString:@"Rotate Path Coordinates"] == YES)
    {
        [self rotatePathCoordinates];
    }
    
    if ([functionTitle isEqualToString:@"Reverse Path"] == YES)
    {
        [self reversePath];
    }

    if ([functionTitle isEqualToString:@"Flip Path Horizontally"] == YES)
    {
        [self flipPathHorizontally];
    }
    
    if ([functionTitle isEqualToString:@"Flip Path Vertically"] == YES)
    {
        [self flipPathVertically];
    }
    
    if ([functionTitle isEqualToString:@"Mirror Path Horizontally"] == YES)
    {
        [self mirrorPathHorizontally];
    }
    
    if ([functionTitle isEqualToString:@"Mirror Path Vertically"] == YES)
    {
        [self mirrorPathVertically];
    }
    if ([functionTitle isEqualToString:@"Rotate Path Segments Left"] == YES)
    {
        [self rotatePathSegmentsLeft];
    }
    if ([functionTitle isEqualToString:@"Rotate Path Segments Right"] == YES)
    {
        [self rotatePathSegmentsRight];
    }
}

//==================================================================================
//	setInputFieldsForFunction
//==================================================================================

- (void)setInputFieldsForFunction
{
    BOOL hideValue1 = YES;
    BOOL hideValue2 = YES;
    BOOL hideValue3 = YES;

    NSString * functionTitle = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;
    
    if ([functionTitle isEqualToString:@"Scale Path Coordinates"] == YES)
    {
        hideValue1 = NO;
        hideValue2 = NO;

        self.pathElementEditor.pathFunctionLabel1.stringValue = @"Scale x:";
        self.pathElementEditor.pathFunctionValue1.stringValue = @"1";
        
        self.pathElementEditor.pathFunctionLabel2.stringValue = @"Scale y:";
        self.pathElementEditor.pathFunctionValue2.stringValue = @"1";
    }

    if ([functionTitle isEqualToString:@"Rotate Path Coordinates"] == YES)
    {
        hideValue1 = NO;
        hideValue2 = NO;
        hideValue3 = NO;

        self.pathElementEditor.pathFunctionLabel1.stringValue = @"Center x:";
        self.pathElementEditor.pathFunctionValue1.stringValue = @"1";
        
        self.pathElementEditor.pathFunctionLabel2.stringValue = @"Center y:";
        self.pathElementEditor.pathFunctionValue2.stringValue = @"1";
        
        self.pathElementEditor.pathFunctionLabel3.stringValue = @"Degrees:";
        self.pathElementEditor.pathFunctionValue3.stringValue = @"0.0";
    }

    self.pathElementEditor.pathFunctionLabel1.hidden = hideValue1;
    self.pathElementEditor.pathFunctionValue1.hidden = hideValue1;

    // Join Paths chooses the other path from a pop-up in place of the first text field
    BOOL joinPaths = [functionTitle isEqualToString:@"Join Paths"];
    if (joinPaths == YES)
    {
        [self loadJoinPathPopUpButton];
        self.pathElementEditor.pathFunctionLabel1.stringValue = @"Join with:";
        self.pathElementEditor.pathFunctionLabel1.hidden = NO;
    }
    self.joinPathPopUpButton.hidden = !joinPaths;

    self.pathElementEditor.pathFunctionLabel2.hidden = hideValue2;
    self.pathElementEditor.pathFunctionValue2.hidden = hideValue2;

    self.pathElementEditor.pathFunctionLabel3.hidden = hideValue3;
    self.pathElementEditor.pathFunctionValue3.hidden = hideValue3;

}

//==================================================================================
//	convertToAbsoluteCoordinates
//==================================================================================

- (void)convertToAbsoluteCoordinates
{
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertToAbsoluteCoordinates:self.pathElementEditor.pluginTargetXMLElement];

    [self.pathElementEditor updateWithPathSegmentsArray:pathSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}


//==================================================================================
//	convertCurvesToAbsoluteCubicBezier
//==================================================================================

- (void)convertCurvesToAbsoluteCubicBezier
{
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertCurvesToAbsoluteCubicBezier:self.pathElementEditor.pluginTargetXMLElement];

    [self.pathElementEditor updateWithPathSegmentsArray:pathSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	convertPathToAbsoluteCubicBezier
//==================================================================================

- (void)convertPathToAbsoluteCubicBezier
{
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertPathToAbsoluteCubicBezier:self.pathElementEditor.pluginTargetXMLElement];

    [self.pathElementEditor updateWithPathSegmentsArray:pathSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	convertToRelativeCoordinates
//==================================================================================

- (void)convertToRelativeCoordinates
{
    NSMutableArray * pathSegmentsArray = [self pathSegmentsForElement:self.pathElementEditor.pluginTargetXMLElement];

    NSMutableArray * relativeSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            convertToRelativeCoordinatesWithPathSegmentsArray:pathSegmentsArray];

    [self.pathElementEditor updateWithPathSegmentsArray:relativeSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	pathSegmentsForElement:
//==================================================================================

- (NSMutableArray *)pathSegmentsForElement:(NSXMLElement *)pathElement
{
    NSString * pathString = [pathElement attributeForName:@"d"].stringValue;

    if (pathString.length == 0)
    {
        return [NSMutableArray array];
    }

    return [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathString];
}

//==================================================================================
//	setPathSegments:forElement:
//==================================================================================

- (void)setPathSegments:(NSArray *)pathSegmentsArray forElement:(NSXMLElement *)pathElement
{
    NSString * pathString = [self.pathElementEditor.macSVGPluginCallbacks
            pathStringWithPathSegmentsArray:pathSegmentsArray];

    [pathElement removeAttributeForName:@"d"];
    [pathElement addAttribute:[NSXMLNode attributeWithName:@"d" stringValue:pathString]];
}

//==================================================================================
//	showPathFunctionMessage:
//==================================================================================

- (void)showPathFunctionMessage:(NSString *)message
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = (self.pathElementEditor.pathFunctionsPopupButton).titleOfSelectedItem;
    alert.informativeText = message;

    NSWindow * window = self.pathElementEditor.pathFunctionsPopupButton.window;
    if (window != NULL)
    {
        [alert beginSheetModalForWindow:window completionHandler:nil];
    }
    else
    {
        [alert runModal];
    }
}

//==================================================================================
//	reloadAfterChangingElements
//==================================================================================

- (void)reloadAfterChangingElements
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;

    [self.pathElementEditor.macSVGPluginCallbacks setPathSegmentsArray:[self pathSegmentsForElement:pathElement]];
    [self.pathElementEditor.macSVGPluginCallbacks reloadAllViews];
    [self.pathElementEditor.macSVGPluginCallbacks selectXMLElement:pathElement];
}

//==================================================================================
//	splitPath
//==================================================================================

- (void)splitPath
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSXMLElement * parentElement = (NSXMLElement *)pathElement.parent;
    NSInteger selectedRow = (self.pathElementEditor.pathTableView).selectedRow;

    NSArray * splitArrays = nil;
    if ((selectedRow > 0) && (parentElement.kind == NSXMLElementKind))
    {
        splitArrays = [self.pathElementEditor.macSVGPluginCallbacks
                splitPathSegmentsArray:[self pathSegmentsForElement:pathElement] atIndex:selectedRow];
    }

    if (splitArrays == nil)
    {
        [self showPathFunctionMessage:@"Select the segment in the table that should start the second path. Each of the two paths must have something to draw."];
        return;
    }

    // the new path gets the same attributes, apart from its identity and path data
    NSXMLElement * newPathElement = [[NSXMLElement alloc] initWithName:pathElement.name];
    for (NSXMLNode * attribute in pathElement.attributes)
    {
        NSString * name = attribute.name;
        if (([name isEqualToString:@"id"] == NO) && ([name isEqualToString:@"macsvgid"] == NO)
                && ([name isEqualToString:@"d"] == NO))
        {
            [newPathElement addAttribute:[attribute copy]];
        }
    }

    NSString * newID = [self.pathElementEditor.macSVGPluginCallbacks
            uniqueIDForElementTagName:@"path" pendingIDs:NULL];
    [newPathElement addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:newID]];
    [newPathElement addAttribute:[NSXMLNode attributeWithName:@"macsvgid"
            stringValue:[NSProcessInfo processInfo].globallyUniqueString]];

    [self setPathSegments:splitArrays[0] forElement:pathElement];
    [self setPathSegments:splitArrays[1] forElement:newPathElement];

    [parentElement insertChild:newPathElement atIndex:pathElement.index + 1];

    [self reloadAfterChangingElements];
}

//==================================================================================
//	transformChainForElement:
//==================================================================================

// the transforms applied to an element, outermost first

- (NSString *)transformChainForElement:(NSXMLElement *)element
{
    NSMutableString * result = [NSMutableString string];

    for (NSXMLNode * node = element; node.kind == NSXMLElementKind; node = node.parent)
    {
        NSString * transform = [(NSXMLElement *)node attributeForName:@"transform"].stringValue;
        if (transform.length > 0)
        {
            [result insertString:[transform stringByAppendingString:@";"] atIndex:0];
        }
    }

    return result;
}

//==================================================================================
//	loadJoinPathPopUpButton
//==================================================================================

- (void)loadJoinPathPopUpButton
{
    if (self.joinPathPopUpButton == nil)
    {
        NSTextField * textField = self.pathElementEditor.pathFunctionValue1;
        NSRect frame = textField.frame;
        frame.origin.y -= 2.0;
        frame.size.height = 24.0;
        frame.size.width = MAX(frame.size.width, 130.0);

        NSPopUpButton * popUpButton = [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO];
        popUpButton.controlSize = NSControlSizeSmall;
        popUpButton.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
        popUpButton.autoresizingMask = textField.autoresizingMask;
        [textField.superview addSubview:popUpButton];
        self.joinPathPopUpButton = popUpButton;
    }

    [self.joinPathPopUpButton removeAllItems];

    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSArray * paths = [pathElement.rootDocument.rootElement nodesForXPath:@".//*[local-name()='path']" error:NULL];

    NSInteger pathNumber = 0;
    for (NSXMLElement * otherElement in paths)
    {
        pathNumber++;
        NSString * macsvgid = [otherElement attributeForName:@"macsvgid"].stringValue;
        if ((otherElement == pathElement) || (macsvgid == nil))
        {
            continue;
        }

        NSString * title = [otherElement attributeForName:@"id"].stringValue;
        if (title.length == 0)
        {
            title = [NSString stringWithFormat:@"path %ld (no id)", (long)pathNumber];
        }

        // added through the menu so that equal titles are all listed
        NSMenuItem * menuItem = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
        menuItem.representedObject = macsvgid;
        [self.joinPathPopUpButton.menu addItem:menuItem];
    }
}

//==================================================================================
//	joinPaths
//==================================================================================

- (void)joinPaths
{
    NSXMLElement * pathElement = self.pathElementEditor.pluginTargetXMLElement;
    NSString * otherMacsvgid = self.joinPathPopUpButton.selectedItem.representedObject;
    NSXMLElement * otherElement = nil;
    if (otherMacsvgid != nil)
    {
        otherElement = [self.pathElementEditor.macSVGPluginCallbacks xmlElementForMacsvgid:otherMacsvgid];
    }

    if ((otherElement == nil) || (otherElement == pathElement) || (otherElement.parent == nil))
    {
        [self showPathFunctionMessage:@"Choose another path to join with."];
        return;
    }

    if ([[self transformChainForElement:pathElement] isEqualToString:[self transformChainForElement:otherElement]] == NO)
    {
        [self showPathFunctionMessage:@"The two paths have different transforms, so joining them would move one of them."];
        return;
    }

    for (NSXMLNode * childNode in otherElement.children)
    {
        if (childNode.kind == NSXMLElementKind)
        {
            [self showPathFunctionMessage:@"The other path has child elements, such as animations, which joining would delete."];
            return;
        }
    }

    NSString * otherID = [otherElement attributeForName:@"id"].stringValue;
    if (otherID.length > 0)
    {
        NSString * document = pathElement.rootDocument.rootElement.XMLString;
        if (([document containsString:[NSString stringWithFormat:@"#%@\"", otherID]] == YES)
                || ([document containsString:[NSString stringWithFormat:@"#%@)", otherID]] == YES))
        {
            [self showPathFunctionMessage:@"The other path is referenced by another element, and joining would delete it."];
            return;
        }
    }

    NSMutableArray * joinedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            joinPathSegmentsArray:[self pathSegmentsForElement:pathElement]
            secondPathSegmentsArray:[self pathSegmentsForElement:otherElement]];

    [self setPathSegments:joinedSegmentsArray forElement:pathElement];
    [otherElement detach];

    [self reloadAfterChangingElements];

    [self loadJoinPathPopUpButton];
}

//==================================================================================
//	reversePath
//==================================================================================

- (void)reversePath
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * reversedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            reversePathWithPathSegmentsArray:pathSegmentsArray];
    
    [self.pathElementEditor updateWithPathSegmentsArray:reversedSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}


//==================================================================================
//	mirrorPathHorizontally
//==================================================================================

- (void)mirrorPathHorizontally
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            mirrorPathHorizontallyWithPathSegmentsArray:pathSegmentsArray];
    
    for (PathSegment * flippedSegment in flippedSegmentsArray)
    {
        [pathSegmentsArray addObject:flippedSegment];
    }

    [self.pathElementEditor updateWithPathSegmentsArray:pathSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	mirrorPathVertically
//==================================================================================

- (void)mirrorPathVertically
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            mirrorPathVerticallyWithPathSegmentsArray:pathSegmentsArray];
    
    for (PathSegment * flippedSegment in flippedSegmentsArray)
    {
        [pathSegmentsArray addObject:flippedSegment];
    }

    [self.pathElementEditor updateWithPathSegmentsArray:pathSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	flipPathHorizontally
//==================================================================================

- (void)flipPathHorizontally
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            flipPathHorizontallyWithPathSegmentsArray:pathSegmentsArray];
    
    [self.pathElementEditor updateWithPathSegmentsArray:flippedSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}


//==================================================================================
//	flipPathVertically
//==================================================================================

- (void)flipPathVertically
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * flippedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            flipPathVerticallyWithPathSegmentsArray:pathSegmentsArray];
    
    [self.pathElementEditor updateWithPathSegmentsArray:flippedSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	scalePathCoordinates
//==================================================================================

- (void)scalePathCoordinates
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    float scaleX = (self.pathElementEditor.pathFunctionValue1).floatValue;
    float scaleY = (self.pathElementEditor.pathFunctionValue2).floatValue;
    
    NSMutableArray * scaledSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            scalePathCoordinatesWithPathSegmentsArray:pathSegmentsArray
            scaleX:scaleX scaleY:scaleY];
    
    [self.pathElementEditor updateWithPathSegmentsArray:scaledSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	rotatePathCoordinates
//==================================================================================

- (void)rotatePathCoordinates
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    float rotateX = (self.pathElementEditor.pathFunctionValue1).floatValue;
    float rotateY = (self.pathElementEditor.pathFunctionValue2).floatValue;
    float degrees = (self.pathElementEditor.pathFunctionValue3).floatValue;
    
    NSMutableArray * rotatedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            rotatePathCoordinatesWithPathSegmentsArray:pathSegmentsArray
            x:rotateX y:rotateY degrees:degrees];
    
    [self.pathElementEditor updateWithPathSegmentsArray:rotatedSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	rotatePathSegmentsLeft
//==================================================================================

- (void)rotatePathSegmentsLeft
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * rotatedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            rotateSegmentsWithPathSegmentsArray:pathSegmentsArray offset:-1];
    
    [self.pathElementEditor updateWithPathSegmentsArray:rotatedSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}

//==================================================================================
//	rotatePathSegmentsRight
//==================================================================================

- (void)rotatePathSegmentsRight
{
    NSXMLNode * pathAttributeNode = [self.pathElementEditor.pluginTargetXMLElement attributeForName:@"d"];
    NSString * pathAttributeString = pathAttributeNode.stringValue;
    
    NSMutableArray * pathSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks buildPathSegmentsArrayWithPathString:pathAttributeString];
    
    NSMutableArray * rotatedSegmentsArray = [self.pathElementEditor.macSVGPluginCallbacks
            rotateSegmentsWithPathSegmentsArray:pathSegmentsArray offset:1];
    
    [self.pathElementEditor updateWithPathSegmentsArray:rotatedSegmentsArray updatePathLength:NO];
    [self.pathElementEditor updateDocumentViews];
}



@end
