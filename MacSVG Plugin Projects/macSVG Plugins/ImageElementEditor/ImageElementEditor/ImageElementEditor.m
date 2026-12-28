//
//  ImageElementEditor.m
//  ImageElementEditor
//
//  Created by Douglas Ward on 7/28/13.
//  Copyright (c) 2013 ArkPhone LLC. All rights reserved.
//

#import "ImageElementEditor.h"
//#import <MacSVGPlugin/MacSVGPluginCallbacks.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@implementation ImageElementEditor

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    imageWebView.downloadDelegate = NULL;
    imageWebView.frameLoadDelegate = NULL;
    imageWebView.policyDelegate = NULL;
    imageWebView.UIDelegate = NULL;
    imageWebView.resourceLoadDelegate = NULL;
    
    self.imageDictionary = NULL;
}

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) {
        // Initialization code here.
        webViewUnitSquareScale = 1.0;
    }
    
    return self;
}

//==================================================================================
//	pluginName
//==================================================================================

- (void)awakeFromNib 
{
    [super awakeFromNib];

    [imageWebView setDrawsBackground:NO];
    
    NSURL * requestURL = [NSURL URLWithString:@"https://upload.wikimedia.org/wikipedia/commons/thumb/e/ec/Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg/250px-Mona_Lisa%2C_by_Leonardo_da_Vinci%2C_from_C2RMF_retouched.jpg"];
    NSString * pathExtension = requestURL.pathExtension;
    NSString * mimeType = @"image/jpeg";
    NSString * imageReferenceOptionString = @"Link to Image";
    NSImage * previewImage = [NSImage imageNamed:@"Mona_Lisa,_by_Leonardo_da_Vinci,_from_C2RMF_retouched.jpg"];
    
    NSNumber * jpegCompressionNumber = @0.5f;
    
    NSMutableDictionary * newImageDictionary = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            requestURL, @"url",
            pathExtension, @"pathExtension",
            mimeType, @"MIMEType",
            imageReferenceOptionString, @"imageReferenceOption",
            previewImage, @"previewImage",
            jpegCompressionNumber, @"jpegCompressionNumber",
            nil];
            
    self.imageDictionary = newImageDictionary;

    [self selectEmbedSettingForPathExtension:pathExtension];
    newImageDictionary[@"imageReferenceOption"] = [self.imageReferenceOptionMatrix.selectedCell title];

    NSURLRequest * defaultImageRequest = [NSURLRequest requestWithURL:requestURL];
    [imageWebView.mainFrame loadImageRequest:defaultImageRequest forPlugin:self];
}


//==================================================================================
//	selectEmbedSettingForPathExtension:
//==================================================================================

// Applies the New image elements setting to the radio buttons.  A "link" setting
// leaves them as they are, and SVG images are always linked.
- (void)selectEmbedSettingForPathExtension:(NSString *)pathExtension
{
    NSString * newImageSource = [[NSUserDefaults standardUserDefaults] stringForKey:@"NewImageSource"];
    NSString * extension = pathExtension.lowercaseString;

    if (![newImageSource isEqualToString:@"jpeg"] && ![newImageSource isEqualToString:@"png"])
    {
        return;
    }
    if ([extension isEqualToString:@"svg"] || [extension isEqualToString:@"svgz"])
    {
        return;
    }

    // PNG images stay PNG to keep their transparency
    BOOL usePNG = [newImageSource isEqualToString:@"png"] || [extension isEqualToString:@"png"];
    [self.imageReferenceOptionMatrix selectCellAtRow:(usePNG ? 1 : 2) column:0];
}

//==================================================================================
//	pluginName
//==================================================================================

- (NSString *)pluginName
{
    return @"Image Element Editor";
}

//==================================================================================
//	loadPluginViewInScrollView:
//==================================================================================

- (BOOL)loadPluginViewInScrollView:(NSScrollView *)scrollView
{
    BOOL result = [super loadPluginViewInScrollView:scrollView];
        
    return result;
}

//==================================================================================
//	isEditorForElement:elementName:
//==================================================================================

// return label if this editor can edit specified element tag name
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName
{
    NSString * result = NULL;

    if ([elementName isEqualToString:@"image"] == YES)
    {
        result = self.pluginName;
    }
    else if ([elementName isEqualToString:@"use"] && ([self imageElementShownByUseElement:aElement] != NULL))
    {
        result = self.pluginName;
    }

    return result;
}

//==================================================================================
//	imageElementShownByUseElement:
//==================================================================================

- (NSXMLElement *)imageElementShownByUseElement:(NSXMLElement *)useElement
{
    NSString * href = [useElement attributeForName:@"xlink:href"].stringValue
            ?: [useElement attributeForName:@"href"].stringValue;
    if (![useElement.name isEqualToString:@"use"] || ![href hasPrefix:@"#"])
    {
        return NULL;
    }
    NSString * identifier = [href substringFromIndex:1];

    for (NSXMLElement * image in [useElement.rootDocument nodesForXPath:@"//*[local-name()='image']" error:NULL])
    {
        if ([[image attributeForName:@"id"].stringValue isEqualToString:identifier])
        {
            return image;
        }
    }
    return NULL;
}

//==================================================================================
//	isEditorForElement:elementName:attribute:
//==================================================================================

// return label if this editor can edit specified element and attribute
- (NSString *)isEditorForElement:(NSXMLElement *)aElement elementName:(NSString *)elementName attribute:(NSString *)attributeName
{   
    NSString * result = NULL;
    
    return result;
}

//==================================================================================
//	editorPriority:context:
//==================================================================================

- (NSInteger)editorPriority:(NSXMLElement *)targetElement context:(NSString *)context
{
    return 30;
}

