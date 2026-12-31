//
//  NetworkConnectionManager.m
//  macSVG
//
//  Created by Douglas Ward on 9/25/13.
//
//

#import "NetworkConnectionManager.h"

#import "MacSVGDocument.h"

#import "DFSSHServer.h"
#import "DFSSHConnector.h"
#import "SSHCommand.h"
#import "SCPDownload.h"
#import "SCPUpload.h"
#import "SFTPReadDir.h"
#import "SFTPDownload.h"
#import "SFTPUpload.h"
//#import "SFTPUploadWithBlocking.h"
#import "SFTPMkdir.h"

#import <zlib.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "macSVG-Swift.h"


@implementation NetworkConnectionManager

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    networkFileBrowserPreviewWebView.downloadDelegate = NULL;
    networkFileBrowserPreviewWebView.frameLoadDelegate = NULL;
    networkFileBrowserPreviewWebView.policyDelegate = NULL;
    networkFileBrowserPreviewWebView.UIDelegate = NULL;
    networkFileBrowserPreviewWebView.resourceLoadDelegate = NULL;
}

//==================================================================================
//	numberOfRowsInTableView
//==================================================================================

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    NSInteger rowsCount = 0;
    
    if (aTableView == networkFileBrowserTableView)
    {
        rowsCount = (self.networkFileDirectoryArray).count;
    }
    else if (aTableView == saveNetworkDirectoryBrowserTableView)
    {
        rowsCount = (self.networkFileDirectoryArray).count;
    }
    
    return rowsCount;
}

//==================================================================================
//	tableView:viewForTableColumn:row:
//==================================================================================

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSView * resultView = NULL;
    
    if (tableView == networkFileBrowserTableView)
    {
        resultView = [self viewForFileBrowserTableColumn:tableColumn rowIndex:row];
    }
    else if (tableView == saveNetworkDirectoryBrowserTableView)
    {
        resultView = [self viewForSaveNetworkDirectoryBrowserTableColumn:tableColumn rowIndex:row];
    }
    else
    {
        NSLog(@"NetworkConnectionManager viewForTableColumn view error");
    }
    
    return resultView;
}
//==================================================================================
//	tableViewSelectionDidChange:
//==================================================================================

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification
{
	id aTableView = aNotification.object;
    if (aTableView == networkFileBrowserTableView)
    {
        [self showNetworkFilePreviewMessage:@""];       // the preview was for the row selected before
    }
    else if (aTableView == saveNetworkDirectoryBrowserTableView)
    {
        [self saveNetworkDirectoryBrowserTableViewSelectionDidChange];
    }
}

//==================================================================================
//	viewForSaveNetworkDirectoryBrowserTableColumn:rowIndex
//==================================================================================

- (NSView *)viewForFileBrowserTableColumn:(NSTableColumn *)aTableColumn rowIndex:(NSInteger)rowIndex
{
    NSView * resultView = NULL;

    if ((self.networkFileDirectoryArray).count > 0)
    {
        NSDictionary * itemDictionary = (self.networkFileDirectoryArray)[rowIndex];
        NSString * fileName = itemDictionary[@"name"];
        NSString * fileNameExtension = fileName.pathExtension;
        NSString * flagsString = itemDictionary[@"flags"];
        unichar fileTypeChar = [flagsString characterAtIndex:0];

        NSString * tableColumnIdentifier= aTableColumn.identifier;
        
        if ([tableColumnIdentifier isEqualToString:@"fileName"] == YES)
        {
            //NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSImage * iconImage = NULL;

            if (@available(macOS 12.0, *))
            {
                UTType * contentType = UTTypeData;
                
                if (fileTypeChar == 'd')
                {
                    contentType = UTTypeFolder;
                }
                else
                {
                    UTType * extensionType = [UTType typeWithFilenameExtension:fileNameExtension];
                    if (extensionType != NULL)
                    {
                        contentType = extensionType;
                    }
                }
                
                iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:contentType];
            }
            else
            {
                #pragma clang diagnostic push
                #pragma clang diagnostic ignored "-Wdeprecated-declarations"
                if (fileTypeChar == 'd')
                {
                    iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:UTTypeFolder];
                }
                else
                {
                    iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:([UTType typeWithFilenameExtension:fileNameExtension] ?: UTTypeData)];
                }
                #pragma clang diagnostic pop
            }
            
            cellView.textField.stringValue = fileName;
            cellView.imageView.objectValue = iconImage;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"listingType"] == YES)
        {
            //NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSString * listingType = @"Unknown";
            
            if ([fileNameExtension isEqualToString:@"svg"] == YES)
            {
                listingType = @"SVG";
            }
            else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
            {
                listingType = @"SVGZ";
            }
            else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
            {
                listingType = @"XHTML";
            }
            else if ([fileNameExtension isEqualToString:@"html"] == YES)
            {
                listingType = @"HTML";
            }
            
            if (fileTypeChar == 'd')
            {
                listingType = @"Folder";
            }
            
            cellView.textField.stringValue = listingType;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"properties"] == YES)
        {
            //NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSString * dateTimeString = itemDictionary[@"dateTime"];
            
            cellView.textField.stringValue = dateTimeString;
            
            resultView = cellView;
        }
        else
        {
            //NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [networkFileBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];
            resultView = cellView;
        }
    }
    
    return resultView;
}



//==================================================================================
//	textDidChange:
//==================================================================================

- (void)textDidChange:(NSNotification *)aNotification
{
    //NSString * name = [aNotification name];
    id object = aNotification.object;
    //NSDictionary * userInfo = [aNotification userInfo];
    NSWindow * aWindow = NULL;
    
    if ([object isKindOfClass:[NSTextField class]] == YES)
    {
        NSTextField * aTextField = object;
        aWindow = aTextField.window;
    }

    if (aWindow == openNetworkConnectionWindow)
    {
        [self openNetworkConnectionTextFieldAction:self];
    }
    else if (aWindow == networkFileBrowserWindow)
    {
    }
    else if (aWindow == saveAsNetworkConnectionWindow)
    {
        [self saveAsNetworkConnectionTextFieldAction:self];
    }
    else if (aWindow == saveAsNetworkDirectoryBrowserWindow)
    {
        [self saveAsBrowserNetworkConnectionTextFieldAction:self];
    }
}

//==================================================================================
//  controlTextDidChange:
//==================================================================================

- (void)controlTextDidChange:(NSNotification *)aNotification
{
    //NSString * name = [aNotification name];
    id object = aNotification.object;
    //NSDictionary * userInfo = [aNotification userInfo];
    NSWindow * aWindow = NULL;
    
    if ([object isKindOfClass:[NSTextField class]] == YES)
    {
        NSTextField * aTextField = object;
        aWindow = aTextField.window;
    }

    if (aWindow == openNetworkConnectionWindow)
    {
        [self openNetworkConnectionTextFieldAction:self];
    }
    else if (aWindow == networkFileBrowserWindow)
    {
    }
    else if (aWindow == saveAsNetworkConnectionWindow)
    {
        [self saveAsNetworkConnectionTextFieldAction:self];
    }
    else if (aWindow == saveAsNetworkDirectoryBrowserWindow)
    {
        [self saveAsBrowserNetworkConnectionTextFieldAction:self];
    }
}

//==================================================================================
//	openMacSVGDocumentWithNetworkConnection:
//==================================================================================

- (IBAction)openMacSVGDocumentWithNetworkConnection:(id)sender
{
    [openNetworkConnectionWindow makeKeyAndOrderFront:self];

    [self openNetworkConnectionTextFieldAction:self];
}

//==================================================================================
//	openNetworkConnectionTextFieldAction:
//==================================================================================

- (IBAction)openNetworkConnectionTextFieldAction:(id)sender
{
    [self openNetworkConnectionTypePopupButtonAction:self];

    NSString * connectionTypeString = openNetworkConnectionTypePopUpButton.titleOfSelectedItem;
    NSString * urlFilePathString = openNetworkUrlFilePathTextField.stringValue;
    //NSString * hostNameString = [openNetworkHostNameTextField stringValue];
    //NSString * portNumberString = [openNetworkPortNumberTextField stringValue];
    NSString * userNameString = openNetworkUserNameTextField.stringValue;
    NSString * passwordString = openNetworkPasswordTextField.stringValue;
    
    NSString * pathExtension = urlFilePathString.pathExtension;
    
    BOOL validPathExtension = NO;
    if ([pathExtension isEqualToString:@"svg"] == YES)
    {
        validPathExtension = YES;
    }
    else if ([pathExtension isEqualToString:@"svgz"] == YES)
    {
        validPathExtension = YES;
    }
    else if ([pathExtension isEqualToString:@"xhtml"] == YES)
    {
        validPathExtension = YES;
    }
    else if ([pathExtension isEqualToString:@"html"] == YES)
    {
        validPathExtension = YES;
    }
    
    BOOL validLoginCredentials = NO;
    if (userNameString.length > 0)
    {
        if (passwordString.length > 0)
        {
            validLoginCredentials = YES;
        }
    }

    if ([connectionTypeString isEqualToString:@"HTTP Web Server"] == YES)
    {
        [openNetworkBrowseFilesButton setEnabled:NO];
        if (urlFilePathString.length > 0)
        {
            if (validPathExtension == YES)
            {
                [openNetworkOpenButton setEnabled:YES];
            }
            else
            {
                [openNetworkOpenButton setEnabled:NO];
            }
        }
        else
        {
            [openNetworkOpenButton setEnabled:NO];
        }
    }
    else if ([connectionTypeString isEqualToString:@"SFTP Server"] == YES)
    {
        if (urlFilePathString.length > 0)
        {
            [openNetworkBrowseFilesButton setEnabled:YES];
            if (validPathExtension == YES)
            {
                [openNetworkOpenButton setEnabled:YES];
            }
            else
            {
                [openNetworkOpenButton setEnabled:NO];
            }
        }
        else
        {
            [openNetworkBrowseFilesButton setEnabled:NO];
            [openNetworkOpenButton setEnabled:NO];
        }
    }
    else if ([connectionTypeString isEqualToString:@"SSH Connection"] == YES)
    {
        if (validLoginCredentials == YES)
        {
            if (urlFilePathString.length > 0)
            {
                [openNetworkBrowseFilesButton setEnabled:YES];
                if (validPathExtension == YES)
                {
                    [openNetworkOpenButton setEnabled:YES];
                }
                else
                {
                    [openNetworkOpenButton setEnabled:NO];
                }
            }
            else
            {
                [openNetworkBrowseFilesButton setEnabled:YES];
                [openNetworkOpenButton setEnabled:NO];
            }
        }
        else
        {
            [openNetworkBrowseFilesButton setEnabled:NO];
            [openNetworkOpenButton setEnabled:NO];
        }
    }
}

//==================================================================================
//	openNetworkConnectionTypePopupButtonAction:
//==================================================================================

- (IBAction)openNetworkConnectionTypePopupButtonAction:(id)sender
{
    NSString * connectionTypeString = openNetworkConnectionTypePopUpButton.titleOfSelectedItem;

    if ([connectionTypeString isEqualToString:@"HTTP Web Server"] == YES)
    {
        openNetworkHostNameLabel.hidden = YES;
        openNetworkHostNameTextField.hidden = YES;
        openNetworkPortNumberLabel.hidden = YES;
        openNetworkPortNumberTextField.hidden = YES;
        openNetworkUserNameLabel.hidden = YES;
        openNetworkUserNameTextField.hidden = YES;
        openNetworkPasswordLabel.hidden = YES;
        openNetworkPasswordTextField.hidden = YES;
    }
    else if ([connectionTypeString isEqualToString:@"SFTP Server"] == YES)
    {
        openNetworkHostNameLabel.hidden = NO;
        openNetworkHostNameTextField.hidden = NO;
        openNetworkPortNumberLabel.hidden = NO;
        openNetworkPortNumberTextField.hidden = NO;
        openNetworkUserNameLabel.hidden = NO;
        openNetworkUserNameTextField.hidden = NO;
        openNetworkPasswordLabel.hidden = NO;
        openNetworkPasswordTextField.hidden = NO;
    }
    else if ([connectionTypeString isEqualToString:@"SSH Connection"] == YES)
    {
        openNetworkHostNameLabel.hidden = NO;
        openNetworkHostNameTextField.hidden = NO;
        openNetworkPortNumberLabel.hidden = NO;
        openNetworkPortNumberTextField.hidden = NO;
        openNetworkUserNameLabel.hidden = NO;
        openNetworkUserNameTextField.hidden = NO;
        openNetworkPasswordLabel.hidden = NO;
        openNetworkPasswordTextField.hidden = NO;
    }
}

//==================================================================================
//	networkFileBrowserDirectoryPopUpButtonAction:
//==================================================================================

- (IBAction)networkFileBrowserDirectoryPopUpButtonAction:(id)sender
{
    NSString * networkAccessMethod = (self.workingConnectionDictionary)[@"connectionType"];
    //NSString * oldNetworkDirectoryPath = [self.workingConnectionDictionary objectForKey:@"urlFilePath"];
    NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
    NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
    NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
    NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

    NSString * hostAddrString = hostNameString;

    NSInteger selectedIndex = networkFileBrowserDirectoryPopUpButton.indexOfSelectedItem;
    
    NSMutableString * networkDirectoryPath = [NSMutableString string];
    
    for (NSInteger i = 0; i <= selectedIndex; i++)
    {
        NSMenuItem * componentItem = [networkFileBrowserDirectoryPopUpButton itemAtIndex:i];
        NSString * componentString = componentItem.title;
        [networkDirectoryPath appendString:componentString];
        
        if (i > 0)
        {
            [networkDirectoryPath appendString:@"/"];
        }
    }

    NSDictionary * connectionDictionary = @{@"connectionType": networkAccessMethod,
            @"urlFilePath": networkDirectoryPath,
            @"hostName": hostAddrString,
            @"portNumber": portNumberString,
            @"userName": userNameString,
            @"password": passwordString};
    
    self.workingConnectionDictionary = connectionDictionary;

    [self loadNetworkFileBrowserForSSHConnection:connectionDictionary];
}

