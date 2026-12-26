//
//  WebServerController.m
//  Web2PDF Server
//
//  Created by Jürgen on 13.09.06.
//  Copyright 2006 Cultured Code.
//  License: Creative Commons Attribution 2.5 License
//           http://creativecommons.org/licenses/by/2.5/
//

#import "WebServerController.h"
#import <WebKit/WebKit.h>
#import "MacSVGDocumentWindowController.h"
#import "SafePage.h"
#import "MacSVGDocument.h"

#import "GCDWebServer.h"
#import "GCDWebServerDataRequest.h"
#import "GCDWebServerDataResponse.h"


@interface WebServerController (PrivateMethods)
@property (readonly, copy) NSString *applicationSupportFolder;
@end

@implementation WebServerController

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    if (self.httpServer != NULL)
    {
        [self stopProcessing];
    }
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) {
        [self startProcessing];
    }
    return self;
}

//==================================================================================
//	startProcessing
//==================================================================================

- (void)startProcessing
{
    if (self.httpServer == NULL)
    {
        NSInteger httpServerPort = [[NSUserDefaults standardUserDefaults] integerForKey:@"HTTPServerPort"];
        if (httpServerPort <= 0)
        {
            httpServerPort = 8080;
        }
        self.webServerPort = httpServerPort;
        
        // Tell the server to broadcast its presence via Bonjour.
        // This allows browsers such as Safari to automatically discover our service.
        //[httpServer setType:@"_http._tcp."];
                
        // Serve files from our embedded Web folder
        //NSString * webPath = [[NSBundle mainBundle].resourcePath stringByAppendingPathComponent:@"Web"];
        
        //[self.httpServer setDocumentRoot:webPath];
        
        // Start the server (and check for problems)
        self.httpServer = [[GCDWebServer alloc] init];
        
        __weak WebServerController * weakSelf = self;

        // Add a handler to respond to GET requests on any URL
        [self.httpServer addDefaultHandlerForMethod:@"GET"
                                  requestClass:[GCDWebServerDataRequest class]
                                  processBlock:^GCDWebServerDataResponse *(GCDWebServerRequest* request) {
          
          BOOL isJoinedCopy = NO;
          GCDWebServerDataResponse * response = [GCDWebServerDataResponse responseWithData:
                  [weakSelf svgDataIsJoinedCopy:&isJoinedCopy] contentType:@"image/svg+xml"];
          if (isJoinedCopy)
          {
              // a document of someone else has no scripts or internet links in the browser either
              [response setValue:[SafePage.contentSecurityPolicy stringByAppendingString:@"; sandbox"]
                      forAdditionalHeader:@"Content-Security-Policy"];
          }
          return response;
          
        }];

        // Unless the user allows access from other devices, listen only on the loopback interface
        BOOL allowLANAccess = [[NSUserDefaults standardUserDefaults] boolForKey:@"HTTPServerAllowLANAccess"];

        NSDictionary * serverOptions = @{
                GCDWebServerOption_Port: @(self.webServerPort),
                GCDWebServerOption_BindToLocalhost: @(!allowLANAccess)};

        NSError * serverError = NULL;
        BOOL success = [self.httpServer startWithOptions:serverOptions error:&serverError];

        if(success == YES)
        {
            NSLog(@"Web server running at %@", self.httpServer.serverURL);
        }
        else
        {
            NSLog(@"Error starting HTTP Server: %@", serverError);
        }
    }
}


//==================================================================================
//	stopProcessing
//==================================================================================

- (void)stopProcessing
{
    [self.httpServer stop];
    
    self.httpServer = NULL;
}

//==================================================================================
//    svgDataIsJoinedCopy:
//==================================================================================

- (NSData *)svgDataIsJoinedCopy:(BOOL *)isJoinedCopy
{
    // FIXME TODO response header needs Content-Type image/svg+xml

    // Requests arrive on a background thread, and the document may be edited at
    // any time on the main thread, so find and serialize it on the main thread
    __block NSData * svgData = NULL;

    dispatch_sync(dispatch_get_main_queue(), ^{
        MacSVGDocument * macSVGDocument = [self findFrontmostMacSVGDocument];

        svgData = macSVGDocument.svgXmlDocument.XMLData;
        *isJoinedCopy = macSVGDocument.isJoinedCopy;
    });

    return svgData;
}


//==================================================================================
//    findFrontmostMacSVGDocument
//==================================================================================

- (MacSVGDocument *)findFrontmostMacSVGDocument
{
    // call only on the main thread
    MacSVGDocument * result = NULL;

    for (NSDocument * aDocument in NSApp.orderedDocuments)
    {
        if ([aDocument isMemberOfClass:[MacSVGDocument class]] == YES)
        {
            result = (MacSVGDocument *)aDocument;
            break;
        }
    }

    return result;
}


@end
