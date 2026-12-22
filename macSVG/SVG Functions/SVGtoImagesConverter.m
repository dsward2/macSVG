//
//  SVGtoImagesConverter.m
//  macSVG
//
//  Created by Douglas Ward on 9/24/16.
//
//

#import "ScriptNetworkPolicy.h"
#import "HiddenPageClock.h"
#import "SVGtoImagesConverter.h"
#import "MacSVGDocumentWindowController.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@implementation SVGtoImagesConverter

//==================================================================================
// dealloc
//==================================================================================

- (void)dealloc
{
    [self.hiddenWebView close];     // ends the page while its network policy still applies
    [self.hiddenWebView stopLoading:self];

    self.hiddenWebView.downloadDelegate = NULL;
    self.hiddenWebView.frameLoadDelegate = NULL;
    self.hiddenWebView.policyDelegate = NULL;
    self.hiddenWebView.UIDelegate = NULL;
    self.hiddenWebView.resourceLoadDelegate = NULL;

    self.hiddenWebView = NULL;
    
    self.hiddenWindow = NULL;
}

//==================================================================================
// writeSVGAnimationAsImages:svgXmlString:width:height:startTime:endTime:framesPerSecond:outputFormat:
//        outputOptions:includeAlpha:currentTimeTextLabel:exportingImagesSheet:hostWindow:
//==================================================================================

- (void) writeSVGAnimationAsImages:(NSString*)path
        svgXmlString:(NSString *)svgXmlString
        width:(NSInteger)imageWidth height:(NSInteger)imageHeight
        startTime:(CGFloat)startTime endTime:(CGFloat)endTime
        framesPerSecond:(NSInteger)framesPerSecond
        outputFormat:(NSString *)outputFormatString
        outputOptions:(NSString *)outputOptionsString
        includeAlpha:(BOOL)includeAlpha
        currentTimeTextLabel:(NSTextField *)currentTimeTextLabel
        exportingImagesSheet:(NSWindow *)exportingImagesSheet
        hostWindow:(NSWindow *)hostWindow
{
    self.path = path;
    
    self.svgXmlString = svgXmlString;
    
    self.imageWidth = imageWidth;
    self.imageHeight = imageHeight;
    self.startTime = startTime;
    self.endTime = endTime;
    self.framesPerSecond = framesPerSecond;

    self.currentTime = self.startTime;
    self.frameCount = 0;
    self.frameTimeInterval = 1.0f / self.framesPerSecond;

    // The start and the end are both included
    self.totalFrameCount = 1;
    if (framesPerSecond > 0 && endTime > startTime)
    {
        self.totalFrameCount += (NSInteger)floor((endTime - startTime) * framesPerSecond + 0.001);
    }
    
    self.currentTimeTextLabel = currentTimeTextLabel;
    self.exportingImagesSheet = exportingImagesSheet;
    self.hostWindow = hostWindow;
    
    self.outputFormatString = outputFormatString;
    self.outputOptionsString = outputOptionsString;
    self.includeAlpha = includeAlpha;

    NSString * currentTimeString = [NSString stringWithFormat:@"%f", self.currentTime];
    self.currentTimeTextLabel.stringValue = currentTimeString;

    if ([outputOptionsString isEqualToString:@"Current Image Only"] == YES)
    {
        [self createOffscreenWindow];
    }
    else if ([outputOptionsString isEqualToString:@"Animation Images"] == YES)
    {
        [self createOffscreenWindow];
    }
}

//==================================================================================
// createOffscreenWindow
//==================================================================================