//==================================================================================
//	openNetworkConnectionCancelButtonAction:
//==================================================================================

- (IBAction)openNetworkConnectionCancelButtonAction:(id)sender
{
    [openNetworkConnectionWindow orderOut:self];
}

//==================================================================================
//	openNetworkConnectionOpenButtonAction:
//==================================================================================

- (IBAction)openNetworkConnectionOpenButtonAction:(id)sender
{
    NSString * connectionTypeString = openNetworkConnectionTypePopUpButton.titleOfSelectedItem;
    NSString * urlFilePathString = openNetworkUrlFilePathTextField.stringValue;
    NSString * hostNameString = openNetworkHostNameTextField.stringValue;
    NSString * portNumberString = openNetworkPortNumberTextField.stringValue;
    NSString * userNameString = openNetworkUserNameTextField.stringValue;
    NSString * passwordString = openNetworkPasswordTextField.stringValue;

    NSString * hostAddrString = hostNameString;

    NSDictionary * connectionDictionary = @{@"connectionType": connectionTypeString,
            @"urlFilePath": urlFilePathString,
            @"hostName": hostAddrString,
            @"portNumber": portNumberString,
            @"userName": userNameString,
            @"password": passwordString};
    
    self.workingConnectionDictionary = connectionDictionary;
 
    [openNetworkConnectionWindow orderOut:self];

    if ([connectionTypeString isEqualToString:@"HTTP Web Server"] == YES)
    {
        [self openMacSVGDocumentWithHTTPConnection];
    }
    else if ([connectionTypeString isEqualToString:@"SFTP Server"] == YES)
    {
        [self openMacSVGDocumentWithSftpConnection];
    }
    else if ([connectionTypeString isEqualToString:@"SSH Connection"] == YES)
    {
        [self openMacSVGDocumentWithScpConnection];
    }
}

//==================================================================================
//	openNetworkConnectionBrowseFilesButtonAction:
//==================================================================================

- (IBAction)openNetworkConnectionBrowseFilesButtonAction:(id)sender
{
    NSString * connectionTypeString = openNetworkConnectionTypePopUpButton.titleOfSelectedItem;
    NSString * urlFilePathString = openNetworkUrlFilePathTextField.stringValue;
    NSString * hostNameString = openNetworkHostNameTextField.stringValue;
    NSString * portNumberString = openNetworkPortNumberTextField.stringValue;
    NSString * userNameString = openNetworkUserNameTextField.stringValue;
    NSString * passwordString = openNetworkPasswordTextField.stringValue;

    NSString * hostAddrString = hostNameString;

    NSDictionary * connectionDictionary = @{@"connectionType": connectionTypeString,
            @"urlFilePath": urlFilePathString,
            @"hostName": hostAddrString,
            @"portNumber": portNumberString,
            @"userName": userNameString,
            @"password": passwordString};

    [openNetworkConnectionWindow orderOut:self];
    
    [networkFileBrowserWindow makeKeyAndOrderFront:self];
    
    [self loadNetworkFileBrowserForConnection:connectionDictionary];
}

//==================================================================================
//	networkFileBrowserCancelButtonAction:
//==================================================================================

- (IBAction)networkFileBrowserCancelButtonAction:(id)sender
{
    self.networkFileDirectoryArray = @[];
    [networkFileBrowserTableView reloadData];
    [networkFileBrowserWindow orderOut:self];
}

//==================================================================================
//	networkFileBrowserOpenButtonAction:
//==================================================================================

- (IBAction)networkFileBrowserOpenButtonAction:(id)sender
{
    [self openFileListingItem:self];
}

//==================================================================================
//	networkFileBrowserPreviewFileButtonAction:
//==================================================================================

- (IBAction)networkFileBrowserPreviewFileButtonAction:(id)sender
{
    NSInteger rowIndex = networkFileBrowserTableView.selectedRow;
    NSDictionary * listing = ((rowIndex >= 0) && (rowIndex < (NSInteger)self.networkFileDirectoryArray.count)) ?
            self.networkFileDirectoryArray[rowIndex] : NULL;
    NSString * name = listing[@"name"];
    
    if ([listing[@"flags"] hasPrefix:@"d"] || ([@[@"svg", @"svgz"] containsObject:name.pathExtension.lowercaseString] == NO))
    {
        [self showNetworkFilePreviewMessage:@"Select an SVG file in the list, then click Preview File."];
        return;
    }
    
    [self showNetworkFilePreviewMessage:@""];
    networkFileBrowserLabelTextField.stringValue = @"Loading preview\u2026";
    [networkFileBrowserLabelTextField display];
    
    NSError * error = NULL;
    NSData * data = [self dataOfNetworkFileNamed:name error:&error];
    networkFileBrowserLabelTextField.stringValue = @"SVG file preview";
    
    if ((data == NULL) || (error != NULL))      // a failed download can also return empty data
    {
        [self showNetworkError:error message:[NSString stringWithFormat:
                @"macSVG could not load a preview of \u201c%@\u201d.", name]];
        return;
    }
    
    const unsigned char * bytes = data.bytes;
    if ((data.length > 2) && (bytes[0] == 0x1f) && (bytes[1] == 0x8b))
    {
        data = [self gzipInflate:data];
    }
    
    NSXMLDocument * document = (data.length > 0) ? [MacSVGLongValueReader documentWithData:data
            options:NSXMLNodeLoadExternalEntitiesNever forOutline:NO error:NULL] : NULL;
    NSXMLElement * rootElement = document.rootElement;
    if (([rootElement.localName isEqualToString:@"svg"] == NO)
            || ([rootElement.URI isEqualToString:@"http://www.w3.org/2000/svg"] == NO))
    {
        [self showNetworkFilePreviewMessage:@"This file cannot be shown, because it is not a complete SVG document."];
        return;
    }
    
    // As an <img>, a file from a server runs no scripts and loads nothing else
    [self showNetworkFilePreviewHTML:[NSString stringWithFormat:
            @"<img style='position:absolute;left:0;top:0;width:100%%;height:100%%;object-fit:contain' "
            "src='data:image/svg+xml;base64,%@'>", [data base64EncodedStringWithOptions:0]]];
}

//==================================================================================
//	dataOfNetworkFileNamed:error:
//==================================================================================

- (NSData *)dataOfNetworkFileNamed:(NSString *)name error:(NSError **)error
{
    NSDictionary * connection = self.workingConnectionDictionary;
    NSString * path = [MacSVGServerPath transferPathForPath:
            [connection[@"urlFilePath"] stringByAppendingPathComponent:name]];
    
    if ([connection[@"connectionType"] isEqualToString:@"SSH Connection"])
    {
        return [[[SCPDownload alloc] init] execSCPDownloadHostaddr:connection[@"hostName"] port:connection[@"portNumber"]
                user:connection[@"userName"] password:connection[@"password"] scppath:path sshError:error];
    }
    
    return [[[SFTPDownload alloc] init] execSFTPDownloadHostaddr:connection[@"hostName"] port:connection[@"portNumber"]
            user:connection[@"userName"] password:connection[@"password"] sftppath:path sftpError:error];
}

//==================================================================================
//	showNetworkFilePreviewMessage:
//==================================================================================

- (void)showNetworkFilePreviewMessage:(NSString *)message
{
    [self showNetworkFilePreviewHTML:[NSString stringWithFormat:
            @"<p style='font:12px -apple-system;color:#555;text-align:center;padding:40px 10px'>%@</p>", message]];
}

- (void)showNetworkFilePreviewHTML:(NSString *)html
{
    [networkFileBrowserPreviewWebView.mainFrame loadHTMLString:[NSString stringWithFormat:
            @"<!DOCTYPE html><body style='margin:0;background:white;overflow:hidden'>%@</body>", html] baseURL:nil];
}

//==================================================================================
//	setNetworkFileDirectoryArray:
//==================================================================================

- (void)setNetworkFileDirectoryArray:(NSArray *)networkFileDirectoryArray
{
    _networkFileDirectoryArray = networkFileDirectoryArray;
    [self showNetworkFilePreviewMessage:@""];       // another folder, or the window closes
}

//==================================================================================
//	loadNetworkFileBrowserForConnection:
//==================================================================================

- (void)loadNetworkFileBrowserForConnection:(NSDictionary *)connectionDictionary
{
    self.workingConnectionDictionary = connectionDictionary;

    NSString * connectionTypeString = connectionDictionary[@"connectionType"];
    
    if ([connectionTypeString isEqualToString:@"HTTP Web Server"] == YES)
    {
        // not a valid function for HTTP
    }
    else if ([connectionTypeString isEqualToString:@"SFTP Server"] == YES)
    {
        [self loadNetworkFileBrowserForSFTPConnection:connectionDictionary];
    }
    else if ([connectionTypeString isEqualToString:@"SSH Connection"] == YES)
    {
        [self loadNetworkFileBrowserForSSHConnection:connectionDictionary];
    }
}

//==================================================================================
//	loadNetworkFileBrowserForSSHConnection:
//==================================================================================

- (void)loadNetworkFileBrowserForSSHConnection:(NSDictionary *)connectionDictionary
{
    //NSString * connectionTypeString = [connectionDictionary objectForKey:@"connectionType"];
    NSString * urlFilePathString = connectionDictionary[@"urlFilePath"];
    NSString * hostNameString = connectionDictionary[@"hostName"];
    NSString * portNumberString = connectionDictionary[@"portNumber"];
    NSString * userNameString = connectionDictionary[@"userName"];
    NSString * passwordString = connectionDictionary[@"password"];

    NSString * hostAddrString = hostNameString;

    NSImage * iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:UTTypeFolder];
    iconImage.size = NSMakeSize(16,16);
    
    [networkFileBrowserDirectoryPopUpButton removeAllItems];
    
    [networkFileBrowserDirectoryPopUpButton addItemWithTitle:@"/"];
    NSMenuItem * menuItem = [networkFileBrowserDirectoryPopUpButton itemAtIndex:0];
    menuItem.image = iconImage;

    NSArray * pathArray = [urlFilePathString componentsSeparatedByString:@"/"];
    NSInteger pathArrayCount = pathArray.count;
    for (NSInteger i = 0; i < pathArrayCount; i++)
    {
        NSString * directoryString = pathArray[i];
        if (directoryString.length > 0)
        {
            NSString * fileNameExtension = directoryString.pathExtension;
            BOOL displayListing = YES;
            if ([fileNameExtension isEqualToString:@"svg"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"html"] == YES)
            {
                displayListing = NO;
            }

            if (displayListing == YES)
            {
                [networkFileBrowserDirectoryPopUpButton addItemWithTitle:directoryString];
                
                NSInteger lastItemIndex = networkFileBrowserDirectoryPopUpButton.numberOfItems - 1;
                NSMenuItem * menuItem = [networkFileBrowserDirectoryPopUpButton itemAtIndex:lastItemIndex];
                menuItem.image = iconImage;
            }
        }
    }
    NSInteger lastItemIndex = networkFileBrowserDirectoryPopUpButton.numberOfItems - 1;
    [networkFileBrowserDirectoryPopUpButton selectItemAtIndex:lastItemIndex];
    
    int portNumber = portNumberString.intValue;

    DFSSHServer *server = [[DFSSHServer alloc] init];   

    [server setSSHHost:hostAddrString port:portNumber user:userNameString key:@"" keypub:@"" password:passwordString];

    DFSSHConnector *connection = [[DFSSHConnector alloc] init];

    [connection connect:server connectionType:[DFSSHConnectionType auto]];

    if ([server connectionStatus] == YES)
    {
        NSString * lsCommandString = [NSString stringWithFormat:@"ls -l -w 160 %@", [MacSVGServerPath wordForPath:urlFilePathString]];
        
        NSNumber * timeoutNumber = @60.0;
        NSError * sshError = NULL;
        NSString * lsDirectoryResult = [SSHCommand execCommand:lsCommandString server:server timeout:timeoutNumber sshError:&sshError];

        [connection closeSSH:server];
        
        NSArray * directoryListingArray = [lsDirectoryResult componentsSeparatedByString:@"\n"];
        //NSInteger directoryListingArrayCount = [directoryListingArray count];

        //NSLog(@"lsCommandString = %@", lsCommandString);
        //NSLog(@"directoryListingArrayCount = %ld", (long)directoryListingArrayCount);
        
        // -rw-r--r--.  1 dsward   apache     74241 Nov 28  2011 firstsvg.svg
        // -rw-r--r--. 1 dsward dsward   19327 Feb 11  2012 Accelerate_Graphic_for_Animation2.svg
        // -rw-r--r--. 1 dsward dsward   19327 Feb 11  2012 Accelerate_Graphic_for_Animation2.svg
        // 0....5...10...15...20...25...30...35...40...45...50...55...60...65...70...75
        
        NSMutableArray * formattedDirectoryArray = [NSMutableArray array];
        
        for (NSString * listingString in directoryListingArray)
        {
            NSArray * listingArray = [listingString componentsSeparatedByString:@" "];
            
            //NSLog(@"listingArray = %@", listingArray);
            
            NSInteger listingArrayCount = listingArray.count;
            
            if (listingArrayCount > 6)
            {
                NSString * flagsString = @"";
                NSString * ownerString = @"";
                NSString * groupString = @"";
                NSString * sizeString = @"";
                NSString * dateTimeString = @"";
                NSString * nameString = @"";

                NSInteger fieldIndex = 0;
                for (NSInteger i = 0; i < listingArrayCount; i++)
                {
                    NSString * listingComponent = listingArray[i];
                    
                    if (listingComponent.length > 0)
                    {
                        switch (fieldIndex)
                        {
                            case 0:
                                flagsString = listingComponent;
                                fieldIndex++;
                                break;

                            case 1:
                                fieldIndex++;
                                break;

                            case 2:
                                ownerString = listingComponent;
                                fieldIndex++;
                                break;

                            case 3:
                                groupString = listingComponent;
                                fieldIndex++;
                                break;

                            case 4:
                                sizeString = listingComponent;
                                fieldIndex++;
                                break;

                            case 5:
                                if (dateTimeString.length > 0)
                                {
                                    dateTimeString = [dateTimeString stringByAppendingString:@" "];
                                }
                                dateTimeString = [dateTimeString stringByAppendingString:listingComponent];
                                if (dateTimeString.length > 9)
                                {
                                    fieldIndex++;
                                }
                                break;

                            case 6:
                                if (nameString.length > 0)
                                {
                                    nameString = [nameString stringByAppendingString:@" "];
                                }
                                nameString = [nameString stringByAppendingString:listingComponent];
                                break;
                            default:
                                break;
                        }
                        
                    }
                }
                
                NSString * fileNameExtension = nameString.pathExtension;
                
                BOOL displayListing = NO;
                
                if ([fileNameExtension isEqualToString:@"svg"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"html"] == YES)
                {
                    displayListing = YES;
                }
                
                unichar fileTypeChar = [flagsString characterAtIndex:0];
                if (fileTypeChar == 'd')
                {
                    displayListing = YES;
                }

                if (displayListing == YES)
                {
                    NSDictionary * formattedListingDictionary = @{@"flags": flagsString,
                            @"owner": ownerString,
                            @"group": groupString,
                            @"size": sizeString,
                            @"dateTime": dateTimeString,
                            @"name": nameString};

                    [formattedDirectoryArray addObject:formattedListingDictionary];
                }
            }
        }

        self.networkFileDirectoryArray = formattedDirectoryArray;
    }
    else
    {
        [connection closeSSH:server];
        [self showConnectionError:server.connectionError forHost:hostNameString];
    }

    networkFileBrowserTableView.target = self;
    networkFileBrowserTableView.doubleAction = @selector(openFileListingItem:);
    [networkFileBrowserTableView reloadData];
}