//==================================================================================
//	beginEditForXMLElement:domElement:attributeName:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetDOMElement 
        attributeName:(NSString *)newAttributeName
        existingValue:(NSString *)existingValue
{
    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetDOMElement attributeName:newAttributeName
            existingValue:existingValue];

    return result;
}

//==================================================================================
//	beginEditForXMLElement:domElement:existingValue:
//==================================================================================

- (BOOL)beginEditForXMLElement:(NSXMLElement *)newPluginTargetXMLElement
        domElement:(DOMElement *)newPluginTargetElement
{
    // for a <use> of an image, edit the image it shows
    NSXMLElement * shownImage = [self imageElementShownByUseElement:newPluginTargetXMLElement];
    if (shownImage != NULL)
    {
        newPluginTargetXMLElement = shownImage;
        newPluginTargetElement = [self.svgWebView.mainFrame.DOMDocument querySelector:
                [NSString stringWithFormat:@"[macsvgid='%@']", [shownImage attributeForName:@"macsvgid"].stringValue]];
    }

    BOOL result = [super beginEditForXMLElement:newPluginTargetXMLElement
            domElement:newPluginTargetElement];

    [self loadImageSettings];

    return result;
}

//==================================================================================
//	loadImageSettings
//==================================================================================

- (void)loadImageSettings
{
    NSXMLElement * newPluginTargetXMLElement = self.pluginTargetXMLElement;
    loadedAttributes = [self imageAttributesOfElement:newPluginTargetXMLElement];

    if (newPluginTargetXMLElement != NULL)
    {
        if ([[newPluginTargetXMLElement name] isEqualToString:@"image"] == YES)
        {
            NSString * xlinkHrefAttributeString = NULL;
            
            NSXMLNode * xlinkHrefAttributeNode = [newPluginTargetXMLElement attributeForName:
                    [self hrefNameOfElement:newPluginTargetXMLElement]];
            if (xlinkHrefAttributeNode != NULL)
            {
                xlinkHrefAttributeString = [xlinkHrefAttributeNode stringValue];
            }

            NSString * xlinkRoleAttributeString = NULL;
            
            NSXMLNode * xlinkRoleAttributeNode = [newPluginTargetXMLElement attributeForName:@"xlink:role"];
            if (xlinkRoleAttributeNode != NULL)
            {
                xlinkRoleAttributeString = [xlinkRoleAttributeNode stringValue];
            }
            
            NSRange httpRange = [xlinkHrefAttributeString rangeOfString:@"http://"];
            NSRange httpsRange = [xlinkHrefAttributeString rangeOfString:@"https://"];
            NSRange fileRange = [xlinkHrefAttributeString rangeOfString:@"file://"];
            NSRange jpegDataRange = [xlinkHrefAttributeString rangeOfString:@"data:image/jpeg;base64,"];
            NSRange pngDataRange = [xlinkHrefAttributeString rangeOfString:@"data:image/png;base64,"];
            
            BOOL embeddedDataFound = NO;
            
            if (httpRange.location == 0)
            {
                [self.imageReferenceOptionMatrix selectCellAtRow:0 column:0];    // set Link to image option
            }
            else if (httpsRange.location == 0)
            {
                [self.imageReferenceOptionMatrix selectCellAtRow:0 column:0];    // set Link to image option
            }
            else if (fileRange.location == 0)
            {
                [self.imageReferenceOptionMatrix selectCellAtRow:0 column:0];    // set Link to image option
            }
            else if (pngDataRange.location == 0)
            {
                [self.imageReferenceOptionMatrix selectCellAtRow:1 column:0];    // set PNG image embed option
                embeddedDataFound = YES;

            }
            else if (jpegDataRange.location == 0)
            {
                [self.imageReferenceOptionMatrix selectCellAtRow:2 column:0];    // set JPEG image embed option
                embeddedDataFound = YES;
            }

            BOOL hrefLinkFound = NO;

            if (xlinkHrefAttributeString != NULL)
            {
                NSRange hrefHttpRange = [xlinkHrefAttributeString rangeOfString:@"http://"];
                NSRange hrefHttpsRange = [xlinkHrefAttributeString rangeOfString:@"https://"];
                NSRange hrefFileRange = [xlinkHrefAttributeString rangeOfString:@"file://"];

                if (hrefHttpRange.location == 0)
                {
                    self.imageURLTextField.stringValue = xlinkHrefAttributeString;
                    hrefLinkFound = YES;
                }
                else if (hrefHttpsRange.location == 0)
                {
                    self.imageURLTextField.stringValue = xlinkHrefAttributeString;
                    hrefLinkFound = YES;
                }
                else if (hrefFileRange.location == 0)
                {
                    self.imageURLTextField.stringValue = xlinkHrefAttributeString;
                    hrefLinkFound = YES;
                }
            }
            
            if ((hrefLinkFound == NO) && (embeddedDataFound == YES))
            {
                NSXMLNode * xlinkRoleAttributeNode = [self.pluginTargetXMLElement attributeForName:@"xlink:role"];
                if (xlinkRoleAttributeNode != NULL)
                {
                    xlinkRoleAttributeString = [xlinkRoleAttributeNode stringValue];

                    NSRange roleHttpRange = [xlinkRoleAttributeString rangeOfString:@"http://"];
                    NSRange roleHttpsRange = [xlinkRoleAttributeString rangeOfString:@"https://"];
                    NSRange roleFileRange = [xlinkRoleAttributeString rangeOfString:@"file://"];

                    if (roleHttpRange.location == 0)
                    {
                        self.imageURLTextField.stringValue = xlinkRoleAttributeString;
                    }
                    else if (roleHttpsRange.location == 0)
                    {
                        self.imageURLTextField.stringValue = xlinkRoleAttributeString;
                    }
                    else if (roleFileRange.location == 0)
                    {
                        self.imageURLTextField.stringValue = xlinkRoleAttributeString;
                    }
                }
            }

            shownImageURL = [self.imageURLTextField.stringValue copy];
            [self getImageFromURLButtonAction:self];
        }
    }
}