- (void)createOffscreenWindow
{
    // create a new window, offscreen.
    NSRect webViewFrame = NSMakeRect(0, 0, self.imageWidth, self.imageHeight);

    self.hiddenWindow = [[NSWindow alloc]
            initWithContentRect: NSMakeRect( -2000,-2000, self.imageWidth, self.imageHeight)
            //styleMask: NSTitledWindowMask | NSClosableWindowMask backing:NSBackingStoreNonretained defer:NO];
            styleMask: NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];

    self.hiddenWindow.releasedWhenClosed = NO;

    self.hiddenWebView = [[WebView alloc] initWithFrame:webViewFrame];

    self.hiddenWebView.drawsBackground = NO;

    WebPreferences * hiddenWebViewPreferences = self.hiddenWebView.preferences;
    [hiddenWebViewPreferences setJavaScriptEnabled:YES];

    (self.hiddenWindow).contentView = self.hiddenWebView;
    
    NSData * xmlData = [self.svgXmlString dataUsingEncoding:NSUTF8StringEncoding];
    
    NSError * xmlError;
    NSXMLDocument * tempXMLDocument = [[NSXMLDocument alloc] initWithData:xmlData options:NSXMLNodePreserveCDATA error:&xmlError];
    
    xmlData = tempXMLDocument.XMLData;
    
    NSURL * baseURL = NULL;
    
    NSString * mimeType = @"image/svg+xml";

    // the web view does not retain its delegates
    self.networkPolicy = [ScriptNetworkPolicy policyForXMLDocument:
            tempXMLDocument];
    self.clock = [[HiddenPageClock alloc] initWithWebView:self.hiddenWebView networkPolicy:self.networkPolicy];

    [(self.hiddenWebView).mainFrame loadData:xmlData
            MIMEType:mimeType	
            textEncodingName:@"UTF-8" 
            baseURL:baseURL];

    [self performSelector:@selector(getNextFrameImage) withObject:NULL afterDelay:2.0f];
}

//==================================================================================
// getNextFrameImage
//==================================================================================

- (void)getNextFrameImage
{
    if (self.cancelled)
    {
        return;
    }

    DOMDocument * domDocument = (self.hiddenWebView).mainFrame.DOMDocument;
    DOMElement * svgElement = domDocument.documentElement;
    
    NSString * currentTimeString = [NSString stringWithFormat:@"%f", self.currentTime];
    self.currentTimeTextLabel.stringValue = currentTimeString;

    [self.clock advanceToTime:self.currentTime];

    if (self.currentTime == 0 && [self.outputOptionsString isEqualToString:@"Animation Images"] == NO)
    {
        // a drawing made by scripts may need a moment
        [self.clock advanceTimersToTime:2.0];
    }

    [svgElement callWebScriptMethod:@"forceRedraw" withArguments:NULL];  // call JavaScript function

    [self.hiddenWebView setNeedsDisplay:YES];
    
    CGFloat delay = 0.1f;
    
    [self performSelector:@selector(webViewDidFinishLoad) withObject:NULL afterDelay:delay];
}

//==================================================================================
// webViewDidFinishLoad
//==================================================================================

- (void)webViewDidFinishLoad
{
    if (self.cancelled)
    {
        return;
    }

    NSImage * webImage = [self imageFromWebView];

    CGImageRef cgImageRef = [webImage CGImageForProposedRect:NULL context:nil hints:nil];

    NSBitmapImageRep * cgImageRep = [[NSBitmapImageRep alloc] initWithCGImage:cgImageRef];
    cgImageRep.size = webImage.size;
    
    NSData * imageData = NULL;

    if ([self.outputFormatString isEqualToString:@"PNG"] == YES)
    {
        NSDictionary * pngProperties = @{NSImageFallbackBackgroundColor: [NSColor clearColor]};

        imageData = [cgImageRep representationUsingType:NSBitmapImageFileTypePNG properties:pngProperties];
    }
    else if ([self.outputFormatString isEqualToString:@"JPEG"] == YES)
    {
        NSDictionary * jpegProperties = @{NSImageFallbackBackgroundColor: [NSColor clearColor]};

        imageData = [cgImageRep representationUsingType:NSBitmapImageFileTypeJPEG properties:jpegProperties];
    }
    else if ([self.outputFormatString isEqualToString:@"TIFF"] == YES)
    {
        NSDictionary * tiffProperties = @{NSImageFallbackBackgroundColor: [NSColor clearColor]};

        imageData = [cgImageRep representationUsingType:NSBitmapImageFileTypeTIFF properties:tiffProperties];
    }
    
    NSString * outputPath = self.path;
    
    if ([self.outputOptionsString isEqualToString:@"Animation Images"] == YES)
    {
        outputPath = [self pathForFrame];
    }
    
    self.macSVGDocumentWindowController.exportingImagesPathTextField.stringValue = outputPath;
    
    NSError * writeError = nil;
    BOOL writeResult = [imageData writeToFile:outputPath options:0 error:&writeError];
    
    if (writeResult == NO)
    {
        NSLog(@"SVGtoImagesConverter writeToFile failed - %@", outputPath);

        if ([self.outputOptionsString isEqualToString:@"Animation Images"] == YES)
        {
            // the other frames would most likely fail as well
            [self.macSVGDocumentWindowController exportingImagesDoneAction:self];
            [self.macSVGDocumentWindowController showImagesExportError:writeError];
            return;
        }
    }

    if ([self.outputOptionsString isEqualToString:@"Current Image Only"] == YES)
    {
        [self.macSVGDocumentWindowController exportingImagesDoneAction:self];
    }
    else if ([self.outputOptionsString isEqualToString:@"Animation Images"] == YES)
    {
        self.frameCount++;
        self.currentTime = self.startTime + (self.frameCount / self.framesPerSecond);

        if (self.frameCount >= self.totalFrameCount)
        {
            // process is completed
            [self.macSVGDocumentWindowController exportingImagesDoneAction:self];
        }
        else
        {
            [self getNextFrameImage];
        }
    }
}

