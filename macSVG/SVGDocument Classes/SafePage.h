//
//  SafePage.h
//  macSVG
//
//  Shows the content of a document that someone else shares, in a web view. Its scripts do not run and nothing is
//  loaded from the internet, whatever the document contains and whatever is changed in it later. With a permission of the
//  person, exactly the scripts and addresses in that work.
//
//  The page gets a content security policy, which WebKit itself applies. A web view only takes one from the headers of
//  a page, so the page comes from an address of macSVG's own, through this class. macSVG's own calls into the page,
//  such as getBBox(), still work, which they do not when JavaScript is turned off in the preferences.
//

#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import "PagePermission.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface SafePage : NSURLProtocol

@property (class, readonly) NSString * scheme;                      // of the addresses of these pages
@property (class, readonly) NSString * contentSecurityPolicy;

// Main thread only. Also keeps the web view on this page, unless its policy delegate decides about that itself.
+ (void)loadData:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame;
// The page cannot load anything anymore as soon as nothing else keeps the permission
+ (void)loadData:(NSData *)data MIMEType:(NSString *)mimeType inFrame:(WebFrame *)frame
        permission:(id <MacSVGPagePermission>)permission ownScripts:(NSArray *)ownScripts;

// For a page of macSVG's own that content is added to later: only the scripts that are in it now can run
+ (NSString *)safeHTML:(NSString *)html;

// YES if the document contains something that a safe page leaves out
+ (BOOL)leavesOutPartOfDocument:(NSXMLDocument *)xmlDocument;

@end

#pragma clang diagnostic pop
