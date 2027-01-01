//
//  JSUtilityRunner.m
//  macSVG
//

#import "JSUtilityRunner.h"
#import <JavaScriptCore/JavaScriptCore.h>
#import <WebKit/WebKit.h>
#import "JSUtilityLibrary.h"
#import "JSUtilityColorSwatches.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "SVGWebView.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MCPDocumentEditor.h"
#import "ScriptNetworkPolicy.h"

@interface JSUtilityRunner () <WebFrameLoadDelegate, NSTextFieldDelegate>

@property (strong) NSDictionary * utility;
@property (weak) MacSVGDocumentWindowController * windowController;
@property (strong) NSDictionary * parameterValues;
@property (strong) NSArray<NSString *> * selectedIds;
@property (assign) double animationTime;
@property (assign) BOOL hasScripts;
@property (strong) WebView * hiddenWebView;
@property (strong) NSWindow * hiddenWindow;
@property (assign) BOOL finished;

// only when an AI app runs the utility
@property (copy) void (^completion)(NSDictionary * result, NSString * error);
@property (strong) ScriptNetworkPolicy * networkPolicy;
@property (copy) NSString * sourceAtStart;

// only while the settings sheet shows a preview
@property (strong) WebView * previewView;
@property (strong) NSTextField * previewLabel;
@property (strong) MacSVGDocument * previewDocument;    // has no window; holds the copy that a preview changes
@property (strong) NSXMLDocument * previewSource;
@property (copy) void (^readControls)(void);            // sets parameterValues and selectedIds from the sheet
@property (strong) NSMapTable<NSSlider *, NSTextField *> * sliderFields;
@property (strong) NSMapTable<NSSlider *, NSNumber *> * sliderSteps;
@property (strong) NSMapTable<NSStepper *, NSTextField *> * stepperFields;
@property (strong) NSMapTable<NSTextField *, JSUtilityColorSwatches *> * colorSwatches;
@property (copy) void (^layOutRows)(void);              // shows the rows that fit the choices made in the sheet
@property (assign) BOOL previewIsReady;
@property (assign) BOOL previewIsScheduled;
@property (assign) NSTimeInterval previewDuration;

// for examples
@property (copy) void (^examplesCompletion)(NSArray<NSDictionary *> * examples);
@property (strong) NSMutableArray<NSDictionary *> * waitingExamples;
@property (strong) NSMutableArray<NSDictionary *> * finishedExamples;

@end

// a picture only: clicks do not reach links or text in the drawing
@interface JSUtilityPreviewView : WebView
@end

@implementation JSUtilityPreviewView

- (NSView *)hitTest:(NSPoint)point
{
    return nil;
}

- (BOOL)acceptsFirstResponder
{
    return NO;
}

@end

@implementation JSUtilityRunner

// runners in progress, so that each lives until it has finished
static NSMutableSet * activeRunners = nil;

// A setting is a color if it says so, or if its default is one written in hex, as in utilities from before there was
// a type for it.
static BOOL isColorParameter(NSDictionary * parameter)
{
    if ([parameter[@"type"] isEqual:@"color"])
    {
        return YES;
    }
    NSString * text = [parameter[@"default"] isKindOfClass:[NSString class]] ? parameter[@"default"] : @"";
    return (parameter[@"type"] == nil || [parameter[@"type"] isEqual:@"string"]) &&
            [text rangeOfString:@"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$" options:NSRegularExpressionSearch].location != NSNotFound;
}

#pragma mark - entry point

+ (void)runUtility:(NSDictionary *)utility forWindowController:(MacSVGDocumentWindowController *)windowController
{
    JSUtilityRunner * runner = [[JSUtilityRunner alloc] init];
    runner.utility = utility;
    runner.windowController = windowController;

    if (activeRunners == nil)
    {
        activeRunners = [NSMutableSet set];
    }
    [activeRunners addObject:runner];

    [runner askForParameters];
}

+ (void)runUtility:(NSDictionary *)utility forAIOnDocument:(MacSVGDocument *)document
        parameters:(NSDictionary *)parameters macsvgids:(NSArray<NSString *> *)macsvgids
        completion:(void (^)(NSDictionary * result, NSString * error))completion
{
    JSUtilityRunner * runner = [[JSUtilityRunner alloc] init];
    runner.utility = utility;
    runner.windowController = document.macSVGDocumentWindowController;
    runner.parameterValues = parameters;
    runner.selectedIds = macsvgids;
    runner.completion = completion;
    runner.sourceAtStart = document.svgXmlDocument.XMLString;

    if (activeRunners == nil)
    {
        activeRunners = [NSMutableSet set];
    }
    [activeRunners addObject:runner];

    [runner startHiddenWebView];
}

#pragma mark - parameters

static const CGFloat kPreviewX = 400;
static const CGFloat kPreviewWidth = 360;
static const CGFloat kPreviewHeight = 270;
static const CGFloat kPreviewSwitchHeight = 32;
static const CGFloat kPreviewLabelHeight = 48;

// the user's choice of what the preview shows is kept for the next time
static NSString * const kPreviewChangesOnlyKey = @"JSUtilityPreviewChangesOnly";

// slider: [from, to] or [from, to, step] of a number parameter, as from, to and step; nil if it is not usable
static NSArray<NSNumber *> * sliderRange(id slider)
{
    if ([slider isKindOfClass:[NSArray class]] == NO || [slider count] < 2 || [slider count] > 3)
    {
        return nil;
    }
    for (id number in slider)
    {
        if ([number isKindOfClass:[NSNumber class]] == NO)
        {
            return nil;
        }
    }
    double from = [slider[0] doubleValue];
    double to = [slider[1] doubleValue];
    double step = ([slider count] == 3) ? [slider[2] doubleValue] : (to - from) / 100.0;
    return (to > from && step > 0) ? @[@(from), @(to), @(step)] : nil;
}

// showIf: {other parameter: a value, or a list of values} keeps a parameter out of the sheet unless each of the other
// parameters has one of its values. What cannot be understood, such as an unknown name, hides nothing.
static BOOL parameterIsShown(NSDictionary * parameter, NSDictionary * values)
{
    NSDictionary * conditions = parameter[@"showIf"];
    if ([conditions isKindOfClass:[NSDictionary class]] == NO)
    {
        return YES;
    }
    for (NSString * name in conditions)
    {
        id wanted = [conditions[name] isKindOfClass:[NSArray class]] ? conditions[name] : @[conditions[name]];
        if (values[name] != nil && [wanted containsObject:values[name]] == NO)
        {
            return NO;
        }
    }
    return YES;
}

// The most rows that the sheet can have at once, so that it can keep its size. Tries the values of the choices and
// checkboxes that others depend on.
static NSUInteger mostRowsShown(NSArray<NSDictionary *> * parameters)
{
    NSMutableSet * names = [NSMutableSet set];
    for (NSDictionary * parameter in parameters)
    {
        if ([parameter[@"showIf"] isKindOfClass:[NSDictionary class]])
        {
            [names addObjectsFromArray:[parameter[@"showIf"] allKeys]];
        }
    }
    NSArray<NSDictionary *> * combinations = @[@{}];
    for (NSDictionary * parameter in parameters)
    {
        if ([names containsObject:parameter[@"name"] ?: @""] == NO)
        {
            continue;
        }
        NSArray * options = [parameter[@"type"] isEqual:@"boolean"] ? @[@YES, @NO] :
                ([parameter[@"type"] isEqual:@"choice"] && [parameter[@"options"] isKindOfClass:[NSArray class]]) ?
                [parameter[@"options"] valueForKey:@"description"] : @[];
        if (options.count == 0 || combinations.count * options.count > 1000)
        {
            return parameters.count;
        }
        NSMutableArray * next = [NSMutableArray array];
        for (NSDictionary * combination in combinations)
        {
            for (id option in options)
            {
                NSMutableDictionary * values = [combination mutableCopy];
                values[parameter[@"name"]] = option;
                [next addObject:values];
            }
        }
        combinations = next;
    }
    NSUInteger most = 0;
    for (NSDictionary * values in combinations)
    {
        NSUInteger count = 0;
        for (NSDictionary * parameter in parameters)
        {
            count += parameterIsShown(parameter, values) ? 1 : 0;
        }
        most = MAX(most, count);
    }
    return most;
}

- (NSArray<NSString *> *)selectedMacsvgids
{
    NSMutableArray * ids = [NSMutableArray array];
    SelectedElementsManager * manager = self.windowController.svgXMLDOMSelectionManager.selectedElementsManager;
    for (NSUInteger i = 0; i < manager.selectedElementsCount; i++)
    {
        NSXMLElement * element = [manager xmlElementAtIndex:i];
        NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
        if (macsvgid.length > 0)
        {
            [ids addObject:macsvgid];
        }
    }
    return ids;
}

