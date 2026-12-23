//
//  MacSVGAppDelegate.h
//  macSVG
//
//  Created by Douglas Ward on 7/30/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Foundation/Foundation.h>

@class SVGDTDData;
@class WebServerController;
@class MCPServerController;
@class WebKitInterface;
@class NetworkConnectionManager;
@class WebView;
@class MacSVGDocumentController;

@interface MacSVGAppDelegate : NSObject <NSApplicationDelegate, NSTableViewDelegate, NSTableViewDataSource, NSWindowDelegate, NSMenuDelegate>
{
    WebKitInterface * webKitInterface;
    IBOutlet NetworkConnectionManager * networkConnectionManager;
}

@property (weak) IBOutlet NSWindow * macSVGPreferencesWindow;
@property (weak) IBOutlet NSButton * enableHTTPServerCheckboxButton;
@property (weak) IBOutlet NSTextField * httpServerPortTextField;
@property (weak) IBOutlet NSButton * allowLANAccessCheckboxButton;
@property (weak) IBOutlet NSButton * enableMCPServerCheckboxButton;
@property (weak) IBOutlet NSButton * showPreviewPanelCheckboxButton;
@property (weak) IBOutlet NSTextField * mcpServerPortTextField;
@property (weak) IBOutlet NSButton * mcpSetupCommandButton;
@property (weak) IBOutlet NSButton * allowMCPEditingCheckboxButton;
@property (weak) IBOutlet NSButton * allowMCPScriptsCheckboxButton;
@property (weak) IBOutlet NSButton * resetMCPTokenButton;
@property (weak) IBOutlet NSButton * showMCPTokenButton;
@property (weak) IBOutlet NSButton * mcpDesktopSetupButton;
@property (weak) IBOutlet NSButton * mcpVSCodeSetupButton;
@property (weak) IBOutlet NSButton * mcpCodexSetupButton;
@property (weak) IBOutlet NSButton * mcpGrokSetupButton;
@property (weak) IBOutlet NSButton * mcpAntigravitySetupButton;
@property (unsafe_unretained) IBOutlet NSTextView * mcpInstructionsTextView;
@property (weak) IBOutlet NSButton * restoreMCPInstructionsButton;
@property (weak) IBOutlet NSPopUpButton * imageSourcePopUpButton;
@property (weak) IBOutlet NSPopUpButton * imageStructurePopUpButton;

@property (strong) IBOutlet WebServerController * webServerController;
@property (strong) MCPServerController * mcpServerController;

@property (strong) SVGDTDData * svgDtdData;
@property (strong) NSDictionary * documentationDictionary;

@property (strong) NSString * svgDocumentPrototypeName;
@property (strong) NSString * svgDocumentPrototypeExtension;

@property (weak) IBOutlet NSMenuItem * showWebKitInspectorMenuItem;
@property (weak) IBOutlet NSMenuItem * detachWebKitInspectorMenuItem;
@property (weak) IBOutlet NSMenuItem * disableJavasScriptMenuItem;
@property (weak) IBOutlet NSMenuItem * enableJavaScriptProfilingMenuItem;
@property (weak) IBOutlet NSMenuItem * enableTimelineProfilingMenuItem;
@property (weak) IBOutlet NSMenuItem * startDebuggingJavaScriptMenuItem;
@property (weak) IBOutlet NSMenuItem * startProfilingJavaScriptMenuItem;

@property (weak) IBOutlet NSWindow * browseSVGExamplesWindow;
@property (weak) IBOutlet NSTableView * svgExampleTableView;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@property (weak) IBOutlet WebView * svgExampleWebView;

#pragma clang diagnostic pop


@property (strong) IBOutlet NSTextView * svgExampleTextView;
@property (strong) IBOutlet NSSearchField * svgExampleSearchField;
@property (strong) IBOutlet NSPopUpButton * svgExamplePopUpButton;
@property (strong) NSMutableArray * testSuiteArray;
@property (strong) NSMutableArray * macSVGExamplesArray;
@property (strong) NSMutableArray * filteredSvgExamplesArray;

