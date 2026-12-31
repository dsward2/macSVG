//
//  MacSVGAppDelegate.m
//  macSVG
//
//  Created by Douglas Ward on 7/30/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "MacSVGAppDelegate.h"
#import "AnimationLoopEstimator.h"
#import "JSUtilityLibrary.h"
#import "AnimationLibraryStore.h"
#import "JSUtilityManagerController.h"
#import "MacSVGDocumentController.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "SVGWebView.h"
#import "XMLOutlineController.h"
#import "SVGDTDData.h"
#import "TextDocumentWindowController.h"
#import "TextDocument.h"
#import "WebKitInterface.h"
#import "NetworkConnectionManager.h"
#import "macSVG-Swift.h"
#import "WebServerController.h"
#import "ApprovedScriptsList.h"
#import "MCPServerController.h"
#import "MCPPreviewPanel.h"
#import "MCPClientSetup.h"
#import <pwd.h>

static NSString * const kEmbedStarterLibraryKey = @"EmbedStarterLibrary";

@implementation MacSVGAppDelegate

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.webServerController = NULL;
    self.svgDtdData = NULL;
    self.documentationDictionary = NULL;
    self.svgExampleTextView = NULL;
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];	// change to nil if an error occurs during initialization
    if (self)
    {
		NSApp.delegate = self;

        [self registerDefaultsForMacSVGPreferences];

        self.svgDtdData = [[SVGDTDData alloc] init];

        webKitInterface = [[WebKitInterface alloc] init];
        
        self.svgDocumentPrototypeName = @"Untitled";
        self.svgDocumentPrototypeExtension = @"svg";
        
        [[NSNotificationCenter defaultCenter] addObserver:self
                selector:@selector(windowDidResignKeyNotification:)
                name:NSWindowDidResignKeyNotification
                object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                selector:@selector(windowDidResignMainNotification:)
                name:NSWindowDidResignMainNotification
                object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                selector:@selector(windowDidBecomeKeyNotification:)
                name:NSWindowDidBecomeKeyNotification
                object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                selector:@selector(windowDidBecomeMainNotification:)
                name:NSWindowDidBecomeMainNotification
                object:nil];
    }
    return self;
}

//==================================================================================
//	windowDidResignKeyNotification:
//==================================================================================

- (void) windowDidResignKeyNotification:(NSNotification *)aNotification
{
    //NSWindow * aWindow = [aNotification object];
    //NSLog(@"MacSVGAppDelegate windowDidResignKeyNotification - %@", aWindow);
}

//==================================================================================
//	windowDidResignMainNotification:
//==================================================================================

- (void) windowDidResignMainNotification:(NSNotification *)aNotification
{
    //NSWindow * aWindow = [aNotification object];
    //NSLog(@"MacSVGAppDelegate windowDidResignMainNotification - %@", aWindow);
}

//==================================================================================
//	windowDidBecomeKeyNotification:
//==================================================================================

- (void) windowDidBecomeKeyNotification:(NSNotification *)aNotification
{
    //NSWindow * aWindow = [aNotification object];
    //NSLog(@"MacSVGAppDelegate windowDidBecomeKeyNotification - %@", aWindow);
}

//==================================================================================
//	windowDidBecomeMainNotification:
//==================================================================================

- (void) windowDidBecomeMainNotification:(NSNotification *)aNotification
{
    //NSWindow * aWindow = [aNotification object];
    //NSLog(@"MacSVGAppDelegate windowDidBecomeMainNotification - %@", aWindow);
}


//==================================================================================
//	applicationWillFinishLaunching
//==================================================================================

- (void)applicationWillFinishLaunching:(NSNotification *)aNotification 
{
    // The Create New MacSVG Document window can run its modal loop before
    // applicationDidFinishLaunching, and AI apps should be able to connect while it is open
    [self enableMCPServer];

    // not application:openURLs:, because that would also get the files to open
    [[NSAppleEventManager sharedAppleEventManager] setEventHandler:self andSelector:@selector(openLinkEvent:withReplyEvent:)
            forEventClass:kInternetEventClass andEventID:kAEGetURL];
}

//==================================================================================
//	openLinkEvent:withReplyEvent:
//==================================================================================

- (void)openLinkEvent:(NSAppleEventDescriptor *)event withReplyEvent:(NSAppleEventDescriptor *)reply
{
    NSString * link = [event paramDescriptorForKeyword:keyDirectObject].stringValue;
    if (link.length == 0)
    {
        return;
    }
    // in the default mode, so after any modal window is closed
    [self performSelector:@selector(openInvitation:) withObject:link afterDelay:0 inModes:@[NSDefaultRunLoopMode]];
}

- (void)openInvitation:(NSString *)link
{
    [NSApp activateIgnoringOtherApps:YES];
    [self.createNewDocumentWindow close];
    [MacSVGJoinWindow showInvitation:link opener:^id(NSString * title)
    {
        return [MacSVGDocument openCopyWithDisplayName:title isJoined:YES];
    }];
}

//==================================================================================
//	applicationDidFinishLaunching
//==================================================================================

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification 
{
    [self addLibraryDocumentationMenu];
    
    if (MacSVGDocumentSharing.allowsFollowingCopies == YES)
    {
        NSMenu * fileMenu = [NSApp.mainMenu itemAtIndex:1].submenu;
        [fileMenu addItemWithTitle:@"Open Following Copy" action:@selector(openFollowingCopy:) keyEquivalent:@""];
    }

    //NSString * localizedName = [[NSHost currentHost] localizedName];
    [self enableHTTPServer];
}



//==================================================================================
//	joinSharedDocument:
//==================================================================================

- (IBAction)joinSharedDocument:(id)sender
{
    [MacSVGJoinWindow showWithOpener:^id(NSString * title)
    {
        return [MacSVGDocument openCopyWithDisplayName:title isJoined:YES];
    }];
}

//==================================================================================
//	awakeFromNib
//==================================================================================

- (void)awakeFromNib 
{
    [super awakeFromNib];

    [self loadDocumentationDictionary];
}

//==================================================================================
//	applicationShouldTerminate:
//==================================================================================

// Documents with other changes were asked about already, when they were asked to close
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender
{
    NSDocumentController * documentController = [NSDocumentController sharedDocumentController];
    BOOL appliedChanges = NO;
    for (NSDocument * document in [documentController.documents copy])
    {
        if ([document isKindOfClass:[MacSVGDocument class]])
        {
            if ([(MacSVGDocument *)document mayCloseWithUnappliedText:&appliedChanges] == NO)
            {
                return NSTerminateCancel;
            }
        }
    }
    if (appliedChanges)
    {
        [documentController reviewUnsavedDocumentsWithAlertTitle:nil cancellable:YES delegate:self
                didReviewAllSelector:@selector(documentController:didReviewAll:contextInfo:) contextInfo:NULL];
        return NSTerminateLater;
    }
    return NSTerminateNow;
}

- (void)documentController:(NSDocumentController *)documentController didReviewAll:(BOOL)didReviewAll contextInfo:(void *)contextInfo
{
    [NSApp replyToApplicationShouldTerminate:didReviewAll];
}

//==================================================================================
//	applicationShouldOpenUntitledFile
//==================================================================================

- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender
{
    return YES;
}

//==================================================================================
//	application:openFile:
//==================================================================================

- (BOOL)application:(NSApplication *)theApplication openFile:(NSString *)filename
{
    // handle "Open Recent" menu commands
    BOOL result = NO;
    
    MacSVGDocumentController * macSVGDocumentController =
            [NSDocumentController sharedDocumentController];

    NSURL * absoluteURL = [NSURL fileURLWithPath:filename];
    
    NSError * outError = NULL;

    NSString * typeName = [macSVGDocumentController typeForContentsOfURL:absoluteURL
            error:&outError];

    if (outError == NULL)
    {
        [macSVGDocumentController makeDocumentWithContentsOfURL:absoluteURL
                ofType:typeName error:&outError];
        
        if (outError == NULL)
        {
            result = YES;
        }
    }
    
    return result;
}

//==================================================================================
//	panel:didChangeToDirectoryURL:
//==================================================================================

- (void)panel:(id)sender didChangeToDirectoryURL:(NSURL *)url
{

}

//==================================================================================
//	panel:shouldEnableURL:
//==================================================================================

- (BOOL)panel:(id)sender shouldEnableURL:(NSURL *)url
{
    return YES;
}

//==================================================================================
//	panel:validateURL:error:
//==================================================================================

- (BOOL)panel:(id)sender validateURL:(NSURL *)url error:(NSError **)outError
{
    return YES;
}

//==================================================================================
//	panelSelectionDidChange:
//==================================================================================

- (void)panelSelectionDidChange:(id)sender
{

}

//==================================================================================
//	registerDefaultsForMacSVGPreferences
//==================================================================================

- (void) registerDefaultsForMacSVGPreferences
{
    NSDictionary * defaultsDictionary = @{
            @"EnableHTTPServer": [NSNumber numberWithBool:0],
            @"HTTPServerPort": [NSNumber numberWithInteger:8080],
            @"HTTPServerAllowLANAccess": [NSNumber numberWithBool:0],
            @"MCPServerEnabled": [NSNumber numberWithBool:0],
            @"MCPServerAllowEditing": [NSNumber numberWithBool:0],
            @"MCPServerAllowScripts": [NSNumber numberWithBool:0],
            @"MCPShowPreviewPanel": [NSNumber numberWithBool:0],
            @"NewImageSource": @"link",
            @"NewImageStructure": @"inline"};
    
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaultsDictionary];
}

//==================================================================================
//	openMacSVGPreferences
//==================================================================================

