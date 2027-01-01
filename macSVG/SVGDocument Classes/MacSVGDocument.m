//
//  MacSVGDocument.m
//  macSVG
//
//  Created by Douglas Ward on 7/29/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "MacSVGDocument.h"
#import "SafePage.h"
#import "MacSVGDocumentWindowController.h"
#import "EditorUIFrameController.h"
#import "XMLOutlineController.h"
#import "MacSVGAppDelegate.h"
#import "SVGDTDData.h"
#import "EmbeddedFontEncoder.h"
#import "NSOutlineView_Extensions.h"
#import "MacSVGPluginCallbacks.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SVGWebKitController.h"
#import "DOMSelectionControlsManager.h"
#import "SelectedElementsManager.h"
#import "NetworkConnectionManager.h"
#import "SVGWebView.h"
#import "DOMMouseEventsController.h"
#import "XMLAttributesTableController.h"
#import "AnimationHelperWindowController.h"
#import "FilterGeneratorWindowController.h"
#import "macSVG-Swift.h"
#import "MacSVGPlugin/MacSVGPlugin.h"

// Draws the web view in the size it has on paper: SVG has 96 pixels to an inch and paper 72 points, and the zoom of the
// window is only for the screen. Page Setup keeps its own scale, so 100 percent there is the real size.
@interface MacSVGPrintView : NSView
@property (strong) SVGWebView * svgWebView;
@property (assign) CGFloat printScale;
@end

@implementation MacSVGPrintView

- (void)drawRect:(NSRect)dirtyRect
{
    NSGraphicsContext * context = NSGraphicsContext.currentContext;
    [context saveGraphicsState];
    NSAffineTransform * transform = [NSAffineTransform transform];
    [transform scaleBy:self.printScale];
    [transform concat];
    [self.svgWebView displayRectIgnoringOpacity:self.svgWebView.bounds inContext:context];
    [context restoreGraphicsState];
}

@end


@interface MacSVGDocument () <MacSVGSharableDocument>
@property (copy) NSString * declinedUnappliedText;     // the user chose to close without it

@property(assign) BOOL isJoinedCopy;
@property(readwrite, strong) MacSVGDocumentSize * documentSize;
@property(strong) MacSVGContentPermission * contentPermission;
@property(assign) BOOL othersMayEdit;           // of the owner's document. Stays YES until it is closed
@property(copy) NSSet<NSString *> * refusedAddresses;       // of others, in the owner's document
@property(assign) BOOL didAskAboutLinks;
@property(readwrite, strong) MacSVGEditUndoStep * lastUndoStep;
@property(strong) id gestureOfLastUndoStep;     // nil if nothing more can be added to that step
@property(assign) NSUInteger countOfUndoSteps;
@property(assign) NSUInteger countOfKeptSteps;      // that keepEditStep: is about to put back
@property(assign) BOOL isPuttingBackSteps;
@property(assign) BOOL hasChangesOfOthers;      // stays YES until the document is closed
@property(strong) MacSVGEditCommandCheck * editCommandCheck;    // nil for normal use

@end

@implementation MacSVGDocument

@synthesize sharing = _sharing;      // nil if the document is not shared

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.macSVGDocumentWindowController = NULL;
    self.svgXmlDocument = NULL;
    
    self.storageKind = NULL;
    self.networkConnectionDictionary = NULL;
    self.fileNameExtension = NULL;
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) {
        // Add your subclass-specific initialization here.
        // If an error occurs here, send a [self release] message and return nil.
        self.macSVGPluginCallbacks = [[MacSVGPluginCallbacks alloc] init];
        //[self.macSVGPluginCallbacks setMacSVGDocumentObject:self];
        self.macSVGPluginCallbacks.macSVGDocument = self;
        
        self.storageKind = @"new";

        self.fileNameExtension = @"svg";
        
        [self createEmptySvgXmlDocument];
    }
    return self;
}

//==================================================================================
//	initForURL:withContentsOfURL:ofType:error:
//==================================================================================

- (instancetype)initForURL:(NSURL *)absoluteDocumentURL withContentsOfURL:(NSURL *)absoluteDocumentContentsURL
        ofType:(NSString *)typeName error:(NSError **)outError
{
    self = [super initForURL:absoluteDocumentURL withContentsOfURL:absoluteDocumentContentsURL
            ofType:typeName error:outError];
    if (self) {
        // Add your subclass-specific initialization here.
        // If an error occurs here, send a [self release] message and return nil.
    }
    return self;
}

//==================================================================================
//	initWithContentsOfURL:ofType:error:
//==================================================================================

- (instancetype)initWithContentsOfURL:(NSURL *)absoluteURL ofType:(NSString *)typeName error:(NSError **)outError
{
    self = [super initWithContentsOfURL:absoluteURL ofType:typeName error:outError];
    if (self) {
        // Add your subclass-specific initialization here.
        // If an error occurs here, send a [self release] message and return nil.
    }
    return self;
}

//==================================================================================
//	initWithType:error:
//==================================================================================

- (instancetype)initWithType:(NSString *)typeName error:(NSError **)outError
{
    self = [super initWithType:typeName error:outError];
    if (self) {
        // Add your subclass-specific initialization here.
        // If an error occurs here, send a [self release] message and return nil.
    }
    return self;
}


//==================================================================================
//	handleError
//==================================================================================

- (void)handleError:(NSError *)error
{
}

//==================================================================================
//	windowControllerDidLoadNib:
//==================================================================================

- (void)windowControllerDidLoadNib:(NSWindowController *)aController
{
    [super windowControllerDidLoadNib:aController];
    // Add any code here that needs to be executed once the windowController has loaded the document's window.    
}

//==================================================================================
//	revertToContentsOfURL:ofType:error:
//==================================================================================

- (BOOL)revertToContentsOfURL:(NSURL *)absoluteURL ofType:(NSString *)typeName error:(NSError **)outError
{
    BOOL result = [super revertToContentsOfURL:absoluteURL ofType:typeName error:outError];
    if (result == YES)
    {
        [self.sharing didReplaceDocument];
    }
    
    [self.macSVGDocumentWindowController reloadAllViews];
    [self checkContentPermission];      // others can have added something that was saved

    NSInteger elementCount = [self countAllXMLElements];
    if (elementCount <= 100)
    {
        [self.macSVGDocumentWindowController.xmlOutlineController expandAllNodes];
    }
    
    return result;
}

//==================================================================================
//	countAllXMLElements
//==================================================================================

- (NSInteger)countAllXMLElements
{
    NSInteger result = 0;
    
    NSXMLElement * rootElement = self.svgXmlDocument.rootElement;
    
    if (rootElement != NULL)
    {
        result = 1;
        
        result += [self countChildXMLElementsInParent:rootElement];
    }

    return result;
}

//==================================================================================
//	countChildXMLElementsInParent
//==================================================================================

- (NSInteger)countChildXMLElementsInParent:(NSXMLElement *)parentElement
{
    NSInteger result = 0;
    
    NSArray * childElements = [parentElement children];
    
    for (NSXMLElement * aChildElement in childElements)
    {
        result += 1;
        
        result += [self countChildXMLElementsInParent:aChildElement];
    }
 
    return result;
}

//==================================================================================
//	makeWindowControllers:
//==================================================================================

- (void)makeWindowControllers
{
    // create character set document window
    self.macSVGDocumentWindowController = [[MacSVGDocumentWindowController alloc]
            initWithWindowNibName:@"MacSVGDocument" owner:self];
    [self addWindowController:self.macSVGDocumentWindowController];
    
    __weak MacSVGDocument * weakSelf = self;
    self.editCommandCheck = [MacSVGEditCommandCheck checkOfDocument:^{ return weakSelf.svgXmlDocument; }];

    self.documentSize = [[MacSVGDocumentSize alloc] initWithDocument:^{ return weakSelf.svgXmlDocument; }
            didChange:^{ [weakSelf.macSVGDocumentWindowController synchronizeWindowTitleWithDocumentName]; }];
    [self.documentSize documentDidChange];
}

//==================================================================================
//	assignMacsvgidsForNode:
//==================================================================================

-(void)assignMacsvgidsForNode:(NSXMLNode *)aNode
{
    // assigns macsvgid if one does not exist
    if (aNode.kind == NSXMLElementKind)
    {
        NSXMLElement * aXmlElement = (NSXMLElement *)aNode;
        NSXMLNode * macsvgid = [aXmlElement attributeForName:@"macsvgid"];
        if (macsvgid == NULL)
        {
            NSString * guid = [NSProcessInfo processInfo].globallyUniqueString;
            macsvgid = [NSXMLNode attributeWithName:@"macsvgid" stringValue:guid];
            [aXmlElement addAttribute:macsvgid];
        }
    }
    else if ([aNode isKindOfClass:[NSXMLNode class]])
    {
        //NSXMLNode * aXmlNode = aNode;
    }
    else
    {
    
    }
    
    NSArray * children = aNode.children;
    for (id childNode in children)
    {
        [self assignMacsvgidsForNode:childNode];   // recursive call
    }
}

//==================================================================================
//	assignNewMacsvgidsForNode:
//==================================================================================

-(void) assignNewMacsvgidsForNode:(NSXMLNode *)aNode
{
    // replaces existing macsvgid if found, or assigns if macsvgid does not exist
    if (aNode.kind == NSXMLElementKind)
    {
        NSXMLElement * aXmlElement = (NSXMLElement *)aNode;
        NSXMLNode * macsvgid = [aXmlElement attributeForName:@"macsvgid"];
        
        if (macsvgid != NULL) 
        {
            [aXmlElement removeAttributeForName:@"macsvgid"];
        }
        
        macsvgid = [aXmlElement attributeForName:@"macsvgid"];
        
        if (macsvgid == NULL)
        {
            NSString * guid = [NSProcessInfo processInfo].globallyUniqueString;
            macsvgid = [NSXMLNode attributeWithName:@"macsvgid" stringValue:guid];
            [aXmlElement addAttribute:macsvgid];
        }
        else
        {
            NSLog(@"Error - assignNewMacsvgidsForNode %@", aNode);
        }
    }
    else if ([aNode isKindOfClass:[NSXMLNode class]])
    {
        //NSXMLNode * aXmlNode = aNode;
    }
    else
    {
    
    }
    
    NSArray * children = aNode.children;
    for (id childNode in children)
    {
        [self assignNewMacsvgidsForNode:childNode];   // recursive call
    }
}

//==================================================================================
//	findElementForMacsvgid:inElement:
//==================================================================================

-(id)findElementForMacsvgid:(NSString *)macsvgid inElement:(NSXMLElement *)currentElement;
{
    id result = NULL;
    
    if (currentElement.kind == NSXMLElementKind)
    {
        NSXMLNode * MacsvgidAttributeNode = [currentElement attributeForName:@"macsvgid"];
        
        NSString * MacsvgidAttribute = MacsvgidAttributeNode.stringValue;
        
        if ([macsvgid isEqualToString:MacsvgidAttribute] == YES)
        {
            result = currentElement;
        }
        else
        {
            NSArray * childNodes = currentElement.children;
            
            for (NSXMLNode * aNode in childNodes)
            {
                // recursive call to check child nodes
                result = [self findElementForMacsvgid:macsvgid inElement:(id)aNode];
                if (result != NULL)
                {
                    break;
                }
            }
        }
    }
    
    return result;
}

//==================================================================================
//	xmlElementForMacsvgid:
//==================================================================================

-(NSXMLElement *)xmlElementForMacsvgid:(NSString *)macsvgid
{
    NSXMLElement * rootElement = [self.svgXmlDocument rootElement];
    
    id item = [self findElementForMacsvgid:macsvgid inElement:rootElement];
    
    return item;
}

//==================================================================================
//	uniqueIDForElementTagName:pendingIDs:
//==================================================================================

- (NSString *)uniqueIDForElementTagName:(NSString *)elementTagName pendingIDs:(NSArray *)pendingIDs
{
    NSString * result = @"";
    
    int elementIdIndex = 1;

    NSXMLElement * rootElement = [self.svgXmlDocument rootElement];
    
    BOOL continueIDSearch = YES;
    while (continueIDSearch == YES)
    {
        NSString * elementIdString = [[NSString alloc] initWithFormat:@"%@%d", elementTagName, elementIdIndex];
        NSString * xpathQuery = [[NSString alloc] initWithFormat:@".//*[@id=\"%@\"]", elementIdString];
        
        NSError * error = NULL;
        NSArray * foundNodes = [rootElement nodesForXPath:xpathQuery error:&error];
        
        BOOL matchFound = NO;
        
        if (foundNodes != NULL)
        {
            if (foundNodes.count > 0)
            {
                matchFound = YES;  // elementIdString is not unique
            }
        }
        
        if (matchFound == NO)
        {
            if (pendingIDs != NULL)
            {
                for (NSString * aPendingID in pendingIDs)
                {
                    if ([elementIdString isEqualToString:aPendingID] == YES)
                    {
                        matchFound = YES;
                        break;
                    }
                }
            }
        }
        
        if (matchFound == NO)
        {
            // unique id found
            result = [NSString stringWithString:elementIdString];
            continueIDSearch = NO;
        }
        else
        {
            elementIdIndex++;
        }
    }
    
    return result;
}

//==================================================================================
//	newMacsvgid
//==================================================================================

- (NSString *)newMacsvgid
{
    NSString * guid = [NSProcessInfo processInfo].globallyUniqueString;
    return guid;
}

//==================================================================================
//	assignElementIDIfUnassigned:
//==================================================================================

-(void) assignElementIDIfUnassigned:(NSXMLNode *)aNode
{
    if (aNode.kind == NSXMLElementKind)
    {
        NSXMLElement * aXmlElement = (id)aNode;
        NSXMLNode * idNode = [aXmlElement attributeForName:@"id"];
        
        if (idNode == NULL) 
        {
            // id is missing, assign one
            NSString * elementName = aXmlElement.name;
            NSString * uniqueID = [self uniqueIDForElementTagName:elementName pendingIDs:NULL];
            
            idNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            idNode.name = @"id";
            idNode.stringValue = uniqueID;
            
            [aXmlElement addAttribute:idNode];
        }
    }
}

// ================================================================

- (NSString *)svgHeaderString
{
    NSString * headerString =
@"<?xml version=\"1.0\" encoding=\"utf-8\"?>\n\
<!DOCTYPE svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \n\
\"http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd\">\n\
<svg xmlns=\"http://www.w3.org/2000/svg\"\n\
xmlns:xlink=\"http://www.w3.org/1999/xlink\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"\n\
xmlns:cc=\"http://web.resource.org/cc/\"\n\
xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"\n\
xmlns:sodipodi=\"http://sodipodi.sourceforge.net/DTD/sodipodi-0.dtd\"\n\
xmlns:inkscape=\"http://www.inkscape.org/namespaces/inkscape\"\n\
version=\"1.1\" baseProfile=\"full\" width=\"640px\"\n\
height=\"744px\" viewBox=\"0 0 640 744\" preserveAspectRatio=\"xMidYMid meet\">";
    return headerString;
}


// ================================================================

- (NSXMLDocument *)createXMLDocumentFromXmlString:(NSString *)xmlString 
        contentKind:(NSXMLDocumentContentKind)contentKind
{
    NSXMLDocument * xmlDoc;
	NSError * err = NULL;
	//NSBundle *thisBundle = [NSBundle bundleForClass:[self class]];
	
    //NSUInteger xmlOptions = NSXMLNodeCompactEmptyElement;
    NSUInteger xmlOptions = NSXMLNodeExpandEmptyElement;
    
    xmlDoc = [[MacSVGOutlineXMLDocument alloc] initWithXMLString:xmlString
            options:xmlOptions
            error:&err];
            
	xmlDoc.documentContentKind = contentKind;
 
    if (err) 
	{
        [self handleError:err];
    }

    // add some attributes
    NSXMLElement * rootElement = [xmlDoc rootElement];

    [rootElement normalizeAdjacentTextNodesPreservingCDATA:YES];

    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    [macSVGAppDelegate applyNewSVGDocumentSettings:xmlDoc];
    
    [self removeZoomFromStyleOfElement:rootElement];
    
    [self assignMacsvgidsForNode:rootElement];
	
	return xmlDoc;
}

