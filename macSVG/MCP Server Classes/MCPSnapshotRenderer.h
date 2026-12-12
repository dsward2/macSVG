//
//  MCPSnapshotRenderer.h
//  macSVG
//
//  Renders SVG to PNG in an offscreen WKWebView.  The document's scripts do not
//  run and it cannot load external resources.
//

#import <Cocoa/Cocoa.h>

typedef void (^MCPSnapshotCompletion)(NSArray * pngImages, NSSize pixelSize, NSString * errorMessage);

@interface MCPSnapshotRenderer : NSObject

+ (NSSize)canvasSizeForRootElement:(NSXMLElement *)rootElement;

// Main thread only.  times is nil for one picture, or seconds into the animations, one picture each.
- (void)renderSVGString:(NSString *)svgString maxDimension:(NSInteger)maxDimension times:(NSArray *)times
        completion:(MCPSnapshotCompletion)completion;

@end
