//
//  MCPSnapshotRenderer.h
//  macSVG
//
//  Renders SVG to PNG in an offscreen WKWebView.  The SVG is shown as an image,
//  so its scripts do not run and it cannot load external resources.
//

#import <Cocoa/Cocoa.h>

typedef void (^MCPSnapshotCompletion)(NSData * pngData, NSSize pixelSize, NSString * errorMessage);

@interface MCPSnapshotRenderer : NSObject

+ (NSSize)canvasSizeForRootElement:(NSXMLElement *)rootElement;

// main thread only
- (void)renderSVGString:(NSString *)svgString maxDimension:(NSInteger)maxDimension
        completion:(MCPSnapshotCompletion)completion;

@end