//==================================================================================
//	removeZoomFromStyleOfElement:
//==================================================================================

// Older versions of macSVG kept the zoom of the window in the style of the root element, and saved it in the file
- (void)removeZoomFromStyleOfElement:(NSXMLElement *)rootElement
{
    NSCharacterSet * whitespaceSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString * style = [rootElement attributeForName:@"style"].stringValue;
    NSArray<NSString *> * items = [style componentsSeparatedByString:@";"];
    NSMutableArray<NSString *> * keptItems = [NSMutableArray array];
    for (NSString * item in items)
    {
        NSString * name = [item componentsSeparatedByString:@":"].firstObject;
        name = [name stringByTrimmingCharactersInSet:whitespaceSet].lowercaseString;
        if ([name isEqualToString:@"zoom"] == NO)
        {
            [keptItems addObject:item];
        }
    }
    if (keptItems.count == items.count)
    {
        return;
    }
    
    NSString * keptStyle = [keptItems componentsJoinedByString:@";"];
    if ([keptStyle stringByTrimmingCharactersInSet:whitespaceSet].length == 0)
    {
        [rootElement removeAttributeForName:@"style"];
    }
    else
    {
        [rootElement attributeForName:@"style"].stringValue = keptStyle;
    }
}

//==================================================================================
//	removeMacsvgidAtElement
//==================================================================================

-(void) removeMacsvgidAtElement:(NSXMLElement *)aElement
{
    NSXMLNode * MacsvgidNode = [aElement attributeForName:@"macsvgid"];
    
    if (MacsvgidNode != NULL)
    {
        //[MacsvgidNode detach];
        [aElement removeAttributeForName:@"macsvgid"];
        MacsvgidNode = NULL;
    }
    
    NSArray * childElementsArray = aElement.children;
    
    for (NSXMLNode * aChild in childElementsArray)
    {
        if (aChild.kind == NSXMLElementKind)
        {
            [self removeMacsvgidAtElement:(id)aChild]; // recursive call for child elements
        }
    }
}

//==================================================================================
//	filteredSvgXmlDocumentString
//==================================================================================

- (void)removeDuplicateNamespaceAttributesAtElement:(NSXMLElement *)aElement
{
    // An attribute such as xmlns:xlink beside a namespace node for the same
    // prefix is written twice, and the resulting XML cannot be parsed again
    for (NSXMLNode * aNamespace in aElement.namespaces)
    {
        NSString * prefix = aNamespace.name;
        NSString * attributeName = (prefix.length > 0) ?
                [NSString stringWithFormat:@"xmlns:%@", prefix] : @"xmlns";
        
        if ([aElement attributeForName:attributeName] != NULL)
        {
            [aElement removeAttributeForName:attributeName];
        }
    }
    
    for (NSXMLNode * aChildNode in aElement.children)
    {
        if (aChildNode.kind == NSXMLElementKind)
        {
            [self removeDuplicateNamespaceAttributesAtElement:(NSXMLElement *)aChildNode];
        }
    }
}

// ================================================================

- (NSString *)filteredSvgXmlDocumentStringWithOptions:(NSUInteger)xmlOptions
{
    [self removeDuplicateNamespaceAttributesAtElement:[self.svgXmlDocument rootElement]];
    
    NSData * originalXmlData = [self.svgXmlDocument XMLDataWithOptions:NSXMLNodePreserveCDATA];
    
    NSError * xmlError;
    NSXMLDocument * tempXMLDocument = [MacSVGLongValueReader documentWithData:originalXmlData
            options:NSXMLNodePreserveCDATA | NSXMLNodePreserveWhitespace | self.xmlReadingOptions forOutline:NO error:&xmlError];
    
    [self removeMacsvgidAtElement:[tempXMLDocument rootElement]];

    NSString * xmlString = [tempXMLDocument XMLStringWithOptions:xmlOptions];

    return xmlString;
}


// ================================================================

- (void)analyzeDTD:(NSXMLDTD *)aDTD
{
	//NSLog(@"DTD = %@", aDTD);
    
    NSArray * childArray = aDTD.children;
    
    int childIndex = 0;
    
    for (NSXMLNode * childNode in childArray)
    {
        //NSLog(@"childIndex = %d", childIndex);

        NSXMLNodeKind nodeKind = childNode.kind;
        
        switch (nodeKind) 
        {
            case NSXMLDTDKind:
            {
                //NSLog(@"NSXMLDTDKind");

                NSXMLDTDNode * dtdNode = (NSXMLDTDNode *)childNode;
                NSXMLDTDNodeKind dtdNodeKind = dtdNode.DTDKind;
                #pragma unused(dtdNodeKind)
                
                NSLog(@"dtdNode = %@", dtdNode);

                NSString * dtdName = childNode.name;
                NSString * dtdValue = childNode.stringValue;

                NSLog(@"DTD %@ =  %@", dtdName, dtdValue);

                break;
            }
            case NSXMLEntityDeclarationKind:
            {
                //NSLog(@"NSXMLEntityDeclarationKind");
                                
                NSString * entityName = childNode.name;
                NSString * entityValue = childNode.stringValue;
                #pragma unused(entityName)
                #pragma unused(entityValue)

                //NSLog(@"entity declaration %@ =  %@", entityName, entityValue);
                
                break;
            }
            case NSXMLAttributeDeclarationKind:
            {
                //NSLog(@"NSXMLAttributeDeclarationKind");

                NSString * elementName = childNode.name;
                NSString * elementValue = childNode.stringValue;
                #pragma unused(elementName)
                #pragma unused(elementValue)

                //NSLog(@"attribute declaration %@ =  %@", elementName, elementValue);

                break;
            }
            case NSXMLElementDeclarationKind:
            {
                //NSLog(@"NSXMLElementDeclarationKind");

                NSString * elementName = childNode.name;
                NSString * elementValue = childNode.stringValue;
                #pragma unused(elementName)
                #pragma unused(elementValue)

                //NSLog(@"element declaration %@ =  %@", elementName, elementValue);
                
                NSLog(@"element declaration %@", elementName);
                
                break;
            }
            case NSXMLNotationDeclarationKind:
            {
                NSLog(@"NSXMLNotationDeclarationKind");
                break;
            }
            default:
            {
                NSLog(@"Unknown kind %lu", nodeKind);
                break;
            }
        }
        
        childIndex++;
    }
}

// ================================================================

- (void)createEmptySvgXmlDocument
{
	NSBundle *thisBundle = [NSBundle bundleForClass:[self class]];

    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    NSString * svgDocumentPrototypeName = macSVGAppDelegate.svgDocumentPrototypeName;
    NSString * svgDocumentPrototypeExtension = macSVGAppDelegate.svgDocumentPrototypeExtension;
    
    self.fileNameExtension = svgDocumentPrototypeExtension;
    
	NSString * svgFilePath = [thisBundle pathForResource:svgDocumentPrototypeName
            ofType:svgDocumentPrototypeExtension];
    	
	NSError * error;
	NSString * svgString = [NSString stringWithContentsOfFile:svgFilePath
			encoding:NSUTF8StringEncoding error:&error];
    
    NSXMLDocumentContentKind contentKind = NSXMLDocumentXMLKind;
    
    contentKind = NSXMLDocumentXMLKind;

	self.svgXmlDocument = [self createXMLDocumentFromXmlString:svgString contentKind:contentKind];
}

// ================================================================

- (void)saveDocument:(id)sender
{
    if ([self.storageKind isEqualToString:@"new"])
    {
        [super saveDocument:sender];
    }
    else if ([self.storageKind isEqualToString:@"file"])
    {
        [super saveDocument:sender];
    }
    else if ([self.storageKind isEqualToString:@"network"])
    {
        NSLog(@"saveDocument storageKind = network");
        
        MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
        NetworkConnectionManager * networkConnectionManager =
                [macSVGAppDelegate networkConnectionManager];
        
        if ([networkConnectionManager saveDocument:self
                networkConnectionDictionary:self.networkConnectionDictionary])
        {
            [self updateChangeCount:NSChangeCleared];
        }
    }
}

// ================================================================

- (void)saveDocumentAs:(id)sender
{
    [super saveDocumentAs:sender];
}

// ================================================================

- (NSData *)dataOfType:(NSString *)typeName error:(NSError **)outError
{
    // Insert code here to write your document to data of the specified type. If the given outError != NULL, ensure that you set *outError when returning nil.

    // You can also choose to override -fileWrapperOfType:error:, -writeToURL:ofType:error:, or -writeToURL:ofType:forSaveOperation:originalContentsURL:error: instead.

    // For applications targeted for Panther or earlier systems, you should use the deprecated API -dataRepresentationOfType:. In this case you can also choose to override -fileWrapperRepresentationOfType: or -writeToFile:ofType: instead.

    NSString * xmlString = [self filteredSvgXmlDocumentStringWithOptions:NSXMLNodePreserveCDATA];
    
    NSData * svgXmlData = [xmlString dataUsingEncoding:NSUTF8StringEncoding];
    
    //NSData * svgXmlData = [svgXmlDocument XMLData];

    if ( outError != NULL ) {
		*outError = [NSError errorWithDomain:NSOSStatusErrorDomain code:unimpErr userInfo:NULL];
	}
    
	return svgXmlData;
}

// ================================================================

// The window cannot show a document without a root element, so such a file is not opened.
- (NSError *)errorForUnreadableData:(NSData *)data
{
    NSString * reason = (data.length == 0) ? @"The file is empty." : @"The file is not a readable SVG drawing.";
    
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError
            userInfo:@{NSLocalizedDescriptionKey: reason, NSLocalizedFailureReasonErrorKey: reason}];
}

// ================================================================

- (BOOL)readFromURL:(NSURL *)url ofType:(NSString *)typeName error:(NSError **)outError
{
    // Insert code here to read your document from the given data of the specified type.  If the given outError != NULL, ensure that you set *outError when returning NO.

    // You can also choose to override -readFromFileWrapper:ofType:error: or -readFromURL:ofType:error: instead. 
    
    // For applications targeted for Panther or earlier systems, you should use the deprecated API -loadDataRepresentation:ofType. In this case you can also choose to override -readFromFile:ofType: or -loadFileWrapperRepresentation:ofType: instead.

    NSXMLDocumentContentKind contentKind = NSXMLDocumentXMLKind;
    
    NSString * fileURLString = (self.fileURL).absoluteString;
    NSString * pathExtension = fileURLString.pathExtension;
    
    if ([pathExtension isEqualToString:@"svg"] == YES)
    {
        contentKind = NSXMLDocumentXMLKind;
    }
    else if ([pathExtension isEqualToString:@"xhtml"] == YES)
    {
        contentKind = NSXMLDocumentXHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"html"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"htm"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"asp"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"php"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    
    NSData * data = [NSData dataWithContentsOfURL:url options:0 error:outError];
    if (data == nil)
    {
        return NO;
    }

	NSXMLDocument * newSvgXmlDocument = [self createXMLDocumentFromData:data contentKind:contentKind];
    
    if (newSvgXmlDocument.rootElement == nil)
    {
        if (outError != NULL)
        {
            *outError = [self errorForUnreadableData:data];
        }
        return NO;
    }
    
    self.svgXmlDocument = newSvgXmlDocument;
    
	//NSLog(@"characterEncoding = %@", [svgXmlDocument characterEncoding]);
	//NSLog(@"documentContentKind = %lu", [svgXmlDocument documentContentKind]);
	//NSLog(@"DTD = %@", [svgXmlDocument DTD]);
	//NSLog(@"MIMEType = %@", [svgXmlDocument MIMEType]);
	//NSLog(@"version = %@", [svgXmlDocument version]);
	//NSLog(@"URI = %@", [svgXmlDocument URI]);
    
    if ( outError != NULL ) 
    {
		*outError = [NSError errorWithDomain:NSOSStatusErrorDomain code:unimpErr userInfo:NULL];
	}

    self.storageKind = @"file";
    
    return YES;
}

// ================================================================

- (BOOL)readFromData:(NSData *)data ofType:(NSString *)typeName error:(NSError *__autoreleasing *)outError
{
    NSXMLDocumentContentKind contentKind = NSXMLDocumentXMLKind;
    
    NSString * fileURLString = (self.fileURL).absoluteString;
    NSString * pathExtension = fileURLString.pathExtension;
    
    if ([pathExtension isEqualToString:@"svg"] == YES)
    {
        contentKind = NSXMLDocumentXMLKind;
    }
    else if ([pathExtension isEqualToString:@"xhtml"] == YES)
    {
        contentKind = NSXMLDocumentXHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"html"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"htm"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"asp"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    else if ([pathExtension isEqualToString:@"php"] == YES)
    {
        contentKind = NSXMLDocumentHTMLKind;
    }
    
	//NSXMLDocument * newSvgXmlDocument = [self createXMLDocumentFromURL:url contentKind:contentKind];

	NSXMLDocument * newSvgXmlDocument = [self createXMLDocumentFromData:data contentKind:contentKind];
    
    if (newSvgXmlDocument.rootElement == nil)
    {
        if (outError != NULL)
        {
            *outError = [self errorForUnreadableData:data];
        }
        return NO;
    }
    
    self.svgXmlDocument = newSvgXmlDocument;
    
	//NSLog(@"characterEncoding = %@", [svgXmlDocument characterEncoding]);
	//NSLog(@"documentContentKind = %lu", [svgXmlDocument documentContentKind]);
	//NSLog(@"DTD = %@", [svgXmlDocument DTD]);
	//NSLog(@"MIMEType = %@", [svgXmlDocument MIMEType]);
	//NSLog(@"version = %@", [svgXmlDocument version]);
	//NSLog(@"URI = %@", [svgXmlDocument URI]);
    
    if ( outError != NULL ) 
    {
		*outError = [NSError errorWithDomain:NSOSStatusErrorDomain code:unimpErr userInfo:NULL];
	}

    self.storageKind = @"network";
    
    return YES;
}

// ================================================================

// Well-formed files are read strictly, which keeps their text as written. The tidy option is
// only for files that need repair: it also removes spaces next to entities and child elements
// inside text, and turns CDATA sections into plain text.
- (NSXMLDocument *)parseXMLData:(NSData *)data contentKind:(NSXMLDocumentContentKind)contentKind
        error:(NSError **)error
{
    if (contentKind != NSXMLDocumentHTMLKind)
    {
        NSUInteger options = NSXMLNodePreserveCDATA | NSXMLNodeLoadExternalEntitiesNever;
        NSXMLDocument * document = [MacSVGLongValueReader documentWithData:data options:options forOutline:YES error:NULL];
        
        if (document.rootElement != nil)
        {
            [self restoreTextWhitespaceInDocument:document data:data options:options];
            return document;
        }
    }
    
    return [[MacSVGOutlineXMLDocument alloc] initWithData:data options:NSXMLDocumentTidyXML error:error];
}

// ================================================================

// A space that is alone between two <tspan> elements is only kept when all white space is,
// which would also keep the file's indentation. So it is taken from a second reading, for
// the contents of <text> elements only.
- (void)restoreTextWhitespaceInDocument:(NSXMLDocument *)document data:(NSData *)data options:(NSUInteger)options
{
    NSString * textElements = @"//*[local-name()='text']";
    NSArray * targets = [document nodesForXPath:textElements error:NULL];
    if (targets.count == 0)
    {
        return;
    }
    
    NSXMLDocument * preserved = [MacSVGLongValueReader documentWithData:data
            options:options | NSXMLNodePreserveWhitespace forOutline:YES error:NULL];
    NSArray * sources = [preserved nodesForXPath:textElements error:NULL];
    if (sources.count != targets.count)
    {
        return;
    }
    
    for (NSUInteger i = 0; i < targets.count; i++)
    {
        NSArray * children = [[sources[i] children] copy];
        for (NSXMLNode * child in children)
        {
            [child detach];
        }
        [(NSXMLElement *)targets[i] setChildren:children];
    }
}

// ================================================================

- (NSXMLDocument *)createXMLDocumentFromData:(NSData *)data
        contentKind:(NSXMLDocumentContentKind)contentKind
{
	NSError * err = NULL;
    
    NSXMLDocument * xmlDoc = [self parseXMLData:data contentKind:contentKind error:&err];
    
    // HTML is changed to XHTML
    xmlDoc.documentContentKind = (contentKind == NSXMLDocumentHTMLKind) ? NSXMLDocumentXHTMLKind : contentKind;
    
    [xmlDoc setStandalone:YES];     // No DTD in current implementation
 
    if (err) 
	{
        [self handleError:err];
    }

    // add some attributes
    NSXMLElement * rootElement = [xmlDoc rootElement];
    [self removeZoomFromStyleOfElement:rootElement];
    [self assignMacsvgidsForNode:rootElement];
	
	return xmlDoc;
}

//==================================================================================
//	validateUserInterfaceItem:
//==================================================================================

- (BOOL)validateUserInterfaceItem:(NSMenuItem *)anItem
{
    if (anItem.action == @selector(revealInFinder:))
    {
        return self.fileURL.isFileURL;     // dimmed until the document has a file
    }
    if (anItem.action == @selector(showSharedChat:))
    {
        return self.sharing != nil;
    }

    return YES;
}

//==================================================================================
//	revealInFinder:
//==================================================================================

- (IBAction)revealInFinder:(id)sender
{
    NSURL * fileURL = self.fileURL;

    if (fileURL.isFileURL)
    {
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[fileURL]];
    }
}

//==================================================================================
//	validParentForNewElement:
//==================================================================================

- (NSDictionary *)validParentForNewElement:(NSXMLElement *)newElement
{
    NSXMLElement * parentElement = NULL;
    NSXMLElement * childOfParent = NULL;
    NSUInteger insertIndex = 0;
    
    NSArray * selectedItemsArray = [self.macSVGDocumentWindowController selectedItemsInOutlineView];
    
    if (selectedItemsArray.count > 0)
    {
        parentElement = selectedItemsArray[0];
        
        MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
        SVGDTDData * svgDtdData = macSVGAppDelegate.svgDtdData;
        
        NSDictionary * elementContentsDictionary = svgDtdData.elementContentsDictionary;
        NSString * newTagName = newElement.name;
        BOOL continueSearch = YES;
        
        while (continueSearch == YES)
        {
            NSString * parentTagName = parentElement.name;
            NSDictionary * parentContentDictionary = elementContentsDictionary[parentTagName];

            if ([parentTagName isEqualToString:@"head"])
            {
                parentContentDictionary = @{newTagName: parentTagName};
            }
            
            if ([parentTagName isEqualToString:@"body"])
            {
                parentContentDictionary = @{newTagName: parentTagName};
            }
            
            if (parentContentDictionary == NULL)
            {
                NSLog(@"Error - validParentForNewElement %@, %@", newTagName, parentTagName);
            }
            else
            {
                NSString * foundContentTagName = parentContentDictionary[newTagName];
                if (foundContentTagName != NULL)
                {
                    // new element is valid for parent
                    continueSearch = NO;
                    NSUInteger childCount = parentElement.childCount;
                    insertIndex = childCount;
                    
                    for (int i = 0; i < childCount; i++)
                    {
                        NSXMLNode * aChild = [parentElement childAtIndex:i];
                        if (aChild == childOfParent) 
                        {
                            insertIndex = i + 1;
                        }
                    }
                }
            }
            
            if (continueSearch == YES)
            {
                if ([parentTagName isEqualToString:@"svg"] == YES)
                {
                    parentElement = NULL;
                    continueSearch = NO;
                }
            }
            
            if (continueSearch == YES)
            {
                // match not found, try next parent element
                childOfParent = parentElement;
                parentElement = (id)parentElement.parent;
                if (parentElement == NULL) 
                {
                    continueSearch = NO;
                }
            }
        }
    }
    
    if (parentElement == NULL)
    {
        // nothing was selected in the outline view, so insert at end of document
        NSXMLElement * rootElement = [self.svgXmlDocument rootElement];
        parentElement = rootElement;
        insertIndex = parentElement.childCount;
        
        if ([rootElement.name isEqualToString:@"svg"] == NO)
        {
            NSArray * svgElements = [rootElement elementsForName:@"svg"];
            if (svgElements.count > 0)
            {
                parentElement = svgElements[0];
                
                insertIndex = parentElement.childCount;
            }
        }
    }
    
    NSDictionary * parentDictionary = NULL;
    
    if (parentElement != NULL)
    {
        NSNumber * insertIndexNumber = @((unsigned int)insertIndex);
        parentDictionary = @{@"parentElement": parentElement,
                @"insertIndex": insertIndexNumber};
    }
    
    return parentDictionary;
}

//==================================================================================
//	allocFloatString:
//==================================================================================

- (NSMutableString *)allocFloatString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    return aString;
}