//==================================================================================
//	loadNetworkFileBrowserForSFTPConnection:
//==================================================================================

- (void)loadNetworkFileBrowserForSFTPConnection:(NSDictionary *)connectionDictionary
{
    //NSString * connectionTypeString = [connectionDictionary objectForKey:@"connectionType"];
    NSString * urlFilePathString = connectionDictionary[@"urlFilePath"];
    NSString * hostNameString = connectionDictionary[@"hostName"];
    NSString * portNumberString = connectionDictionary[@"portNumber"];
    NSString * userNameString = connectionDictionary[@"userName"];
    NSString * passwordString = connectionDictionary[@"password"];

    NSString * hostAddrString = hostNameString;

    NSImage * iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:UTTypeFolder];
    iconImage.size = NSMakeSize(16,16);
    
    [networkFileBrowserDirectoryPopUpButton removeAllItems];

    [networkFileBrowserDirectoryPopUpButton addItemWithTitle:@"/"];
    NSMenuItem * menuItem = [networkFileBrowserDirectoryPopUpButton itemAtIndex:0];
    menuItem.image = iconImage;

    NSArray * pathArray = [urlFilePathString componentsSeparatedByString:@"/"];
    NSInteger pathArrayCount = pathArray.count;
    for (NSInteger i = 0; i < pathArrayCount; i++)
    {
        NSString * directoryString = pathArray[i];
        if (directoryString.length > 0)
        {
            NSString * fileNameExtension = directoryString.pathExtension;
            BOOL displayListing = YES;
            if ([fileNameExtension isEqualToString:@"svg"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"html"] == YES)
            {
                displayListing = NO;
            }

            if (displayListing == YES)
            {
                [networkFileBrowserDirectoryPopUpButton addItemWithTitle:directoryString];
                
                NSInteger lastItemIndex = networkFileBrowserDirectoryPopUpButton.numberOfItems - 1;
                NSMenuItem * menuItem = [networkFileBrowserDirectoryPopUpButton itemAtIndex:lastItemIndex];
                menuItem.image = iconImage;
            }
        }
    }
    NSInteger lastItemIndex = networkFileBrowserDirectoryPopUpButton.numberOfItems - 1;
    [networkFileBrowserDirectoryPopUpButton selectItemAtIndex:lastItemIndex];
 
/*
    int portNumber = [portNumberString intValue];

    DFSSHServer *server = [[DFSSHServer alloc] init];   

    [server setSSHHost:hostNameString port:portNumber user:userNameString key:@"" keypub:@"" password:passwordString];

    DFSSHConnector *connection = [[DFSSHConnector alloc] init];

    [connection connect:server connectionType:[DFSSHConnectionType auto]];

    if ([server connectionStatus] == YES)
    {
    }
    else
    {
        [connection closeSSH:server];
    }
*/

    SFTPReadDir * sftpReadDir = [[SFTPReadDir alloc] init];
    
    NSError * sftpError = NULL;
    
    NSString * lsDirectoryResult = [sftpReadDir execSFTPReadDir:hostAddrString port:portNumberString user:userNameString
            password:passwordString sftppath:urlFilePathString sftpError:&sftpError];
    
    if (sftpError != NULL)
    {
        [self showConnectionError:sftpError forHost:hostNameString];
    }
    
    NSArray * directoryListingArray = [lsDirectoryResult componentsSeparatedByString:@"\n"];
    //NSInteger directoryListingArrayCount = [directoryListingArray count];

    //NSLog(@"lsCommandString = %@", lsCommandString);
    //NSLog(@"directoryListingArrayCount = %ld", (long)directoryListingArrayCount);
    
    // -rw-r--r--.  1 dsward   apache     74241 Nov 28  2011 firstsvg.svg
    // -rw-r--r--. 1 dsward dsward   19327 Feb 11  2012 Accelerate_Graphic_for_Animation2.svg
    // -rw-r--r--. 1 dsward dsward   19327 Feb 11  2012 Accelerate_Graphic_for_Animation2.svg
    // 0....5...10...15...20...25...30...35...40...45...50...55...60...65...70...75
    
    NSMutableArray * formattedDirectoryArray = [NSMutableArray array];
    
    for (NSString * listingString in directoryListingArray)
    {
        NSArray * listingArray = [listingString componentsSeparatedByString:@" "];
        
        //NSLog(@"listingArray = %@", listingArray);
        
        NSInteger listingArrayCount = listingArray.count;
        
        if (listingArrayCount > 6)
        {
            NSString * flagsString = @"";
            NSString * ownerString = @"";
            NSString * groupString = @"";
            NSString * sizeString = @"";
            NSString * dateTimeString = @"";
            NSString * nameString = @"";

            NSInteger fieldIndex = 0;
            for (NSInteger i = 0; i < listingArrayCount; i++)
            {
                NSString * listingComponent = listingArray[i];
                
                if (listingComponent.length > 0)
                {
                    switch (fieldIndex)
                    {
                        case 0:
                            flagsString = listingComponent;
                            fieldIndex++;
                            break;

                        case 1:
                            fieldIndex++;
                            break;

                        case 2:
                            ownerString = listingComponent;
                            fieldIndex++;
                            break;

                        case 3:
                            groupString = listingComponent;
                            fieldIndex++;
                            break;

                        case 4:
                            sizeString = listingComponent;
                            fieldIndex++;
                            break;

                        case 5:
                            if (dateTimeString.length > 0)
                            {
                                dateTimeString = [dateTimeString stringByAppendingString:@" "];
                            }
                            dateTimeString = [dateTimeString stringByAppendingString:listingComponent];
                            if (dateTimeString.length > 9)
                            {
                                fieldIndex++;
                            }
                            break;

                        case 6:
                            if (nameString.length > 0)
                            {
                                nameString = [nameString stringByAppendingString:@" "];
                            }
                            nameString = [nameString stringByAppendingString:listingComponent];
                            break;
                        default:
                            break;
                    }
                    
                }
            }
            
            NSString * fileNameExtension = nameString.pathExtension;
            
            BOOL displayListing = NO;
            
            if ([fileNameExtension isEqualToString:@"svg"] == YES)
            {
                displayListing = YES;
            }
            else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
            {
                displayListing = YES;
            }
            else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
            {
                displayListing = YES;
            }
            else if ([fileNameExtension isEqualToString:@"html"] == YES)
            {
                displayListing = YES;
            }
            
            unichar fileTypeChar = [flagsString characterAtIndex:0];
            if (fileTypeChar == 'd')
            {
                displayListing = YES;
            }

            unichar fileNameChar = [nameString characterAtIndex:0];
            if (fileNameChar == '.')
            {
                displayListing = NO;
            }

            if (displayListing == YES)
            {
                NSDictionary * formattedListingDictionary = @{@"flags": flagsString,
                        @"owner": ownerString,
                        @"group": groupString,
                        @"size": sizeString,
                        @"dateTime": dateTimeString,
                        @"name": nameString};

                [formattedDirectoryArray addObject:formattedListingDictionary];
            }
        }
    }
    
    NSArray * sortedDirectoryArray = [formattedDirectoryArray
            sortedArrayUsingFunction:directoryListingSort context:NULL];

    self.networkFileDirectoryArray = sortedDirectoryArray;

    networkFileBrowserTableView.target = self;
    networkFileBrowserTableView.doubleAction = @selector(openFileListingItem:);
    [networkFileBrowserTableView reloadData];
}

//==================================================================================
//	directoryListingSort()
//==================================================================================

NSComparisonResult directoryListingSort(id listing1, id listing2, void *context)
{
    NSComparisonResult sortResult = NSOrderedSame;

    NSDictionary * listingDictionary1 = listing1;
    NSDictionary * listingDictionary2 = listing2;

    NSString * name1 = listingDictionary1[@"name"];
    NSString * name2 = listingDictionary2[@"name"];

    sortResult = [name1 compare:name2];

    return sortResult;
}

//==================================================================================
//	openFileListingItem:
//==================================================================================

- (IBAction)openFileListingItem:(id)sender
{
    NSInteger rowIndex = networkFileBrowserTableView.selectedRow;
    
    if (rowIndex != -1)
    {
        NSDictionary * listingDictionary = (self.networkFileDirectoryArray)[rowIndex];
        
        NSString * flagsString = listingDictionary[@"flags"];
        //NSString * ownerString = [listingDictionary objectForKey:@"owner"];
        //NSString * groupString = [listingDictionary objectForKey:@"group"];
        //NSString * sizeString = [listingDictionary objectForKey:@"size"];
        //NSString * dateTimeString = [listingDictionary objectForKey:@"dateTime"];
        NSString * nameString = listingDictionary[@"name"];

        NSString * networkAccessMethod = (self.workingConnectionDictionary)[@"connectionType"];
        NSString * networkDirectoryPath = (self.workingConnectionDictionary)[@"urlFilePath"];
        NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
        NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
        NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
        NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

        NSString * hostAddrString = hostNameString;

        networkDirectoryPath = [networkDirectoryPath stringByAppendingPathComponent:nameString];
        
        NSDictionary * connectionDictionary = @{@"connectionType": networkAccessMethod,
                @"urlFilePath": networkDirectoryPath,
                @"hostName": hostAddrString,
                @"portNumber": portNumberString,
                @"userName": userNameString,
                @"password": passwordString};
        
        self.workingConnectionDictionary = connectionDictionary;

        BOOL isDirectory = NO;
        unichar fileTypeChar = [flagsString characterAtIndex:0];
        if (fileTypeChar == 'd')
        {
            isDirectory = YES;
        }
        
        if (isDirectory == YES)
        {
            if ([networkAccessMethod isEqualToString:@"SFTP Server"] == YES)
            {
                [self loadNetworkFileBrowserForSFTPConnection:connectionDictionary];
            }
            else if ([networkAccessMethod isEqualToString:@"SSH Connection"] == YES)
            {
                [self loadNetworkFileBrowserForSSHConnection:connectionDictionary];
            }
        }
        else
        {
            self.networkFileDirectoryArray = @[];
            [networkFileBrowserTableView reloadData];
            [networkFileBrowserWindow orderOut:self];
            
            if ([networkAccessMethod isEqualToString:@"SFTP Server"] == YES)
            {
                [self openMacSVGDocumentWithSftpConnection];
            }
            else if ([networkAccessMethod isEqualToString:@"SSH Connection"] == YES)
            {
                [self openMacSVGDocumentWithScpConnection];
            }
        }
    }
}

//==================================================================================
//	showOpenError:forFilePath:
//==================================================================================

- (void)showOpenError:(NSError *)error forFilePath:(NSString *)filePath
{
    [self showNetworkError:error message:[NSString stringWithFormat:
            @"macSVG could not open \u201c%@\u201d.", filePath.lastPathComponent]];
}

//==================================================================================
//	showConnectionError:forHost:
//==================================================================================

- (void)showConnectionError:(NSError *)error forHost:(NSString *)hostName
{
    [self showNetworkError:error message:[NSString stringWithFormat:
            @"macSVG could not connect to \u201c%@\u201d.", hostName]];
}

//==================================================================================
//	showNetworkError:message:
//==================================================================================

