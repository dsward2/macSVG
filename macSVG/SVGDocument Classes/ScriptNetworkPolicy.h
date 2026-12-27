//
//  ScriptNetworkPolicy.h
//  macSVG
//
//  Limits what a page can load when its document contains a script from an AI app.
//  Such a page can load the addresses that the document itself links to, and those the
//  user approved with the script, and nothing else.  Other documents are not limited.
//
//  A script is known to come from an AI app by an attribute in the document, or by its
//  code being in the list of approved scripts in macSVG's own settings.  Permissions are
//  kept only in the settings, so a document cannot bring its own.
//
//  A policy is a delegate for hidden web views; the canvas passes on the same messages.
//  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@class MacSVGDocument;

@interface ScriptNetworkPolicy : NSObject <WebResourceLoadDelegate, WebFrameLoadDelegate>

@property (readonly) BOOL limitsNetwork;
@property (readonly) NSArray * approvedAddresses;
@property (readonly) NSArray * blockedRequests;                         // the first few, oldest first
@property (copy) void (^blockedHandler)(NSString * request);            // once for each of them

// keeps the document, to notice links that the user adds later
+ (instancetype)policyForXMLDocument:(NSXMLDocument *)xmlDocument;

// Always limits a document that someone else shares, to what the person has allowed. SafePage does that too, but is not
// asked about redirects, and web sockets have to be kept away here.
+ (instancetype)policyForDocument:(MacSVGDocument *)document xmlDocument:(NSXMLDocument *)xmlDocument;

// Always limits, also a document whose scripts are not from an AI app
+ (instancetype)previewPolicyForXMLDocument:(NSXMLDocument *)xmlDocument;

- (BOOL)allowsRequest:(NSURLRequest *)request redirectResponse:(NSURLResponse *)redirectResponse;

// Call for every frame, before its scripts run
- (void)removeFeaturesFromWindowObject:(WebScriptObject *)windowObject;

// nil if the user can be asked to approve the address, otherwise a message for the AI app
+ (NSString *)problemWithAddress:(NSString *)address;

// Records the user's approval of exactly this code with these addresses, and marks the element
// (the document name and summary are only shown to the user)
+ (void)approveCode:(NSString *)code addresses:(NSArray *)addresses documentName:(NSString *)documentName
        summary:(NSString *)summary;
+ (void)markScript:(NSXMLElement *)script;

// Newest first; each has identifier, addresses and date, and document and summary if known
+ (NSArray *)scriptsWithApprovedAddresses;

// Takes effect at once, also for pages that are already loaded
+ (void)withdrawAddressesOfScripts:(NSArray *)identifiers;

@end

#pragma clang diagnostic pop