//==================================================================================
//	allocPxString:
//==================================================================================

- (NSMutableString *)allocPxString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    
    [aString appendString:@"px"];
    
    return aString;
}

//==================================================================================
//	imageElementShownByUseElement:
//==================================================================================

- (NSXMLElement *)imageElementShownByUseElement:(NSXMLElement *)useElement
{
    if (![useElement.name isEqualToString:@"use"])
    {
        return nil;
    }
    NSString * href = [useElement attributeForName:@"xlink:href"].stringValue
            ?: [useElement attributeForName:@"href"].stringValue;
    if (![href hasPrefix:@"#"])
    {
        return nil;
    }
    NSString * identifier = [href substringFromIndex:1];

    for (NSXMLElement * image in [self.svgXmlDocument nodesForXPath:@"//*[local-name()='image']" error:NULL])
    {
        if ([[image attributeForName:@"id"].stringValue isEqualToString:identifier])
        {
            return image;
        }
    }
    return nil;
}

//==================================================================================
//	insertNewElement:parent:index:gesture:
//==================================================================================

// Adds an element to the document and the canvas. Returns the element that is in the document then, or nil.
- (NSXMLElement *)insertNewElement:(NSXMLElement *)newElement parent:(NSXMLElement *)parent index:(NSUInteger)index gesture:(id)gesture
{
    if (gesture == nil)
    {
        [parent insertChild:newElement atIndex:index];
        [self.macSVGDocumentWindowController addDOMElementForXMLElement:newElement];
        return newElement;
    }
    
    NSError * error = nil;
    MacSVGEditCommandList * commands = [[MacSVGEditCommandList alloc] initWithNewElement:newElement parent:parent index:index error:&error];
    if (commands == nil || [self changeWithEditCommands:commands actionName:@"Draw" gesture:gesture error:&error] == NO)
    {
        NSLog(@"insertNewElement failed: %@", error);
        return nil;
    }
    return [self xmlElementForMacsvgid:[newElement attributeForName:@"macsvgid"].stringValue];
}

//==================================================================================
//	declareXLinkPrefixWithGesture:
//==================================================================================

// The root element declares the prefix, in the same Undo step as the new element that needs it
- (BOOL)declareXLinkPrefixWithGesture:(id)gesture
{
    NSXMLElement * root = self.svgXmlDocument.rootElement;
    if ([root namespaceForPrefix:@"xlink"] != nil || [root attributeForName:@"xmlns:xlink"] != nil)
    {
        return YES;
    }
    NSError * error = nil;
    MacSVGEditCommandList * commands = [[MacSVGEditCommandList alloc] initWithElement:root attribute:@"xmlns:xlink"
            value:@"http://www.w3.org/1999/xlink"];
    if ([self changeWithEditCommands:commands actionName:@"Draw" gesture:gesture error:&error] == NO)
    {
        NSLog(@"declareXLinkPrefix failed: %@", error);
        return NO;
    }
    return YES;
}

//==================================================================================
//	useElementForImageElement:x:y:gesture:
//==================================================================================

// Puts the new image into the root <defs>, or finds the same picture already there,
// and returns a new <use> element that shows it.  Returns nil if that isn't possible.
- (NSXMLElement *)useElementForImageElement:(NSXMLElement *)imageElement x:(NSString *)xString y:(NSString *)yString gesture:(id)gesture
{
    NSXMLElement * root = self.svgXmlDocument.rootElement;
    if (![root.name isEqualToString:@"svg"])
    {
        return nil;
    }

    NSXMLElement * defs = [root elementsForName:@"defs"].firstObject;
    if (defs == nil)
    {
        defs = [[NSXMLElement alloc] initWithName:@"defs"];
        [defs setAttributesWithDictionary:@{@"id": [self uniqueIDForElementTagName:@"defs" pendingIDs:NULL]}];
        [self assignNewMacsvgidsForNode:defs];
        defs = [self insertNewElement:defs parent:root index:0 gesture:gesture];
        if (defs == nil)
        {
            return nil;
        }
    }

    // the position and transform belong to each <use>, not to the shared picture
    for (NSString * name in @[@"x", @"y", @"transform"])
    {
        [imageElement removeAttributeForName:name];
    }

    NSXMLElement * sharedImage = nil;
    for (NSXMLElement * candidate in [defs elementsForName:@"image"])
    {
        BOOL same = ([candidate attributeForName:@"id"] != nil);
        for (NSString * name in @[@"xlink:href", @"width", @"height", @"preserveAspectRatio", @"x", @"y", @"transform"])
        {
            NSString * value = [candidate attributeForName:name].stringValue ?: @"";
            NSString * newValue = [imageElement attributeForName:name].stringValue ?: @"";
            same = same && [value isEqualToString:newValue];
        }
        if (same)
        {
            sharedImage = candidate;
            break;
        }
    }

    if (sharedImage == nil)
    {
        sharedImage = [self insertNewElement:imageElement parent:defs index:defs.childCount gesture:gesture];
        if (sharedImage == nil)
        {
            return nil;
        }
    }

    NSXMLElement * useElement = [[NSXMLElement alloc] initWithName:@"use"];
    [useElement setAttributesWithDictionary:@{
            @"id": [self uniqueIDForElementTagName:@"use" pendingIDs:NULL],
            @"x": xString,
            @"y": yString,
            @"transform": @"",
            @"xlink:href": [@"#" stringByAppendingString:[sharedImage attributeForName:@"id"].stringValue]}];
    [self assignNewMacsvgidsForNode:useElement];
    return useElement;
}

//==================================================================================
//	createElement:atPoint:gesture:
//==================================================================================