@property (weak) IBOutlet NSWindow * createNewDocumentWindow;
@property (strong) NSPopUpButton * openRecentPopUpButton;      // added in code, Open Recent in the new document window
@property (strong) NSURL * recentDocumentURLToOpen;
@property (strong) NSPopUpButton * starterLibraryPopUpButton;   // added in code, animation library choice in the new document window
@property (strong) NSString * starterLibraryName;               // library chosen for the document being created, else NULL
@property (strong) NSString * starterLibrarySource;             // its code, if a copy is embedded, else NULL
@property (strong) NSButton * embedStarterLibraryCheckBox;
@property (strong) NSTextField * starterLibraryNoteTextField;
@property (strong) NSURLSessionTask * starterLibraryDownload;
@property (weak) IBOutlet NSPopUpButton * documentKindPopUpButton;
@property (weak) IBOutlet NSPopUpButton * presetSizesPopUpButton;
@property (weak) IBOutlet NSTextField * widthTextField;
@property (weak) IBOutlet NSTextField * heightTextField;
@property (weak) IBOutlet NSButton * includeBackgroundRectCheckBoxButton;
@property (weak) IBOutlet NSColorWell * backgroundRectColorWell;
@property (weak) IBOutlet NSButton * cancelCreateNewDocumentButton;
@property (weak) IBOutlet NSButton * createNewDocumentButton;

- (NSSet *)svgNamesWithoutMDNPage;       // as "Element/name" and "Attribute/name"
- (NSArray *)starterLibraries;   // name, url, fingerprint and starter code of the libraries offered for new documents

- (void)enableHTTPServer;

- (IBAction)openMacSVGPreferences:(id)sender;
- (IBAction)cancelMacSVGPreferences:(id)sender;
- (IBAction)saveMacSVGPreferences:(id)sender;
- (IBAction)refreshMacSVGPreferences:(id)sender;
- (IBAction)showMCPToken:(id)sender;
- (IBAction)resetMCPToken:(id)sender;
- (IBAction)restoreMCPInstructions:(id)sender;

- (IBAction)openUntitledMacSVGDocument:(id)sender;
- (IBAction)openUntitledSVGBannerDocument:(id)sender;
- (IBAction)openUntitledMacSVGXHTMLDocument:(id)sender;
- (IBAction)openUntitledMacSVGXHTMLBanner:(id)sender;
- (IBAction)browseSVGExamples:(id)sender;

- (IBAction)openMacSVGDocumentWithNetworkConnection:(id)sender;
- (IBAction)saveMacSVGDocumentWithNetworkConnection:(id)sender;

@property (readonly, strong) WebKitInterface *webKitInterface;
@property (readonly, strong) NetworkConnectionManager *networkConnectionManager;

- (IBAction)launchWebBrowserDocument:(id)sender;
- (IBAction)openUserGuide:(id)sender;
- (void)launchLibraryDocumentation:(id)sender;

- (IBAction)selectAll:(id)sender;
- (IBAction)deselectAll:(id)sender;
- (IBAction)selectNone:(id)sender;

- (IBAction)exportImages:(id)sender;
- (IBAction)generateHTML5Video:(id)sender;
- (IBAction)generateAnimatedGIF:(id)sender;
- (IBAction)showElementIDTools:(id)sender;
- (IBAction)showUtilitiesWindow:(id)sender;
- (IBAction)showFilterGenerator:(id)sender;
- (IBAction)showAnimationHelper:(id)sender;
- (IBAction)setExportLength:(id)sender;
- (IBAction)setExportLengthToEstimatedLoop:(id)sender;
- (IBAction)clearExportLength:(id)sender;
- (IBAction)generateCoreGraphicsCode:(id)sender;

- (IBAction)loadUntitledSVGExample:(id)sender;
- (IBAction)cancelUntitledSVGExample:(id)sender;
- (IBAction)svgExampleSearchFieldAction:(id)sender;
- (IBAction)svgExamplePopUpButtonAction:(id)sender;

- (IBAction)createNewMacSVGDocument:(id)sender;
- (IBAction)cancelCreateNewDocumentButtonAction:(id)sender;
- (IBAction)createNewDocumentButtonAction:(id)sender;
- (void)openRecentFromNewDocumentWindow:(id)sender;
- (void)openOtherFromNewDocumentWindow:(id)sender;
- (IBAction)presetSizesPopUpButtonAction:(id)sender;
- (void)applyNewSVGDocumentSettings:(NSXMLDocument *)svgXmlDocument;

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem;

@end