- (IBAction)openMacSVGPreferences:(id)sender
{
    [self registerDefaultsForMacSVGPreferences];

    BOOL enableHTTPServer = [[NSUserDefaults standardUserDefaults] boolForKey:@"EnableHTTPServer"];
    NSInteger httpServerPort = [[NSUserDefaults standardUserDefaults] integerForKey:@"HTTPServerPort"];

    self.enableHTTPServerCheckboxButton.state = enableHTTPServer;
    self.httpServerPortTextField.integerValue = httpServerPort;
    self.allowLANAccessCheckboxButton.state = [[NSUserDefaults standardUserDefaults] boolForKey:@"HTTPServerAllowLANAccess"];
    
    self.enableMCPServerCheckboxButton.state = [[NSUserDefaults standardUserDefaults] boolForKey:@"MCPServerEnabled"];
    self.mcpServerPortTextField.integerValue = [MCPServerController port];
    self.allowMCPEditingCheckboxButton.state = [[NSUserDefaults standardUserDefaults] boolForKey:@"MCPServerAllowEditing"];
    self.allowMCPScriptsCheckboxButton.state = [[NSUserDefaults standardUserDefaults] boolForKey:@"MCPServerAllowScripts"];
    self.showPreviewPanelCheckboxButton.state = [[NSUserDefaults standardUserDefaults] boolForKey:MCPShowPreviewPanelKey];
    self.mcpInstructionsTextView.string = [MCPServerController instructions];

    // menu item tags: 0 link, 1 embed JPEG, 2 embed PNG
    NSArray * imageSources = @[@"link", @"jpeg", @"png"];
    NSUInteger imageSourceIndex = [imageSources indexOfObject:
            [[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageSource"]];
    [self.imageSourcePopUpButton selectItemWithTag:(imageSourceIndex == NSNotFound) ? 0 : imageSourceIndex];

    // menu item tags: 0 image on the canvas, 1 image in <defs> with <use>
    BOOL imageInDefs = [[[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageStructure"] isEqualToString:@"defs"];
    [self.imageStructurePopUpButton selectItemWithTag:imageInDefs ? 1 : 0];

    [self refreshMacSVGPreferences:self];

    NSModalSession session = [NSApp beginModalSessionForWindow:self.macSVGPreferencesWindow];

    NSInteger result = NSModalResponseContinue;

    while (result == NSModalResponseContinue)
    {
        //run the modal session
        //once the modal window finishes, it will return a different result and break out of the loop
        result = [NSApp runModalSession:session];

        //this gives the main run loop some time so your other code processes
        [[NSRunLoop currentRunLoop] limitDateForMode:NSDefaultRunLoopMode];

        //do some other non-intensive task if necessary
    }

    [NSApp endModalSession:session];
    
    if (result == NSModalResponseStop)
    {
        enableHTTPServer = self.enableHTTPServerCheckboxButton.state;
        httpServerPort = self.httpServerPortTextField.integerValue;
        
        if (httpServerPort == 0)
        {
            httpServerPort = 8080;
        }
        
        [[NSUserDefaults standardUserDefaults] setBool:enableHTTPServer forKey:@"EnableHTTPServer"];
        [[NSUserDefaults standardUserDefaults] setInteger:httpServerPort forKey:@"HTTPServerPort"];
        [[NSUserDefaults standardUserDefaults] setBool:self.allowLANAccessCheckboxButton.state forKey:@"HTTPServerAllowLANAccess"];
        
        BOOL synchronizeResult = [[NSUserDefaults standardUserDefaults] synchronize];
        #pragma unused(synchronizeResult)
        
        [[NSUserDefaults standardUserDefaults] setBool:self.enableMCPServerCheckboxButton.state forKey:@"MCPServerEnabled"];
        [[NSUserDefaults standardUserDefaults] setInteger:self.mcpServerPortTextField.integerValue forKey:@"MCPServerPort"];
        [[NSUserDefaults standardUserDefaults] setBool:self.allowMCPEditingCheckboxButton.state forKey:@"MCPServerAllowEditing"];
        [[NSUserDefaults standardUserDefaults] setBool:self.allowMCPScriptsCheckboxButton.state forKey:@"MCPServerAllowScripts"];
        [[NSUserDefaults standardUserDefaults] setBool:self.showPreviewPanelCheckboxButton.state forKey:MCPShowPreviewPanelKey];
        if (self.showPreviewPanelCheckboxButton.state != NSControlStateValueOn)
        {
            [[MCPPreviewPanel sharedPanel] closeAndForget];
        }
        [MCPServerController setInstructions:self.mcpInstructionsTextView.string];
        [[NSUserDefaults standardUserDefaults] setObject:imageSources[self.imageSourcePopUpButton.selectedTag]
                forKey:@"NewImageSource"];
        [[NSUserDefaults standardUserDefaults]
                setObject:(self.imageStructurePopUpButton.selectedTag == 1) ? @"defs" : @"inline"
                forKey:@"NewImageStructure"];

        [self enableHTTPServer];
        
        [self updateHTTPServerSettings];

        [self enableMCPServer];
    }

    [self.macSVGPreferencesWindow orderOut:self];
}

//==================================================================================
//	refreshMacSVGPreferences:
//==================================================================================

- (IBAction)refreshMacSVGPreferences:(id)sender
{
    // LAN access only applies when the server is enabled
    self.allowLANAccessCheckboxButton.enabled = (self.enableHTTPServerCheckboxButton.state == NSControlStateValueOn);

    BOOL enableMCP = (self.enableMCPServerCheckboxButton.state == NSControlStateValueOn);
    self.mcpServerPortTextField.enabled = enableMCP;
    self.mcpSetupCommandButton.enabled = enableMCP;
    self.mcpDesktopSetupButton.enabled = enableMCP;
    self.mcpVSCodeSetupButton.enabled = enableMCP;
    self.mcpCodexSetupButton.enabled = enableMCP;
    self.mcpGrokSetupButton.enabled = enableMCP;
    self.mcpAntigravitySetupButton.enabled = enableMCP;
    self.allowMCPEditingCheckboxButton.enabled = enableMCP;
    self.allowMCPScriptsCheckboxButton.enabled = enableMCP
            && (self.allowMCPEditingCheckboxButton.state == NSControlStateValueOn);
    self.showPreviewPanelCheckboxButton.enabled = enableMCP;
    self.resetMCPTokenButton.enabled = enableMCP;
    self.showMCPTokenButton.enabled = enableMCP;
    self.restoreMCPInstructionsButton.enabled = enableMCP;
    self.mcpInstructionsTextView.editable = enableMCP;
    self.mcpInstructionsTextView.textColor = enableMCP ? [NSColor textColor] : [NSColor disabledControlTextColor];
}

//==================================================================================
//	setUpClaudeCode:
//==================================================================================

- (IBAction)setUpClaudeCode:(id)sender
{
    NSUInteger port = [self mcpPortFromPreferencesWindow];

    [self confirmMCPSetupWithTitle:@"Set up Claude Code?"
            message:@"First quit any Claude Code sessions. Then click Choose File and, in the next window, "
                    @"select the file .claude.json (already shown) and click Set Up. macSVG adds itself to "
                    @"that file and keeps everything else."
            copyText:[MCPServerController claudeCodeSetupCommandForPort:port]
            copiedMessage:@"The command is on the clipboard. Paste it into Terminal and press Return."
            handler:^{
        NSString * home = [self realHomeDirectory];
        NSOpenPanel * panel = [NSOpenPanel openPanel];
        panel.message = @"Select .claude.json in your home folder";
        panel.prompt = @"Set Up";
        panel.showsHiddenFiles = YES;
        panel.allowsMultipleSelection = NO;
        panel.directoryURL = [NSURL fileURLWithPath:home isDirectory:YES];
        panel.nameFieldStringValue = @".claude.json";

        [panel beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK)
            {
                return;
            }
            NSURL * configURL = panel.URL;
            if (![configURL.lastPathComponent isEqualToString:@".claude.json"])
            {
                [self showMCPSetupAlert:@"That is not Claude Code's file"
                        message:@"Choose the file named .claude.json." afterSheet:panel];
                return;
            }

            // only the file was chosen, so its backup goes in macSVG's own folder
            NSURL * support = [[NSFileManager defaultManager] URLForDirectory:NSApplicationSupportDirectory
                    inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:NULL];
            NSURL * backupURL = [support URLByAppendingPathComponent:@"claude-code-config-backup.json"];

            [self addMCPEntry:[MCPServerController claudeCodeServerEntryForPort:port] toURL:configURL
                    underKey:@"mcpServers" backupURL:backupURL appName:@"Claude Code" afterSheet:panel];
        }];
    }];
}

//==================================================================================
//	setUpClaudeDesktop:
//==================================================================================

- (IBAction)setUpClaudeDesktop:(id)sender
{
    NSUInteger port = [self mcpPortFromPreferencesWindow];

    // the app rewrites its configuration file while it runs
    if ([NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.anthropic.claudefordesktop"].count > 0)
    {
        [self showMCPSetupAlert:@"Quit Claude first"
                message:@"Claude can overwrite the change while it is open. Quit Claude (Claude menu, Quit), "
                        @"then click Set Up Claude Desktop again." afterSheet:nil];
        return;
    }

    [self confirmMCPSetupWithTitle:@"Set up the Claude desktop app?"
            message:@"Click Choose Folder and, in the next window, click Set Up with Claude's folder shown. "
                    @"macSVG adds itself to claude_desktop_config.json there and keeps everything else. "
                    @"A backup of the old file is saved beside it."
            copyText:[MCPServerController desktopSetupConfigurationForPort:port]
            copiedMessage:@"The setup is on the clipboard. Add its \"macsvg\" item to claude_desktop_config.json."
            handler:^{
        NSString * folder = [[self realHomeDirectory]
                stringByAppendingPathComponent:@"Library/Application Support/Claude"];
        NSOpenPanel * panel = [NSOpenPanel openPanel];
        panel.message = @"Select Claude's folder in Library/Application Support";
        panel.prompt = @"Set Up";
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.allowsMultipleSelection = NO;
        panel.directoryURL = [NSURL fileURLWithPath:folder isDirectory:YES];

        [panel beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK)
            {
                return;
            }
            NSURL * folderURL = panel.URL;
            if (![folderURL.lastPathComponent isEqualToString:@"Claude"])
            {
                [self showMCPSetupAlert:@"That is not Claude's folder"
                        message:@"Choose the folder named Claude in Library/Application Support. If there is none, "
                                @"install and open the Claude desktop app once." afterSheet:panel];
                return;
            }

            [self addMCPEntry:[MCPServerController desktopServerEntryForPort:port]
                    toURL:[folderURL URLByAppendingPathComponent:@"claude_desktop_config.json"]
                    underKey:@"mcpServers"
                    backupURL:[folderURL URLByAppendingPathComponent:@"claude_desktop_config.macsvg-backup.json"]
                    appName:@"Claude" afterSheet:panel];
        }];
    }];
}

//==================================================================================
//	setUpVSCode:
//==================================================================================

- (IBAction)setUpVSCode:(id)sender
{
    NSUInteger port = [self mcpPortFromPreferencesWindow];

    [self confirmMCPSetupWithTitle:@"Set up Visual Studio Code?"
            message:@"Click Choose Folder and, in the next window, click Set Up with VS Code's User folder "
                    @"shown. macSVG adds itself to mcp.json there and keeps everything else. A backup of "
                    @"the old file is saved beside it."
            copyText:[MCPServerController vsCodeSetupConfigurationForPort:port]
            copiedMessage:@"The setup is on the clipboard. In VS Code, run “MCP: Open User Configuration” and "
                          @"paste it, or add its \"macsvg\" item to the servers already there."
            handler:^{
        NSString * folder = [[self realHomeDirectory]
                stringByAppendingPathComponent:@"Library/Application Support/Code/User"];
        NSOpenPanel * panel = [NSOpenPanel openPanel];
        panel.message = @"Select the User folder in Library/Application Support/Code";
        panel.prompt = @"Set Up";
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.allowsMultipleSelection = NO;
        panel.directoryURL = [NSURL fileURLWithPath:folder isDirectory:YES];

        [panel beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK)
            {
                return;
            }
            NSURL * folderURL = panel.URL;
            if (![folderURL.lastPathComponent isEqualToString:@"User"]
                    || ![folderURL.URLByDeletingLastPathComponent.lastPathComponent isEqualToString:@"Code"])
            {
                [self showMCPSetupAlert:@"That is not VS Code's folder"
                        message:@"Choose the folder named User in Library/Application Support/Code. If there is "
                                @"none, install and open Visual Studio Code once." afterSheet:panel];
                return;
            }

            [self addMCPEntry:[MCPServerController vsCodeServerEntryForPort:port]
                    toURL:[folderURL URLByAppendingPathComponent:@"mcp.json"]
                    underKey:@"servers"
                    backupURL:[folderURL URLByAppendingPathComponent:@"mcp.macsvg-backup.json"]
                    appName:@"VS Code" afterSheet:panel];
        }];
    }];
}

//==================================================================================
//	setUpCodex:
//==================================================================================

- (IBAction)setUpCodex:(id)sender
{
    [self setUpTOMLApp:@"ChatGPT Codex" folderName:@".codex"
            message:@"This also covers the ChatGPT desktop app. Quit both, click Choose Folder and, in the "
                    @"next window, click Set Up with the .codex folder shown. macSVG adds itself to "
                    @"config.toml there and keeps everything else. A backup of the old file is saved beside it."
            missingMessage:@"Choose the folder named .codex in your home folder. If there is none, install and "
                           @"open Codex or the ChatGPT desktop app once."];
}

//==================================================================================
//	setUpGrok:
//==================================================================================

- (IBAction)setUpGrok:(id)sender
{
    [self setUpTOMLApp:@"Grok Build" folderName:@".grok"
            message:@"This is for Grok Build, xAI’s Terminal app, not the Grok chat app. Quit it, click Choose "
                    @"Folder and, in the next window, click Set Up with the .grok folder shown. macSVG adds "
                    @"itself to config.toml there and keeps everything else. A backup of the old file is "
                    @"saved beside it."
            missingMessage:@"Choose the folder named .grok in your home folder. If there is none, install and "
                           @"open Grok Build once."];
}

// Codex and Grok Build keep the same kind of config.toml in their own folder
- (void)setUpTOMLApp:(NSString *)appName folderName:(NSString *)folderName message:(NSString *)message
        missingMessage:(NSString *)missingMessage
{
    NSUInteger port = [self mcpPortFromPreferencesWindow];

    [self confirmMCPSetupWithTitle:[NSString stringWithFormat:@"Set up %@?", appName]
            message:message
            copyText:[MCPServerController tomlSetupConfigurationForPort:port]
            copiedMessage:[NSString stringWithFormat:@"The setup is on the clipboard. Paste it at the end of "
                    @"~/%@/config.toml, replacing any [mcp_servers.macsvg] part already there.", folderName]
            handler:^{
        NSString * folder = [[self realHomeDirectory] stringByAppendingPathComponent:folderName];
        NSOpenPanel * panel = [NSOpenPanel openPanel];
        panel.message = [NSString stringWithFormat:@"Select the %@ folder in your home folder", folderName];
        panel.prompt = @"Set Up";
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.showsHiddenFiles = YES;
        panel.allowsMultipleSelection = NO;
        panel.directoryURL = [NSURL fileURLWithPath:folder isDirectory:YES];

        [panel beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK)
            {
                return;
            }
            NSURL * folderURL = panel.URL;
            if (![folderURL.lastPathComponent isEqualToString:folderName])
            {
                [self showMCPSetupAlert:[NSString stringWithFormat:@"That is not %@'s folder", appName]
                        message:missingMessage afterSheet:panel];
                return;
            }

            NSError * error = nil;
            BOOL added = [MCPClientSetup addTOMLServerEntry:[MCPServerController desktopServerEntryForPort:port]
                    toConfigurationAtURL:[folderURL URLByAppendingPathComponent:@"config.toml"]
                    backupURL:[folderURL URLByAppendingPathComponent:@"config.macsvg-backup.toml"]
                    error:&error];
            [self showMCPSetupResult:added error:error appName:appName afterSheet:panel];
        }];
    }];
}

//==================================================================================
//	setUpAntigravity:
//==================================================================================

- (IBAction)setUpAntigravity:(id)sender
{
    NSUInteger port = [self mcpPortFromPreferencesWindow];

    [self confirmMCPSetupWithTitle:@"Set up Google Antigravity?"
            message:@"Quit Antigravity, click Choose Folder and, in the next window, click Set Up with the "
                    @".gemini folder shown. macSVG adds itself to config/mcp_config.json there and keeps "
                    @"everything else. A backup of the old file is saved beside it."
            copyText:[MCPServerController desktopSetupConfigurationForPort:port]
            copiedMessage:@"The setup is on the clipboard. Add its \"macsvg\" item to "
                          @"~/.gemini/config/mcp_config.json."
            handler:^{
        NSString * folder = [[self realHomeDirectory] stringByAppendingPathComponent:@".gemini"];
        NSOpenPanel * panel = [NSOpenPanel openPanel];
        panel.message = @"Select the .gemini folder in your home folder";
        panel.prompt = @"Set Up";
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.showsHiddenFiles = YES;
        panel.allowsMultipleSelection = NO;
        panel.directoryURL = [NSURL fileURLWithPath:folder isDirectory:YES];

        [panel beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK)
            {
                return;
            }
            NSURL * folderURL = panel.URL;
            if (![folderURL.lastPathComponent isEqualToString:@".gemini"])
            {
                [self showMCPSetupAlert:@"That is not Google Antigravity's folder"
                        message:@"Choose the folder named .gemini in your home folder. If there is none, install "
                                @"and open Antigravity once." afterSheet:panel];
                return;
            }

            // the config folder is not there until something has been put in it
            NSURL * configFolderURL = [folderURL URLByAppendingPathComponent:@"config" isDirectory:YES];
            NSError * error = nil;
            if (![[NSFileManager defaultManager] createDirectoryAtURL:configFolderURL
                    withIntermediateDirectories:YES attributes:nil error:&error])
            {
                [self showMCPSetupResult:NO error:error appName:@"Google Antigravity" afterSheet:panel];
                return;
            }

            [self addMCPEntry:[MCPServerController desktopServerEntryForPort:port]
                    toURL:[configFolderURL URLByAppendingPathComponent:@"mcp_config.json"]
                    underKey:@"mcpServers"
                    backupURL:[configFolderURL URLByAppendingPathComponent:@"mcp_config.macsvg-backup.json"]
                    appName:@"Google Antigravity" afterSheet:panel];
        }];
    }];
}

