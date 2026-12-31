//
//  MacSVGDocument.h
//  macSVG
//
//  Created by Douglas Ward on 7/29/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>

@class MacSVGContentPermission;
@class SimpleTreeNode;
@class MacSVGDocumentWindowController;
@class WebFrame;
@class MacSVGPluginCallbacks;
@class MacSVGEditCommandList;
@class MacSVGEditUndoStep;
@class MacSVGSharedUndo;
@class MacSVGDocumentSize;

@interface MacSVGDocument : NSDocument
{
}

@property(strong) MacSVGDocumentWindowController * macSVGDocumentWindowController;
@property(readonly, strong) MacSVGDocumentSize * documentSize;      // for the title of the window
@property(strong) NSXMLDocument * svgXmlDocument;
@property(strong) MacSVGPluginCallbacks * macSVGPluginCallbacks;

@property(strong) NSString * storageKind;
@property(strong) NSDictionary * networkConnectionDictionary;

@property(strong) NSString * fileNameExtension;

@property(strong) NSMutableArray * insertedXMLNodes;

//- (void)createEmptySvgXmlDocument;

- (NSXMLElement *)xmlElementForMacsvgid:(NSString *)macsvgid;



- (NSInteger)countAllXMLElements;

-(void)assignMacsvgidsForNode:(NSXMLNode *)aNode;
-(void) assignNewMacsvgidsForNode:(NSXMLNode *)aNode;
- (void)removeDuplicateNamespaceAttributesAtElement:(NSXMLElement *)aElement;

- (NSXMLElement *) createElement:(NSString *)tagName atPoint:(NSPoint)aPoint gesture:(id)gesture;    // with Undo, see changeWithEditCommands:actionName:gesture:error:


// Applies the commands completely or not at all, and updates the canvas, the outline and the other parts of
// the window. Returns the commands that change the document back, or nil and the reason.
// It does not register Undo or mark the document as edited. For edits, use the method below.
- (MacSVGEditCommandList *)applyEditCommands:(MacSVGEditCommandList *)commands error:(NSError **)error;

// Applies the commands as an edit that the user can undo. Returns NO and the reason if that is not possible.
// For a drag or a slider, pass the same object in "gesture" with each change, and a new one for the next drag.
// Then all its changes are one Undo step. Otherwise pass nil: then the changes of one event are one step.
- (BOOL)changeWithEditCommands:(MacSVGEditCommandList *)commands actionName:(NSString *)actionName
        gesture:(id)gesture error:(NSError **)error;
// If the canvas shows a change that was refused
- (void)showUnchangedElementsOf:(MacSVGEditCommandList *)commands;
// For a change that applyEditCommands:error: made: inverse is what it returned
- (void)addUndoStepWithInverse:(MacSVGEditCommandList *)inverse actionName:(NSString *)actionName;
@property(readonly, strong) MacSVGEditUndoStep * lastUndoStep;
- (void)didNotUndo:(NSArray<MacSVGSharedUndo *> *)undos reason:(NSString *)reason;

- (IBAction)openFollowingCopy:(id)sender;       // for developers: another window with a copy that shares all edits
- (IBAction)shareDocument:(id)sender;           // with others on the local network
// a new window, for the copy of a shared document
+ (MacSVGDocument *)openCopyWithDisplayName:(NSString *)displayName isJoined:(BOOL)isJoined;

// YES for a copy of a document that someone else shares, also after the sharing has ended. The scripts in it do not
// run, and it loads nothing from the internet, until the person allows it.
@property (readonly) BOOL isJoinedCopy;
// YES for a joined copy, and for the owner's document as soon as someone else may change it, until it is closed. Scripts
// and links that others add do not work until the person allows them. What the owner's document has before that works on.
// All web views that show its content must use loadSafePage.
@property (readonly) BOOL isProtected;
@property (readonly) NSXMLNodeOptions xmlReadingOptions;        // add these to read a copy of its XML
// Returns NO, and does nothing, if only the user can change the document. Then load the page as usual.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
- (BOOL)loadSafePage:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame;
// The same, for the canvas and for exports, where the scripts and links work that the person has allowed. ownScripts are
// those that macSVG has added to the page.
- (BOOL)loadSafePage:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame ownScripts:(NSArray *)ownScripts;
#pragma clang diagnostic pop
// For a protected document. nil if everything is off, as at first and after someone else has changed a script.
@property (strong, readonly) MacSVGContentPermission * contentPermission;
- (void)askForContentPermission;
- (void)withdrawContentPermission;
// Below the title of the window: who shares the document, and if parts of it are off. nil if it is not shared anymore.
@property (copy, nonatomic) NSString * sharingStatus;
- (void)showSharingStatus;
// YES while the owner of a shared document lets this person only look at it. The window then shows no editing tools,
// and no edit command is applied, except those of others.
@property (assign, nonatomic) BOOL isViewOnly;

// Says above the editors why something was not changed
- (void)showRefusals:(NSArray<NSString *> *)reasons texts:(NSArray<NSString *> *)texts;

// While the XML text of an element is open, nobody else can change it in a shared document. Returns NO, and says why in
// the window, if someone else changes it now.
- (BOOL)beginEditingTextOfElement:(NSString *)macsvgid;
- (void)endEditingText;
@property (class, readonly) NSString * viewOnlyExplanation;     // for the person, or an AI app

- (NSString *) downloadSVGFromURL:(NSString *)svgURLString;

- (BOOL) dropElementsToXmlDocument:(id <NSDraggingInfo>)info 
        item:(id)item childIndex:(NSInteger)childIndex caller:(id)caller;
        
// the <image> that a <use> element shows, or nil
- (NSXMLElement *)imageElementShownByUseElement:(NSXMLElement *)useElement;

- (NSString *) xmlStringForEmbeddedImageData:(NSData *)originalImageData outputFormat:(NSString *)outputFormat jpegCompressionNumber:(NSNumber *)jpegCompressionNumber;

- (NSMutableDictionary *) elementsWithAttribute:(NSString *)attributeName;

- (BOOL) insertElementToXmlDocument:(NSString *)xmlElementString 
        item:(id)item childIndex:(NSInteger)childIndex actionName:(NSString *)actionName;
        
- (NSMutableArray<NSXMLElement *> *)xmlElementsWithSameMacsvgids:(NSArray<NSXMLElement *> *)elements;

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


// Asks, if the script editor has code that was not applied. didApply can be NULL.
- (BOOL)mayCloseWithUnappliedText:(BOOL *)didApply;

@end