- (void)askForParameters
{
    NSArray<NSString *> * selectedIds = [self selectedMacsvgids];
    NSArray * parameters = self.utility[@"parameters"];
    BOOL usesSelection = [self.utility[@"usesSelection"] boolValue];

    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = self.utility[@"name"];
    alert.informativeText = self.utility[@"summary"];
    [alert addButtonWithTitle:@"Run"];
    [alert addButtonWithTitle:@"Cancel"];

    BOOL showsPreview = [self.utility[@"preview"] boolValue];
    CGFloat rowHeight = 28;
    NSUInteger rowCount = parameters.count + (usesSelection ? 1 : 0);
    CGFloat height = MAX(1, mostRowsShown(parameters) + (usesSelection ? 1 : 0)) * rowHeight;
    if (showsPreview)
    {
        height = MAX(height, kPreviewHeight + kPreviewSwitchHeight + kPreviewLabelHeight);
    }
    NSView * accessory = [[NSView alloc] initWithFrame:NSMakeRect(0, 0,
            showsPreview ? kPreviewX + kPreviewWidth : 380, height)];
    self.sliderFields = [NSMapTable strongToStrongObjectsMapTable];
    self.sliderSteps = [NSMapTable strongToStrongObjectsMapTable];
    self.stepperFields = [NSMapTable strongToStrongObjectsMapTable];
    self.colorSwatches = [NSMapTable strongToStrongObjectsMapTable];
    NSMutableArray<void (^)(NSMutableDictionary *)> * readers = [NSMutableArray array];

    NSMutableArray<NSNumber *> * firstViews = [NSMutableArray array];   // where the views of each row start
    CGFloat y = NSHeight(accessory.frame);
    for (NSDictionary * parameter in parameters)
    {
        y -= rowHeight;
        [firstViews addObject:@(accessory.subviews.count)];
        NSString * name = parameter[@"name"];
        NSString * type = parameter[@"type"] ?: @"string";
        NSString * label = parameter[@"label"] ?: name;
        id defaultValue = parameter[@"default"];

        if ([type isEqualToString:@"boolean"])
        {
            NSButton * checkbox = [NSButton checkboxWithTitle:label target:nil action:nil];
            checkbox.frame = NSMakeRect(0, y, 380, 22);
            checkbox.state = [defaultValue boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
            checkbox.target = self;
            checkbox.action = @selector(controlChanged:);
            [accessory addSubview:checkbox];
            [readers addObject:^(NSMutableDictionary * values) {
                values[name] = @(checkbox.state == NSControlStateValueOn);
            }];
            continue;
        }

        NSTextField * labelField = [NSTextField labelWithString:[label stringByAppendingString:@":"]];
        labelField.alignment = NSTextAlignmentRight;
        labelField.frame = NSMakeRect(0, y + 3, 190, 17);
        [accessory addSubview:labelField];

        if ([type isEqualToString:@"choice"])
        {
            NSPopUpButton * popUp = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(198, y - 1, 180, 24) pullsDown:NO];
            for (id option in parameter[@"options"])
            {
                [popUp addItemWithTitle:[option description]];
            }
            if (defaultValue != nil)
            {
                [popUp selectItemWithTitle:[defaultValue description]];
            }
            popUp.target = self;
            popUp.action = @selector(controlChanged:);
            [accessory addSubview:popUp];
            [readers addObject:^(NSMutableDictionary * values) {
                values[name] = popUp.titleOfSelectedItem ?: @"";
            }];
        }
        else
        {
            NSTextField * field = [[NSTextField alloc] initWithFrame:NSMakeRect(198, y, 100, 22)];
            field.stringValue = defaultValue ? [defaultValue description] : @"";
            field.delegate = self;
            [accessory addSubview:field];
            BOOL isNumber = [type isEqualToString:@"number"];
            if (isNumber == NO)
            {
                // text can be long, such as a list of colors
                field.frame = NSMakeRect(198, y, 182, 22);
                field.usesSingleLineMode = YES;
                field.cell.scrollable = YES;
            }
            BOOL isColorList = [type isEqualToString:@"colors"];
            if (isColorList || isColorParameter(parameter))
            {
                BOOL canBeNone = (isColorList == NO) && [parameter[@"none"] isEqual:@YES];
                CGFloat swatchWidth = isColorList ? 88 : 44;
                CGFloat end = canBeNone ? 356 : 380;
                field.frame = NSMakeRect(198, y, end - 4 - swatchWidth - 198, 22);
                JSUtilityColorSwatches * swatches = [[JSUtilityColorSwatches alloc] initWithFrame:
                        NSMakeRect(end - swatchWidth, y, swatchWidth, 22) field:field isList:isColorList];
                swatches.label = label;
                swatches.allowsAlpha = ([parameter[@"alpha"] isEqual:@NO] == NO);
                [swatches readField];
                __weak JSUtilityRunner * weakRunner = self;
                swatches.changeHandler = ^{
                    [weakRunner schedulePreview];
                };
                [accessory addSubview:swatches];
                [self.colorSwatches setObject:swatches forKey:field];
                if (canBeNone)
                {
                    NSButton * noneButton = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"circle.slash"
                            accessibilityDescription:@"No color"] target:self action:@selector(noColorClicked:)];
                    noneButton.bordered = NO;
                    noneButton.title = @"";
                    noneButton.imagePosition = NSImageOnly;
                    noneButton.frame = NSMakeRect(358, y, 22, 22);
                    noneButton.toolTip = @"No color";
                    noneButton.accessibilityLabel = [label stringByAppendingString:@", no color"];
                    [accessory addSubview:noneButton];
                }
            }
            NSArray<NSNumber *> * range = isNumber ? sliderRange(parameter[@"slider"]) : nil;
            if (range != nil)
            {
                NSSlider * slider = [NSSlider sliderWithValue:field.doubleValue minValue:range[0].doubleValue
                        maxValue:range[1].doubleValue target:self action:@selector(sliderChanged:)];
                slider.frame = NSMakeRect(196, y, 108, 22);
                slider.accessibilityLabel = label;
                field.frame = NSMakeRect(307, y, 52, 22);
                [accessory addSubview:slider];
                [self.sliderFields setObject:field forKey:slider];
                [self.sliderSteps setObject:range[2] forKey:slider];
            }
            if (isNumber)
            {
                // like the field, the stepper can go beyond the slider, up to the limits of the parameter
                NSStepper * stepper = [[NSStepper alloc] initWithFrame:NSZeroRect];
                id min = parameter[@"min"];
                id max = parameter[@"max"];
                stepper.minValue = [min isKindOfClass:[NSNumber class]] ? [min doubleValue] : -1000000;
                stepper.maxValue = [max isKindOfClass:[NSNumber class]] ? [max doubleValue] : 1000000;
                stepper.increment = range ? range[2].doubleValue : 1;
                stepper.valueWraps = NO;
                stepper.doubleValue = field.doubleValue;
                stepper.accessibilityLabel = label;
                stepper.target = self;
                stepper.action = @selector(stepperChanged:);
                [stepper sizeToFit];
                [stepper setFrameOrigin:NSMakePoint(NSMaxX(field.frame) + 2, NSMidY(field.frame) - NSHeight(stepper.frame) / 2.0)];
                [accessory addSubview:stepper];
                [self.stepperFields setObject:field forKey:stepper];
            }
            [readers addObject:^(NSMutableDictionary * values) {
                if (isNumber)
                {
                    values[name] = @(field.doubleValue);
                }
                else
                {
                    values[name] = field.stringValue;
                }
            }];
        }
    }

    [firstViews addObject:@(accessory.subviews.count)];

    NSButton * selectionCheckbox = nil;
    if (usesSelection)
    {
        y -= rowHeight;
        NSString * selectionLabel = self.utility[@"selectionLabel"];
        selectionCheckbox = [NSButton checkboxWithTitle:(selectionLabel.length > 0) ? selectionLabel :
                @"Use only the selected elements" target:nil action:nil];
        selectionCheckbox.frame = NSMakeRect(0, y, 380, 22);
        selectionCheckbox.enabled = (selectedIds.count > 0);
        selectionCheckbox.state = (selectedIds.count > 0) ? NSControlStateValueOn : NSControlStateValueOff;   // a selection is probably meant
        selectionCheckbox.target = self;
        selectionCheckbox.action = @selector(controlChanged:);
        [accessory addSubview:selectionCheckbox];
    }

    if (rowCount > 0 || showsPreview)
    {
        alert.accessoryView = accessory;
    }

    NSMutableArray<NSArray<NSView *> *> * rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < parameters.count; i++)
    {
        NSUInteger first = firstViews[i].unsignedIntegerValue;
        [rows addObject:[accessory.subviews subarrayWithRange:NSMakeRange(first, firstViews[i + 1].unsignedIntegerValue - first)]];
    }
    NSMutableArray<NSNumber *> * places = [NSMutableArray array];       // how many rows are above each row now
    for (NSUInteger i = 0; i <= parameters.count; i++)
    {
        [places addObject:@(i)];
    }

    __weak JSUtilityRunner * weakSelf = self;
    self.layOutRows = ^{
        weakSelf.readControls();
        NSUInteger place = 0;
        for (NSUInteger i = 0; i <= parameters.count; i++)
        {
            BOOL isSelectionRow = (i == parameters.count);      // the last one, which is always shown
            BOOL shown = isSelectionRow || parameterIsShown(parameters[i], weakSelf.parameterValues);
            NSArray * views = (isSelectionRow == NO) ? rows[i] : (selectionCheckbox != nil) ? @[selectionCheckbox] : @[];
            for (NSView * view in views)
            {
                view.hidden = !shown;
                if (shown)
                {
                    [view setFrameOrigin:NSMakePoint(NSMinX(view.frame),
                            NSMinY(view.frame) + (places[i].doubleValue - place) * rowHeight)];
                }
            }
            if (shown)
            {
                places[i] = @(place);
                place++;
            }
        }
    };
    self.readControls = ^{
        NSMutableDictionary * values = [NSMutableDictionary dictionary];
        for (void (^reader)(NSMutableDictionary *) in readers)
        {
            reader(values);
        }
        weakSelf.parameterValues = values;
        BOOL selectedOnly = (selectionCheckbox != nil) && (selectionCheckbox.state == NSControlStateValueOn);
        weakSelf.selectedIds = selectedOnly ? selectedIds : @[];
    };
    self.layOutRows();
    if (showsPreview)
    {
        [self startPreviewInView:accessory];
    }

    [alert beginSheetModalForWindow:self.windowController.window completionHandler:^(NSModalResponse response) {
        [self stopPreview];
        for (JSUtilityColorSwatches * swatches in self.colorSwatches.objectEnumerator)
        {
            [swatches stop];
        }
        if (response != NSAlertFirstButtonReturn)
        {
            [self finish];
            return;
        }

        self.readControls();
        [self startHiddenWebView];
    }];
}