- (IBAction)showApprovedScripts:(id)sender
{
    [ApprovedScriptsList showOnWindow:self.macSVGPreferencesWindow];
}

- (NSUInteger)mcpPortFromPreferencesWindow
{
    NSInteger port = self.mcpServerPortTextField.integerValue;
    if ((port <= 0) || (port > 65535))
    {
        port = [MCPServerController port];
    }
    return port;
}

// NSHomeDirectory() is the sandbox container
- (NSString *)realHomeDirectory
{
    struct passwd * account = getpwuid(getuid());
    return account ? @(account->pw_dir) : NSHomeDirectory();
}

// Alerts and panels are sheets, because a separate one would end the Settings window's modal loop
- (void)confirmMCPSetupWithTitle:(NSString *)title message:(NSString *)message copyText:(NSString *)copyText
        copiedMessage:(NSString *)copiedMessage handler:(void (^)(void))handler
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:[title hasSuffix:@"Claude Code?"] ? @"Choose File…" : @"Choose Folder…"];
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Copy Instead"];

    [alert beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
        [alert.window orderOut:nil];
        if (response == NSAlertFirstButtonReturn)
        {
            handler();
        }
        else if (response == NSAlertThirdButtonReturn)
        {
            [self copyMCPText:copyText message:copiedMessage];
        }
    }];
}

- (void)showMCPSetupAlert:(NSString *)title message:(NSString *)message afterSheet:(NSWindow *)sheet
{
    [sheet orderOut:nil];
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = message;
    [alert beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:nil];
}

- (void)addMCPEntry:(NSDictionary *)entry toURL:(NSURL *)configURL underKey:(NSString *)serversKey
        backupURL:(NSURL *)backupURL appName:(NSString *)appName afterSheet:(NSWindow *)sheet
{
    NSError * error = nil;
    BOOL added = [MCPClientSetup addServerEntry:entry underKey:serversKey toConfigurationAtURL:configURL
            backupURL:backupURL error:&error];
    [self showMCPSetupResult:added error:error appName:appName afterSheet:sheet];
}

- (void)showMCPSetupResult:(BOOL)added error:(NSError *)error appName:(NSString *)appName afterSheet:(NSWindow *)sheet
{
    if (added)
    {
        NSString * message = [NSString stringWithFormat:@"Click OK in Settings, keep macSVG open, then open %@.", appName];
        [self showMCPSetupAlert:[NSString stringWithFormat:@"%@ is set up", appName] message:message afterSheet:sheet];
    }
    else
    {
        [self showMCPSetupAlert:@"Setup did not finish" message:error.localizedDescription ?: @"" afterSheet:sheet];
    }
}

//==================================================================================
//	restoreMCPInstructions:
//==================================================================================

// takes effect with OK, like the rest of the window
- (IBAction)restoreMCPInstructions:(id)sender
{
    self.mcpInstructionsTextView.string = [MCPServerController defaultInstructions];
}

//==================================================================================
//	showMCPToken:
//==================================================================================

// For AI apps that have no button of their own, or that ask the user for the token
- (IBAction)showMCPToken:(id)sender
{
    NSUInteger port = [self mcpPortFromPreferencesWindow];
    NSString * token = [MCPServerController token];
    NSDictionary * entry = [MCPServerController desktopServerEntryForPort:port];

    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = @"macSVG’s MCP token";
    alert.informativeText = @"If an AI app asks for the token, click Copy Token and paste it there. To give the app "
            @"everything it needs at once, click Copy Setup. The token is private: share it only with AI apps "
            @"you want to use macSVG.";
    alert.accessoryView = [self mcpDetailsViewWithRows:@[
            @[@"Token:", token],
            @[@"Command:", entry[@"command"]],
            @[@"Arguments:", [entry[@"args"] componentsJoinedByString:@" "]]]];
    [alert addButtonWithTitle:@"Copy Token"];
    [alert addButtonWithTitle:@"Done"].keyEquivalent = @"\e";
    [alert addButtonWithTitle:@"Copy Setup"];

    [alert beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
        [alert.window orderOut:nil];
        if (response == NSAlertFirstButtonReturn)
        {
            [self copyMCPText:token message:@"The token is on the clipboard. Paste it into your AI app."];
        }
        else if (response == NSAlertThirdButtonReturn)
        {
            [self copyMCPText:[MCPServerController desktopSetupConfigurationForPort:port]
                    message:@"The setup, with the token, is on the clipboard. Paste it into your AI app’s MCP "
                            @"settings, or into its chat if the app offers to set up macSVG for you."];
        }
    }];
}

// Labels and selectable values, in two columns
- (NSView *)mcpDetailsViewWithRows:(NSArray<NSArray<NSString *> *> *)rows
{
    NSMutableArray * views = [NSMutableArray array];
    for (NSArray<NSString *> * row in rows)
    {
        NSTextField * label = [NSTextField labelWithString:row[0]];
        NSTextField * value = [NSTextField wrappingLabelWithString:row[1]];
        value.font = [NSFont monospacedSystemFontOfSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];
        value.lineBreakMode = NSLineBreakByCharWrapping;
        value.accessibilityLabel = row[0];
        [value.widthAnchor constraintEqualToConstant:360].active = YES;
        value.preferredMaxLayoutWidth = 360;
        [views addObject:@[label, value]];
    }

    NSGridView * grid = [NSGridView gridViewWithViews:views];
    grid.rowSpacing = 6;
    grid.columnSpacing = 8;
    [grid columnAtIndex:0].xPlacement = NSGridCellPlacementTrailing;
    grid.frame = NSMakeRect(0, 0, grid.fittingSize.width, grid.fittingSize.height);
    return grid;
}

- (void)copyMCPText:(NSString *)text message:(NSString *)message
{
    NSPasteboard * pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:text forType:NSPasteboardTypeString];
    [self showMCPSetupAlert:@"Copied" message:message afterSheet:nil];
}

//==================================================================================
//	resetMCPToken:
//==================================================================================

- (IBAction)resetMCPToken:(id)sender
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = @"Reset the MCP token?";
    alert.informativeText = @"AI apps set up with the current token will stop working until you set them up "
            @"again. Set them up again from here. This takes effect now, even if you click Cancel "
            @"in Settings.";
    [alert addButtonWithTitle:@"Reset Token"];
    [alert addButtonWithTitle:@"Cancel"];

    // a sheet, because a separate alert's result would end the Settings window's modal loop
    [alert beginSheetModalForWindow:self.macSVGPreferencesWindow completionHandler:^(NSModalResponse response) {
        if (response == NSAlertFirstButtonReturn)
        {
            [MCPServerController resetToken];
            [self enableMCPServer];
        }
    }];
}

//==================================================================================
//	enableMCPServer
//==================================================================================

- (void)enableMCPServer
{
    [self.mcpServerController stop];

    // nil unless the user has turned it on in the preferences
    self.mcpServerController = [MCPServerController serverIfEnabled];

    // for the indicator in the document windows
    [[NSNotificationCenter defaultCenter] postNotificationName:@"MCPServerStatusDidChange" object:self];
}

//==================================================================================
//	cancelMacSVGPreferences:
//==================================================================================

- (IBAction)cancelMacSVGPreferences:(id)sender
{
    [NSApp stopModalWithCode:NSModalResponseAbort];
}

//==================================================================================
//	saveMacSVGPreferences:
//==================================================================================

- (IBAction)saveMacSVGPreferences:(id)sender
{
    [NSApp stopModalWithCode:NSModalResponseStop];
}

//==================================================================================
//	enableHTTPServer
//==================================================================================

- (void)enableHTTPServer
{
    [self.webServerController stopProcessing];
    self.webServerController = NULL;
 
    BOOL enableHTTPServer = [[NSUserDefaults standardUserDefaults] boolForKey:@"EnableHTTPServer"];
   
    if (enableHTTPServer == YES)
    {
        self.webServerController = [[WebServerController alloc] init];
    }
}

//==================================================================================
//	updateHTTPServerSettings
//==================================================================================

- (void)updateHTTPServerSettings
{
    NSArray * windowsArray = [NSApplication sharedApplication].orderedWindows;
    
    for (NSWindow * aWindow in windowsArray)
    {
        NSWindowController * aWindowController = aWindow.windowController;
        
        if ([aWindowController isKindOfClass:[MacSVGDocumentWindowController class]] == YES)
        {
            MacSVGDocumentWindowController * macSVGDocumentWindowController = (MacSVGDocumentWindowController *)aWindowController;
            [macSVGDocumentWindowController showWebBrowserPreviewURL];
        }
    }
}

//==================================================================================
//	openUntitledMacSVGDocument
//==================================================================================

- (IBAction)openUntitledMacSVGDocument:(id)sender
{
    NSError * docError = NULL;
    
    self.svgDocumentPrototypeName = @"Untitled";
    self.svgDocumentPrototypeExtension = @"svg";
    
    MacSVGDocumentController * svgDocumentController = [NSDocumentController sharedDocumentController];
    
    MacSVGDocument * macSVGDocument = [svgDocumentController
            openUntitledDocumentAndDisplay:YES error:&docError];

	if (macSVGDocument == NULL)
	{
		NSLog(@"OpenUntitledMacSVGDocument failed");
	}
}

//==================================================================================
//	openUntitledSVGBannerDocument
//==================================================================================

- (IBAction)openUntitledSVGBannerDocument:(id)sender
{
    NSError * docError = NULL;
    
    self.svgDocumentPrototypeName = @"Untitled-Banner";
    self.svgDocumentPrototypeExtension = @"svg";
    
    MacSVGDocument * macSVGDocument = [[NSDocumentController sharedDocumentController]
            openUntitledDocumentAndDisplay:YES error:&docError];

	if (macSVGDocument == NULL)
	{
		NSLog(@"openUntitledSVGBannerDocument failed");
	}
}

//==================================================================================
//	openUntitledMacSVGXHTMLDocument
//==================================================================================

- (IBAction)openUntitledMacSVGXHTMLDocument:(id)sender
{
    NSError * docError = NULL;

    self.svgDocumentPrototypeName = @"Untitled";
    self.svgDocumentPrototypeExtension = @"xhtml";
    
    MacSVGDocument * macSVGDocument = [[NSDocumentController sharedDocumentController]
            openUntitledDocumentAndDisplay:YES error:&docError];

	if (macSVGDocument == NULL)
	{
		NSLog(@"openUntitledMacSVGXHTMLDocument failed");
	}
}

//==================================================================================
//	openUntitledMacSVGXHTMLBanner
//==================================================================================

- (IBAction)openUntitledMacSVGXHTMLBanner:(id)sender
{
    NSError * docError = NULL;

    self.svgDocumentPrototypeName = @"Untitled-Banner";
    self.svgDocumentPrototypeExtension = @"xhtml";
    
    MacSVGDocumentController * macSVGDocumentController = [NSDocumentController sharedDocumentController];
    MacSVGDocument * macSVGDocument = [macSVGDocumentController
            openUntitledDocumentAndDisplay:YES error:&docError];

	if (macSVGDocument == NULL)
	{
		NSLog(@"openUntitledMacSVGXHTMLBanner failed");
	}
}

//==================================================================================
//	openMacSVGDocumentWithNetworkConnection:
//==================================================================================

- (IBAction)openMacSVGDocumentWithNetworkConnection:(id)sender
{
    [networkConnectionManager openMacSVGDocumentWithNetworkConnection:self];
}

//==================================================================================
//	saveMacSVGDocumentWithNetworkConnection:
//==================================================================================

- (IBAction)saveMacSVGDocumentWithNetworkConnection:(id)sender;
{
    MacSVGDocumentWindowController * macSVGDocumentWindowController =
            [self findFrontmostMacSVGWindowController];
    MacSVGDocument * macSVGDocument = macSVGDocumentWindowController.document;
    
    NSMutableDictionary * networkConnectionDictionary = [NSMutableDictionary dictionary];

    /*
    NSString * networkAccessMethod = [networkConnectionDictionary objectForKey:@"connectionType"];
    NSString * hostNameString = [networkConnectionDictionary objectForKey:@"hostName"];
    //NSString * portNumberString = [networkConnectionDictionary objectForKey:@"portNumber"];
    NSString * userNameString = [networkConnectionDictionary objectForKey:@"userName"];
    NSString * passwordString = [networkConnectionDictionary objectForKey:@"password"];
    NSString * urlFilePath = [networkConnectionDictionary objectForKey:@"urlFilePath"];
    */
    
    BOOL result = [networkConnectionManager saveAsDocument:macSVGDocument
        networkConnectionDictionary:networkConnectionDictionary];
    
    if (result == false)
    {
    }
}

//==================================================================================
//	openUntitledTextDocument
//==================================================================================

