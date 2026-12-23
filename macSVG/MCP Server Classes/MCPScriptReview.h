//
//  MCPScriptReview.h
//  macSVG
//
//  Shows the user a script that an AI app proposes, before it goes into a document.
//  Nothing here changes a document or runs the script.  Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, MCPScriptDecision)
{
    MCPScriptDeclined,
    MCPScriptInsertWithoutRunning,
    MCPScriptInsertAndRun
};

@interface MCPScriptProposal : NSObject
@property (copy) NSString * documentName;
@property (copy) NSString * code;
@property (copy) NSString * previousCode;       // nil for a new script
@property (copy) NSString * scriptName;         // the id of the script being replaced, or nil
@property (copy) NSString * libraryName;        // nil if no library link is to be added
@property (copy) NSString * libraryURL;
@property (copy) NSArray * networkAddresses;    // that the script asks to load, may be empty
@property (copy) NSString * summary;            // the AI app's own words, or nil
@property (assign) BOOL hasUnsavedChanges;
@property (assign) BOOL canSaveFirst;           // the document already has a file
@property (assign) NSUInteger otherScriptCount; // scripts that are off now and that Insert and Run also starts
@end

@interface MCPScriptReview : NSObject

// nil if the code can be shown to the user, otherwise a message for the AI app
+ (NSString *)problemWithCode:(NSString *)code;

+ (void)showProposal:(MCPScriptProposal *)proposal onWindow:(NSWindow *)window
        completion:(void (^)(MCPScriptDecision decision, BOOL saveFirst))completion;

@end