#pragma mark - running

// so that nothing in a copy of the document runs
static BOOL removeScripts(NSXMLDocument * copy)
{
    NSArray * scripts = [copy nodesForXPath:@"//*[local-name()='script']" error:NULL];
    for (NSXMLNode * script in scripts)
    {
        [script detach];
    }
    for (NSXMLNode * handler in [copy nodesForXPath:@"//@*[starts-with(local-name(), 'on')]" error:NULL])
    {
        [handler detach];
    }
    return (scripts.count > 0);
}

// returns the copy of the document that the hidden web view loads
- (NSXMLDocument *)startHiddenWebView
{
    MacSVGDocument * document = self.windowController.document;
    WebView * liveWebView = self.windowController.svgWebKitController.svgWebView;

    // the time of the animations in the document window, so that animated drawings are measured as shown
    NSString * timeString = [liveWebView stringByEvaluatingJavaScriptFromString:
            @"document.documentElement.getCurrentTime ? document.documentElement.getCurrentTime() : 0"];
    self.animationTime = timeString.doubleValue;

    NSXMLDocument * copy = [document.svgXmlDocument copy];
    self.hasScripts = removeScripts(copy);

    NSSize size = liveWebView.bounds.size;
    [self makeHiddenWebViewWithSize:NSMakeSize(MAX(size.width, 400), MAX(size.height, 300))];

    if (self.completion != nil)
    {
        // the web view does not retain its delegates
        self.networkPolicy = [ScriptNetworkPolicy previewPolicyForXMLDocument:copy];
        self.hiddenWebView.resourceLoadDelegate = self.networkPolicy;
    }

    if ([document loadSafePage:copy.XMLData MIMEType:@"image/svg+xml" inFrame:self.hiddenWebView.mainFrame] == NO)
    {
        [self.hiddenWebView.mainFrame loadData:copy.XMLData MIMEType:@"image/svg+xml"
                textEncodingName:@"UTF-8" baseURL:nil];
    }

    if (self.previewView == nil)
    {
        [self performSelector:@selector(timedOut) withObject:nil afterDelay:20.0];
    }
    return copy;
}

- (void)makeHiddenWebViewWithSize:(NSSize)size
{
    NSRect frame = NSMakeRect(0, 0, size.width, size.height);
    self.hiddenWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(-3000, -3000, frame.size.width, frame.size.height)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    self.hiddenWindow.releasedWhenClosed = NO;

    self.hiddenWebView = [[WebView alloc] initWithFrame:frame];
    self.hiddenWebView.drawsBackground = NO;
    self.hiddenWebView.frameLoadDelegate = self;

    // its own preferences: the standard ones are shared with the document windows, where JavaScript may be off
    WebPreferences * preferences = [[WebPreferences alloc] initWithIdentifier:@"JSUtilityRunner"];
    preferences.javaScriptEnabled = YES;
    preferences.javaScriptCanOpenWindowsAutomatically = NO;
    self.hiddenWebView.preferences = preferences;
    self.hiddenWindow.contentView = self.hiddenWebView;
}

- (void)timedOut
{
    [self showError:@"The utility did not finish in 20 seconds and was stopped."];
}

- (void)webView:(WebView *)sender didClearWindowObject:(WebScriptObject *)windowObject forFrame:(WebFrame *)frame
{
    [self.networkPolicy removeFeaturesFromWindowObject:windowObject];
}

- (void)webView:(WebView *)sender didFinishLoadForFrame:(WebFrame *)frame
{
    if (sender == self.previewView)
    {
        return;
    }
    if (self.examplesCompletion != nil)
    {
        if (frame == sender.mainFrame)
        {
            [self scheduleNextExample];
        }
        return;
    }
    if (frame == sender.mainFrame && self.previewView != nil)
    {
        [self performSelector:@selector(previewBecameReady) withObject:nil afterDelay:0.2
                inModes:@[NSRunLoopCommonModes]];
    }
    else if (frame == sender.mainFrame)
    {
        // let the layout settle
        [self performSelector:@selector(execute) withObject:nil afterDelay:0.2];
    }
}

- (void)webView:(WebView *)sender didFailLoadWithError:(NSError *)error forFrame:(WebFrame *)frame
{
    if (self.previewView != nil)
    {
        self.previewLabel.stringValue = error.localizedDescription ?: @"";
        return;
    }
    [self showError:error.localizedDescription];
}

- (void)webView:(WebView *)sender didFailProvisionalLoadWithError:(NSError *)error forFrame:(WebFrame *)frame
{
    if (self.previewView != nil)
    {
        self.previewLabel.stringValue = error.localizedDescription ?: @"";
        return;
    }
    [self showError:error.localizedDescription];
}

static NSString * jsonString(id object)
{
    NSData * data = [NSJSONSerialization dataWithJSONObject:object options:0 error:NULL];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"null";
}

- (void)execute
{
    if (self.finished)
    {
        return;
    }
    NSString * problem = nil;
    NSDictionary * result = [self evaluateUtility:&problem];
    if (result == nil)
    {
        [self showError:problem];
        return;
    }
    [self applyResult:result];
}

// The shape as a path, enlarged by scale: segments like ["C", x1, y1, x2, y2, x, y], with M, L, Q, C and Z only.
// NULL if there is something else in it.
static CGPathRef createPathFromSegments(NSArray * segments, CGFloat scale)
{
    static NSDictionary<NSString *, NSNumber *> * counts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        counts = @{@"M": @2, @"L": @2, @"Q": @4, @"C": @6, @"Z": @0};
    });
    if ([segments isKindOfClass:[NSArray class]] == NO)
    {
        return NULL;
    }
    CGMutablePathRef path = CGPathCreateMutable();
    for (NSArray * segment in segments)
    {
        NSString * command = ([segment isKindOfClass:[NSArray class]] && segment.count > 0) ? segment[0] : nil;
        NSNumber * count = [command isKindOfClass:[NSString class]] ? counts[command] : nil;
        BOOL valid = (count != nil) && (segment.count == count.unsignedIntegerValue + 1) &&
                (CGPathIsEmpty(path) == NO || [command isEqualToString:@"M"]);
        CGFloat v[6] = {0};
        for (NSUInteger i = 1; valid && i < segment.count; i++)
        {
            valid = [segment[i] isKindOfClass:[NSNumber class]] && isfinite([segment[i] doubleValue] * scale);
            v[i - 1] = valid ? [segment[i] doubleValue] * scale : 0;
        }
        if (valid == NO)
        {
            CGPathRelease(path);
            return NULL;
        }
        switch ([command characterAtIndex:0])
        {
            case 'M': CGPathMoveToPoint(path, NULL, v[0], v[1]); break;
            case 'L': CGPathAddLineToPoint(path, NULL, v[0], v[1]); break;
            case 'Q': CGPathAddQuadCurveToPoint(path, NULL, v[0], v[1], v[2], v[3]); break;
            case 'C': CGPathAddCurveToPoint(path, NULL, v[0], v[1], v[2], v[3], v[4], v[5]); break;
            default: CGPathCloseSubpath(path); break;
        }
    }
    return path;
}

