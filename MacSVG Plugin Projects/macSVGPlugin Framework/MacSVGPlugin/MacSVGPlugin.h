//
//  MacSVGPlugin.h
//  MacSVGPlugin
//
//  Created by Douglas Ward on 1/5/12.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//
//  Three types of plug-ins are defined:
//  - Element editor plug-ins
//  - Attribute editor plug-ins
//  - Menu plug-ins

#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <JavaScriptCore/JavaScriptCore.h>

// umbrella header references for usage with Swift, should be marked public in build phases
#import "MacSVGPluginCallbacks.h"
#import "WebKitInterface.h"
#import "MacSVGPlugin/SZJsonParser.h"
#import "MacSVGPlugin/KeySplinesView.h"
#import "MacSVGPlugin/ProportionalLinkView.h"
#import "MacSVGPlugin/KeyValuesPopoverViewController.h"

@class WebView;
@class DOMElement;
@class MacSVGPluginSwiftInterface;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface MacSVGPlugin : NSObject <NSTableViewDelegate, NSTableViewDataSource>
{
}

@property(strong) IBOutlet NSView * pluginView;
@property(strong) IBOutlet NSPanel * panelForMenuPlugIn;    // used only for menu plug-ins

@property(weak) id macSVGDocument;               // the MacSVGDocument host for this plugin, which owns the plugin

@property(strong) NSXMLDocument * svgXmlDocument;     // the master copy of the data, apply changes here
@property(strong) NSOutlineView * svgXmlOutlineView;
@property(strong) WebView * svgWebView;               // derived from xml document, ok for temporary modifications
    
@property(strong) NSXMLElement * pluginTargetXMLElement;    // the XML element currently edited
@property(strong) DOMElement * pluginTargetDOMElement;      // the DOM element corresponding to pluginTargetXMLElement
    
@property(strong) NSString * activeAttributeName;     // the name of the attribute currently edited, if applicable
    
@property(assign) BOOL editingIsActive;               // YES if this plugin is currently in an editing session

// A couple of useful shared dictionaries constructed from the SVG 1.1 XML DTD
@property(strong) NSMutableDictionary * elementsDictionary; // valid element tag names, attributes and values
@property(strong) NSMutableDictionary * elementContentsDictionary; // valid child elements per parent element
    
@property(strong) MacSVGPluginCallbacks * macSVGPluginCallbacks;
@property(strong) WebKitInterface * webKitInterface;
@property(assign) JSContextRef globalContext;

// for animate, animateMotion and animateTransform element plugin editors
@property(strong) NSMutableArray * animationValuesArray;    // a mutable array of mutable arrays
@property(strong) IBOutlet NSPopover * keyValuesPopover;
@property(strong) IBOutlet KeyValuesPopoverViewController * keyValuesPopoverViewController;

//@property (readonly, copy) NSString *pluginName;
- (NSString *)pluginName;

@property (weak) IBOutlet MacSVGPluginSwiftInterface * macSVGPluginSwiftInterface;

- (void)setMacSVGDocumentObject:(id)aMacSVGDocument;

- (BOOL)loadPluginViewInScrollView:(NSScrollView *)scrollView;

- (void)unloadPluginView;

// The document window is closing. Override this to let go of anything that keeps the plug-in in memory.
- (void)documentWindowIsClosing;

// YES for a document that someone else shares
- (BOOL)documentIsProtected;

// For attributesDidChange. Call this if a control has a value that was typed but not applied yet, and the document has
// another one now. If the result is YES, someone else made that change: leave the control alone. macSVG shows a notice.
- (BOOL)keepsTypedValue;

// What the user typed in this editor that is not in the document yet, or nil. macSVG asks about it before closing the document.
- (NSString *)unappliedText;

// Puts it into the document. Returns NO if that is not possible.
- (BOOL)applyUnappliedText;

// Override and return a label if this editor is for Plug-Ins menu
//@property (readonly, copy) NSString *pluginMenuTitle;
- (NSString *)pluginMenuTitle;

// Override and return a label if this editor can edit specified element tag name, or nil if not applicable
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName;

// Override and return a label if this editor can edit specified attribute for specified element,
// or nil if not applicable
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
        attribute:(NSString *)attributeName;

// Used to determine the initial editor shown for a newly-selected element or attribute.
// Most subclasses should return a value greater than 0.
// The value 10 is generally for special-purpose editors, e.g. path animation
// The value 30 or greater is mostly for common general element and attributes, e.g. rect, stroke-width, etc.
// Typical context values are "element", "attribute", "tool", or "none" if no element is selected
- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context;

