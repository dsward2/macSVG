//
//  MacSVGDocument.h
//  macSVG
//
//  Created by Douglas Ward on 7/29/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>

@class SimpleTreeNode;
@class MacSVGDocumentWindowController;
@class MacSVGPluginCallbacks;
@class MacSVGEditCommandList;

@interface MacSVGDocument : NSDocument
{
}

@property(strong) MacSVGDocumentWindowController * macSVGDocumentWindowController;
@property(strong) NSXMLDocument * svgXmlDocument;
@property(strong) MacSVGPluginCallbacks * macSVGPluginCallbacks;
@property(strong) id svgLoadFinishedObserver;

@property(strong) NSString * storageKind;
@property(strong) NSDictionary * networkConnectionDictionary;

@property(strong) NSString * fileNameExtension;

@property(strong) NSMutableArray * insertedXMLNodes;

//- (void)createEmptySvgXmlDocument;

- (NSXMLElement *)xmlElementForMacsvgid:(NSString *)macsvgid;

- (void) addElement:(NSXMLElement *)aElement insertAtMacsvgid:(NSString *)macsvgid;
- (void) deleteElementForMacsvgid:(NSString *)aMacsvgid;

- (void) setAttributesForXMLElement:(NSMutableDictionary *)attributesDictionary;
- (void) setAttributes:(NSMutableDictionary *)newAttributesDictionary forElement:(NSXMLElement *)aElement;

- (NSInteger)countAllXMLElements;

- (void) updateXMLTextContent:(NSString *)textContent macsvgid:(NSString *)macsvgid;

-(void)assignMacsvgidsForNode:(NSXMLNode *)aNode;
-(void) assignNewMacsvgidsForNode:(NSXMLNode *)aNode;
- (void)removeDuplicateNamespaceAttributesAtElement:(NSXMLElement *)aElement;

- (NSXMLElement *) createElement:(NSString *)tagName atPoint:(NSPoint)aPoint;

- (void) pushUndoRedoDocumentChanges;

// Applies the commands completely or not at all, and updates the canvas, the outline and the other parts of
// the window. Returns the commands that change the document back, or nil and the reason.
// It does not register Undo, mark the document as edited, or end the use of a drawing tool: the caller does.
- (MacSVGEditCommandList *)applyEditCommands:(MacSVGEditCommandList *)commands error:(NSError **)error;

- (NSString *) downloadSVGFromURL:(NSString *)svgURLString;

- (BOOL) dropElementsToXmlDocument:(id <NSDraggingInfo>)info 
        item:(id)item childIndex:(NSInteger)childIndex caller:(id)caller;
        
// the <image> that a <use> element shows, or nil
- (NSXMLElement *)imageElementShownByUseElement:(NSXMLElement *)useElement;

- (NSString *) xmlStringForEmbeddedImageData:(NSData *)originalImageData outputFormat:(NSString *)outputFormat jpegCompressionNumber:(NSNumber *)jpegCompressionNumber;

- (NSMutableDictionary *) elementsWithAttribute:(NSString *)attributeName;

- (BOOL) insertElementToXmlDocument:(NSString *)xmlElementString 
        item:(id)item childIndex:(NSInteger)childIndex;
        
- (BOOL) duplicateElement:(NSXMLElement *)sourceXMLElement;

@property (readonly, copy) NSString *svgHeaderString;
- (NSString *) filteredSvgXmlDocumentStringWithOptions:(NSUInteger)xmlOptions;


- (void)transformToolModeDidChange:(NSNumber *)transformMode;
- (void) beginPluginEditorToolMode;  // should be called when a plugin needs mouse control

- (void) updateSelections;

- (void) assignElementIDIfUnassigned:(NSXMLNode *)aNode;
- (NSString *)uniqueIDForElementTagName:(NSString *)elementTagName pendingIDs:(NSArray *)pendingIDs;
@property (readonly, copy) NSString *newMacsvgid;

- (id) macSVGPluginCallbacks;

- (void)deepCopyElement:(NSXMLElement *)sourceElement 
        destinationElement:(NSXMLElement *)destinationElement
        pendingIDsArray:(NSMutableArray *)pendingIDsArray;

- (NSDictionary *)validParentForNewElement:(NSXMLElement *)newElement;

- (NSMutableString *)allocFloatString:(float)aFloat;

- (void)saveDocument:(id)sender;
- (void)saveDocumentAs:(id)sender;


@end
