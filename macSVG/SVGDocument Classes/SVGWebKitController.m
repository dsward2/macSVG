//
//  SVGWebKitController.m
//  macSVG
//
//  Created by Douglas Ward on 9/18/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "SVGWebKitController.h"
#import <JavaScriptCore/JavaScriptCore.h>
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "SVGWebView.h"
#import "SVGPathEditor.h"
#import "SVGPolylineEditor.h"
#import "SVGLineEditor.h"
#import "XMLOutlineController.h"
#import "AnimationTimelineView.h"
#import "DOMMouseEventsController.h"
#import "MacSVGAppDelegate.h"
#import "WebKitInterface.h"
#import "SafePage.h"
#import "ScriptNetworkPolicy.h"
#import "DOMSelectionControlsManager.h"
#import "HorizontalRulerView.h"
#import "VerticalRulerView.h"
#import "objc/message.h"
#import "DOMElement+Measurements.h"
#import "macSVG-Swift.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSString * const kJoinedPreferences = @"JoinedDocument";

@implementation SVGWebKitController

@synthesize javaScriptIsDisabled = _javaScriptIsDisabled;

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
	[[NSNotificationCenter defaultCenter] removeObserver:self];

    [self stopPeriodicTimer];
    
    self.svgWebView.downloadDelegate = NULL;
    self.svgWebView.frameLoadDelegate = NULL;
    self.svgWebView.policyDelegate = NULL;
    self.svgWebView.UIDelegate = NULL;
    self.svgWebView.resourceLoadDelegate = NULL;
}

/*
//==================================================================================
//	isSelectorExcludedFromWebScript
//==================================================================================

+ (BOOL)isSelectorExcludedFromWebScript:(SEL)aSelector 
{
    // required for WebView JavaScript-to-Cocoa communication
    if (aSelector == @selector(consoleLog:)) 
    {
        return NO;
    }
    
    return YES;
}

//==================================================================================
//	isKeyExcludedFromWebScript
//==================================================================================

+ (BOOL)isKeyExcludedFromWebScript:(const char *)name
{
    return NO;  // required for WebView JavaScript-to-Cocoa communication
}

//==================================================================================
//	setupJavascriptToCocoaCommunications
//==================================================================================
- (void)setupJavascriptToCocoaCommunications
{
    // For Javascript-to-Cocoa communications
    [[svgWebView windowScriptObject] setValue:self forKey:@"SVGWebKitController"];
}
//==================================================================================
//	logJSMessage
//==================================================================================

- (void)consoleLog:(NSString *)aMessage 
{
    // called from Javascript like this: 
    //      console.log("message");
    NSLog(@"Javascript console.log: %@", aMessage);
}
*/

//==================================================================================
//	init
//==================================================================================

- (instancetype)init
{
    self = [super init];
    if (self) 
    {
        // Initialization code here.
        self.periodicTimer = NULL;
        self.mainFrameIsLoading = NO;
        self.lastLoadFinishedTime = 0;
    }
    
    return self;
}

//==================================================================================
//	connectToObjects:
//==================================================================================

- (void)connectToObjects:(MacSVGDocumentObjects *)objects
{
    self.macSVGDocumentWindowController = objects.windowController;
    self.domSelectionControlsManager = objects.domSelectionControlsManager;
    self.svgXMLDOMSelectionManager = objects.svgXMLDOMSelectionManager;
    self.domMouseEventsController = objects.domMouseEventsController;
}

//==================================================================================
//	connectToPane:
//==================================================================================

- (void)connectToPane:(MacSVGCanvasPaneController *)pane
{
    SVGWebView * webView = (SVGWebView *)pane.webView;
    webView.svgWebKitController = self;
    webView.UIDelegate = self;
    webView.frameLoadDelegate = self;
    webView.policyDelegate = self;
    webView.resourceLoadDelegate = self;
    webView.downloadDelegate = self;
    self.svgWebView = webView;
    self.pictureLoader = [[MacSVGPictureLoader alloc] initWithWebView:webView];

    WebFrame * mainFrame = self.svgWebView.mainFrame;
    NSScrollView * webScrollView = [[[mainFrame frameView] documentView] enclosingScrollView];
    [[NSNotificationCenter defaultCenter] addObserver:self
            selector:@selector(webScrollViewDidScroll:)
            name:NSScrollViewDidLiveScrollNotification
            object:webScrollView];
    [[NSNotificationCenter defaultCenter] addObserver:self
            selector:@selector(webScrollViewDidScroll:)
            name:NSScrollViewDidEndLiveScrollNotification
            object:webScrollView];
    
    [self enableJavaScript];    // JavaScript is required for several functions like getBBox(), etc.
}

//==================================================================================
//	updateAnimationPausedState
//==================================================================================

- (void)updateAnimationPausedState
{
    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;

    // the timer calls this often, and asking the list for its length would walk the whole drawing
    DOMElement * svgElement = (DOMElement *)[[domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"] item:0];

    if (svgElement != NULL)
    {
        MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;

        [self storeAnimationPaused:[[macSVGAppDelegate webKitInterface] animationsPausedForSvgElement:svgElement]];
    }
}

- (void)storeAnimationPaused:(BOOL)paused
{
    MacSVGEditorState * editorState = self.macSVGDocumentWindowController.editorState;

    // the timer calls this 40 times a second, so tell SwiftUI only about changes
    if (editorState.animationPaused != paused)
    {
        editorState.animationPaused = paused;
    }
}

//==================================================================================
//	updateTimerInfo:
//==================================================================================

- (void)updateTimerInfo:(NSTimer *)theTimer 
{
    BOOL animationEnabled = self.macSVGDocumentWindowController.animationEnabled;

    if (animationEnabled != 0)
    {
        //[self updateAnimatedSelections];  // disabled 20161014
        
        [self.domSelectionControlsManager updateAnimatedLineSelections];
        
        DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
        
        DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
        
        if (svgElementsList.length > 0)
        {
            DOMNode * svgElementNode = [svgElementsList item:0];
            
            DOMElement * svgElement = (DOMElement *)svgElementNode;
            
            MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
            WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];

            BOOL animationPaused = [webKitInterface animationsPausedForSvgElement:svgElement];
            [self storeAnimationPaused:animationPaused];    // a script in the drawing can also pause it

            if (animationPaused == NO)
            {
                float currentTime = [webKitInterface getCurrentTimeForSvgElement:svgElement];

                [self pauseIfPassedBreakpointAtTime:currentTime svgElement:svgElement];

                // loop mode: at the export length, start again from zero (unless a breakpoint has just paused)
                double loopLength = self.macSVGDocumentWindowController.animationTimelineView.displayedExportSeconds;
                if (self.macSVGDocumentWindowController.loopsAtExportLength && loopLength > 0 && currentTime >= loopLength &&
                        [webKitInterface animationsPausedForSvgElement:svgElement] == NO)
                {
                    currentTime = 0.0f;
                    [svgElement callWebScriptMethod:@"setCurrentTime" withArguments:@[@0.0]];
                    [self controlPageClock:@"start" milliseconds:0 svgElement:svgElement];
                }
                
                NSString * currentTimeString = [[NSString alloc] initWithFormat:@"%.2f", currentTime];
                
                (self.currentTimeTextField).stringValue =
                        [self.macSVGDocumentWindowController.animationTimelineView timeDisplayStringForSeconds:currentTime];
                
                self.macSVGDocumentWindowController.currentTimeString = currentTimeString;
                
                [self.macSVGDocumentWindowController.animationTimelineView setPlayHeadPosition:currentTime];
            }
        }
        else
        {
            (self.currentTimeTextField).stringValue = @"N/A";
        }
    }
    else
    {
        [self updateAnimationPausedState];
        
        (self.currentTimeTextField).stringValue =
                [self.macSVGDocumentWindowController.animationTimelineView timeDisplayStringForSeconds:0.0f];
    }
}

// ================================================================

/*
- (void)updateAnimatedSelections
{
    NSUInteger currentToolMode = self.macSVGDocumentWindowController.currentToolMode;
    if (currentToolMode != toolModeCrosshairCursor)
    {
        [self.domSelectionControlsManager updateDOMSelectionRectsAndHandles];
    }
}
*/

//==================================================================================
//	startPeriodicTimer
//==================================================================================

-(void) startPeriodicTimer
{
    if (self.periodicTimer == NULL)
    {
        // the timer must not keep this object in memory after the window closes
        __weak SVGWebKitController * weakSelf = self;
        self.periodicTimer = [NSTimer scheduledTimerWithTimeInterval:0.025f repeats:YES block:^(NSTimer * timer)
        {
            [weakSelf updateTimerInfo:timer];
        }];
    }
}

//==================================================================================
//	stopPeriodicTimer
//==================================================================================

-(void) stopPeriodicTimer
{
	if (self.periodicTimer != NULL)
    {
        [self.periodicTimer invalidate];
        self.periodicTimer = NULL;
    }
}

//==================================================================================
//	pageClockControlScript
//==================================================================================

// Replaces the page's clocks (requestAnimationFrame, setTimeout, setInterval, Date, performance.now) with
// ones the pause, play and frame step buttons can hold and advance, and pauses CSS and Web Animations.
// It adds svg.macsvgControl(command, milliseconds), with the commands pause, resume, step and start.
static NSString * pageClockControlScript(void)
{
    return
    @"(function () {\n"
    @"  var svg = document.documentElement;\n"
    @"  if (!svg || window.__macsvgClock) { return; }\n"
    @"  window.__macsvgClock = true;\n"
    @"  var realNow = performance.now.bind(performance);\n"
    @"  var RealDate = window.Date;\n"
    @"  var epoch = RealDate.now();\n"
    @"  var realRAF = window.requestAnimationFrame ? window.requestAnimationFrame.bind(window) : null;\n"
    @"  var realSetTimeout = window.setTimeout.bind(window);\n"
    @"  var realSetInterval = window.setInterval.bind(window);\n"
    @"  var realClearTimeout = window.clearTimeout.bind(window);\n"
    @"  var realClearInterval = window.clearInterval.bind(window);\n"
    @"  var paused = false, pausedReal = 0, offset = 0;\n"
    @"  function vnow() { return (paused ? pausedReal : realNow()) - offset; }\n"
    @"  function rethrow(e) { realSetTimeout(function () { throw e; }, 0); }\n"
    @"  performance.now = vnow;\n"
    @"  function FakeDate() {\n"
    @"    var args = Array.prototype.slice.call(arguments);\n"
    @"    if (!(this instanceof FakeDate)) { return new RealDate(epoch + vnow()).toString(); }\n"
    @"    if (args.length === 0) { return new RealDate(epoch + vnow()); }\n"
    @"    return new (Function.prototype.bind.apply(RealDate, [null].concat(args)))();\n"
    @"  }\n"
    @"  FakeDate.prototype = RealDate.prototype;\n"
    @"  FakeDate.now = function () { return epoch + vnow(); };\n"
    @"  FakeDate.parse = RealDate.parse;\n"
    @"  FakeDate.UTC = RealDate.UTC;\n"
    @"  window.Date = FakeDate;\n"
    @"  var rafQueue = [], rafId = 0, pumping = false;\n"
    @"  function schedule() { if (!pumping && realRAF) { pumping = true; realRAF(pump); } }\n"
    @"  function runFrame() {\n"
    @"    var t = vnow(), q = rafQueue;\n"
    @"    rafQueue = [];\n"
    @"    for (var i = 0; i < q.length; i++) { try { q[i].cb(t); } catch (e) { rethrow(e); } }\n"
    @"  }\n"
    @"  function pump() {\n"
    @"    pumping = false;\n"
    @"    if (paused) { return; }\n"
    @"    runFrame();\n"
    @"    if (rafQueue.length) { schedule(); }\n"
    @"  }\n"
    @"  window.requestAnimationFrame = function (cb) { rafId++; rafQueue.push({ id: rafId, cb: cb }); schedule(); return rafId; };\n"
    @"  window.cancelAnimationFrame = function (id) { rafQueue = rafQueue.filter(function (r) { return r.id !== id; }); };\n"
    @"  var timers = {}, timerId = 1000000;\n"
    @"  function addTimer(fn, delay, repeat, args) {\n"
    @"    if (typeof fn !== 'function') { return repeat ? realSetInterval(fn, delay) : realSetTimeout(fn, delay); }\n"
    @"    timerId++;\n"
    @"    delay = Math.max(0, Number(delay) || 0);\n"
    @"    timers[timerId] = { fn: fn, args: args, interval: delay, repeat: repeat, due: vnow() + delay };\n"
    @"    return timerId;\n"
    @"  }\n"
    @"  function tickTimers() {\n"
    @"    var now = vnow();\n"
    @"    Object.keys(timers).forEach(function (id) {\n"
    @"      var t = timers[id];\n"
    @"      if (!t || t.due > now) { return; }\n"
    @"      if (t.repeat) { t.due = Math.max(t.due + Math.max(t.interval, 1), now); } else { delete timers[id]; }\n"
    @"      try { t.fn.apply(window, t.args); } catch (e) { rethrow(e); }\n"
    @"    });\n"
    @"  }\n"
    @"  window.setTimeout = function (fn, delay) { return addTimer(fn, delay, false, Array.prototype.slice.call(arguments, 2)); };\n"
    @"  window.setInterval = function (fn, delay) { return addTimer(fn, delay, true, Array.prototype.slice.call(arguments, 2)); };\n"
    @"  window.clearTimeout = window.clearInterval = function (id) {\n"
    @"    if (timers[id]) { delete timers[id]; } else { realClearTimeout(id); realClearInterval(id); }\n"
    @"  };\n"
    @"  realSetInterval(function () { if (!paused) { tickTimers(); } }, 4);\n"
    @"  var pausedAnimations = [];\n"
    @"  function animations() { try { return document.getAnimations ? document.getAnimations() : []; } catch (e) { return []; } }\n"
    @"  function control(cmd, arg) {\n"
    @"    if (cmd === 'pause') {\n"
    @"      if (!paused) {\n"
    @"        paused = true; pausedReal = realNow();\n"
    @"        pausedAnimations = animations().filter(function (a) { return a.playState === 'running'; });\n"
    @"        pausedAnimations.forEach(function (a) { a.pause(); });\n"
    @"      }\n"
    @"    } else if (cmd === 'resume') {\n"
    @"      if (paused) {\n"
    @"        offset += realNow() - pausedReal; paused = false;\n"
    @"        pausedAnimations.forEach(function (a) { try { a.play(); } catch (e) {} });\n"
    @"        pausedAnimations = [];\n"
    @"        schedule();\n"
    @"      }\n"
    @"    } else if (cmd === 'step') {\n"
    @"      control('pause');\n"
    @"      var dt = Number(arg) || 0;\n"
    @"      animations().forEach(function (a) { if (a.playState !== 'idle') { a.currentTime = Math.max(0, (a.currentTime || 0) + dt); } });\n"
    @"      if (dt > 0) { offset -= dt; runFrame(); tickTimers(); }\n"
    @"    } else if (cmd === 'start') {\n"
    @"      animations().forEach(function (a) { if (a.playState !== 'idle') { a.currentTime = 0; } });\n"
    @"    }\n"
    @"    return paused ? 1 : 0;\n"
    @"  }\n"
    @"  svg.macsvgControl = control;\n"
    @"})();\n";
}

//==================================================================================
//	nameInlineScriptsInDocument:
//==================================================================================

// The WebKit Inspector cannot show this drawing's own source: it is loaded from memory with no
// address, and the Inspector cannot display an SVG document as a page.  So while debugging is on,
// the copy sent to the web view (never the saved document) passes each inline script, with a
// sourceURL name, to a native function that runs it.  The Inspector then lists each script by name
// under Sources, with its text, its own line numbers (from 1) and working breakpoints.
// An eval would do the same, but would hide let, const and class names, and everything in a strict
// script, from the scripts after it.

static NSString * const kRunNamedScript = @"__macSVGRunNamedScript";

static JSValueRef runNamedScript(JSContextRef context, JSObjectRef function, JSObjectRef thisObject,
        size_t argumentCount, const JSValueRef arguments[], JSValueRef * exception)
{
    JSStringRef code = (argumentCount > 0) ? JSValueToStringCopy(context, arguments[0], exception) : NULL;
    if (code != NULL)
    {
        JSEvaluateScript(context, code, NULL, NULL, 1, exception);
        JSStringRelease(code);
    }
    return JSValueMakeUndefined(context);
}

// NO for data, such as JSON, for modules, and for types with parameters, which WebKit does not run
- (BOOL)isOrdinaryScript:(NSXMLElement *)scriptElement
{
    NSString * type = [scriptElement attributeForName:@"type"].stringValue.lowercaseString;
    type = [type stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return (type.length == 0) || [type hasSuffix:@"/javascript"] || [type hasSuffix:@"/ecmascript"]
            || [type hasSuffix:@"/x-javascript"] || [type hasSuffix:@"/x-ecmascript"];
}

- (NSString *)pageClockScript
{
    return self.pageClockPaused ?
            [pageClockControlScript() stringByAppendingString:@"\nwindow.setTimeout(function () { document.documentElement.macsvgControl('pause'); }, 80);\n"] :
            pageClockControlScript();
}

- (void)nameInlineScriptsInDocument:(NSXMLDocument *)tempDocument
{
    NSError * xmlError = NULL;
    NSArray * scriptElements = [tempDocument nodesForXPath:@"//*[local-name()='script']" error:&xmlError];
    if (scriptElements.count == 0)
    {
        return;     // no scripts: nothing for the pause control to manage
    }

    // The pause control runs before the drawing's own scripts, in the web view's copy only
    NSXMLElement * shimElement = [NSXMLElement elementWithName:@"script"];
    NSXMLNode * shimText = [[NSXMLNode alloc] initWithKind:NSXMLTextKind options:NSXMLNodeIsCDATA];
    shimText.stringValue = [self pageClockScript];
    [shimElement addChild:shimText];
    [tempDocument.rootElement insertChild:shimElement atIndex:0];

    // In a document of someone else, only the scripts as they are in the document can run
    if (self.debugNamesForScripts == NO || ((MacSVGDocument *)self.macSVGDocumentWindowController.document).isProtected)
    {
        return;
    }

    NSInteger scriptIndex = 0;
    for (NSXMLElement * scriptElement in scriptElements)
    {
        scriptIndex++;
        if (([scriptElement attributeForName:@"href"] != NULL) || ([scriptElement attributeForName:@"xlink:href"] != NULL)
                || ([scriptElement attributeForName:@"src"] != NULL) || ([self isOrdinaryScript:scriptElement] == NO))
        {
            continue;
        }
        NSString * code = scriptElement.stringValue;
        if (code.length == 0)
        {
            continue;
        }

        NSString * idValue = [[scriptElement attributeForName:@"id"] stringValue];
        NSString * name = (idValue.length > 0) ? idValue : [NSString stringWithFormat:@"script-%ld", (long)scriptIndex];
        NSMutableString * safeName = [NSMutableString string];
        for (NSUInteger i = 0; i < name.length; i++)
        {
            unichar c = [name characterAtIndex:i];
            BOOL keep = [[NSCharacterSet alphanumericCharacterSet] characterIsMember:c] || (c == '-') || (c == '_');
            [safeName appendFormat:@"%C", keep ? c : (unichar)'_'];
        }

        // the code as a JavaScript string literal (a JSON array holds it, then the brackets are removed)
        NSData * jsonData = [NSJSONSerialization dataWithJSONObject:@[code] options:0 error:&xmlError];
        if (jsonData == NULL)
        {
            continue;
        }
        NSString * jsonArray = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
        NSString * literal = [jsonArray substringWithRange:NSMakeRange(1, jsonArray.length - 2)];

        scriptElement.stringValue = [NSString stringWithFormat:
                @"%@(%@ + \"\\n//# sourceURL=macsvg-%@.js\");", kRunNamedScript, literal, safeName];
    }
}

//==================================================================================
//	updateNetworkPolicy
//==================================================================================

// Call before a load, which the policy then applies to
- (void)updateNetworkPolicy
{
    MacSVGDocument * macSVGDocument = (self.macSVGDocumentWindowController).document;
    ScriptNetworkPolicy * policy = [ScriptNetworkPolicy policyForDocument:macSVGDocument xmlDocument:macSVGDocument.svgXmlDocument];

    // show blocked requests with the script errors, in the Script Element Editor plug-in
    __weak SVGWebKitController * weakSelf = self;
    __weak ScriptNetworkPolicy * weakPolicy = policy;
    policy.blockedHandler = ^(NSString * request) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SVGWebKitController * controller = weakSelf;
            if (controller == nil || controller.networkPolicy != weakPolicy)
            {
                return;
            }
            NSString * message = [NSString stringWithFormat:@"macSVG blocked a network request that was not approved: %@", request];
            NSData * json = [NSJSONSerialization dataWithJSONObject:@[message] options:0 error:NULL];
            [controller.svgWebView stringByEvaluatingJavaScriptFromString:[NSString stringWithFormat:
                    @"if (window.__macSVGScriptErrors) { window.__macSVGScriptErrors.push({message: %@[0], line: 0}); }",
                    [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding]]];
        });
    };
    self.networkPolicy = policy;
}