// macsvg.combinePaths, which describes the arguments; nil if the shapes could not be combined
static NSArray * combinePaths(NSString * operation, NSArray<NSDictionary *> * shapes)
{
    CGPathRef (*combine)(CGPathRef, CGPathRef, bool) =
            [operation isEqual:@"unite"] ? CGPathCreateCopyByUnioningPath :
            [operation isEqual:@"subtract"] ? CGPathCreateCopyBySubtractingPath :
            [operation isEqual:@"intersect"] ? CGPathCreateCopyByIntersectingPath :
            [operation isEqual:@"exclude"] ? CGPathCreateCopyBySymmetricDifferenceOfPath : NULL;
    if (combine == NULL || [shapes isKindOfClass:[NSArray class]] == NO)
    {
        return nil;
    }

    // Core Graphics is less exact with small numbers, so all shapes are enlarged to the same large size
    CGFloat largest = 0;
    for (NSDictionary * shape in shapes)
    {
        CGPathRef path = [shape isKindOfClass:[NSDictionary class]] ? createPathFromSegments(shape[@"segments"], 1) : NULL;
        if (path == NULL)
        {
            return nil;
        }
        CGRect box = CGPathGetPathBoundingBox(path);
        if (CGRectIsNull(box) == NO)
        {
            largest = MAX(largest, MAX(MAX(fabs(CGRectGetMinX(box)), fabs(CGRectGetMaxX(box))),
                    MAX(fabs(CGRectGetMinY(box)), fabs(CGRectGetMaxY(box)))));
        }
        CGPathRelease(path);
    }
    CGFloat scale = (largest > 0) ? 100000.0 / largest : 1;

    CGPathRef result = NULL;
    for (NSDictionary * shape in shapes)
    {
        CGPathRef path = createPathFromSegments(shape[@"segments"], scale);
        CGPathRef area = (path != NULL) ? CGPathCreateCopyByNormalizing(path, [shape[@"evenOdd"] boolValue]) : NULL;
        CGPathRef next = (area == NULL) ? NULL : (result == NULL) ? CGPathRetain(area) : combine(result, area, false);
        CGPathRelease(path);
        CGPathRelease(area);
        CGPathRelease(result);
        result = next;
        if (result == NULL)
        {
            return nil;
        }
    }

    NSMutableArray * segments = [NSMutableArray array];
    if (result != NULL)
    {
        CGPathApplyWithBlock(result, ^(const CGPathElement * element) {
            static const char * const commands[] = {"M", "L", "Q", "C", "Z"};
            static const int points[] = {1, 1, 2, 3, 0};
            NSMutableArray * segment = [NSMutableArray arrayWithObject:@(commands[element->type])];
            for (int i = 0; i < points[element->type]; i++)
            {
                [segment addObject:@(element->points[i].x / scale)];
                [segment addObject:@(element->points[i].y / scale)];
            }
            [segments addObject:segment];
        });
        CGPathRelease(result);
    }
    return segments;
}

// runs the utility in the hidden web view, with parameterValues and selectedIds; nil if there was a problem
- (NSDictionary *)evaluateUtility:(NSString **)problem
{
    NSString * script = [NSString stringWithFormat:
        @"(function() {\n"
        // the preview uses the page again, so what a utility changes in it is undone
        @"  var __observer = %@ ? new MutationObserver(function() {}) : null;\n"
        @"  function __restore() {\n"
        @"    if (!__observer) { return; }\n"
        @"    var records = __observer.takeRecords().reverse();\n"
        @"    __observer.disconnect();\n"
        @"    records.forEach(function(record) {\n"
        @"      var node = record.target;\n"
        @"      if (record.type === 'characterData') {\n"
        @"        node.data = record.oldValue;\n"
        @"      } else if (record.type === 'attributes') {\n"
        @"        if (record.oldValue === null) { node.removeAttributeNS(record.attributeNamespace, record.attributeName); }\n"
        @"        else { node.setAttributeNS(record.attributeNamespace, record.attributeName, record.oldValue); }\n"
        @"      } else {\n"
        @"        record.addedNodes.forEach(function(added) { node.removeChild(added); });\n"
        @"        record.removedNodes.forEach(function(removed) { node.insertBefore(removed, record.nextSibling); });\n"
        @"      }\n"
        @"    });\n"
        @"  }\n"
        @"  if (__observer) {\n"
        @"    __observer.observe(document, {subtree: true, childList: true, attributes: true, attributeOldValue: true,\n"
        @"        characterData: true, characterDataOldValue: true});\n"
        @"  }\n"
        @"  try {\n"
        @"    var __definition = null;\n"
        @"    function macsvgUtility(definition) { __definition = definition; }\n"
        @"%@\n"
        @"%@\n"
        @"    if (!__definition || typeof __definition.run !== 'function') {\n"
        @"      return JSON.stringify({error: 'The file does not define a utility.'});\n"
        @"    }\n"
        @"    var svg = document.documentElement;\n"
        @"    var time = %f;\n"
        @"    if (time > 0 && svg.pauseAnimations) { svg.pauseAnimations(); svg.setCurrentTime(time); }\n"
        @"    var result = __definition.run({svg: svg, document: document, selectedIds: %@,\n"
        @"        parameters: %@, time: time, hasScripts: %@});\n"
        @"    [result && result.add, result && result.replace].forEach(function(list) {\n"
        @"      if (Array.isArray(list)) {\n"
        @"        list.forEach(function(one) { if (one && typeof one.svg === 'string') { one.svg = macsvg.splitAlpha(one.svg); } });\n"
        @"      }\n"
        @"    });\n"
        @"    return JSON.stringify(result || {});\n"
        @"  } catch (error) {\n"
        @"    return JSON.stringify({error: String((error && error.message) || error)});\n"
        @"  } finally {\n"
        @"    __restore();\n"
        @"  }\n"
        @"})()",
        (self.previewView != nil) ? @"true" : @"false",
        [[JSUtilityLibrary sharedLibrary] helpersSource],
        self.utility[@"source"],
        self.animationTime,
        jsonString(self.selectedIds),
        jsonString(self.parameterValues),
        self.hasScripts ? @"true" : @"false"];

    self.hiddenWebView.mainFrame.javaScriptContext[@"__macsvgCombinePaths"] = ^NSArray *(NSString * operation, NSArray * shapes) {
        return combinePaths(operation, shapes);
    };
    NSString * resultString = [self.hiddenWebView stringByEvaluatingJavaScriptFromString:script];
    if (resultString.length == 0)
    {
        *problem = @"The utility could not run. Check its JavaScript for errors.";
        return nil;
    }

    NSDictionary * result = [NSJSONSerialization JSONObjectWithData:[resultString dataUsingEncoding:NSUTF8StringEncoding]
            options:0 error:NULL];
    if ([result isKindOfClass:[NSDictionary class]] == NO)
    {
        *problem = @"The utility returned something that is not a result.";
        return nil;
    }
    if ([result[@"error"] isKindOfClass:[NSString class]])
    {
        *problem = result[@"error"];
        return nil;
    }
    return result;
}

#pragma mark - applying

static NSString * attributeValueString(id value)
{
    if ([value isKindOfClass:[NSString class]])
    {
        return value;
    }
    if ([value isKindOfClass:[NSNumber class]])
    {
        return [value stringValue];
    }
    return nil;
}

// why the changes of a utility that an AI app runs cannot be applied
- (NSString *)problemWithApplyingPlan:(NSArray *)plan
{
    MacSVGDocument * document = self.windowController.document;
    if (document == nil)
    {
        return @"The document was closed.";
    }
    NSString * busy = [MCPDocumentEditor reasonAgainstEditingDocument:document];
    if (busy != nil)
    {
        return busy;
    }
    if ([document.svgXmlDocument.XMLString isEqualToString:self.sourceAtStart] == NO)
    {
        return @"The document changed while the utility was running. Try again.";
    }
    for (NSDictionary * step in plan)
    {
        NSDictionary * set = step[@"set"];
        for (NSString * name in set)
        {
            NSString * value = attributeValueString(set[name]);
            NSString * problem = (value == nil) ? nil :
                    [MCPDocumentEditor problemWithSettingAttribute:name value:value onElement:step[@"element"]];
            if (problem != nil)
            {
                return problem;
            }
        }
    }
    return nil;
}