- (void)showNetworkError:(NSError *)error message:(NSString *)message
{
    NSString * reason = @"Check your user name, password and network settings, and try again.";
    
    if (error != NULL)
    {
        // the SFTP and SCP classes put some messages in the error domain
        BOOL messageIsInDomain = (error.userInfo.count == 0) && ([error.domain containsString:@" "] == YES);
        reason = (messageIsInDomain == YES) ? error.domain : error.localizedDescription;
    }

    NSAlert * errorAlert = [[NSAlert alloc] init];
    errorAlert.messageText = message;
    [errorAlert addButtonWithTitle:@"OK"];
    errorAlert.informativeText = reason;
    
    [errorAlert runModal];
}

//==================================================================================
//	openMacSVGDocumentWithScpConnection:
//==================================================================================

- (void)openMacSVGDocumentWithScpConnection
{
    //NSString * networkAccessMethod = [self.workingConnectionDictionary objectForKey:@"connectionType"];
    NSString * urlFilePath = (self.workingConnectionDictionary)[@"urlFilePath"];
    NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
    NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
    NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
    NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

    NSString * hostAddrString = hostNameString;

    SCPDownload * scpDownload = [[SCPDownload alloc] init];
    NSError * sshError = NULL;
    NSData * fileData = [scpDownload execSCPDownloadHostaddr:hostAddrString port:portNumberString user:userNameString
            password:passwordString scppath:[MacSVGServerPath transferPathForPath:urlFilePath] sshError:&sshError];
    
    // a failed download can also return empty data
    if ((fileData == NULL) || (sshError != NULL))
    {
        [self showOpenError:sshError forFilePath:urlFilePath];
    }
    else
    {
        NSString * pathExtension = urlFilePath.pathExtension;
        
        if ([pathExtension isEqualToString:@"svgz"] == YES)
        {
            fileData = [self gzipInflate:fileData];
        }
    
        //NSString * fileString = [[NSString alloc] initWithData:fileData encoding:NSUTF8StringEncoding];
        //NSLog(@"fileData = %@", fileString);

        NSError * docError = NULL;

        MacSVGDocument * macSVGDocument = [[NSDocumentController sharedDocumentController]
                openUntitledDocumentAndDisplay:NO error:&docError];
        
        //BOOL result = [macSVGDocument readFromData:fileData
        //        ofType:typeName error:&docError];
        BOOL result = [macSVGDocument readFromData:fileData
                ofType:@"MacSVGDocument" error:&docError];
        
        if (result == YES)
        {
            macSVGDocument.fileNameExtension = pathExtension;
            macSVGDocument.networkConnectionDictionary = self.workingConnectionDictionary;
            
            NSString * documentTitle = urlFilePath.lastPathComponent;
            macSVGDocument.displayName = documentTitle;
        
            [macSVGDocument makeWindowControllers];
            [macSVGDocument showWindows];
        }
        else
        {
            [macSVGDocument close];
            [self showOpenError:docError forFilePath:urlFilePath];
        }
    }
}

//==================================================================================
//	openMacSVGDocumentWithSftpConnection
//==================================================================================

- (void)openMacSVGDocumentWithSftpConnection
{
    //NSString * networkAccessMethod = [self.workingConnectionDictionary objectForKey:@"connectionType"];
    NSString * urlFilePath = (self.workingConnectionDictionary)[@"urlFilePath"];
    NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
    NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
    NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
    NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

    NSString * hostAddrString = hostNameString;

    SFTPDownload * sftpDownload = [[SFTPDownload alloc] init];
    
    NSError * sftpError = NULL;
    
    NSData * fileData = [sftpDownload execSFTPDownloadHostaddr:hostAddrString port:portNumberString user:userNameString
            password:passwordString sftppath:[MacSVGServerPath transferPathForPath:urlFilePath] sftpError:&sftpError];

    // a failed download can also return empty data
    if ((fileData == NULL) || (sftpError != NULL))
    {
        [self showOpenError:sftpError forFilePath:urlFilePath];
    }
    else
    {
        //NSString * fileString = [[NSString alloc] initWithData:fileData encoding:NSUTF8StringEncoding];
        //NSLog(@"fileData = %@", fileString);

        NSError * docError = NULL;

        MacSVGDocument * macSVGDocument = [[NSDocumentController sharedDocumentController]
                openUntitledDocumentAndDisplay:NO error:&docError];
        
        NSString * typeName = urlFilePath.pathExtension;
        
        BOOL result = [macSVGDocument readFromData:fileData
                ofType:typeName error:&docError];
        
        if (result == YES)
        {
            macSVGDocument.fileNameExtension = typeName;
            macSVGDocument.networkConnectionDictionary = self.workingConnectionDictionary;
        
            [macSVGDocument makeWindowControllers];
            [macSVGDocument showWindows];
        }
        else
        {
            [macSVGDocument close];
            [self showOpenError:docError forFilePath:urlFilePath];
        }
    }
}

//==================================================================================
//	openMacSVGDocumentWithHTTPConnection
//==================================================================================

- (void)openMacSVGDocumentWithHTTPConnection
{
    //NSString * networkAccessMethod = [self.workingConnectionDictionary objectForKey:@"connectionType"];
    NSString * urlFilePath = (self.workingConnectionDictionary)[@"urlFilePath"];
    //NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
    //NSString * portNumberString = [self.workingConnectionDictionary objectForKey:@"portNumber"];
    //NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
    //NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

    NSString * svgString = NULL;
    NSError * svgError = NULL;

    NSURL * svgURL = [NSURL URLWithString:urlFilePath];
    
    if (svgURL != NULL)
    {
        svgString = [[NSString alloc] initWithContentsOfURL:svgURL encoding:NSUTF8StringEncoding error:&svgError];
        
        if (svgString != NULL)
        {
            NSRange svgStartRange = [svgString rangeOfString:@"<svg"];
            
            if (svgStartRange.location != NSNotFound) 
            {
                svgString = [svgString substringFromIndex:svgStartRange.location];
            }
        }
    }

    //NSData * fileData = [sftpDownload execSFTPDownloadHostaddr:hostAddrString user:userNameString
    //        password:passwordString sftppath:[MacSVGServerPath transferPathForPath:urlFilePath] sftpError:&sftpError];
    
    NSData * fileData = [svgString dataUsingEncoding:NSUTF8StringEncoding];

    if (fileData == NULL)
    {
        [self showOpenError:svgError forFilePath:urlFilePath];
    }
    else
    {
        //NSString * fileString = [[NSString alloc] initWithData:fileData encoding:NSUTF8StringEncoding];
        //NSLog(@"fileData = %@", fileString);

        NSError * docError = NULL;

        MacSVGDocument * macSVGDocument = [[NSDocumentController sharedDocumentController]
                openUntitledDocumentAndDisplay:NO error:&docError];
        
        NSString * typeName = urlFilePath.pathExtension;
        
        BOOL result = [macSVGDocument readFromData:fileData
                ofType:typeName error:&docError];
        
        if (result == YES)
        {
            macSVGDocument.fileNameExtension = typeName;
            macSVGDocument.networkConnectionDictionary = self.workingConnectionDictionary;
        
            [macSVGDocument makeWindowControllers];
            [macSVGDocument showWindows];
        }
        else
        {
            [macSVGDocument close];
            [self showOpenError:docError forFilePath:urlFilePath];
        }
    }
}

//==================================================================================
//	runServerCommand:networkConnectionDictionary:error:
//==================================================================================

// Returns what the command prints, or NULL if it fails, with what the server says about it.
- (NSString *)runServerCommand:(NSString *)command
        networkConnectionDictionary:(NSDictionary *)networkConnectionDictionary error:(NSError **)error
{
    NSString * portNumberString = networkConnectionDictionary[@"portNumber"];

    DFSSHServer * server = [[DFSSHServer alloc] init];
    [server setSSHHost:networkConnectionDictionary[@"hostName"] port:portNumberString.intValue
            user:networkConnectionDictionary[@"userName"] key:@"" keypub:@"" password:networkConnectionDictionary[@"password"]];

    DFSSHConnector * connection = [[DFSSHConnector alloc] init];
    [connection connect:server connectionType:[DFSSHConnectionType auto]];

    if ([server connectionStatus] == NO)
    {
        *error = server.connectionError ?: [NSError errorWithDomain:@"MacSVGNetworkError" code:1
                userInfo:@{NSLocalizedDescriptionKey: @"The server did not accept the login. Check your user name and password."}];
        return NULL;
    }

    // Without this answer the connection was lost, and nobody knows if the command ran
    NSString * finished = @"macSVG-done";
    NSError * sshError = NULL;
    NSString * answer = [SSHCommand execCommand:[NSString stringWithFormat:@"%@ && echo %@", command, finished]
            server:server timeout:@60.0 sshError:&sshError];
    [connection closeSSH:server];

    if ((sshError == NULL) && ([answer containsString:finished] == NO))
    {
        sshError = [NSError errorWithDomain:@"MacSVGNetworkError" code:4
                userInfo:@{NSLocalizedDescriptionKey: @"The connection to the server was lost."}];
    }
    if (sshError != NULL)
    {
        *error = sshError;
        return NULL;
    }
    return [answer stringByReplacingOccurrencesOfString:finished withString:@""];
}

//==================================================================================
//	saveDocument:networkConnectionDictionary:
//==================================================================================

// Returns YES only if the document is on the server, in its place. Shows an alert otherwise.
- (BOOL)saveDocument:(MacSVGDocument *)macSVGDocument
        networkConnectionDictionary:(NSDictionary *)networkConnectionDictionary
{
    NSString * urlFilePath = networkConnectionDictionary[@"urlFilePath"];
    NSError * error = NULL;

    BOOL result = [self writeDocument:macSVGDocument networkConnectionDictionary:networkConnectionDictionary error:&error];
    if (result == NO)
    {
        [self showNetworkError:error message:[NSString stringWithFormat:
                @"macSVG could not save \u201c%@\u201d to the network connection.", urlFilePath.lastPathComponent]];
    }
    return result;
}

//==================================================================================
//	writeDocument:networkConnectionDictionary:error:
//==================================================================================

- (BOOL)writeDocument:(MacSVGDocument *)macSVGDocument
        networkConnectionDictionary:(NSDictionary *)networkConnectionDictionary error:(NSError **)error
{
    NSString * networkAccessMethod = networkConnectionDictionary[@"connectionType"] ?:
            (self.workingConnectionDictionary)[@"connectionType"];
    BOOL usesSftp = [networkAccessMethod isEqualToString:@"SFTP Server"];
    if ((usesSftp == NO) && ([networkAccessMethod isEqualToString:@"SSH Connection"] == NO))
    {
        *error = [NSError errorWithDomain:@"MacSVGNetworkError" code:2
                userInfo:@{NSLocalizedDescriptionKey: @"Saving works with an SFTP Server or an SSH Connection."}];
        return NO;
    }

    NSString * hostNameString = networkConnectionDictionary[@"hostName"];
    NSString * portNumberString = networkConnectionDictionary[@"portNumber"];
    NSString * userNameString = networkConnectionDictionary[@"userName"];
    NSString * passwordString = networkConnectionDictionary[@"password"];
    NSString * urlFilePath = networkConnectionDictionary[@"urlFilePath"];
    NSString * fileExtension = urlFilePath.pathExtension;

    if ([@[@"svg", @"svgz", @"xhtml", @"html"] containsObject:fileExtension] == NO)
    {
        *error = [NSError errorWithDomain:@"MacSVGNetworkError" code:3
                userInfo:@{NSLocalizedDescriptionKey: @"The file name must end with .svg, .svgz, .xhtml or .html."}];
        return NO;
    }

    NSString * dataType = [fileExtension isEqualToString:@"xhtml"] ? @"public.xhtml" : @"public.svg-image";
    NSError * dataError = NULL;
    NSData * data = [macSVGDocument dataOfType:dataType error:&dataError];
    if (usesSftp && [fileExtension isEqualToString:@"svg"] && (saveAsNetworkCompressedCheckboxButton.state == YES))
    {
        data = [self gzipDeflate:data];
    }
    if (data == NULL)
    {
        *error = dataError;
        return NO;
    }

    // The new file gets another name first, so that the old one stays if the connection is lost
    NSString * temporaryPath = [urlFilePath stringByAppendingFormat:@".%08x.svg", arc4random()];
    NSString * oldPath = [urlFilePath stringByAppendingString:@"~"];
    NSString * fileWord = [MacSVGServerPath wordForPath:urlFilePath];
    NSString * temporaryWord = [MacSVGServerPath wordForPath:temporaryPath];
    NSString * oldWord = [MacSVGServerPath wordForPath:oldPath];

    if (usesSftp)
    {
        NSError * sftpError = [[[SFTPUpload alloc] init] execSFTPUploadData:data hostaddr:hostNameString port:portNumberString
                user:userNameString password:passwordString sftppath:[MacSVGServerPath transferPathForPath:temporaryPath]
                finalPath:[MacSVGServerPath transferPathForPath:urlFilePath]];
        if (sftpError.code == MacSVGFileIsMissingErrorCode)
        {
            [[[SFTPUpload alloc] init] execSFTPUploadData:nil hostaddr:hostNameString port:portNumberString
                    user:userNameString password:passwordString sftppath:[MacSVGServerPath transferPathForPath:temporaryPath]
                    finalPath:[MacSVGServerPath transferPathForPath:urlFilePath]];
        }
        if (sftpError != NULL)
        {
            *error = sftpError;
        }
        return (sftpError == NULL);
    }

    // fails if the folder does not exist or cannot be written
    NSString * makeCommand = [NSString stringWithFormat:@"touch %@", temporaryWord];
    if ([self runServerCommand:makeCommand networkConnectionDictionary:networkConnectionDictionary error:error] == NULL)
    {
        return NO;
    }

    NSString * transferPath = [MacSVGServerPath transferPathForPath:temporaryPath];
    NSError * uploadError = [[[SCPUpload alloc] init] execSCPUploadData:data hostaddr:hostNameString port:portNumberString
            user:userNameString password:passwordString scppath:transferPath];

    if (uploadError == NULL)
    {
        // Ask for the size, because not every server tells when it could not write all of the file
        NSString * sizeCommand = [NSString stringWithFormat:@"wc -c < %@", temporaryWord];
        NSString * size = [self runServerCommand:sizeCommand networkConnectionDictionary:networkConnectionDictionary error:&uploadError];
        if ((size != NULL) && (size.integerValue != data.length))
        {
            uploadError = [NSError errorWithDomain:@"MacSVGNetworkError" code:5
                    userInfo:@{NSLocalizedDescriptionKey: @"The file did not arrive complete on the server. Check that the server is not full."}];
        }
    }

    BOOL keptOldFile = NO;
    if (uploadError == NULL)
    {
        // The present file gets a tilde at the end of its name. There is none if the name is new.
        NSString * keepCommand = [NSString stringWithFormat:@"mv %@ %@", fileWord, oldWord];
        NSError * keepError = NULL;
        keptOldFile = ([self runServerCommand:keepCommand networkConnectionDictionary:networkConnectionDictionary error:&keepError] != NULL);

        NSString * placeCommand = [NSString stringWithFormat:@"mv %@ %@", temporaryWord, fileWord];
        if ([self runServerCommand:placeCommand networkConnectionDictionary:networkConnectionDictionary error:&uploadError] != NULL)
        {
            return YES;
        }
    }

    // Leave the server as it was
    NSError * cleanUpError = NULL;
    if (keptOldFile)
    {
        NSString * restoreCommand = [NSString stringWithFormat:@"mv %@ %@", oldWord, fileWord];
        [self runServerCommand:restoreCommand networkConnectionDictionary:networkConnectionDictionary error:&cleanUpError];
    }
    NSString * removeCommand = [NSString stringWithFormat:@"rm -f %@", temporaryWord];
    [self runServerCommand:removeCommand networkConnectionDictionary:networkConnectionDictionary error:&cleanUpError];

    *error = uploadError;
    return NO;
}