//==================================================================================
//	dataForPageWithAnimation:topGroup:
//==================================================================================

// The page shows a copy of the document. What only belongs to this window, such as the zoom and the handles, is added
// to the copy, so that it is never in the document.
- (NSData *)dataForPageWithAnimation:(BOOL)animationEnabled topGroup:(NSXMLElement *)topGroupElement
{
    MacSVGDocument * macSVGDocument = (self.macSVGDocumentWindowController).document;
    NSXMLDocument * svgXmlDocument = macSVGDocument.svgXmlDocument;

    // the web view cannot read a namespace that is declared twice
    [macSVGDocument removeDuplicateNamespaceAttributesAtElement:[svgXmlDocument rootElement]];

    NSData * xmlData = svgXmlDocument.XMLData;
    NSError * xmlError = nil;
    // The page shows white space between two <tspan> elements
    NSXMLDocument * pageDocument = [MacSVGLongValueReader documentWithData:xmlData
            options:NSXMLNodePreserveWhitespace | macSVGDocument.xmlReadingOptions forOutline:NO error:&xmlError];
    NSXMLElement * rootElement = [pageDocument rootElement];
    if (rootElement == nil)
    {
        NSLog(@"dataForPageWithAnimation failed: %@", xmlError);
        return xmlData;
    }

    if (animationEnabled == NO)
    {
        [self removeXMLAnimationElements:rootElement];
    }

    NSXMLNode * styleAttribute = [NSXMLNode attributeWithName:@"style"
            stringValue:[self.svgWebView styleWithZoomForRootElement:rootElement]];
    [rootElement removeAttributeForName:@"style"];
    [rootElement addAttribute:styleAttribute];

    if (topGroupElement != nil)
    {
        [rootElement addChild:topGroupElement];
    }

    [self nameInlineScriptsInDocument:pageDocument];

    return pageDocument.XMLData;
}

//==================================================================================
//	loadPageWithAnimation:topGroup:
//==================================================================================

- (void)loadPageWithAnimation:(BOOL)animationEnabled topGroup:(NSXMLElement *)topGroupElement
{
    // Load even if an earlier load is still in progress: a remote image can make one slow. Skipping it left the canvas
    // without the animation elements.
    MacSVGDocument * macSVGDocument = (self.macSVGDocumentWindowController).document;

    NSString * mimeType = @"image/svg+xml";
    if ([macSVGDocument.lastComponentOfFileName.pathExtension isEqualToString:@"xhtml"] == YES)
    {
        mimeType = @"application/xhtml+xml";
    }

    NSData * xmlData = [self dataForPageWithAnimation:animationEnabled topGroup:topGroupElement];

    [self updateNetworkPolicy];
    [self rememberScrollPositionForReload];
    if (macSVGDocument.isProtected)
    {
        // The page needs JavaScript for macSVG's own calls. The setting that all other documents have may be off.
        if ([self.svgWebView.preferences.identifier isEqualToString:kJoinedPreferences] == NO)
        {
            WebPreferences * preferences = [[WebPreferences alloc] initWithIdentifier:kJoinedPreferences];
            preferences.autosaves = NO;
            preferences.javaScriptEnabled = YES;
            preferences.javaScriptCanOpenWindowsAutomatically = NO;
            preferences.plugInsEnabled = NO;
            self.svgWebView.preferences = preferences;
        }
        [macSVGDocument loadSafePage:xmlData MIMEType:mimeType inFrame:self.svgWebView.mainFrame
                ownScripts:@[[self pageClockScript]]];
        [macSVGDocument showSharingStatus];
    }
    else
    {
        [(self.svgWebView).mainFrame loadData:xmlData
                MIMEType:mimeType
                textEncodingName:@"UTF-8"
                baseURL:NULL];
    }

    [self.svgWebView setEditable:NO];
}

//==================================================================================
//	removeXMLAnimationElements:
//==================================================================================

- (void)removeXMLAnimationElements:(NSXMLElement *)aElement
{
    //NSLog(@"removeXMLAnimationElements");

    NSArray * childrenArray = aElement.children;
    
    for (NSXMLNode * childNode in childrenArray)
    {
        if (childNode.kind == NSXMLElementKind)
        {
            NSXMLElement * childElement = (id)childNode;
            
            BOOL isAnimationElement = NO;
            
            NSString * tagName = childElement.name;
            
            if ([tagName isEqualToString:@"animate"]) isAnimationElement = YES;
            if ([tagName isEqualToString:@"animateMotion"]) isAnimationElement = YES;
            if ([tagName isEqualToString:@"animateColor"]) isAnimationElement = YES;
            if ([tagName isEqualToString:@"animateTransform"]) isAnimationElement = YES;
            if ([tagName isEqualToString:@"set"]) isAnimationElement = YES;
            
            if (isAnimationElement == YES)
            {
                //[childElement detach];
                NSInteger childElementIndex = childElement.index;
                [aElement removeChildAtIndex:childElementIndex];
            }
            else
            {
                [self removeXMLAnimationElements:childElement]; // recursive call
            }
        }
    }
}

//==================================================================================
//	rememberScrollPositionForReload
//==================================================================================

// A reload scrolls the page back to the origin. Remember where the page is scrolled so the
// load-finished handler can put it back, unless a caller (such as zooming) already chose a
// scroll point for after the reload.

- (void)rememberScrollPositionForReload
{
    if (self.scrollToPointAfterMainFrameLoad == YES)
    {
        return;
    }
    
    NSScrollView * webScrollView = [[[(self.svgWebView).mainFrame frameView] documentView] enclosingScrollView];
    NSPoint origin = webScrollView.documentVisibleRect.origin;
    
    if ((origin.x > 0.0) || (origin.y > 0.0))
    {
        self.mainFrameScrollToPoint = origin;
        self.scrollToPointAfterMainFrameLoad = YES;
    }
}

//==================================================================================
//	reloadView
//==================================================================================

- (void)reloadView
{
    // the new page shows the same selection rects and handles
    NSXMLElement * macSVGTopGroupElement = [self copyDOMElementsToXML:@"_macsvg_top_group"];
    
    BOOL animationEnabled = self.macSVGDocumentWindowController.animationEnabled;

    if (animationEnabled != 0)
    {
        [self loadPageWithAnimation:YES topGroup:macSVGTopGroupElement];
    }
    else
    {
        DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
        DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
        if (svgElementsList.length > 0)
        {
            DOMNode * svgElementNode = [svgElementsList item:0];
            
            DOMElement * svgElement = (DOMElement *)svgElementNode;

            MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
            WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];

            if ([webKitInterface animationsPausedForSvgElement:svgElement] == NO)
            {
                [webKitInterface pauseAnimationsForSvgElement:svgElement];
            }
        }
        
        [self loadPageWithAnimation:NO topGroup:macSVGTopGroupElement];
        
        [self.macSVGDocumentWindowController.animationTimelineView setPlayHeadPosition:0.0];

        NSImage * buttonImage = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:NO];
        (self.macSVGDocumentWindowController.pausePlayAnimationButton).image = buttonImage;
    }
    
    [self.svgXMLDOMSelectionManager resyncDOMElementsInSelectedElementsArray];
    
    //[self.domSelectionControlsManager updateDOMSelectionRectsAndHandles];    // 20160716
    
    [self reloadRulerViews];

    [[NSNotificationCenter defaultCenter] postNotificationName:@"SVGWebViewReloaded" object:self];
}