static NSArray * elementsWithIds(MacSVGDocument * document)
{
    return [document.svgXmlDocument nodesForXPath:@"//*[@macsvgid]" error:NULL] ?: @[];
}

static NSString * idOfElement(NSXMLElement * element)
{
    return [element attributeForName:@"macsvgid"].stringValue ?: @"";
}

static NSString * messageOfResult(NSDictionary * result)
{
    return [result[@"message"] isKindOfClass:[NSString class]] ? result[@"message"] : @"";
}

// The changes in the result, with the elements of the document that they are about: plan, additions,
// replacements and deletions. Those about elements that the document does not have are left out.
static NSDictionary<NSString *, NSArray *> * stepsFromResult(NSDictionary * result, MacSVGDocument * document)
{
    NSXMLElement * root = document.svgXmlDocument.rootElement;

    NSMutableArray * plan = [NSMutableArray array];
    for (NSDictionary * change in ([result[@"changes"] isKindOfClass:[NSArray class]] ? result[@"changes"] : @[]))
    {
        if ([change isKindOfClass:[NSDictionary class]] == NO)
        {
            continue;
        }
        NSString * target = change[@"target"];
        NSXMLElement * element = nil;
        if ([target isEqualToString:@"root"])
        {
            element = root;
        }
        else if ([target isKindOfClass:[NSString class]])
        {
            element = [document xmlElementForMacsvgid:target];
        }
        if (element == nil)
        {
            continue;
        }
        [plan addObject:@{@"element": element,
            @"set": [change[@"set"] isKindOfClass:[NSDictionary class]] ? change[@"set"] : @{},
            @"remove": [change[@"remove"] isKindOfClass:[NSArray class]] ? change[@"remove"] : @[]}];
    }

    // new elements: [{parent: 'root' or a macsvgid, svg: '<path .../>', before: a macsvgid}]; they go in front of
    // the child of parent that before names, or else at the end
    NSMutableArray * additions = [NSMutableArray array];
    for (NSDictionary * add in ([result[@"add"] isKindOfClass:[NSArray class]] ? result[@"add"] : @[]))
    {
        if (([add isKindOfClass:[NSDictionary class]] == NO) || ([add[@"svg"] isKindOfClass:[NSString class]] == NO))
        {
            continue;
        }
        NSString * parentTarget = add[@"parent"];
        NSXMLElement * parent = root;
        if ([parentTarget isKindOfClass:[NSString class]] && ([parentTarget isEqualToString:@"root"] == NO))
        {
            parent = [document xmlElementForMacsvgid:parentTarget];
        }
        if (parent != nil)
        {
            NSXMLElement * before = [add[@"before"] isKindOfClass:[NSString class]] ?
                    [document xmlElementForMacsvgid:add[@"before"]] : nil;
            [additions addObject:(before != nil) ? @{@"parent": parent, @"svg": add[@"svg"], @"before": before} :
                    @{@"parent": parent, @"svg": add[@"svg"]}];
        }
    }

    // replacements: [{target: a macsvgid, svg: '<path .../>'}], the new element takes the old one's place and id
    NSMutableArray * replacements = [NSMutableArray array];
    for (NSDictionary * replace in ([result[@"replace"] isKindOfClass:[NSArray class]] ? result[@"replace"] : @[]))
    {
        if (([replace isKindOfClass:[NSDictionary class]] == NO) || ([replace[@"svg"] isKindOfClass:[NSString class]] == NO) ||
                ([replace[@"target"] isKindOfClass:[NSString class]] == NO))
        {
            continue;
        }
        NSXMLElement * element = [document xmlElementForMacsvgid:replace[@"target"]];
        if (element != nil)
        {
            [replacements addObject:@{@"element": element, @"svg": replace[@"svg"]}];
        }
    }

    // deletions: [a macsvgid, ...], the elements go with everything inside them
    NSMutableArray * deletions = [NSMutableArray array];
    for (NSString * target in ([result[@"delete"] isKindOfClass:[NSArray class]] ? result[@"delete"] : @[]))
    {
        NSXMLElement * element = [target isKindOfClass:[NSString class]] ? [document xmlElementForMacsvgid:target] : nil;
        if ((element != nil) && (element != root) && ([deletions containsObject:element] == NO))
        {
            [deletions addObject:element];
        }
    }

    return @{@"plan": plan, @"additions": additions, @"replacements": replacements, @"deletions": deletions};
}

static BOOL hasSteps(NSDictionary<NSString *, NSArray *> * steps)
{
    return (steps[@"plan"].count > 0) || (steps[@"additions"].count > 0) || (steps[@"replacements"].count > 0) ||
            (steps[@"deletions"].count > 0);
}

// Makes the changes in a copy of the document, and returns why some of them were left out, or nil. The preview uses
// it too, so that it shows what Run will do.
static NSString * performSteps(NSDictionary<NSString *, NSArray *> * steps, MacSVGDocument * document)
{
    NSString * additionProblem = nil;
    for (NSDictionary * step in steps[@"plan"])
    {
        NSXMLElement * element = step[@"element"];
        NSDictionary * set = step[@"set"];
        for (NSString * name in set)
        {
            NSString * value = attributeValueString(set[name]);
            if (value == nil)
            {
                [element removeAttributeForName:name];
                continue;
            }
            NSXMLNode * node = [element attributeForName:name];
            if (node != nil)
            {
                node.stringValue = value;
            }
            else
            {
                [element addAttribute:[NSXMLNode attributeWithName:name stringValue:value]];
            }
        }
        for (NSString * name in step[@"remove"])
        {
            if ([name isKindOfClass:[NSString class]])
            {
                [element removeAttributeForName:name];
            }
        }
    }

    for (NSDictionary * replace in steps[@"replacements"])
    {
        NSString * problem = [MCPDocumentEditor swapElement:replace[@"element"] withSVG:replace[@"svg"] document:document];
        if ((problem != nil) && (additionProblem == nil))
        {
            additionProblem = problem;
        }
    }

    // before the additions, so that a new element can have the id of a deleted one
    for (NSXMLElement * element in steps[@"deletions"])
    {
        [element detach];
    }

    for (NSDictionary * add in steps[@"additions"])
    {
        if ([add[@"parent"] rootDocument] == nil)
        {
            additionProblem = additionProblem ?: @"Some new elements were left out, because the element they belong in was deleted.";
            continue;
        }
        NSXMLElement * parent = add[@"parent"];
        NSUInteger count = parent.childCount;
        NSString * problem = [MCPDocumentEditor insertSVG:add[@"svg"] intoParent:parent document:document];
        NSXMLElement * before = add[@"before"];
        if (before != nil && before.parent == parent)
        {
            for (NSUInteger i = count; i < parent.childCount; i++)
            {
                NSXMLNode * child = [parent childAtIndex:i];
                [child detach];
                [parent insertChild:child atIndex:before.index];
            }
        }
        if ((problem != nil) && (additionProblem == nil))
        {
            additionProblem = problem;
        }
    }
    return additionProblem;
}

- (void)applyResult:(NSDictionary *)result
{
    MacSVGDocument * document = self.windowController.document;
    NSString * message = messageOfResult(result);
    NSDictionary<NSString *, NSArray *> * steps = stepsFromResult(result, document);
    NSArray * plan = steps[@"plan"];

    NSMutableSet * idsBefore = nil;
    if (self.completion != nil)
    {
        NSString * problem = [self problemWithApplyingPlan:plan];
        if (problem != nil)
        {
            [self showError:problem];
            return;
        }
        idsBefore = [NSMutableSet set];
        for (NSXMLElement * element in elementsWithIds(document))
        {
            [idsBefore addObject:idOfElement(element)];
        }
    }

    __block NSString * additionProblem = nil;
    if (hasSteps(steps))
    {
        NSString * problem = [MCPDocumentEditor changeDocument:document actionName:(self.completion != nil) ?
                [@"AI " stringByAppendingString:self.utility[@"name"]] : self.utility[@"name"]
                inCopy:^NSString *(MacSVGDocument * copy) {
            additionProblem = performSteps(stepsFromResult(result, copy), copy);
            return nil;     // the other changes are still useful
        }];
        if (problem != nil)
        {
            [self showError:problem];
            return;
        }
    }

    if (additionProblem != nil)
    {
        message = [message stringByAppendingFormat:@"%@%@", (message.length > 0) ? @"\n" : @"", additionProblem];
    }

    if ((message.length == 0) && (hasSteps(steps) == NO))
    {
        message = @"The utility made no changes.";
    }

    if (self.completion != nil)
    {
        NSMutableArray * changed = [NSMutableArray array];
        NSMutableArray * added = [NSMutableArray array];
        NSMutableSet * idsAfter = [NSMutableSet set];
        NSMutableSet * changedIds = [NSMutableSet set];
        for (NSDictionary * step in plan)
        {
            [changedIds addObject:idOfElement(step[@"element"])];
        }
        for (NSXMLElement * element in elementsWithIds(document))
        {
            NSString * macsvgid = idOfElement(element);
            [idsAfter addObject:macsvgid];
            if ([idsBefore containsObject:macsvgid] == NO)
            {
                // not the ones inside another new element
                if ((element.parent.kind != NSXMLElementKind) ||
                        [idsBefore containsObject:idOfElement((NSXMLElement *)element.parent)])
                {
                    [added addObject:element];
                }
            }
            else if ([changedIds containsObject:macsvgid])
            {
                [changed addObject:element];
            }
        }
        [idsBefore minusSet:idsAfter];
        void (^completion)(NSDictionary *, NSString *) = self.completion;
        [self finish];
        completion(@{@"message": message, @"changed": changed, @"added": added, @"removed": @(idsBefore.count)}, nil);
        return;
    }

    NSWindow * window = self.windowController.window;
    [self cleanUp];
    if (message.length > 0)
    {
        NSAlert * alert = [[NSAlert alloc] init];
        alert.messageText = self.utility[@"name"];
        alert.informativeText = message;
        [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response) {
            [self finish];
        }];
    }
    else
    {
        [self finish];
    }
}