//==================================================================================
//	findFrontmostMacSVGDocument
//==================================================================================

- (MacSVGDocument *)findFrontmostMacSVGDocument
{
    MacSVGDocument * result = NULL;
    NSArray *orderedDocuments = NSApp.orderedDocuments;
    NSUInteger documentCount = orderedDocuments.count;
    int i;
    for (i = 0; i < documentCount; i++)
    {
        if (result == NULL)
        {
            NSDocument *aDocument = (NSDocument *)orderedDocuments[i];
            if ([aDocument isMemberOfClass:[MacSVGDocument class]] == YES)
            {
                result = (MacSVGDocument *)aDocument;
            }
        }
    }
    return result;
}

//==================================================================================
//	saveAsDocument:networkConnectionDictionary:
//==================================================================================

- (BOOL)saveAsDocument:(MacSVGDocument *)macSVGDocument
        networkConnectionDictionary:(NSDictionary *)networkConnectionDictionary
{
    NSString * connectionTypeString = saveAsNetworkConnectionTypePopUpButton.titleOfSelectedItem;
    NSString * urlFilePathString = saveAsNetworkUrlFilePathTextField.stringValue;
    NSString * hostNameString = saveAsNetworkHostNameTextField.stringValue;
    NSString * portNumberString = saveAsNetworkPortNumberTextField.stringValue;
    NSString * userNameString = saveAsNetworkUserNameTextField.stringValue;
    NSString * passwordString = saveAsNetworkPasswordTextField.stringValue;

    NSString * hostAddrString = hostNameString;
    
    NSString * lastPathComponent = urlFilePathString.lastPathComponent;
    NSString * pathExtension = lastPathComponent.pathExtension;

    BOOL fileNameFound = NO;
    if ([pathExtension isEqualToString:@"svg"] == YES)
    {
        fileNameFound = YES;
    }
    else if ([pathExtension isEqualToString:@"svgz"] == YES)
    {
        fileNameFound = YES;
    }
    else if ([pathExtension isEqualToString:@"xhtml"] == YES)
    {
        fileNameFound = YES;
    }
    else if ([pathExtension isEqualToString:@"html"] == YES)
    {
        fileNameFound = YES;
    }
    
    NSDictionary * connectionDictionary = networkConnectionDictionary;
    
    if (fileNameFound == NO)
    {
        //NSString * defaultDraftName = [macSVGDocument defaultDraftName];
        NSString * defaultDraftName = macSVGDocument.displayName;

        NSString * newPathExtension = defaultDraftName.pathExtension;
        
        if (newPathExtension.length == 0)
        {
            //newPathExtension = [macSVGDocument
            //        fileNameExtensionForType:@"MacSVGDocument"
            //        saveOperation:NSSaveOperation];
            
            defaultDraftName = [macSVGDocument defaultDraftName];
            
            newPathExtension = macSVGDocument.fileNameExtension;
            
            defaultDraftName = [defaultDraftName stringByAppendingPathExtension:newPathExtension];
        }

        if (newPathExtension.length == 0)
        {
            NSLog(@"NetworkConnectionManager - valid path extension not found");
        }
        
        NSString * filePath = [urlFilePathString stringByAppendingPathComponent:defaultDraftName];

        saveAsNetworkUrlFilePathTextField.stringValue = filePath;
        
        connectionDictionary = @{@"connectionType": connectionTypeString,
                @"urlFilePath": filePath,
                @"hostName": hostAddrString,
                @"portNumber": portNumberString,
                @"userName": userNameString,
                @"password": passwordString};
        
        macSVGDocument.networkConnectionDictionary = connectionDictionary;
    }

    self.workingConnectionDictionary = connectionDictionary;

    [self saveAsNetworkConnectionTextFieldAction:self];

    [saveAsNetworkConnectionWindow makeKeyAndOrderFront:self];
    
    return YES;
}

//==================================================================================
//	saveAsNetworkConnectionTextFieldAction:
//==================================================================================

- (IBAction)saveAsNetworkConnectionTextFieldAction:(id)sender
{
    NSString * connectionTypeString = saveAsNetworkConnectionTypePopUpButton.titleOfSelectedItem;
    NSString * urlFilePathString = saveAsNetworkUrlFilePathTextField.stringValue;
    //NSString * hostNameString = [saveAsNetworkHostNameTextField stringValue];
    //NSString * portNumberString = [saveAsNetworkPortNumberTextField stringValue];
    NSString * userNameString = saveAsNetworkUserNameTextField.stringValue;
    NSString * passwordString = saveAsNetworkPasswordTextField.stringValue;
    //NSInteger compressFileOption = [saveAsNetworkCompressedCheckboxButton state];
    
    NSString * pathExtension = urlFilePathString.pathExtension;
    
    BOOL validPathExtension = NO;
    if ([pathExtension isEqualToString:@"svg"] == YES)
    {
        validPathExtension = YES;
    }
    else if ([pathExtension isEqualToString:@"svgz"] == YES)
    {
        validPathExtension = YES;
    }
    else if ([pathExtension isEqualToString:@"xhtml"] == YES)
    {
        validPathExtension = YES;
    }
    else if ([pathExtension isEqualToString:@"html"] == YES)
    {
        validPathExtension = YES;
    }
    
    BOOL validLoginCredentials = NO;
    if (userNameString.length > 0)
    {
        if (passwordString.length > 0)
        {
            validLoginCredentials = YES;
        }
    }

    if ([connectionTypeString isEqualToString:@"SFTP Server"] == YES)
    {
        if (urlFilePathString.length > 0)
        {
            [saveAsNetworkBrowseDirectoriesButton setEnabled:YES];
            if (validPathExtension == YES)
            {
                [saveAsNetworkSaveButton setEnabled:YES];
            }
            else
            {
                [saveAsNetworkSaveButton setEnabled:NO];
            }
        }
        else
        {
            [saveAsNetworkBrowseDirectoriesButton setEnabled:NO];
            [saveAsNetworkSaveButton setEnabled:NO];
        }
    }
    else if ([connectionTypeString isEqualToString:@"SSH Connection"] == YES)
    {
        if (validLoginCredentials == YES)
        {
            if (urlFilePathString.length > 0)
            {
                [saveAsNetworkBrowseDirectoriesButton setEnabled:YES];
                if (validPathExtension == YES)
                {
                    [saveAsNetworkSaveButton setEnabled:YES];
                }
                else
                {
                    [saveAsNetworkSaveButton setEnabled:NO];
                }
            }
            else
            {
                [saveAsNetworkBrowseDirectoriesButton setEnabled:NO];
                [saveAsNetworkSaveButton setEnabled:NO];
            }
        }
        else
        {
            [saveAsNetworkBrowseDirectoriesButton setEnabled:NO];
            [saveAsNetworkSaveButton setEnabled:NO];
        }
    }
}

//==================================================================================
//	saveAsNetworkConnectionCancelButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkConnectionCancelButtonAction:(id)sender
{
    [saveAsNetworkConnectionWindow orderOut:self];
}

//==================================================================================
//	saveAsNetworkConnectionSaveButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkConnectionSaveButtonAction:(id)sender
{
    NSDictionary * connectionDictionary = @{@"connectionType": saveAsNetworkConnectionTypePopUpButton.titleOfSelectedItem,
            @"urlFilePath": saveAsNetworkUrlFilePathTextField.stringValue,
            @"hostName": saveAsNetworkHostNameTextField.stringValue,
            @"portNumber": saveAsNetworkPortNumberTextField.stringValue,
            @"userName": saveAsNetworkUserNameTextField.stringValue,
            @"password": saveAsNetworkPasswordTextField.stringValue};
    self.workingConnectionDictionary = connectionDictionary;

    MacSVGDocument * macSVGDocument = [self findFrontmostMacSVGDocument];

    // the window stays open if it fails, so that the user can correct something
    if ((macSVGDocument != NULL) && [self saveDocument:macSVGDocument networkConnectionDictionary:connectionDictionary])
    {
        macSVGDocument.networkConnectionDictionary = connectionDictionary;
        [saveAsNetworkConnectionWindow orderOut:self];
    }
}

//==================================================================================
//	saveAsNetworkConnectionBrowseDirectoriesButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkConnectionBrowseDirectoriesButtonAction:(id)sender
{
    NSString * connectionTypeString = saveAsNetworkConnectionTypePopUpButton.titleOfSelectedItem;
    NSString * urlFilePathString = saveAsNetworkUrlFilePathTextField.stringValue;
    NSString * hostNameString = saveAsNetworkHostNameTextField.stringValue;
    NSString * portNumberString = saveAsNetworkPortNumberTextField.stringValue;
    NSString * userNameString = saveAsNetworkUserNameTextField.stringValue;
    NSString * passwordString = saveAsNetworkPasswordTextField.stringValue;
    NSInteger compressFileOptionState = saveAsNetworkCompressedCheckboxButton.state;

    NSString * hostAddrString = hostNameString;
    
    NSString * compressFileOption = @"NO";
    if (compressFileOptionState != 0)
    {
        compressFileOption = @"YES";
    }

    NSDictionary * connectionDictionary = @{@"connectionType": connectionTypeString,
            @"urlFilePath": urlFilePathString,
            @"hostName": hostAddrString,
            @"portNumber": portNumberString,
            @"userName": userNameString,
            @"password": passwordString,
            @"compressFileOption": compressFileOption};

    [saveAsNetworkConnectionWindow orderOut:self];
    
    NSString * lastPathComponent = urlFilePathString.lastPathComponent;
    
    BOOL validFileName = NO;
    
    if (lastPathComponent.length > 0)
    {
        NSString * fileNameExtension = lastPathComponent.pathExtension;
        
        if ([fileNameExtension isEqualToString:@"svg"] == YES)
        {
            validFileName = YES;
        }
        else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
        {
            validFileName = YES;
        }
        else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
        {
            validFileName = YES;
        }
        else if ([fileNameExtension isEqualToString:@"html"] == YES)
        {
            validFileName = YES;
        }
    }

    if (validFileName == YES)
    {
        saveNetworkDirectoryBrowserFileNameTextField.stringValue = lastPathComponent;
        [saveNetworkDirectoryBrowserSaveButton setEnabled:YES];
    }
    else
    {
        saveNetworkDirectoryBrowserFileNameTextField.stringValue = @"";
        [saveNetworkDirectoryBrowserSaveButton setEnabled:NO];
    }
    
    [saveAsNetworkDirectoryBrowserWindow makeKeyAndOrderFront:self];
    
    [self loadNetworkDirectoryBrowserForConnection:connectionDictionary];
}

//==================================================================================
//	loadNetworkDirectoryBrowserForConnection:
//==================================================================================

- (void)loadNetworkDirectoryBrowserForConnection:(NSDictionary *)connectionDictionary
{
    self.workingConnectionDictionary = connectionDictionary;

    NSString * connectionTypeString = connectionDictionary[@"connectionType"];
    
    if ([connectionTypeString isEqualToString:@"HTTP Web Server"] == YES)
    {
        // not a valid function for HTTP
    }
    else if ([connectionTypeString isEqualToString:@"SFTP Server"] == YES)
    {
        [self loadNetworkDirectoryBrowserForSFTPConnection:connectionDictionary];
    }
    else if ([connectionTypeString isEqualToString:@"SSH Connection"] == YES)
    {
        [self loadNetworkDirectoryBrowserForSSHConnection:connectionDictionary];
    }
}