//==================================================================================
//	reloadRulerViews
//==================================================================================

- (void)reloadRulerViews
{
    [self.macSVGDocumentWindowController.verticalRulerView createRulerWebView];
    [self.macSVGDocumentWindowController.horizontalRulerView createRulerWebView];
}

//==================================================================================
//	copyDOMParent:toXMLParent:
//==================================================================================

- (void)copyDOMParent:(DOMElement *)domParentElement
        toXMLParent:(NSXMLElement *)xmlParentElement
{
    //NSString * parentTagName = [domParentElement tagName];
    
    int domChildCount = domParentElement.childElementCount;
    
    for (unsigned int i = 0; i < domChildCount; i++)
    {
        DOMNode * domChildNode = [domParentElement.childNodes item:i];
        
        if (domChildNode.nodeType == DOM_ELEMENT_NODE)
        {
            DOMElement * domChildElement = (DOMElement *)domChildNode;
            
            NSString * domChildElementName = domChildElement.tagName;

            NSXMLElement * xmlChildElement = [[NSXMLElement alloc] initWithName:domChildElementName];

            DOMNamedNodeMap * domAttributes = domChildElement.attributes;
            NSInteger attCount = domAttributes.length;

            NSMutableDictionary * newAttributesDictionary = [[NSMutableDictionary alloc] init];
            
            for (unsigned int a = 0; a < attCount; a++) 
            {
                DOMNode * attributes = [domAttributes item:a];
                NSString * attributeName = attributes.nodeName;
                NSString * attributeValue = attributes.nodeValue;

                NSRange xmlnsRange = [attributeName rangeOfString:@"xmlns"];
                if (xmlnsRange.location != NSNotFound)
                {
                    NSLog(@"copyDOMParent:toXMLParent: - xmlns namespace found as attribute");
                }
                
                if (attributeName.length > 0)
                {
                    unichar firstChar = [attributeName characterAtIndex:0];
                    if (firstChar != '_')
                    {
                        newAttributesDictionary[attributeName] = attributeValue;
                    }
                }
            }

            [xmlChildElement setAttributesWithDictionary:newAttributesDictionary];
            
            [xmlParentElement addChild:xmlChildElement];
            
            if ([domChildElementName isEqualToString:@"g"] == YES)
            {
                [self copyDOMParent:domChildElement toXMLParent:xmlChildElement];
            }
        }
        else if (domChildNode.nodeType == DOM_ATTRIBUTE_NODE)
        {
            // handled above
        }
        else
        {
            // error, should not happen
        }
    }
}

//==================================================================================
//	copyDOMElementsToXML
//==================================================================================

-(NSXMLElement *) copyDOMElementsToXML:(NSString *)elementID
{
    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;

    DOMElement * domSelectedRectsGroup = [domDocument getElementById:elementID];
    
    NSXMLElement * xmlSelectedRectsGroup = NULL;

    if (domSelectedRectsGroup != NULL)
    {
        xmlSelectedRectsGroup = [[NSXMLElement alloc] initWithName:@"g"];

        DOMNamedNodeMap * domAttributes = domSelectedRectsGroup.attributes;
        NSInteger attCount = domAttributes.length;

        NSMutableDictionary * newAttributesDictionary = [[NSMutableDictionary alloc] init];
        
        for (unsigned int a = 0; a < attCount; a++) 
        {
            DOMNode * attributes = [domAttributes item:a];
            NSString * attributeName = attributes.nodeName;
            NSString * attributeValue = attributes.nodeValue;

            NSRange xmlnsRange = [attributeName rangeOfString:@"xmlns"];
            if (xmlnsRange.location != NSNotFound)
            {
                NSLog(@"copyDOMSelectionRectsToXML - xmlns namespace found as attribute");
            }
            
            if (attributeName.length > 0)
            {
                newAttributesDictionary[attributeName] = attributeValue;
            }
        }

        [xmlSelectedRectsGroup setAttributesWithDictionary:newAttributesDictionary];

        [self copyDOMParent:domSelectedRectsGroup
                toXMLParent:xmlSelectedRectsGroup]; // begin recursive deep copy
    }
    
    return xmlSelectedRectsGroup;
}

//==================================================================================
//	walkDOMNodeTree:level:
//==================================================================================

- (void)walkDOMNodeTree:(DOMNode *)parent level:(unsigned int)level
{
	DOMNodeList *nodeList = parent.childNodes;
	unsigned i, length = nodeList.length;
    
	for (i = 0; i < length; i++) 
    {
		DOMNode *node = [nodeList item:i];
        
		DOMNamedNodeMap *attributes = node.attributes;
		unsigned int a, attCount = attributes.length;
		NSMutableString *nodeInfo = [NSMutableString stringWithCapacity:0];
		NSString *nodeName = node.nodeName;
		NSString *nodeValue = node.nodeValue;
		[nodeInfo appendFormat:@"=========================\nnode[%i,%i]:\nname: %@\nvalue: %@\nattributes:\n", 
                level, i, nodeName, nodeValue];
                                
		for (a = 0; a < attCount; a++) 
        {
			DOMNode *att = [attributes item:a];
			NSString *attName = att.nodeName;
			NSString *attValue = att.nodeValue;
			[nodeInfo appendFormat:@"\tatt[%i] name: %@ value: %@\n", a, attName, attValue];
		}
        	
		NSLog(@"%@", nodeInfo);

		[self walkDOMNodeTree:node level:(level + 1)];   // recursive call
	}
}

//==================================================================================
//	logNode
//==================================================================================

-(void)logNode:(DOMNode *)aNode
{
    // Get node properties

    NSString * nodeName = aNode.nodeName;
    NSString * nodeValue = aNode.nodeValue;
    unsigned short nodeType = aNode.nodeType;
    DOMNode * parentNode = aNode.parentNode;
    DOMNodeList * childNodes = aNode.childNodes;
    DOMNode * firstChild = aNode.firstChild;
    DOMNode * lastChild = aNode.lastChild;
    DOMNode * previousSibling = aNode.previousSibling;
    DOMNode * nextSibling = aNode.nextSibling;
    DOMNamedNodeMap * attributes = aNode.attributes;
    DOMDocument * ownerDocument = aNode.ownerDocument;
    NSString * namespaceURI = aNode.namespaceURI;
    NSString * prefix = aNode.prefix;
    NSString * localName = aNode.localName;
    NSString * baseURI = aNode.baseURI;
    NSString * textContent = aNode.textContent;
    DOMElement * parentElement = aNode.parentElement;
    BOOL isContentEditable = aNode.isContentEditable;

    NSLog(@"logNodeProperties - DOMNode.nodeName=%@", nodeName);
    NSLog(@"logNodeProperties - DOMNode.nodeValue=%@", nodeValue);
    NSLog(@"logNodeProperties - DOMNode.nodeType=%hu", nodeType);
    
    #pragma unused(parentNode)
    #pragma unused(childNodes)
    #pragma unused(firstChild)
    #pragma unused(lastChild)
    #pragma unused(previousSibling)
    #pragma unused(nextSibling)
    #pragma unused(ownerDocument)
    #pragma unused(namespaceURI)
    #pragma unused(prefix)
    #pragma unused(localName)
    #pragma unused(baseURI)
    #pragma unused(textContent)
    #pragma unused(parentElement)
    #pragma unused(isContentEditable)
    
    // Get target node attributes
    int attributeCount = attributes.length;
    for (int i = 0; i < attributeCount; i++)
    {
        DOMNode * attributeItem = [attributes item:i];
        NSString * attributeName = attributeItem.nodeName;
        NSString * attributeValue = attributeItem.nodeValue;
        NSLog(@"logNodeProperties - attribute %@=%@", attributeName, attributeValue);
    }
}

//==================================================================================
//	logEvent
//==================================================================================

-(void)logEvent:(DOMEvent *)event
{
    // Get event properties
    NSString * type = event.type;
    DOMNode * target = event.target;
    DOMNode * currentTarget = event.currentTarget;
    unsigned short eventPhase = event.eventPhase;
    BOOL bubbles = event.bubbles;
    BOOL cancelable = event.cancelable;
    DOMTimeStamp timeStamp = event.timeStamp;
    DOMNode * srcElement = event.srcElement;

    #pragma unused(eventPhase)
    #pragma unused(bubbles)
    #pragma unused(cancelable)
    #pragma unused(timeStamp)
    #pragma unused(srcElement)
    #pragma unused(currentTarget)

    NSLog(@"logEvent - DOMEvent.type=%@, target=%@", type, target);
    
    // eventPhase values: DOM_CAPTURING_PHASE=1, DOM_AT_TARGET=2, DOM_BUBBLING_PHASE=3
    //NSLog(@"handleEvent - DOMEvent.eventPhase=%hu", eventPhase);
    
    //[self logNode:target];
}


//==================================================================================
//	updateLiveCoordinates
//==================================================================================

-(void) updateLiveCoordinates
{
    float xFloat = self.domMouseEventsController.currentMousePagePoint.x;
    float yFloat = self.domMouseEventsController.currentMousePagePoint.y;
    
    int originXInt = self.domMouseEventsController.clickMousePagePoint.x;
    int originYInt = self.domMouseEventsController.clickMousePagePoint.y;
    #pragma unused(originXInt)
    #pragma unused(originYInt)

    NSString * xString = [self allocFloatString:xFloat];
    NSString * yString = [self allocFloatString:yFloat];
    
    NSString * coordinatesString = [NSString stringWithFormat:@"x: %@ \ny: %@", xString, yString];
    
    (self.macSVGDocumentWindowController.liveCoordinatesTextField).stringValue = coordinatesString;
}

//==================================================================================
//	allocFloatString:
//==================================================================================

- (NSMutableString *)allocFloatString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    return aString;
}

//==================================================================================
//	handleEvent
//==================================================================================

-(void) handleEvent:(DOMEvent *)event
{
    // Our callback from WebKit
    
    if ([event.type isEqualToString:@"contextmenu"] == YES)
    {
        // remembered for the context menu, which is built after this event
        self.contextMenuTargetNode = (DOMNode *)event.target;
        return;
    }
    
    if (self.macSVGDocumentWindowController.currentToolMode == toolModePlugin)
    {
        /*
        NSString * eventType = event.type;
        if (([eventType isEqualToString:@"mousedown"] == YES) ||
                ([eventType isEqualToString:@"mousemove"] == YES) ||
                ([eventType isEqualToString:@"mouseup"] == YES))
        {
            DOMMouseEvent * mouseEvent = (DOMMouseEvent *)event;
            
            DOMNode * targetNode = event.target;
            DOMElement * targetElement = (DOMElement *)targetNode;
            
            NSLog(@"SVGWebKitController handleEvent - %@", targetElement.outerHTML);
            
            [self.domMouseEventsController setCurrentMousePointsWithDOMMouseEvent:mouseEvent transformTargetDOMElement:targetElement];
            
            //self.domMouseEventsController.previousMousePagePoint = self.domMouseEventsController.currentMousePagePoint;
            
            //float zoomFactor = self.svgWebView.zoomFactor;
            //self.domMouseEventsController.currentMousePagePoint = NSMakePoint(mouseEvent.pageX * (1.0f / zoomFactor), mouseEvent.pageY * (1.0f / zoomFactor));
            //[self updateLiveCoordinates];
        }
        */

        //[self.macSVGDocumentWindowController handlePluginEvent:event];
        
        [self.domMouseEventsController handlePluginEvent:event];
        
        [self updateLiveCoordinates];
    }
    else if ((self.macSVGDocumentWindowController.currentToolMode == toolModeMagnifier) ||
            (self.macSVGDocumentWindowController.currentToolMode == toolModeHand))
    {
        [self.domMouseEventsController handleViewToolEvent:event];
    }
    else if (self.macSVGDocumentWindowController.currentToolMode == toolModeFreehand)
    {
        [self.domMouseEventsController handleFreehandEvent:event];
    }
    else
    {
        NSString * eventType = event.type;

        DOMNode * targetNode = event.target;
        DOMElement * targetElement = (DOMElement *)targetNode;
        NSString * tagName = targetElement.tagName;
        #pragma unused(tagName)

        if ([eventType isEqualToString:@"dblclick"] == YES) // no longer used, check mouseUp instead
        {
            //[self.domMouseEventsController handleMouseDoubleClickEvent:event];
        }
        else if ([eventType isEqualToString:@"mousedown"] == YES)
        {
            [self.domMouseEventsController handleMouseDownEvent:event];
        }
        else if ([eventType isEqualToString:@"mousemove"] == YES)
        {
            [self.domMouseEventsController handleMouseMoveOrHoverEvent:event];
        }
        else if ([eventType isEqualToString:@"mouseup"] == YES)
        {
            //[self.domMouseEventsController handleMouseUpEvent:event];
            
            // check for a double-click ("dblclick") here by
            
            BOOL isDoubleClick = NO;
            DOMTimeStamp newTimeStamp = event.timeStamp;    // milliseconds
            
            if (self.lastMouseUpDOMTimeStamp > 0)
            {
                DOMTimeStamp mouseUpMSInterval = (newTimeStamp - self.lastMouseUpDOMTimeStamp);
                
                float mouseUpSeconds = mouseUpMSInterval / 1000.0f;
                
                NSTimeInterval doubleClickInterval = [NSEvent doubleClickInterval];
                
                if (mouseUpSeconds < (doubleClickInterval / 4.0f))
                {
                    isDoubleClick = YES;
                }
            }

            [self.domMouseEventsController handleMouseUpEvent:event];
            
            if (isDoubleClick == YES)
            {
                [self.domMouseEventsController handleMouseDoubleClickEvent:event];
            }
            
            self.lastMouseUpDOMTimeStamp = newTimeStamp;
        }
        else if ([eventType isEqualToString:@"focus"] == YES)
        {
            //NSLog(@"handleEvent focus");
        }
        else if ([eventType isEqualToString:@"blur"] == YES)
        {
            //NSLog(@"handleEvent blur");
        }
        else if ([eventType isEqualToString:@"keydown"] == YES)
        {
            //NSLog(@"handleEvent keydown");
        }
        else if ([eventType isEqualToString:@"keypress"] == YES)
        {
            //NSLog(@"handleEvent keypress");
        }
        else if ([eventType isEqualToString:@"keyup"] == YES)
        {
            //NSLog(@"handleEvent keyup");
        }

        [self.domMouseEventsController handlePluginEvent:event];

        [self updateLiveCoordinates];
        
        //[self logEvent:event];
    }
}