// Attribute editor plugin implementations can call this method to obtain a list of elements where the attribute is valid
- (NSMutableDictionary *)elementsWithAttribute:(NSString *)attributeName;

// Plugin subclasses probably don't need to override this method
- (void)setMacSVGDocument:(id)aMacSVGDocument
        svgXmlOutlineView:(id)aSvgXmlOutlineView
        svgWebView:(id)aSvgWebView
        webKitInterface:(id)aWebKitInterface
        elementsDictionary:(NSMutableDictionary *)aElementsDictionary   // dictionary of valid attributes for defined elements
        elementContentsDictionary:(NSMutableDictionary *)aElementsContentsDictionary;   // dictionary of valid child elements for defined elements

// For element editors and text nodes, override this method to begin plugin session
- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement;

// For attribute editors, override this method to begin plugin session
- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement
        attributeName:(NSString *)attributeName 
        existingValue:(NSString *)existingValue;

// Update the display, usually called by host application when a change occurred there
- (void)updateEditForXMLElement:(NSXMLElement *)xmlElement domElement:(DOMElement *)domElement info:(id)infoData updatePathLength:(BOOL)updatePathLength;

// For menu plug-ins, override this method to begin plugin session
//@property (readonly) BOOL beginMenuPlugIn;
- (BOOL)beginMenuPlugIn;

// Plugin implementations should call this method after changes are applied to update the host application user interfaces
- (void)updateDocumentViews;

// For plug-ins that generate new elements. Adds the element, with its children, to the selected <g> or <svg>, or after
// the selected element, in one Undo step. Ids get the first free number, for example "pieChart" becomes "pieChart1".
- (BOOL)addGeneratedElement:(NSXMLElement *)element actionName:(NSString *)actionName;

// Attribute editors can override this method to show new values, such as after Undo. It is also called for changes
// made by the plugin itself.
- (void)attributesDidChange;

// For a control that sends its action many times, such as a stepper or a color well. Pass the result in "gesture"
// of the edit commands, so that all changes until the mouse button is released are one Undo step.
@property (readonly) id mouseGesture;

// Plugin implementations should override this method to be notified when the host application is ending the plugin's session
- (void)endEdit;

// Used for automatic path closing
- (void)closePath;

// Used for keyTimes, keySplines, keyPoints popover
- (void)configureAnimationKeyValuesWithUseKeyPoints:(BOOL)useKeyPoints;

// Plugin implementations should override this method to be notified when the host application is resizing the plugin panel in it's scrollview
- (void)resizePluginViewSizeForScrollView:(NSScrollView *)scrollView;

//@property (getter=isMenuPlugIn, readonly) BOOL menuPlugIn;
- (BOOL)isMenuPlugIn;

- (void)assignMacsvgidsForNode:(NSXMLNode *)aNode;  // for plug-ins that create new elements, call after creation

-(float) floatFromString:(NSString *)valueString;
- (NSMutableString *)allocFloatString:(float)aFloat;
- (NSMutableString *)allocPxString:(float)aFloat;

@property (getter=isValidMenuItemSelection, readonly) BOOL validMenuItemSelection;

// Customize contextual menu for right-clicks in web view
- (NSMutableArray *) contextMenuItemsForPlugin;

-(void) addPluginSelectionHandlesWithDOMElement:(DOMElement *)aDomElement
        handlesGroup:(DOMElement *)newSelectionHandlesGroup;

// Currently used only with ElementInfoEditor, but could be expanded to other plugins too
- (void) updateElementInfoForXMLElement:(NSXMLElement *)xmlElement domElement:(DOMElement *)domElement;

// For debugging usage
- (void)logStackSymbols:(NSString *)messagePrefix;

@end

// Plug-ins load everything that comes from the document with these. In a document that someone else shares, scripts do
// not run and nothing is loaded from the internet.
@interface WebFrame (MacSVGPlugin)

- (void)loadHTMLString:(NSString *)html forPlugin:(MacSVGPlugin *)plugin;
- (void)loadSVGString:(NSString *)svg forPlugin:(MacSVGPlugin *)plugin;
- (void)loadImageRequest:(NSURLRequest *)request forPlugin:(MacSVGPlugin *)plugin;
- (void)loadEmbeddedPicture:(NSString *)dataAddress forPlugin:(MacSVGPlugin *)plugin;     // "data:image/…", or nil for an empty view

@end

#pragma clang diagnostic pop

#import "MacSVGPlugin/AnimationElementEditor.h"      // a subclass, so it comes last