#pragma mark - preview

// The preview runs the utility in the hidden web view, as Run does, makes the changes in a copy of the document, and
// shows the copy in a web view in the sheet. The document itself is not touched.
- (void)startPreviewInView:(NSView *)accessory
{
    CGFloat top = NSHeight(accessory.frame);
    NSRect frame = NSMakeRect(kPreviewX, top - kPreviewHeight, kPreviewWidth, kPreviewHeight);

    NSBox * border = [[NSBox alloc] initWithFrame:NSInsetRect(frame, -1, -1)];
    border.boxType = NSBoxCustom;
    border.titlePosition = NSNoTitle;
    border.borderColor = [NSColor separatorColor];
    border.contentViewMargins = NSZeroSize;
    [accessory addSubview:border];

    self.previewView = [[JSUtilityPreviewView alloc] initWithFrame:frame];
    WebPreferences * preferences = [[WebPreferences alloc] initWithIdentifier:@"JSUtilityPreview"];
    preferences.javaScriptEnabled = YES;        // for showPreview; the copy itself has no scripts
    preferences.javaScriptCanOpenWindowsAutomatically = NO;
    self.previewView.preferences = preferences;
    self.previewView.frameLoadDelegate = self;
    self.previewView.accessibilityLabel = @"Preview";
    [accessory addSubview:self.previewView];
    NSData * emptyPage = [@"<svg xmlns=\"http://www.w3.org/2000/svg\"/>" dataUsingEncoding:NSUTF8StringEncoding];
    if ([(MacSVGDocument *)self.windowController.document loadSafePage:emptyPage MIMEType:@"image/svg+xml"
            inFrame:self.previewView.mainFrame] == NO)
    {
        [self.previewView.mainFrame loadData:emptyPage MIMEType:@"image/svg+xml" textEncodingName:@"UTF-8" baseURL:nil];
    }

    NSSegmentedControl * viewSwitch = [NSSegmentedControl segmentedControlWithLabels:@[@"Whole Drawing", @"Changes Only"]
            trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(previewSwitchChanged:)];
    viewSwitch.selectedSegment = [[NSUserDefaults standardUserDefaults] boolForKey:kPreviewChangesOnlyKey] ? 1 : 0;
    viewSwitch.accessibilityLabel = @"Preview shows";
    [viewSwitch setToolTip:@"The drawing with the changes" forSegment:0];
    [viewSwitch setToolTip:@"Only the selected elements and those that the utility adds or changes, on gray" forSegment:1];
    [viewSwitch sizeToFit];
    [viewSwitch setFrameOrigin:NSMakePoint(NSMidX(frame) - NSWidth(viewSwitch.frame) / 2.0,
            NSMinY(frame) - 4 - NSHeight(viewSwitch.frame))];
    [accessory addSubview:viewSwitch];

    self.previewLabel = [NSTextField wrappingLabelWithString:@"Preparing the preview…"];
    self.previewLabel.selectable = NO;
    self.previewLabel.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
    self.previewLabel.textColor = [NSColor secondaryLabelColor];
    self.previewLabel.maximumNumberOfLines = 3;
    self.previewLabel.frame = NSMakeRect(kPreviewX, top - kPreviewHeight - kPreviewSwitchHeight - kPreviewLabelHeight, kPreviewWidth,
            kPreviewLabelHeight - 4);
    [accessory addSubview:self.previewLabel];

    self.previewDocument = [[MacSVGDocument alloc] init];
    self.previewDocument.macSVGPluginCallbacks = nil;       // it keeps the document alive
    self.previewSource = [self startHiddenWebView];
}

- (void)previewBecameReady
{
    self.previewIsReady = YES;
    [self updatePreview];
}

- (void)previewSwitchChanged:(NSSegmentedControl *)sender
{
    [[NSUserDefaults standardUserDefaults] setBool:(sender.selectedSegment == 1) forKey:kPreviewChangesOnlyKey];
    [self schedulePreview];
}

- (void)controlChanged:(id)sender
{
    self.layOutRows();
    [self schedulePreview];
}

- (void)sliderChanged:(NSSlider *)slider
{
    double step = [self.sliderSteps objectForKey:slider].doubleValue;
    double value = slider.minValue + round((slider.doubleValue - slider.minValue) / step) * step;
    value = MIN(value, slider.maxValue);
    NSTextField * field = [self.sliderFields objectForKey:slider];
    NSString * text = [NSString stringWithFormat:@"%.6g", value];
    if ([field.stringValue isEqualToString:text] == NO)
    {
        [field abortEditing];
        field.stringValue = text;
        [self updateStepperOfField:field];      // not the slider, which the user is dragging
        [self schedulePreview];
    }
}

- (void)stepperChanged:(NSStepper *)stepper
{
    NSTextField * field = [self.stepperFields objectForKey:stepper];
    [field abortEditing];
    field.stringValue = [NSString stringWithFormat:@"%.10g", stepper.doubleValue];
    [self updateControlsOfField:field];
    [self schedulePreview];
}

// the button at the end of a color that may be left out
- (void)noColorClicked:(NSButton *)button
{
    for (NSTextField * field in self.colorSwatches)
    {
        if (fabs(NSMinY(field.frame) - NSMinY(button.frame)) < 2 && field.hidden == NO)
        {
            [field abortEditing];
            field.stringValue = @"none";
            [[self.colorSwatches objectForKey:field] stop];
            [[self.colorSwatches objectForKey:field] readField];
            [self schedulePreview];
        }
    }
}

- (void)controlTextDidChange:(NSNotification *)notification
{
    [[self.colorSwatches objectForKey:notification.object] readField];
    [self updateControlsOfField:notification.object];
    [self schedulePreview];
}

// puts the slider and the stepper of a number at the value in its field
- (void)updateControlsOfField:(NSTextField *)field
{
    for (NSSlider * slider in self.sliderFields)
    {
        if ([self.sliderFields objectForKey:slider] == field)
        {
            slider.doubleValue = field.doubleValue;     // stops at the ends of the slider
        }
    }
    [self updateStepperOfField:field];
}

- (void)updateStepperOfField:(NSTextField *)field
{
    for (NSStepper * stepper in self.stepperFields)
    {
        if ([self.stepperFields objectForKey:stepper] == field)
        {
            stepper.doubleValue = field.doubleValue;
        }
    }
}

// The preview follows a slider while it moves. A slow utility gets longer pauses, so that the sheet stays usable.
- (void)schedulePreview
{
    if (self.previewIsReady == NO || self.previewIsScheduled)
    {
        return;
    }
    self.previewIsScheduled = YES;
    [self performSelector:@selector(updatePreview) withObject:nil
            afterDelay:MIN(1.0, MAX(0.04, 2.0 * self.previewDuration)) inModes:@[NSRunLoopCommonModes]];
}