//==================================================================================
//	setEventHandlers
//==================================================================================

- (void)setEventHandlers 
{                
    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;

    [domDocument.documentElement addEventListener:@"mousedown" listener:(id)self useCapture:NO];
    [domDocument.documentElement addEventListener:@"mousemove" listener:(id)self useCapture:NO];
    [domDocument.documentElement addEventListener:@"mouseup" listener:(id)self useCapture:NO];
    // [domDocument.documentElement addEventListener:@"dblclick" listener:(id)self useCapture:NO];  // use mouseUp instead
    [domDocument.documentElement addEventListener:@"focus" listener:(id)self useCapture:NO];
    [domDocument.documentElement addEventListener:@"blur" listener:(id)self useCapture:NO];
    [domDocument.documentElement addEventListener:@"keydown" listener:(id)self useCapture:NO];
    [domDocument.documentElement addEventListener:@"keypress" listener:(id)self useCapture:NO];
    [domDocument.documentElement addEventListener:@"keyup" listener:(id)self useCapture:NO];
    [domDocument.documentElement addEventListener:@"contextmenu" listener:(id)self useCapture:NO];
}

//==================================================================================
//	logStackSymbols
//==================================================================================

- (void)logStackSymbols:(NSString *)messagePrefix
{
    NSArray * stackSymbols = [NSThread callStackSymbols];

    NSMutableArray * filteredStackSymbols = [NSMutableArray array];
    
    for (NSString * aStackString in stackSymbols)
    {
        NSMutableString * outputString = [NSMutableString stringWithString:aStackString];
        
        // 0   macSVG                        0x00000001000354ee -[SVGWebKitController logStackSymbols:] + 78,
        // 0....5...10...15...20...25...30...35...40...45...50...55...60
        NSRange deleteRange = NSMakeRange(4, 55);
        [outputString deleteCharactersInRange:deleteRange];
        
        [filteredStackSymbols addObject:outputString];
    }
    
    NSLog(@"%@\n%@", messagePrefix, filteredStackSymbols);
}

//==================================================================================
// webView:decidePolicyForNavigationAction:request:frame:decisionListener:
//==================================================================================

- (void)webView:(WebView *)webView decidePolicyForNavigationAction:(NSDictionary *)actionInformation request:(NSURLRequest *)request frame:(WebFrame *)frame decisionListener:(id < WebPolicyDecisionListener >)listener
{
/*
    Printing description of actionInformation:
    {
        WebActionModifierFlagsKey = 0;
        WebActionNavigationTypeKey = 5;
        WebActionOriginalURLKey = <The URL>;
    }

    typedef enum {
       WebNavigationTypeLinkClicked,
       WebNavigationTypeFormSubmitted,
       WebNavigationTypeBackForward,
       WebNavigationTypeReload,
       WebNavigationTypeFormResubmitted,
       WebNavigationTypeOther
    } WebNavigationType;
*/

    BOOL ignoreRequest = NO;

    BOOL usingMainThread = [NSThread currentThread].isMainThread;

    WebFrame * webMainFrame = (self.svgWebView).mainFrame;
    
    id webActionModifierFlags = actionInformation[WebActionModifierFlagsKey];
    id webActionNavigationType = actionInformation[WebActionNavigationTypeKey];
    id webActionOriginalURL = actionInformation[WebActionOriginalURLKey];
    id webActionElement = actionInformation[WebActionElementKey];
    id webActionButton = actionInformation[WebActionButtonKey];
        
    #pragma unused(webActionModifierFlags)
    #pragma unused(webActionNavigationType)
    #pragma unused(webActionOriginalURL)
    #pragma unused(webActionElement)
    #pragma unused(webActionButton)
    
    NSString * urlString = [webActionOriginalURL absoluteString];
    NSRange httpRange = [urlString rangeOfString:@"http"];
    if (httpRange.location == 0)
    {
        ignoreRequest = YES;
    }
    // a document of someone else stays on its own page
    if (((MacSVGDocument *)self.macSVGDocumentWindowController.document).isProtected
            && [@[SafePage.scheme, @"about"] containsObject:request.URL.scheme.lowercaseString ?: @""] == NO)
    {
        ignoreRequest = YES;
    }
        
    if (ignoreRequest == YES)
    {
        if (usingMainThread == YES)
        {
            [listener ignore];
        }
        else
        {
            NSObject * listenerObject = listener;
            [listenerObject performSelectorOnMainThread:@selector(ignore) withObject:NULL waitUntilDone:YES];
        }
    }
    else
    {
        if (frame == webMainFrame)
        {
        }
    
        if (usingMainThread == YES)
        {
            [listener use];
        }
        else
        {
            NSObject * listenerObject = listener;
            [listenerObject performSelectorOnMainThread:@selector(use) withObject:NULL waitUntilDone:YES];
        }
    }
}

//==================================================================================
//	webView:didStartProvisionalLoadForFrame:
//==================================================================================

- (void)webView:(WebView *)sender didStartProvisionalLoadForFrame:(WebFrame *)frame
{
    //[self logStackSymbols:@"webView:didStartProvisionalLoadForFrame:"];   // enable this line to diagnose double-update problems

    WebFrame * mainFrame = (self.svgWebView).mainFrame;
    if (frame == mainFrame)
    {
        if (self.mainFrameIsLoading == YES)
        {
            NSLog(@"SVGWebKitController - didStartProvisionalLoadForFrame - mainFrameIsLoading was already set YES");
        }
    
        self.mainFrameIsLoading = YES;
        self.lastLoadFinishedTime = 0;
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SVGWebViewMainFrameDidStartLoad" object:self];
    }
}

//==================================================================================
//	webView:didClearWindowObject:forFrame:
//==================================================================================

// Called before the page's scripts run.  Collects script errors in window.__macSVGScriptErrors,
// where the Script Element Editor plug-in reads them to show run-time errors.

- (void)webView:(WebView *)sender didClearWindowObject:(WebScriptObject *)windowObject forFrame:(WebFrame *)frame
{
    [self.networkPolicy removeFeaturesFromWindowObject:windowObject];

    if (frame != sender.mainFrame)
    {
        return;
    }

    if (self.debugNamesForScripts == YES)
    {
        JSContextRef context = frame.globalContext;
        JSStringRef name = JSStringCreateWithCFString((__bridge CFStringRef)kRunNamedScript);
        JSObjectSetProperty(context, JSContextGetGlobalObject(context), name,
                JSObjectMakeFunctionWithCallback(context, name, runNamedScript), kJSPropertyAttributeDontEnum, NULL);
        JSStringRelease(name);
    }

    NSString * script =
            @"(function(){"
            "window.__macSVGScriptErrors = [];"
            "window.addEventListener('error', function(e){"
            "  try {"
            "    var t = e.target;"
            "    var message;"
            "    if (t && t !== window && t.localName === 'script') {"
            "      message = 'Could not load ' + (t.getAttribute('href') || t.getAttribute('xlink:href') || 'a script');"
            "    } else {"
            "      message = e.message || String(e.error);"
            "    }"
            "    window.__macSVGScriptErrors.push({message: message, line: e.lineno || 0});"
            "  } catch (x) {}"
            "}, true);"
            "})();";

    [windowObject evaluateWebScript:script];
}

//==================================================================================
//	webView:didFinishLoadForFrame:
//==================================================================================

- (void)webView:(WebView *)sender didFinishLoadForFrame:(WebFrame *)frame 
{
    WebFrame * mainFrame = (self.svgWebView).mainFrame;
    if (frame == mainFrame)
    {
        self.mainFrameIsLoading = NO;
        self.lastLoadFinishedTime = time(NULL);
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SVGWebViewMainFrameDidFinishLoad" object:self];
    }
    
    // FIXME: TODO: this looks wrong for SVG, was probably intended for XHTML
    // Update - if needed, add style="overflow: hidden;" to the <svg> element to disable scroll bars
    /*
    bool val = NO; // this value is to enable/disable scrollbars
    id scrollbarResult = [[self.svgWebView windowScriptObject] evaluateWebScript:
            [NSString stringWithFormat:@"document.body.style.overflow='%@';",
            val?@"visible":@"hidden"]];  // call JavaScript function
    #pragma unused(scrollbarResult)
    */

    [self setEventHandlers];

	WebDataSource *dataSource = frame.dataSource;
	NSArray *subresources = dataSource.subresources;
    #pragma unused(subresources)
	DOMDocument *svgDomDocument = frame.DOMDocument;
    #pragma unused(svgDomDocument)
    
    [self.macSVGDocumentWindowController setWebViewCursor];

    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    DOMElement * svgElement = NULL;
	DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length > 0)
    {
        DOMNode * svgElementNode = [svgElementsList item:0];
        svgElement = (DOMElement *)svgElementNode;
    }
    
    [self startPeriodicTimer];
    
    if (frame == mainFrame)
    {
        if (svgElement != NULL)
        {
            NSXMLElement * selectedElement = [self.svgXMLDOMSelectionManager.selectedElementsManager firstXmlElement];
            if ([self hasPointsOfXMLElement:selectedElement])
            {
                [self updatePointHandlesOfXMLElement:selectedElement];      // the new page has none
            }
            else
            {
                [self refreshSelectionRectsAndHandles];
            }
        }

        if (self.scrollToPointAfterMainFrameLoad == YES)
        {
            NSScrollView * webScrollView = [[[mainFrame frameView] documentView] enclosingScrollView];
            
            [[webScrollView documentView] scrollPoint:self.mainFrameScrollToPoint];

            self.mainFrameScrollToPoint = NSZeroPoint;
            self.scrollToPointAfterMainFrameLoad = NO;
        }

        [self reloadRulerViews];
    }
}

//==================================================================================
//	webView:contextMenuItemsForElement:defaultMenuItems:
//==================================================================================

- (NSArray *)webView:(WebView *)sender contextMenuItemsForElement:(NSDictionary *)element defaultMenuItems:(NSArray *)defaultMenuItems
{
    // handle right-click in web view
    DOMNode * webElementDOMNode = element[@"WebElementDOMNode"];
    //WebFrame * webElementFrame = element[@"WebElementFrame"];
    //NSNumber * webElementIsContentEditableKey = element[@"WebElementIsContentEditableKey"];
    NSNumber * webElementIsInScrollBar = element[@"WebElementIsInScrollBar"];
    //NSNumber * webElementIsSelected = element[@"WebElementIsSelected"];
    //NSNumber * webElementLinkIsLive = element[@"WebElementLinkIsLive"];
    
    // the DOM event target is the same element that a left click would hit
    DOMNode * targetNode = self.contextMenuTargetNode;
    if (targetNode == NULL)
    {
        targetNode = webElementDOMNode;
    }
    self.contextMenuTargetNode = NULL;

    BOOL isInScrollBar = [webElementIsInScrollBar boolValue];

    if (isInScrollBar == NO)
    {
        [self selectElementForContextMenuNode:targetNode];
    }

    NSMutableArray * contextMenuItems = [self.macSVGDocumentWindowController contextMenuItemsForPlugin];
    
    if (contextMenuItems == NULL)
    {
        contextMenuItems = [NSMutableArray array];
    }
    
    if (isInScrollBar == NO)
    {
        NSArray * editingItems = [self.macSVGDocumentWindowController canvasContextMenuItems];
        
        if (contextMenuItems.count > 0)
        {
            [contextMenuItems addObject:[NSMenuItem separatorItem]];
        }
        [contextMenuItems addObjectsFromArray:editingItems];
        
        // references made by the clicked element and by the groups around it
        NSMutableArray * attributeNodes = [NSMutableArray array];
        for (NSXMLNode * aNode = [self xmlElementForContextMenuNode:targetNode]; aNode.kind == NSXMLElementKind; aNode = aNode.parent)
        {
            [attributeNodes addObjectsFromArray:((NSXMLElement *)aNode).attributes];
        }
        NSArray * referenceItems = [self.macSVGDocumentWindowController referenceMenuItemsForAttributes:attributeNodes];
        if (referenceItems.count > 0)
        {
            [contextMenuItems addObject:[NSMenuItem separatorItem]];
            [contextMenuItems addObjectsFromArray:referenceItems];
        }
        
        if (webElementDOMNode != NULL)
        {
            NSMutableArray * webKitItems = [NSMutableArray array];
            
            for (NSMenuItem * menuItem in defaultMenuItems)
            {
                if ([menuItem.title isEqualToString:@"Copy"])
                {
                    // WebKit's Copy is for highlighted text, not for elements
                    menuItem.title = @"Copy Selected Text";
                    [webKitItems addObject:menuItem];
                }
                else if ([menuItem.title isEqualToString:@"Inspect Element"])
                {
                    [webKitItems addObject:menuItem];
                }
            }
            
            if (webKitItems.count > 0)
            {
                [contextMenuItems addObject:[NSMenuItem separatorItem]];
                [contextMenuItems addObjectsFromArray:webKitItems];
            }
        }
    }
    
    return contextMenuItems;
}

//==================================================================================
//	xmlElementForContextMenuNode:
//==================================================================================