- (NSXMLElement *) createElement:(NSString *)tagName atPoint:(NSPoint)aPoint gesture:(id)gesture
{
    NSXMLElement * newElement = [[NSXMLElement alloc] initWithName:tagName];
    
    NSString * xString = [self allocPxString:aPoint.x];
    NSString * yString = [self allocPxString:aPoint.y];
    
    NSString * strokeColorString = [self.macSVGDocumentWindowController strokeColorString];
    NSString * fillColorString = [self.macSVGDocumentWindowController fillColorString];
    NSString * strokeWidthString = [self.macSVGDocumentWindowController strokeWidthString];
    
    NSMutableDictionary * attributesDictionary = [[NSMutableDictionary alloc] init];
    
    NSString * elementID = [self uniqueIDForElementTagName:tagName pendingIDs:NULL];
            
    if ([tagName isEqualToString:@"rect"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        attributesDictionary[@"x"] = xString;
        attributesDictionary[@"y"] = yString;
        attributesDictionary[@"width"] = @"1px";
        attributesDictionary[@"height"] = @"1px";
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"fill"] = fillColorString;
        attributesDictionary[@"transform"] = @"";
    }
    else if ([tagName isEqualToString:@"circle"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        attributesDictionary[@"cx"] = xString;
        attributesDictionary[@"cy"] = yString;
        attributesDictionary[@"r"] = @"1px";
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"fill"] = fillColorString;
        attributesDictionary[@"transform"] = @"";
    }
    else if ([tagName isEqualToString:@"ellipse"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        attributesDictionary[@"cx"] = xString;
        attributesDictionary[@"cy"] = yString;
        attributesDictionary[@"rx"] = @"1px";
        attributesDictionary[@"ry"] = @"1px";
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"fill"] = fillColorString;
        attributesDictionary[@"transform"] = @"";
    }
    else if ([tagName isEqualToString:@"line"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        attributesDictionary[@"x1"] = xString;
        attributesDictionary[@"y1"] = yString;
        attributesDictionary[@"x2"] = xString;
        attributesDictionary[@"y2"] = yString;
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"transform"] = @"";
    }
    else if ([tagName isEqualToString:@"polyline"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        
        NSString * x1String = [self allocFloatString:aPoint.x];
        NSString * y1String = [self allocFloatString:aPoint.y];

        NSString * pointsString = [[NSString alloc] initWithFormat:
                @"%@,%@ %@,%@", x1String, y1String, x1String, y1String];
        attributesDictionary[@"points"] = pointsString;
        
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"fill"] = fillColorString;
        attributesDictionary[@"transform"] = @"";
    }
    else if ([tagName isEqualToString:@"polygon"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        NSString * x1String = [self allocFloatString:aPoint.x];
        NSString * y1String = [self allocFloatString:aPoint.y];

        NSString * pointsString = [[NSString alloc] initWithFormat:
                @"%@,%@ %@,%@", x1String, y1String, x1String, y1String];
        attributesDictionary[@"points"] = pointsString;
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"fill"] = fillColorString;
        attributesDictionary[@"transform"] = @"";
    }
    else if ([tagName isEqualToString:@"path"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        NSString * x1String = [self allocFloatString:aPoint.x];
        NSString * y1String = [self allocFloatString:aPoint.y];

        NSString * pathString = [[NSString alloc] initWithFormat:
                @"M %@ %@ C %@ %@ %@ %@ %@ %@", x1String, y1String, x1String, y1String, x1String, y1String, x1String, y1String];
                
        attributesDictionary[@"d"] = pathString;
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"fill"] = fillColorString;
        attributesDictionary[@"transform"] = @"";
    }
    else if ([tagName isEqualToString:@"text"] == YES)
    {
        attributesDictionary[@"id"] = elementID;
        attributesDictionary[@"font-family"] = @"Helvetica";
        attributesDictionary[@"font-size"] = @"32px";
        attributesDictionary[@"stroke"] = strokeColorString;
        attributesDictionary[@"fill"] = fillColorString;
        attributesDictionary[@"stroke-width"] = strokeWidthString;
        attributesDictionary[@"text-anchor"] = @"middle";
        attributesDictionary[@"text-rendering"] = @"geometricPrecision";
        attributesDictionary[@"x"] = xString;
        attributesDictionary[@"y"] = yString;
        attributesDictionary[@"transform"] = @"";
        attributesDictionary[@"style"] = @"outline-style:none;";

        NSString * newTextValue = [NSString stringWithFormat:@"Text Element %@", elementID];
        newElement.stringValue = newTextValue;
    }
    else if ([tagName isEqualToString:@"image"] == YES)
    {
        NSMutableDictionary * imageDictionary = (self.macSVGDocumentWindowController).imageDictionary;
        
        NSImage * previewImage = imageDictionary[@"previewImage"];
        NSString * imageURLString = imageDictionary[@"url"];
        NSString * imageReferenceOptionString = imageDictionary[@"imageReferenceOption"];
        NSString * pathExtension = imageDictionary[@"pathExtension"];
        NSNumber * jpegCompressionNumber = imageDictionary[@"jpegCompressionNumber"];
        
        attributesDictionary[@"id"] = elementID;
        attributesDictionary[@"x"] = xString;
        attributesDictionary[@"y"] = yString;
        attributesDictionary[@"transform"] = @"";
        attributesDictionary[@"preserveAspectRatio"] = @"xMidYMid meet";

        if (imageURLString == NULL)
        {
            attributesDictionary[@"width"] = @"161px";
            attributesDictionary[@"height"] = @"240px";
            attributesDictionary[@"xlink:href"] = @"https://upload.wikimedia.org/wikipedia/commons/thumb/e/ec/Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg/250px-Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg";
            attributesDictionary[@"xlink:role"] = @"https://upload.wikimedia.org/wikipedia/commons/thumb/e/ec/Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg/250px-Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg";
        }
        else
        {
            NSString * widthString = @"100px";
            NSString * heightString = @"100px";
            
            if (previewImage != NULL)
            {
                NSSize imageSize = previewImage.size;
                widthString = [self allocPxString:imageSize.width];
                heightString = [self allocPxString:imageSize.height];
            }
            
            // the New image elements setting: "jpeg" or "png" embed the data, otherwise unchanged
            NSString * newImageSource = [[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageSource"];
            if ((previewImage != NULL) && ([newImageSource isEqualToString:@"jpeg"] || [newImageSource isEqualToString:@"png"]))
            {
                // PNG images stay PNG to keep their transparency
                BOOL usePNG = [newImageSource isEqualToString:@"png"] || [pathExtension.lowercaseString isEqualToString:@"png"];
                imageReferenceOptionString = usePNG ? @"Embed PNG" : @"Embed JPEG";
            }

            if ([pathExtension isEqualToString:@"svg"] == YES)
            {
                imageReferenceOptionString = @"Link to Image";
            }

            if ([pathExtension isEqualToString:@"svgz"] == YES)
            {
                imageReferenceOptionString = @"Link to Image";
            }

            attributesDictionary[@"width"] = widthString;
            attributesDictionary[@"height"] = heightString;
            
            if ([imageReferenceOptionString isEqualToString:@"Link to Image"] == YES)
            {
                attributesDictionary[@"xlink:href"] = imageURLString;
                attributesDictionary[@"xlink:role"] = imageURLString;
            }
            else if ([imageReferenceOptionString isEqualToString:@"Embed PNG"] == YES)
            {
                NSData * tiffData = previewImage.TIFFRepresentation;
                NSString * pngEmbeddedDataString = [self xmlStringForEmbeddedImageData:tiffData outputFormat:@"png" jpegCompressionNumber:jpegCompressionNumber];
                attributesDictionary[@"xlink:href"] = pngEmbeddedDataString;
                attributesDictionary[@"xlink:role"] = imageURLString;
            }
            else if ([imageReferenceOptionString isEqualToString:@"Embed JPEG"] == YES)
            {
                NSData * tiffData = previewImage.TIFFRepresentation;
                NSString * jpegEmbeddedDataString = [self xmlStringForEmbeddedImageData:tiffData outputFormat:@"jpeg" jpegCompressionNumber:jpegCompressionNumber];
                attributesDictionary[@"xlink:href"] = jpegEmbeddedDataString;
                attributesDictionary[@"xlink:role"] = imageURLString;
            }
        }
    }
    
    if (attributesDictionary[@"xlink:href"] != nil && [self declareXLinkPrefixWithGesture:gesture] == NO)
    {
        return nil;
    }
    
    [newElement setAttributesWithDictionary:attributesDictionary];
    
    [self assignNewMacsvgidsForNode:newElement];
    
    // the Image placement setting: keep the image in <defs> and show it with a <use>
    if ([tagName isEqualToString:@"image"] &&
            [[[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageStructure"] isEqualToString:@"defs"])
    {
        newElement = [self useElementForImageElement:newElement x:xString y:yString gesture:gesture] ?: newElement;
    }
    
    NSDictionary * parentDictionary = [self validParentForNewElement:newElement];
    
    // a <use> that shows an image from <defs> would be invisible inside <defs>
    if ([newElement.name isEqualToString:@"use"])
    {
        for (NSXMLNode * node = parentDictionary[@"parentElement"]; node != nil; node = node.parent)
        {
            if ([node.name isEqualToString:@"defs"])
            {
                NSXMLElement * root = self.svgXmlDocument.rootElement;
                parentDictionary = @{@"parentElement": root, @"insertIndex": @((unsigned int)root.childCount)};
                break;
            }
        }
    }
    
    if (parentDictionary != NULL)
    {
        NSXMLElement * parentElement = parentDictionary[@"parentElement"];

        NSNumber * insertIndexNumber = parentDictionary[@"insertIndex"];
        NSUInteger insertIndex = insertIndexNumber.unsignedIntValue;
        
        newElement = [self insertNewElement:newElement parent:parentElement index:insertIndex gesture:gesture];
        if (newElement == nil)
        {
            return nil;
        }
        
        [self.macSVGDocumentWindowController reloadData];
        
        [self.macSVGDocumentWindowController expandElementInOutline:newElement];
    }
    else
    {
        NSLog(@"CreateElement:atPoint failed - parentElement is NULL");
        newElement = NULL;
    }
    
    return newElement;
}

//==================================================================================
//	applyEditCommands:error:
//==================================================================================

- (MacSVGEditCommandList *)applyEditCommands:(MacSVGEditCommandList *)commands error:(NSError **)error
{
    if (self.isViewOnly)
    {
        if (error != NULL)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteNoPermissionError
                    userInfo:@{NSLocalizedDescriptionKey: MacSVGDocument.viewOnlyExplanation}];
        }
        return nil;
    }
    NSError * lockError = nil;
    if ([MacSVGElementLock checkCommands:commands inXMLDocument:self.svgXmlDocument error:&lockError] == NO)
    {
        [self showRefusals:@[lockError.localizedDescription] texts:@[]];
        [self showUnchangedElementsOf:commands];        // a drag or a plug-in may have changed the canvas already
        if (error != NULL)
        {
            *error = lockError;
        }
        return nil;
    }
    [self.editCommandCheck look];
    MacSVGEditCommandList * inverse = (self.sharing != nil) ? [self.sharing applyEditCommands:commands error:error] :
            [commands applyToXMLDocument:self.svgXmlDocument error:error];
    if (inverse != nil)
    {
        [self.editCommandCheck didApply:commands];
        [self.macSVGDocumentWindowController showChangesByEditCommands:commands];
        if (commands.canChangeScripts || (self.othersMayEdit && commands.canAddLinks))
        {
            [self extendContentPermission];
        }
    }
    return inverse;
}

//==================================================================================
//	changeWithEditCommands:actionName:gesture:error:
//==================================================================================

- (BOOL)changeWithEditCommands:(MacSVGEditCommandList *)commands actionName:(NSString *)actionName
        gesture:(id)gesture error:(NSError **)error
{
    MacSVGEditCommandList * inverse = [self applyEditCommands:commands error:error];
    if (inverse == nil)
    {
        return NO;
    }
    if ([commands changeNothingWithInverse:inverse])
    {
        return YES;     // Undo would do nothing
    }
    
    if (gesture != nil && gesture == self.gestureOfLastUndoStep)
    {
        [self.lastUndoStep addInverse:inverse];
        return YES;
    }
    
    [self addUndoStepWithInverse:inverse actionName:actionName];
    self.gestureOfLastUndoStep = gesture;
    return YES;
}

//==================================================================================
//	addUndoStepWithInverse:actionName:
//==================================================================================

- (void)addUndoStepWithInverse:(MacSVGEditCommandList *)inverse actionName:(NSString *)actionName
{
    MacSVGEditUndoStep * step = [[MacSVGEditUndoStep alloc] initWithInverse:inverse];
    NSUndoManager * undoManager = self.macSVGDocumentWindowController.window.undoManager;
    
    [[undoManager prepareWithInvocationTarget:self] undoEditStep:step];     // also marks the document as edited
    [undoManager setActionName:actionName];
    
    self.lastUndoStep = step;
    self.countOfUndoSteps += 1;
    self.gestureOfLastUndoStep = nil;
}

//==================================================================================
//	canCloseDocumentWithDelegate:shouldCloseSelector:contextInfo:
//==================================================================================

- (void)canCloseDocumentWithDelegate:(id)delegate shouldCloseSelector:(SEL)shouldCloseSelector contextInfo:(void *)contextInfo
{
    self.declinedUnappliedText = nil;
    if ([self mayCloseWithUnappliedText:NULL])
    {
        [super canCloseDocumentWithDelegate:delegate shouldCloseSelector:shouldCloseSelector contextInfo:contextInfo];
    }
    else if (shouldCloseSelector != NULL)
    {
        void (*answer)(id, SEL, NSDocument *, BOOL, void *) = (void *)[delegate methodForSelector:shouldCloseSelector];
        answer(delegate, shouldCloseSelector, self, NO, contextInfo);
    }
}

// Asks about code in the script editor that was not applied. Returns NO if the document should stay open.
- (BOOL)mayCloseWithUnappliedText:(BOOL *)didApply
{
    for (MacSVGPlugin * plugin in [self.macSVGDocumentWindowController.pluginsArray copy])
    {
        NSString * text = [plugin unappliedText];
        if ((text == nil) || [text isEqualToString:self.declinedUnappliedText])
        {
            continue;
        }
        
        [self showWindows];
        NSAlert * alert = [[NSAlert alloc] init];
        alert.messageText = [NSString stringWithFormat:@"Do you want to apply the script you edited in \u201c%@\u201d?", self.displayName];
        alert.informativeText = @"Your changes in the script editor are not in the document yet. They are lost if you don\u2019t apply them.";
        [alert addButtonWithTitle:@"Apply"];
        [alert addButtonWithTitle:@"Cancel"];
        [alert addButtonWithTitle:@"Don\u2019t Apply"];
        NSModalResponse response = [alert runModal];
        
        if (response == NSAlertThirdButtonReturn)
        {
            self.declinedUnappliedText = text;
        }
        else if ((response != NSAlertFirstButtonReturn) || ([self applyUnappliedTextOfPlugin:plugin] == NO))
        {
            return NO;
        }
        else if (didApply != NULL)
        {
            *didApply = YES;
        }
    }
    return YES;
}

// The document counts as changed when the Undo group ends, and the question about saving comes next. So this cannot
// wait for the end of the event.
- (BOOL)applyUnappliedTextOfPlugin:(MacSVGPlugin *)plugin
{
    NSUndoManager * undoManager = self.undoManager;
    BOOL makesGroup = undoManager.groupsByEvent && (undoManager.groupingLevel == 0);
    if (makesGroup)
    {
        undoManager.groupsByEvent = NO;
        [undoManager beginUndoGrouping];
    }
    BOOL applied = [plugin applyUnappliedText];
    if (makesGroup)
    {
        [undoManager endUndoGrouping];
        undoManager.groupsByEvent = YES;
        if (applied == NO)
        {
            [undoManager undo];     // the group is empty
        }
    }
    return applied;
}

//==================================================================================
//	saving during a drag
//==================================================================================

// After saving, the rest of a drag is a new Undo step, so that Undo can go back to the saved document
- (void)updateChangeCount:(NSDocumentChangeType)change
{
    [super updateChangeCount:change];
    [self.documentSize documentDidChange];
    if (change == NSChangeCleared)
    {
        self.gestureOfLastUndoStep = nil;
    }
}

- (void)updateChangeCountWithToken:(id)changeCountToken forSaveOperation:(NSSaveOperationType)saveOperation
{
    [super updateChangeCountWithToken:changeCountToken forSaveOperation:saveOperation];
    [self.documentSize documentDidChange];
    if (self.isDocumentEdited == NO)
    {
        self.gestureOfLastUndoStep = nil;
    }
}

//==================================================================================
//	undoEditStep:
//==================================================================================

- (void)undoEditStep:(MacSVGEditUndoStep *)step     // also for Redo
{
    if (step.stepNotTakenBack != nil)
    {
        // There is nothing to change
        [self putBackEditStep:step.stepNotTakenBack];
        if (self.isPuttingBackSteps == NO)
        {
            NSUndoManager * undoManager = self.macSVGDocumentWindowController.window.undoManager;
            BOOL isRedoing = undoManager.isRedoing;
            dispatch_async(dispatch_get_main_queue(), ^{    // after Undo is finished
                if (isRedoing ? undoManager.canRedo : undoManager.canUndo) isRedoing ? [undoManager redo] : [undoManager undo];
            });
        }
        return;
    }
    if (self.isViewOnly)
    {
        NSBeep();
        return;
    }
    NSUndoManager * undoManager = self.macSVGDocumentWindowController.window.undoManager;
    EditorUIFrameController * editorUIFrameController = self.macSVGDocumentWindowController.editorUIFrameController;
    if (step.isByAIApp && editorUIFrameController.isShowingChangesOfOthers == NO)
    {
        // The person did not make the change, and may be typing
        [editorUIFrameController showChangesBy:undoManager.isRedoing ? @"Redo" : @"Undo" changes:^{
            [self undoEditStep:step];
        }];
        return;
    }
    if ([self.sharing isUndoStepHeld:step])
    {
        step.answer = MacSVGEditUndoAnswerNone;
        [self keepEditStep:step completionHandler:nil];
        NSBeep();
        return;
    }
    MacSVGEditUndoQuestion * question = self.hasChangesOfOthers ? [step questionInXMLDocument:self.svgXmlDocument] : nil;
    if (question != nil)
    {
        BOOL isRedoing = undoManager.isRedoing;
        [self keepEditStep:step completionHandler:^{
            [self askQuestion:question aboutEditStep:step whileRedoing:isRedoing];
        }];
        return;
    }
    NSUInteger toolMode = self.macSVGDocumentWindowController.currentToolMode;
    if (editorUIFrameController.isShowingChangesOfOthers == NO &&
            (toolMode == toolModeArrowCursor || toolMode == toolModeCrosshairCursor || toolMode == toolModePlugin))
    {
        [editorUIFrameController keepEditorDuringChanges:^{
            [self takeBackEditStep:step];
        }];
    }
    else
    {
        [self takeBackEditStep:step];
    }
}

- (void)takeBackEditStep:(MacSVGEditUndoStep *)step
{
    NSUndoManager * undoManager = self.macSVGDocumentWindowController.window.undoManager;
    BOOL wasEditingPoints = (self.macSVGDocumentWindowController.currentToolMode == toolModeCrosshairCursor) && (self.isBusyWithDrag == NO);
    if (step.isByAIApp == NO || self.isBusyWithDrag)
    {
        [self.macSVGDocumentWindowController beginArrowToolMode];
    }
    self.gestureOfLastUndoStep = nil;
    
    [self.editCommandCheck look];
    MacSVGEditUndoResult * result = (self.sharing != nil) ? [self.sharing takeBackEditStep:step whileRedoing:undoManager.isRedoing] :
            [step takeBackInXMLDocument:self.svgXmlDocument];
    BOOL didAskAboutRest = (step.answer == MacSVGEditUndoAnswerRest);      // the question has listed the conflicts
    step.answer = MacSVGEditUndoAnswerNone;
    if (result.commands.isEmpty == NO)
    {
        [self.editCommandCheck didApply:result.commands];
        [self.macSVGDocumentWindowController showChangesByEditCommands:result.commands];
        if (result.commands.canChangeScripts || (self.othersMayEdit && result.commands.canAddLinks))
        {
            [self extendContentPermission];
        }
        
        MacSVGEditUndoStep * oppositeStep = result.oppositeStep;
        oppositeStep.isByAIApp = step.isByAIApp;
        [[undoManager prepareWithInvocationTarget:self] undoEditStep:oppositeStep];
        
        if (wasEditingPoints && result.commands.changedAttributes != nil)
        {
            // the point handles at their new places
            [self.macSVGDocumentWindowController setToolMode:toolModeCrosshairCursor];
        }
    }
    if (result.conflicts.count > 0 && didAskAboutRest == NO)
    {
        [self showUndoConflicts:result.message whileRedoing:undoManager.isRedoing];
    }
}

// Undo has taken the step off its list already. The opposite puts it back, so that it can be used later.
- (void)keepEditStep:(MacSVGEditUndoStep *)step completionHandler:(void (^)(void))completionHandler
{
    NSUndoManager * undoManager = self.macSVGDocumentWindowController.window.undoManager;
    BOOL isRedoing = undoManager.isRedoing;
    [[undoManager prepareWithInvocationTarget:self] putBackEditStep:step];
    self.countOfKeptSteps += 1;
    dispatch_async(dispatch_get_main_queue(), ^{    // after Undo is finished
        self.countOfKeptSteps -= 1;
        isRedoing ? [undoManager undo] : [undoManager redo];
        if (completionHandler != nil) completionHandler();
    });
}

// Someone else has changed the same thing after the step, which is still on its list
- (void)askQuestion:(MacSVGEditUndoQuestion *)question aboutEditStep:(MacSVGEditUndoStep *)step whileRedoing:(BOOL)isRedoing
{
    NSWindow * window = self.macSVGDocumentWindowController.window;
    NSUInteger countOfUndoSteps = self.countOfUndoSteps;
    NSAlert * alert = [question alertForRedo:isRedoing name:self.sharing.nameOfOnlyOther];
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response) {
        if (response != NSAlertSecondButtonReturn && response != NSAlertThirdButtonReturn) return;
        [alert.window orderOut:nil];
        if (self.countOfUndoSteps != countOfUndoSteps)
        {
            // An AI app has changed the document meanwhile, so Undo would take back that
            NSBeep();
            return;
        }
        step.answer = (response == NSAlertSecondButtonReturn) ? MacSVGEditUndoAnswerGoBack : MacSVGEditUndoAnswerRest;
        isRedoing ? [window.undoManager redo] : [window.undoManager undo];
    }];
}

- (void)putBackEditStep:(MacSVGEditUndoStep *)step
{
    [[self.macSVGDocumentWindowController.window.undoManager prepareWithInvocationTarget:self] undoEditStep:step];
}

// Someone else was faster, so these did not happen. Puts the steps back on their lists, and then does the same again,
// which asks if necessary. The person has done nothing else since then.
- (void)didNotUndo:(NSArray<MacSVGSharedUndo *> *)undos reason:(NSString *)reason
{
    NSWindow * window = self.macSVGDocumentWindowController.window;
    NSUndoManager * undoManager = window.undoManager;
    self.isPuttingBackSteps = YES;
    for (MacSVGSharedUndo * undo in undos.reverseObjectEnumerator)
    {
        undo.oppositeStep.stepNotTakenBack = undo.step;
        undo.isRedo ? [undoManager undo] : [undoManager redo];
    }
    self.isPuttingBackSteps = NO;
    self.gestureOfLastUndoStep = nil;
    self.countOfUndoSteps += 1;     // an open question is about another step now
    
    if (reason == nil && (window.attachedSheet != nil || self.isBusyWithDrag))
    {
        reason = @"Someone else changed the document right before your Undo or Redo, so it was not done.";
    }
    if (reason != nil)
    {
        [self showRefusals:@[reason] texts:@[]];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{    // after the change of the other person is finished
        NSUInteger countOfUndoSteps = self.countOfUndoSteps;
        for (MacSVGSharedUndo * undo in undos)
        {
            undo.isRedo ? [undoManager redo] : [undoManager undo];
            if (self.countOfKeptSteps > 0 || self.countOfUndoSteps != countOfUndoSteps || window.attachedSheet != nil) break;
        }
    });
}

// Something else has changed the document after the step, so a part of it stays as it is
- (void)showUndoConflicts:(NSString *)message whileRedoing:(BOOL)isRedoing
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = isRedoing ? @"Redo did not change everything" : @"Undo did not change everything";
    alert.informativeText = [@"Something else has changed the document since, so this stays as it is:\n\n"
            stringByAppendingString:message];
    NSWindow * window = self.macSVGDocumentWindowController.window;
    dispatch_async(dispatch_get_main_queue(), ^{    // after Undo is finished
        [alert beginSheetModalForWindow:window completionHandler:nil];
    });
}

//==================================================================================
//	edits of others
//==================================================================================

- (void)willApplyEditCommandsOfOthers
{
    [self.editCommandCheck look];
}

- (void)showEditCommandsOfOthers:(MacSVGEditCommandList *)commands
{
    [self.editCommandCheck didApply:commands];
    self.hasChangesOfOthers = YES;
    [self.macSVGDocumentWindowController.editorUIFrameController showChangesOfOthers:^{
        [self.macSVGDocumentWindowController.svgWebKitController.domMouseEventsController keepHeldPointWhile:^{
            [self.macSVGDocumentWindowController showChangesByEditCommands:commands];
        }];
    }];
    if (commands.canChangeScripts || (self.othersMayEdit && commands.canAddLinks))
    {
        [self checkContentPermission];
    }
    [self updateChangeCount:NSChangeDone];
}

- (void)replaceSvgXmlDocumentByCopy:(NSXMLDocument *)xmlDocument
{
    self.svgXmlDocument = xmlDocument;
    self.gestureOfLastUndoStep = nil;
    self.hasChangesOfOthers = YES;
    [self.macSVGDocumentWindowController.editorUIFrameController showChangesOfOthers:^{
        [self.macSVGDocumentWindowController showReplacedDocument];
    }];
    [self checkContentPermission];
    [self updateChangeCount:NSChangeDone];
}

- (void)showRefusals:(NSArray<NSString *> *)reasons texts:(NSArray<NSString *> *)texts
{
    [self.macSVGDocumentWindowController.editorUIFrameController.editorArea showRefusals:reasons texts:texts];
}

- (BOOL)beginEditingTextOfElement:(NSString *)macsvgid
{
    NSXMLElement * element = [self xmlElementForMacsvgid:macsvgid];
    NSString * problem = [MacSVGElementLock explanationForElement:element] ?: [self.sharing beginEditingTextOfElement:macsvgid];
    if (problem != nil)
    {
        [self showRefusals:@[problem] texts:@[]];
    }
    return (problem == nil);
}

- (void)endEditingText
{
    [self.sharing endEditingText];
}

- (void)showUnchangedElementsOf:(MacSVGEditCommandList *)commands
{
    if (commands.changedAttributes != nil)
    {
        [self.macSVGDocumentWindowController showChangesByEditCommands:commands];
    }
}

- (NSArray<NSString *> *)selectedElementIDs
{
    return self.macSVGDocumentWindowController.editorState.selectedElementIDs;
}

- (NSView *)canvasView
{
    return self.macSVGDocumentWindowController.svgWebKitController.svgWebView;
}

// For plug-ins, see MacSVGPlugin
- (BOOL)keepTypedValue
{
    EditorUIFrameController * editorUIFrameController = self.macSVGDocumentWindowController.editorUIFrameController;
    if (editorUIFrameController.isShowingChangesOfOthers == NO)
    {
        return NO;
    }
    [editorUIFrameController didKeepTypedValue];
    return YES;
}

- (BOOL)isBusyWithDrag
{
    return self.macSVGDocumentWindowController.isBusyWithDrag;
}

//==================================================================================
//	openFollowingCopy:
//==================================================================================

// For developers, see MacSVGDocumentSharing
- (IBAction)openFollowingCopy:(id)sender
{
    if (self.sharing == nil)
    {
        self.sharing = [MacSVGDocumentSharing sharingOfDocument:self];
    }
    
    MacSVGDocument * copy = [MacSVGDocument openCopyWithDisplayName:[self.displayName stringByAppendingString:@" (following)"]
            isJoined:NO];
    copy.sharing = [self.sharing addFollower:copy mayEdit:YES];
}

//==================================================================================
//	openCopyWithDisplayName:isJoined:
//==================================================================================

+ (MacSVGDocument *)openCopyWithDisplayName:(NSString *)displayName isJoined:(BOOL)isJoined
{
    MacSVGDocument * copy = [[MacSVGDocument alloc] init];
    copy.isJoinedCopy = isJoined;
    [[NSDocumentController sharedDocumentController] addDocument:copy];
    // First, because a window that is open already would keep its title
    copy.displayName = displayName;
    [copy makeWindowControllers];
    [copy showWindows];
    return copy;
}

//==================================================================================
//	isProtected
//==================================================================================

- (BOOL)isProtected
{
    return self.isJoinedCopy || self.othersMayEdit;
}

// For the owner, before someone else may change the document. Then WebKit itself runs only the scripts, and loads only
// the addresses, that are in it now, whatever others add. So it does not matter if macSVG misses something.
- (void)protectFromOthers
{
    if (self.isProtected)
    {
        return;
    }
    SVGWebKitController * canvas = self.macSVGDocumentWindowController.svgWebKitController;
    if (canvas.javaScriptIsDisabled == NO)
    {
        self.contentPermission = [[MacSVGContentPermission alloc] initWithAllOfContent:[self switchedOffContent]];
    }
    self.refusedAddresses = [NSSet set];
    self.othersMayEdit = YES;
    [canvas reloadView];
    [self.macSVGDocumentWindowController.animationHelperWindowController reloadPreviewPage];
    [self.macSVGDocumentWindowController.filterGeneratorWindowController reloadPreviewPage];
}

// NO while the canvas still shows the page from before protectFromOthers. The edits of others wait then.
- (BOOL)isReadyForEditsOfOthers
{
    if (self.othersMayEdit == NO)
    {
        return YES;
    }
    WebView * webView = self.macSVGDocumentWindowController.svgWebKitController.svgWebView;
    return [webView.mainFrame.dataSource.request.URL.scheme isEqualToString:SafePage.scheme];
}

- (NSXMLNodeOptions)xmlReadingOptions
{
    return self.isProtected ? NSXMLNodeLoadExternalEntitiesNever : 0;
}

- (BOOL)loadSafePage:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame
{
    if (self.isProtected == NO)
    {
        return NO;
    }
    [SafePage loadData:data MIMEType:mimeType inFrame:frame];
    return YES;
}

- (BOOL)loadSafePage:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame ownScripts:(NSArray *)ownScripts
{
    if (self.isProtected == NO)
    {
        return NO;
    }
    [SafePage loadData:data MIMEType:mimeType inFrame:frame permission:self.contentPermission ownScripts:ownScripts];
    return YES;
}

//==================================================================================
//	contentPermission
//==================================================================================

- (MacSVGSwitchedOffContent *)switchedOffContent
{
    return [[MacSVGSwitchedOffContent alloc] initWithXMLDocument:self.svgXmlDocument];
}

- (void)askForContentPermission
{
    [self askForContentPermission:MacSVGContentQuestionReasonRequest];
}

- (void)askForContentPermission:(MacSVGContentQuestionReason)reason
{
    NSWindow * window = self.windowForSheet;
    MacSVGSwitchedOffContent * content = [self switchedOffContent];
    if (self.isProtected == NO || window == nil || window.attachedSheet != nil || content.canBeAllowed == NO)
    {
        return;
    }
    __weak MacSVGDocument * weakSelf = self;
    [MacSVGContentPermissionQuestion askAboutContent:content reason:reason isOwner:self.othersMayEdit
            present:self.contentPermission window:window completion:^(MacSVGContentPermission * permission) {
        if (permission != nil)
        {
            weakSelf.contentPermission = permission;
            weakSelf.refusedAddresses = [permission addressesOffInContent:content];
            [weakSelf.macSVGDocumentWindowController.svgWebKitController reloadView];
            // others can have changed something during the question
            [weakSelf checkContentPermission];
        }
    }];
}

- (void)withdrawContentPermission
{
    self.contentPermission = nil;
    [self.macSVGDocumentWindowController.svgWebKitController reloadView];
}

// After a change by someone else. A script that is new does not run in any case, but those that were allowed may work
// with it, so all of them stop. A new link does not load, and the rest works on.
- (void)checkContentPermission
{
    if (self.contentPermission == nil)
    {
        return;
    }
    MacSVGSwitchedOffContent * content = [self switchedOffContent];
    MacSVGContentQuestionReason reason = MacSVGContentQuestionReasonChangedScript;
    if ([self.contentPermission coversScriptsOfContent:content] == NO)
    {
        [self withdrawContentPermission];
    }
    else if (self.othersMayEdit)
    {
        NSSet * refused = [self.contentPermission addressesOffInContent:content];
        BOOL isNew = ([refused isSubsetOfSet:self.refusedAddresses] == NO);
        self.refusedAddresses = [self.refusedAddresses setByAddingObjectsFromSet:refused];
        [self showSharingStatus];
        if (isNew == NO || self.didAskAboutLinks || self.windowForSheet.attachedSheet != nil)
        {
            return;
        }
        self.didAskAboutLinks = YES;        // once, because every new picture of someone else can have a link
        reason = MacSVGContentQuestionReasonNewLinks;
    }
    else
    {
        return;
    }
    __weak MacSVGDocument * weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        if ((weakSelf.contentPermission == nil) == (reason == MacSVGContentQuestionReasonChangedScript))
        {
            [weakSelf askForContentPermission:reason];
        }
    });
}