//==================================================================================
//	hrefNameOfElement:
//==================================================================================

// Newer files can use href without the prefix
- (NSString *)hrefNameOfElement:(NSXMLElement *)element
{
    BOOL isPlain = ([element attributeForName:@"xlink:href"] == NULL) && ([element attributeForName:@"href"] != NULL);
    return isPlain ? @"href" : @"xlink:href";
}

//==================================================================================
//	imageAttributesOfElement:
//==================================================================================

- (NSArray *)imageAttributesOfElement:(NSXMLElement *)element
{
    return @[[element attributeForName:[self hrefNameOfElement:element]].stringValue ?: @"",
            [element attributeForName:@"xlink:role"].stringValue ?: @""];
}

//==================================================================================
//	targetElement
//==================================================================================

// Undo can put a copy of the element into the document, so look it up each time
- (NSXMLElement *)targetElement
{
    NSString * macsvgid = [self.pluginTargetXMLElement attributeForName:@"macsvgid"].stringValue;
    return [self.macSVGPluginCallbacks xmlElementForMacsvgid:macsvgid];
}

//==================================================================================
//	attributesDidChange
//==================================================================================

// Undo or the attributes table may have changed the image
- (void)attributesDidChange
{
    NSXMLElement * targetElement = [self targetElement];
    if ((targetElement != NULL) && ([[self imageAttributesOfElement:targetElement] isEqual:loadedAttributes] == NO))
    {
        self.pluginTargetXMLElement = targetElement;
        // macSVG itself keeps the text of a field that is being edited
        NSString * imageURL = self.imageURLTextField.stringValue;
        BOOL isTyped = (self.imageURLTextField.currentEditor == NULL) && ([imageURL isEqualToString:shownImageURL] == NO);
        [self loadImageSettings];
        if (isTyped && [self keepsTypedValue])
        {
            self.imageURLTextField.stringValue = imageURL;
        }
    }
}

//==================================================================================
//	setImageAttributes:
//==================================================================================