- (NSXMLElement *)xmlElementForContextMenuNode:(DOMNode *)domNode
{
    // returns NULL for the background, and for selection rectangles and handles
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    NSString * macsvgid = NULL;
    NSString * foreignObjectMacsvgid = NULL;

    for (DOMNode * aNode = domNode; aNode != NULL; aNode = aNode.parentNode)
    {
        if ([aNode isKindOfClass:[DOMElement class]] == NO)
        {
            continue;
        }

        DOMElement * aElement = (DOMElement *)aNode;

        if (([aElement getAttribute:@"_macsvg_master_Macsvgid"].length > 0) ||
                ([[aElement getAttribute:@"class"] hasPrefix:@"_macsvg_"] == YES) ||
                ([[aElement getAttribute:@"id"] hasPrefix:@"_macsvg_"] == YES))
        {
            return NULL;
        }

        if (macsvgid.length == 0)
        {
            macsvgid = [aElement getAttribute:@"macsvgid"];
        }

        if ([aElement.tagName isEqualToString:@"foreignObject"] == YES)
        {
            foreignObjectMacsvgid = [aElement getAttribute:@"macsvgid"];
        }
    }

    if (foreignObjectMacsvgid.length > 0)
    {
        macsvgid = foreignObjectMacsvgid;   // HTML content selects its foreignObject
    }

    if (macsvgid.length == 0)
    {
        return NULL;
    }

    NSXMLElement * xmlElement = [macSVGDocument xmlElementForMacsvgid:macsvgid];

    if (xmlElement == [macSVGDocument.svgXmlDocument rootElement])
    {
        return NULL;
    }

    return xmlElement;
}

//==================================================================================
//	selectElementForContextMenuNode:
//==================================================================================

- (void)selectElementForContextMenuNode:(DOMNode *)domNode
{
    // a right click on an element that is not selected selects it
    if ((self.macSVGDocumentWindowController.currentToolMode == toolModePlugin) ||
            (self.macSVGDocumentWindowController.creatingNewElement == YES))
    {
        return;     // don't disturb a plug-in editor or an unfinished drawing
    }

    NSXMLElement * xmlElement = [self xmlElementForContextMenuNode:domNode];

    if (xmlElement == NULL)
    {
        return;
    }

    NSArray * selectedElementsArray =
            [self.svgXMLDOMSelectionManager.selectedElementsManager selectedElementsArray];

    for (NSXMLNode * aNode = xmlElement; aNode != NULL; aNode = aNode.parent)
    {
        for (NSDictionary * elementDictionary in selectedElementsArray)
        {
            if (elementDictionary[@"xmlElement"] == aNode)
            {
                return;     // the element, or a group containing it, is already selected
            }
        }
    }

    [self.svgXMLDOMSelectionManager selectXMLElement:xmlElement];
}

//==================================================================================
//	setScrollToPoint:
//==================================================================================

- (void)setScrollToPoint:(NSPoint)scrollToPoint
{
    // this method will trigger scrolling to the specified point after the mainFrame load is completed
    NSPoint newScrollToPoint = NSZeroPoint;
    
    float zoomFactor = self.svgWebView.zoomFactor;

    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];

    WebFrame * mainFrame = (self.svgWebView).mainFrame;
    DOMDocument * domDocument = mainFrame.DOMDocument;
    DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length > 0)
    {
        DOMNode * domSvgElementNode = [svgElementsList item:0];
        DOMElement * svgElement = (DOMElement *)domSvgElementNode;
        NSRect svgElementRect = [webKitInterface bBoxForDOMElement:svgElement];
        
        svgElementRect.size.width *= zoomFactor;
        svgElementRect.size.height *= zoomFactor;
        
        NSRect webViewFrame = self.svgWebView.frame;
        
        if (svgElementRect.size.width > webViewFrame.size.width)
        {
            if (svgElementRect.size.height > webViewFrame.size.height)
            {
                newScrollToPoint = scrollToPoint;
            }
        }
    }

    self.mainFrameScrollToPoint = newScrollToPoint;
    self.scrollToPointAfterMainFrameLoad = YES;
}

//==================================================================================
//	webScrollViewDidScroll
//==================================================================================

- (void)webScrollViewDidScroll:(NSNotification *)notification
{
    //[self reloadRulerViews];
    
    NSScrollView * scrollView = notification.object;
    
    BOOL horizontalScrollerKnobHit = NO;
    if (scrollView.hasHorizontalScroller == YES)
    {
        NSScroller * horizontalScroller = scrollView.horizontalScroller;
        NSScrollerPart hitPart = horizontalScroller.hitPart;
        horizontalScrollerKnobHit = (hitPart == NSScrollerKnob);
    }
    
    BOOL verticalScrollerKnobHit = NO;
    if (scrollView.hasVerticalScroller == YES)
    {
        NSScroller * verticalScroller = scrollView.verticalScroller;
        NSScrollerPart hitPart = verticalScroller.hitPart;
        verticalScrollerKnobHit = (hitPart == NSScrollerKnob);
    }
    
    if (horizontalScrollerKnobHit == YES)
    {
        [self.macSVGDocumentWindowController.horizontalRulerView createRulerWebView];
    }
    else if (verticalScrollerKnobHit == YES)
    {
        [self.macSVGDocumentWindowController.verticalRulerView createRulerWebView];
    }
    else
    {
        [self.macSVGDocumentWindowController.verticalRulerView createRulerWebView];
        [self.macSVGDocumentWindowController.horizontalRulerView createRulerWebView];
    }
}

//==================================================================================
//	refreshSelectionRectsAndHandles
//==================================================================================

- (void)refreshSelectionRectsAndHandles
{
    [self.domSelectionControlsManager makeDOMSelectionRects];
    
    DOMElement * firstDOMElement = [self.svgXMLDOMSelectionManager.selectedElementsManager firstDomElement];
    
    [self.domSelectionControlsManager makeDOMSelectionHandles:firstDOMElement];
}


//==================================================================================
//	webView:didFailLoadWithError:forFrame:
//==================================================================================

- (void)webView:(WebView *)sender didFailLoadWithError:(NSError *)error forFrame:(WebFrame *)frame
{
    //NSLog(@"webView didFailLoadWithError:%@", error);
    WebFrame * mainFrame = (self.svgWebView).mainFrame;
    if (frame == mainFrame)
    {
        if (self.mainFrameIsLoading == NO)
        {
            NSLog(@"SVGWebKitController - didStartProvisionalLoadForFrame - mainFrameIsLoading was already set NO");
        }

        self.mainFrameIsLoading = NO;
        self.lastLoadFinishedTime = 0;
    }
}


//==================================================================================
//	willCloseSVGWebView
//==================================================================================

- (void)willCloseSVGWebView 
{
    // The drawing can still be loading, and this object can outlive its window for a moment.
    // A closed web view stops loading, runs no more scripts and sends no more messages.
    [self stopPeriodicTimer];
    [self.svgWebView close];
}

//==================================================================================
//	restartAnimationButtonClicked:
//==================================================================================

- (IBAction)restartAnimationButtonClicked:(id)sender
{
    self.pageClockPaused = NO;
    (self.macSVGDocumentWindowController.pausePlayAnimationButton).image = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:YES];
    [self reloadView];
}

//==================================================================================
//	pausePlayAnimationButtonClicked:
//==================================================================================

// Pauses the animation, exactly at the time, when it has just run past a breakpoint marked on the timeline.
// Jumps (a restart, or dragging the playhead) are not breakpoint hits.
- (void)pauseIfPassedBreakpointAtTime:(double)currentTime svgElement:(DOMElement *)svgElement
{
    double lastTime = self.lastBreakpointCheckTime;
    self.lastBreakpointCheckTime = currentTime;
    if ((currentTime < lastTime) || (currentTime - lastTime > 0.5))
    {
        return;
    }

    MacSVGDocumentWindowController * windowController = self.macSVGDocumentWindowController;
    for (NSNumber * number in [windowController.animationTimelineView.breakpoints copy])
    {
        double breakpointTime = number.doubleValue;
        if ((lastTime < breakpointTime) && (breakpointTime <= currentTime))
        {
            [self pausePlayAnimationButtonClicked:nil];

            NSArray * arguments = @[[NSNumber numberWithDouble:breakpointTime]];
            [svgElement callWebScriptMethod:@"setCurrentTime" withArguments:arguments];
            [svgElement callWebScriptMethod:@"forceRedraw" withArguments:NULL];

            (self.currentTimeTextField).stringValue =
                    [windowController.animationTimelineView timeDisplayStringForSeconds:breakpointTime];
            windowController.currentTimeString = [NSString stringWithFormat:@"%.2f", breakpointTime];
            [windowController.animationTimelineView setPlayHeadPosition:breakpointTime];
            self.lastBreakpointCheckTime = breakpointTime;
            return;
        }
    }
}

- (void)controlPageClock:(NSString *)command milliseconds:(double)milliseconds svgElement:(DOMElement *)svgElement
{
    if ([command isEqualToString:@"pause"] || [command isEqualToString:@"step"]) { self.pageClockPaused = YES; }
    if ([command isEqualToString:@"resume"]) { self.pageClockPaused = NO; }
    @try
    {
        [svgElement callWebScriptMethod:@"macsvgControl" withArguments:@[command, [NSNumber numberWithDouble:milliseconds]]];
    }
    @catch (NSException * exception)
    {
        // the drawing has no scripts, so no pause control was added
    }
}

- (void)stepAnimationByFrames:(NSInteger)frames framesPerSecond:(NSInteger)framesPerSecond toStart:(BOOL)toStart
{
    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];

    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length == 0)
    {
        return;
    }
    DOMElement * svgElement = (DOMElement *)[svgElementsList item:0];

    // stepping works on a paused animation, so pause it first, the same way the pause button does
    if ([webKitInterface animationsPausedForSvgElement:svgElement] == NO)
    {
        [self pausePlayAnimationButtonClicked:nil];

        domDocument = (self.svgWebView).mainFrame.DOMDocument;   // the view may have been reloaded
        svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
        if (svgElementsList.length == 0)
        {
            return;
        }
        svgElement = (DOMElement *)[svgElementsList item:0];
    }

    double fps = MAX(1, framesPerSecond);
    double newTime = 0.0;
    if (toStart == NO)
    {
        double currentTime = [webKitInterface getCurrentTimeForSvgElement:svgElement];
        double frameNumber = currentTime * fps;
        if (frames > 0)
        {
            frameNumber = floor(frameNumber + 0.0001) + frames;      // the next frame after the current time
        }
        else
        {
            frameNumber = ceil(frameNumber - 0.0001) + frames;       // the previous frame before it
        }
        newTime = MAX(0.0, frameNumber / fps);
    }

    NSArray * arguments = @[[NSNumber numberWithDouble:newTime]];
    [svgElement callWebScriptMethod:@"setCurrentTime" withArguments:arguments];
    [svgElement callWebScriptMethod:@"forceRedraw" withArguments:NULL];
    if (toStart)
    {
        [self controlPageClock:@"start" milliseconds:0 svgElement:svgElement];
    }
    else
    {
        [self controlPageClock:@"step" milliseconds:(frames * 1000.0 / fps) svgElement:svgElement];
    }

    MacSVGDocumentWindowController * windowController = self.macSVGDocumentWindowController;
    (self.currentTimeTextField).stringValue = [windowController.animationTimelineView timeDisplayStringForSeconds:newTime];
    windowController.currentTimeString = [NSString stringWithFormat:@"%.2f", newTime];
    [windowController.animationTimelineView setPlayHeadPosition:newTime];
}

- (void)showAnimationTime:(float)seconds
{
    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length == 0)
    {
        return;
    }
    DOMElement * svgElement = (DOMElement *)[svgElementsList item:0];

    [svgElement callWebScriptMethod:@"setCurrentTime" withArguments:@[@(seconds)]];
    [svgElement callWebScriptMethod:@"forceRedraw" withArguments:NULL];

    MacSVGDocumentWindowController * windowController = self.macSVGDocumentWindowController;
    (self.currentTimeTextField).stringValue = [windowController.animationTimelineView timeDisplayStringForSeconds:seconds];
    windowController.currentTimeString = [NSString stringWithFormat:@"%.2f", seconds];
    [windowController.animationTimelineView setPlayHeadPosition:seconds];
}

- (void)seekAnimationToTime:(double)seconds
{
    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];

    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length == 0)
    {
        return;
    }
    DOMElement * svgElement = (DOMElement *)[svgElementsList item:0];

    // stepping works on a paused animation, so pause it first, the same way the pause button does
    if ([webKitInterface animationsPausedForSvgElement:svgElement] == NO)
    {
        [self pausePlayAnimationButtonClicked:nil];

        domDocument = (self.svgWebView).mainFrame.DOMDocument;   // the view may have been reloaded
        svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
        if (svgElementsList.length == 0)
        {
            return;
        }
        svgElement = (DOMElement *)[svgElementsList item:0];
    }

    double newTime = MAX(0.0, seconds);
    double currentTime = [webKitInterface getCurrentTimeForSvgElement:svgElement];
    [svgElement callWebScriptMethod:@"setCurrentTime" withArguments:@[@(newTime)]];
    [svgElement callWebScriptMethod:@"forceRedraw" withArguments:NULL];
    [self controlPageClock:@"step" milliseconds:((newTime - currentTime) * 1000.0) svgElement:svgElement];

    MacSVGDocumentWindowController * windowController = self.macSVGDocumentWindowController;
    (self.currentTimeTextField).stringValue = [windowController.animationTimelineView timeDisplayStringForSeconds:newTime];
    windowController.currentTimeString = [NSString stringWithFormat:@"%.2f", newTime];
    [windowController.animationTimelineView setPlayHeadPosition:newTime];
}

