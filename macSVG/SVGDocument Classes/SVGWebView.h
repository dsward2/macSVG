//
//  SVGWebView.h
//  macSVG
//
//  Created by Douglas Ward on 9/30/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

@class MacSVGDocumentWindowController;
@class SVGWebKitController;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface SVGWebView : WebView
{
    IBOutlet MacSVGDocumentWindowController * macSVGDocumentWindowController;
    IBOutlet SVGWebKitController * svgWebKitController;
}

@property (nonatomic, assign) float zoomFactor;   // kept in the window controller's editorState

- (void)setSVGZoomStyleWithFloat:(float)zoomFactor;

// When YES, setSVGZoomStyleWithFloat: updates only the XML document and not the live DOM.
// Used when the web view is about to be reloaded anyway, so the old page is not redrawn at the new zoom.
@property (assign) BOOL skipLiveDOMZoomUpdate;


@end


#pragma clang diagnostic pop