// After a change by this person, whose own scripts need no question. In the owner's document, the own links neither.
- (void)extendContentPermission
{
    if (self.contentPermission == nil)
    {
        return;
    }
    MacSVGSwitchedOffContent * content = [self switchedOffContent];
    MacSVGContentPermission * permission = [self.contentPermission permissionAddingCodeOfContent:content];
    BOOL hasNewLinks = NO;
    if (self.othersMayEdit)
    {
        hasNewLinks = ([[self.contentPermission addressesOffInContent:content] isSubsetOfSet:self.refusedAddresses] == NO);
        permission = [permission permissionAddingAddressesOfContent:content except:self.refusedAddresses];
    }
    if (hasNewLinks || [self.contentPermission coversScriptsOfContent:content] == NO)
    {
        self.contentPermission = permission;
        [self.macSVGDocumentWindowController.svgWebKitController reloadView];
    }
}

- (void)setSharingStatus:(NSString *)sharingStatus
{
    _sharingStatus = [sharingStatus copy];
    [self showSharingStatus];
}

- (void)showSharingStatus
{
    if (self.isProtected == NO)
    {
        return;
    }
    NSMutableArray * parts = [NSMutableArray array];
    if (self.sharingStatus != nil)
    {
        [parts addObject:self.sharingStatus];
    }
    if (self.contentPermission != nil)
    {
        if ([self.contentPermission coversContent:[self switchedOffContent]] == NO)
        {
            [parts addObject:@"Some internet links are off"];
        }
    }
    else if ([SafePage leavesOutPartOfDocument:self.svgXmlDocument])
    {
        [parts addObject:@"Scripts and internet links are off"];
    }
    self.windowForSheet.subtitle = [parts componentsJoinedByString:@" – "];
}

//==================================================================================
//	isViewOnly
//==================================================================================

- (BOOL)isViewOnly
{
    return self.macSVGDocumentWindowController.editorState.isViewOnly;
}

- (void)setIsViewOnly:(BOOL)isViewOnly
{
    if (isViewOnly != self.isViewOnly)
    {
        [self.macSVGDocumentWindowController changeToViewOnly:isViewOnly];
    }
}

+ (NSString *)viewOnlyExplanation
{
    return @"The owner of this shared document allows only viewing, so it cannot be changed here.";
}

//==================================================================================
//	shareDocument:
//==================================================================================

- (IBAction)shareDocument:(id)sender
{
    [MacSVGShareWindow showForDocument:self];
}

//==================================================================================
//	showSharedChat:
//==================================================================================

- (IBAction)showSharedChat:(id)sender
{
    [self.sharing showChat];
}

//==================================================================================
//	close
//==================================================================================

-(void)close
{
    [self.sharing stop];
    self.sharing = nil;
	[super close];
}

// ================================================================