- (IBAction)pausePlayAnimationButtonClicked:(id)sender
{
    BOOL animationWasEnabled = self.macSVGDocumentWindowController.animationEnabled;
    
    self.macSVGDocumentWindowController.animationEnabled = YES;

    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
	DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    if (svgElementsList.length > 0)
    {
        MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
        WebKitInterface * webKitInterface = [macSVGAppDelegate webKitInterface];

        DOMNode * svgElementNode = [svgElementsList item:0];
        
        DOMElement * svgElement = (DOMElement *)svgElementNode;

        if ([webKitInterface animationsPausedForSvgElement:svgElement] == YES)
        {
            // play animations
            [webKitInterface unpauseAnimationsForSvgElement:svgElement];
            [self controlPageClock:@"resume" milliseconds:0 svgElement:svgElement];
            [self updateAnimationPausedState];
            
            NSImage * buttonImage = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:YES];
            (self.macSVGDocumentWindowController.pausePlayAnimationButton).image = buttonImage;
        }
        else
        {
            // pause animations
            [webKitInterface pauseAnimationsForSvgElement:svgElement];
            [self controlPageClock:@"pause" milliseconds:0 svgElement:svgElement];
            [self updateAnimationPausedState];
            
            NSImage * buttonImage = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:NO];
            (self.macSVGDocumentWindowController.pausePlayAnimationButton).image = buttonImage;
            
            if (animationWasEnabled == NO)
            {
                [self.macSVGDocumentWindowController reloadAllViews];
            }
        }
    }
}

// ================================================================

-(id)findDomElementForMacsvgid:(NSString *)macsvgid inElement:(DOMElement *)currentElement;
{
    id result = NULL;

    if (currentElement.nodeType == DOM_ELEMENT_NODE)
    {
        NSString * MacsvgidAttribute = [currentElement getAttribute:@"macsvgid"];
        
        if ([macsvgid isEqualToString:MacsvgidAttribute] == YES)
        {
            result = currentElement;
        }
        else
        {
            DOMNodeList * domNodeList = currentElement.childNodes;
            
            int domNodeListCount = domNodeList.length;
            
            for (int i = 0; i < domNodeListCount; i++)
            {
                // recursive call to check child nodes
                DOMNode *  aNode = [domNodeList item:i];
                
                result = [self findDomElementForMacsvgid:macsvgid inElement:(id)aNode];
                if (result != NULL)
                {
                    break;
                }
            }
        }
    }
    
    return result;
}

// ================================================================

- (DOMElement *)domElementForMacsvgid:(NSString *)macsvgid
{
    id result = NULL;
    
    /*
    DOMDocument * domDocument = [[self.svgWebView mainFrame] DOMDocument];
	DOMNodeList * svgElementsList = [domDocument getElementsByTagNameNS:svgNamespace localName:@"svg"];
    
    if (svgElementsList.length > 0)
    {
        DOMNode * svgElementNode = [svgElementsList item:0];
        DOMElement * svgElement = (DOMElement *)svgElementNode;
    
        result = [self findDomElementForMacsvgid:macsvgid inElement:svgElement];
    }
    */

    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    DOMElement * svgElement = domDocument.documentElement;
    
    NSString * originalElementName = svgElement.tagName;

    result = [self findDomElementForMacsvgid:macsvgid inElement:svgElement];

    if (result == NULL)
    {
        if ([originalElementName isEqualToString:@"html"] == YES)
        {
            svgElement = [self findSVGElementInHTMLElement:svgElement];
            result = [self findDomElementForMacsvgid:macsvgid inElement:svgElement];
        }
    }
   
    return result;
}

/*  from svg.js - https://github.com/svgdotjs/svg.js/
    // Extract individual transformations
    extract: function() {
      // find delta transform points
      var px    = deltaTransformPoint(this, 0, 1)
        , py    = deltaTransformPoint(this, 1, 0)
        , skewX = 180 / Math.PI * Math.atan2(px.y, px.x) - 90

      return {
        // translation
        x:        this.e
      , y:        this.f
      , transformedX:(this.e * Math.cos(skewX * Math.PI / 180) + this.f * Math.sin(skewX * Math.PI / 180)) / Math.sqrt(this.a * this.a + this.b * this.b)
      , transformedY:(this.f * Math.cos(skewX * Math.PI / 180) + this.e * Math.sin(-skewX * Math.PI / 180)) / Math.sqrt(this.c * this.c + this.d * this.d)
        // skew
      , skewX:    -skewX
      , skewY:    180 / Math.PI * Math.atan2(py.y, py.x)
        // scale
      , scaleX:   Math.sqrt(this.a * this.a + this.b * this.b)
      , scaleY:   Math.sqrt(this.c * this.c + this.d * this.d)
        // rotation
      , rotation: skewX
      , a: this.a
      , b: this.b
      , c: this.c
      , d: this.d
      , e: this.e
      , f: this.f
      , matrix: new SVG.Matrix(this)
      }
    }
*/

//==================================================================================
//	scaleForDOMElementHandles:
//==================================================================================

- (NSPoint) scaleForDOMElementHandles:(DOMElement *)domElement
{
    // decompose the CTM to extract scale values
    CGPoint scalePoint = CGPointMake(1, 1);
    CGAffineTransform ctm;

    if ([domElement getMacSVGCTM:&ctm] == YES)
    {
        CGFloat scaleX = hypot(ctm.a, ctm.b);
        CGFloat scaleY = hypot(ctm.c, ctm.d);
        
        // an element that is scaled to nothing has no handle size that would look right
        if (scaleX > 1e-9)
        {
            scalePoint.x = 1.0f / scaleX;
        }
        if (scaleY > 1e-9)
        {
            scalePoint.y = 1.0f / scaleY;
        }
    }

    return scalePoint;
}

//==================================================================================
//	boundsOfSelectedElements
//==================================================================================

- (CGRect)boundsOfSelectedElements
{
    MacSVGAppDelegate * macSVGAppDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    CGRect bounds = CGRectNull;

    for (NSDictionary * elementDictionary in self.svgXMLDOMSelectionManager.selectedElementsManager.selectedElementsArray)
    {
        bounds = CGRectUnion(bounds, [macSVGAppDelegate.webKitInterface bBoxForDOMElement:elementDictionary[@"domElement"]]);
    }

    return bounds;
}

//==================================================================================
//	maxScaleForDOMElementHandles:
//==================================================================================

- (float) maxScaleForDOMElementHandles:(DOMElement *)domElement
{
    NSPoint scalePoint = [self scaleForDOMElementHandles:domElement];

    float largerScale = scalePoint.x;
    if (scalePoint.y > scalePoint.x)
    {
        largerScale = scalePoint.y;
    }
    
    return largerScale;
}

/*
function deltaTransformPoint(matrix, x, y) {
  return {
    x: x * matrix.a + y * matrix.c + 0
  , y: x * matrix.b + y * matrix.d + 0
  }
}
*/

//==================================================================================
//	deltaTransformPointWithMatrix:x:y:
//==================================================================================

- (NSPoint)deltaTransformPointWithMatrix:(CGAffineTransform)ctm x:(float)x y:(float)y
{
    NSPoint resultPoint = NSZeroPoint;

    resultPoint.x = (x * ctm.a) + (y * ctm.c);
    resultPoint.y = (x * ctm.b) + (y * ctm.d);
    
    return resultPoint;
}

//==================================================================================
//	skewForDOMElement:
//==================================================================================

- (NSPoint) skewForDOMElement:(DOMElement *)domElement
{
    NSPoint skewPoint = NSZeroPoint;
    CGAffineTransform ctm;

    if ([domElement getMacSVGCTM:&ctm] == YES)
    {
        CGPoint px = [self deltaTransformPointWithMatrix:ctm x:0 y:1];
        CGPoint py = [self deltaTransformPointWithMatrix:ctm x:1 y:0];
        
        skewPoint.x = 180.0f / M_PI * atan2(px.y, px.x) - 90;
        skewPoint.y = 180.0f / M_PI * atan2(py.y, py.x);
    }

    return skewPoint;
}

//==================================================================================
//	findSVGElementInElement:
//==================================================================================

- (DOMElement *) findSVGElementInHTMLElement:(DOMElement *)htmlElement
{
    // for finding svg element embedded in html
    DOMElement * svgElement = [htmlElement callWebScriptMethod:@"getSVGDocument" withArguments:NULL];
    
    return svgElement;
}

// ================================================================

- (BOOL)isLoadingPage
{
    return self.mainFrameIsLoading || (self.svgWebView.mainFrame.provisionalDataSource != nil);
}

// ================================================================

- (BOOL)showElementsOfEditCommands:(MacSVGEditCommandList *)commands
{
    MacSVGDocument * macSVGDocument = (self.macSVGDocumentWindowController).document;
    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;
    
    // A page that is still loading can have the document as it was before
    if (self.isLoadingPage || domDocument == nil
            || [MacSVGCanvasStructure showCommands:commands ofXMLDocument:macSVGDocument.svgXmlDocument inPage:domDocument
                    withAnimations:self.macSVGDocumentWindowController.animationEnabled] == NO)
    {
        return NO;
    }
    
    NSDictionary<NSString *, NSSet<NSString *> *> * attributes = commands.attributesInPage;
    if (attributes.count > 0 && [self showAttributes:attributes
            ofXMLElements:[macSVGDocument.svgXmlDocument elementsWithMacsvgids:[NSSet setWithArray:attributes.allKeys]]] == NO)
    {
        return NO;
    }
    
    // The path editor looks for its element again, like after reloadView
    [[NSNotificationCenter defaultCenter] postNotificationName:@"SVGWebViewReloaded" object:self];
    return YES;
}

// ================================================================

- (BOOL)showAttributes:(NSDictionary<NSString *, NSSet<NSString *> *> *)attributeNames
        ofXMLElements:(NSDictionary<NSString *, NSXMLElement *> *)elements
{
    // A load that has just begun has the document as it was before
    if (self.svgWebView.mainFrame.provisionalDataSource != nil)
    {
        return NO;
    }
    
    // Finding elements one by one takes long if there are many
    NSMutableDictionary<NSString *, DOMElement *> * domElements = [NSMutableDictionary dictionary];
    if (elements.count > 4)
    {
        DOMNodeList * nodeList = [self.svgWebView.mainFrame.DOMDocument querySelectorAll:@"[macsvgid]"];
        for (unsigned index = 0; index < nodeList.length; index++)
        {
            DOMElement * domElement = (DOMElement *)[nodeList item:index];
            NSString * macsvgid = [domElement getAttribute:@"macsvgid"];
            if (elements[macsvgid] != nil && domElements[macsvgid] == nil)
            {
                domElements[macsvgid] = domElement;
            }
        }
    }
    else
    {
        for (NSString * macsvgid in elements)
        {
            domElements[macsvgid] = [self domElementForMacsvgid:macsvgid];
        }
    }
    
    for (NSString * macsvgid in elements)
    {
        for (NSString * attributeName in attributeNames[macsvgid])
        {
            if ([self showAttribute:attributeName ofXMLElement:elements[macsvgid] domElement:domElements[macsvgid]] == NO)
            {
                return NO;
            }
        }
    }
    
    // Copies of an image, made with <use>
    NSMutableArray<DOMElement *> * images = [NSMutableArray array];
    BOOL aspectRatioIsChanged = NO;
    for (NSString * macsvgid in elements)
    {
        NSSet<NSString *> * names = attributeNames[macsvgid];
        if ([elements[macsvgid].localName isEqualToString:@"image"]
                && [names intersectsSet:[NSSet setWithObjects:@"href", @"xlink:href", @"preserveAspectRatio", nil]])
        {
            [images addObject:domElements[macsvgid]];
            aspectRatioIsChanged |= [names containsObject:@"preserveAspectRatio"];
        }
    }
    return images.count == 0 || [MacSVGCanvasStructure showImagesAgain:images withChangedAspectRatio:aspectRatioIsChanged
            inPage:self.svgWebView.mainFrame.DOMDocument];
}

- (BOOL)showAttribute:(NSString *)attributeName ofXMLElement:(NSXMLElement *)element domElement:(DOMElement *)domElement
{
    if (domElement == nil)
    {
        return NO;
    }
    
    // A drag changes the canvas first
    NSString * value = [element attributeForName:attributeName].stringValue;
    if (value != nil && [domElement hasAttribute:attributeName] && [[domElement getAttribute:attributeName] isEqualToString:value])
    {
        return YES;
    }
    
    // A new image can need the xlink prefix. Loading the page again would interrupt the drawing, and its elements
    // already have their namespaces.
    if ([attributeName hasPrefix:@"xmlns:"]
            && (self.macSVGDocumentWindowController.creatingNewElement || [domElement hasAttribute:attributeName] == NO))
    {
        NSXMLNode * namespaceNode = [element namespaceForPrefix:[attributeName substringFromIndex:@"xmlns:".length]];
        if (namespaceNode != nil)
        {
            [domElement setAttributeNS:@"http://www.w3.org/2000/xmlns/" qualifiedName:attributeName value:namespaceNode.stringValue];
            return YES;
        }
    }
    
    // The page gets its zoom from the root element. Scripts, animations and their timing start with the page.
    static NSSet * reloadedElements = nil;
    if (reloadedElements == nil)
    {
        reloadedElements = [NSSet setWithObjects:@"script", @"style", @"animate", @"animateColor",
                @"animateMotion", @"animateTransform", @"set", @"mpath", nil];
    }
    if ([reloadedElements containsObject:element.localName] || element == element.rootDocument.rootElement
            || [attributeName isEqualToString:@"xmlns"] || [attributeName hasPrefix:@"xmlns:"])
    {
        return NO;
    }
    
    if ([attributeName isEqualToString:@"id"])
    {
        NSString * oldIdentifier = [domElement getAttribute:@"id"] ?: @"";
        (value != nil) ? [domElement setAttribute:@"id" value:value] : [domElement removeAttribute:@"id"];
        return [MacSVGCanvasStructure showIdentifier:value ?: @"" insteadOf:oldIdentifier inPage:domElement.ownerDocument];
    }
    
    BOOL isLinkOfDefinition = [[NSXMLNode localNameForName:attributeName] isEqualToString:@"href"]
            && [@[@"linearGradient", @"radialGradient", @"pattern"] containsObject:element.localName ?: @""];
    if (value == nil)
    {
        [domElement removeAttribute:attributeName];
        if (isLinkOfDefinition)
        {
            [MacSVGCanvasStructure drawPageAgain:domElement.ownerDocument];
        }
        return YES;
    }
    
    NSString * namespaceURI = nil;
    NSString * prefix = [NSXMLNode prefixForName:attributeName];
    if (prefix.length > 0)
    {
        namespaceURI = [prefix isEqualToString:@"xml"] ? @"http://www.w3.org/XML/1998/namespace" :
                [element resolveNamespaceForName:attributeName].stringValue;
        if (namespaceURI == nil)
        {
            return NO;
        }
    }
    [domElement setAttributeNS:namespaceURI qualifiedName:attributeName value:value];
    if (isLinkOfDefinition)
    {
        [MacSVGCanvasStructure drawPageAgain:domElement.ownerDocument];
    }
    return YES;
}