- (IBAction)openUntitledTextDocument:(id)sender
{
    TextDocument * textDocument = [TextDocument new];
    [textDocument makeWindowControllers];
    [[NSDocumentController sharedDocumentController] addDocument: textDocument];
    [textDocument showWindows];

    TextDocumentWindowController * aTextDocumentWindowController = 
            textDocument.textDocumentWindowController;

    NSWindow * aWindow = aTextDocumentWindowController.window;
    #pragma unused(aWindow)
    [aTextDocumentWindowController showWindow:self];
    
	if (textDocument == NULL)
	{
		NSLog(@"OpenUntitledTextDocument failed");
	}
}

//==================================================================================
//	applicationOpenUntitledFile
//==================================================================================

- (BOOL)applicationOpenUntitledFile:(NSApplication *)theApplication
{
    //[self openUntitledMacSVGDocument:theApplication];
    
    [self createNewMacSVGDocument:self];
    
    return YES;
}

//==================================================================================
//	webKitInterface
//==================================================================================

-(WebKitInterface *)webKitInterface
{
    return webKitInterface;
}

//==================================================================================
//	networkConnectionManager
//==================================================================================

- (NetworkConnectionManager *)networkConnectionManager
{
    return networkConnectionManager;
}

//==================================================================================
//	webKitInterface
//==================================================================================

-(void)loadDocumentationDictionary
{
    //NSString *errorDesc = nil;
    NSError *plistError = nil;
    NSPropertyListFormat format;

    NSBundle *thisBundle = [NSBundle bundleForClass:[self class]];
    NSString * plistPath = [thisBundle pathForResource:@"DocumentationLinks" ofType:@"plist"];
    
    NSData *plistXML = [[NSFileManager defaultManager] contentsAtPath:plistPath];
    
    //NSDictionary * tempDictionary1 = (NSDictionary *)[NSPropertyListSerialization
    //        propertyListFromData:plistXML
    //        mutabilityOption:NSPropertyListMutableContainersAndLeaves
    //        format:&format
    //        errorDescription:&errorDesc];
    
    NSDictionary * tempDictionary = (NSDictionary *)[NSPropertyListSerialization propertyListWithData:plistXML options:NSPropertyListMutableContainersAndLeaves format:&format error:&plistError];
    
    if (!tempDictionary)
    {
        NSString * errorDesc = plistError.localizedDescription;
    
        NSLog(@"Error reading plist: %@, format: %lu", errorDesc, format);
    }
    else
    {
        self.documentationDictionary = tempDictionary;
    }
}

// -------------------------------------------------------------------------------
//  addLibraryDocumentationMenu
// -------------------------------------------------------------------------------

// Adds a "JavaScript Library Documentation" submenu to the Help menu, with the official
// documentation of the libraries the Script Element Editor can insert.  The links are pinned to
// the library versions the editor inserts where the library's site has versioned documentation
// (SVG.js 3.2, Anime.js 3.2.2; the Anime.js site itself now documents version 4).

- (void)addLibraryDocumentationMenu
{
    NSMenu * helpMenu = NSApp.helpMenu;
    if (helpMenu == NULL)
    {
        return;
    }
    if ([helpMenu itemWithTitle:@"JavaScript Library Documentation"] != NULL)
    {
        return;
    }

    NSArray * entries = @[
        @[@"SVG.js 3.2 Documentation", @"https://svgjs.dev/docs/3.2/"],
        @[@"GSAP 3 Documentation", @"https://gsap.com/docs/v3/"],
        @[@"D3 Documentation", @"https://d3js.org/"],
        @[@"Anime.js 3.2 Documentation (GitHub)", @"https://github.com/juliangarnier/anime/tree/v3.2.2/documentation"],
        @[@"Snap.svg Documentation", @"http://snapsvg.io/docs/"],
        @[@"-", @""],
        @[@"MDN JavaScript Reference", @"https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference"],
        @[@"MDN SVG Reference", @"https://developer.mozilla.org/en-US/docs/Web/SVG"]
    ];

    NSMenu * submenu = [[NSMenu alloc] initWithTitle:@"JavaScript Library Documentation"];
    for (NSArray * entry in entries)
    {
        if ([entry[0] isEqualToString:@"-"])
        {
            [submenu addItem:[NSMenuItem separatorItem]];
            continue;
        }
        NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:entry[0]
                action:@selector(launchLibraryDocumentation:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = entry[1];
        item.toolTip = entry[1];
        [submenu addItem:item];
    }

    NSMenuItem * parentItem = [[NSMenuItem alloc] initWithTitle:@"JavaScript Library Documentation" action:NULL keyEquivalent:@""];
    parentItem.submenu = submenu;

    // put it after "SRU.edu SVG Animation with Javascript" (the last scripting link), else at the end
    NSInteger insertIndex = [helpMenu indexOfItemWithTitle:@"SRU.edu SVG Animation with Javascript"];
    insertIndex = (insertIndex >= 0) ? (insertIndex + 1) : helpMenu.numberOfItems;
    [helpMenu insertItem:parentItem atIndex:insertIndex];
}

// Names in the SVG 1.1 DTD that have no page of their own on MDN (checked on December 23, 2026), so
// Look Up does not offer one. Its MDN search finds what there is, such as the events for onclick.

- (NSSet *)svgNamesWithoutMDNPage
{
    static NSSet * names = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [NSSet setWithArray:@[
            @"Attribute/color-profile", @"Attribute/color-rendering", @"Attribute/contentScriptType",
            @"Attribute/contentStyleType", @"Attribute/enable-background",
            @"Attribute/externalResourcesRequired", @"Attribute/filterRes", @"Attribute/format",
            @"Attribute/glyphRef", @"Attribute/local", @"Attribute/offset", @"Attribute/onabort",
            @"Attribute/onactivate", @"Attribute/onbegin", @"Attribute/onclick", @"Attribute/onend",
            @"Attribute/onerror", @"Attribute/onfocusin", @"Attribute/onfocusout", @"Attribute/onload",
            @"Attribute/onmousedown", @"Attribute/onmousemove", @"Attribute/onmouseout",
            @"Attribute/onmouseover", @"Attribute/onmouseup", @"Attribute/onrepeat", @"Attribute/onresize",
            @"Attribute/onscroll", @"Attribute/onunload", @"Attribute/onzoom", @"Attribute/rendering-intent",
            @"Attribute/requiredExtensions", @"Attribute/title", @"Attribute/viewTarget",
            @"Attribute/xlink:actuate", @"Attribute/xlink:role", @"Attribute/xml:base", @"Attribute/xmlns",
            @"Attribute/xmlns:xlink", @"Element/altGlyph", @"Element/altGlyphDef", @"Element/altGlyphItem",
            @"Element/color-profile"
        ]];
    });
    return names;
}

- (void)launchLibraryDocumentation:(id)sender
{
    NSString * urlString = [(NSMenuItem *)sender representedObject];
    NSURL * url = (urlString.length > 0) ? [NSURL URLWithString:urlString] : NULL;
    if (url != NULL)
    {
        [[NSWorkspace sharedWorkspace] openURL:url];
    }
}

// -------------------------------------------------------------------------------
//  openUserGuide:
//  Help > macSVG User Guide opens the User Guide on macsvg.org in the default web browser.
//  (There is no built-in Help Book any more; the website is the maintained documentation.)
// -------------------------------------------------------------------------------

- (IBAction)openUserGuide:(id)sender
{
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://macsvg.org/user-guide/"]];
}

// -------------------------------------------------------------------------------
//  launchWebBrowserDocument
// -------------------------------------------------------------------------------

- (IBAction)launchWebBrowserDocument:(id)sender
{
    if ([sender isKindOfClass:[NSMenuItem class]] == YES)
    {
        NSMenuItem * menuItem = sender;
        
        NSString * itemTitle = menuItem.title;
        
        NSString * urlString = (self.documentationDictionary)[itemTitle];

        if (urlString != NULL)
        {
            [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:urlString]];        // launch default web browser, usually Safari
        }
    }
}

// -------------------------------------------------------------------------------
//  selectAll
// -------------------------------------------------------------------------------

- (IBAction)selectAll:(id)sender
{
    NSWindow * keyWindow = NSApp.keyWindow;
    NSWindowController * windowController = keyWindow.windowController;
    
    if ([windowController isKindOfClass:[MacSVGDocumentWindowController class]] == YES)
    {
        MacSVGDocumentWindowController * svgDocumentWindowController =
                (MacSVGDocumentWindowController *)windowController;
        id firstReponder = keyWindow.firstResponder;
        
        BOOL svgWebViewFound = NO;
        NSView * findSuperView = [firstReponder superview];
        while (findSuperView != NULL)
        {
            if (findSuperView == (NSView *)svgDocumentWindowController.svgWebKitController.svgWebView)
            {
                svgWebViewFound = YES;
                break;
            }
            else
            {
                findSuperView = findSuperView.superview;
            }
        }
        
        if (svgWebViewFound == YES)
        {
           firstReponder = svgDocumentWindowController.xmlOutlineController.xmlOutlineView;
        }
        [firstReponder selectAll:sender];
    }
    else
    {
        id firstReponder = keyWindow.firstResponder;
        [firstReponder selectAll:sender];
    }
}

// -------------------------------------------------------------------------------
//  deselectAll
// -------------------------------------------------------------------------------

- (IBAction)deselectAll:(id)sender
{
    [self selectNone:sender];
}

// -------------------------------------------------------------------------------
//  selectNone
// -------------------------------------------------------------------------------

- (IBAction)selectNone:(id)sender
{
    NSWindow * keyWindow = NSApp.keyWindow;
    NSWindowController * windowController = keyWindow.windowController;
    
    if ([windowController isKindOfClass:[MacSVGDocumentWindowController class]] == YES)
    {
        MacSVGDocumentWindowController * svgDocumentWindowController =
                (MacSVGDocumentWindowController *)windowController;
        id firstReponder = keyWindow.firstResponder;
        
        BOOL svgWebViewFound = NO;

        // 20160627 check for firstResponder is a view class
        if ([firstReponder isKindOfClass:[NSView class]] == YES)
        {
            NSView * findSuperView = [firstReponder superview];
            while (findSuperView != NULL)
            {
                if (findSuperView == (NSView *)svgDocumentWindowController.svgWebKitController.svgWebView)
                {
                    svgWebViewFound = YES;
                    break;
                }
                else
                {
                    findSuperView = findSuperView.superview;
                }
            }
        }
        
        if (svgWebViewFound == YES)
        {
           firstReponder = svgDocumentWindowController.xmlOutlineController.xmlOutlineView;
        }
        
        // 20160627 check for firstResponder is a view class
        if ([firstReponder respondsToSelector:@selector(selectNone:)] == YES)
        {
            [firstReponder selectNone:sender];
        }
    }
    else
    {
        id firstReponder = keyWindow.firstResponder;
        //[firstReponder selectNone:sender];
        if ([firstReponder respondsToSelector:@selector(selectNone:)] == YES)
        {
            [firstReponder selectNone:sender];
        }
    }
}

//==================================================================================
//	findFrontmostMacSVGWindowController
//==================================================================================

- (MacSVGDocumentWindowController *)findFrontmostMacSVGWindowController
{
    MacSVGDocumentWindowController * result = NULL;
    
    NSArray * windowsArray = [NSApplication sharedApplication].orderedWindows;
    
    for (NSWindow * aWindow in windowsArray)
    {
        NSWindowController * aWindowController = aWindow.windowController;
        
        if ([aWindowController isKindOfClass:[MacSVGDocumentWindowController class]] == YES)
        {
            result = (MacSVGDocumentWindowController *)aWindowController;
            break;
        }
    }
    
    return result;
}

//==================================================================================
// showWebKitInspectorAction:
//==================================================================================

- (IBAction)showWebKitInspectorAction:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController != NULL)
    {
        [aMacSVGDocumentWindowController.svgWebKitController showWebKitInspectorAction:sender];
    }
}

//==================================================================================
// detachWebKitInspectorAction:
//==================================================================================

- (IBAction)detachWebKitInspectorAction:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController != NULL)
    {
        [aMacSVGDocumentWindowController.svgWebKitController detachWebKitInspectorAction:sender];
    }
}

//==================================================================================
// disableJavaScriptAction:
//==================================================================================

- (IBAction)disableJavaScriptAction:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController != NULL)
    {
        [aMacSVGDocumentWindowController.svgWebKitController disableJavaScriptAction:sender];
    }
    
    if (aMacSVGDocumentWindowController.svgWebKitController.javaScriptIsDisabled == YES)
    {
        self.disableJavasScriptMenuItem.title = @"Enable JavaScript";
    }
    else
    {
        self.disableJavasScriptMenuItem.title = @"Disable JavaScript";
    }
}

//==================================================================================
// enableJavaScriptProfilingAction:
//==================================================================================

- (IBAction)enableJavaScriptProfilingAction:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController != NULL)
    {
        [aMacSVGDocumentWindowController.svgWebKitController enableJavaScriptProfilingAction:sender];
    }
}

//==================================================================================
// enableTimelineProfilingAction:
//==================================================================================

- (IBAction)enableTimelineProfilingAction:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController != NULL)
    {
        [aMacSVGDocumentWindowController.svgWebKitController enableTimelineProfilingAction:sender];
    }
}

//==================================================================================
// startDebuggingJavaScriptAction:
//==================================================================================

- (IBAction)startDebuggingJavaScriptAction:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController != NULL)
    {
        [aMacSVGDocumentWindowController.svgWebKitController startDebuggingJavaScriptAction:sender];
    }
}

//==================================================================================
// startProfilingJavaScriptAction:
//==================================================================================

- (IBAction)startProfilingJavaScriptAction:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController != NULL)
    {
        [aMacSVGDocumentWindowController.svgWebKitController startProfilingJavaScriptAction:sender];
    }
}