static const char encodingTable[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

- (NSString *)allocEncodeBase64Data:(NSData *)inputData
{
	if (inputData.length == 0)
		return @"";

    char *characters = malloc(((inputData.length + 2) / 3) * 4);
	if (characters == NULL)
		return nil;
	NSUInteger length = 0;
	
	NSUInteger i = 0;
	while (i < inputData.length)
	{
		char buffer[3] = {0,0,0};
		short bufferLength = 0;
		while (bufferLength < 3 && i < inputData.length)
			buffer[bufferLength++] = ((char *)inputData.bytes)[i++];
		
		//  Encode the bytes in the buffer to four characters, including padding "=" characters if necessary.
		characters[length++] = encodingTable[(buffer[0] & 0xFC) >> 2];
		characters[length++] = encodingTable[((buffer[0] & 0x03) << 4) | ((buffer[1] & 0xF0) >> 4)];
		if (bufferLength > 1)
			characters[length++] = encodingTable[((buffer[1] & 0x0F) << 2) | ((buffer[2] & 0xC0) >> 6)];
		else characters[length++] = '=';
		if (bufferLength > 2)
			characters[length++] = encodingTable[buffer[2] & 0x3F];
		else characters[length++] = '=';	
	}
	
	return [[NSString alloc] initWithBytesNoCopy:characters length:length encoding:NSASCIIStringEncoding freeWhenDone:YES];
}

// ================================================================

- (NSString *)xmlStringForEmbeddedImageData:(NSData *)originalImageData outputFormat:(NSString *)outputFormat jpegCompressionNumber:(NSNumber *)jpegCompressionNumber
{
    // e.g.: <image x="39" y="422" width="450" height="305" id="photo" xlink:href="data:image/jpeg;base64,...">
    // where ... = base64 encoded image data
    
    NSImage * newImage = [[NSImage alloc] initWithData:originalImageData];

    NSSize imageSize = newImage.size;
    #pragma unused(imageSize)
    
    NSArray * imageReps = newImage.representations;

    NSBitmapImageRep * bits = imageReps[0];
    
    NSString * xmlString = @"";
    
    if ([outputFormat isEqualToString:@"png"] == YES)
    {
        NSDictionary * propertiesDictionary = @{};
        NSData * pngImageData = [bits representationUsingType:NSBitmapImageFileTypePNG properties:propertiesDictionary];
        
        NSString * base64String = [self allocEncodeBase64Data:pngImageData];
        
        xmlString = [NSString stringWithFormat:@"data:image/png;base64,%@", base64String];
    }
    else if ([outputFormat isEqualToString:@"jpeg"] == YES)
    {
        NSLog(@"jpegCompressionNumber = %@", jpegCompressionNumber);
    
        NSDictionary * jpegPropertiesDictionary = @{NSImageCompressionFactor: jpegCompressionNumber};
    
        NSData * jpegImageData = [bits representationUsingType:NSBitmapImageFileTypeJPEG properties:jpegPropertiesDictionary];
        
        NSString * base64String = [self allocEncodeBase64Data:jpegImageData];
        
        xmlString = [NSString stringWithFormat:@"data:image/jpeg;base64,%@", base64String];
    }
    
    return xmlString;
}

// ================================================================

-(NSString *)downloadSVGFromURL:(NSString *)svgURLString
{
    NSString * resultString = NULL;

    NSURL * svgURL = [NSURL URLWithString:svgURLString];
    
    if (svgURL != NULL)
    {
        NSError * svgError = NULL;
        NSString * svgString = [[NSString alloc] initWithContentsOfURL:svgURL encoding:NSUTF8StringEncoding error:&svgError];
        
        if (svgString != NULL)
        {
            NSRange svgStartRange = [svgString rangeOfString:@"<svg"];
            
            if (svgStartRange.location != NSNotFound) 
            {
                resultString = [svgString substringFromIndex:svgStartRange.location];
            }
        }
    }
    
    return resultString;
}

// ================================================================

-(NSXMLElement *)makeImageElementWithURL:(NSString *)imageURLString
{
    NSXMLElement * imageElement = NULL;

    NSURL * imageURL = [NSURL URLWithString:imageURLString];
    NSImage * aImage = [[NSImage alloc] initWithContentsOfURL:imageURL];
    
    if (aImage != NULL)
    {
        float xFloat = 10;
        NSString * xString = [NSString stringWithFormat:@"%fpx", xFloat];

        float yFloat = 10;
        NSString * yString = [NSString stringWithFormat:@"%fpx", yFloat];

        float widthFloat = aImage.size.width;
        NSString * widthString = [NSString stringWithFormat:@"%fpx", widthFloat];

        float heightFloat = aImage.size.height;
        NSString * heightString = [NSString stringWithFormat:@"%fpx", heightFloat];
        
        NSString * newIDString = [self uniqueIDForElementTagName:@"image" pendingIDs:NULL];

        NSString * MacsvgidString = [self newMacsvgid];

        //NSString * formatString = @"<image x=\"%@\" y=\"%@\" width=\"%@\" height=\"%@\" id=\"%@\" xlink:href=\"%@\" xlink:role=\"%@\" transform=\"\" macsvgid=\"%@\"/>";
        
        //NSString * imageXmlString = [NSString stringWithFormat:formatString, xString, yString, widthString, heightString, newIDString, imageURLString, imageURLString, MacsvgidString];
        
        NSString * formatString = @"<image x=\"%@\" y=\"%@\" width=\"%@\" height=\"%@\" id=\"%@\" transform=\"\" macsvgid=\"%@\"/>";
        
        NSString * imageXmlString = [NSString stringWithFormat:formatString, xString, yString, widthString, heightString, newIDString, MacsvgidString];
        
        NSError * xmlError = NULL;

        imageElement = [MacSVGLongValueReader elementWithXMLString:imageXmlString error:&xmlError];
        
        if (xmlError != NULL)
        {
            NSLog(@"MacSVGDocument makeImageElementWithURL error %@", xmlError);
        }
        
        [imageElement addNamespace:[NSXMLNode namespaceWithName:@"xlink" stringValue:@"http://www.w3.org/1999/xlink"]];
        
        NSXMLNode * xlinkHrefAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
        xlinkHrefAttributeNode.name = @"xlink:href";
        xlinkHrefAttributeNode.stringValue = imageURLString;
        [imageElement addAttribute:xlinkHrefAttributeNode];
        
        NSXMLNode * xlinkRoleAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
        xlinkRoleAttributeNode.name = @"xlink:role";
        xlinkRoleAttributeNode.stringValue = imageURLString;
        [imageElement addAttribute:xlinkRoleAttributeNode];
    }
    
    return imageElement;
}

// ================================================================

-(NSXMLElement *)makePNGImageElementWithEmbeddedData:(NSData *)tiffImageData imageURLString:(NSString *)imageURLString
{
    NSXMLElement * imageElement = NULL;

    NSImage * aImage = [[NSImage alloc] initWithData:tiffImageData];
    
    if (aImage != NULL)
    {
        NSNumber * jpegCompressionNumber = (self.macSVGDocumentWindowController.imageDictionary)[@"jpegCompressionNumber"];
        NSString * pngDataString = [self xmlStringForEmbeddedImageData:tiffImageData outputFormat:@"png" jpegCompressionNumber:jpegCompressionNumber];

        float xFloat = 10;
        NSString * xString = [NSString stringWithFormat:@"%fpx", xFloat];

        float yFloat = 10;
        NSString * yString = [NSString stringWithFormat:@"%fpx", yFloat];

        float widthFloat = aImage.size.width;
        NSString * widthString = [NSString stringWithFormat:@"%fpx", widthFloat];

        float heightFloat = aImage.size.height;
        NSString * heightString = [NSString stringWithFormat:@"%fpx", heightFloat];
        
        NSString * newIDString = [self uniqueIDForElementTagName:@"image" pendingIDs:NULL];

        NSString * MacsvgidString = [self newMacsvgid];

        NSString * formatString = @"<image x=\"%@\" y=\"%@\" width=\"%@\" height=\"%@\" id=\"%@\" transform=\"\" macsvgid=\"%@\"/>";
        
        NSString * imageXmlString = [NSString stringWithFormat:formatString, xString, yString, widthString, heightString, newIDString, MacsvgidString];
        
        NSError * xmlError = NULL;

        imageElement = [MacSVGLongValueReader elementWithXMLString:imageXmlString error:&xmlError];
        
        [imageElement addNamespace:[NSXMLNode namespaceWithName:@"xlink" stringValue:@"http://www.w3.org/1999/xlink"]];
        
        if (pngDataString != NULL)
        {
            if ([pngDataString length] > 0)
            {
                NSXMLNode * xlinkHrefAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                xlinkHrefAttributeNode.name = @"xlink:href";
                xlinkHrefAttributeNode.stringValue = pngDataString;
                [imageElement addAttribute:xlinkHrefAttributeNode];
            }
        }
                
        if (imageURLString != NULL)
        {
            if ([imageURLString length] > 0)
            {
                NSXMLNode * xlinkRoleAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                xlinkRoleAttributeNode.name = @"xlink:role";
                xlinkRoleAttributeNode.stringValue = imageURLString;
                [imageElement addAttribute:xlinkRoleAttributeNode];
            }
        }
    }
    
    return imageElement;
}

// ================================================================

-(NSXMLElement *)makeJPEGImageElementWithEmbeddedData:(NSData *)jpegData imageURLString:(NSString *)imageURLString
{
    NSXMLElement * imageElement = NULL;

    NSImage * aImage = [[NSImage alloc] initWithData:jpegData];

    if (aImage != NULL)
    {
        NSNumber * jpegCompressionNumber = (self.macSVGDocumentWindowController.imageDictionary)[@"jpegCompressionNumber"];
        NSString * jpegDataString = [self xmlStringForEmbeddedImageData:jpegData outputFormat:@"jpeg" jpegCompressionNumber:jpegCompressionNumber];

        float xFloat = 10;
        NSString * xString = [NSString stringWithFormat:@"%fpx", xFloat];

        float yFloat = 10;
        NSString * yString = [NSString stringWithFormat:@"%fpx", yFloat];

        float widthFloat = aImage.size.width;
        NSString * widthString = [NSString stringWithFormat:@"%fpx", widthFloat];

        float heightFloat = aImage.size.height;
        NSString * heightString = [NSString stringWithFormat:@"%fpx", heightFloat];
        
        NSString * newIDString = [self uniqueIDForElementTagName:@"image" pendingIDs:NULL];

        NSString * MacsvgidString = [self newMacsvgid];

        NSString * formatString = @"<image x=\"%@\" y=\"%@\" width=\"%@\" height=\"%@\" id=\"%@\" transform=\"\" macsvgid=\"%@\"/>";
        
        NSString * imageXmlString = [NSString stringWithFormat:formatString, xString, yString, widthString, heightString, newIDString, MacsvgidString];
        
        NSError * xmlError = NULL;

        imageElement = [MacSVGLongValueReader elementWithXMLString:imageXmlString error:&xmlError];

        [imageElement addNamespace:[NSXMLNode namespaceWithName:@"xlink" stringValue:@"http://www.w3.org/1999/xlink"]];
        
        if (jpegDataString != NULL)
        {
            if ([jpegDataString length] > 0)
            {
                NSXMLNode * xlinkHrefAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                xlinkHrefAttributeNode.name = @"xlink:href";
                xlinkHrefAttributeNode.stringValue = jpegDataString;
                [imageElement addAttribute:xlinkHrefAttributeNode];
            }
        }
                
        if (imageURLString != NULL)
        {
            if ([imageURLString length] > 0)
            {
                NSXMLNode * xlinkRoleAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                xlinkRoleAttributeNode.name = @"xlink:role";
                xlinkRoleAttributeNode.stringValue = imageURLString;
                [imageElement addAttribute:xlinkRoleAttributeNode];
            }
        }
    }
    
    return imageElement;
}

// ================================================================

- (BOOL)isImageFilenameExtension:(NSString *)filenameExtension
{
    BOOL isImageFile = NO;
    if ([filenameExtension isEqualToString:@"jpg"] == YES)
    {
        isImageFile = YES;
    }
    else if ([filenameExtension isEqualToString:@"jpeg"] == YES)
    {
        isImageFile = YES;
    }
    else if ([filenameExtension isEqualToString:@"png"] == YES)
    {
        isImageFile = YES;
    }
    else if ([filenameExtension isEqualToString:@"tif"] == YES)
    {
        isImageFile = YES;
    }
    else if ([filenameExtension isEqualToString:@"tiff"] == YES)
    {
        isImageFile = YES;
    }
    else if ([filenameExtension isEqualToString:@"gif"] == YES)
    {
        isImageFile = YES;
    }
    
    return isImageFile;
}

// ================================================================

- (BOOL)dropElementsToXmlDocument:(id <NSDraggingInfo>)info 
        item:(id)item childIndex:(NSInteger)childIndex caller:(id)caller
{
    //NSLog(@"XMLOutlineController - acceptDrop");

    SVGWebView * svgWebView = self.macSVGDocumentWindowController.svgWebKitController.svgWebView;
    NSRect svgWebViewBounds = svgWebView.bounds;
 
    NSPoint draggingLocation = NSZeroPoint;
    NSPoint draggedImageLocationInWindow = NSZeroPoint;
    NSPoint draggingLocationInWebView = NSZeroPoint;

    if ([caller isKindOfClass:[SVGWebView class]] == YES)
    {
        draggingLocation = [info draggingLocation];
        draggedImageLocationInWindow = [info draggedImageLocation];
        draggingLocationInWebView = [svgWebView convertPoint:draggingLocation fromView:NULL];
        draggingLocationInWebView.x = draggingLocationInWebView.x + draggedImageLocationInWindow.x;
        draggingLocationInWebView.y = svgWebViewBounds.size.height - draggingLocationInWebView.y;
    }
    else
    {
        draggingLocationInWebView.x = 10.0f;
        draggingLocationInWebView.y = 10.0f;
    }
    
    XMLOutlineController * xmlOutlineController = self.macSVGDocumentWindowController.xmlOutlineController;
    XMLOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;

    NSXMLElement * rootElement = [self.svgXmlDocument rootElement];

    NSXMLNode * targetNode = item;
    
    // A target of "nil" means we are on the main root tree
    if (targetNode == nil) 
	{
        targetNode = rootElement;
    }
    
    // Determine the parent to insert into and the child index to insert at.
    if (targetNode.kind != NSXMLElementKind)
   {
        // If our target is a leaf, and we are dropping on it
        if (childIndex == NSOutlineViewDropOnItemIndex) 
        {
            // If we are dropping on a leaf, we will have to turn it into a container node
            childIndex = 0;
        } 
        else 
        {
            // We will be dropping on the item's parent at the target index of this child, plus one
            NSXMLNode * oldTargetNode = targetNode;
            targetNode = targetNode.parent;
            childIndex = [targetNode.children indexOfObject:oldTargetNode] + 1;
        }
    } 
    else 
    {            
        if (childIndex == NSOutlineViewDropOnItemIndex) 
        {
            // Insert it at the start, if we were dropping on it
            childIndex = 0;
        }
    }
    
    NSMutableArray * sourceNodes = NULL;
    
    // If the source was ourselves, we use our dragged nodes.
    
    id draggingSource = [info draggingSource];
    NSPasteboard * draggingPasteboard = [info draggingPasteboard];
    
    /*
    NSArray * pasteboardItems = [draggingPasteboard pasteboardItems];
    {
        for (NSPasteboardItem * aPasteboardItem in pasteboardItems)
        {
            NSArray * pasteboardTypes = [aPasteboardItem types];
            NSLog(@"pasteboardTypes=%@", pasteboardTypes);
        }
    }
    */
    
    NSArray * pboardArray  = @[XML_OUTLINE_PBOARD_TYPE];
    NSString * availableType = [draggingPasteboard availableTypeFromArray:pboardArray];
    
    if ((draggingSource == xmlOutlineView) && (availableType != NULL))
    {
        // Drag is originating from ourselves. Use existing item on the pasteboard
        sourceNodes = [xmlOutlineController.draggedNodes mutableCopy];
    } 
    else 
    {
        // Create a new item for the dropped data, in an NSXMLNode
        
        NSString * pasteboardString = [draggingPasteboard stringForType:NSPasteboardTypeString];
        NSString * xmlString = NULL;
        NSString * pasteboardType = NULL;

        if (pasteboardString != NULL) 
        {
            NSRange tagRange = [pasteboardString rangeOfString:@"<"];
            if (tagRange.location == 0)
            {
                if ([pasteboardString isEqualToString:@"<nil>"] == NO)
                {
                    // probably XML
                    xmlString = pasteboardString;
                    pasteboardType = NSPasteboardTypeString;
                }
            }
            
            if (xmlString == nil) 
            {
                NSRange httpSchemeRange = [pasteboardString rangeOfString:@"http"];
                if (httpSchemeRange.location == 0)
                {
                    NSString * filenameExtension = pasteboardString.pathExtension;
                    filenameExtension = filenameExtension.lowercaseString;
                
                    if ([filenameExtension isEqualToString:@"svg"])
                    {
                        NSString * downloadString = [self downloadSVGFromURL:pasteboardString];
                        if (downloadString != NULL)
                        {
                            xmlString = downloadString;
                            pasteboardType = NSPasteboardTypeString;
                        }
                    }
                    else
                    {
                        NSData * tiffData = [draggingPasteboard dataForType:NSPasteboardTypeTIFF];

                        if (tiffData != NULL)
                        {
                            NSXMLElement * imageElement = [self makeImageElementWithURL:pasteboardString];

                            NSString * xString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.x];
                            NSXMLNode * xAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                            xAttributeNode.name = @"x";
                            xAttributeNode.stringValue = xString;
                            [imageElement addAttribute:xAttributeNode];

                            NSString * yString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.y];
                            NSXMLNode * yAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                            yAttributeNode.name = @"y";
                            yAttributeNode.stringValue = yString;
                            [imageElement addAttribute:yAttributeNode];
                            
                            if (imageElement != NULL)
                            {
                                xmlString = imageElement.XMLString;
                                pasteboardType = NSPasteboardTypeString;
                            }
                        }
                    }
                }
            }
        }
        
        
        if (xmlString == nil) 
        {
            // Try a URL -- it is an array of URLs, so we just grab one.
            NSString * urlString = NULL;
            id propertyList = [draggingPasteboard propertyListForType:NSPasteboardTypeURL];
            if ([propertyList isKindOfClass:[NSString class]] == YES)
            {
                urlString = propertyList;
            }
            else if ([propertyList isKindOfClass:[NSArray class]] == YES)
            {
                NSArray * propertyListArray = propertyList;
                urlString = [propertyListArray lastObject];
            }
            
            if (urlString.length > 4) 
            {
                NSString * filename  = urlString.lastPathComponent;

                if (filename != nil) 
                {
                    NSUInteger filenameLength = filename.length;
                    NSRange suffixRange = [filename rangeOfString:@".svg"];
                    if (suffixRange.location == filenameLength - 4)
                    {
                        NSError * svgError = NULL;
                        NSURL * aURL = [NSURL URLWithString:urlString];
                        NSString * svgString = [[NSString alloc] initWithContentsOfURL:aURL encoding:NSUTF8StringEncoding error:&svgError];
                        if (svgString != NULL)
                        {
                            NSRange svgStartRange = [svgString rangeOfString:@"<svg"];
                            
                            if (svgStartRange.location != NSNotFound)
                            {
                                xmlString = [svgString substringFromIndex:svgStartRange.location];
                                pasteboardType = NSPasteboardTypeURL;
                            }
                        }
                        else
                        {
                            [self showErrorMessage:@"The file URL operation failed." error:svgError];
                        }
                    }
                }
            }
        }
        
        if (xmlString == nil) 
        {
            // Try the filename -- it is an array of filenames, so we just grab one.
            //NSString * filepath = [[draggingPasteboard propertyListForType:NSFilenamesPboardType] lastObject];
            NSURL * fileURL = [NSURL URLFromPasteboard:draggingPasteboard];
            NSString * filename = fileURL.lastPathComponent;

            if (filename != nil) 
            {
                NSUInteger filenameLength = filename.length;
                NSRange suffixRange = [filename rangeOfString:@".svg"];
                if (suffixRange.location == filenameLength - 4)
                {
                    NSError * svgError = NULL;
                    NSString * svgString = [[NSString alloc] initWithContentsOfURL:fileURL encoding:NSUTF8StringEncoding error:&svgError];
                    if (svgString != NULL)
                    {
                        NSRange svgStartRange = [svgString rangeOfString:@"<svg"];
                        
                        if (svgStartRange.location != NSNotFound) 
                        {
                            xmlString = [svgString substringFromIndex:svgStartRange.location];
                            //pasteboardType = NSFilenamesPboardType;
                            pasteboardType = NSPasteboardTypeFileURL;
                        }
                    }
                    else
                    {
                        [self showErrorMessage:@"The named file operation failed." error:svgError];
                    }
                }
            }
        }

        if (xmlString == nil) 
        {
            // Try for a TIFF image, and convert to PNG
            pasteboardType = NSPasteboardTypeTIFF;
            NSData * tiffImageData = [draggingPasteboard dataForType:NSPasteboardTypeTIFF];
            
            if (tiffImageData != NULL)
            {
                pasteboardType = NSPasteboardTypeTIFF;

                id tiffPropertyList = [draggingPasteboard propertyListForType:NSPasteboardTypeTIFF];
                
                if (tiffPropertyList != NULL)
                {
                    NSString * filepath = [tiffPropertyList lastObject];
                    NSString * filename = filepath.lastPathComponent;
                    if (filename != nil) 
                    {
                        NSUInteger filenameLength = filename.length;
                        NSRange suffixRange = [filename rangeOfString:@".svg"];
                        if (suffixRange.location == filenameLength - 4)
                        {
                            NSError * svgError = NULL;
                            NSString * svgString = [[NSString alloc] initWithContentsOfFile:filepath encoding:NSUTF8StringEncoding error:&svgError];
                            if (svgString != NULL)
                            {
                                NSRange svgStartRange = [svgString rangeOfString:@"<svg"];
                                
                                if (svgStartRange.location != NSNotFound) 
                                {
                                    xmlString = [svgString substringFromIndex:svgStartRange.location];
                                }
                            }
                            else
                            {
                                [self showErrorMessage:@"The TIFF file operation failed." error:svgError];
                            }
                        }
                    }
                }
                else
                {
                    NSXMLElement * imageElement = [self makePNGImageElementWithEmbeddedData:tiffImageData imageURLString:NULL];

                    NSString * xString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.x];
                    NSXMLNode * xAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                    xAttributeNode.name = @"x";
                    xAttributeNode.stringValue = xString;
                    [imageElement addAttribute:xAttributeNode];

                    NSString * yString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.y];
                    NSXMLNode * yAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                    yAttributeNode.name = @"y";
                    yAttributeNode.stringValue = yString;
                    [imageElement addAttribute:yAttributeNode];
                    
                    xmlString = imageElement.XMLString;
                    
                    pasteboardType = NSPasteboardTypeTIFF;
                }
            }
        }
        
        if (xmlString == nil)
        {
            // Try a PNG image
            //NSString * filepath = [[draggingPasteboard propertyListForType:NSFilenamesPboardType] lastObject];
            NSURL * fileURL = [NSURL URLFromPasteboard:draggingPasteboard];
            NSString * filename = fileURL.lastPathComponent;

            if (filename != nil) 
            {
                NSUInteger filenameLength = filename.length;
                
                BOOL isPNGFile = NO;
                
                NSRange suffixRange = [filename rangeOfString:@".png"];
                if (suffixRange.location == filenameLength - 4)
                {
                    isPNGFile = YES;
                }
                
                if (isPNGFile == YES)
                {
                    NSData * pngData = [[NSData alloc] initWithContentsOfURL:fileURL];

                    if (pngData != NULL)
                    {
                        NSString * imageFilePathURLString = [fileURL absoluteString];
                    
                        NSXMLElement * imageElement = [self makePNGImageElementWithEmbeddedData:pngData imageURLString:imageFilePathURLString];
                        
                        NSString * xString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.x];
                        NSXMLNode * xAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                        xAttributeNode.name = @"x";
                        xAttributeNode.stringValue = xString;
                        [imageElement addAttribute:xAttributeNode];

                        NSString * yString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.y];
                        NSXMLNode * yAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                        yAttributeNode.name = @"y";
                        yAttributeNode.stringValue = yString;
                        [imageElement addAttribute:yAttributeNode];

                        xmlString = [imageElement XMLString];
                        //pasteboardType = NSFilenamesPboardType;
                        pasteboardType = NSPasteboardTypeFileURL;
                    }
                }
            }
        }
        
        if (xmlString == nil) 
        {
            // Try a JPEG image
            //NSString * filepath = [[draggingPasteboard propertyListForType:NSFilenamesPboardType] lastObject];
            NSURL * fileURL = [NSURL URLFromPasteboard:draggingPasteboard];
            NSString * filename = fileURL.lastPathComponent;

            if (filename != nil) 
            {
                NSUInteger filenameLength = filename.length;
                
                BOOL isJpegFile = NO;
                
                NSRange suffixRange = [filename rangeOfString:@".jpg"];
                if (suffixRange.location == filenameLength - 4)
                {
                    isJpegFile = YES;
                }
                
                suffixRange = [filename rangeOfString:@".jpeg"];
                if (suffixRange.location == filenameLength - 5)
                {
                    isJpegFile = YES;
                }
                
                if (isJpegFile == YES)
                {
                    NSData * jpegData = [[NSData alloc] initWithContentsOfURL:fileURL];

                    if (jpegData != NULL)
                    {
                        NSXMLElement * imageElement = [self makeJPEGImageElementWithEmbeddedData:jpegData imageURLString:fileURL.absoluteString];

                        NSString * xString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.x];
                        NSXMLNode * xAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                        xAttributeNode.name = @"x";
                        xAttributeNode.stringValue = xString;
                        [imageElement addAttribute:xAttributeNode];

                        NSString * yString = [NSString stringWithFormat:@"%f", draggingLocationInWebView.y];
                        NSXMLNode * yAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                        yAttributeNode.name = @"y";
                        yAttributeNode.stringValue = yString;
                        [imageElement addAttribute:yAttributeNode];

                        xmlString = [imageElement XMLString];
                        //pasteboardType = NSFilenamesPboardType;
                        pasteboardType = NSPasteboardTypeFileURL;
                    }
                }
            }
        }
        
        if (xmlString == nil)
        {
            // Try a TrueType font
            //NSString * filepath = [[draggingPasteboard propertyListForType:NSFilenamesPboardType] lastObject];
            NSURL * fileURL = [NSURL URLFromPasteboard:draggingPasteboard];
            NSString * filename = fileURL.lastPathComponent;

            if (filename != nil) 
            {
                NSUInteger filenameLength = filename.length;
                
                BOOL isTrueTypeFontFile = NO;
                
                NSRange suffixRange = [filename rangeOfString:@".ttf"];
                if (suffixRange.location == filenameLength - 4)
                {
                    isTrueTypeFontFile = YES;
                }
                
                suffixRange = [filename rangeOfString:@".otf"];
                if (suffixRange.location == filenameLength - 4)
                {
                    isTrueTypeFontFile = YES;
                }
                
                if (isTrueTypeFontFile == YES)
                {
                    NSString * fontFamilyString = [filename substringToIndex:(filenameLength - 4)];
                                        
                    EmbeddedFontEncoder * embeddedFontEncoder = self.macSVGDocumentWindowController.embeddedFontEncoder;
 
                    NSURL * fontURL = fileURL;
                   
                    NSString * fontString = [embeddedFontEncoder 
                            encodeFontWithURL:fontURL 
                            fontFamily:fontFamilyString fontType:@"truetype"];
                            
                    xmlString = [NSString stringWithFormat:@"<style type='text/css'>%@</style>]",
                            fontString];
                            
                    //pasteboardType = NSFilenamesPboardType;
                    pasteboardType = NSPasteboardTypeFileURL;
                }
            }            
        }
        
        if (xmlString == nil) 
        {
            pasteboardType = NULL;
            //xmlString = @"Unknown data dragged";
        }

        if (pasteboardType != NULL)
        {
            // Create a temporary XML document with the dragged object and namespace declarations
            NSError * docError = NULL;

            NSString * headerString = [self svgHeaderString];

            NSString * footerString = @"</svg>";
            
            NSString * xmlDocString = [[NSString alloc] initWithFormat:@"%@%@%@", headerString, xmlString, footerString];
            
            NSXMLDocument * tempDocument = [[NSXMLDocument alloc] initWithXMLString:xmlDocString options:NSXMLNodePreserveCDATA error:&docError];
            
            if (docError == NULL)
            {
                NSXMLElement * rootElement = [tempDocument rootElement];
                
                NSMutableArray * newSourceNodes = [NSMutableArray array];
                
                NSArray * rootChildren = [rootElement.children copy];
                
                // retrieve the dragged nodes
                for (NSXMLElement * newNode in rootChildren)
                {
                    [newNode detach];
                    
                    if (newNode != NULL)
                    {
                        [self assignNewMacsvgidsForNode:newNode];
                        
                        [self assignElementIDIfUnassigned:newNode];
                                
                        // Finally, add it to the array of dragged items to insert
                        //sourceNodes = @[newNode];
                        [newSourceNodes addObject:newNode];
                    }
                }
                
                sourceNodes = newSourceNodes;
            }
            else
            {
                [self showErrorMessage:@"The drop operation failed" error:docError];
            }
        }
    }
    
    NSXMLElement * targetElement = (NSXMLElement *)targetNode;
    
    BOOL isMove = (draggingSource == xmlOutlineView) && (availableType != NULL);
    
    NSMutableArray<NSXMLElement *> * sourceElements = [NSMutableArray array];
    for (NSXMLNode * aNode in sourceNodes)
    {
        if (aNode.kind == NSXMLElementKind)
        {
            [sourceElements addObject:(NSXMLElement *)aNode];
        }
    }
    if (sourceElements.count == 0)
    {
        return NO;
    }
    
    NSError * error = nil;
    MacSVGEditCommandList * commands = nil;
    if (isMove == YES)
    {
        commands = [[MacSVGEditCommandList alloc] initWithMovedElements:sourceElements toParent:targetElement index:childIndex];
    }
    else
    {
        commands = [[MacSVGEditCommandList alloc] initWithNewElements:sourceElements parent:targetElement
                index:MIN(childIndex, targetElement.childCount) error:&error];
    }
    
    self.insertedXMLNodes = nil;
    [xmlOutlineView deselectAll:self];
    
    if (commands == nil || (commands.isEmpty == NO &&
            [self changeWithEditCommands:commands actionName:(isMove ? @"Move" : @"Add Element") gesture:nil error:&error] == NO))
    {
        NSLog(@"dropElementsToXmlDocument failed: %@", error);
        return NO;
    }
    
    if (isMove == NO)
    {
        // The document has copies of the new elements
        sourceElements = [self xmlElementsWithSameMacsvgids:sourceElements];
    }
    sourceNodes = sourceElements;
    self.insertedXMLNodes = [sourceElements mutableCopy];
    
    NSXMLElement * parentElement = targetElement;
    NSMutableArray * parentElementsArray = [NSMutableArray array];
    while (parentElement != NULL)
    {
        [parentElementsArray insertObject:parentElement atIndex:0];
        parentElement = (NSXMLElement *)parentElement.parent;
    }
    for (NSXMLElement * aElement in parentElementsArray)
    {
        [xmlOutlineView expandItem:aElement];
    }
    
    // Make sure the target is expanded
    [xmlOutlineView expandItem:targetNode expandChildren:YES];

    for (NSXMLNode * aNode in sourceNodes) 
    {
        //[xmlOutlineView expandItem:aNode expandChildren:YES];
        [xmlOutlineView expandItem:aNode.parent];
    }
    
    // Select target item
    //NSArray * newSelectedItems = @[targetNode];
    //[xmlOutlineView setSelectedItems:newSelectedItems];


    NSMutableIndexSet * proposedSelectionIndexes = [NSMutableIndexSet indexSet];
    for (NSXMLNode * aNode in sourceNodes)
    {
        NSInteger rowIndex = [xmlOutlineView rowForItem:aNode];
        [proposedSelectionIndexes addIndex:rowIndex];
        [xmlOutlineController addSelectionIndexesForChildNodes:aNode
                selectionIndexes:proposedSelectionIndexes];

    }
    [xmlOutlineView selectRowIndexes:proposedSelectionIndexes byExtendingSelection:YES];
        
    // Return YES to indicate we were successful with the drop. Otherwise, it would slide back the drag image.
    return YES;
}