//==================================================================================
//	loadNetworkDirectoryBrowserForSSHConnection:
//==================================================================================

- (void)loadNetworkDirectoryBrowserForSSHConnection:(NSDictionary *)connectionDictionary
{
    //NSString * connectionTypeString = [connectionDictionary objectForKey:@"connectionType"];
    NSString * urlFilePathString = connectionDictionary[@"urlFilePath"];
    NSString * hostNameString = connectionDictionary[@"hostName"];
    NSString * portNumberString = connectionDictionary[@"portNumber"];
    NSString * userNameString = connectionDictionary[@"userName"];
    NSString * passwordString = connectionDictionary[@"password"];
    //NSString * compressFileOption = [connectionDictionary objectForKey:@"compressFileOption"];

    NSString * hostAddrString = hostNameString;

    NSImage * iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:UTTypeFolder];
    iconImage.size = NSMakeSize(16,16);
    
    [saveNetworkDirectoryBrowserDirectoryPopUpButton removeAllItems];
    
    [saveNetworkDirectoryBrowserDirectoryPopUpButton addItemWithTitle:@"/"];
    NSMenuItem * menuItem = [saveNetworkDirectoryBrowserDirectoryPopUpButton itemAtIndex:0];
    menuItem.image = iconImage;
    
    NSArray * pathArray = [urlFilePathString componentsSeparatedByString:@"/"];
    NSInteger pathArrayCount = pathArray.count;
    for (NSInteger i = 0; i < pathArrayCount; i++)
    {
        NSString * directoryString = pathArray[i];
        if (directoryString.length > 0)
        {
            NSString * fileNameExtension = directoryString.pathExtension;
            BOOL displayListing = YES;
            if ([fileNameExtension isEqualToString:@"svg"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"html"] == YES)
            {
                displayListing = NO;
            }

            if (displayListing == YES)
            {
                [saveNetworkDirectoryBrowserDirectoryPopUpButton addItemWithTitle:directoryString];
                
                NSInteger lastItemIndex = saveNetworkDirectoryBrowserDirectoryPopUpButton.numberOfItems - 1;
                NSMenuItem * menuItem = [saveNetworkDirectoryBrowserDirectoryPopUpButton itemAtIndex:lastItemIndex];
                menuItem.image = iconImage;
            }
        }
    }
    NSInteger lastItemIndex = saveNetworkDirectoryBrowserDirectoryPopUpButton.numberOfItems - 1;
    [saveNetworkDirectoryBrowserDirectoryPopUpButton selectItemAtIndex:lastItemIndex];
    
    int portNumber = portNumberString.intValue;

    DFSSHServer *server = [[DFSSHServer alloc] init];   

    [server setSSHHost:hostAddrString port:portNumber user:userNameString key:@"" keypub:@"" password:passwordString];

    DFSSHConnector *connection = [[DFSSHConnector alloc] init];

    [connection connect:server connectionType:[DFSSHConnectionType auto]];

    if ([server connectionStatus] == YES)
    {
        NSString * directoryPathString = urlFilePathString;
    
        NSString * lastPathComponent = urlFilePathString.lastPathComponent;
        NSString * pathExtension = lastPathComponent.pathExtension;
        BOOL omitFileName = NO;
        
        if ([pathExtension isEqualToString:@"svg"] == YES)
        {
            omitFileName = YES;
        }
        else if ([pathExtension isEqualToString:@"svgz"] == YES)
        {
            omitFileName = YES;
        }
        else if ([pathExtension isEqualToString:@"xhtml"] == YES)
        {
            omitFileName = YES;
        }
        else if ([pathExtension isEqualToString:@"html"] == YES)
        {
            omitFileName = YES;
        }
        
        if (omitFileName == YES)
        {
            NSInteger directoryPathStringLength = directoryPathString.length;
            NSInteger fileNameLength = lastPathComponent.length;
            NSInteger trimIndex = directoryPathStringLength - fileNameLength;
            directoryPathString = [directoryPathString substringToIndex:trimIndex];
        }
    
        NSString * lsCommandString = [NSString stringWithFormat:@"ls -l -w 160 %@", [MacSVGServerPath wordForPath:directoryPathString]];
        
        NSNumber * timeoutNumber = @60.0;
        NSError * sshError = NULL;
        NSString * lsDirectoryResult = [SSHCommand execCommand:lsCommandString server:server timeout:timeoutNumber sshError:&sshError];

        [connection closeSSH:server];
        
        NSArray * directoryListingArray = [lsDirectoryResult componentsSeparatedByString:@"\n"];
        //NSInteger directoryListingArrayCount = [directoryListingArray count];

        //NSLog(@"lsCommandString = %@", lsCommandString);
        //NSLog(@"directoryListingArrayCount = %ld", (long)directoryListingArrayCount);
        
        // -rw-r--r--.  1 dsward   apache     74241 Nov 28  2011 firstsvg.svg
        // -rw-r--r--. 1 dsward dsward   19327 Feb 11  2012 Accelerate_Graphic_for_Animation2.svg
        // 0....5...10...15...20...25...30...35...40...45...50...55...60...65...70...75
        
        NSMutableArray * formattedDirectoryArray = [NSMutableArray array];
        
        for (NSString * listingString in directoryListingArray)
        {
            NSArray * listingArray = [listingString componentsSeparatedByString:@" "];
            
            //NSLog(@"listingArray = %@", listingArray);
            
            NSInteger listingArrayCount = listingArray.count;
            
            if (listingArrayCount > 6)
            {
                NSString * flagsString = @"";
                NSString * ownerString = @"";
                NSString * groupString = @"";
                NSString * sizeString = @"";
                NSString * dateTimeString = @"";
                NSString * nameString = @"";

                NSInteger fieldIndex = 0;
                for (NSInteger i = 0; i < listingArrayCount; i++)
                {
                    NSString * listingComponent = listingArray[i];
                    
                    if (listingComponent.length > 0)
                    {
                        switch (fieldIndex)
                        {
                            case 0:
                                flagsString = listingComponent;
                                fieldIndex++;
                                break;

                            case 1:
                                fieldIndex++;
                                break;

                            case 2:
                                ownerString = listingComponent;
                                fieldIndex++;
                                break;

                            case 3:
                                groupString = listingComponent;
                                fieldIndex++;
                                break;

                            case 4:
                                sizeString = listingComponent;
                                fieldIndex++;
                                break;

                            case 5:
                                if (dateTimeString.length > 0)
                                {
                                    dateTimeString = [dateTimeString stringByAppendingString:@" "];
                                }
                                dateTimeString = [dateTimeString stringByAppendingString:listingComponent];
                                if (dateTimeString.length > 9)
                                {
                                    fieldIndex++;
                                }
                                break;

                            case 6:
                                if (nameString.length > 0)
                                {
                                    nameString = [nameString stringByAppendingString:@" "];
                                }
                                nameString = [nameString stringByAppendingString:listingComponent];
                                break;
                            default:
                                break;
                        }
                        
                    }
                }
                
                NSString * fileNameExtension = nameString.pathExtension;
                
                BOOL displayListing = NO;
                
                if ([fileNameExtension isEqualToString:@"svg"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"html"] == YES)
                {
                    displayListing = YES;
                }
                
                unichar fileTypeChar = [flagsString characterAtIndex:0];
                if (fileTypeChar == 'd')
                {
                    displayListing = YES;
                }

                if (displayListing == YES)
                {
                    NSDictionary * formattedListingDictionary = @{@"flags": flagsString,
                            @"owner": ownerString,
                            @"group": groupString,
                            @"size": sizeString,
                            @"dateTime": dateTimeString,
                            @"name": nameString};

                    [formattedDirectoryArray addObject:formattedListingDictionary];
                }
            }
        }

        self.networkFileDirectoryArray = formattedDirectoryArray;
    }
    else
    {
        [connection closeSSH:server];
        [self showConnectionError:server.connectionError forHost:hostNameString];
    }

    saveNetworkDirectoryBrowserTableView.target = self;
    saveNetworkDirectoryBrowserTableView.doubleAction = @selector(openDirectoryListingItem:);
    [saveNetworkDirectoryBrowserTableView reloadData];
}

//==================================================================================
//	loadNetworkDirectoryBrowserForSFTPConnection:
//==================================================================================