//==================================================================================
// generateCoreGraphicsCode:
//==================================================================================

- (IBAction)generateCoreGraphicsCode:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    [aMacSVGDocumentWindowController generateCoreGraphicsCode:sender];
}

//==================================================================================
// generateHTML5Video:
//==================================================================================

- (IBAction)generateHTML5Video:(id)sender;

{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    [aMacSVGDocumentWindowController generateHTML5Video:sender];
}

//==================================================================================
// generateAnimatedGIF:
//==================================================================================

- (IBAction)generateAnimatedGIF:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    [aMacSVGDocumentWindowController generateAnimatedGIF:sender];
}

//==================================================================================
// export length commands
//==================================================================================

- (IBAction)setExportLength:(id)sender
{
    [[self findFrontmostMacSVGWindowController] setExportLength:sender];
}

- (IBAction)setExportLengthToEstimatedLoop:(id)sender
{
    [[self findFrontmostMacSVGWindowController] setExportLengthToEstimatedLoop:sender];
}

- (IBAction)clearExportLength:(id)sender
{
    [[self findFrontmostMacSVGWindowController] clearExportLength:sender];
}

//==================================================================================
// showElementIDTools:
//==================================================================================

- (IBAction)showElementIDTools:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    [aMacSVGDocumentWindowController showElementIDTools:sender];
}

//==================================================================================
// JavaScript utilities
//==================================================================================

- (IBAction)showUtilitiesWindow:(id)sender
{
    [[JSUtilityManagerController sharedController] showManagerWindow];
}

- (IBAction)showAnimationHelper:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController == NULL)
    {
        NSBeep();
        return;
    }
    [aMacSVGDocumentWindowController showAnimationHelper:sender];
}

- (IBAction)showFilterGenerator:(id)sender
{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    if (aMacSVGDocumentWindowController == NULL)
    {
        NSBeep();
        return;
    }
    [aMacSVGDocumentWindowController showFilterGenerator:sender];
}

//==================================================================================
// exportImages:
//==================================================================================

- (IBAction)exportImages:(id)sender;

{
    MacSVGDocumentWindowController * aMacSVGDocumentWindowController = [self findFrontmostMacSVGWindowController];
    [aMacSVGDocumentWindowController exportImages:sender];
}

//==================================================================================
//	openUntitledSVGExample:
//==================================================================================

- (IBAction)browseSVGExamples:(id)sender
{
    self.svgExampleSearchField.stringValue = @"";

    [self buildSvgTestSuiteExamplesArray];
    [self buildMacSVGExamplesArray];
    
    [self.svgExampleTableView deselectAll:self];
    
    [self.svgExampleTableView reloadData];
    
    if ((self.filteredSvgExamplesArray).count > 0)
    {
        NSIndexSet * firstRowIndexSet = [NSIndexSet indexSetWithIndex:0];
        [self.svgExampleTableView selectRowIndexes:firstRowIndexSet byExtendingSelection:NO];
    }
    
    [self showSelectedSVGExample];

    NSModalSession session = [NSApp beginModalSessionForWindow:self.browseSVGExamplesWindow];
    //NSInteger result = NSRunContinuesResponse;
    NSInteger result = NSModalResponseContinue;

    while (result == NSModalResponseContinue)
    {
        //run the modal session
        //once the modal window finishes, it will return a different result and break out of the loop
        result = [NSApp runModalSession:session];

        //this gives the main run loop some time so your other code processes
        [[NSRunLoop currentRunLoop] limitDateForMode:NSDefaultRunLoopMode];

        //do some other non-intensive task if necessary
    }

    [NSApp endModalSession:session];

    [(self.svgExampleWebView).mainFrame loadHTMLString:@"" baseURL:NULL];

    [self.browseSVGExamplesWindow orderOut:self];
}

//==================================================================================
//	cancelUntitledSVGExample:
//==================================================================================

- (IBAction)cancelUntitledSVGExample:(id)sender
{
    [NSApp stopModalWithCode:NSModalResponseAbort];
}

//==================================================================================
//	loadUntitledSVGExample:
//==================================================================================

- (IBAction)loadUntitledSVGExample:(id)sender
{
    [NSApp stopModalWithCode:NSModalResponseStop];
    
    NSError * docError = NULL;
    
    self.svgDocumentPrototypeName = @"Untitled";
    self.svgDocumentPrototypeExtension = @"svg";
    
    MacSVGDocumentController * macSVGDocumentController = [NSDocumentController sharedDocumentController];
    
    MacSVGDocument * macSVGDocument = [macSVGDocumentController
            openUntitledDocumentAndDisplay:NO error:&docError];

    NSInteger selectedRow = (self.svgExampleTableView).selectedRow;
    
    NSDictionary * exampleDictionary = (self.filteredSvgExamplesArray)[selectedRow];

    NSString * popUpTitle = self.svgExamplePopUpButton.title;
    NSArray * selectedExamplesArray = self.macSVGExamplesArray;
    if ([popUpTitle isEqualToString:@"SVG Test Suite"])
    {
        selectedExamplesArray = self.testSuiteArray;
    }
    
    NSString * pathString = exampleDictionary[@"path"];
    
    NSData * svgXmlData = [NSData dataWithContentsOfFile:pathString];

    BOOL result = [macSVGDocument readFromData:svgXmlData
            ofType:@"svg" error:&docError];
    
    if (result == YES)
    {
        NSXMLDocument * xmlDocument = macSVGDocument.svgXmlDocument;
    
        NSXMLElement * rootElement = [xmlDocument rootElement];
    
        if (selectedExamplesArray == self.testSuiteArray)
        {
            NSXMLNode * xrefBaseAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            xrefBaseAttributeNode.name = @"xml:base";
            xrefBaseAttributeNode.stringValue = @"http://www.w3.org/Graphics/SVG/Test/20110816/svg/";
            [rootElement addAttribute:xrefBaseAttributeNode];
            
            NSXMLNode * widthAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            widthAttributeNode.name = @"width";
            widthAttributeNode.stringValue = @"480px";
            [rootElement addAttribute:widthAttributeNode];

            NSXMLNode * heightAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            heightAttributeNode.name = @"height";
            heightAttributeNode.stringValue = @"360px";
            [rootElement addAttribute:heightAttributeNode];

            NSString * xpathQuery = @"//font-face-uri[@xlink:href=\"../resources/SVGFreeSans.svg#ascii\"]";
            NSError * error = NULL;
            NSArray * resultArray = [rootElement nodesForXPath:xpathQuery error:&error];
            for (NSXMLElement * resultElement in resultArray)
            {
                NSXMLNode * xlinkHrefAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                xlinkHrefAttributeNode.name = @"xlink:href";
                xlinkHrefAttributeNode.stringValue = @"http://www.w3.org/Graphics/SVG/Test/20110816/resources/SVGFreeSans.svg";
                [resultElement addAttribute:xlinkHrefAttributeNode];
            }
        }

        macSVGDocument.fileNameExtension = @"svg";
        
        [macSVGDocument makeWindowControllers];
        [macSVGDocument showWindows];

        if (selectedExamplesArray == self.testSuiteArray)
        {
            macSVGDocument.macSVGDocumentWindowController.toolSettings.showCheckerboardBackground = NO;
        }
        else
        {
            macSVGDocument.macSVGDocumentWindowController.toolSettings.showCheckerboardBackground = YES;
        }
    }
}

//==================================================================================
//	numberOfRowsInTableView
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return (self.filteredSvgExamplesArray).count;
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
//	tableView:objectValueForTableColumn:rowIndex
//==================================================================================

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex
{
    NSDictionary * exampleDictionary = (self.filteredSvgExamplesArray)[rowIndex];
    
    id objectValue = exampleDictionary[@"title"];

    return objectValue;
}

//==================================================================================
//	tableViewSelectionDidChange:
//==================================================================================

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
    id notificationObject = aNotification.object;
    
    if (notificationObject == self.svgExampleTableView)
    {
        [self showSelectedSVGExample];
    }
}

//==================================================================================
//	showSelectedSVGExample
//==================================================================================

- (void)showSelectedSVGExample
{
    NSString * popUpTitle = self.svgExamplePopUpButton.title;
    NSArray * selectedExamplesArray = self.macSVGExamplesArray;
    if ([popUpTitle isEqualToString:@"SVG Test Suite"])
    {
        selectedExamplesArray = self.testSuiteArray;
    }

    NSInteger selectedRow = (self.svgExampleTableView).selectedRow;
    
    if (selectedRow >= 0)
    {
        if (selectedRow < (self.filteredSvgExamplesArray).count)
        {
            [self.svgExampleWebView setMaintainsBackForwardList:NO];

            NSDictionary * exampleDictionary = (self.filteredSvgExamplesArray)[selectedRow];

            NSString * pathString = exampleDictionary[@"path"];
            NSAttributedString * descriptionString = exampleDictionary[@"description"];
            
            NSData * xmlData = [NSData dataWithContentsOfFile:pathString];

            NSError * xmlError = NULL;
            NSXMLDocument * xmlDocument = [[NSXMLDocument alloc] initWithData:xmlData options:0 error:&xmlError];

            NSXMLElement * rootElement = [xmlDocument rootElement];

            if (selectedExamplesArray == self.testSuiteArray)
            {
                NSXMLNode * namespace = [NSXMLNode namespaceWithName:@"d"
                                          stringValue:@"http://www.w3.org/2000/02/svg/testsuite/description/"];
                [rootElement addNamespace:namespace];
                
                NSXMLNode * xrefBaseAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
                xrefBaseAttributeNode.name = @"xml:base";
                xrefBaseAttributeNode.stringValue = @"http://www.w3.org/Graphics/SVG/Test/20110816/svg/";
                [rootElement addAttribute:xrefBaseAttributeNode];
            }
            
            NSData * xmlData2 = xmlDocument.XMLData;

            [(self.svgExampleWebView).mainFrame loadData:xmlData2
                    MIMEType:@"image/svg+xml"
                    textEncodingName:@"UTF-8" 
                    baseURL:NULL];
            
            [(self.svgExampleTextView).textStorage setAttributedString:descriptionString];
        }
    }
}

//==================================================================================
//	svgExamplePopUpButtonAction
//==================================================================================

- (IBAction)svgExamplePopUpButtonAction:(id)sender
{
    NSString * popUpTitle = self.svgExamplePopUpButton.title;
    if ([popUpTitle isEqualToString:@"SVG Test Suite"])
    {
        [self searchSVGExamplesInArray:self.testSuiteArray];
    }
    else
    {
        [self searchSVGExamplesInArray:self.macSVGExamplesArray];
    }
    
    [self.svgExampleTableView deselectAll:self];
    
    [self.svgExampleTableView reloadData];
    
    if ((self.filteredSvgExamplesArray).count > 0)
    {
        NSIndexSet * firstRowIndexSet = [NSIndexSet indexSetWithIndex:0];
        [self.svgExampleTableView selectRowIndexes:firstRowIndexSet byExtendingSelection:NO];
    }
    
    [self showSelectedSVGExample];
}

//==================================================================================
//	buildSvgTestSuiteExamplesArray
//==================================================================================