// ================================================================

-(void)showErrorMessage:(NSString *)errorMessageString error:(NSError *)errorObject
{
    NSLog(@"%@ %@", errorMessageString, errorObject);

    NSMutableString * errorString = [errorObject.localizedDescription mutableCopy];
    
    NSDictionary * userInfo = errorObject.userInfo;
    if (userInfo != NULL)
    {
        if ([userInfo isKindOfClass:[NSDictionary class]] == YES)
        {
            NSError * underlyingError = [userInfo objectForKey:@"NSUnderlyingError"];
            
            if (underlyingError != NULL)
            {
                [errorString appendFormat:@"\n\n%@", underlyingError.localizedDescription];
                
                NSDictionary * underlyingUserInfo = underlyingError.userInfo;
                if ([underlyingUserInfo isKindOfClass:[NSDictionary class]] == YES)
                {
                    NSString * failingURLString = [underlyingUserInfo objectForKey:@"NSErrorFailingURLStringKey"];
                    if (failingURLString != NULL)
                    {
                        [errorString appendFormat:@"\n\nFailing URL: %@", failingURLString];
                    }
                }
            }
        }
    }
                                
    NSString * informativeText = [NSString stringWithFormat:@"Error: %@", errorString];

    NSAlert * errorAlert = [[NSAlert alloc] init];
    errorAlert.messageText = @"The file operation failed.";
    [errorAlert addButtonWithTitle:@"OK"];
    errorAlert.informativeText = informativeText;
        
    [errorAlert runModal];
}

