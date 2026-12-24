//
//  MacSVGDocument.m
//  macSVG
//
//  Created by Douglas Ward on 7/29/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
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
#import "macSVG-Swift.h"

@interface MacSVGDocument ()

@property(strong) MacSVGEditUndoStep * lastUndoStep;
@property(strong) id gestureOfLastUndoStep;     // nil if nothing more can be added to that step

@end

@implementation MacSVGDocument

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    if (self.svgLoadFinishedObserver != NULL)
    {
        NSNotificationCenter * notificationCenter = [NSNotificationCenter defaultCenter];
        [notificationCenter removeObserver:self.svgLoadFinishedObserver];
        self.svgLoadFinishedObserver = NULL;
    }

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
    
    [self.macSVGDocumentWindowController reloadAllViews];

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
//	deleteElementForMacsvgid:
//==================================================================================

- (void)deleteElementForMacsvgid:(NSString *)aMacsvgid
{
    NSXMLElement * elementForDeletion = [self xmlElementForMacsvgid:aMacsvgid];
    
    if (elementForDeletion != NULL)
    {
        NSXMLNode * parentNode = elementForDeletion.parent;
        
        NSXMLElement * parentElement = (NSXMLElement *)parentNode;
        
        NSUInteger childCount = parentNode.childCount;
        
        for (NSUInteger i = 0; i < childCount; i++)
        {
            NSXMLNode * aNode = [parentNode childAtIndex:i];
            
            if (aNode == elementForDeletion)
            {
                [parentElement removeChildAtIndex:i];
                break;
            }
        }        
    }        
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

//==================================================================================
//	addElement:insertAtMacsvgid:
//==================================================================================

- (void) addElement:(NSXMLElement *)aElement insertAtMacsvgid:(NSString *)macsvgid
{
    // aElement is a prototype element

    if (macsvgid != NULL)
    {
        NSXMLElement * insertTargetElement = [self xmlElementForMacsvgid:macsvgid];
        
        if (insertTargetElement != NULL)
        {
            // assign fresh 'id' and 'macsvgid' attributes
            NSString * elementTagName = aElement.name;

            [self assignNewMacsvgidsForNode:aElement];
            
            NSString * newIDAttribute = [self uniqueIDForElementTagName:elementTagName pendingIDs:NULL];
            NSXMLNode * idAttributeNode = [aElement attributeForName:@"id"];
            idAttributeNode.stringValue = newIDAttribute;
                    
            [insertTargetElement addChild:aElement];
        
            //[aElement setAttributesWithDictionary:attributesDictionary];
            [self.macSVGDocumentWindowController reloadAttributesTableData];
       }
    }
}

// ================================================================

-(void) setAttributesForXMLElement:(NSMutableDictionary *)attributesDictionary
{
    NSString * macsvgid = attributesDictionary[@"macsvgid"];
    
    if (macsvgid != NULL)
    {
        NSXMLElement * aElement = [self xmlElementForMacsvgid:macsvgid];
        
        if (aElement != NULL)
        {
            NSString * xmlnsAttributeString = attributesDictionary[@"xmlns"];
            if (xmlnsAttributeString != NULL)
            {
                //NSLog(@"MacSVGDocument - setAttributesForXMLElement - found nsxlm attribute");
                [attributesDictionary removeObjectForKey:@"xmlns"];
            }

            [aElement setAttributesWithDictionary:attributesDictionary];
       }
    }
}

// ================================================================

- (void)setAttributes:(NSMutableDictionary *)newAttributesDictionary forElement:(NSXMLElement *)aElement
{
    NSString * xmlnsAttributeString = newAttributesDictionary[@"xmlns"];
    if (xmlnsAttributeString != NULL)
    {
        //NSLog(@"MacSVGDocument - setAttributes:forElement: - found nsxlm attribute");
        [newAttributesDictionary removeObjectForKey:@"xmlns"];
    }

    // preserve existing macsvgid
    NSXMLNode * macsvgidNode = [aElement attributeForName:@"macsvgid"];
    if (macsvgidNode != NULL)
    {
        NSString * macsvgid = macsvgidNode.stringValue;
        newAttributesDictionary[@"macsvgid"] = macsvgid;
    }
    else
    {
        NSString * macsvgid = [self newMacsvgid];
        newAttributesDictionary[@"macsvgid"] = macsvgid;
    }
    
    [aElement setAttributesWithDictionary:newAttributesDictionary]; // crashes animations sometimes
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
height=\"744px\" viewBox=\"0 0 640 744\" preserveAspectRatio=\"xMidYMid meet\"\n\
style=\"zoom: 1;\">";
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
    
    xmlDoc = [[NSXMLDocument alloc] initWithXMLString:xmlString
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
    
    [self assignMacsvgidsForNode:rootElement];
	
	return xmlDoc;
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
    NSXMLDocument * tempXMLDocument = [[NSXMLDocument alloc] initWithData:originalXmlData
            options:NSXMLNodePreserveCDATA | NSXMLNodePreserveWhitespace error:&xmlError];
    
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
        
        [networkConnectionManager saveDocument:self
                networkConnectionDictionary:self.networkConnectionDictionary];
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
        NSXMLDocument * document = [[NSXMLDocument alloc] initWithData:data options:options error:NULL];
        
        if (document.rootElement != nil)
        {
            [self restoreTextWhitespaceInDocument:document data:data options:options];
            return document;
        }
    }
    
    return [[NSXMLDocument alloc] initWithData:data options:NSXMLDocumentTidyXML error:error];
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
    
    NSXMLDocument * preserved = [[NSXMLDocument alloc] initWithData:data
            options:options | NSXMLNodePreserveWhitespace error:NULL];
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
//	createElement:atPoint:
//==================================================================================

- (NSXMLElement *) createElement:(NSString *)tagName atPoint:(NSPoint)aPoint
{
    return [self createElement:tagName atPoint:aPoint gesture:nil];
}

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
//	updateXMLTextContent:macsvgid:
//==================================================================================

- (void) updateXMLTextContent:(NSString *)textContent macsvgid:(NSString *)macsvgid
{
    NSXMLElement * xmlElement = [self xmlElementForMacsvgid:macsvgid];
    
    if (xmlElement != NULL)
    {
        NSMutableArray * holdChildNodes = [NSMutableArray array];
        
        NSArray * children = xmlElement.children;
        
        for (NSXMLNode * aChildNode in children)
        {
            [aChildNode detach];
            
            if (aChildNode.kind != NSXMLTextKind)
            {
                [holdChildNodes addObject:aChildNode];  // preserve child for restoration
            }
        }
    
        xmlElement.stringValue = textContent;    // removes existing child nodes
        
        for (NSXMLNode * aChildNode in holdChildNodes)
        {
            [xmlElement addChild:aChildNode];       // restore child nodes
        }
        
        [xmlElement normalizeAdjacentTextNodesPreservingCDATA:YES];
    }
    
    [self.macSVGDocumentWindowController reloadData];
}

//==================================================================================
//	snapshotForUndo
//==================================================================================

- (MacSVGUndoSnapshot *)snapshotForUndo
{
    // Undo parses the text of the document again, which fails if a namespace is declared twice
    [self removeDuplicateNamespaceAttributesAtElement:[self.svgXmlDocument rootElement]];

    return [[MacSVGUndoSnapshot alloc] initWithDocument:self.svgXmlDocument];
}

//==================================================================================
//	undoRedoDocumentChanges:
//==================================================================================

- (void)undoRedoDocumentChanges:(MacSVGUndoSnapshot *)snapshot
{
    [self.macSVGDocumentWindowController beginArrowToolMode];

    self.gestureOfLastUndoStep = nil;

    NSMutableArray * expandedItemsArray = [NSMutableArray array];

    XMLOutlineController * xmlOutlineController = self.macSVGDocumentWindowController.xmlOutlineController;
    XMLOutlineView * xmlOutlineView = xmlOutlineController.xmlOutlineView;
    
    NSInteger numberOfRows = xmlOutlineView.numberOfRows;
    for (NSInteger i = 0; i < numberOfRows; i++)
    {
        NSXMLNode * xmlNode = [xmlOutlineView itemAtRow:i];
        
        if (xmlNode.kind == NSXMLElementKind && [xmlOutlineView isItemExpanded:xmlNode])
        {
            NSString * macsvgid = [(NSXMLElement *)xmlNode attributeForName:@"macsvgid"].stringValue;
            
            if (macsvgid != nil)
            {
                [expandedItemsArray addObject:macsvgid];
            }
        }
    }

    MacSVGUndoSnapshot * existingSnapshot = [self snapshotForUndo];
    NS_VALID_UNTIL_END_OF_SCOPE NSXMLElement * existingRootElement = self.svgXmlDocument.rootElement;   // the outline still shows it
    
    if ([snapshot restoreDocument:self.svgXmlDocument error:NULL] == NO)
    {
        NSBeep();
        return;
    }
    
    [[(self.macSVGDocumentWindowController).window.undoManager prepareWithInvocationTarget:self]
            undoRedoDocumentChanges:existingSnapshot];

    // The attributes table still has the element from before. Changes made to that one would be lost.
    XMLAttributesTableController * attributesTableController = self.macSVGDocumentWindowController.xmlAttributesTableController;
    NSString * attributeName = [attributesTableController selectedAttributeName];
    NSString * macsvgidInTable = [attributesTableController.xmlElementForAttributesTable attributeForName:@"macsvgid"].stringValue;
    NSXMLElement * elementForTable = (macsvgidInTable != nil) ? [self xmlElementForMacsvgid:macsvgidInTable] : nil;
    if (elementForTable != nil)
    {
        [attributesTableController setXmlElementForAttributesTable:elementForTable];
        [attributesTableController selectAttributeWithName:attributeName];
    }
    else
    {
        [attributesTableController unsetXmlElementForAttributesTable];
    }

    [self.macSVGDocumentWindowController reloadAllViews];
    
    for (NSString * macsvgid in expandedItemsArray)
    {
        NSXMLElement * xmlElement = [self xmlElementForMacsvgid:macsvgid];
        
        if (xmlElement != NULL)
        {
            [xmlOutlineView expandItem:xmlElement];
        }
    }
}

//==================================================================================
//	applyEditCommands:error:
//==================================================================================

- (MacSVGEditCommandList *)applyEditCommands:(MacSVGEditCommandList *)commands error:(NSError **)error
{
    MacSVGEditCommandList * inverse = [commands applyToXMLDocument:self.svgXmlDocument error:error];
    if (inverse != nil)
    {
        [self.macSVGDocumentWindowController showChangesByEditCommands:commands];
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
    
    if (gesture != nil && gesture == self.gestureOfLastUndoStep)
    {
        [self.lastUndoStep addInverse:inverse];
        return YES;
    }
    
    MacSVGEditUndoStep * step = [[MacSVGEditUndoStep alloc] initWithInverse:inverse];
    NSUndoManager * undoManager = self.macSVGDocumentWindowController.window.undoManager;
    
    [[undoManager prepareWithInvocationTarget:self] undoEditStep:step];     // also marks the document as edited
    [undoManager setActionName:actionName];
    
    self.lastUndoStep = step;
    self.gestureOfLastUndoStep = gesture;
    return YES;
}

//==================================================================================
//	saving during a drag
//==================================================================================

// After saving, the rest of a drag is a new Undo step, so that Undo can go back to the saved document
- (void)updateChangeCount:(NSDocumentChangeType)change
{
    [super updateChangeCount:change];
    if (change == NSChangeCleared)
    {
        self.gestureOfLastUndoStep = nil;
    }
}

- (void)updateChangeCountWithToken:(id)changeCountToken forSaveOperation:(NSSaveOperationType)saveOperation
{
    [super updateChangeCountWithToken:changeCountToken forSaveOperation:saveOperation];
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
    [self.macSVGDocumentWindowController beginArrowToolMode];
    self.gestureOfLastUndoStep = nil;
    
    NSError * error = nil;
    MacSVGEditCommandList * inverse = [self applyEditCommands:step.inverse error:&error];
    if (inverse == nil)
    {
        NSLog(@"MacSVGDocument undoEditStep: %@", error);
        NSBeep();
        return;
    }
    MacSVGEditUndoStep * oppositeStep = [[MacSVGEditUndoStep alloc] initWithInverse:inverse];
    [[self.macSVGDocumentWindowController.window.undoManager prepareWithInvocationTarget:self] undoEditStep:oppositeStep];
}

//==================================================================================
//	pushUndoRedoDocumentChanges
//==================================================================================

- (void)pushUndoRedoDocumentChanges
{
    self.gestureOfLastUndoStep = nil;

    [[(self.macSVGDocumentWindowController).window.undoManager prepareWithInvocationTarget:self]
            undoRedoDocumentChanges:[self snapshotForUndo]];
    
    [self updateChangeCount:NSChangeDone];
}

//==================================================================================
//	close
//==================================================================================

-(void)close
{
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

        imageElement = [[NSXMLElement alloc] initWithXMLString:imageXmlString error:&xmlError];
        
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

        imageElement = [[NSXMLElement alloc] initWithXMLString:imageXmlString error:&xmlError];
        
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

        imageElement = [[NSXMLElement alloc] initWithXMLString:imageXmlString error:&xmlError];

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
    
    NSInteger targetChildCount = targetElement.childCount;
    
    NSXMLNode * destinationNode = NULL;

    // insert before the first node at or after childIndex which is not being moved
    for (NSInteger i = childIndex; i < targetChildCount; i++)
    {
        NSXMLNode * childNode = [targetElement childAtIndex:i];
        
        if ([sourceNodes indexOfObjectIdenticalTo:childNode] == NSNotFound)
        {
            destinationNode = childNode;
            break;
        }
    }

    // remove nodes from DOM, unless it is a child of another moved node
    for (NSXMLNode * aNode in sourceNodes) 
    {
        NSXMLNodeKind nodeKind = aNode.kind;

        if (nodeKind == NSXMLElementKind)
        {
            NSXMLNode * parentNode = aNode.parent;
            
            NSUInteger parentIndexInSourceNodes = [sourceNodes indexOfObject:parentNode];
            if (parentIndexInSourceNodes == NSNotFound)
            {
                // Remove the node from its old location
                [aNode detach];
            }
        }
    }

    // insert paste nodes to new destination

    NSInteger destinationIndex = targetChildCount - 1;
    
    if (destinationIndex < 0)
    {
        destinationIndex = 0;
    }
    
    if (destinationNode != NULL)
    {
        destinationIndex = destinationNode.index;
    }
    else
    {
        if (childIndex == targetChildCount)
        {
            destinationIndex = targetChildCount;    // TEST 20160730
        }
    }
    
    self.insertedXMLNodes = [NSMutableArray array];
    
    for (NSXMLNode * aNode in sourceNodes) 
    {
        NSXMLNodeKind nodeKind = aNode.kind;

        if (nodeKind == NSXMLElementKind)
        {
            [aNode detach];
            
            NSInteger targetChildCount2 = targetElement.childCount;
            if (destinationIndex > targetChildCount2)
            {
                destinationIndex = targetChildCount2;
            }
        
            [targetElement insertChild:aNode atIndex:destinationIndex];
            
            [self.insertedXMLNodes addObject:aNode];
            
            destinationIndex++;
        }
    }

    [xmlOutlineView deselectAll:self];
    
    [self.macSVGDocumentWindowController reloadAllViews];
    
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
        item:(id)item childIndex:(NSInteger)childIndex 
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

    [newNode detach];
    
    [self assignNewMacsvgidsForNode:newNode];
    
    [self assignElementIDIfUnassigned:newNode];

    NSDictionary * parentDictionary = [self validParentForNewElement:newNode];
    
    if (parentDictionary != NULL)
    {
        NSXMLElement * parentElement = parentDictionary[@"parentElement"];
        NSNumber * insertIndexNumber = parentDictionary[@"insertIndex"];
        NSUInteger insertIndex = insertIndexNumber.unsignedIntValue;

        [parentElement insertChild:newNode atIndex:insertIndex];
    }

    [self.macSVGDocumentWindowController reloadAllViews];
    
    // Make sure the target is expanded
    [xmlOutlineView expandItem:targetNode expandChildren:YES];
    
    // Reselect old items.
    [xmlOutlineView setSelectedItems:oldSelectedNodes];
    
    // Return YES to indicate we were successful with the insertion.
    return YES;
}

// ================================================================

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
        uniqueID = [self uniqueIDForElementTagName:tagName pendingIDs:NULL];
    }
    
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
    
    NSMutableArray * pendingIDs = [NSMutableArray array];
    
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
            
            NSString * childUniqueID = [self uniqueIDForElementTagName:childTagName pendingIDs:pendingIDsArray];
            [pendingIDsArray addObject:childUniqueID];
                
            NSXMLNode * childIdAttributeNode = [destinationElement attributeForName:@"id"];
            if (childIdAttributeNode == NULL)
            {
                NSXMLNode * childIdAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                childIdAttributeNode.name = @"id";
                childIdAttributeNode.stringValue = uniqueID;
                [destinationElement addAttribute:childIdAttributeNode];
            }
            else
            {
                childIdAttributeNode.stringValue = uniqueID;
            }

            [destinationElement addChild:newElement];
            
            [self deepCopyElement:childElement destinationElement:newElement pendingIDsArray:pendingIDs];  // recursive copy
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

        NSUInteger indexOfSourceElement = [targetNode.children indexOfObject:sourceXMLElement];

        if (indexOfSourceElement == NSNotFound) 
        {
            childIndex = targetNode.children.count;
        }
        else
        {
            childIndex = indexOfSourceElement + 1;
        }
        
        NSString * tagName = [sourceXMLElement.name copy];
        
        NSXMLElement * newNode = [[NSXMLElement alloc] initWithName:tagName];
        
        NSMutableArray * pendingIDs = [NSMutableArray array];
        [self deepCopyElement:sourceXMLElement destinationElement:newNode pendingIDsArray:pendingIDs];

        NSXMLElement * parentElement = (NSXMLElement *)sourceXMLElement.parent;
        NSInteger sourceIndex = sourceXMLElement.index;
        [parentElement insertChild:newNode atIndex:(sourceIndex + 1)];

        // Return YES to indicate we were successful with the insertion.
        result = YES;

        NSNotificationCenter * notificationCenter = [NSNotificationCenter defaultCenter];
        NSOperationQueue *mainQueue = [NSOperationQueue mainQueue];

        [self.macSVGDocumentWindowController reloadAllViews];

        self.svgLoadFinishedObserver = [notificationCenter addObserverForName:@"SVGWebViewMainFrameDidFinishLoad" object:nil
                queue:mainQueue usingBlock:^(NSNotification *note)
        {
            NSNotificationCenter * notificationCenter2 = [NSNotificationCenter defaultCenter];
            [notificationCenter2 removeObserver:self.svgLoadFinishedObserver];
            self.svgLoadFinishedObserver = NULL;
            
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
    
    return [NSPrintOperation printOperationWithView:(NSView *)svgWebView printInfo:pi];
}

@end