- (void)loadNetworkDirectoryBrowserForSFTPConnection:(NSDictionary *)connectionDictionary
{
    //NSString * connectionTypeString = [connectionDictionary objectForKey:@"connectionType"];
    NSString * urlFilePathString = connectionDictionary[@"urlFilePath"];
    NSString * hostNameString = connectionDictionary[@"hostName"];
    NSString * portNumberString = connectionDictionary[@"portNumber"];
    NSString * userNameString = connectionDictionary[@"userName"];
    NSString * passwordString = connectionDictionary[@"password"];
    //NSString * compressFileOption = [connectionDictionary objectForKey:@"compressFileOption"];

    NSString * hostAddrString = hostNameString;

    NSImage * iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:UTTypeFolder];
    iconImage.size = NSMakeSize(16,16);
    
    [saveNetworkDirectoryBrowserDirectoryPopUpButton removeAllItems];
    
    [saveNetworkDirectoryBrowserDirectoryPopUpButton addItemWithTitle:@"/"];
    NSMenuItem * menuItem = [saveNetworkDirectoryBrowserDirectoryPopUpButton itemAtIndex:0];
    menuItem.image = iconImage;
    
    NSArray * pathArray = [urlFilePathString componentsSeparatedByString:@"/"];
    NSInteger pathArrayCount = pathArray.count;
    for (NSInteger i = 0; i < pathArrayCount; i++)
    {
        NSString * directoryString = pathArray[i];
        if (directoryString.length > 0)
        {
            NSString * fileNameExtension = directoryString.pathExtension;
            BOOL displayListing = YES;
            if ([fileNameExtension isEqualToString:@"svg"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
            {
                displayListing = NO;
            }
            else if ([fileNameExtension isEqualToString:@"html"] == YES)
            {
                displayListing = NO;
            }

            if (displayListing == YES)
            {
                [saveNetworkDirectoryBrowserDirectoryPopUpButton addItemWithTitle:directoryString];
                
                NSInteger lastItemIndex = saveNetworkDirectoryBrowserDirectoryPopUpButton.numberOfItems - 1;
                NSMenuItem * menuItem = [saveNetworkDirectoryBrowserDirectoryPopUpButton itemAtIndex:lastItemIndex];
                menuItem.image = iconImage;
            }
        }
    }
    NSInteger lastItemIndex = saveNetworkDirectoryBrowserDirectoryPopUpButton.numberOfItems - 1;
    [saveNetworkDirectoryBrowserDirectoryPopUpButton selectItemAtIndex:lastItemIndex];
    
    int portNumber = portNumberString.intValue;

    DFSSHServer *server = [[DFSSHServer alloc] init];   

    [server setSSHHost:hostAddrString port:portNumber user:userNameString key:@"" keypub:@"" password:passwordString];

    DFSSHConnector *connection = [[DFSSHConnector alloc] init];

    [connection connect:server connectionType:[DFSSHConnectionType auto]];

    if ([server connectionStatus] == YES)
    {
        NSString * directoryPathString = urlFilePathString;
    
        NSString * lastPathComponent = urlFilePathString.lastPathComponent;
        NSString * pathExtension = lastPathComponent.pathExtension;
        BOOL omitFileName = NO;
        
        if ([pathExtension isEqualToString:@"svg"] == YES)
        {
            omitFileName = YES;
        }
        else if ([pathExtension isEqualToString:@"svgz"] == YES)
        {
            omitFileName = YES;
        }
        else if ([pathExtension isEqualToString:@"xhtml"] == YES)
        {
            omitFileName = YES;
        }
        else if ([pathExtension isEqualToString:@"html"] == YES)
        {
            omitFileName = YES;
        }
        
        if (omitFileName == YES)
        {
            NSInteger directoryPathStringLength = directoryPathString.length;
            NSInteger fileNameLength = lastPathComponent.length;
            NSInteger trimIndex = directoryPathStringLength - fileNameLength;
            directoryPathString = [directoryPathString substringToIndex:trimIndex];
        }
    
        NSString * lsCommandString = [NSString stringWithFormat:@"ls -l -w 160 %@", [MacSVGServerPath wordForPath:directoryPathString]];
        
        NSNumber * timeoutNumber = @60.0;
        NSError * sshError = NULL;
        NSString * lsDirectoryResult = [SSHCommand execCommand:lsCommandString server:server timeout:timeoutNumber sshError:&sshError];

        [connection closeSSH:server];
        
        NSArray * directoryListingArray = [lsDirectoryResult componentsSeparatedByString:@"\n"];
        //NSInteger directoryListingArrayCount = [directoryListingArray count];

        //NSLog(@"lsCommandString = %@", lsCommandString);
        //NSLog(@"directoryListingArrayCount = %ld", (long)directoryListingArrayCount);
        
        // -rw-r--r--.  1 dsward   apache     74241 Nov 28  2011 firstsvg.svg
        // -rw-r--r--. 1 dsward dsward   19327 Feb 11  2012 Accelerate_Graphic_for_Animation2.svg
        // 0....5...10...15...20...25...30...35...40...45...50...55...60...65...70...75
        
        NSMutableArray * formattedDirectoryArray = [NSMutableArray array];
        
        for (NSString * listingString in directoryListingArray)
        {
            NSArray * listingArray = [listingString componentsSeparatedByString:@" "];
            
            //NSLog(@"listingArray = %@", listingArray);
            
            NSInteger listingArrayCount = listingArray.count;
            
            if (listingArrayCount > 6)
            {
                NSString * flagsString = @"";
                NSString * ownerString = @"";
                NSString * groupString = @"";
                NSString * sizeString = @"";
                NSString * dateTimeString = @"";
                NSString * nameString = @"";

                NSInteger fieldIndex = 0;
                for (NSInteger i = 0; i < listingArrayCount; i++)
                {
                    NSString * listingComponent = listingArray[i];
                    
                    if (listingComponent.length > 0)
                    {
                        switch (fieldIndex)
                        {
                            case 0:
                                flagsString = listingComponent;
                                fieldIndex++;
                                break;

                            case 1:
                                fieldIndex++;
                                break;

                            case 2:
                                ownerString = listingComponent;
                                fieldIndex++;
                                break;

                            case 3:
                                groupString = listingComponent;
                                fieldIndex++;
                                break;

                            case 4:
                                sizeString = listingComponent;
                                fieldIndex++;
                                break;

                            case 5:
                                if (dateTimeString.length > 0)
                                {
                                    dateTimeString = [dateTimeString stringByAppendingString:@" "];
                                }
                                dateTimeString = [dateTimeString stringByAppendingString:listingComponent];
                                if (dateTimeString.length > 9)
                                {
                                    fieldIndex++;
                                }
                                break;

                            case 6:
                                if (nameString.length > 0)
                                {
                                    nameString = [nameString stringByAppendingString:@" "];
                                }
                                nameString = [nameString stringByAppendingString:listingComponent];
                                break;
                            default:
                                break;
                        }
                        
                    }
                }
                
                NSString * fileNameExtension = nameString.pathExtension;
                
                BOOL displayListing = NO;
                
                if ([fileNameExtension isEqualToString:@"svg"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
                {
                    displayListing = YES;
                }
                else if ([fileNameExtension isEqualToString:@"html"] == YES)
                {
                    displayListing = YES;
                }
                
                unichar fileTypeChar = [flagsString characterAtIndex:0];
                if (fileTypeChar == 'd')
                {
                    displayListing = YES;
                }

                if (displayListing == YES)
                {
                    NSDictionary * formattedListingDictionary = @{@"flags": flagsString,
                            @"owner": ownerString,
                            @"group": groupString,
                            @"size": sizeString,
                            @"dateTime": dateTimeString,
                            @"name": nameString};

                    [formattedDirectoryArray addObject:formattedListingDictionary];
                }
            }
        }

        self.networkFileDirectoryArray = formattedDirectoryArray;
    }
    else
    {
        [connection closeSSH:server];
        [self showConnectionError:server.connectionError forHost:hostNameString];
    }

    saveNetworkDirectoryBrowserTableView.target = self;
    saveNetworkDirectoryBrowserTableView.doubleAction = @selector(openDirectoryListingItem:);
    [saveNetworkDirectoryBrowserTableView reloadData];
}

//==================================================================================
//	openDirectoryListingItem:
//==================================================================================

- (IBAction)openDirectoryListingItem:(id)sender
{
    NSInteger rowIndex = saveNetworkDirectoryBrowserTableView.selectedRow;
    
    if (rowIndex != -1)
    {
        NSDictionary * listingDictionary = (self.networkFileDirectoryArray)[rowIndex];
        
        NSString * flagsString = listingDictionary[@"flags"];
        //NSString * ownerString = [listingDictionary objectForKey:@"owner"];
        //NSString * groupString = [listingDictionary objectForKey:@"group"];
        //NSString * sizeString = [listingDictionary objectForKey:@"size"];
        //NSString * dateTimeString = [listingDictionary objectForKey:@"dateTime"];
        NSString * nameString = listingDictionary[@"name"];

        NSString * networkAccessMethod = (self.workingConnectionDictionary)[@"connectionType"];
        NSString * networkDirectoryPath = (self.workingConnectionDictionary)[@"urlFilePath"];
        NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
        NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
        NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
        NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

        NSString * hostAddrString = hostNameString;
        
        NSString * lastPathComponent = networkDirectoryPath.lastPathComponent;
        NSString * pathExtension = lastPathComponent.pathExtension;
        
        BOOL fileNameFound = NO;
        if ([pathExtension isEqualToString:@"svg"] == YES)
        {
            fileNameFound = YES;
        }
        else if ([pathExtension isEqualToString:@"svgz"] == YES)
        {
            fileNameFound = YES;
        }
        else if ([pathExtension isEqualToString:@"xhtml"] == YES)
        {
            fileNameFound = YES;
        }
        else if ([pathExtension isEqualToString:@"html"] == YES)
        {
            fileNameFound = YES;
        }
        
        if (fileNameFound == YES)
        {
            networkDirectoryPath = networkDirectoryPath.stringByDeletingLastPathComponent;
        }

        networkDirectoryPath = [networkDirectoryPath stringByAppendingPathComponent:nameString];

        if (fileNameFound == YES)
        {
            networkDirectoryPath = [networkDirectoryPath stringByAppendingPathComponent:lastPathComponent];
        }
        
        NSDictionary * connectionDictionary = @{@"connectionType": networkAccessMethod,
                @"urlFilePath": networkDirectoryPath,
                @"hostName": hostAddrString,
                @"portNumber": portNumberString,
                @"userName": userNameString,
                @"password": passwordString};
        
        self.workingConnectionDictionary = connectionDictionary;

        BOOL isDirectory = NO;
        unichar fileTypeChar = [flagsString characterAtIndex:0];
        if (fileTypeChar == 'd')
        {
            isDirectory = YES;
        }
        
        if (isDirectory == YES)
        {
            //[self loadNetworkDirectoryBrowserForSSHConnection:connectionDictionary];

            if ([networkAccessMethod isEqualToString:@"HTTP Web Server"] == YES)
            {
                // not a valid function for HTTP
            }
            else if ([networkAccessMethod isEqualToString:@"SFTP Server"] == YES)
            {
                [self loadNetworkDirectoryBrowserForSFTPConnection:connectionDictionary];
            }
            else if ([networkAccessMethod isEqualToString:@"SSH Connection"] == YES)
            {
                [self loadNetworkDirectoryBrowserForSSHConnection:connectionDictionary];
            }
        }
        else
        {
            //self.networkFileDirectoryArray = [NSArray array];
            //[networkFileBrowserTableView reloadData];
            //[networkFileBrowserWindow orderOut:self];
            //[self openMacSVGDocumentWithScpConnection];
        }
    }
}

//==================================================================================
//	saveAsBrowserNetworkConnectionTextFieldAction:
//==================================================================================

- (IBAction)saveAsBrowserNetworkConnectionTextFieldAction:(id)sender
{
    NSString * fileName = saveNetworkDirectoryBrowserFileNameTextField.stringValue;
    BOOL validFileName = NO;
    
    if (fileName.length > 0)
    {
        NSString * fileNameExtension = fileName.pathExtension;
        
        if ([fileNameExtension isEqualToString:@"svg"] == YES)
        {
            validFileName = YES;
        }
        else if ([fileNameExtension isEqualToString:@"svg"] == YES)
        {
            validFileName = YES;
        }
        else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
        {
            validFileName = YES;
        }
        else if ([fileNameExtension isEqualToString:@"html"] == YES)
        {
            validFileName = YES;
        }
    }
    
    if (validFileName == YES)
    {
        [saveNetworkDirectoryBrowserSaveButton setEnabled:YES];
    }
    else
    {
        [saveNetworkDirectoryBrowserSaveButton setEnabled:NO];
    }
}

//==================================================================================
//	saveAsNetworkDirectoryBrowserDirectoryPopUpButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkDirectoryBrowserDirectoryPopUpButtonAction:(id)sender
{
    NSString * networkAccessMethod = (self.workingConnectionDictionary)[@"connectionType"];
    //NSString * oldNetworkDirectoryPath = [self.workingConnectionDictionary objectForKey:@"urlFilePath"];
    NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
    NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
    NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
    NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

    NSString * hostAddrString = hostNameString;

    NSInteger selectedIndex = saveNetworkDirectoryBrowserDirectoryPopUpButton.indexOfSelectedItem;
    
    NSMutableString * networkDirectoryPath = [NSMutableString string];
    
    for (NSInteger i = 0; i <= selectedIndex; i++)
    {
        NSMenuItem * componentItem = [saveNetworkDirectoryBrowserDirectoryPopUpButton itemAtIndex:i];
        NSString * componentString = componentItem.title;
        [networkDirectoryPath appendString:componentString];
        
        if (i > 0)
        {
            [networkDirectoryPath appendString:@"/"];
        }
    }

    NSDictionary * connectionDictionary = @{@"connectionType": networkAccessMethod,
            @"urlFilePath": networkDirectoryPath,
            @"hostName": hostAddrString,
            @"portNumber": portNumberString,
            @"userName": userNameString,
            @"password": passwordString};
    
    self.workingConnectionDictionary = connectionDictionary;

//    [self loadNetworkDirectoryBrowserForSSHConnection:connectionDictionary];

    if ([networkAccessMethod isEqualToString:@"HTTP Web Server"] == YES)
    {
        // not a valid function for HTTP
    }
    else if ([networkAccessMethod isEqualToString:@"SFTP Server"] == YES)
    {
        [self loadNetworkDirectoryBrowserForSFTPConnection:connectionDictionary];
    }
    else if ([networkAccessMethod isEqualToString:@"SSH Connection"] == YES)
    {
        [self loadNetworkDirectoryBrowserForSSHConnection:connectionDictionary];
    }
}

//==================================================================================
//	saveAsNetworkDirectoryBrowserNewFolderButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkDirectoryBrowserNewFolderButtonAction:(id)sender
{
/*
    NSString * networkAccessMethod = [self.workingConnectionDictionary objectForKey:@"connectionType"];
    //NSString * oldNetworkDirectoryPath = [self.workingConnectionDictionary objectForKey:@"urlFilePath"];
    NSString * hostNameString = [self.workingConnectionDictionary objectForKey:@"hostName"];
    NSString * portNumberString = [self.workingConnectionDictionary objectForKey:@"portNumber"];
    NSString * userNameString = [self.workingConnectionDictionary objectForKey:@"userName"];
    NSString * passwordString = [self.workingConnectionDictionary objectForKey:@"password"];

    NSString * hostAddrString = hostNameString;

    NSInteger selectedIndex = [saveNetworkDirectoryBrowserDirectoryPopUpButton indexOfSelectedItem];
    
    NSMutableString * networkDirectoryPath = [NSMutableString string];
    
    for (NSInteger i = 0; i <= selectedIndex; i++)
    {
        NSMenuItem * componentItem = [saveNetworkDirectoryBrowserDirectoryPopUpButton itemAtIndex:i];
        NSString * componentString = [componentItem title];
        [networkDirectoryPath appendString:componentString];
        
        if (i > 0)
        {
            [networkDirectoryPath appendString:@"/"];
        }
    }

    NSDictionary * connectionDictionary = [NSDictionary dictionaryWithObjectsAndKeys:
            networkAccessMethod, @"connectionType",
            networkDirectoryPath, @"urlFilePath",
            hostAddrString, @"hostName",
            portNumberString, @"portNumber",
            userNameString, @"userName",
            passwordString, @"password",
            nil];
    
    self.workingConnectionDictionary = connectionDictionary;

    [self loadNetworkDirectoryBrowserForSSHConnection:connectionDictionary];
*/
}


//==================================================================================
//	saveAsNetworkDirectoryBrowserOpenFolderButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkDirectoryBrowserOpenFolderButtonAction:(id)sender
{
    [self openDirectoryListingItem:self];
}

//==================================================================================
//	saveAsNetworkDirectoryBrowserCancelButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkDirectoryBrowserCancelButtonAction:(id)sender
{
    self.networkFileDirectoryArray = @[];
    [saveNetworkDirectoryBrowserTableView reloadData];
    [saveAsNetworkDirectoryBrowserWindow orderOut:self];
}

//==================================================================================
//	saveAsNetworkDirectoryBrowserSaveButtonAction:
//==================================================================================

- (IBAction)saveAsNetworkDirectoryBrowserSaveButtonAction:(id)sender
{
    NSString * networkAccessMethod = (self.workingConnectionDictionary)[@"connectionType"];
    //NSString * oldNetworkDirectoryPath = [self.workingConnectionDictionary objectForKey:@"urlFilePath"];
    NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
    NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
    NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
    NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

    NSString * hostAddrString = hostNameString;

    NSArray * pathItemsArray = saveNetworkDirectoryBrowserDirectoryPopUpButton.itemArray;
    
    NSMutableString * pathString = [NSMutableString string];
    
    NSInteger itemIndex = 0;
    for (NSMenuItem * aMenuItem in pathItemsArray)
    {
        NSString * itemTitle = aMenuItem.title;
        
        [pathString appendString:itemTitle];
        
        if (itemIndex > 0)
        {
            [pathString appendString:@"/"];
        }
        
        itemIndex++;
    }
    
    NSString * fileName = saveNetworkDirectoryBrowserFileNameTextField.stringValue;
    
    [pathString appendString:fileName];
    
    NSDictionary * connectionDictionary = @{@"connectionType": networkAccessMethod,
            @"urlFilePath": pathString,
            @"hostName": hostAddrString,
            @"portNumber": portNumberString,
            @"userName": userNameString,
            @"password": passwordString};
    
    self.workingConnectionDictionary = connectionDictionary;
    
    MacSVGDocument * macSVGDocument = [self findFrontmostMacSVGDocument];
    
    if ([self saveDocument:macSVGDocument networkConnectionDictionary:connectionDictionary])
    {
        macSVGDocument.networkConnectionDictionary = connectionDictionary;
        [saveAsNetworkDirectoryBrowserWindow orderOut:self];
    }
}

//==================================================================================
//	saveNetworkDirectoryBrowserTableViewSelectionDidChange
//==================================================================================

- (void)saveNetworkDirectoryBrowserTableViewSelectionDidChange
{
    NSInteger selectedRow = saveNetworkDirectoryBrowserTableView.selectedRow;
    
    if (selectedRow != -1)
    {
        NSDictionary * itemDictionary = (self.networkFileDirectoryArray)[selectedRow];
        
        NSString * flagsString = itemDictionary[@"flags"];
        
        unichar firstCharacter = [flagsString characterAtIndex:0];
        
        if (firstCharacter == 'd')
        {
            [saveNetworkDirectoryBrowserOpenFolderButton setEnabled:YES];
        }
        else
        {
            [saveNetworkDirectoryBrowserOpenFolderButton setEnabled:NO];
        }
    }
    else
    {
        [saveNetworkDirectoryBrowserOpenFolderButton setEnabled:NO];
    }
}

//==================================================================================
//	viewForSaveNetworkDirectoryBrowserTableColumn:rowIndex
//==================================================================================

- (NSView *)viewForSaveNetworkDirectoryBrowserTableColumn:(NSTableColumn *)aTableColumn rowIndex:(NSInteger)rowIndex
{
    NSView * resultView = NULL;

    if ((self.networkFileDirectoryArray).count > 0)
    {
        NSDictionary * itemDictionary = (self.networkFileDirectoryArray)[rowIndex];
        NSString * fileName = itemDictionary[@"name"];
        NSString * fileNameExtension = fileName.pathExtension;
        NSString * flagsString = itemDictionary[@"flags"];
        unichar fileTypeChar = [flagsString characterAtIndex:0];

        NSString * tableColumnIdentifier= aTableColumn.identifier;
        
        if ([tableColumnIdentifier isEqualToString:@"fileName"] == YES)
        {
            //NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSImage * iconImage = NULL;

            if (fileTypeChar == 'd')
            {
                iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:UTTypeFolder];
                (cellView.textField).textColor = [NSColor blackColor];
            }
            else
            {
                iconImage = [[NSWorkspace sharedWorkspace] iconForContentType:([UTType typeWithFilenameExtension:fileNameExtension] ?: UTTypeData)];
                (cellView.textField).textColor = [NSColor grayColor];
            }
            
            cellView.textField.stringValue = fileName;
            cellView.imageView.objectValue = iconImage;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"listingType"] == YES)
        {
            //NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            
            NSString * listingType = @"Unknown";
            
            if ([fileNameExtension isEqualToString:@"svg"] == YES)
            {
                listingType = @"SVG";
            }
            else if ([fileNameExtension isEqualToString:@"svgz"] == YES)
            {
                listingType = @"SVGZ";
            }
            else if ([fileNameExtension isEqualToString:@"xhtml"] == YES)
            {
                listingType = @"XHTML";
            }
            else if ([fileNameExtension isEqualToString:@"html"] == YES)
            {
                listingType = @"HTML";
            }
            
            if (fileTypeChar == 'd')
            {
                listingType = @"Folder";
                (cellView.textField).textColor = [NSColor blackColor];
            }
            else
            {
                (cellView.textField).textColor = [NSColor grayColor];
            }
            
            cellView.textField.stringValue = listingType;
            
            resultView = cellView;
        }
        else if ([tableColumnIdentifier isEqualToString:@"properties"] == YES)
        {
            //NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];

            NSString * dateTimeString = itemDictionary[@"dateTime"];

            if (fileTypeChar == 'd')
            {
                (cellView.textField).textColor = [NSColor blackColor];
            }
            else
            {
                (cellView.textField).textColor = [NSColor grayColor];
            }
            
            cellView.textField.stringValue = dateTimeString;
            
            resultView = cellView;
        }
        else
        {
            //NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:self];
            NSTableCellView * cellView = [saveNetworkDirectoryBrowserTableView makeViewWithIdentifier:tableColumnIdentifier owner:NULL];
            resultView = cellView;
        }
    }
    
    return resultView;
}

//==================================================================================
//	gzipInflate:
//==================================================================================

- (NSData *)gzipInflate:(NSData *)inputData
{
    if (inputData.length == 0) return inputData;

    unsigned int full_length = (unsigned int)inputData.length;
    unsigned int half_length = (unsigned int)inputData.length / 2;

    NSMutableData *decompressed = [NSMutableData dataWithLength: full_length + half_length];
    BOOL done = NO;
    int status;

    z_stream strm;
    strm.next_in = (Bytef *)inputData.bytes;
    strm.avail_in = (unsigned int)inputData.length;
    strm.total_out = 0;
    strm.zalloc = Z_NULL;
    strm.zfree = Z_NULL;

    if (inflateInit2(&strm, (15+32)) != Z_OK) return nil;
    while (!done)
    {
        // Make sure we have enough room and reset the lengths.
        if (strm.total_out >= decompressed.length)
        {
            [decompressed increaseLengthBy: half_length];
        }
        strm.next_out = decompressed.mutableBytes + strm.total_out;
        strm.avail_out = (unsigned int)(decompressed.length - strm.total_out);

        // Inflate another chunk.
        status = inflate (&strm, Z_SYNC_FLUSH);
        if (status == Z_STREAM_END) done = YES;
        else if (status != Z_OK) break;
    }
    if (inflateEnd (&strm) != Z_OK) return nil;

    // Set real length.
    if (done)
    {
        decompressed.length = strm.total_out;
        return [NSData dataWithData: decompressed];
    }
    else return nil;
}

//==================================================================================
//	gzipDeflate:
//==================================================================================

- (NSData *)gzipDeflate:(NSData *)inputData
{
    if (inputData.length == 0) return inputData;

    z_stream strm;

    strm.zalloc = Z_NULL;
    strm.zfree = Z_NULL;
    strm.opaque = Z_NULL;
    strm.total_out = 0;
    strm.next_in=(Bytef *)inputData.bytes;
    strm.avail_in = (unsigned int)inputData.length;

    // Compresssion Levels:
    //   Z_NO_COMPRESSION
    //   Z_BEST_SPEED
    //   Z_BEST_COMPRESSION
    //   Z_DEFAULT_COMPRESSION

    if (deflateInit2(&strm, Z_DEFAULT_COMPRESSION, Z_DEFLATED, (15+16), 8, Z_DEFAULT_STRATEGY) != Z_OK) return nil;

    NSMutableData *compressed = [NSMutableData dataWithLength:16384];  // 16K chunks for expansion

    do {
        if (strm.total_out >= compressed.length)
        {
            [compressed increaseLengthBy: 16384];
        }

        strm.next_out = compressed.mutableBytes + strm.total_out;
        strm.avail_out = (unsigned int)(compressed.length - strm.total_out);

        deflate(&strm, Z_FINISH);  
    } while (strm.avail_out == 0);

    deflateEnd(&strm);

    compressed.length = strm.total_out;
    return [NSData dataWithData:compressed];
}

//==================================================================================
//	showCreateNewFolderSheet:
//==================================================================================

- (IBAction) showCreateNewFolderSheet:(id)sender
{
    createNewFolderNameTextField.stringValue = @"";

    NSString * pathString = (self.workingConnectionDictionary)[@"urlFilePath"];
    
    NSString * lastPathComponent = pathString.lastPathComponent;
    NSString * pathExtension = lastPathComponent.pathExtension;
    
    BOOL fileNameFound = NO;
    if ([pathExtension isEqualToString:@"svg"] == YES)
    {
        fileNameFound = YES;
    }
    else if ([pathExtension isEqualToString:@"svgz"] == YES)
    {
        fileNameFound = YES;
    }
    else if ([pathExtension isEqualToString:@"xhtml"] == YES)
    {
        fileNameFound = YES;
    }
    else if ([pathExtension isEqualToString:@"html"] == YES)
    {
        fileNameFound = YES;
    }
    
    if (fileNameFound == YES)
    {
        pathString = pathString.stringByDeletingLastPathComponent;
    }
    
    createNewFolderPathTextField.stringValue = pathString;

    //[NSApp beginSheet:createNewFolderSheet modalForWindow:saveAsNetworkDirectoryBrowserWindow
    //        modalDelegate:self didEndSelector:nil contextInfo:nil];

    [saveAsNetworkDirectoryBrowserWindow beginSheet:createNewFolderSheet
            completionHandler:^(NSModalResponse returnCode)
    {
       
    }];
}

//==================================================================================
//	createNewFolder:
//==================================================================================

- (IBAction) createNewFolder:(id)sender
{
    BOOL createFolderSuccess = NO;
    
    NSString * newFolderName = createNewFolderNameTextField.stringValue;
    
    NSInteger newFolderNameLength = newFolderName.length;
    if (newFolderName.length > 0)
    {
        BOOL validFolderName = YES;
        for (NSInteger i = 0; i < newFolderNameLength; i++)
        {
            unichar aChar = [newFolderName characterAtIndex:i];
            
            if (aChar == '/')
            {
                validFolderName = NO;
            }
        }
    
        if (validFolderName == YES)
        {
            NSString * networkAccessMethod = (self.workingConnectionDictionary)[@"connectionType"];
            //NSString * oldNetworkDirectoryPath = [self.workingConnectionDictionary objectForKey:@"urlFilePath"];
            NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
            NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
            NSString * userNameString = (self.workingConnectionDictionary)[@"userName"];
            NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

            NSString * hostAddrString = hostNameString;
            
            NSString * pathString = createNewFolderPathTextField.stringValue;
            
            NSError * directoryError = NULL;
            
            if ([networkAccessMethod isEqualToString:@"SFTP Server"] == YES)
            {
                directoryError = [self createNewDirectory:newFolderName
                        atPath:pathString
                        withSFTPConnection:self.workingConnectionDictionary];
            }
            else if ([networkAccessMethod isEqualToString:@"SSH Connection"] == YES)
            {
                directoryError = [self createNewDirectory:newFolderName
                        atPath:pathString
                        withSSHConnection:self.workingConnectionDictionary];
            }

            if (directoryError == NULL)
            {
                NSString * newPathString = [pathString stringByAppendingPathComponent:newFolderName];
            
                NSDictionary * connectionDictionary = @{@"connectionType": networkAccessMethod,
                        @"urlFilePath": newPathString,
                        @"hostName": hostAddrString,
                        @"portNumber": portNumberString,
                        @"userName": userNameString,
                        @"password": passwordString};

                self.workingConnectionDictionary = connectionDictionary;

                if ([networkAccessMethod isEqualToString:@"HTTP Web Server"] == YES)
                {
                    // not a valid function for HTTP
                }
                else if ([networkAccessMethod isEqualToString:@"SFTP Server"] == YES)
                {
                    [self loadNetworkDirectoryBrowserForSFTPConnection:connectionDictionary];
                }
                else if ([networkAccessMethod isEqualToString:@"SSH Connection"] == YES)
                {
                    [self loadNetworkDirectoryBrowserForSSHConnection:connectionDictionary];
                }

                [NSApp endSheet:createNewFolderSheet];
                [createNewFolderSheet orderOut:sender];
                
                createFolderSuccess = YES;
            }
            else
            {
                [self showNetworkError:directoryError message:[NSString stringWithFormat:
                        @"The folder \u201c%@\u201d could not be made.", newFolderName]];
                return;
            }
        }
    }

    if (createFolderSuccess == NO)
    {
        NSBeep();
    }
}

//==================================================================================
//	cancelCreateNewFolder:
//==================================================================================

- (IBAction) cancelCreateNewFolder:(id)sender
{
    [NSApp endSheet:createNewFolderSheet];
    [createNewFolderSheet orderOut:sender];
}

//==================================================================================
//	createNewDirectory:withSSHConnection:
//==================================================================================

- (NSError *)createNewDirectory:(NSString *)directoryName atPath:pathString
        withSSHConnection:connectionDictionary
{
    NSError * directoryError = NULL;
    NSString * oldNetworkDirectoryPath = (self.workingConnectionDictionary)[@"urlFilePath"];

    NSString * newDirectoryPath = [oldNetworkDirectoryPath stringByAppendingPathComponent:directoryName];
    NSString * mkdirCommandString = [NSString stringWithFormat:@"mkdir %@", [MacSVGServerPath wordForPath:newDirectoryPath]];
    [self runServerCommand:mkdirCommandString networkConnectionDictionary:self.workingConnectionDictionary error:&directoryError];
    
    return directoryError;
}

//==================================================================================
//	createNewDirectory:withSFTPConnection:
//==================================================================================

- (NSError *)createNewDirectory:(NSString *)directoryName atPath:pathString
        withSFTPConnection:connectionDictionary
{
    //NSString * networkAccessMethod = [self.workingConnectionDictionary objectForKey:@"connectionType"];
    //NSString * oldNetworkDirectoryPath = [self.workingConnectionDictionary objectForKey:@"urlFilePath"];
    NSString * hostNameString = (self.workingConnectionDictionary)[@"hostName"];
    NSString * portNumberString = (self.workingConnectionDictionary)[@"portNumber"];
    NSString * usernameString = (self.workingConnectionDictionary)[@"userName"];
    NSString * passwordString = (self.workingConnectionDictionary)[@"password"];

    NSString * hostAddrString = hostNameString;

    SFTPMkdir * sftpMkdir = [[SFTPMkdir alloc] init];
    
    NSError * directoryError = [sftpMkdir execSFTPMkdir:directoryName
            hostaddr:hostAddrString port:portNumberString
            user:usernameString password:passwordString
            sftppath:pathString];

    return directoryError;
}


@end