- (void)buildSvgTestSuiteExamplesArray
{
    if (self.testSuiteArray == NULL)
    {
        self.testSuiteArray = [NSMutableArray array];
        
        NSString * resourcePath = [NSBundle mainBundle].resourcePath;
        
        NSString * examplesPath = [resourcePath stringByAppendingPathComponent:@"svg_test_suite/svg"];
        
        NSArray * examplePathsArray = [NSBundle pathsForResourcesOfType:@"svg"
                inDirectory:examplesPath];

        NSFont * textFont = [NSFont systemFontOfSize:13];

        NSDictionary * textAttributes = @{NSFontAttributeName: textFont};
        
        NSFont * boldFont = [NSFont boldSystemFontOfSize:13];
        
        NSDictionary * boldTextAttributes = @{NSFontAttributeName: boldFont};
        
        for (NSString * pathToExample in examplePathsArray)
        {
            NSError * fileError = NULL;
            NSString * svgString = [NSString stringWithContentsOfFile:pathToExample encoding:NSUTF8StringEncoding error:&fileError];
        
            NSError * xmlError = NULL;
            NSXMLDocument * xmlDocument = [[NSXMLDocument alloc] initWithXMLString:svgString options:0 error:&xmlError];

            NSXMLElement * rootElement = [xmlDocument rootElement];

            NSXMLNode * namespace = [NSXMLNode namespaceWithName:@"d"
                                      stringValue:@"http://www.w3.org/2000/02/svg/testsuite/description/"];
            [rootElement addNamespace:namespace];
            
            NSXMLNode * xrefBaseAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            xrefBaseAttributeNode.name = @"xml:base";
            xrefBaseAttributeNode.stringValue = @"http://www.w3.org/Graphics/SVG/Test/20110816/svg/";
            [rootElement addAttribute:xrefBaseAttributeNode];

            NSString * xpathQuery = @".//title";
            
            NSError * error = NULL;
            NSArray * resultArray = [rootElement nodesForXPath:xpathQuery error:&error];
            
            if (resultArray.count > 0)
            {
                NSXMLElement * titleElement = resultArray.firstObject;
                
                NSString * titleString = titleElement.stringValue;
                
                titleString = [titleString stringByReplacingOccurrencesOfString:@"$RCSfile: " withString:@""];
                titleString = [titleString stringByReplacingOccurrencesOfString:@",v $" withString:@""];
                
                NSMutableAttributedString * descriptionString = [[NSMutableAttributedString alloc] init];

                NSAttributedString * titleAttributedString = [[NSAttributedString alloc]
                        initWithString:titleString attributes:boldTextAttributes];
                [descriptionString appendAttributedString:titleAttributedString];
            
                NSAttributedString * testSuiteDescriptionTitleAttributedString = [[NSAttributedString alloc]
                        initWithString:@"\n\nDescription:\n" attributes:boldTextAttributes];
                [descriptionString appendAttributedString:testSuiteDescriptionTitleAttributedString];

                NSString * testSuiteDescriptionXpathQuery = @"//d:testDescription";
                NSArray * testSuiteDescriptionResultArray = [rootElement nodesForXPath:testSuiteDescriptionXpathQuery error:&error];
                if (testSuiteDescriptionResultArray.count > 0)
                {
                    NSXMLElement * testSuiteDescriptionElement = testSuiteDescriptionResultArray.firstObject;
                    NSString * testSuiteDescriptionString = testSuiteDescriptionElement.stringValue;

                    testSuiteDescriptionString = [testSuiteDescriptionString stringByReplacingOccurrencesOfString:@"   " withString:@" "];
                    testSuiteDescriptionString = [testSuiteDescriptionString stringByReplacingOccurrencesOfString:@"  " withString:@" "];
                    testSuiteDescriptionString = [testSuiteDescriptionString stringByReplacingOccurrencesOfString:@"  " withString:@" "];
                    
                    NSAttributedString * testSuiteDescriptionAttributedString = [[NSAttributedString alloc]
                            initWithString:testSuiteDescriptionString attributes:textAttributes];
                    
                    [descriptionString appendAttributedString:testSuiteDescriptionAttributedString];
                }
                

                NSAttributedString * testSuitePassCriteriaTitleAttributedString = [[NSAttributedString alloc]
                        initWithString:@"\n\nPass Criteria:\n" attributes:boldTextAttributes];
                [descriptionString appendAttributedString:testSuitePassCriteriaTitleAttributedString];


                NSString * testSuitePassCriteriaXpathQuery = @"//d:passCriteria";
                NSArray * testSuitePassCriteriaResultArray = [rootElement nodesForXPath:testSuitePassCriteriaXpathQuery error:&error];
                if (testSuitePassCriteriaResultArray.count > 0)
                {
                    NSXMLElement * testSuitePassCriteriaElement = testSuitePassCriteriaResultArray.firstObject;
                    NSString * testSuitePassCriteriaString = testSuitePassCriteriaElement.stringValue;
                    
                    testSuitePassCriteriaString = [testSuitePassCriteriaString stringByReplacingOccurrencesOfString:@"   " withString:@" "];
                    testSuitePassCriteriaString = [testSuitePassCriteriaString stringByReplacingOccurrencesOfString:@"  " withString:@" "];
                    testSuitePassCriteriaString = [testSuitePassCriteriaString stringByReplacingOccurrencesOfString:@"  " withString:@" "];
                    
                    NSAttributedString * testSuitePassCriteriaAttributedString = [[NSAttributedString alloc]
                            initWithString:testSuitePassCriteriaString attributes:textAttributes];
                    
                    [descriptionString appendAttributedString:testSuitePassCriteriaAttributedString];
                }
                



                NSDictionary * exampleDictionary = @{@"title": titleString,
                    @"path": pathToExample,
                    @"description": descriptionString};
                
                [self.testSuiteArray addObject:exampleDictionary];
            }
        }
    }
    
    self.filteredSvgExamplesArray = [NSMutableArray arrayWithArray:self.testSuiteArray];
}



//==================================================================================
//	buildMacSVGExamplesArray
//==================================================================================

- (void)buildMacSVGExamplesArray
{
    if (self.macSVGExamplesArray == NULL)
    {
        self.macSVGExamplesArray = [NSMutableArray array];
        
        NSString * resourcePath = [NSBundle mainBundle].resourcePath;
        
        NSString * examplesPath = [resourcePath stringByAppendingPathComponent:@"macsvg_examples/svg"];
        
        NSArray * examplePathsArray = [NSBundle pathsForResourcesOfType:@"svg"
                inDirectory:examplesPath];
        
        NSArray * xhtmlExamplesArray = [NSBundle pathsForResourcesOfType:@"xhtml"
                inDirectory:examplesPath];
        
        examplePathsArray = [examplePathsArray arrayByAddingObjectsFromArray:xhtmlExamplesArray];

        NSFont * textFont = [NSFont systemFontOfSize:13];

        NSDictionary * textAttributes = @{NSFontAttributeName: textFont};
        
        NSFont * boldFont = [NSFont boldSystemFontOfSize:13];
        
        NSDictionary * boldTextAttributes = @{NSFontAttributeName: boldFont};
        
        for (NSString * pathToExample in examplePathsArray)
        {
            NSError * fileError = NULL;
            NSString * svgString = [NSString stringWithContentsOfFile:pathToExample encoding:NSUTF8StringEncoding error:&fileError];
        
            NSError * xmlError = NULL;
            NSXMLDocument * xmlDocument = NULL;
            
            xmlDocument = [[NSXMLDocument alloc] initWithXMLString:svgString options:0 error:&xmlError];
            
            if (xmlError != NULL)
            {
                NSLog(@"NSXMLDocument document error %@", xmlError);
            }

            NSXMLElement * rootElement = [xmlDocument rootElement];
            
            NSString * originalRootElementName = rootElement.name;
            
            if ([originalRootElementName isEqualToString:@"html"] == YES)
            {
                /*
                NSString * svgXpathQuery = @"//svg";
                NSError * svgXpathQueryError;
                NSArray * svgResultArray = [rootElement nodesForXPath:svgXpathQuery error:&svgXpathQueryError];
                
                if ([svgResultArray count] > 0)
                {
                    NSXMLElement * svgRootElement = [svgResultArray firstObject];
                    
                    NSXMLDocument * documentElement = [svgRootElement rootDocument];
                    
                    rootElement = [documentElement rootElement];
                }
                */
                
                rootElement = [self findSVGElementInElement:rootElement];
            }

            NSString * xpathQuery = @".//title";
            
            NSError * xPathError = NULL;
            NSArray * resultArray = [rootElement nodesForXPath:xpathQuery error:&xPathError];

            if (xmlError != NULL)
            {
                NSLog(@"NSXMLDocument XPath error %@", xPathError);
            }

            if (resultArray.count == 0)
            {
            
            }
            
            if (resultArray.count > 0)
            {
                NSXMLElement * titleElement = resultArray.firstObject;
                
                NSString * titleString = titleElement.stringValue;
                
                NSMutableAttributedString * descriptionString = [[NSMutableAttributedString alloc] init];

                NSAttributedString * titleAttributedString = [[NSAttributedString alloc]
                        initWithString:titleString attributes:boldTextAttributes];
                [descriptionString appendAttributedString:titleAttributedString];
            
                NSAttributedString * descriptionTitleAttributedString = [[NSAttributedString alloc]
                        initWithString:@"\n\nDescription:\n" attributes:boldTextAttributes];
                [descriptionString appendAttributedString:descriptionTitleAttributedString];

                NSString * descriptionXpathQuery = @"//desc";
                NSError * xpathNodesError;
                NSArray * descriptionResultArray = [rootElement nodesForXPath:descriptionXpathQuery error:&xpathNodesError];
                if (descriptionResultArray.count > 0)
                {
                    NSXMLElement * descriptionElement = descriptionResultArray.firstObject;
                    NSString * descriptionElementString = descriptionElement.stringValue;

                    descriptionElementString = [descriptionElementString stringByReplacingOccurrencesOfString:@"   " withString:@" "];
                    descriptionElementString = [descriptionElementString stringByReplacingOccurrencesOfString:@"  " withString:@" "];
                    descriptionElementString = [descriptionElementString stringByReplacingOccurrencesOfString:@"  " withString:@" "];
                    
                    NSAttributedString * descriptionAttributedString = [[NSAttributedString alloc]
                            initWithString:descriptionElementString attributes:textAttributes];
                    
                    [descriptionString appendAttributedString:descriptionAttributedString];
                }
                else
                {
                    NSLog(@"Example file %@ is missing desc attribute.", pathToExample);
                }
                
                NSDictionary * exampleDictionary = @{@"title": titleString,
                    @"path": pathToExample,
                    @"description": descriptionString};
                
                [self.macSVGExamplesArray addObject:exampleDictionary];
            }
            else
            {
                NSLog(@"Example file %@ is missing title attribute.", pathToExample);
            }
        }
    }
    
    self.filteredSvgExamplesArray = [NSMutableArray arrayWithArray:self.macSVGExamplesArray];
}


- (NSXMLElement *) findSVGElementInElement:(NSXMLElement *)aXMLElement
{
    // for finding svg element embedded in html
    NSString * elementName = aXMLElement.name;
    
    if ([elementName isEqualToString:@"svg"])
    {
        return aXMLElement;
    }
    else
    {
        NSInteger childCount = aXMLElement.childCount;
        
        for (NSInteger i = 0; i < childCount; i++)
        {
            NSXMLNode * childNode = [aXMLElement childAtIndex:i];
            
            NSInteger childNodeKind = childNode.kind;
            
            if (childNodeKind == NSXMLElementKind)
            {
                NSXMLElement * childXMLElement = (NSXMLElement *)childNode;
            
                NSXMLElement * childResult = [self findSVGElementInElement:childXMLElement];    // recursive call
                
                if (childResult != NULL)
                {
                    return childResult;
                }
            }
        }
    }
    
    return NULL;
}

- (IBAction)svgExampleSearchFieldAction:(id)sender
{
    NSString * popUpTitle = (self.svgExamplePopUpButton).titleOfSelectedItem;
    if ([popUpTitle isEqualToString:@"SVG Test Suite"])
    {
        [self searchSVGExamplesInArray:self.testSuiteArray];
    }
    else
    {
        [self searchSVGExamplesInArray:self.macSVGExamplesArray];
    }
}


- (void)searchSVGExamplesInArray:(NSMutableArray *)masterArray
{
    NSString * filterString = self.svgExampleSearchField.stringValue;
    
    NSCharacterSet * whitespaceSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString * trimmedString = [filterString stringByTrimmingCharactersInSet:whitespaceSet];
    
    if (trimmedString.length > 0)
    {
        NSMutableArray * newFilteredSvgExamplesArray = [NSMutableArray array];
        
        for (NSDictionary * exampleDictionary in masterArray)
        {
            NSString * titleString = exampleDictionary[@"title"];
            NSAttributedString * descriptionString = exampleDictionary[@"description"];
            
            BOOL matchFound = NO;
            
            NSRange matchFoundRange = [titleString rangeOfString:filterString options:NSCaseInsensitiveSearch];
            if (matchFoundRange.location != NSNotFound)
            {
                matchFound = YES;
            }
            
            if (matchFound == NO)
            {
                NSString * nonattributedDescriptionString = descriptionString.string;
                matchFoundRange = [nonattributedDescriptionString rangeOfString:filterString options:NSCaseInsensitiveSearch];
                if (matchFoundRange.location != NSNotFound)
                {
                    matchFound = YES;
                }
            }
            
            if (matchFound == YES)
            {
                [newFilteredSvgExamplesArray addObject:exampleDictionary];
            }
        }
        
        self.filteredSvgExamplesArray = newFilteredSvgExamplesArray;
    }
    else
    {
        self.filteredSvgExamplesArray = [NSMutableArray arrayWithArray:masterArray];
    }
    
    [self.svgExampleTableView deselectAll:self];
    
    [self.svgExampleTableView reloadData];
    
    if ((self.filteredSvgExamplesArray).count > 0)
    {
        NSIndexSet * firstRowIndexSet = [NSIndexSet indexSetWithIndex:0];
        [self.svgExampleTableView selectRowIndexes:firstRowIndexSet byExtendingSelection:NO];
    }
    
    [self showSelectedSVGExample];
}

- (void)menuWillOpen:(NSMenu *)menu
{

}

// ================================================================

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem 
{
    /*
    if ([menuItem action] == @selector(Open:))
    {
        // The delete selection item should be disabled if nothing is selected.
        if ([[self selectedNodes] count] > 0) 
        {
            return YES;
        } 
        else 
        {
            return NO;
        }
    }   
    */
    
    SEL action = menuItem.action;
    if (action == @selector(disableJavaScriptAction:))
    {
        // each window has its own setting, which an approved AI script can also change
        MacSVGDocumentWindowController * frontmost = [self findFrontmostMacSVGWindowController];
        MacSVGDocument * document = frontmost.document;
        menuItem.title = frontmost.svgWebKitController.javaScriptIsDisabled ? @"Enable JavaScript" : @"Disable JavaScript";
        if (document.isProtected)
        {
            // others can change it, so macSVG asks first
            if (document.contentPermission != nil)
            {
                menuItem.title = document.contentPermission.hasScripts ? @"Disable JavaScript" : @"Turn Off Internet Links";
                return YES;
            }
            MacSVGSwitchedOffContent * content = [[MacSVGSwitchedOffContent alloc] initWithXMLDocument:document.svgXmlDocument];
            menuItem.title = (content.hasScripts || content.canBeAllowed == NO) ? @"Enable JavaScript…" : @"Load Internet Links…";
            return content.canBeAllowed && (frontmost.window.attachedSheet == nil);
        }
    }

    if (action == @selector(showElementIDTools:))
    {
        return !((MacSVGDocument *)[self findFrontmostMacSVGWindowController].document).isViewOnly;
    }

    BOOL isExportLengthCommand = (action == @selector(setExportLength:)) ||
            (action == @selector(setExportLengthToEstimatedLoop:)) || (action == @selector(clearExportLength:));
    if (isExportLengthCommand == NO)
    {
        return YES;
    }

    MacSVGDocumentWindowController * windowController = [self findFrontmostMacSVGWindowController];
    MacSVGDocument * document = windowController.document;
    if (document == nil || document.isViewOnly)
    {
        return NO;
    }
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    if (action == @selector(setExportLengthToEstimatedLoop:))
    {
        return [AnimationLoopEstimator estimateForRootElement:root].seconds > 0;
    }
    if (action == @selector(clearExportLength:))
    {
        return [AnimationLoopEstimator storedExportSecondsForRootElement:root] > 0;
    }
    return YES;
}