- (void)updatePreview
{
    self.previewIsScheduled = NO;
    if (self.previewView == nil)
    {
        return;
    }
    NSDate * start = [NSDate date];
    self.readControls();

    self.previewDocument.svgXmlDocument = [self.previewSource copy];
    NSString * problem = nil;
    NSDictionary * result = [self evaluateUtility:&problem];
    NSString * message = problem;
    NSMutableSet * changedIds = [NSMutableSet set];
    if (result != nil)
    {
        NSDictionary * steps = stepsFromResult(result, self.previewDocument);
        for (NSDictionary * step in steps[@"plan"])
        {
            [changedIds addObject:idOfElement(step[@"element"])];
        }
        problem = performSteps(steps, self.previewDocument);

        // the new elements are those that the copy did not have
        NSSet * oldIds = [NSSet setWithArray:[self.previewSource objectsForXQuery:@"//@macsvgid/string()" error:NULL] ?: @[]];
        for (NSXMLElement * element in elementsWithIds(self.previewDocument))
        {
            if ([oldIds containsObject:idOfElement(element)] == NO)
            {
                [changedIds addObject:idOfElement(element)];
            }
        }
        message = messageOfResult(result);
        if (problem != nil)
        {
            message = [message stringByAppendingFormat:@"%@%@", (message.length > 0) ? @"\n" : @"", problem];
        }
        else if (message.length == 0 && hasSteps(steps) == NO)
        {
            message = @"The utility makes no changes.";
        }
    }
    self.previewLabel.stringValue = message ?: @"";
    self.previewLabel.toolTip = message;

    // The selected elements stay in sight, also while nothing changes yet or the utility leaves some of them alone
    [changedIds addObjectsFromArray:self.selectedIds];
    if (changedIds.count == 0)
    {
        NSString * rootId = idOfElement(self.previewDocument.svgXmlDocument.rootElement);
        if (rootId.length > 0)
        {
            [changedIds addObject:rootId];      // the whole drawing, rather than an empty page
        }
    }
    [self showPreviewOfElements:changedIds];
    self.previewDuration = -start.timeIntervalSinceNow;
}

// Puts the changed copy into the preview, scaled to fit. With Changes Only the elements that are not in the set are
// hidden, except what is never drawn itself, such as gradients and clip paths, which the others may need. The preview
// stands still at the time of the document, or plays if the utility has previewPlays, and then goes on from where it is.
- (void)showPreviewOfElements:(NSSet<NSString *> *)shownIds
{
    BOOL changesOnly = [[NSUserDefaults standardUserDefaults] boolForKey:kPreviewChangesOnlyKey];
    NSXMLDocument * copy = self.previewDocument.svgXmlDocument;
    removeScripts(copy);        // a utility may have added some

    NSString * script = [NSString stringWithFormat:
        @"(function(text, time, onlyIds, plays) {\n"
        @"  var parsed = new DOMParser().parseFromString(text, 'image/svg+xml');\n"
        @"  var svg = document.importNode(parsed.documentElement, true);\n"
        @"  var width = parseFloat(svg.getAttribute('width')), height = parseFloat(svg.getAttribute('height'));\n"
        @"  if (!svg.getAttribute('viewBox') && width > 0 && height > 0) {\n"
        @"    svg.setAttribute('viewBox', '0 0 ' + width + ' ' + height);\n"
        @"  }\n"
        @"  svg.setAttribute('width', '100%%');\n"
        @"  svg.setAttribute('height', '100%%');\n"
        @"  svg.setAttribute('preserveAspectRatio', 'xMidYMid meet');\n"
        @"  if (onlyIds) {\n"
        @"    var kept = {}, notDrawn = /^(defs|clipPath|mask|pattern|marker|symbol|linearGradient|radialGradient|filter|style)$/;\n"
        @"    onlyIds.forEach(function(id) { kept[id] = true; });\n"
        @"    var hide = function(element) {\n"
        @"      if (kept[element.getAttribute('macsvgid')]) { return true; }\n"
        @"      if (notDrawn.test(element.localName)) { return false; }\n"
        @"      var holdsKept = false;\n"
        @"      Array.prototype.slice.call(element.childNodes).forEach(function(child) {\n"
        @"        if (child.nodeType === 1 && hide(child)) { holdsKept = true; }\n"
        @"      });\n"
        @"      if (!holdsKept && element !== svg && element.style) {\n"
        @"        element.style.setProperty('visibility', 'hidden', 'important');\n"
        @"      }\n"
        @"      return holdsKept;\n"
        @"    };\n"
        @"    hide(svg);\n"
        @"    svg.style.background = '#dcdcdc';\n"
        @"  }\n"
        @"  var old = document.documentElement;\n"
        @"  if (plays && old.hasAttribute('data-plays')) { time = old.getCurrentTime(); }\n"
        @"  document.replaceChild(svg, old);\n"
        @"  svg.style.zoom = '1';\n"
        @"  if (svg.pauseAnimations) {\n"
        @"    if (plays) {\n"
        @"      svg.setAttribute('data-plays', '');\n"
        @"      svg.unpauseAnimations();\n"           // WebKit pauses a new page in a window behind others
        @"    } else {\n"
        @"      svg.pauseAnimations();\n"
        @"    }\n"
        @"    svg.setCurrentTime(time);\n"
        @"  }\n"
        @"})(%@[0], %f, %@, %@)", jsonString(@[copy.XMLString ?: @""]), self.animationTime,
        changesOnly ? jsonString(shownIds.allObjects) : @"null", [self.utility[@"previewPlays"] boolValue] ? @"true" : @"false"];
    [self.previewView stringByEvaluatingJavaScriptFromString:script];
}

// before Run, which starts again with a new copy, or Cancel
- (void)stopPreview
{
    if (self.previewView == nil)
    {
        return;
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self closeHiddenWebView];
    self.previewView.frameLoadDelegate = nil;
    [self.previewView stopLoading:self];
    [self.previewView removeFromSuperview];
    self.previewView = nil;
    self.previewDocument = nil;
    self.previewSource = nil;
}

#pragma mark - examples

// for a utility that works on elements and has no examples of its own
static NSString * const kSampleDrawing =
    @"<rect id=\"square\" x=\"15\" y=\"20\" width=\"50\" height=\"50\" fill=\"#4e79a7\"/>"
    @"<circle id=\"circle\" cx=\"105\" cy=\"60\" r=\"28\" fill=\"#f28e2b\"/>"
    @"<path id=\"triangle\" d=\"M150 110 L185 110 L167.5 75 Z\" fill=\"#59a14f\"/>";

+ (id)makeExamplesOfUtility:(NSDictionary *)utility completion:(void (^)(NSArray<NSDictionary *> * examples))completion
{
    JSUtilityRunner * runner = [[JSUtilityRunner alloc] init];
    runner.utility = utility;
    runner.examplesCompletion = completion;
    runner.finishedExamples = [NSMutableArray array];
    runner.waitingExamples = [NSMutableArray array];

    // a utility that the user wrote may have anything in its list
    for (id example in [utility[@"examples"] isKindOfClass:[NSArray class]] ? utility[@"examples"] : @[])
    {
        if ([example isKindOfClass:[NSDictionary class]])
        {
            [runner.waitingExamples addObject:example];
        }
    }
    if (runner.waitingExamples.count == 0)
    {
        [runner.waitingExamples addObject:[utility[@"usesSelection"] boolValue] ?
                @{@"title": @"Default settings", @"drawing": kSampleDrawing} : @{@"title": @"Default settings"}];
    }

    if (activeRunners == nil)
    {
        activeRunners = [NSMutableSet set];
    }
    [activeRunners addObject:runner];

    runner.previewDocument = [[MacSVGDocument alloc] init];
    runner.previewDocument.macSVGPluginCallbacks = nil;       // it keeps the document alive

    NSString * emptyText = @"<svg xmlns=\"http://www.w3.org/2000/svg\"/>";
    NSXMLDocument * emptyPage = [[NSXMLDocument alloc] initWithXMLString:emptyText options:0 error:NULL];
    [runner makeHiddenWebViewWithSize:NSMakeSize(800, 600)];
    runner.networkPolicy = [ScriptNetworkPolicy previewPolicyForXMLDocument:emptyPage];
    runner.hiddenWebView.resourceLoadDelegate = runner.networkPolicy;
    [runner.hiddenWebView.mainFrame loadData:emptyPage.XMLData MIMEType:@"image/svg+xml" textEncodingName:@"UTF-8" baseURL:nil];
    return runner;
}

+ (void)stopExamples:(id)running
{
    JSUtilityRunner * runner = running;
    runner.examplesCompletion = nil;
    [runner finish];
}

// one at a time, so that the window stays usable
- (void)scheduleNextExample
{
    [self performSelector:@selector(makeNextExample) withObject:nil afterDelay:0 inModes:@[NSRunLoopCommonModes]];
}

- (void)makeNextExample
{
    if (self.finished)
    {
        return;
    }
    NSDictionary * example = self.waitingExamples.firstObject;
    if (example != nil)
    {
        [self.waitingExamples removeObjectAtIndex:0];
        [self.finishedExamples addObject:[self resultOfExample:example]];
        [self scheduleNextExample];
        return;
    }
    void (^completion)(NSArray<NSDictionary *> *) = self.examplesCompletion;
    NSArray * finishedExamples = self.finishedExamples;
    [self finish];
    self.examplesCompletion = nil;
    completion(finishedExamples);
}

