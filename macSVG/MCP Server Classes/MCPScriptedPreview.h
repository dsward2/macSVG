//
//  MCPScriptedPreview.h
//  macSVG
//
//  Plays a document with its scripts in a hidden web view, in real time, and takes pictures on
//  the way.  The page may only load what ScriptNetworkPolicy allows for scripts from AI apps,
//  even if the document's own scripts have no limits on the canvas.
//

#import <Cocoa/Cocoa.h>

// times has the seconds after loading at which the pictures were really taken.  notes has the
// page's run-time errors and blocked requests, as text for the AI app.
typedef void (^MCPScriptedPreviewCompletion)(NSArray * pngImages, NSArray * times, NSSize pixelSize,
        NSArray * notes, NSString * errorMessage);

extern const double kMaxScriptedPreviewTime;    // seconds

@interface MCPScriptedPreview : NSObject

// Main thread only, one at a time
+ (void)playSVGString:(NSString *)svgString maxDimension:(NSInteger)maxDimension times:(NSArray *)times
        completion:(MCPScriptedPreviewCompletion)completion;

@end
