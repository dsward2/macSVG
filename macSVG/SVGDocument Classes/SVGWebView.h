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

@property (weak) MacSVGDocumentWindowController * macSVGDocumentWindowController;
@property (weak) SVGWebKitController * svgWebKitController;
@property (nonatomic, assign) float zoomFactor;   // kept in the window controller's editorState

- (void)setSVGZoomStyleWithFloat:(float)zoomFactor;   // shown when the page is loaded again



@end


#pragma clang diagnostic pop