// Several attributes of the image in one Undo step
- (void)setImageAttributes:(NSDictionary *)values
{
    NSXMLElement * targetElement = [self targetElement];
    NSArray * attributeNames = [@[@"width", @"height", [self hrefNameOfElement:targetElement], @"xlink:role"]
            filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF IN %@", values.allKeys]];

    NSArray * currentAttributes = [self imageAttributesOfElement:targetElement];
    loadedAttributes = @[values[[self hrefNameOfElement:targetElement]] ?: currentAttributes[0],
            values[@"xlink:role"] ?: currentAttributes[1]];
    [self.macSVGPluginCallbacks setAttributes:attributeNames values:values
            ofElement:targetElement actionName:@"Set Image" gesture:NULL];
}

//==================================================================================
//	scalePreviewContentToFit
//==================================================================================

- (void)scalePreviewContentToFit
{
    NSRect contentRect = NSMakeRect(0, 0, 100, 100);
    float vScale = 1.0f;
    float hScale = 1.0f;

    WebFrame * mainFrame = imageWebView.mainFrame;
    WebFrameView * webFrameView = mainFrame.frameView;
    NSRect webFrameViewRect = webFrameView.frame;
    NSView * documentView = webFrameView.documentView;
    NSView * clipView = documentView.superview;

    DOMDocument * domDocument = imageWebView.mainFrameDocument;

    DOMDocumentType * docType = domDocument.doctype;
    NSString * docTypeName = docType.name;
    #pragma unused(docType)
    #pragma unused(docTypeName)

    DOMElement * documentElement = domDocument.documentElement;   // should be DOMSVGSVGElement        
    
    WebDataSource * dataSource = mainFrame.dataSource;
    NSMutableURLRequest * request = dataSource.request;
    
    NSURL * requestURL = request.URL;
    NSString * urlPath = requestURL.path;                         // e.g., file:///Users/username/Desktop/imageName.jpg
    NSString * lastPathComponent = urlPath.lastPathComponent;     // e.g., imageName.jpg
    NSString * pathExtension = lastPathComponent.pathExtension;   // e.g., jpg, png, svg, etc.
    
    NSDictionary * allHTTPHeaderFields = request.allHTTPHeaderFields;
    #pragma unused(allHTTPHeaderFields)

    BOOL isSVGfile = NO;

    if ([pathExtension isEqualToString:@"svg"]) isSVGfile = YES;
    if ([pathExtension isEqualToString:@"svgz"]) isSVGfile = YES;

    if (isSVGfile == YES)
    {
        NSString * widthAttributeString = [documentElement getAttribute:@"width"];
        NSString * heightAttributeString = [documentElement getAttribute:@"height"];
        NSString * viewBox = [documentElement getAttribute:@"viewBox"];
        
        NSInteger widthInteger = widthAttributeString.integerValue;
        NSInteger heightInteger = heightAttributeString.integerValue;
        if ((widthInteger > 0) && (heightInteger > 0))
        {
            contentRect = NSMakeRect(0, 0, widthInteger, heightInteger);
            vScale = (webFrameViewRect.size.height / contentRect.size.height);
            hScale = (webFrameViewRect.size.width / contentRect.size.width);
        }
        else
        {
            NSArray * viewBoxArray = [viewBox componentsSeparatedByString:@" "];
            if (viewBoxArray.count == 4)
            {
                widthInteger = [viewBoxArray[2] integerValue];
                heightInteger = [viewBoxArray[3] integerValue];
                if ((widthInteger > 0) && (heightInteger > 0))
                {
                    contentRect = NSMakeRect(0, 0, widthInteger, heightInteger);
                    vScale = (webFrameViewRect.size.height / contentRect.size.height);
                    hScale = (webFrameViewRect.size.width / contentRect.size.width);
                }
            }
        }
        
    }
    else
    {
        WebDataSource * dataSource = mainFrame.dataSource;
        
        //WebResource * webResource = [dataSource mainResource];
        //NSString * mimeType = [webResource MIMEType];       // e.g. image/jpeg
        
        NSData * previewOriginalData = dataSource.data;
        NSImage * previewOriginalImage = [[NSImage alloc] initWithData:previewOriginalData];

        NSSize imageSize = previewOriginalImage.size;
        
        contentRect = documentView.frame;
        vScale = (webFrameViewRect.size.height / imageSize.height);
        hScale = (webFrameViewRect.size.width / imageSize.width);
        
    }
    
    //NSLog(@"clipView before scale -");
    //NSLog(@"frame = %f, %f, %f, %f", clipView.frame.origin.x, clipView.frame.origin.y, clipView.frame.size.width, clipView.frame.size.height);
    //NSLog(@"bounds = %f, %f, %f, %f", clipView.bounds.origin.x, clipView.bounds.origin.y, clipView.bounds.size.width, clipView.bounds.size.height);
    
    float scale = vScale;
    if (hScale < vScale) scale = hScale;
    
    if (isSVGfile == YES)
    {
        scale = 1.0f;
    }
    
    //[clipView scaleUnitSquareToSize:NSMakeSize((1.0f / webViewUnitSquareScale), (1.0f / webViewUnitSquareScale))];
    
    clipView.bounds = clipView.frame;
    
    [clipView scaleUnitSquareToSize:NSMakeSize(scale, scale)];
    
    [clipView setNeedsDisplay:YES];
    //[documentView setNeedsDisplay:YES];
    
    webViewUnitSquareScale = scale;

    //NSLog(@"clipView after scale -");
    //NSLog(@"frame = %f, %f, %f, %f", clipView.frame.origin.x, clipView.frame.origin.y, clipView.frame.size.width, clipView.frame.size.height);
    //NSLog(@"bounds = %f, %f, %f, %f", clipView.bounds.origin.x, clipView.bounds.origin.y, clipView.bounds.size.width, clipView.bounds.size.height);
}

//==================================================================================
//	updateDocumentImageDictionary
//==================================================================================

- (void)updateDocumentImageDictionary
{
    WebFrame * mainFrame = imageWebView.mainFrame;
    
    WebDataSource * dataSource = mainFrame.dataSource;
    NSMutableURLRequest * request = dataSource.request;
    
    NSURL * requestURL = request.URL;
    NSString * urlPath = requestURL.path;                         // e.g., file:///Users/dsward/Desktop/imageName.jpg
    NSString * lastPathComponent = urlPath.lastPathComponent;     // e.g., imageName.jpg
    NSString * pathExtension = lastPathComponent.pathExtension;   // e.g., jpg, png, svg, etc.
    
    WebResource * webResource = dataSource.mainResource;
    NSString * mimeType = webResource.MIMEType;       // e.g. image/jpeg
    
    NSCell * imageReferenceOptionButton = self.imageReferenceOptionMatrix.selectedCell;
    NSString * imageReferenceOptionString = imageReferenceOptionButton.title;
    
    CGFloat jpegCompressionDouble = jpegCompressionSlider.doubleValue;
    //NSNumber * jpegCompressionNumber = [NSNumber numberWithFloat:jpegCompressionFloat];
    NSNumber * jpegCompressionNumber = [NSNumber numberWithDouble:jpegCompressionDouble];

    if (pathExtension == NULL)
    {
        pathExtension = @"png";     // for image acquired from clipboard
        imageReferenceOptionString = @"Embed PNG";
    }
    
    NSMutableDictionary * imageDictionary = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            requestURL, @"url",
            pathExtension, @"pathExtension",
            mimeType, @"MIMEType",
            imageReferenceOptionString, @"imageReferenceOption",
            jpegCompressionNumber, @"jpegCompressionNumber",
            nil];
    
    NSData * previewImageData = dataSource.data;
    NSImage * previewImage = [[NSImage alloc] initWithData:previewImageData];
    
    if (previewImage != NULL)
    {
        imageDictionary[@"previewImage"] = previewImage;
        imageDictionary[@"previewImageData"] = previewImageData;
        
        [NSThread detachNewThreadSelector:@selector(calculateEmbedImageSize:) toTarget:self withObject:imageDictionary];
    }
    
    (self.macSVGPluginCallbacks).imageDictionary = self.imageDictionary;
    
    self.imageDictionary = imageDictionary;
    
    self.imageURLTextField.stringValue = requestURL.absoluteString;
}

//==================================================================================
//	calculateEmbedImageSize:
//==================================================================================

- (void)calculateEmbedImageSize:(NSDictionary *)imageDictionary
{
    [self performSelectorOnMainThread:@selector(displayImageSize:) withObject:imageDictionary waitUntilDone:NO];
}
    
 //==================================================================================
//	displayImageSizeWithData:
//==================================================================================