// ================================================================

- (void)updateSelections
{
    // TEST 20130709
    NSUInteger currentToolMode = self.macSVGDocumentWindowController.currentToolMode;
    if (currentToolMode != toolModeCrosshairCursor)
    {
        [self.domSelectionControlsManager updateDOMSelectionRectsAndHandles];
    }
}

// ================================================================

- (BOOL)hasPointsOfXMLElement:(NSXMLElement *)element       // if the crosshair tool is editing them
{
    DOMMouseEventsController * controller = self.domMouseEventsController;
    return element != nil && self.macSVGDocumentWindowController.currentToolMode == toolModeCrosshairCursor &&
            (element == controller.svgPathEditor.selectedPathElement ||
            element == controller.svgPolylineEditor.selectedPolylineElement ||
            element == controller.svgLineEditor.selectedLineElement);
}

- (void)updatePointHandlesOfXMLElement:(NSXMLElement *)element
{
    if (self.macSVGDocumentWindowController.currentToolMode != toolModeCrosshairCursor)
    {
        return;
    }
    SVGPathEditor * pathEditor = self.domMouseEventsController.svgPathEditor;
    SVGPolylineEditor * polylineEditor = self.domMouseEventsController.svgPolylineEditor;
    if (self.domMouseEventsController.isHoldingPoint)
    {
        // The editor of the point writes all points with its next change, so it needs those that someone else has
        // moved. It must not forget which point it is.
        if (element == pathEditor.selectedPathElement && [pathEditor updateOtherPointsFromXMLElement:element])
        {
            [pathEditor makePathHandlesForXMLElement:element];
            return;
        }
        if (element == polylineEditor.selectedPolylineElement && [polylineEditor updateOtherPointsFromXMLElement:element])
        {
            [polylineEditor makePolylineHandlesForXMLElement:element];
            return;
        }
        if (self.domMouseEventsController.isMovingPoint)
        {
            return;     // the editor makes the handles
        }
    }
    
    SVGLineEditor * lineEditor = self.domMouseEventsController.svgLineEditor;
    
    if (element == pathEditor.selectedPathElement)
    {
        [pathEditor buildPathSegmentsArray:element];
        [pathEditor makePathHandlesForXMLElement:element];
    }
    else if (element == polylineEditor.selectedPolylineElement)
    {
        [polylineEditor buildPolylinePointsArray:element];
        [polylineEditor makePolylineHandlesForXMLElement:element];
    }
    else if (element == lineEditor.selectedLineElement)
    {
        [lineEditor resetLinePoints];
        lineEditor.selectedLineElement = element;
        [lineEditor makeLineHandlesForXMLElement:element];
    }
}

// ================================================================

- (void) addDOMElementForXMLElement:(NSXMLElement *)aXMLElement
{
    // currently not recursive
    NSString * tagName = aXMLElement.name;
    NSXMLElement * xmlParentElement = (NSXMLElement *)aXMLElement.parent;
    
    NSXMLNode * xmlParentMacsvgidNode = [xmlParentElement attributeForName:@"macsvgid"];
    NSString * parentMacsvgid = xmlParentMacsvgidNode.stringValue;
        
    DOMElement * domParentElement = [self domElementForMacsvgid:parentMacsvgid];
    
    DOMDocument * domDocument = (self.svgWebView).mainFrame.DOMDocument;

    DOMElement * newDOMElement = [domDocument createElementNS:svgNamespace
            qualifiedName:tagName];

    NSArray * xmlAttributeNodes = aXMLElement.attributes;
    
    for (NSXMLNode * aXMLAttributeNode in xmlAttributeNodes)
    {
        NSString * attributeName = aXMLAttributeNode.name;
        NSString * attributeValue = aXMLAttributeNode.stringValue;
        
        [newDOMElement setAttribute:attributeName value:attributeValue];
    }
    
    NSString * stringValue = aXMLElement.stringValue;
    
    NSString * copyStringValue = [[NSString alloc] initWithString:stringValue];
    
    newDOMElement.textContent = copyStringValue;
    
    // The same place as in the document, which decides what is in front
    DOMElement * nextDOMElement = nil;
    for (NSXMLNode * sibling = aXMLElement.nextSibling; (sibling != nil) && (nextDOMElement == nil); sibling = sibling.nextSibling)
    {
        if (sibling.kind == NSXMLElementKind)
        {
            NSString * siblingID = [(NSXMLElement *)sibling attributeForName:@"macsvgid"].stringValue;
            DOMElement * siblingDOMElement = (siblingID.length > 0) ? [self domElementForMacsvgid:siblingID] : nil;
            if (siblingDOMElement.parentNode == domParentElement)
            {
                nextDOMElement = siblingDOMElement;     // animation elements may not be on the canvas
            }
        }
    }
    [domParentElement insertBefore:newDOMElement refChild:nextDOMElement];      // at the end if there is none
}

// ================================================================

- (NSMutableArray *)pathSegmentsArray
{
    NSMutableArray * pathSegmentsArray = self.domMouseEventsController.svgPathEditor.pathSegmentsArray;
    
    return pathSegmentsArray;
}

// ================================================================

- (NSMutableArray *)buildPathSegmentsArrayWithPathString:(NSString *)pathString
{
    NSMutableArray * pathSegmentsArray = [self.domMouseEventsController.svgPathEditor buildPathSegmentsArrayWithPathString:pathString];
    
    return pathSegmentsArray;
}

// ================================================================

- (void)updatePathSegmentsAbsoluteValues:(NSMutableArray *)pathSegmentsArray
{
    [self.domMouseEventsController.svgPathEditor updatePathSegmentsAbsoluteValues:pathSegmentsArray];
}

// ================================================================

- (void)updateActivePathInDOM:(BOOL)updatePathLength
{
    [self.domMouseEventsController.svgPathEditor updateActivePathInDOM:updatePathLength];
}

// ================================================================

- (void)updateSelectedPathInDOM:(BOOL)updatePathLength
{
    [self.domMouseEventsController.svgPathEditor updateSelectedPathInDOM:updatePathLength];
}

// ================================================================

- (void)updatePathInDOMForElement:(DOMElement *)pathElement pathSegmentsArray:(NSArray *)aPathSegmentsArray  updatePathLength:(BOOL)updatePathLength
{
    [self.domMouseEventsController.svgPathEditor updatePathInDOMForElement:pathElement pathSegmentsArray:aPathSegmentsArray updatePathLength:updatePathLength];
}

// ================================================================

- (NSPoint)endPointForSegmentIndex:(NSInteger)segmentIndex
        pathSegmentsArray:(NSArray *)aPathSegmentsArray
{
    return [self.domMouseEventsController.svgPathEditor endPointForSegmentIndex:segmentIndex pathSegmentsArray:aPathSegmentsArray];
}

// ================================================================

- (void)setPathSegmentsArray:(NSMutableArray *)pathSegmentsArray;
{
    self.domMouseEventsController.svgPathEditor.pathSegmentsArray = pathSegmentsArray;
    
    self.domMouseEventsController.svgPathEditor.pathSegmentIndex =
            pathSegmentsArray.count - 1;
}

// ================================================================

- (id)svgPathEditorSelectedPathElement   // returns NSXMLElement
{
    SVGPathEditor * svgPathEditor = self.domMouseEventsController.svgPathEditor;
    NSXMLElement * selectedPathElement = svgPathEditor.selectedPathElement;
    
    return selectedPathElement;
}

// ================================================================

- (void)buildPathSegmentsArray:(NSXMLElement *)pathElement
{
    [self.domMouseEventsController.svgPathEditor buildPathSegmentsArray:pathElement];
}

// ================================================================

- (void)svgPathEditorSetSelectedPathElement:(NSXMLElement *)aSelectedPathElement
{
    SVGPathEditor * svgPathEditor = self.domMouseEventsController.svgPathEditor;
    svgPathEditor.selectedPathElement = aSelectedPathElement;
}

// ================================================================

- (void) setDOMVisibility:(NSString *)visibility forMacsvgid:(NSString *)macsvgid
{
    DOMElement * domElement = [self domElementForMacsvgid:macsvgid];
    
    NSString * domElementName = domElement.tagName;
    
    if ([domElementName isEqualToString:@"rect"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"circle"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"ellipse"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"line"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"polyline"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"polygon"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"image"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"text"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else if ([domElementName isEqualToString:@"path"] == YES)
    {
        [domElement setAttribute:@"visibility" value:visibility];
    }
    else
    {
        if ([domElementName isEqualToString:@"g"] == NO)
        {
            if ([visibility isEqualToString:@"visible"] == NO)
            {
                [domElement.parentElement removeChild:domElement];
            }
        }
    }
}

// ================================================================

- (BOOL)webView:(WebView *)sender shouldPerformAction:(SEL)action fromSender:(id)fromObject
{
    //NSLog(@"webView:shouldPerformAction:fromSender");
    return YES;
}

//==================================================================================
//	webView:doCommandBySelector:
//==================================================================================

/*
-(BOOL)webView:(WebView *)webView doCommandBySelector:(SEL)command
{
    NSLog(@"doCommandBySelector %@", command);
    return NO;
}
*/

//==================================================================================
//	undoManagerForWebView:
//==================================================================================

/*
- (NSUndoManager *)undoManagerForWebView:(WebView *)webView
{
    return YES;
}
*/

//==================================================================================
//	webView:dragDestinationActionMaskForDraggingInfo:
//==================================================================================

- (NSUInteger)webView:(WebView *)sender 
        dragDestinationActionMaskForDraggingInfo:(id <NSDraggingInfo>)draggingInfo
{
    // WebDragDestinationActionNone, WebDragDestinationActionDHTML, WebDragDestinationActionEdit
    // WebDragDestinationActionLoad, WebDragDestinationActionAny
    return WebDragDestinationActionAny;
}

//==================================================================================
//	webView:dragSourceActionMaskForPoint:
//==================================================================================

- (NSUInteger)webView:(WebView *)sender dragSourceActionMaskForPoint:(NSPoint)point
{
    // WebDragSourceActionNone, WebDragSourceActionDHTML, WebDragSourceActionImage, 
    // WebDragSourceActionLink, WebDragSourceActionSelection, WebDragSourceActionAny  
    return WebDragSourceActionAny;
}

//==================================================================================
//	webView:willPerformDragDestinationAction:forDraggingInfo:
//==================================================================================

- (void)webView:(WebView *)sender willPerformDragDestinationAction:(WebDragDestinationAction)action 
        forDraggingInfo:(id < NSDraggingInfo >)draggingInfo
{
    //NSLog(@"willPerformDragDestinationAction");
}

//==================================================================================
//	webView:willPerformDragSourceAction:fromPoint:withPasteboard:
//==================================================================================

- (void)webView:(WebView *)sender willPerformDragSourceAction:(WebDragSourceAction)action 
        fromPoint:(NSPoint)point withPasteboard:(NSPasteboard *)pasteboard
{
    //NSLog(@"willPerformDragSourceAction");
}

//==================================================================================
//	webView:validateUserInterfaceItem:defaultValidation:
//==================================================================================

- (BOOL)webView:(WebView *)sender 
        validateUserInterfaceItem:(id < NSValidatedUserInterfaceItem >)item 
        defaultValidation:(BOOL)defaultValidation
{
    //NSLog(@"validateUserInterfaceItem");
    return defaultValidation;
}

//==================================================================================
//	webView:resource:didFinishLoadingFromDataSource:
//==================================================================================

- (void)webView:(WebView *)sender resource:(id)identifier didFinishLoadingFromDataSource:(WebDataSource *)dataSource
{
    //NSLog(@"webView didFinishLoadingFromDataSource");
}

//==================================================================================
//	webView:resource:willSendRequest:redirectResponse:fromDataSource:
//==================================================================================

- (NSURLRequest *)webView:(WebView *)sender resource:(id)identifier willSendRequest:(NSURLRequest *)request
        redirectResponse:(NSURLResponse *)redirectResponse fromDataSource:(WebDataSource *)dataSource
{
    if (self.networkPolicy != nil && ![self.networkPolicy allowsRequest:request redirectResponse:redirectResponse])
    {
        return nil;     // cancels the request
    }

    NSString * urlRequestString = request.URL.absoluteString;
    if ([urlRequestString isEqualToString:@"about:blank"] == NO)
    {
        [self.pictureLoader willLoadURL:request.URL redirectResponse:redirectResponse];
        request = [MacSVGPictureLoader requestForRequest:request];
        if (redirectResponse != nil)
        {
            // The policy has allowed this address. SafePage only knows the one in the document, and would refuse it.
            NSMutableURLRequest * redirectedRequest = [request mutableCopy];
            redirectedRequest.mainDocumentURL = nil;
            request = redirectedRequest;
        }
    }
    //NSLog(@"webView willSendRequest");
    return request;
}

//==================================================================================
//	webView:resource:didReceiveResponse:fromDataSource:
//==================================================================================

- (void)webView:(WebView *)sender resource:(id)identifier
        didReceiveResponse:(NSURLResponse *)response fromDataSource:(WebDataSource *)dataSource
{
    [self.pictureLoader didReceiveResponse:response];
}

//==================================================================================
//	webView:resource:willSendRequest:redirectResponse:fromDataSource:
//==================================================================================

- (void)webView:(WebView *)sender resource:(id)identifier
        didFailLoadingWithError:(NSError *)error fromDataSource:(WebDataSource *)dataSource
{
    BOOL doLogError = YES;

    if (error.code == -999)
    {
        NSDictionary * userInfo = error.userInfo;
        
        NSURL * failingURL = userInfo[NSURLErrorFailingURLErrorKey];
        
        NSString * failingURLString = failingURL.absoluteString;
        
        if ([failingURLString isEqualToString:@"about:blank"] == YES)
        {
            doLogError = NO;
        }
    }

    if (doLogError == YES)
    {
        NSLog(@"webView didFailLoadingWithError:%@", error);
    }
}

//==================================================================================
//	showWebKitInspectorAction
//==================================================================================

- (IBAction)showWebKitInspectorAction:(id)sender
{
    if (self.webKitInspectorIsOpen == NO)
    {
        [self attachWebInspector];
        [self openWebInspector];
    }
    else
    {
        [self attachWebInspector];
        [self closeWebInspector];
    }
    
    [self configureWebKitMenu];
}

//==================================================================================
//	detachWebKitInspectorAction
//==================================================================================

- (IBAction)detachWebKitInspectorAction:(id)sender
{
    if (self.webKitInspectorIsAttached == YES)
    {
        [self detachWebInspector];
    }
    else
    {
        [self attachWebInspector];
    }
    
    [self configureWebKitMenu];
}

//==================================================================================
//
//==================================================================================

- (IBAction)disableJavaScriptAction:(id)sender
{
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    if (macSVGDocument.isProtected)
    {
        // JavaScript itself is always on there, for macSVG's own calls
        if (macSVGDocument.contentPermission != nil)
        {
            [macSVGDocument withdrawContentPermission];
        }
        else
        {
            [macSVGDocument askForContentPermission];
        }
        return;
    }
    if (self.javaScriptIsDisabled == YES)
    {
        [self enableJavaScript];

        // reload as the timeline's reload button does, so scripts and animations start again
        [self reloadView];
    }
    else
    {
        [self disableJavaScript];
    }
    
    [self configureWebKitMenu];
}

//==================================================================================
//	enableJavaScriptProfilingAction
//==================================================================================

- (IBAction)enableJavaScriptProfilingAction:(id)sender
{
    if ([self webInspectorIsJavaScriptProfilingEnabled] == YES)
    {
        [self webInspectorSetJavaScriptProfilingEnabled:NO];
    }
    else
    {
        [self webInspectorSetJavaScriptProfilingEnabled:YES];
    }
    
    [self configureWebKitMenu];
}

//==================================================================================
//	enableTimelineProfilingAction
//==================================================================================

- (IBAction)enableTimelineProfilingAction:(id)sender
{
    if ([self webInspectorIsTimelineProfilingEnabled] == YES)
    {
        [self webInspectorSetTimelineProfilingEnabled:NO];
    }
    else
    {
        [self webInspectorSetTimelineProfilingEnabled:YES];
    }
    
    [self configureWebKitMenu];
}

//==================================================================================
//	startDebuggingJavaScriptAction
//==================================================================================

- (IBAction)startDebuggingJavaScriptAction:(id)sender
{
    if ([self webInspectorIsDebuggingJavaScript] == YES)
    {
        [self webInspectorStopDebuggingJavaScript];
    }
    else
    {
        [self webInspectorStartDebuggingJavaScript];
    }

    [self configureWebKitMenu];
}

//==================================================================================
//	startProfilingJavaScriptAction
//==================================================================================

- (IBAction)startProfilingJavaScriptAction:(id)sender
{
    if ([self webInspectorIsProfilingJavaScript] == YES)
    {
        [self webInspectorStopProfilingJavaScript];
    }
    else
    {
        [self webInspectorStartProfilingJavaScript];
    }

    [self configureWebKitMenu];
}

//==================================================================================
//	webInspector
//==================================================================================

-(id)webInspector
{
    //[[self.webView inspector] show:sender]
    id aWebInspector = NULL;
    
    if (self.macSVGDocumentWindowController.svgWebKitController.svgWebView != NULL)
    {
        typedef id (*send_type)(id, SEL);
        send_type func = (send_type)objc_msgSend;
        aWebInspector = func(self.macSVGDocumentWindowController.svgWebKitController.svgWebView, NSSelectorFromString(@"inspector"));
    }
    
    return aWebInspector;
}

//==================================================================================
//	openWebInspector
//==================================================================================

-(void)openWebInspector
{
    //[[self.webView inspector] show:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"show:"), self);

        self.webKitInspectorIsOpen = YES;
    }
}

//==================================================================================
//	closeWebInspector
//==================================================================================

-(void)closeWebInspector
{
    //[[self.webView inspector] close:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"close:"), self);

        self.webKitInspectorIsOpen = NO;
    }
}