//==================================================================================
//	configureOpenRecentPopUpInNewDocumentWindow
//==================================================================================

// Adds (once) and refreshes an Open Recent pull-down button at the bottom left of the Create New
// MacSVG Document window, listing the same documents as the File > Open Recent menu.

- (void)configureOpenRecentPopUpInNewDocumentWindow
{
    NSView * contentView = self.createNewDocumentWindow.contentView;
    if (contentView == NULL)
    {
        return;
    }

    NSPopUpButton * popUp = self.openRecentPopUpButton;
    if (popUp == NULL)
    {
        popUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(18, 17, 150, 26) pullsDown:YES];
        popUp.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
        popUp.toolTip = @"Open an existing document instead of creating a new one";
        [contentView addSubview:popUp];
        self.openRecentPopUpButton = popUp;
    }

    [popUp removeAllItems];
    [popUp addItemWithTitle:@"Open Recent"];     // title row of a pull-down

    NSArray * recentURLs = [NSDocumentController sharedDocumentController].recentDocumentURLs;
    for (NSURL * recentURL in recentURLs)
    {
        NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:recentURL.lastPathComponent
                action:@selector(openRecentFromNewDocumentWindow:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = recentURL;
        item.toolTip = recentURL.path;
        [popUp.menu addItem:item];
    }
    if (recentURLs.count == 0)
    {
        NSMenuItem * noneItem = [[NSMenuItem alloc] initWithTitle:@"No Recent Documents" action:NULL keyEquivalent:@""];
        noneItem.enabled = NO;
        [popUp.menu addItem:noneItem];
    }

    [popUp.menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem * openItem = [[NSMenuItem alloc] initWithTitle:@"Open Other…"
            action:@selector(openOtherFromNewDocumentWindow:) keyEquivalent:@""];
    openItem.target = self;
    [popUp.menu addItem:openItem];
}

- (void)openRecentFromNewDocumentWindow:(id)sender
{
    // the window closes when the document is open
    [[NSDocumentController sharedDocumentController] openDocumentWithContentsOfURL:((NSMenuItem *)sender).representedObject
            display:YES completionHandler:^(NSDocument * document, BOOL documentWasAlreadyOpen, NSError * error)
    {
        if (document == NULL)
        {
            NSLog(@"Open Recent failed: %@", error);
            if (error != NULL)
            {
                [NSApp presentError:error];
            }
        }
    }];
}

- (void)openOtherFromNewDocumentWindow:(id)sender
{
    // the window closes when a document is open, and stays if the person cancels
    [[NSDocumentController sharedDocumentController] openDocument:self];
}

//==================================================================================
//	starter animation libraries for new documents
//==================================================================================

// name, link, fingerprint and size of the file, and starter code that animates the sample text element
// (id sample_text_element)

- (NSArray *)starterLibraries
{
    return @[
        @{@"name": @"SVG.js 3.2.4",
          @"url": @"https://cdn.jsdelivr.net/npm/@svgdotjs/svg.js@3.2.4/dist/svg.min.js",
          @"sha256": @"5c7085c694811f1c6382d2a83959a1638818112ebca6ae6c1c260661aea05ffc", @"bytes": @79539,
          @"code": @"// SVG.js: https://svgjs.dev/docs/3.2/\n"
                   @"// Change the sample text colour and size, back and forth, forever.\n"
                   @"var text = SVG('#sample_text_element');\n\n"
                   @"text.animate({duration: 2000, ease: '<>'})\n"
                   @"    .fill('#e63946')\n"
                   @"    .transform({scale: 1.4})\n"
                   @"    .loop(Infinity, true);\n"},
        @{@"name": @"GSAP 3.12.5",
          @"url": @"https://cdn.jsdelivr.net/npm/gsap@3.12.5/dist/gsap.min.js",
          @"sha256": @"28033e449a31ebcc396e5be8b13b63152bf03094288fb5867034321927bce087", @"bytes": @72214,
          @"code": @"// GSAP: https://gsap.com/docs/v3/\n"
                   @"// Change the sample text colour and size, back and forth, forever.\n"
                   @"gsap.to('#sample_text_element', {\n"
                   @"    duration: 2,\n"
                   @"    fill: '#e63946',\n"
                   @"    scale: 1.4,\n"
                   @"    transformOrigin: '50% 50%',\n"
                   @"    ease: 'sine.inOut',\n"
                   @"    repeat: -1,\n"
                   @"    yoyo: true\n"
                   @"});\n"},
        @{@"name": @"D3 7.9.0",
          @"url": @"https://cdn.jsdelivr.net/npm/d3@7.9.0/dist/d3.min.js",
          @"sha256": @"f2094bbf6141b359722c4fe454eb6c4b0f0e42cc10cc7af921fc158fceb86539", @"bytes": @279706,
          @"code": @"// D3: https://d3js.org\n"
                   @"// Change the sample text colour and size, back and forth, forever.\n"
                   @"var text = d3.select('#sample_text_element');\n\n"
                   @"function pulse(grow) {\n"
                   @"    text.transition()\n"
                   @"        .duration(2000)\n"
                   @"        .ease(d3.easeSinInOut)\n"
                   @"        .attr('fill', grow ? '#e63946' : '#000000')\n"
                   @"        .attr('font-size', grow ? '42px' : '30px')\n"
                   @"        .on('end', function () { pulse(!grow); });\n"
                   @"}\n\n"
                   @"pulse(true);\n"},
        @{@"name": @"Anime.js 3.2.2",
          @"url": @"https://cdn.jsdelivr.net/npm/animejs@3.2.2/lib/anime.min.js",
          @"sha256": @"b5ce1be3c3f530f192e0f2571d1942846096d66119cbada34bfdc912c4873f35", @"bytes": @17384,
          @"code": @"// Anime.js 3.2: https://github.com/juliangarnier/anime/tree/v3.2.2/documentation\n"
                   @"// Change the sample text colour and size, back and forth, forever.\n"
                   @"anime({\n"
                   @"    targets: '#sample_text_element',\n"
                   @"    fill: ['#000000', '#e63946'],\n"
                   @"    fontSize: ['30px', '42px'],\n"
                   @"    duration: 2000,\n"
                   @"    easing: 'easeInOutSine',\n"
                   @"    direction: 'alternate',\n"
                   @"    loop: true\n"
                   @"});\n"},
        @{@"name": @"Snap.svg 0.5.1",
          @"url": @"https://cdn.jsdelivr.net/npm/snapsvg@0.5.1/dist/snap.svg-min.js",
          @"sha256": @"a08f9e973fac226fa3a67f05fea12ca4aa0abde4dce6e29e14734d55ec5ee9df", @"bytes": @82374,
          @"code": @"// Snap.svg: http://snapsvg.io/docs/\n"
                   @"// Change the sample text colour and size, back and forth, forever.\n"
                   @"//\n"
                   @"// This uses Snap.animate, because text.animate({...}) in Snap.svg 0.5.1 has two faults:\n"
                   @"// - fill and stroke: it stops with an error if the element already has a colour.\n"
                   @"// - font-size: it does nothing, unless you first set the size with\n"
                   @"//   text.attr({'font-size': '30px'}) and then animate to a size with px, such as '42px'.\n"
                   @"// Position, size, opacity and transform work with text.animate.\n\n"
                   @"var text = Snap('#sample_text_element');\n\n"
                   @"function pulse(from, to) {\n"
                   @"    Snap.animate(from, to, function (v) {\n"
                   @"        var red = Math.round(230 * v);\n"
                   @"        var green = Math.round(57 * v);\n"
                   @"        var blue = Math.round(70 * v);\n"
                   @"        text.attr({'font-size': 30 + 12 * v, fill: 'rgb(' + red + ',' + green + ',' + blue + ')'});\n"
                   @"    }, 2000, mina.easeinout, function () { pulse(to, from); });\n"
                   @"}\n\n"
                   @"pulse(0, 1);\n"}
    ];
}

// Adds (once) an "Animation library" row to the Create New MacSVG Document window, and makes the
// window tall enough for it.

- (void)configureLibraryControlsInNewDocumentWindow
{
    NSView * contentView = self.createNewDocumentWindow.contentView;
    if ((contentView == NULL) || (self.starterLibraryPopUpButton != NULL))
    {
        return;
    }

    // grow the window; the controls anchored to the top keep their place, and the buttons
    // go back to the bottom
    CGFloat extra = 104.0;
    NSRect frame = self.createNewDocumentWindow.frame;
    frame.size.height += extra;
    frame.origin.y -= extra;
    [self.createNewDocumentWindow setFrame:frame display:NO];

    for (NSButton * button in @[self.createNewDocumentButton, self.cancelCreateNewDocumentButton])
    {
        NSRect buttonFrame = button.frame;
        buttonFrame.origin.y -= extra;
        button.frame = buttonFrame;
    }

    CGFloat rowBottom = NSMaxY(self.createNewDocumentButton.frame);

    NSTextField * label = [NSTextField labelWithString:@"Animation library:"];
    label.frame = NSMakeRect(18, rowBottom + 69, 120, 17);
    label.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [contentView addSubview:label];

    NSPopUpButton * popUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(130, rowBottom + 64, 190, 26) pullsDown:NO];
    popUp.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [popUp addItemWithTitle:@"None"];
    for (NSDictionary * library in [self starterLibraries])
    {
        [popUp addItemWithTitle:library[@"name"]];
    }
    popUp.toolTip = @"Adds the library and starter code that animates the sample text. SVG XML documents only.";
    popUp.target = self;
    popUp.action = @selector(updateLibraryControls:);
    [contentView addSubview:popUp];
    self.starterLibraryPopUpButton = popUp;

    NSButton * embedCheckBox = [NSButton checkboxWithTitle:@"Embed a copy in the file (works offline)"
            target:self action:@selector(updateLibraryControls:)];
    embedCheckBox.frame = NSMakeRect(131, rowBottom + 41, 380, 18);
    embedCheckBox.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    embedCheckBox.state = [[NSUserDefaults standardUserDefaults] boolForKey:kEmbedStarterLibraryKey]
            ? NSControlStateValueOn : NSControlStateValueOff;
    [contentView addSubview:embedCheckBox];
    self.embedStarterLibraryCheckBox = embedCheckBox;

    NSTextField * note = [NSTextField labelWithString:@""];
    note.font = [NSFont systemFontOfSize:11];
    note.textColor = [NSColor secondaryLabelColor];
    note.lineBreakMode = NSLineBreakByWordWrapping;
    note.maximumNumberOfLines = 0;
    note.frame = NSMakeRect(133, rowBottom + 6, 380, 30);
    note.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
    [contentView addSubview:note];
    self.starterLibraryNoteTextField = note;
}

- (NSDictionary *)starterLibraryNamed:(NSString *)libraryName
{
    for (NSDictionary * library in [self starterLibraries])
    {
        if ([library[@"name"] isEqualToString:libraryName])
        {
            return library;
        }
    }
    return NULL;
}

- (void)updateCreateNewDocumentButton
{
    self.createNewDocumentButton.enabled = (self.starterLibraryDownload == NULL)
            && (self.widthTextField.floatValue > 0) && (self.heightTextField.floatValue > 0);
}

// Keeps only numbers in the width and height of a new document, also when other text is pasted
- (void)controlTextDidChange:(NSNotification *)notification
{
    NSTextField * field = notification.object;
    NSText * editor = field.currentEditor;
    if ((field != self.widthTextField && field != self.heightTextField) || editor == NULL)
    {
        return;
    }

    NSString * text = editor.string;
    NSUInteger insertionPoint = editor.selectedRange.location;
    NSUInteger newInsertionPoint = 0;
    BOOL hasPoint = NO;
    NSMutableString * number = [NSMutableString string];
    for (NSUInteger index = 0; index < text.length; index++)
    {
        unichar character = [text characterAtIndex:index];
        BOOL isFirstPoint = (character == '.') && !hasPoint;
        if ((character >= '0' && character <= '9') || isFirstPoint)
        {
            hasPoint |= isFirstPoint;
            [number appendFormat:@"%C", character];
            newInsertionPoint += (index < insertionPoint) ? 1 : 0;
        }
    }
    if ([number isEqualToString:text] == NO)
    {
        editor.string = number;
        editor.selectedRange = NSMakeRange(newInsertionPoint, 0);
        NSBeep();
    }
    [self updateCreateNewDocumentButton];
}

- (void)updateLibraryControls:(id)sender
{
    NSDictionary * library = [self starterLibraryNamed:self.starterLibraryPopUpButton.titleOfSelectedItem];
    BOOL isDownloading = (self.starterLibraryDownload != NULL);
    BOOL embeds = (self.embedStarterLibraryCheckBox.state == NSControlStateValueOn);

    if (sender == self.embedStarterLibraryCheckBox)
    {
        [[NSUserDefaults standardUserDefaults] setBool:embeds forKey:kEmbedStarterLibraryKey];
    }

    [self updateCreateNewDocumentButton];
    self.documentKindPopUpButton.enabled = !isDownloading;
    self.starterLibraryPopUpButton.enabled = !isDownloading;
    self.embedStarterLibraryCheckBox.enabled = (library != NULL) && !isDownloading;

    NSString * note = @"Adds a script that animates the sample text. No library is needed for SMIL animation.";
    if (isDownloading)
    {
        note = [NSString stringWithFormat:@"Downloading %@…", library[@"name"]];
    }
    else if (library != NULL && embeds)
    {
        note = [NSString stringWithFormat:@"Adds a script that animates the sample text, and about %.0f KB for the library. "
                @"It is downloaded once, then kept for later documents.", [library[@"bytes"] doubleValue] / 1000.0];
    }
    else if (library != NULL)
    {
        note = @"Adds a script that animates the sample text, and a link to the library. "
                @"The animation needs an internet connection.";
    }
    self.starterLibraryNoteTextField.stringValue = note;
}