//==================================================================================
// fileExtensionForFormat:
//==================================================================================

+ (NSString *)fileExtensionForFormat:(NSString *)formatString
{
    return @{@"JPEG": @"jpg", @"TIFF": @"tiff"}[formatString] ?: @"png";
}

//==================================================================================
// pathForFrame
//==================================================================================

// Numbers of the same length keep the files in order everywhere, and suit apps that import
// image sequences
- (NSString *)pathForFrame
{
    NSString * extension = [SVGtoImagesConverter fileExtensionForFormat:self.outputFormatString];
    NSString * lastNumber = [NSString stringWithFormat:@"%ld", (long)self.totalFrameCount];
    int digits = MAX(4, (int)lastNumber.length);
    NSString * fileName = [NSString stringWithFormat:@"frame_%0*ld.%@", digits, (long)self.frameCount + 1, extension];
    return [self.path stringByAppendingPathComponent:fileName];
}

//==================================================================================
// imageFromWebView
//==================================================================================

- (NSImage *)imageFromWebView
{
    NSRect imageBounds = NSMakeRect(0, 0, self.imageWidth, self.imageHeight);

    NSRect webViewBounds = self.hiddenWebView.bounds;

    NSBitmapImageRep * bitmapRep = NULL;

    /*
    if (self.includeAlpha == YES)
    {
        bitmapRep = [self.hiddenWebView bitmapImageRepForCachingDisplayInRect:webViewBounds];
        [self.hiddenWebView cacheDisplayInRect:webViewBounds toBitmapImageRep:bitmapRep];
    }
    else
    {
        [self.hiddenWebView lockFocus];
        bitmapRep = [[NSBitmapImageRep alloc] initWithFocusedViewRect:webViewBounds];
        [self.hiddenWebView unlockFocus];
    }
    */
    bitmapRep = [self.hiddenWebView bitmapImageRepForCachingDisplayInRect:webViewBounds];
    [self.hiddenWebView cacheDisplayInRect:webViewBounds toBitmapImageRep:bitmapRep];

    bitmapRep.colorSpaceName = NSDeviceRGBColorSpace;
    
    // crop the view to document size
    NSRect srcImageBounds = imageBounds;
    srcImageBounds.origin.y = webViewBounds.size.height - self.imageHeight;

    // Draw into a bitmap with exactly imageWidth x imageHeight pixels. Drawing into an NSImage with
    // lockFocus would use the display's backing scale, so a Retina display produced images twice the
    // requested size.
    NSBitmapImageRep * destinationBitmapImageRep = [[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL
            pixelsWide:(NSInteger)self.imageWidth
            pixelsHigh:(NSInteger)self.imageHeight
            bitsPerSample:8
            samplesPerPixel:4
            hasAlpha:YES
            isPlanar:NO
            colorSpaceName:NSCalibratedRGBColorSpace
            bytesPerRow:0
            bitsPerPixel:0];
    destinationBitmapImageRep.size = imageBounds.size;

    NSGraphicsContext * bitmapContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:destinationBitmapImageRep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:bitmapContext];
    [bitmapRep drawInRect:imageBounds fromRect:srcImageBounds operation:NSCompositingOperationCopy
            fraction:1.0f respectFlipped:YES hints:NULL];
    [NSGraphicsContext restoreGraphicsState];

    NSImage * webImage = [[NSImage alloc] initWithSize:imageBounds.size];
    [webImage addRepresentation:destinationBitmapImageRep];

    return webImage;
}


@end

#pragma clang diagnostic pop