- (void)displayImageSize:(NSDictionary *)imageDictionary
{
    linkImageSizeTextField.stringValue = @"N/A";
    
    NSData * previewImageData = imageDictionary[@"previewImageData"];
    
    if (previewImageData != NULL)
    {
        NSNumber * jpegCompressionNumber = imageDictionary[@"jpegCompressionNumber"];

        NSInteger previewImageDataSize = previewImageData.length / 1024;
        NSString * previewImageDataSizeString = [NSString stringWithFormat:@"%ld K", previewImageDataSize];
        linkImageSizeTextField.stringValue = previewImageDataSizeString;
    
        NSString * pngImageDataString = [self xmlStringForEmbeddedImageData:previewImageData outputFormat:@"png" jpegCompressionNumber:jpegCompressionNumber];

        NSInteger pngDataSize = pngImageDataString.length / 1024;
        NSString * pngDataSizeString = [NSString stringWithFormat:@"%ld K", pngDataSize];
        embedPNGSizeTextField.stringValue = pngDataSizeString;

        NSString * jpegImageDataString = [self xmlStringForEmbeddedImageData:previewImageData outputFormat:@"jpeg" jpegCompressionNumber:jpegCompressionNumber];

        NSInteger jpegDataSize = jpegImageDataString.length / 1024;
        NSString * jpegDataSizeString = [NSString stringWithFormat:@"%ld K", jpegDataSize];
        embedJPEGSizeTextField.stringValue = jpegDataSizeString;
    }
}

//==================================================================================
//	webView:didFinishLoadForFrame:
//==================================================================================

- (void)webView:(WebView *)sender didFinishLoadForFrame:(WebFrame *)frame
{
    // an image was dragged into the preview box
    
    [self scalePreviewContentToFit];
    
    [self updateDocumentImageDictionary];
}

//==================================================================================
//	webView:resource:didFinishLoadingFromDataSource:
//==================================================================================

- (void)webView:(WebView *)sender resource:(id)identifier didFinishLoadingFromDataSource:(WebDataSource *)dataSource
{
    //NSLog(@"webView didFinishLoadingFromDataSource");
    
    [self scalePreviewContentToFit];
    
    [self updateDocumentImageDictionary];
}

// ================================================================