// The drawing of an example is a whole svg element, or what belongs in one of 200 by 150, or of the size it names;
// without one it is an empty page
static NSXMLDocument * drawingOfExample(NSDictionary * example)
{
    NSString * drawing = [example[@"drawing"] isKindOfClass:[NSString class]] ? example[@"drawing"] : @"";
    if ([[drawing stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] hasPrefix:@"<svg"] == NO)
    {
        double width = 200, height = 150;
        NSArray * size = example[@"size"];
        if ([size isKindOfClass:[NSArray class]] && size.count == 2 && [size[0] isKindOfClass:[NSNumber class]] &&
                [size[1] isKindOfClass:[NSNumber class]] && [size[0] doubleValue] > 0 && [size[1] doubleValue] > 0)
        {
            width = [size[0] doubleValue];
            height = [size[1] doubleValue];
        }
        drawing = [NSString stringWithFormat:@"<svg xmlns=\"http://www.w3.org/2000/svg\" "
                @"xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"%.10g\" height=\"%.10g\" viewBox=\"0 0 %.10g %.10g\">%@</svg>",
                width, height, width, height, drawing];
    }
    NSXMLDocument * document = [[NSXMLDocument alloc] initWithXMLString:drawing options:0 error:NULL];
    removeScripts(document);
    return document;
}

// the macsvgids of the elements that an example selects by their id; all of them if it names none
static NSArray<NSString *> * idsSelectedByExample(NSDictionary * example, NSXMLDocument * drawing)
{
    NSMutableArray * ids = [NSMutableArray array];
    NSArray * selected = [example[@"selected"] isKindOfClass:[NSArray class]] ? example[@"selected"] : nil;
    for (NSXMLElement * element in [drawing nodesForXPath:(selected != nil) ? @"//*[@id]" : @"/*/*" error:NULL])
    {
        NSString * name = [element attributeForName:@"id"].stringValue ?: @"";
        if (selected == nil || [selected containsObject:name])
        {
            [ids addObject:idOfElement(element)];
        }
    }
    return ids;
}

// what the page of examples needs to show a drawing
static NSDictionary * pictureOfDrawing(NSXMLDocument * document)
{
    NSXMLDocument * copy = [document copy];
    removeScripts(copy);        // a utility may have added some
    for (NSXMLNode * attribute in [copy nodesForXPath:@"//@macsvgid" error:NULL])
    {
        [attribute detach];
    }
    NSXMLElement * root = copy.rootElement;
    NSArray * box = [[root attributeForName:@"viewBox"].stringValue componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@" ,"]];
    double width = [root attributeForName:@"width"].stringValue.doubleValue;
    double height = [root attributeForName:@"height"].stringValue.doubleValue;
    if (width <= 0 || height <= 0)
    {
        width = (box.count == 4) ? [box[2] doubleValue] : 200;
        height = (box.count == 4) ? [box[3] doubleValue] : 150;
    }

    NSMutableArray * lines = [NSMutableArray array];
    for (NSXMLNode * child in root.children)
    {
        [lines addObject:[child XMLStringWithOptions:NSXMLNodeCompactEmptyElement]];
    }
    return @{@"svg": root.XMLString ?: @"", @"code": [lines componentsJoinedByString:@"\n"],
            @"width": @(MAX(width, 0.001)), @"height": @(MAX(height, 0.001))};
}

// The settings of an example in words, with the names that they have in the utility's sheet
- (NSString *)settingsOfExample:(NSDictionary *)given
{
    NSMutableArray * settings = [NSMutableArray array];
    for (NSDictionary * parameter in [self.utility[@"parameters"] isKindOfClass:[NSArray class]] ? self.utility[@"parameters"] : @[])
    {
        NSString * name = [parameter isKindOfClass:[NSDictionary class]] ? parameter[@"name"] : nil;
        id value = [name isKindOfClass:[NSString class]] ? given[name] : nil;
        if (value == nil)
        {
            continue;
        }
        NSString * text = [NSString stringWithFormat:@"%@", value];
        if ([parameter[@"type"] isEqual:@"boolean"])
        {
            text = ([value respondsToSelector:@selector(boolValue)] && [value boolValue]) ? @"on" : @"off";
        }
        else if (text.length == 0)
        {
            text = @"empty";
        }
        else if (text.length > 90)
        {
            text = [[text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:88].location] stringByAppendingString:@"…"];
        }
        NSString * label = [parameter[@"label"] isKindOfClass:[NSString class]] ? parameter[@"label"] : name;
        label = [label stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@": "]];
        [settings addObject:[NSString stringWithFormat:@"%@: %@", label, text]];
    }
    return (settings.count > 0) ? [settings componentsJoinedByString:@" · "] : @"Default settings";
}

- (NSDictionary *)resultOfExample:(NSDictionary *)example
{
    NSDictionary * given = [example[@"parameters"] isKindOfClass:[NSDictionary class]] ? example[@"parameters"] : @{};
    NSMutableDictionary * picture = [NSMutableDictionary dictionary];
    picture[@"title"] = [example[@"title"] isKindOfClass:[NSString class]] ? example[@"title"] : @"Example";
    picture[@"settings"] = [self settingsOfExample:given];
    picture[@"showsCode"] = @([example[@"show"] isEqual:@"code"]);

    BOOL usesSelection = [self.utility[@"usesSelection"] boolValue];
    NSXMLDocument * drawing = drawingOfExample(example);
    if (drawing.rootElement == nil)
    {
        picture[@"problem"] = @"The drawing of this example is not valid SVG.";
        return picture;
    }
    self.previewDocument.svgXmlDocument = drawing;
    [self.previewDocument assignMacsvgidsForNode:drawing.rootElement];
    if (drawing.rootElement.childCount > 0 && [example[@"before"] isEqual:@NO] == NO)
    {
        picture[@"before"] = pictureOfDrawing(drawing);
    }

    NSMutableDictionary * values = [NSMutableDictionary dictionary];
    for (NSDictionary * parameter in [self.utility[@"parameters"] isKindOfClass:[NSArray class]] ? self.utility[@"parameters"] : @[])
    {
        if ([parameter isKindOfClass:[NSDictionary class]] && [parameter[@"name"] isKindOfClass:[NSString class]])
        {
            values[parameter[@"name"]] = given[parameter[@"name"]] ?: parameter[@"default"];
        }
    }
    self.parameterValues = values;
    self.selectedIds = usesSelection || example[@"selected"] != nil ? idsSelectedByExample(example, drawing) : @[];

    [self.hiddenWebView stringByEvaluatingJavaScriptFromString:[NSString stringWithFormat:
        @"(function(text) {\n"
        @"  var parsed = new DOMParser().parseFromString(text, 'image/svg+xml');\n"
        @"  document.replaceChild(document.importNode(parsed.documentElement, true), document.documentElement);\n"
        @"})(%@[0])", jsonString(@[drawing.rootElement.XMLString ?: @""])]];

    NSString * problem = nil;
    NSDictionary * result = [self evaluateUtility:&problem];
    if (result == nil)
    {
        picture[@"problem"] = problem;
        return picture;
    }
    picture[@"problem"] = performSteps(stepsFromResult(result, self.previewDocument), self.previewDocument);
    picture[@"message"] = messageOfResult(result);
    picture[@"after"] = pictureOfDrawing(self.previewDocument.svgXmlDocument);
    return picture;
}

#pragma mark - finishing

- (void)showError:(NSString *)text
{
    if (self.finished)
    {
        return;
    }
    if (self.completion != nil)
    {
        void (^completion)(NSDictionary *, NSString *) = self.completion;
        [self finish];
        completion(nil, text ?: @"The utility could not finish.");
        return;
    }
    NSWindow * window = self.windowController.window;
    [self cleanUp];
    NSAlert * alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = [NSString stringWithFormat:@"%@ could not finish", self.utility[@"name"]];
    alert.informativeText = text ?: @"";
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response) {
        [self finish];
    }];
}

// stops the hidden web view
- (void)cleanUp
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    self.finished = YES;
    [self closeHiddenWebView];
}

- (void)closeHiddenWebView
{
    [self.hiddenWebView stopLoading:self];
    self.hiddenWebView.frameLoadDelegate = nil;
    self.hiddenWebView.resourceLoadDelegate = nil;
    self.hiddenWindow.contentView = [[NSView alloc] init];
    [self.hiddenWindow close];
    self.hiddenWebView = nil;
    self.hiddenWindow = nil;
}

// lets the runner go
- (void)finish
{
    [self cleanUp];
    [activeRunners removeObject:self];
}

@end