//==================================================================================
//	showWebInspectorConsole
//==================================================================================

-(void)showWebInspectorConsole
{
    //[[self.webView inspector] showConsole:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"showConsole:"), self);

        self.webKitInspectorIsOpen = YES;
    }
}

//==================================================================================
//	attachWebInspector
//==================================================================================

-(void)attachWebInspector
{
    //[[self.webView inspector] attach:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"attach:"), self);
        
        self.webKitInspectorIsAttached = YES;
    }
}

//==================================================================================
//	detachWebInspector
//==================================================================================

-(void)detachWebInspector
{
    //[[self.webView inspector] detach:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"detach:"), self);
        
        self.webKitInspectorIsAttached = NO;
    }
}

//==================================================================================
//	javaScriptIsDisabled
//==================================================================================

- (BOOL)javaScriptIsDisabled
{
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    return macSVGDocument.isProtected ? (macSVGDocument.contentPermission == nil) : _javaScriptIsDisabled;
}

//==================================================================================
//	enableJavaScript
//==================================================================================

- (void)enableJavaScript
{
    if (((MacSVGDocument *)self.macSVGDocumentWindowController.document).isProtected)
    {
        return;
    }
    WebPreferences * customPreferences = [[WebPreferences alloc] initWithIdentifier:@"DOMInspector"];
    customPreferences.javaScriptEnabled = YES;
    
    self.macSVGDocumentWindowController.svgWebKitController.svgWebView.preferences = customPreferences;
    
    self.javaScriptIsDisabled = NO;
}

//==================================================================================
//	disableJavaScript
//==================================================================================

- (void)disableJavaScript
{
    if (((MacSVGDocument *)self.macSVGDocumentWindowController.document).isProtected)
    {
        return;     // they never run, and macSVG's own calls need it
    }
    WebPreferences * customPreferences = [[WebPreferences alloc] initWithIdentifier:@"DOMInspector"];
    customPreferences.javaScriptEnabled = NO;
    
    self.macSVGDocumentWindowController.svgWebKitController.svgWebView.preferences = customPreferences;
    
    self.javaScriptIsDisabled = YES;
}

//==================================================================================
//	webInspectorIsDebuggingJavaScript
//==================================================================================

-(BOOL)webInspectorIsDebuggingJavaScript
{
    //result = [[self.webView inspector] isDebuggingJavaScript]
    BOOL result = NO;
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef BOOL (*send_type)(id, SEL);
        send_type func = (send_type)objc_msgSend;
        result = func(webInspector, NSSelectorFromString(@"isDebuggingJavaScript"));
    }
    return result;
}

//==================================================================================
//	webInspectorToggleDebuggingJavaScript
//==================================================================================

-(void)webInspectorToggleDebuggingJavaScript
{
    //[[self.webView inspector] toggleDebuggingJavaScript:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"toggleDebuggingJavaScript:"), self);
    }
}

//==================================================================================
//	webInspectorStartDebuggingJavaScript
//==================================================================================

-(void)webInspectorStartDebuggingJavaScript
{
    //[[self.webView inspector] startDebuggingJavaScript:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"startDebuggingJavaScript:"), self);
    }
}

//==================================================================================
//	webInspectorStopDebuggingJavaScript
//==================================================================================

-(void)webInspectorStopDebuggingJavaScript
{
    //[[self.webView inspector] stopDebuggingJavaScript:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"stopDebuggingJavaScript:"), self);
    }
}

//==================================================================================
//	webInspectorIsJavaScriptProfilingEnabled
//==================================================================================

-(BOOL)webInspectorIsJavaScriptProfilingEnabled
{
    //result = [[self.webView inspector] isJavaScriptProfilingEnabled]
    BOOL result = NO;
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef BOOL (*send_type)(id, SEL);
        send_type func = (send_type)objc_msgSend;
        result = func(webInspector, NSSelectorFromString(@"isJavaScriptProfilingEnabled"));
    }
    return result;
}

//==================================================================================
//	webInspectorSetJavaScriptProfilingEnabled
//==================================================================================

-(void)webInspectorSetJavaScriptProfilingEnabled:(BOOL)enabled;
{
    //[[self.webView inspector] setJavaScriptProfilingEnabled:YES]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, BOOL);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"setJavaScriptProfilingEnabled:"), enabled);
    }
}

//==================================================================================
//	webInspectorIsTimelineProfilingEnabled
//==================================================================================

-(BOOL)webInspectorIsTimelineProfilingEnabled
{
    //result = [[self.webView inspector] isTimelineProfilingEnabled]
    BOOL result = NO;
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef BOOL (*send_type)(id, SEL);
        send_type func = (send_type)objc_msgSend;
        result = func(webInspector, NSSelectorFromString(@"isTimelineProfilingEnabled"));
    }
    return result;
}

//==================================================================================
//	webInspectorSetTimelineProfilingEnabled
//==================================================================================

-(void)webInspectorSetTimelineProfilingEnabled:(BOOL)enabled;
{
    //[[self.webView inspector] setTimelineProfilingEnabled:YES]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, BOOL);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"setTimelineProfilingEnabled:"), enabled);
    }
}

//==================================================================================
//	webInspectorIsProfilingJavaScript
//==================================================================================

-(BOOL)webInspectorIsProfilingJavaScript
{
    //result = [[self.webView inspector] isProfilingJavaScript]
    BOOL result = NO;
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef BOOL (*send_type)(id, SEL);
        send_type func = (send_type)objc_msgSend;
        result = func(webInspector, NSSelectorFromString(@"isProfilingJavaScript"));
    }
    return result;
}

//==================================================================================
//	webInspectorToggleProfilingJavaScript
//==================================================================================

-(void)webInspectorToggleProfilingJavaScript
{
    //[[self.webView inspector] toggleProfilingJavaScript:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"toggleProfilingJavaScript:"), self);
    }
}

//==================================================================================
//	webInspectorStartProfilingJavaScript
//==================================================================================

-(void)webInspectorStartProfilingJavaScript
{
    //[[self.webView inspector] startProfilingJavaScript:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"startProfilingJavaScript:"), self);
    }
}

//==================================================================================
//	webInspectorStopProfilingJavaScript
//==================================================================================

-(void)webInspectorStopProfilingJavaScript
{
    //[[self.webView inspector] stopProfilingJavaScript:sender]
    id webInspector = [self webInspector];

    if (webInspector != NULL)
    {
        typedef void (*send_type)(id, SEL, id);
        send_type func = (send_type)objc_msgSend;
        func(webInspector, NSSelectorFromString(@"stopProfilingJavaScript:"), self);
    }
}

//==================================================================================
//	configureWebKitMenu
//==================================================================================

- (void)configureWebKitMenu
{
    MacSVGAppDelegate * appDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    NSMenuItem * showWebKitInspectorMenuItem = appDelegate.showWebKitInspectorMenuItem;
    NSMenuItem * detachWebKitInspectorMenuItem = appDelegate.detachWebKitInspectorMenuItem;
    NSMenuItem * enableJavaScriptProfilingMenuItem = appDelegate.enableJavaScriptProfilingMenuItem;
    NSMenuItem * enableTimelineProfilingMenuItem = appDelegate.enableTimelineProfilingMenuItem;
    NSMenuItem * startDebuggingJavaScriptMenuItem = appDelegate.startDebuggingJavaScriptMenuItem;
    NSMenuItem * startProfilingJavaScriptMenuItem = appDelegate.startProfilingJavaScriptMenuItem;
    
    if (self.webKitInspectorIsOpen == YES)
    {
        showWebKitInspectorMenuItem.title = @"Close WebKit Inspector";
        
        [detachWebKitInspectorMenuItem setEnabled:YES];
        [enableJavaScriptProfilingMenuItem setEnabled:YES];
        [enableTimelineProfilingMenuItem setEnabled:YES];
        [startDebuggingJavaScriptMenuItem setEnabled:YES];
        [startProfilingJavaScriptMenuItem setEnabled:YES];
    }
    else
    {
        showWebKitInspectorMenuItem.title = @"Open WebKit Inspector";
        
        [detachWebKitInspectorMenuItem setEnabled:NO];
        [enableJavaScriptProfilingMenuItem setEnabled:NO];
        [enableTimelineProfilingMenuItem setEnabled:NO];
        [startDebuggingJavaScriptMenuItem setEnabled:NO];
        [startProfilingJavaScriptMenuItem setEnabled:NO];
    }
    
    if (self.webKitInspectorIsAttached == YES)
    {
        detachWebKitInspectorMenuItem.title = @"Detach WebKit Inspector";
    }
    else
    {
        detachWebKitInspectorMenuItem.title = @"Attach WebKit Inspector";
    }
    
    if ([self webInspectorIsJavaScriptProfilingEnabled] == YES)
    {
        enableJavaScriptProfilingMenuItem.title = @"Disable JavaScript Profiling";
    }
    else
    {
        enableJavaScriptProfilingMenuItem.title = @"Enable JavaScript Profiling";
    }
    
    if ([self webInspectorIsTimelineProfilingEnabled] == YES)
    {
        enableTimelineProfilingMenuItem.title = @"Disable Timeline Profiling";
    }
    else
    {
        enableTimelineProfilingMenuItem.title = @"Enable Timeline Profiling";
    }

    if (self.webInspectorIsDebuggingJavaScript == YES)
    {
        startDebuggingJavaScriptMenuItem.title = @"Stop Debugging JavaScript";
    }
    else
    {
        startDebuggingJavaScriptMenuItem.title = @"Start Debugging JavaScript";
    }

    if (self.webInspectorIsProfilingJavaScript == YES)
    {
        startProfilingJavaScriptMenuItem.title = @"Stop Profiling JavaScript";
    }
    else
    {
        startProfilingJavaScriptMenuItem.title = @"Start Profiling JavaScript";
    }
}


@end

#pragma clang diagnostic pop