// Downloads the library while the Create New MacSVG Document window stays open, then creates the document

- (void)downloadStarterLibrary:(NSDictionary *)library
{
    self.starterLibraryDownload = [AnimationLibraryStore downloadLibrary:library
            completion:^(NSString * source, NSString * problem, BOOL isWrongFile)
    {
        if (self.starterLibraryDownload == NULL)
        {
            return;     // the window was closed meanwhile
        }
        self.starterLibraryDownload = NULL;
        [self updateLibraryControls:NULL];

        if (source != NULL)
        {
            self.starterLibrarySource = source;
            [self createDocumentFromNewDocumentWindow];
            return;
        }

        NSAlert * alert = [[NSAlert alloc] init];
        alert.messageText = [NSString stringWithFormat:@"%@ could not be embedded.", library[@"name"]];
        alert.informativeText = problem;
        if (isWrongFile)
        {
            [alert addButtonWithTitle:@"OK"];       // a link would load that same file
        }
        else
        {
            alert.informativeText = [problem stringByAppendingString:
                    @"\n\nThe document can link to the library instead. Its animation then needs an internet connection."];
            [alert addButtonWithTitle:@"Use a Link"];
            [alert addButtonWithTitle:@"Cancel"];
        }
        if ([alert runModal] == NSAlertFirstButtonReturn && !isWrongFile)
        {
            [self createDocumentFromNewDocumentWindow];
        }
    }];
    [self updateLibraryControls:NULL];
}

// adds the chosen library, as a link or a copy, and the starter script, after the drawing, in a new document
- (void)addStarterLibraryNamed:(NSString *)libraryName toRootElement:(NSXMLElement *)rootElement
{
    NSDictionary * library = [self starterLibraryNamed:libraryName];
    if (library == NULL)
    {
        return;
    }

    NSXMLElement * libraryScript = NULL;
    if (self.starterLibrarySource != NULL)
    {
        libraryScript = [AnimationLibraryStore scriptElementForLibrary:library source:self.starterLibrarySource];
    }
    else
    {
        libraryScript = [NSXMLElement elementWithName:@"script"];
        [libraryScript addAttribute:[NSXMLNode attributeWithName:@"xlink:href" stringValue:library[@"url"]]];
    }
    [rootElement addChild:libraryScript];

    NSXMLElement * codeScript = [NSXMLElement elementWithName:@"script"];
    [codeScript addAttribute:[NSXMLNode attributeWithName:@"id" stringValue:@"animation-script"]];
    NSXMLNode * cdataNode = [[NSXMLNode alloc] initWithKind:NSXMLTextKind options:NSXMLNodeIsCDATA];
    cdataNode.stringValue = [NSString stringWithFormat:@"\n%@", library[@"code"]];
    [codeScript addChild:cdataNode];
    [rootElement addChild:codeScript];
}

//==================================================================================
//	createNewMacSVGDocument:
//==================================================================================

// An ordinary window, not a modal one: Quit, Open, Join and the other windows work while it is open.
- (IBAction)createNewMacSVGDocument:(id)sender
{
    NSWindow * window = self.createNewDocumentWindow;
    if (window.isVisible || window.isMiniaturized)
    {
        [window makeKeyAndOrderFront:self];
        return;
    }

    self.widthTextField.delegate = self;
    self.heightTextField.delegate = self;
    [self configureLibraryControlsInNewDocumentWindow];
    [self configureOpenRecentPopUpInNewDocumentWindow];
    self.starterLibrarySource = NULL;
    [self updateLibraryControls:NULL];

    window.styleMask |= NSWindowStyleMaskClosable;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSWindowWillCloseNotification object:window];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(newDocumentWindowWillClose:)
            name:NSWindowWillCloseNotification object:window];

    [window center];
    [window makeKeyAndOrderFront:self];
}

- (void)newDocumentWindowWillClose:(NSNotification *)notification
{
    [self.starterLibraryDownload cancel];
    self.starterLibraryDownload = NULL;
}

// Any document takes the place of the Create New MacSVG Document window, but not while that makes a document itself
- (void)didOpenDocument
{
    if (self.starterLibraryDownload == NULL)
    {
        [self.createNewDocumentWindow close];
    }
}

- (void)createDocumentFromNewDocumentWindow
{
    [self.createNewDocumentWindow close];

    NSString * documentKindString = (self.documentKindPopUpButton).titleOfSelectedItem;

    if ([documentKindString isEqualToString:@"SVG XML"] == YES)
    {
        NSError * docError = NULL;
        
        self.svgDocumentPrototypeName = @"Untitled";
        self.svgDocumentPrototypeExtension = @"svg";
        
        MacSVGDocumentController * svgDocumentController = [NSDocumentController sharedDocumentController];
        
        // the library choice applies to this new document only
        NSString * libraryTitle = self.starterLibraryPopUpButton.titleOfSelectedItem;
        self.starterLibraryName = [libraryTitle isEqualToString:@"None"] ? NULL : libraryTitle;

        MacSVGDocument * macSVGDocument = [svgDocumentController
                openUntitledDocumentAndDisplay:YES error:&docError];

        self.starterLibraryName = NULL;
        self.starterLibrarySource = NULL;

        if (macSVGDocument == NULL)
        {
            NSLog(@"createNewMacSVGDocument SVG failed");
        }
        else
        {
            NSWindow * newDocumentWindow = macSVGDocument.macSVGDocumentWindowController.window;

            [macSVGDocument.macSVGDocumentWindowController showWindow:self];

            [newDocumentWindow makeKeyWindow];
            [newDocumentWindow makeMainWindow];
        }
    }
    else if ([documentKindString isEqualToString:@"XHTML"] == YES)
    {
        NSError * docError = NULL;

        self.svgDocumentPrototypeName = @"Untitled";
        self.svgDocumentPrototypeExtension = @"xhtml";
        
        MacSVGDocument * macSVGDocument = [[NSDocumentController sharedDocumentController]
                openUntitledDocumentAndDisplay:YES error:&docError];

        if (macSVGDocument == NULL)
        {
            NSLog(@"createNewMacSVGDocument XHTML failed");
        }
        else
        {
            NSWindow * newDocumentWindow = macSVGDocument.macSVGDocumentWindowController.window;

            [macSVGDocument.macSVGDocumentWindowController showWindow:self];

            [newDocumentWindow makeKeyWindow];
            [newDocumentWindow makeMainWindow];
        }
    }
}


- (void)applyNewSVGDocumentSettings:(NSXMLDocument *)svgXmlDocument
{
    float widthFloat = (self.widthTextField).floatValue;
    float heightFloat = (self.heightTextField).floatValue;
    // AI apps can make a document while a field is empty
    widthFloat = (widthFloat > 0) ? widthFloat : 480;
    heightFloat = (heightFloat > 0) ? heightFloat : 360;
    BOOL includeBackgroundRect = (self.includeBackgroundRectCheckBoxButton).state;
    
    NSString * widthPxString = [self allocPxString:widthFloat];
    NSString * heightPxString = [self allocPxString:heightFloat];
    NSString * widthString = [self allocFloatString:widthFloat];
    NSString * heightString = [self allocFloatString:heightFloat];
    NSString * viewBoxString = [NSString stringWithFormat:@"0 0 %@ %@", widthString, heightString];

    NSXMLElement * rootElement = [svgXmlDocument rootElement];

    NSXMLNode * svgWidthAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    svgWidthAttributeNode.name = @"width";
    svgWidthAttributeNode.stringValue = widthPxString;
    [rootElement addAttribute:svgWidthAttributeNode];

    NSXMLNode * svgHeightAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    svgHeightAttributeNode.name = @"height";
    svgHeightAttributeNode.stringValue = heightPxString;
    [rootElement addAttribute:svgHeightAttributeNode];
    
    NSXMLNode * svgViewBoxAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
    svgViewBoxAttributeNode.name = @"viewBox";
    svgViewBoxAttributeNode.stringValue = viewBoxString;
    [rootElement addAttribute:svgViewBoxAttributeNode];
    
    NSString * xpathQuery = @".//rect[@id=\"background_rect\"]";
    
    NSError * error = NULL;
    NSArray * backgroundRectResultArray = [rootElement nodesForXPath:xpathQuery error:&error];
    
    if (backgroundRectResultArray.count > 0)
    {
        NSXMLElement * backgroundRectElement = backgroundRectResultArray.firstObject;
        
        if (includeBackgroundRect == YES)
        {
            NSXMLNode * widthAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            widthAttributeNode.name = @"width";
            widthAttributeNode.stringValue = widthPxString;
            [backgroundRectElement addAttribute:widthAttributeNode];

            NSXMLNode * heightAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            heightAttributeNode.name = @"height";
            heightAttributeNode.stringValue = heightPxString;
            [backgroundRectElement addAttribute:heightAttributeNode];
            
            NSString * fillString = [self hexColorFromColorWell:self.backgroundRectColorWell];
            
            NSXMLNode * fillAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
            fillAttributeNode.name = @"fill";
            fillAttributeNode.stringValue = fillString;
            [backgroundRectElement addAttribute:fillAttributeNode];
        }
        else
        {
            [backgroundRectElement detach];
        }
    }

    NSString * sampleTextXpathQuery = @".//text[@id=\"sample_text_element\"]";
    
    NSArray * sampleTextResultArray = [rootElement nodesForXPath:sampleTextXpathQuery error:&error];
    
    if (sampleTextResultArray.count > 0)
    {
        NSXMLElement * sampleTextElement = sampleTextResultArray.firstObject;
        
        float xFloat = widthFloat / 2.0f;
        float yFloat = heightFloat / 2.0f;
        
        NSString * xPxString = [self allocPxString:xFloat];
        NSString * yPxString = [self allocPxString:yFloat];
        
        NSXMLNode * xAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
        xAttributeNode.name = @"x";
        xAttributeNode.stringValue = xPxString;
        [sampleTextElement addAttribute:xAttributeNode];

        NSXMLNode * yAttributeNode = [[NSXMLNode alloc] initWithKind:NSXMLAttributeKind];
        yAttributeNode.name = @"y";
        yAttributeNode.stringValue = yPxString;
        [sampleTextElement addAttribute:yAttributeNode];
    }
    
    if (self.starterLibraryName.length > 0)
    {
        [self addStarterLibraryNamed:self.starterLibraryName toRootElement:rootElement];
    }

    //[macSVGDocument.macSVGDocumentWindowController reloadAllViews];
}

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
//	numericStringWithFloat
//==================================================================================

- (NSString *)numericStringWithFloat:(float)attributeFloat
{
    NSString * numericString = @"0";

    numericString = [NSString stringWithFormat:@"%f", attributeFloat];
    
    NSRange decimalPointRange = [numericString rangeOfString:@"."];
    if (decimalPointRange.location != NSNotFound)
    {
        NSInteger index = numericString.length - 1;
        BOOL continueTrim = YES;
        while (continueTrim == YES)
        {
            if ([numericString characterAtIndex:index] == '0')
            {
                index--;
            }
            else if ([numericString characterAtIndex:index] == '.')
            {
                index--;
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
            
            if (index < decimalPointRange.location)
            {
                continueTrim = NO;
            }
        }
        
        numericString = [numericString substringToIndex:index + 1];
    }
    

    return numericString;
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
//	hexColorFromColorWell
//==================================================================================

- (NSString *)hexColorFromColorWell:(NSColorWell *)aColorWell
{
    NSColor * aColor = aColorWell.color;
    
    NSString * hexColor = [self hexadecimalValueOfAnNSColor:aColor];
    
    return hexColor;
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
//	cancelCreateNewDocumentButtonAction:
//==================================================================================

- (IBAction)cancelCreateNewDocumentButtonAction:(id)sender
{
    [self.createNewDocumentWindow close];
}

//==================================================================================
//	createNewDocumentButtonAction:
//==================================================================================

- (IBAction)createNewDocumentButtonAction:(id)sender
{
    NSDictionary * library = [self starterLibraryNamed:self.starterLibraryPopUpButton.titleOfSelectedItem];
    if (library != NULL && self.embedStarterLibraryCheckBox.state == NSControlStateValueOn
            && [self.documentKindPopUpButton.titleOfSelectedItem isEqualToString:@"SVG XML"])
    {
        self.starterLibrarySource = [AnimationLibraryStore sourceOfLibrary:library];
        if (self.starterLibrarySource == NULL)
        {
            [self downloadStarterLibrary:library];
            return;
        }
    }

    [self createDocumentFromNewDocumentWindow];
}

//==================================================================================
//	presetSizesPopUpButtonAction:
//==================================================================================

- (IBAction)presetSizesPopUpButtonAction:(id)sender
{
    NSString * titleOfSelectedItem = (self.presetSizesPopUpButton).titleOfSelectedItem;
    
    NSArray * titleComponentsArray = [titleOfSelectedItem componentsSeparatedByString:@" "];
    
    NSInteger titleComponentsArrayCount = titleComponentsArray.count;
    
    NSString * widthString = titleComponentsArray[(titleComponentsArrayCount - 3)];
    NSString * heightString = titleComponentsArray[(titleComponentsArrayCount - 1)];
    
    self.widthTextField.stringValue = widthString;
    self.heightTextField.stringValue = heightString;
    [self updateCreateNewDocumentButton];
}

@end