static const char encodingTable[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

- (NSString *)allocEncodeBase64Data:(NSData *)inputData
{
	if (inputData.length == 0)
		return @"";

    char *characters = malloc(((inputData.length + 2) / 3) * 4);
	if (characters == NULL)
		return nil;
	NSUInteger length = 0;
	
	NSUInteger i = 0;
	while (i < inputData.length)
	{
		char buffer[3] = {0,0,0};
		short bufferLength = 0;
		while (bufferLength < 3 && i < inputData.length)
			buffer[bufferLength++] = ((char *)inputData.bytes)[i++];
		
		//  Encode the bytes in the buffer to four characters, including padding "=" characters if necessary.
		characters[length++] = encodingTable[(buffer[0] & 0xFC) >> 2];
		characters[length++] = encodingTable[((buffer[0] & 0x03) << 4) | ((buffer[1] & 0xF0) >> 4)];
		if (bufferLength > 1)
			characters[length++] = encodingTable[((buffer[1] & 0x0F) << 2) | ((buffer[2] & 0xC0) >> 6)];
		else characters[length++] = '=';
		if (bufferLength > 2)
			characters[length++] = encodingTable[buffer[2] & 0x3F];
		else characters[length++] = '=';	
	}
	
	return [[NSString alloc] initWithBytesNoCopy:characters length:length encoding:NSASCIIStringEncoding freeWhenDone:YES];
}

// ================================================================

- (NSString *)xmlStringForEmbeddedImageData:(NSData *)originalImageData outputFormat:(NSString *)outputFormat jpegCompressionNumber:(NSNumber *)jpegCompressionNumber
{
    // e.g.: <image x="39" y="422" width="450" height="305" id="photo" xlink:href="data:image/jpeg;base64,...">
    // where ... = base64 encoded image data
    
    NSImage * newImage = [[NSImage alloc] initWithData:originalImageData];

    NSSize imageSize = newImage.size;
    #pragma unused(imageSize)
    
    NSArray * imageReps = newImage.representations;

    NSBitmapImageRep * bits = (NSBitmapImageRep *)imageReps.firstObject;
    if ([bits isKindOfClass:[NSBitmapImageRep class]] == NO)
    {
        bits = [NSBitmapImageRep imageRepWithData:newImage.TIFFRepresentation];     // for example for an SVG file
    }
    
    NSString * xmlString = @"";
    
    if ([outputFormat isEqualToString:@"png"] == YES)
    {
        NSDictionary * propertiesDictionary = @{};
        NSData * pngImageData = [bits representationUsingType:NSBitmapImageFileTypePNG properties:propertiesDictionary];
        
        NSString * base64String = [self allocEncodeBase64Data:pngImageData];
        
        xmlString = [NSString stringWithFormat:@"data:image/png;base64,%@", base64String];
    }
    else if ([outputFormat isEqualToString:@"jpeg"] == YES)
    {
        NSDictionary * jpegPropertiesDictionary = @{NSImageCompressionFactor: jpegCompressionNumber};
    
        NSData * jpegImageData = [bits representationUsingType:NSBitmapImageFileTypeJPEG properties:jpegPropertiesDictionary];
        
        NSString * base64String = [self allocEncodeBase64Data:jpegImageData];

        xmlString = [NSString stringWithFormat:@"data:image/jpeg;base64,%@", base64String];
    }
    
    return xmlString;
}


// ================================================================

- (IBAction)getImageFromURLButtonAction:(id)sender
{
    NSString * imageUrlString = self.imageURLTextField.stringValue;
    
    if (imageUrlString.length > 0)
    {
        if ([imageUrlString isEqualToString:@"about:blank"] == NO)
        {
            NSURL * imageURL = [NSURL URLWithString:imageUrlString];
            
            if (imageURL != NULL)
            {
                NSURLRequest * imageURLRequest = [NSURLRequest requestWithURL:imageURL];
                if (imageURLRequest != NULL)
                {
                    [imageWebView.mainFrame loadImageRequest:imageURLRequest forPlugin:self];
                    
                    NSString * urlScheme = imageURL.scheme;
                    
                    BOOL useURLReference = NO;
                    
                    if ([urlScheme isEqualToString:@"http"])
                    {
                        useURLReference = YES;
                    }
                    
                    if ([urlScheme isEqualToString:@"https"])
                    {
                        useURLReference = YES;
                    }
                    
                    if ([urlScheme isEqualToString:@"file"])
                    {
                        useURLReference = YES;
                    }
                    
                    // Only the Get button chooses here.  Other callers have already set the
                    // buttons, for example to match an element whose data is embedded.
                    if (sender != self)
                    {
                        if (useURLReference == YES)
                        {
                            [self.imageReferenceOptionMatrix selectCellAtRow:0 column:0];    // set Link to image option
                            [self selectEmbedSettingForPathExtension:imageURL.pathExtension];
                        }
                        else
                        {
                            [self.imageReferenceOptionMatrix selectCellAtRow:1 column:0];    // set PNG image embed option
                        }
                    }
                }
                else
                {
                    NSBeep();
                }
            }
            else
            {
                NSBeep();
            }
        }
        else
        {
            NSBeep();
        }
    }
    else
    {
        NSBeep();
    }
}

//==================================================================================
//	panel:shouldEnableURL:
//==================================================================================

- (BOOL)panel:(id)sender shouldEnableURL:(NSURL *)url
{
    BOOL result = NO;

    NSString * pathExtension = url.pathExtension;

    if ([pathExtension isEqualToString:@"jpg"] == YES)
    {
        result = YES;
    }

    if ([pathExtension isEqualToString:@"jpeg"] == YES)
    {
        result = YES;
    }

    if ([pathExtension isEqualToString:@"png"] == YES)
    {
        result = YES;
    }

    if ([pathExtension isEqualToString:@"svg"] == YES)
    {
        result = YES;
    }

    if ([pathExtension isEqualToString:@"svgz"] == YES)
    {
        result = YES;
    }

    BOOL isDirectory;
    [[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&isDirectory];
    
    if (isDirectory == YES)
    {
        result = YES;
    }
    
    return result;
}

// ================================================================

- (IBAction)chooseFileButtonAction:(id)sender
{
    NSOpenPanel* panel = [NSOpenPanel openPanel];
    
    panel.delegate = (id)self;

    // This method displays the panel and returns immediately.
    // The completion handler is called when the user selects an
    // item or cancels the panel.
    
    WebView * localImageWebView = imageWebView;
    
    [panel beginWithCompletionHandler:^(NSInteger result)
    {
        if (result == NSModalResponseOK)
        {
            NSURL *  imageURL = panel.URLs[0];
            
            NSString * pathExtension = imageURL.pathExtension;

            NSString * imageURLString = imageURL.absoluteString;
            
            self.imageURLTextField.stringValue = imageURLString;

            NSURLRequest * imageURLRequest = [NSURLRequest requestWithURL:imageURL];
            if (imageURLRequest != NULL)
            {
                [localImageWebView.mainFrame loadImageRequest:imageURLRequest forPlugin:self];
                
                if ([pathExtension isEqualToString:@"png"] == YES)
                {
                    [self.imageReferenceOptionMatrix selectCellAtRow:1 column:0];    // set PNG image embed option
                }
                else
                {
                    [self.imageReferenceOptionMatrix selectCellAtRow:2 column:0];    // set JPEG image embed option
                }
                [self selectEmbedSettingForPathExtension:pathExtension];
            }
            else
            {
                NSBeep();
            }
        }
    }];
}

// ================================================================

- (IBAction)getClipboardButtonAction:(id)sender
{
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    NSArray *classArray = @[[NSImage class]];
    NSDictionary *options = @{};
 
    BOOL ok = [pasteboard canReadObjectForClasses:classArray options:options];
    if (ok)
    {
        NSArray * objectsToPaste = [pasteboard readObjectsForClasses:classArray options:options];
        NSImage * clipboardImage = objectsToPaste[0];

        NSArray * imageReps = clipboardImage.representations;

        NSBitmapImageRep * bits = imageReps[0];
        
        NSDictionary * propertiesDictionary = @{};
        NSData * pngImageData = [bits representationUsingType:NSBitmapImageFileTypePNG properties:propertiesDictionary];

        [self.imageReferenceOptionMatrix selectCellAtRow:2 column:0];    // for clipboard, set JPEG image embed option
        [self selectEmbedSettingForPathExtension:@""];
        
        [imageWebView.mainFrame loadData:pngImageData MIMEType:@"image/png" textEncodingName:nil baseURL:nil];

        //[self scalePreviewContentToFit];
        
        //[self updateDocumentImageDictionary];
    }
}

// ================================================================

- (IBAction)updateImageSettings:(id)sender
{
    [self updateDocumentImageDictionary];
}

// ================================================================

// role: the address of the image, or NULL to leave the attribute as it is
- (void)embedImage:(NSImage *)image outputFormat:(NSString *)outputFormat jpegCompressionNumber:(NSNumber *)jpegCompressionNumber
        role:(NSString *)role imageDictionary:(NSMutableDictionary *)newImageDictionary
{
    NSData * tiffData = image.TIFFRepresentation;
    if (tiffData == NULL)
    {
        NSBeep();   // for example because the image could not be loaded
        return;
    }

    NSString * embeddedDataString = [self xmlStringForEmbeddedImageData:tiffData outputFormat:outputFormat
            jpegCompressionNumber:jpegCompressionNumber];

    (self.macSVGPluginCallbacks).imageDictionary = self.imageDictionary;
    self.imageDictionary = newImageDictionary;

    NSMutableDictionary * values = [NSMutableDictionary dictionaryWithObject:embeddedDataString
            forKey:[self hrefNameOfElement:self.pluginTargetXMLElement]];
    values[@"xlink:role"] = role;
    [self setImageAttributes:values];
}

// ================================================================

- (IBAction)setXlinkHrefButtonAction:(id)sender
{
    NSXMLElement * targetElement = [self targetElement];
    if (targetElement == NULL)
    {
        NSBeep();
        return;
    }
    self.pluginTargetXMLElement = targetElement;

    NSString * pathExtension = @"";
    NSString * mimeType = @"image/jpeg";

    NSRange hrefHttpRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange hrefHttpsRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange hrefFileRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange roleHttpRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange roleHttpsRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange roleFileRange = NSMakeRange(NSNotFound, NSNotFound);
    //NSRange httpRange = NSMakeRange(NSNotFound, NSNotFound);
    //NSRange httpsRange = NSMakeRange(NSNotFound, NSNotFound);
    //NSRange fileRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange jpegDataRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange pngDataRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange textFieldHttpRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange textFieldHttpsRange = NSMakeRange(NSNotFound, NSNotFound);
    NSRange textFieldFileRange = NSMakeRange(NSNotFound, NSNotFound);

    CGFloat jpegCompressionDouble = jpegCompressionSlider.doubleValue;
    NSNumber * jpegCompressionNumber = [NSNumber numberWithDouble:jpegCompressionDouble];

    NSCell * imageReferenceOptionButton = self.imageReferenceOptionMatrix.selectedCell;
    NSString * imageReferenceOptionString = imageReferenceOptionButton.title;

    NSImage * previewImage = (self.macSVGPluginCallbacks).imageDictionary[@"previewImage"];

    // get the element's existing xlink:href value
    NSString * xlinkHrefAttributeString = NULL;
    NSString * hrefName = [self hrefNameOfElement:self.pluginTargetXMLElement];
    NSXMLNode * xlinkHrefAttributeNode = [self.pluginTargetXMLElement attributeForName:hrefName];
    if (xlinkHrefAttributeNode != NULL)
    {
        NSString * linkAttributeString = [xlinkHrefAttributeNode stringValue];

        hrefHttpRange = [linkAttributeString rangeOfString:@"http://"];
        hrefHttpsRange = [linkAttributeString rangeOfString:@"https://"];
        hrefFileRange = [linkAttributeString rangeOfString:@"file://"];

        if (hrefHttpRange.location == 0)
        {
            xlinkHrefAttributeString = linkAttributeString;
        }
        else if (hrefHttpsRange.location == 0)
        {
            xlinkHrefAttributeString = linkAttributeString;
        }
        else if (hrefFileRange.location == 0)
        {
            xlinkHrefAttributeString = linkAttributeString;
        }
    }

    // get the element's existing xlink:role value
    NSString * xlinkRoleAttributeString = NULL;
    NSXMLNode * xlinkRoleAttributeNode = [self.pluginTargetXMLElement attributeForName:@"xlink:role"];
    if (xlinkRoleAttributeNode != NULL)
    {
        NSString * linkAttributeString = [xlinkRoleAttributeNode stringValue];

        roleHttpRange = [linkAttributeString rangeOfString:@"http://"];
        roleHttpsRange = [linkAttributeString rangeOfString:@"https://"];
        roleFileRange = [linkAttributeString rangeOfString:@"file://"];

        if (roleHttpRange.location == 0)
        {
            xlinkRoleAttributeString = linkAttributeString;
        }
        else if (roleHttpsRange.location == 0)
        {
            xlinkRoleAttributeString = linkAttributeString;
        }
        else if (roleFileRange.location == 0)
        {
            xlinkRoleAttributeString = linkAttributeString;
        }
    }
    
    NSString * requestURL = @"";
    if (xlinkHrefAttributeString != NULL)
    {
        requestURL = xlinkHrefAttributeString;
    }
    else if (xlinkRoleAttributeString != NULL)
    {
        requestURL = xlinkRoleAttributeString;
    }
    
    NSString * imageURLTextFieldString = self.imageURLTextField.stringValue;
    BOOL textFieldHasURL = [imageURLTextFieldString hasPrefix:@"http://"] ||
            [imageURLTextFieldString hasPrefix:@"https://"] || [imageURLTextFieldString hasPrefix:@"file://"];
    BOOL linkOption = [imageReferenceOptionString isEqualToString:@"Link to Image"];

    if ((linkOption && ([imageURLTextFieldString length] > 0)) || textFieldHasURL)
    {
        requestURL = imageURLTextFieldString;
    }

    if ([requestURL length] > 0)
    {
        pathExtension = requestURL.pathExtension;
        
        if ([pathExtension isEqualToString:@"jpg"] == YES)
        {
            mimeType = @"image/jpeg";
        }
        else if ([pathExtension isEqualToString:@"jpeg"] == YES)
        {
            mimeType = @"image/jpeg";
        }
        else if ([pathExtension isEqualToString:@"png"] == YES)
        {
            mimeType = @"image/png";
        }
        else if ([pathExtension isEqualToString:@"svg"] == YES)
        {
            mimeType = @"image/svg+xml";
        }
    }
    else
    {
        if (xlinkHrefAttributeString != NULL)
        {
            jpegDataRange = [xlinkHrefAttributeString rangeOfString:@"data:image/jpeg;base64,"];
            pngDataRange = [xlinkHrefAttributeString rangeOfString:@"data:image/png;base64,"];
            
            if (pngDataRange.location == 0)
            {
                mimeType = @"image/png";
                pathExtension = @"pgn";
            }
            else if (jpegDataRange.location == 0)
            {
                mimeType = @"image/jpeg";
                pathExtension = @"jpg";
            }
        }
    }
    
    textFieldHttpRange = [xlinkHrefAttributeString rangeOfString:@"http://"];
    textFieldHttpsRange = [xlinkHrefAttributeString rangeOfString:@"https://"];
    textFieldFileRange = [xlinkHrefAttributeString rangeOfString:@"https://"];

    NSMutableDictionary * imageDictionary = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            requestURL, @"url",
            pathExtension, @"pathExtension",
            mimeType, @"MIMEType",
            imageReferenceOptionString, @"imageReferenceOption",
            jpegCompressionNumber, @"jpegCompressionNumber",
            previewImage, @"previewImage",
            nil];

    if ([imageReferenceOptionString isEqualToString:@"Link to Image"] == YES)
    {
        if (self.documentIsProtected && [NSURL URLWithString:imageURLTextFieldString].isFileURL == NO)
        {
            // the size of the image is only known after loading it
            NSAlert * alert = [[NSAlert alloc] init];
            alert.messageText = @"This image cannot be linked here";
            alert.informativeText = @"Other people can change this shared document, so macSVG does not load the image from the internet here. "
                    @"You can embed the image instead: open it from a file, or paste it.";
            [alert runModal];
        }
        else if ([pathExtension isEqualToString:@"svg"])
        {
            NSURL * svgURL = [NSURL URLWithString:imageURLTextFieldString];
            
            NSError * xmlStringError = NULL;
            NSString * aSVGXMLString = [[NSString alloc] initWithContentsOfURL:svgURL encoding:NSUTF8StringEncoding error:&xmlStringError];
            
            if (aSVGXMLString != NULL)
            {
                NSError * xmlError = NULL;
                NSXMLDocument * previewSVGXMLDocument = [[NSXMLDocument alloc] initWithXMLString:aSVGXMLString options:0 error:&xmlError];
                
                NSXMLElement * rootElement = [previewSVGXMLDocument rootElement];

                NSString * widthString = @"100";
                NSXMLNode * widthNode = [rootElement attributeForName:@"width"];
                if (widthNode != NULL)
                {
                    widthString = widthNode.stringValue;
                }

                NSString * heightString = @"100";
                NSXMLNode * heightNode = [rootElement attributeForName:@"height"];
                if (heightNode != NULL)
                {
                    heightString = heightNode.stringValue;
                }
                
                if ((widthNode == NULL) && (heightNode == NULL))
                {
                    NSXMLNode * viewBoxNode = [rootElement attributeForName:@"viewBox"];
                    if (viewBoxNode != NULL)
                    {
                        NSString * viewBoxString = viewBoxNode.stringValue;
                        
                        NSArray * viewBoxComponentsArray = [viewBoxString componentsSeparatedByString:@" "];
                        if ([viewBoxComponentsArray count] == 4)
                        {
                            widthString = [viewBoxComponentsArray objectAtIndex:2];
                            heightString = [viewBoxComponentsArray objectAtIndex:3];
                        }
                    }
                }
                
                (self.macSVGPluginCallbacks).imageDictionary = self.imageDictionary;
                self.imageDictionary = imageDictionary;

                [self getImageFromURLButtonAction:self];

                [self setImageAttributes:@{@"width": widthString, @"height": heightString,
                        hrefName: imageURLTextFieldString, @"xlink:role": imageURLTextFieldString}];
            }
        }
        else
        {
            NSURL * imageURL = [NSURL URLWithString:imageURLTextFieldString];
            NSImage * aImage = [[NSImage alloc] initWithContentsOfURL:imageURL];
            
            if (aImage != NULL)
            {
                CGFloat widthFloat = aImage.size.width;
                NSString * widthString = [NSString stringWithFormat:@"%fpx", widthFloat];

                CGFloat heightFloat = aImage.size.height;
                NSString * heightString = [NSString stringWithFormat:@"%fpx", heightFloat];
                
                (self.macSVGPluginCallbacks).imageDictionary = self.imageDictionary;
                self.imageDictionary = imageDictionary;

                [self getImageFromURLButtonAction:self];

                [self setImageAttributes:@{@"width": widthString, @"height": heightString,
                        hrefName: imageURLTextFieldString, @"xlink:role": imageURLTextFieldString}];
            }
        }
    }
    else if ([imageReferenceOptionString isEqualToString:@"Embed PNG"] == YES)
    {
        [self embedImage:previewImage outputFormat:@"png" jpegCompressionNumber:jpegCompressionNumber
                role:(textFieldHasURL ? imageURLTextFieldString : (xlinkRoleAttributeString ?: xlinkHrefAttributeString))
                imageDictionary:imageDictionary];
    }
    else if ([imageReferenceOptionString isEqualToString:@"Embed JPEG"] == YES)
    {
        [self embedImage:previewImage outputFormat:@"jpeg" jpegCompressionNumber:jpegCompressionNumber
                role:(textFieldHasURL ? imageURLTextFieldString : (xlinkRoleAttributeString ?: xlinkHrefAttributeString))
                imageDictionary:imageDictionary];
    }
}

@end


#pragma clang diagnostic pop
