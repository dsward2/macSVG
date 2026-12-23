//
//  JSUtilityRunner.m
//  macSVG
//

#import "JSUtilityRunner.h"
#import <WebKit/WebKit.h>
#import "JSUtilityLibrary.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "SVGWebView.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MCPDocumentEditor.h"
#import "ScriptNetworkPolicy.h"

@interface JSUtilityRunner () <WebFrameLoadDelegate>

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

@end

@implementation JSUtilityRunner

// runners in progress, so that each lives until it has finished
static NSMutableSet * activeRunners = nil;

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

    CGFloat rowHeight = 28;
    NSUInteger rowCount = parameters.count + (usesSelection ? 1 : 0);
    NSView * accessory = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 380, MAX(1, rowCount) * rowHeight)];
    NSMutableArray<void (^)(NSMutableDictionary *)> * readers = [NSMutableArray array];

    CGFloat y = NSHeight(accessory.frame);
    for (NSDictionary * parameter in parameters)
    {
        y -= rowHeight;
        NSString * name = parameter[@"name"];
        NSString * type = parameter[@"type"] ?: @"string";
        NSString * label = parameter[@"label"] ?: name;
        id defaultValue = parameter[@"default"];

        if ([type isEqualToString:@"boolean"])
        {
            NSButton * checkbox = [NSButton checkboxWithTitle:label target:nil action:nil];
            checkbox.frame = NSMakeRect(0, y, 380, 22);
            checkbox.state = [defaultValue boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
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
            [accessory addSubview:popUp];
            [readers addObject:^(NSMutableDictionary * values) {
                values[name] = popUp.titleOfSelectedItem ?: @"";
            }];
        }
        else
        {
            NSTextField * field = [[NSTextField alloc] initWithFrame:NSMakeRect(198, y, 100, 22)];
            field.stringValue = defaultValue ? [defaultValue description] : @"";
            [accessory addSubview:field];
            BOOL isNumber = [type isEqualToString:@"number"];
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

    NSButton * selectionCheckbox = nil;
    if (usesSelection)
    {
        y -= rowHeight;
        selectionCheckbox = [NSButton checkboxWithTitle:@"Use only the selected elements" target:nil action:nil];
        selectionCheckbox.frame = NSMakeRect(0, y, 380, 22);
        selectionCheckbox.enabled = (selectedIds.count > 0);
        selectionCheckbox.state = (selectedIds.count > 0) ? NSControlStateValueOn : NSControlStateValueOff;   // a selection is probably meant
        [accessory addSubview:selectionCheckbox];
    }

    if (rowCount > 0)
    {
        alert.accessoryView = accessory;
    }

    [alert beginSheetModalForWindow:self.windowController.window completionHandler:^(NSModalResponse response) {
        if (response != NSAlertFirstButtonReturn)
        {
            [self finish];
            return;
        }

        NSMutableDictionary * values = [NSMutableDictionary dictionary];
        for (void (^reader)(NSMutableDictionary *) in readers)
        {
            reader(values);
        }
        self.parameterValues = values;
        BOOL selectedOnly = (selectionCheckbox != nil) && (selectionCheckbox.state == NSControlStateValueOn);
        self.selectedIds = selectedOnly ? selectedIds : @[];
        [self startHiddenWebView];
    }];
}

#pragma mark - running

- (void)startHiddenWebView
{
    MacSVGDocument * document = self.windowController.document;
    WebView * liveWebView = self.windowController.svgWebKitController.svgWebView;

    // the time of the animations in the document window, so that animated drawings are measured as shown
    NSString * timeString = [liveWebView stringByEvaluatingJavaScriptFromString:
            @"document.documentElement.getCurrentTime ? document.documentElement.getCurrentTime() : 0"];
    self.animationTime = timeString.doubleValue;

    // a copy of the document without scripts, so that nothing in it runs
    NSXMLDocument * copy = [document.svgXmlDocument copy];
    NSArray * scripts = [copy nodesForXPath:@"//*[local-name()='script']" error:NULL];
    self.hasScripts = (scripts.count > 0);
    for (NSXMLNode * script in scripts)
    {
        [script detach];
    }
    for (NSXMLNode * handler in [copy nodesForXPath:@"//@*[starts-with(local-name(), 'on')]" error:NULL])
    {
        [handler detach];
    }

    NSSize size = liveWebView.bounds.size;
    NSRect frame = NSMakeRect(0, 0, MAX(size.width, 400), MAX(size.height, 300));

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

    if (self.completion != nil)
    {
        // the web view does not retain its delegates
        self.networkPolicy = [ScriptNetworkPolicy previewPolicyForXMLDocument:copy];
        self.hiddenWebView.resourceLoadDelegate = self.networkPolicy;
    }

    [self.hiddenWebView.mainFrame loadData:copy.XMLData MIMEType:@"image/svg+xml"
            textEncodingName:@"UTF-8" baseURL:nil];

    [self performSelector:@selector(timedOut) withObject:nil afterDelay:20.0];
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
    if (frame == sender.mainFrame)
    {
        // let the layout settle
        [self performSelector:@selector(execute) withObject:nil afterDelay:0.2];
    }
}

- (void)webView:(WebView *)sender didFailLoadWithError:(NSError *)error forFrame:(WebFrame *)frame
{
    [self showError:error.localizedDescription];
}

- (void)webView:(WebView *)sender didFailProvisionalLoadWithError:(NSError *)error forFrame:(WebFrame *)frame
{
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

    NSString * script = [NSString stringWithFormat:
        @"(function() {\n"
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
        @"    return JSON.stringify(result || {});\n"
        @"  } catch (error) {\n"
        @"    return JSON.stringify({error: String((error && error.message) || error)});\n"
        @"  }\n"
        @"})()",
        [[JSUtilityLibrary sharedLibrary] helpersSource],
        self.utility[@"source"],
        self.animationTime,
        jsonString(self.selectedIds),
        jsonString(self.parameterValues),
        self.hasScripts ? @"true" : @"false"];

    NSString * resultString = [self.hiddenWebView stringByEvaluatingJavaScriptFromString:script];
    if (resultString.length == 0)
    {
        [self showError:@"The utility could not run. Check its JavaScript for errors."];
        return;
    }

    NSDictionary * result = [NSJSONSerialization JSONObjectWithData:[resultString dataUsingEncoding:NSUTF8StringEncoding]
            options:0 error:NULL];
    if ([result isKindOfClass:[NSDictionary class]] == NO)
    {
        [self showError:@"The utility returned something that is not a result."];
        return;
    }
    if ([result[@"error"] isKindOfClass:[NSString class]])
    {
        [self showError:result[@"error"]];
        return;
    }

    [self applyResult:result];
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
    NSString * busy = [MCPDocumentEditor busyReasonForDocument:document];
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

- (void)applyResult:(NSDictionary *)result
{
    MacSVGDocument * document = self.windowController.document;
    NSXMLElement * root = document.svgXmlDocument.rootElement;
    NSString * message = [result[@"message"] isKindOfClass:[NSString class]] ? result[@"message"] : @"";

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

    // new elements: [{parent: 'root' or a macsvgid, svg: '<path .../>'}]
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
            [additions addObject:@{@"parent": parent, @"svg": add[@"svg"]}];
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
    if ((plan.count > 0) || (additions.count > 0) || (replacements.count > 0) || (deletions.count > 0))
    {
        [MCPDocumentEditor changeDocument:document actionName:(self.completion != nil) ?
                [@"AI " stringByAppendingString:self.utility[@"name"]] : self.utility[@"name"] block:^{
            for (NSDictionary * step in plan)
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

            for (NSDictionary * replace in replacements)
            {
                NSString * problem = [MCPDocumentEditor swapElement:replace[@"element"] withSVG:replace[@"svg"] document:document];
                if ((problem != nil) && (additionProblem == nil))
                {
                    additionProblem = problem;
                }
            }

            // before the additions, so that a new element can have the id of a deleted one
            for (NSXMLElement * element in deletions)
            {
                [element detach];
            }

            for (NSDictionary * add in additions)
            {
                if ([add[@"parent"] rootDocument] == nil)
                {
                    additionProblem = additionProblem ?: @"Some new elements were left out, because the element they belong in was deleted.";
                    continue;
                }
                NSString * problem = [MCPDocumentEditor insertSVG:add[@"svg"] intoParent:add[@"parent"] document:document];
                if ((problem != nil) && (additionProblem == nil))
                {
                    additionProblem = problem;
                }
            }
        }];
    }

    if (additionProblem != nil)
    {
        message = [message stringByAppendingFormat:@"%@%@", (message.length > 0) ? @"\n" : @"", additionProblem];
    }

    if ((message.length == 0) && (plan.count == 0) && (additions.count == 0) && (replacements.count == 0) && (deletions.count == 0))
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