// ================================================================

- (BOOL)insertElementToXmlDocument:(NSString *)xmlElementString 
        item:(id)item childIndex:(NSInteger)childIndex actionName:(NSString *)actionName
{
    NSString * xmlString = xmlElementString;
        
    XMLOutlineController * xmlOutlineController = self.macSVGDocumentWindowController.xmlOutlineController;
    XMLOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;

    NSArray * oldSelectedNodes = [xmlOutlineController selectedNodes];
 
    NSXMLElement * rootElement = [self.svgXmlDocument rootElement];

    NSXMLNode * targetNode = item;
    
    // A target of "nil" means we are on the main root tree
    if (targetNode == nil) 
	{
        targetNode = rootElement;
    }
    
    // Determine the parent to insert into and the child index to insert at.
    if (targetNode.kind != NSXMLElementKind)
   {
        // If our target is a leaf, and we are dropping on it
        if (childIndex == NSOutlineViewDropOnItemIndex) 
        {
            // If we are dropping on a leaf, we will have to turn it into a container node
            childIndex = 0;
        } 
        else 
        {
            // We will be dropping on the item's parent at the target index of this child, plus one
            NSXMLNode * oldTargetNode = targetNode;
            targetNode = targetNode.parent;
            childIndex = [targetNode.children indexOfObject:oldTargetNode] + 1;
        }
    } 
    else 
    {            
        if (childIndex == NSOutlineViewDropOnItemIndex) 
        {
            // Insert it at the start, if we were dropping on it
            childIndex = 0;
        }
    }
    
    // Create a temporary XML document with the dragged object and namespace declarations
    NSError * docError = NULL;

    NSString * headerString = [self svgHeaderString];

    NSString * footerString = @"</svg>";
    
    NSString * xmlDocString = [[NSString alloc] initWithFormat:@"%@%@%@", headerString, xmlString, footerString];
    
    NSXMLDocument * tempDocument = [[NSXMLDocument alloc] initWithXMLString:xmlDocString options:0 error:&docError];
    
    NSXMLElement * tempRootElement = [tempDocument rootElement];
    
    // retrieve the dragged nodes
    NSXMLElement * newNode = (id)[tempRootElement childAtIndex:0];
    if (newNode.kind != NSXMLElementKind)
    {
        NSLog(@"insertElementToXmlDocument failed: %@", docError);
        NSBeep();
        return NO;
    }

    [newNode detach];
    
    [self assignNewMacsvgidsForNode:newNode];
    
    [self assignElementIDIfUnassigned:newNode];

    NSDictionary * parentDictionary = [self validParentForNewElement:newNode];
    
    if (parentDictionary != NULL)
    {
        NSXMLElement * parentElement = parentDictionary[@"parentElement"];
        NSNumber * insertIndexNumber = parentDictionary[@"insertIndex"];
        NSUInteger insertIndex = insertIndexNumber.unsignedIntValue;

        NSError * error = nil;
        MacSVGEditCommandList * commands = [[MacSVGEditCommandList alloc] initWithNewElement:newNode
                parent:parentElement index:insertIndex error:&error];
        if (commands == nil || [self changeWithEditCommands:commands actionName:actionName gesture:nil error:&error] == NO)
        {
            NSLog(@"insertElementToXmlDocument failed: %@", error);
            NSBeep();
            return NO;
        }
    }
    
    // Make sure the target is expanded
    [xmlOutlineView expandItem:targetNode expandChildren:YES];
    
    // Reselect old items.
    [xmlOutlineView setSelectedItems:oldSelectedNodes];
    
    // Return YES to indicate we were successful with the insertion.
    return YES;
}

// ================================================================

// The copy is not in the document yet, so collect its ids in pendingIDsArray. Use the same array for all copies
// that are added together.
- (void)deepCopyElement:(NSXMLElement *)sourceElement 
        destinationElement:(NSXMLElement *)destinationElement
        pendingIDsArray:(NSMutableArray *)pendingIDsArray
{
    // copy attributes and child nodes
    
    BOOL keepExistingID = NO;

    NSString * uniqueID = @"id_error";

    NSString * tagName = [sourceElement.name copy];
    
    NSArray * attributes = sourceElement.attributes;
    for (NSXMLNode * attributeNode in attributes)
    {
        NSString * attributeName = attributeNode.name;

        BOOL copyAttribute = YES;
        
        if ([attributeName isEqualToString:@"id"] == YES)
        {
            NSXMLElement * rootElement = [self.svgXmlDocument rootElement];
    
            BOOL idConflictFound = NO;
            
            NSString * elementIdString = attributeNode.stringValue;
            NSString * xpathQuery = [[NSString alloc] initWithFormat:@".//*[@id=\"%@\"]", elementIdString];
            
            NSError * error = NULL;
            NSArray * foundNodes = [rootElement nodesForXPath:xpathQuery error:&error];
            
            if (foundNodes != NULL)
            {
                if (foundNodes.count > 0)
                {
                    idConflictFound = YES;  // elementIdString is not unique
                }
            }

            if ([pendingIDsArray containsObject:elementIdString] == YES)
            {
                idConflictFound = YES;
            }

            if (idConflictFound == YES)
            {
                copyAttribute = NO;
            }
            else
            {
                keepExistingID = YES;
                uniqueID = elementIdString;
            }
        }
        
        if ([attributeName isEqualToString:@"macsvgid"] == YES)
        {
            copyAttribute = NO;
        }
        
        if (copyAttribute == YES)
        {
            NSString * attributeValue = attributeNode.stringValue;
            NSXMLNode * newAttribute = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            newAttribute.name = attributeName;
            newAttribute.stringValue = attributeValue;
            [destinationElement addAttribute:newAttribute];
        }
    }
    
    [self assignNewMacsvgidsForNode:destinationElement];
    
    if (keepExistingID == NO)
    {
        uniqueID = [self uniqueIDForElementTagName:tagName pendingIDs:pendingIDsArray];
    }
    [pendingIDsArray addObject:uniqueID];
    
    NSXMLNode * idAttributeNode = [destinationElement attributeForName:@"id"];
    if (idAttributeNode == NULL)
    {
        NSXMLNode * idAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
        idAttributeNode.name = @"id";
        idAttributeNode.stringValue = uniqueID;
        [destinationElement addAttribute:idAttributeNode];
    }
    else
    {
        idAttributeNode.stringValue = uniqueID;
    }
    
    NSArray * children = sourceElement.children;
    
    for (NSXMLNode * childNode in children)
    {
        NSXMLNodeKind childKind = childNode.kind;
        
        if (childKind == NSXMLAttributeKind) 
        {
            NSString * attributeName = childNode.name;
            #pragma unused(attributeName)
        }
        else if (childKind == NSXMLElementKind) 
        {
            NSXMLElement * childElement = (id)childNode;
            NSString * childTagName = [childElement.name copy];
            NSXMLElement * newElement = [[NSXMLElement alloc] initWithName:childTagName];
            
            [destinationElement addChild:newElement];
            
            [self deepCopyElement:childElement destinationElement:newElement pendingIDsArray:pendingIDsArray];  // recursive copy
        }
        else if (childKind == NSXMLTextKind)
        {
            NSString * nodeString = [childNode.stringValue copy];
            NSXMLNode * newTextNode = [[NSXMLNode alloc] initWithKind:NSXMLTextKind];
            newTextNode.stringValue = nodeString;
            [destinationElement addChild:newTextNode];
            
            [destinationElement normalizeAdjacentTextNodesPreservingCDATA:YES];
        }
        else if (childKind == NSXMLCommentKind)
        {
            NSString * nodeString = [childNode.stringValue copy];
            NSXMLNode * newCommentNode = [[NSXMLNode alloc] initWithKind:NSXMLCommentKind];
            newCommentNode.stringValue = nodeString;
            [destinationElement addChild:newCommentNode];
            
            [destinationElement normalizeAdjacentTextNodesPreservingCDATA:YES];
        }
        else
        {
            // other kinds not copied for now
        }
    }
}

// ================================================================

// Edit commands add copies of new elements. This finds the copies in the document.
- (NSMutableArray<NSXMLElement *> *)xmlElementsWithSameMacsvgids:(NSArray<NSXMLElement *> *)elements
{
    NSMutableArray<NSString *> * macsvgids = [NSMutableArray array];
    for (NSXMLElement * element in elements)
    {
        [macsvgids addObject:[element attributeForName:@"macsvgid"].stringValue ?: @""];
    }
    
    NSDictionary<NSString *, NSXMLElement *> * found = [self.svgXmlDocument elementsWithMacsvgids:[NSSet setWithArray:macsvgids]];
    
    NSMutableArray<NSXMLElement *> * result = [NSMutableArray array];
    for (NSString * macsvgid in macsvgids)
    {
        if (found[macsvgid] != nil)
        {
            [result addObject:found[macsvgid]];
        }
    }
    return result;
}

// ================================================================

- (BOOL)duplicateElement:(NSXMLElement *)sourceXMLElement 
{
    BOOL result = NO;
    
    XMLOutlineController * xmlOutlineController = self.macSVGDocumentWindowController.xmlOutlineController;
    XMLOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;

    NSXMLElement * rootElement = [self.svgXmlDocument rootElement];
    
    NSUInteger childIndex = 0;
    
    // Determine the parent to insert into and the child index to insert at.
    if (sourceXMLElement.kind == NSXMLElementKind)
    {
        NSXMLElement * targetNode = (id)sourceXMLElement.parent;
        if (targetNode == NULL)
        {
            targetNode = rootElement;
        }

        childIndex = sourceXMLElement.index + 1;
        
        NSString * tagName = [sourceXMLElement.name copy];
        
        NSXMLElement * copiedElement = [[NSXMLElement alloc] initWithName:tagName];
        
        NSMutableArray * pendingIDs = [NSMutableArray array];
        [self deepCopyElement:sourceXMLElement destinationElement:copiedElement pendingIDsArray:pendingIDs];

        NSError * error = nil;
        MacSVGEditCommandList * commands = nil;
        if (targetNode.kind == NSXMLElementKind)    // not for the root element
        {
            commands = [[MacSVGEditCommandList alloc] initWithNewElement:copiedElement
                    parent:targetNode index:childIndex error:&error];
        }
        if (commands == nil || [self changeWithEditCommands:commands actionName:@"Duplicate" gesture:nil error:&error] == NO)
        {
            NSLog(@"duplicateElement failed: %@", error);
            NSBeep();
            return NO;
        }
        
        // The document has a copy of the new element
        NSXMLElement * newNode = [self xmlElementForMacsvgid:[copiedElement attributeForName:@"macsvgid"].stringValue];

        // Return YES to indicate we were successful with the insertion.
        result = YES;

        [self.macSVGDocumentWindowController performWhenPageIsLoaded:^{
            // Make sure the target is expanded

            [xmlOutlineView expandItem:targetNode expandChildren:NO];
            
            [xmlOutlineView deselectAll:self];
            
            // Select new duplicated items.
            [self.macSVGDocumentWindowController.xmlOutlineController.xmlOutlineView expandItem:newNode];
            
            NSMutableArray * duplicatedItemsArray = [NSMutableArray array];
            
            [duplicatedItemsArray addObject:newNode];
            
            [self buildChildElementsArray:duplicatedItemsArray parentNode:newNode];

            [self.macSVGDocumentWindowController.svgXMLDOMSelectionManager
                        setSelectedXMLElements:duplicatedItemsArray];
            
            [self.macSVGDocumentWindowController updateXMLOutlineViewSelections];
        }];
    }
    
    return result;
}


- (void)buildChildElementsArray:(NSMutableArray *)elementsArray parentNode:(NSXMLElement *)parentElement
{
    NSArray * childNodes = parentElement.children;
    
    for (NSXMLNode * aChildNode in childNodes)
    {
        [elementsArray addObject:aChildNode];
        
        [self buildChildElementsArray:elementsArray parentNode:(NSXMLElement *)aChildNode];  // recursive call
    }
}

//==================================================================================
//	elementsWithAttribute:
//==================================================================================

- (NSMutableDictionary *)elementsWithAttribute:(NSString *)attributeName
{
    NSMutableDictionary * resultDictionary = [NSMutableDictionary dictionary];

    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    SVGDTDData * svgDtdData = macSVGAppDelegate.svgDtdData;
    
    NSDictionary * elementsDictionary = svgDtdData.elementsDictionary;
    
    NSArray * allKeys = elementsDictionary.allKeys;
    
    for (NSString * elementKey in allKeys)
    {
        NSDictionary * aElementDictionary = elementsDictionary[elementKey];
        
        NSDictionary * attributesDictionary = aElementDictionary[@"attributes"];
        
        NSDictionary * aAttributeDictionary = attributesDictionary[attributeName];
        
        if (aAttributeDictionary != NULL)
        {
            resultDictionary[elementKey] = attributeName;
        }
    }

    return resultDictionary;
}

// ================================================================

- (void)beginPluginEditorToolMode
{
    [self.macSVGDocumentWindowController beginPluginEditorToolMode];
}

// ================================================================

// called by the Transform Attribute Editor plugin when its transform mode changes
- (void)transformToolModeDidChange:(NSNumber *)transformMode
{
    [self.macSVGDocumentWindowController updateTransformToolButtonForMode:transformMode.integerValue];
}

// ================================================================

- (void)updateSelections
{
    [self.macSVGDocumentWindowController updateSelections];
}

// ================================================================

- (NSPrintOperation *)printOperationWithSettings:(NSDictionary *)printSettings error:(NSError **)outError
{
    // the document's own print info holds the settings chosen in Page Setup
    NSPrintInfo *pi = self.printInfo;

    SVGWebView * svgWebView = self.macSVGDocumentWindowController.svgWebKitController.svgWebView;
    
    CGFloat zoomFactor = svgWebView.zoomFactor;
    CGFloat printScale = (72.0 / 96.0) / ((zoomFactor > 0) ? zoomFactor : 1);
    NSSize viewSize = svgWebView.bounds.size;

    MacSVGPrintView * printView = [[MacSVGPrintView alloc] initWithFrame:
            NSMakeRect(0, 0, viewSize.width * printScale, viewSize.height * printScale)];
    printView.svgWebView = svgWebView;
    printView.printScale = printScale;

    return [NSPrintOperation printOperationWithView:printView printInfo:pi];
}

@end
