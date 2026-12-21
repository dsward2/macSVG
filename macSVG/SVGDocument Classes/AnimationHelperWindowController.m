//
//  AnimationHelperWindowController.m
//  macSVG
//

#import "AnimationHelperWindowController.h"
#import <WebKit/WebKit.h>
#import "MacSVGAppDelegate.h"
#import "WebKitInterface.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MCPDocumentEditor.h"

#pragma mark - small helpers

@interface AnimFlippedView : NSView
@end

@implementation AnimFlippedView
- (BOOL)isFlipped
{
    return YES;
}
@end

// a number with no useless zeros: 4, 0.5, 0.025
static NSString * Num(double value)
{
    NSString * text = [NSString stringWithFormat:@"%.4f", value];
    if ([text containsString:@"."])
    {
        while ([text hasSuffix:@"0"])
        {
            text = [text substringToIndex:text.length - 1];
        }
        if ([text hasSuffix:@"."])
        {
            text = [text substringToIndex:text.length - 1];
        }
    }
    if ([text isEqualToString:@"-0"] || text.length == 0)
    {
        text = @"0";
    }
    return text;
}

static NSString * Esc(NSString * text)
{
    text = [text stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    text = [text stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    text = [text stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    text = [text stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
    return text;
}

static NSString * Trim(NSString * text)
{
    return [(text ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

#pragma mark - what the helper can build

// the four kinds of animation element
static NSArray<NSDictionary *> * KindDefinitions(void)
{
    return @[
        @{@"kind": @"animate",   @"title": @"Animate an attribute"},
        @{@"kind": @"transform", @"title": @"Transform (move, spin, scale, skew)"},
        @{@"kind": @"motion",    @"title": @"Move along a path"},
        @{@"kind": @"set",       @"title": @"Set a value at a time"},
    ];
}

static NSMutableDictionary * NewAnimation(NSString * kind)
{
    NSMutableDictionary * animation = [@{
        @"kind": kind, @"attr": @"opacity", @"from": @"1", @"to": @"0.3", @"ttype": @"rotate", @"around": @YES, @"sum": @YES,
        @"path": @"M 0 0 C 60 -80 140 80 200 0", @"follow": @NO,
        @"trigger": @"start", @"delay": @"0", @"dur": @"2", @"repeat": @"indefinite", @"fill": @"remove",
        @"easing": @"linear", @"reverse": @NO,
    } mutableCopy];
    if ([kind isEqualToString:@"transform"])
    {
        animation[@"from"] = @"0";
        animation[@"to"] = @"360";
        animation[@"easing"] = @"linear";
    }
    else if ([kind isEqualToString:@"set"])
    {
        animation[@"attr"] = @"fill";
        animation[@"to"] = @"#e8554e";
        animation[@"fill"] = @"freeze";
        animation[@"repeat"] = @"1";
        animation[@"delay"] = @"1";
    }
    else if ([kind isEqualToString:@"motion"])
    {
        animation[@"dur"] = @"4";
    }
    return animation;
}

static NSMutableDictionary * AnimationWith(NSString * kind, NSDictionary * overrides)
{
    NSMutableDictionary * animation = NewAnimation(kind);
    [animation addEntriesFromDictionary:overrides];
    return animation;
}

static NSArray<NSDictionary *> * PresetDefinitions(void)
{
    return @[
        @{@"name": @"Fade in", @"animations": @[
            AnimationWith(@"animate", @{@"attr": @"opacity", @"from": @"0", @"to": @"1", @"dur": @"1.5", @"repeat": @"1", @"fill": @"freeze"})]},
        @{@"name": @"Fade out", @"animations": @[
            AnimationWith(@"animate", @{@"attr": @"opacity", @"from": @"1", @"to": @"0", @"dur": @"1.5", @"repeat": @"1", @"fill": @"freeze"})]},
        @{@"name": @"Pulse (fade in and out)", @"animations": @[
            AnimationWith(@"animate", @{@"attr": @"opacity", @"from": @"1", @"to": @"0.25", @"dur": @"1.5", @"reverse": @YES, @"easing": @"inout"})]},
        @{@"name": @"Blink", @"animations": @[
            AnimationWith(@"animate", @{@"attr": @"opacity", @"from": @"1", @"to": @"0", @"dur": @"1", @"easing": @"discrete"})]},
        @{@"name": @"Grow and shrink", @"animations": @[
            AnimationWith(@"transform", @{@"ttype": @"scale", @"from": @"1", @"to": @"1.3", @"dur": @"1.2", @"reverse": @YES, @"easing": @"inout"})]},
        @{@"name": @"Pop in", @"animations": @[
            AnimationWith(@"transform", @{@"ttype": @"scale", @"from": @"0", @"to": @"1", @"dur": @"0.6", @"repeat": @"1", @"fill": @"freeze", @"easing": @"overshoot"})]},
        @{@"name": @"Spin", @"animations": @[
            AnimationWith(@"transform", @{@"ttype": @"rotate", @"from": @"0", @"to": @"360", @"dur": @"3"})]},
        @{@"name": @"Wiggle", @"animations": @[
            AnimationWith(@"transform", @{@"ttype": @"rotate", @"from": @"-10", @"to": @"10", @"dur": @"0.5", @"reverse": @YES, @"easing": @"inout"})]},
        @{@"name": @"Bounce", @"animations": @[
            AnimationWith(@"transform", @{@"ttype": @"translate", @"from": @"0 0", @"to": @"0 -40", @"dur": @"0.7", @"reverse": @YES, @"easing": @"out"})]},
        @{@"name": @"Slide in from the left", @"animations": @[
            AnimationWith(@"transform", @{@"ttype": @"translate", @"from": @"-200 0", @"to": @"0 0", @"dur": @"1", @"repeat": @"1", @"fill": @"freeze", @"easing": @"out"})]},
        @{@"name": @"Slide in and fade in", @"animations": @[
            AnimationWith(@"transform", @{@"ttype": @"translate", @"from": @"0 40", @"to": @"0 0", @"dur": @"1", @"repeat": @"1", @"fill": @"freeze", @"easing": @"out"}),
            AnimationWith(@"animate", @{@"attr": @"opacity", @"from": @"0", @"to": @"1", @"dur": @"1", @"repeat": @"1", @"fill": @"freeze"})]},
        @{@"name": @"Move along a path", @"animations": @[
            AnimationWith(@"motion", @{@"dur": @"4", @"follow": @YES})]},
        @{@"name": @"Color change", @"animations": @[
            AnimationWith(@"animate", @{@"attr": @"fill", @"from": @"#e8554e", @"to": @"#3b82c4", @"dur": @"2", @"reverse": @YES, @"easing": @"inout"})]},
        @{@"name": @"Change color when clicked", @"animations": @[
            AnimationWith(@"set", @{@"attr": @"fill", @"to": @"#2e7d4f", @"trigger": @"click", @"delay": @"0"})]},
    ];
}

static NSDictionary * EasingSplines(NSString * easing)
{
    // key spline for one segment, or nil for linear
    NSDictionary * splines = @{
        @"in": @"0.42 0 1 1",
        @"out": @"0 0 0.58 1",
        @"inout": @"0.42 0 0.58 1",
        @"overshoot": @"0.34 1.56 0.64 1",
    };
    return splines[easing] ? @{@"spline": splines[easing]} : nil;
}

#pragma mark - the page that shows the preview

static NSString * const PreviewPageHTML =
    @"<!DOCTYPE html><html><head><meta charset='utf-8'><style>"
    @"html,body{margin:0;height:100%;overflow:hidden}"
    @"body{background-color:#fff;background-image:linear-gradient(45deg,#ddd 25%,transparent 25%),linear-gradient(-45deg,#ddd 25%,transparent 25%),"
    @"linear-gradient(45deg,transparent 75%,#ddd 75%),linear-gradient(-45deg,transparent 75%,#ddd 75%);"
    @"background-size:20px 20px;background-position:0 0,0 10px,10px -10px,-10px 0}"
    @"svg{width:100%;height:100%;display:block;overflow:visible}"
    @"</style></head><body>"
    @"<svg id='s' xmlns='http://www.w3.org/2000/svg' xmlns:xlink='http://www.w3.org/1999/xlink' viewBox='0 0 300 220'>"
    @"<defs id='userdefs'></defs><g id='art'></g><g id='marks'></g></svg>"
    @"<script>"
    @"var NS='http://www.w3.org/2000/svg';"
    @"function parse(m){var d=new DOMParser().parseFromString('<svg xmlns=\"'+NS+'\" xmlns:xlink=\"http://www.w3.org/1999/xlink\">'+m+'</svg>','image/svg+xml');return d.documentElement;}"
    @"function fill(t,m){while(t.firstChild)t.removeChild(t.firstChild);var p=parse(m);if(p.getElementsByTagName('parsererror').length)return;"
    @"while(p.firstChild){t.appendChild(document.importNode(p.firstChild,true));p.removeChild(p.firstChild);}}"
    @"function kids(){var a=[],c=document.getElementById('art').children;for(var i=0;i<c.length;i++)if(!c[i].getAttribute('data-anim'))a.push(c[i]);return a;}"
    @"function setArt(o){document.getElementById('s').setAttribute('viewBox',o.viewBox);fill(document.getElementById('userdefs'),o.defs||'');fill(document.getElementById('art'),o.art);}"
    @"function bbox(e){try{return e.getBBox();}catch(x){return {x:0,y:0,width:0,height:0};}}"
    @"function mat(e){try{if(e.transform&&e.transform.baseVal.numberOfItems)return e.transform.baseVal.consolidate().matrix;}catch(x){}return null;}"
    @"function absBox(e){var b=bbox(e),m=mat(e),p=[[b.x,b.y],[b.x+b.width,b.y],[b.x,b.y+b.height],[b.x+b.width,b.y+b.height]],r=[1e30,1e30,-1e30,-1e30];"
    @"for(var i=0;i<4;i++){var x=p[i][0],y=p[i][1];if(m){var X=m.a*x+m.c*y+m.e,Y=m.b*x+m.d*y+m.f;x=X;y=Y;}"
    @"r[0]=Math.min(r[0],x);r[1]=Math.min(r[1],y);r[2]=Math.max(r[2],x);r[3]=Math.max(r[3],y);}return r;}"
    @"function ctr(b){return [(b[0]+b[2])/2,(b[1]+b[3])/2];}"
    @"function localOf(e,p,sum){var m=mat(e);if(!sum||!m)return p;var i=m.inverse();return [i.a*p[0]+i.c*p[1]+i.e,i.b*p[0]+i.d*p[1]+i.f];}"
    @"function centersFor(o){unwrap();var ks=kids(),abs=ks.map(absBox),pv=null,out={targets:[],pivot:null};"
    @"if(o.mode==1)pv=[o.px,o.py];else if(o.mode==2&&ks.length){pv=ctr(abs[Math.min(o.index,ks.length-1)]);}"
    @"if(o.group){var u=[1e30,1e30,-1e30,-1e30];abs.forEach(function(b){u[0]=Math.min(u[0],b[0]);u[1]=Math.min(u[1],b[1]);u[2]=Math.max(u[2],b[2]);u[3]=Math.max(u[3],b[3]);});"
    @"var c=pv||(ks.length?ctr(u):[0,0]);out.targets=[c];out.pivot=c;}"
    @"else{out.targets=ks.map(function(k){if(pv)return localOf(k,pv,o.sum);var b=bbox(k);return [b.x+b.width/2,b.y+b.height/2];});out.pivot=pv;}return out;}"
    @"function unwrap(){var g=document.getElementById('grp');if(!g)return;var a=document.getElementById('art');while(g.firstChild){var c=g.firstChild;g.removeChild(c);if(!(c.getAttribute&&c.getAttribute('data-anim')))a.insertBefore(c,g);}a.removeChild(g);}"
    @"function setAnimations(o){unwrap();var a=document.getElementById('art');"
    @"var old=a.querySelectorAll('[data-anim]');for(var j=0;j<old.length;j++)old[j].parentNode.removeChild(old[j]);"
    @"var ts=kids();if(o.group){var g=document.createElementNS(NS,'g');g.setAttribute('id','grp');while(a.firstChild)g.appendChild(a.firstChild);a.appendChild(g);ts=[g];}"
    @"for(var i=0;i<ts.length;i++){var items=(o.items&&o.items[i])||[];for(var j=0;j<items.length;j++){var p=parse(items[j]);var e=p.firstElementChild;"
    @"if(e){e=document.importNode(e,true);e.setAttribute('data-anim','1');ts[i].appendChild(e);}}}"
    @"var m=document.getElementById('marks');while(m.firstChild)m.removeChild(m.firstChild);"
    @"if(o.pivot){var s=document.getElementById('s'),w=s.viewBox.baseVal.width||300,r=w/70,x=o.pivot[0],y=o.pivot[1];"
    @"var c=document.createElementNS(NS,'circle');c.setAttribute('cx',x);c.setAttribute('cy',y);c.setAttribute('r',r);c.setAttribute('fill','none');c.setAttribute('stroke','#d0021b');c.setAttribute('stroke-width',r/4);m.appendChild(c);"
    @"[[x-r*1.8,y,x+r*1.8,y],[x,y-r*1.8,x,y+r*1.8]].forEach(function(l){var n=document.createElementNS(NS,'line');n.setAttribute('x1',l[0]);n.setAttribute('y1',l[1]);n.setAttribute('x2',l[2]);n.setAttribute('y2',l[3]);n.setAttribute('stroke','#d0021b');n.setAttribute('stroke-width',r/4);m.appendChild(n);});}"
    @"var sv=document.getElementById('s');sv.setCurrentTime(0);sv.unpauseAnimations();}"
    @"function replay(){var s=document.getElementById('s');s.setCurrentTime(0);s.unpauseAnimations();}"
    @"</script></body></html>";

static NSString * const SampleArtwork =
    @"<rect x='40' y='28' width='110' height='84' rx='14' fill='#e8554e'/>"
    @"<circle cx='205' cy='78' r='44' fill='#3b82c4'/>"
    @"<path d='M82 190 L96 156 L128 156 L102 136 L112 104 L82 124 L52 104 L62 136 L36 156 L68 156 Z' fill='#f2c14e' stroke='#7a5a00' stroke-width='3'/>"
    @"<text x='132' y='186' font-family='Helvetica,Arial,sans-serif' font-size='46' font-weight='bold' fill='#2e7d4f'>Hello</text>";

#pragma mark - the window

@interface AnimationHelperWindowController () <NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate, NSComboBoxDelegate, WKNavigationDelegate>
{
    NSMutableArray<NSMutableDictionary *> * animations;     // the list, first animation first
    BOOL previewLoaded;
}

@property (weak) MacSVGDocumentWindowController * documentWindowController;
@property (strong) NSTableView * animationsTable;
@property (strong) AnimFlippedView * settingsContainer;
@property (strong) NSScrollView * settingsScrollView;
@property (strong) NSStackView * settingsStack;
@property (strong) WKWebView * previewView;
@property (strong) NSPopUpButton * presetPopup;
@property (strong) NSPopUpButton * addAnimationButton;
@property (strong) NSPopUpButton * previewSourcePopup;
@property (strong) NSTextField * statusLabel;
@property (strong) NSButton * applyButton;
@property (strong) NSButton * removeButton;
@property (strong) NSButton * groupCheckbox;
@property (strong) NSTextField * groupIdField;
@property (strong) NSPopUpButton * pivotPopup;
@property (strong) NSTextField * pivotXField;
@property (strong) NSTextField * pivotYField;
@property (strong) NSPopUpButton * pivotElementPopup;
@property (strong) NSStackView * pivotDetailRow;

@end

@implementation AnimationHelperWindowController

- (instancetype)initWithDocumentWindowController:(MacSVGDocumentWindowController *)documentWindowController
{
    NSWindow * window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 700)
            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
            backing:NSBackingStoreBuffered defer:NO];
    window.title = @"SMIL Animation Helper";
    window.minSize = NSMakeSize(860, 580);
    window.releasedWhenClosed = NO;

    self = [super initWithWindow:window];
    if (self)
    {
        _documentWindowController = documentWindowController;
        animations = [NSMutableArray array];
        [self buildInterface];
        [self loadPresetNamed:@"Spin"];
        [window center];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(windowBecameKey:)
                name:NSWindowDidBecomeKeyNotification object:window];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - building the window

- (NSTextField *)label:(NSString *)text bold:(BOOL)bold
{
    NSTextField * label = [NSTextField labelWithString:text];
    label.font = bold ? [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold] : [NSFont systemFontOfSize:12];
    return label;
}

- (NSButton *)button:(NSString *)title action:(SEL)action
{
    NSButton * button = [NSButton buttonWithTitle:title target:self action:action];
    button.controlSize = NSControlSizeSmall;
    button.font = [NSFont systemFontOfSize:12];
    return button;
}

- (void)buildInterface
{
    NSView * content = self.window.contentView;

    // left column: preset, list of animations, settings
    NSView * left = [[NSView alloc] init];
    left.translatesAutoresizingMaskIntoConstraints = NO;

    self.presetPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for (NSDictionary * preset in PresetDefinitions())
    {
        [self.presetPopup addItemWithTitle:preset[@"name"]];
    }
    [self.presetPopup insertItemWithTitle:@"Choose a preset…" atIndex:0];
    self.presetPopup.target = self;
    self.presetPopup.action = @selector(presetChosen:);
    NSStackView * presetRow = [NSStackView stackViewWithViews:@[[self label:@"Start from" bold:NO], self.presetPopup]];
    presetRow.spacing = 8;

    self.animationsTable = [[NSTableView alloc] initWithFrame:NSZeroRect];
    NSTableColumn * column = [[NSTableColumn alloc] initWithIdentifier:@"animation"];
    column.resizingMask = NSTableColumnAutoresizingMask;
    [self.animationsTable addTableColumn:column];
    self.animationsTable.headerView = nil;
    self.animationsTable.dataSource = self;
    self.animationsTable.delegate = self;
    self.animationsTable.rowHeight = 22;
    NSScrollView * tableScroll = [[NSScrollView alloc] init];
    tableScroll.documentView = self.animationsTable;
    tableScroll.hasVerticalScroller = YES;
    tableScroll.borderType = NSBezelBorder;
    tableScroll.translatesAutoresizingMaskIntoConstraints = NO;

    self.addAnimationButton = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:YES];
    self.addAnimationButton.controlSize = NSControlSizeSmall;
    [self.addAnimationButton addItemWithTitle:@"Add Animation"];
    for (NSDictionary * definition in KindDefinitions())
    {
        NSMenuItem * item = [self.addAnimationButton.menu addItemWithTitle:definition[@"title"] action:@selector(addAnimationChosen:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = definition[@"kind"];
    }
    self.removeButton = [self button:@"Remove" action:@selector(removeAnimation:)];
    NSStackView * listButtons = [NSStackView stackViewWithViews:@[self.addAnimationButton, self.removeButton]];
    listButtons.spacing = 6;

    self.settingsContainer = [[AnimFlippedView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
    self.settingsContainer.autoresizingMask = NSViewWidthSizable;
    self.settingsScrollView = [[NSScrollView alloc] init];
    self.settingsScrollView.documentView = self.settingsContainer;
    self.settingsScrollView.hasVerticalScroller = YES;
    self.settingsScrollView.drawsBackground = NO;
    self.settingsScrollView.borderType = NSBezelBorder;
    self.settingsScrollView.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField * listLabel = [self label:@"Animations, all running together" bold:YES];
    NSTextField * settingsLabel = [self label:@"Settings of the selected animation" bold:YES];

    NSStackView * leftStack = [NSStackView stackViewWithViews:@[presetRow, listLabel, tableScroll, listButtons, settingsLabel, self.settingsScrollView]];
    leftStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    leftStack.alignment = NSLayoutAttributeLeading;
    leftStack.spacing = 6;
    leftStack.translatesAutoresizingMaskIntoConstraints = NO;
    [left addSubview:leftStack];
    [NSLayoutConstraint activateConstraints:@[
        [leftStack.topAnchor constraintEqualToAnchor:left.topAnchor],
        [leftStack.bottomAnchor constraintEqualToAnchor:left.bottomAnchor],
        [leftStack.leadingAnchor constraintEqualToAnchor:left.leadingAnchor],
        [leftStack.trailingAnchor constraintEqualToAnchor:left.trailingAnchor],
        [tableScroll.widthAnchor constraintEqualToAnchor:leftStack.widthAnchor],
        [tableScroll.heightAnchor constraintEqualToConstant:100],
        [self.settingsScrollView.widthAnchor constraintEqualToAnchor:leftStack.widthAnchor],
        [self.settingsScrollView.heightAnchor constraintGreaterThanOrEqualToConstant:200],
    ]];

    // right column: preview and the buttons
    NSView * right = [[NSView alloc] init];
    right.translatesAutoresizingMaskIntoConstraints = NO;

    self.previewSourcePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.previewSourcePopup addItemsWithTitles:@[@"Sample artwork", @"Selected elements"]];
    self.previewSourcePopup.target = self;
    self.previewSourcePopup.action = @selector(previewSourceChanged:);
    NSButton * replayButton = [self button:@"Replay" action:@selector(replayPreview:)];
    NSStackView * previewRow = [NSStackView stackViewWithViews:@[[self label:@"Preview" bold:YES], self.previewSourcePopup, replayButton]];
    previewRow.spacing = 8;

    WKWebViewConfiguration * configuration = [[WKWebViewConfiguration alloc] init];
    self.previewView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:configuration];
    self.previewView.navigationDelegate = self;
    self.previewView.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewView.wantsLayer = YES;
    self.previewView.layer.borderWidth = 1;
    self.previewView.layer.borderColor = NSColor.separatorColor.CGColor;
    [self.previewView loadHTMLString:PreviewPageHTML baseURL:nil];

    self.groupCheckbox = [NSButton checkboxWithTitle:@"Group the selected elements first" target:self action:@selector(optionsChanged:)];
    self.groupCheckbox.controlSize = NSControlSizeSmall;
    self.groupCheckbox.font = [NSFont systemFontOfSize:11];
    self.groupCheckbox.toolTip = @"Wraps the selected elements, which must share a parent, in a new group, and attaches the animations to the group so everything inside moves together. Group again later to build a hierarchy.";
    self.groupIdField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.groupIdField.font = [NSFont systemFontOfSize:11];
    self.groupIdField.controlSize = NSControlSizeSmall;
    self.groupIdField.stringValue = @"group1";
    self.groupIdField.delegate = self;
    [self.groupIdField.widthAnchor constraintEqualToConstant:110].active = YES;
    NSStackView * groupRow = [NSStackView stackViewWithViews:@[self.groupCheckbox, [self label:@"Group id" bold:NO], self.groupIdField]];
    groupRow.spacing = 8;
    groupRow.alignment = NSLayoutAttributeCenterY;

    self.pivotPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.pivotPopup.controlSize = NSControlSizeSmall;
    self.pivotPopup.font = [NSFont systemFontOfSize:11];
    [self.pivotPopup addItemsWithTitles:@[@"The center (of each element, or of the group)", @"A point I choose", @"The center of one selected element"]];
    self.pivotPopup.target = self;
    self.pivotPopup.action = @selector(optionsChanged:);
    self.pivotPopup.toolTip = @"The point that spin and scale turn or grow about. A point shared by several elements, such as a joint, keeps them together.";
    self.pivotXField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.pivotYField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    for (NSTextField * field in @[self.pivotXField, self.pivotYField])
    {
        field.font = [NSFont systemFontOfSize:11];
        field.controlSize = NSControlSizeSmall;
        field.stringValue = @"0";
        field.delegate = self;
        [field.widthAnchor constraintEqualToConstant:60].active = YES;
    }
    self.pivotElementPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.pivotElementPopup.controlSize = NSControlSizeSmall;
    self.pivotElementPopup.font = [NSFont systemFontOfSize:11];
    self.pivotElementPopup.target = self;
    self.pivotElementPopup.action = @selector(optionsChanged:);
    NSStackView * pivotRow = [NSStackView stackViewWithViews:@[[self label:@"Pivot" bold:NO], self.pivotPopup]];
    pivotRow.spacing = 8;
    pivotRow.alignment = NSLayoutAttributeCenterY;
    self.pivotDetailRow = [NSStackView stackViewWithViews:@[[self label:@"x" bold:NO], self.pivotXField, [self label:@"y" bold:NO], self.pivotYField, self.pivotElementPopup]];
    self.pivotDetailRow.spacing = 8;
    self.pivotDetailRow.alignment = NSLayoutAttributeCenterY;
    [self updatePivotDetailVisibility];

    self.applyButton = [self button:@"Add to Selection" action:@selector(applyToSelection:)];
    self.applyButton.keyEquivalent = @"\r";
    NSButton * copyButton = [self button:@"Copy Animation Code" action:@selector(copyAnimationCode:)];
    NSButton * closeButton = [self button:@"Close" action:@selector(closeWindow:)];
    NSStackView * buttonRow = [NSStackView stackViewWithViews:@[copyButton, self.applyButton, closeButton]];
    buttonRow.spacing = 8;

    self.statusLabel = [self label:@"" bold:NO];
    self.statusLabel.textColor = NSColor.secondaryLabelColor;
    self.statusLabel.font = [NSFont systemFontOfSize:11];
    self.statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    NSStackView * rightStack = [NSStackView stackViewWithViews:@[previewRow, self.previewView, groupRow, pivotRow, self.pivotDetailRow, self.statusLabel, buttonRow]];
    rightStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    rightStack.alignment = NSLayoutAttributeLeading;
    rightStack.spacing = 8;
    rightStack.translatesAutoresizingMaskIntoConstraints = NO;
    [right addSubview:rightStack];
    [NSLayoutConstraint activateConstraints:@[
        [rightStack.topAnchor constraintEqualToAnchor:right.topAnchor],
        [rightStack.bottomAnchor constraintEqualToAnchor:right.bottomAnchor],
        [rightStack.leadingAnchor constraintEqualToAnchor:right.leadingAnchor],
        [rightStack.trailingAnchor constraintEqualToAnchor:right.trailingAnchor],
        [self.previewView.widthAnchor constraintEqualToAnchor:rightStack.widthAnchor],
        [buttonRow.trailingAnchor constraintEqualToAnchor:rightStack.trailingAnchor],
        [self.statusLabel.widthAnchor constraintEqualToAnchor:rightStack.widthAnchor],
    ]];

    [content addSubview:left];
    [content addSubview:right];
    [NSLayoutConstraint activateConstraints:@[
        [left.topAnchor constraintEqualToAnchor:content.topAnchor constant:16],
        [left.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [left.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [left.widthAnchor constraintEqualToConstant:350],
        [right.topAnchor constraintEqualToAnchor:content.topAnchor constant:16],
        [right.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [right.leadingAnchor constraintEqualToAnchor:left.trailingAnchor constant:16],
        [right.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
    ]];
}

#pragma mark - the list of animations

- (void)loadPresetNamed:(NSString *)name
{
    for (NSDictionary * preset in PresetDefinitions())
    {
        if ([preset[@"name"] isEqualToString:name])
        {
            [animations removeAllObjects];
            for (NSDictionary * animation in preset[@"animations"])
            {
                [animations addObject:[animation mutableCopy]];
            }
            break;
        }
    }
    [self.presetPopup selectItemWithTitle:name];
    [self.animationsTable reloadData];
    if (animations.count > 0)
    {
        [self.animationsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    }
    [self animationSelectionChanged];
    [self updatePreview];
}

- (void)presetChosen:(NSPopUpButton *)sender
{
    if (sender.indexOfSelectedItem > 0)
    {
        [self loadPresetNamed:sender.titleOfSelectedItem];
    }
}

- (void)addAnimationChosen:(NSMenuItem *)sender
{
    [animations addObject:NewAnimation(sender.representedObject)];
    [self.animationsTable reloadData];
    [self.animationsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:animations.count - 1] byExtendingSelection:NO];
    [self animationSelectionChanged];
    [self updatePreview];
}

- (void)removeAnimation:(id)sender
{
    NSInteger row = self.animationsTable.selectedRow;
    if (row < 0 || row >= (NSInteger)animations.count)
    {
        return;
    }
    [animations removeObjectAtIndex:row];
    [self.animationsTable reloadData];
    if (animations.count > 0)
    {
        [self.animationsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:MIN(row, (NSInteger)animations.count - 1)] byExtendingSelection:NO];
    }
    [self animationSelectionChanged];
    [self updatePreview];
}

- (NSMutableDictionary *)selectedAnimation
{
    NSInteger row = self.animationsTable.selectedRow;
    return (row >= 0 && row < (NSInteger)animations.count) ? animations[row] : nil;
}

- (NSString *)titleForAnimation:(NSDictionary *)animation
{
    NSString * kind = animation[@"kind"];
    if ([kind isEqualToString:@"animate"])
    {
        return [NSString stringWithFormat:@"Animate %@", Trim(animation[@"attr"])];
    }
    if ([kind isEqualToString:@"transform"])
    {
        NSDictionary * names = @{@"rotate": @"Spin (rotate)", @"scale": @"Scale", @"translate": @"Move (translate)",
                @"skewX": @"Skew horizontally", @"skewY": @"Skew vertically"};
        return names[animation[@"ttype"]] ?: @"Transform";
    }
    if ([kind isEqualToString:@"motion"])
    {
        return @"Move along a path";
    }
    return [NSString stringWithFormat:@"Set %@", Trim(animation[@"attr"])];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return (NSInteger)animations.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSTextField * field = [NSTextField labelWithString:[NSString stringWithFormat:@"%ld.  %@", (long)row + 1, [self titleForAnimation:animations[row]]]];
    field.lineBreakMode = NSLineBreakByTruncatingTail;
    return field;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
    [self animationSelectionChanged];
}

- (void)animationSelectionChanged
{
    self.removeButton.enabled = (self.animationsTable.selectedRow >= 0);
    [self rebuildSettings];
}

#pragma mark - settings of the selected animation

- (NSStackView *)rowWithLabel:(NSString *)labelText control:(NSView *)control
{
    NSTextField * label = [self label:labelText bold:NO];
    label.font = [NSFont systemFontOfSize:11];
    [label.widthAnchor constraintEqualToConstant:112].active = YES;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    NSStackView * row = [NSStackView stackViewWithViews:@[label, control]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.spacing = 8;
    row.alignment = NSLayoutAttributeCenterY;
    return row;
}

- (NSTextField *)fieldForKey:(NSString *)key width:(CGFloat)width
{
    NSTextField * field = [[NSTextField alloc] initWithFrame:NSZeroRect];
    field.font = [NSFont systemFontOfSize:11];
    field.controlSize = NSControlSizeSmall;
    field.stringValue = [self selectedAnimation][key] ?: @"";
    field.identifier = key;
    field.delegate = self;
    field.target = self;
    field.action = @selector(fieldChanged:);
    [field.widthAnchor constraintEqualToConstant:width].active = YES;
    return field;
}

- (NSPopUpButton *)popupForKey:(NSString *)key options:(NSArray<NSArray<NSString *> *> *)options
{
    NSPopUpButton * popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    popup.controlSize = NSControlSizeSmall;
    popup.font = [NSFont systemFontOfSize:11];
    NSString * current = [self selectedAnimation][key];
    for (NSArray<NSString *> * option in options)
    {
        NSMenuItem * item = [popup.menu addItemWithTitle:option[0] action:nil keyEquivalent:@""];
        item.representedObject = option[1];
        if ([option[1] isEqualToString:current])
        {
            [popup selectItem:item];
        }
    }
    popup.identifier = key;
    popup.target = self;
    popup.action = @selector(popupChanged:);
    [popup.widthAnchor constraintGreaterThanOrEqualToConstant:170].active = YES;
    return popup;
}

- (NSButton *)checkboxForKey:(NSString *)key title:(NSString *)title
{
    NSButton * checkbox = [NSButton checkboxWithTitle:title target:self action:@selector(checkboxChanged:)];
    checkbox.controlSize = NSControlSizeSmall;
    checkbox.font = [NSFont systemFontOfSize:11];
    checkbox.state = [[self selectedAnimation][key] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    checkbox.identifier = key;
    return checkbox;
}

- (void)rebuildSettings
{
    [self.settingsStack removeFromSuperview];
    self.settingsStack = nil;

    NSStackView * stack = [NSStackView stackViewWithViews:@[]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.settingsContainer addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.settingsContainer.topAnchor constant:10],
        [stack.leadingAnchor constraintEqualToAnchor:self.settingsContainer.leadingAnchor constant:10],
        [stack.trailingAnchor constraintEqualToAnchor:self.settingsContainer.trailingAnchor constant:-10],
    ]];
    self.settingsStack = stack;

    NSMutableDictionary * animation = [self selectedAnimation];
    if (animation == nil)
    {
        NSTextField * hint = [self label:@"Choose an animation in the list, or add one with Add Animation." bold:NO];
        hint.textColor = NSColor.secondaryLabelColor;
        [stack addArrangedSubview:hint];
        [self sizeSettingsContainer];
        return;
    }

    NSString * kind = animation[@"kind"];
    NSString * ttype = animation[@"ttype"];

    if ([kind isEqualToString:@"animate"])
    {
        NSComboBox * combo = [[NSComboBox alloc] initWithFrame:NSZeroRect];
        combo.controlSize = NSControlSizeSmall;
        combo.font = [NSFont systemFontOfSize:11];
        [combo addItemsWithObjectValues:@[@"opacity", @"fill", @"stroke", @"fill-opacity", @"stroke-opacity", @"stroke-width",
                @"r", @"cx", @"cy", @"x", @"y", @"width", @"height", @"rx", @"ry", @"stroke-dashoffset", @"d", @"points", @"offset", @"stop-color"]];
        combo.stringValue = animation[@"attr"] ?: @"";
        combo.identifier = @"attr";
        combo.delegate = self;
        combo.target = self;
        combo.action = @selector(fieldChanged:);
        [combo.widthAnchor constraintEqualToConstant:170].active = YES;
        [stack addArrangedSubview:[self rowWithLabel:@"Attribute" control:combo]];
        [stack addArrangedSubview:[self rowWithLabel:@"From" control:[self fieldForKey:@"from" width:170]]];
        [stack addArrangedSubview:[self rowWithLabel:@"To" control:[self fieldForKey:@"to" width:170]]];
    }
    else if ([kind isEqualToString:@"transform"])
    {
        [stack addArrangedSubview:[self rowWithLabel:@"Transform" control:[self popupForKey:@"ttype" options:@[
                @[@"Rotate (spin)", @"rotate"], @[@"Scale (grow or shrink)", @"scale"], @[@"Translate (move)", @"translate"],
                @[@"Skew horizontally", @"skewX"], @[@"Skew vertically", @"skewY"]]]]];
        NSString * fromLabel = @"From", * toLabel = @"To";
        if ([ttype isEqualToString:@"rotate"]) { fromLabel = @"From angle"; toLabel = @"To angle"; }
        else if ([ttype isEqualToString:@"scale"]) { fromLabel = @"From scale"; toLabel = @"To scale"; }
        else if ([ttype isEqualToString:@"translate"]) { fromLabel = @"From (x y)"; toLabel = @"To (x y)"; }
        else { fromLabel = @"From angle"; toLabel = @"To angle"; }
        [stack addArrangedSubview:[self rowWithLabel:fromLabel control:[self fieldForKey:@"from" width:170]]];
        [stack addArrangedSubview:[self rowWithLabel:toLabel control:[self fieldForKey:@"to" width:170]]];
        if ([ttype isEqualToString:@"rotate"] || [ttype isEqualToString:@"scale"])
        {
            [stack addArrangedSubview:[self checkboxForKey:@"around" title:@"Around the center of the element"]];
        }
        [stack addArrangedSubview:[self checkboxForKey:@"sum" title:@"Add to the element's own transform"]];
    }
    else if ([kind isEqualToString:@"motion"])
    {
        [stack addArrangedSubview:[self rowWithLabel:@"Path" control:[self fieldForKey:@"path" width:170]]];
        [stack addArrangedSubview:[self checkboxForKey:@"follow" title:@"Turn to follow the path"]];
        NSTextField * hint = [self label:@"The path is in the element's own coordinates, relative to where the element is now." bold:NO];
        hint.font = [NSFont systemFontOfSize:10];
        hint.textColor = NSColor.secondaryLabelColor;
        hint.lineBreakMode = NSLineBreakByWordWrapping;
        hint.preferredMaxLayoutWidth = 280;
        [stack addArrangedSubview:hint];
    }
    else
    {
        NSComboBox * combo = [[NSComboBox alloc] initWithFrame:NSZeroRect];
        combo.controlSize = NSControlSizeSmall;
        combo.font = [NSFont systemFontOfSize:11];
        [combo addItemsWithObjectValues:@[@"fill", @"stroke", @"opacity", @"visibility", @"display", @"stroke-width", @"r", @"x", @"y", @"width", @"height"]];
        combo.stringValue = animation[@"attr"] ?: @"";
        combo.identifier = @"attr";
        combo.delegate = self;
        combo.target = self;
        combo.action = @selector(fieldChanged:);
        [combo.widthAnchor constraintEqualToConstant:170].active = YES;
        [stack addArrangedSubview:[self rowWithLabel:@"Attribute" control:combo]];
        [stack addArrangedSubview:[self rowWithLabel:@"New value" control:[self fieldForKey:@"to" width:170]]];
    }

    // timing, shared by all kinds
    NSTextField * timingLabel = [self label:@"Timing" bold:YES];
    [stack addArrangedSubview:timingLabel];
    [stack addArrangedSubview:[self rowWithLabel:@"Starts" control:[self popupForKey:@"trigger" options:@[
            @[@"When the drawing loads", @"start"], @[@"When clicked", @"click"], @[@"When the pointer enters", @"mouseover"]]]]];
    [stack addArrangedSubview:[self rowWithLabel:@"Delay (seconds)" control:[self fieldForKey:@"delay" width:70]]];
    if (![kind isEqualToString:@"set"] || ![animation[@"fill"] isEqualToString:@"freeze"])
    {
        [stack addArrangedSubview:[self rowWithLabel:@"Duration (seconds)" control:[self fieldForKey:@"dur" width:70]]];
    }
    if (![kind isEqualToString:@"set"])
    {
        [stack addArrangedSubview:[self rowWithLabel:@"Repeat" control:[self popupForKey:@"repeat" options:@[
                @[@"Once", @"1"], @[@"2 times", @"2"], @[@"3 times", @"3"], @[@"5 times", @"5"], @[@"Forever", @"indefinite"]]]]];
    }
    [stack addArrangedSubview:[self rowWithLabel:@"When it ends" control:[self popupForKey:@"fill" options:@[
            @[@"Go back to the start", @"remove"], @[@"Hold the final value", @"freeze"]]]]];
    if (![kind isEqualToString:@"set"])
    {
        [stack addArrangedSubview:[self rowWithLabel:@"Easing" control:[self popupForKey:@"easing" options:@[
                @[@"Steady (linear)", @"linear"], @[@"Start slowly", @"in"], @[@"End slowly", @"out"], @[@"Start and end slowly", @"inout"],
                @[@"Overshoot a little", @"overshoot"], @[@"Jump (no in-between)", @"discrete"]]]]];
        [stack addArrangedSubview:[self checkboxForKey:@"reverse" title:@"Go back and forth (return to the start)"]];
    }

    [self sizeSettingsContainer];
}

- (void)sizeSettingsContainer
{
    [self.settingsStack layoutSubtreeIfNeeded];
    CGFloat height = self.settingsStack.fittingSize.height + 20;
    self.settingsContainer.frame = NSMakeRect(0, 0, self.settingsScrollView.contentSize.width, MAX(height, self.settingsScrollView.contentSize.height));
}

- (void)storeValue:(id)value forKey:(NSString *)key
{
    // a change in a setting: store it and update the list and the preview
    NSMutableDictionary * animation = [self selectedAnimation];
    if (animation == nil || key.length == 0)
    {
        return;
    }
    animation[key] = value;
    NSInteger row = self.animationsTable.selectedRow;
    [self.animationsTable reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:row] columnIndexes:[NSIndexSet indexSetWithIndex:0]];
    [self updatePreview];
}

- (void)fieldChanged:(NSTextField *)sender
{
    [self storeValue:sender.stringValue forKey:sender.identifier];
}

- (void)controlTextDidChange:(NSNotification *)notification
{
    NSTextField * field = notification.object;
    if (field == self.pivotXField || field == self.pivotYField)
    {
        [self updatePreview];
    }
    else if ([field isKindOfClass:[NSTextField class]] && field.identifier.length > 0)
    {
        [self storeValue:field.stringValue forKey:field.identifier];
    }
}

- (void)comboBoxSelectionDidChange:(NSNotification *)notification
{
    NSComboBox * combo = notification.object;
    NSString * value = combo.objectValueOfSelectedItem;
    if (value != nil)
    {
        [self storeValue:value forKey:combo.identifier];
    }
}

- (void)popupChanged:(NSPopUpButton *)sender
{
    NSString * value = sender.selectedItem.representedObject;
    [self storeValue:value forKey:sender.identifier];
    if ([sender.identifier isEqualToString:@"ttype"])
    {
        // each kind of transform takes different values
        NSMutableDictionary * animation = [self selectedAnimation];
        NSDictionary * defaults = @{@"rotate": @[@"0", @"360"], @"scale": @[@"1", @"1.3"], @"translate": @[@"0 0", @"50 0"],
                @"skewX": @[@"0", @"20"], @"skewY": @[@"0", @"20"]};
        NSArray * pair = defaults[value];
        animation[@"from"] = pair[0];
        animation[@"to"] = pair[1];
        [self rebuildSettings];
        [self updatePreview];
    }
    else if ([sender.identifier isEqualToString:@"fill"])
    {
        [self rebuildSettings];     // a "set" that holds its value needs no duration
    }
}

- (void)checkboxChanged:(NSButton *)sender
{
    [self storeValue:@(sender.state == NSControlStateValueOn) forKey:sender.identifier];
}

#pragma mark - writing the animation elements

// from/to values, with easing and going back and forth, as attributes
static NSString * ValueAttributes(NSString * from, NSString * to, BOOL reverse, NSString * easing, BOOL motionPoints)
{
    NSString * fromName = motionPoints ? @"0" : from;
    NSString * toName = motionPoints ? @"1" : to;
    NSString * valueAttribute = motionPoints ? @"keyPoints" : @"values";

    if ([easing isEqualToString:@"discrete"])
    {
        if (motionPoints)
        {
            return @" calcMode=\"discrete\" keyPoints=\"0;1\" keyTimes=\"0;0.5\"";
        }
        return [NSString stringWithFormat:@" calcMode=\"discrete\" values=\"%@;%@\"", Esc(fromName), Esc(toName)];
    }
    NSDictionary * spline = EasingSplines(easing);
    if (!reverse && spline == nil && !motionPoints)
    {
        return [NSString stringWithFormat:@" from=\"%@\" to=\"%@\"", Esc(fromName), Esc(toName)];
    }
    if (!reverse && spline == nil && motionPoints)
    {
        return @"";     // motion along the path at a steady pace needs nothing more
    }
    NSString * values = reverse ? [NSString stringWithFormat:@"%@;%@;%@", fromName, toName, fromName] : [NSString stringWithFormat:@"%@;%@", fromName, toName];
    NSString * keyTimes = reverse ? @"0;0.5;1" : @"0;1";
    NSMutableString * result = [NSMutableString string];
    if (spline != nil)
    {
        NSString * one = spline[@"spline"];
        NSString * splines = reverse ? [NSString stringWithFormat:@"%@;%@", one, one] : one;
        [result appendFormat:@" calcMode=\"spline\" %@=\"%@\" keyTimes=\"%@\" keySplines=\"%@\"", valueAttribute, Esc(values), keyTimes, splines];
    }
    else
    {
        [result appendFormat:@" calcMode=\"linear\" %@=\"%@\" keyTimes=\"%@\"", valueAttribute, Esc(values), keyTimes];
    }
    return result;
}

- (NSString *)timingAttributesForAnimation:(NSDictionary *)animation
{
    double dur = [animation[@"dur"] doubleValue];
    if (dur <= 0.0)
    {
        dur = 1.0;
    }
    double delay = MAX(0.0, [animation[@"delay"] doubleValue]);
    NSString * trigger = animation[@"trigger"];
    NSString * begin;
    if ([trigger isEqualToString:@"start"] || trigger.length == 0)
    {
        begin = [NSString stringWithFormat:@"%@s", Num(delay)];
    }
    else
    {
        begin = (delay > 0.0) ? [NSString stringWithFormat:@"%@+%@s", trigger, Num(delay)] : trigger;
    }
    NSMutableString * attributes = [NSMutableString stringWithFormat:@" begin=\"%@\"", begin];
    BOOL isSet = [animation[@"kind"] isEqualToString:@"set"];
    BOOL freeze = [animation[@"fill"] isEqualToString:@"freeze"];
    if (!(isSet && freeze))
    {
        [attributes appendFormat:@" dur=\"%@s\"", Num(dur)];
    }
    if (!isSet)
    {
        NSString * repeat = animation[@"repeat"];
        [attributes appendFormat:@" repeatCount=\"%@\"", repeat.length ? repeat : @"1"];
    }
    if (freeze)
    {
        [attributes appendString:@" fill=\"freeze\""];
    }
    return attributes;
}

// the animation elements for one animation, for an element whose center is (cx, cy)
- (NSArray<NSString *> *)markupForAnimation:(NSDictionary *)animation centerX:(double)cx centerY:(double)cy
{
    NSString * kind = animation[@"kind"];
    NSString * timing = [self timingAttributesForAnimation:animation];
    BOOL reverse = [animation[@"reverse"] boolValue];
    NSString * easing = animation[@"easing"] ?: @"linear";
    NSString * from = Trim(animation[@"from"]);
    NSString * to = Trim(animation[@"to"]);

    if ([kind isEqualToString:@"set"])
    {
        NSString * attr = Trim(animation[@"attr"]);
        if (attr.length == 0)
        {
            return @[];
        }
        return @[[NSString stringWithFormat:@"<set attributeName=\"%@\" to=\"%@\"%@/>", Esc(attr), Esc(to), timing]];
    }

    if ([kind isEqualToString:@"animate"])
    {
        NSString * attr = Trim(animation[@"attr"]);
        if (attr.length == 0)
        {
            return @[];
        }
        return @[[NSString stringWithFormat:@"<animate attributeName=\"%@\"%@%@/>", Esc(attr),
                ValueAttributes(from, to, reverse, easing, NO), timing]];
    }

    if ([kind isEqualToString:@"motion"])
    {
        NSString * path = Trim(animation[@"path"]);
        if (path.length == 0)
        {
            return @[];
        }
        NSString * rotate = [animation[@"follow"] boolValue] ? @" rotate=\"auto\"" : @"";
        return @[[NSString stringWithFormat:@"<animateMotion path=\"%@\"%@%@%@/>", Esc(path), rotate,
                ValueAttributes(@"", @"", reverse, easing, YES), timing]];
    }

    // transform
    NSString * ttype = animation[@"ttype"] ?: @"rotate";
    BOOL around = [animation[@"around"] boolValue];
    NSString * additive = [animation[@"sum"] boolValue] ? @" additive=\"sum\"" : @"";

    if ([ttype isEqualToString:@"scale"] && around)
    {
        double s1 = from.doubleValue, s2 = to.doubleValue;
        // scaling about a point is a translate and a scale played together
        NSString * move = [NSString stringWithFormat:@"%@ %@", Num(cx * (1.0 - s1)), Num(cy * (1.0 - s1))];
        NSString * moveTo = [NSString stringWithFormat:@"%@ %@", Num(cx * (1.0 - s2)), Num(cy * (1.0 - s2))];
        NSString * first = [NSString stringWithFormat:@"<animateTransform attributeName=\"transform\" type=\"translate\"%@%@%@/>",
                additive, ValueAttributes(move, moveTo, reverse, easing, NO), timing];
        NSString * second = [NSString stringWithFormat:@"<animateTransform attributeName=\"transform\" type=\"scale\" additive=\"sum\"%@%@/>",
                ValueAttributes(Num(s1), Num(s2), reverse, easing, NO), timing];
        return @[first, second];
    }
    if ([ttype isEqualToString:@"rotate"] && around)
    {
        from = [NSString stringWithFormat:@"%@ %@ %@", Num(from.doubleValue), Num(cx), Num(cy)];
        to = [NSString stringWithFormat:@"%@ %@ %@", Num(to.doubleValue), Num(cx), Num(cy)];
    }
    return @[[NSString stringWithFormat:@"<animateTransform attributeName=\"transform\" type=\"%@\"%@%@%@/>", Esc(ttype),
            additive, ValueAttributes(from, to, reverse, easing, NO), timing]];
}

- (NSArray<NSString *> *)allMarkupForCenterX:(double)cx centerY:(double)cy
{
    NSMutableArray * all = [NSMutableArray array];
    for (NSDictionary * animation in animations)
    {
        [all addObjectsFromArray:[self markupForAnimation:animation centerX:cx centerY:cy]];
    }
    return all;
}

#pragma mark - the preview

- (NSXMLElement *)documentRoot
{
    return ((MacSVGDocument *)self.documentWindowController.document).svgXmlDocument.rootElement;
}

- (NSString *)documentViewBox
{
    NSXMLElement * root = [self documentRoot];
    NSString * viewBox = [root attributeForName:@"viewBox"].stringValue;
    NSArray * parts = [viewBox componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ,\t\n\r"]];
    parts = [parts filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    if (parts.count == 4 && [parts[2] doubleValue] > 0 && [parts[3] doubleValue] > 0)
    {
        return [parts componentsJoinedByString:@" "];
    }
    NSString * width = [root attributeForName:@"width"].stringValue;
    NSString * height = [root attributeForName:@"height"].stringValue;
    double w = (width.doubleValue > 0 && ![width hasSuffix:@"%"]) ? width.doubleValue : 200;
    double h = (height.doubleValue > 0 && ![height hasSuffix:@"%"]) ? height.doubleValue : 200;
    return [NSString stringWithFormat:@"0 0 %@ %@", Num(w), Num(h)];
}

- (NSArray<NSXMLElement *> *)selectedXMLElements
{
    NSMutableArray * elements = [NSMutableArray array];
    SelectedElementsManager * manager = self.documentWindowController.svgXMLDOMSelectionManager.selectedElementsManager;
    for (NSNumber * index in [self selectedManagerIndexes])
    {
        [elements addObject:[manager xmlElementAtIndex:index.unsignedIntegerValue]];
    }
    return elements;
}

- (void)runPreviewScript:(NSString *)function payload:(NSDictionary *)payload
{
    if (!previewLoaded)
    {
        return;
    }
    NSData * json = [NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
    NSString * literal = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    NSString * script = [NSString stringWithFormat:@"%@(%@);", function, literal ?: @"{}"];
    [self.previewView evaluateJavaScript:script completionHandler:nil];
}

- (void)updatePreviewArtwork
{
    NSArray * selected = [self selectedXMLElements];
    [self.previewSourcePopup itemAtIndex:1].enabled = (selected.count > 0);
    BOOL useSelection = (self.previewSourcePopup.indexOfSelectedItem == 1) && (selected.count > 0);
    if (self.previewSourcePopup.indexOfSelectedItem == 1 && selected.count == 0)
    {
        [self.previewSourcePopup selectItemAtIndex:0];
    }

    NSDictionary * payload;
    if (!useSelection)
    {
        payload = @{@"viewBox": @"0 0 300 220", @"defs": @"", @"art": SampleArtwork};
    }
    else
    {
        NSMutableString * art = [NSMutableString string];
        for (NSXMLElement * element in selected)
        {
            [art appendString:element.XMLString];
        }
        // the drawing's own definitions and styles, so gradients and classes still work
        NSMutableString * defs = [NSMutableString string];
        for (NSXMLNode * child in [self documentRoot].children)
        {
            if ([child isKindOfClass:[NSXMLElement class]])
            {
                NSString * name = child.localName ?: child.name;
                if ([name isEqualToString:@"defs"] || [name isEqualToString:@"style"])
                {
                    [defs appendString:child.XMLString];
                }
            }
        }
        payload = @{@"viewBox": [self documentViewBox], @"defs": defs, @"art": art};
    }
    [self runPreviewScript:@"setArt" payload:payload];

    [self sendAnimationsToPreview];
}

- (void)previewSourceChanged:(id)sender
{
    [self updatePreviewArtwork];
}

- (void)replayPreview:(id)sender
{
    [self.previewView evaluateJavaScript:@"replay();" completionHandler:nil];
}

- (void)updatePreview
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(sendAnimationsToPreview) object:nil];
    [self performSelector:@selector(sendAnimationsToPreview) withObject:nil afterDelay:0.15];
}

- (BOOL)anyAnimationAddsToTransform
{
    for (NSDictionary * animation in animations)
    {
        if ([animation[@"kind"] isEqualToString:@"transform"] && [animation[@"sum"] boolValue])
        {
            return YES;
        }
    }
    return NO;
}

- (void)sendAnimationsToPreview
{
    if (!previewLoaded)
    {
        return;
    }
    BOOL group = (self.groupCheckbox.state == NSControlStateValueOn);
    NSDictionary * options = @{@"mode": @(self.pivotPopup.indexOfSelectedItem), @"px": @(self.pivotXField.doubleValue), @"py": @(self.pivotYField.doubleValue),
            @"index": @(MAX(0, self.pivotElementPopup.indexOfSelectedItem)), @"group": @(group), @"sum": @([self anyAnimationAddsToTransform])};
    NSData * json = [NSJSONSerialization dataWithJSONObject:options options:0 error:NULL];
    NSString * literal = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    NSString * script = [NSString stringWithFormat:@"JSON.stringify(centersFor(%@))", literal];

    __weak AnimationHelperWindowController * weakSelf = self;
    [self.previewView evaluateJavaScript:script completionHandler:^(id result, NSError * error) {
        AnimationHelperWindowController * strongSelf = weakSelf;
        if (strongSelf == nil || ![result isKindOfClass:[NSString class]])
        {
            return;
        }
        NSDictionary * centers = [NSJSONSerialization JSONObjectWithData:[(NSString *)result dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
        NSMutableArray * items = [NSMutableArray array];
        for (NSArray * center in centers[@"targets"])
        {
            double cx = (center.count > 0 && [center[0] isKindOfClass:[NSNumber class]]) ? [center[0] doubleValue] : 0.0;
            double cy = (center.count > 1 && [center[1] isKindOfClass:[NSNumber class]]) ? [center[1] doubleValue] : 0.0;
            [items addObject:[strongSelf allMarkupForCenterX:cx centerY:cy]];
        }
        id pivot = [centers[@"pivot"] isKindOfClass:[NSArray class]] ? centers[@"pivot"] : [NSNull null];
        [strongSelf runPreviewScript:@"setAnimations" payload:@{@"group": @(group), @"items": items, @"pivot": pivot}];
    }];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
    previewLoaded = YES;
    [self updatePreviewArtwork];
}

#pragma mark - using the animation

- (void)windowBecameKey:(NSNotification *)notification
{
    [self refreshSelectionState];
}

- (void)refreshSelectionState
{
    NSArray<NSXMLElement *> * selected = [self selectedXMLElements];
    NSUInteger count = selected.count;
    self.applyButton.enabled = (count > 0);
    self.applyButton.title = (count > 0) ?
            [NSString stringWithFormat:@"Add to Selection (%lu)", (unsigned long)count] : @"Add to Selection";

    // the elements that can supply a pivot
    NSInteger keepIndex = self.pivotElementPopup.indexOfSelectedItem;
    [self.pivotElementPopup removeAllItems];
    for (NSXMLElement * element in selected)
    {
        NSString * elementID = [element attributeForName:@"id"].stringValue;
        NSString * title = elementID.length ? [NSString stringWithFormat:@"%@ “%@”", element.name, elementID] : element.name;
        [self.pivotElementPopup addItemWithTitle:title];
    }
    if (keepIndex >= 0 && keepIndex < (NSInteger)count)
    {
        [self.pivotElementPopup selectItemAtIndex:keepIndex];
    }
    self.groupCheckbox.enabled = (count > 0);
    [self updatePivotDetailVisibility];
    [self updatePreviewArtwork];
}

- (void)updatePivotDetailVisibility
{
    NSInteger mode = self.pivotPopup.indexOfSelectedItem;
    BOOL point = (mode == 1);
    BOOL element = (mode == 2);
    for (NSView * view in self.pivotDetailRow.arrangedSubviews)
    {
        BOOL isElementPopup = (view == self.pivotElementPopup);
        view.hidden = isElementPopup ? !element : !point;
    }
    self.pivotDetailRow.hidden = (mode == 0);
}

- (void)optionsChanged:(id)sender
{
    [self updatePivotDetailVisibility];
    [self updatePreview];
}

- (void)showAnimationHelper
{
    [self showWindow:nil];
    [self.window makeKeyAndOrderFront:nil];
    [self refreshSelectionState];
    self.groupIdField.stringValue = [self uniqueIDFromName:self.groupIdField.stringValue];
}

- (void)setStatus:(NSString *)text
{
    self.statusLabel.stringValue = text ?: @"";
}

- (NSString *)uniqueIDFromName:(NSString *)name
{
    NSMutableString * clean = [NSMutableString string];
    for (NSUInteger i = 0; i < name.length; i++)
    {
        unichar c = [name characterAtIndex:i];
        BOOL keep = [[NSCharacterSet alphanumericCharacterSet] characterIsMember:c] || c == '-' || c == '_';
        unichar out = keep ? c : (unichar)'_';
        [clean appendFormat:@"%C", out];
    }
    if (clean.length == 0)
    {
        [clean appendString:@"group"];
    }
    if ([[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[clean characterAtIndex:0]])
    {
        [clean insertString:@"g" atIndex:0];
    }
    NSMutableSet * used = [NSMutableSet set];
    NSArray * idNodes = [((MacSVGDocument *)self.documentWindowController.document).svgXmlDocument nodesForXPath:@"//@id" error:NULL];
    for (NSXMLNode * node in idNodes)
    {
        [used addObject:node.stringValue];
    }
    if (![used containsObject:clean])
    {
        return clean;
    }
    NSString * base = clean;
    while (base.length > 1 && [[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[base characterAtIndex:base.length - 1]])
    {
        base = [base substringToIndex:base.length - 1];
    }
    for (NSInteger n = 1; n < 10000; n++)
    {
        NSString * candidate = [NSString stringWithFormat:@"%@%ld", base, (long)n];
        if (![used containsObject:candidate])
        {
            return candidate;
        }
    }
    return clean;
}

#pragma mark - pivot points in the drawing

// the bounds of an element in its parent's coordinates (its own transform applied), or NO if it has none
- (BOOL)boundsOfDOMElement:(DOMElement *)domElement into:(double *)box
{
    NSString * script = @"(function(e){var b;try{b=e.getBBox();}catch(x){return '';}var m=null;"
        @"try{if(e.transform&&e.transform.baseVal.numberOfItems)m=e.transform.baseVal.consolidate().matrix;}catch(x){}"
        @"var p=[[b.x,b.y],[b.x+b.width,b.y],[b.x,b.y+b.height],[b.x+b.width,b.y+b.height]],r=[1e30,1e30,-1e30,-1e30];"
        @"for(var i=0;i<4;i++){var x=p[i][0],y=p[i][1];if(m){var X=m.a*x+m.c*y+m.e,Y=m.b*x+m.d*y+m.f;x=X;y=Y;}"
        @"r[0]=Math.min(r[0],x);r[1]=Math.min(r[1],y);r[2]=Math.max(r[2],x);r[3]=Math.max(r[3],y);}return r.join(',');})(this)";
    id result = [domElement evaluateWebScript:script];
    if ([result isKindOfClass:[NSString class]] && [(NSString *)result length] > 0)
    {
        NSArray * parts = [(NSString *)result componentsSeparatedByString:@","];
        if (parts.count == 4)
        {
            for (int i = 0; i < 4; i++)
            {
                box[i] = [parts[i] doubleValue];
            }
            return YES;
        }
    }
    MacSVGAppDelegate * appDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    NSRect rect = [[appDelegate webKitInterface] bBoxForDOMElement:domElement];
    box[0] = rect.origin.x;
    box[1] = rect.origin.y;
    box[2] = rect.origin.x + rect.size.width;
    box[3] = rect.origin.y + rect.size.height;
    return YES;
}

// a point in the parent's coordinates, as the element's own coordinates need it when the animation is added to the element's transform
- (NSPoint)localPoint:(NSPoint)point forDOMElement:(DOMElement *)domElement addingToTransform:(BOOL)sum
{
    if (!sum)
    {
        return point;
    }
    NSString * script = [NSString stringWithFormat:@"(function(e,px,py){var m=null;"
        @"try{if(e.transform&&e.transform.baseVal.numberOfItems)m=e.transform.baseVal.consolidate().matrix;}catch(x){}"
        @"if(!m)return px+','+py;var i=m.inverse();return (i.a*px+i.c*py+i.e)+','+(i.b*px+i.d*py+i.f);})(this,%f,%f)", point.x, point.y];
    id result = [domElement evaluateWebScript:script];
    if ([result isKindOfClass:[NSString class]])
    {
        NSArray * parts = [(NSString *)result componentsSeparatedByString:@","];
        if (parts.count == 2)
        {
            return NSMakePoint([parts[0] doubleValue], [parts[1] doubleValue]);
        }
    }
    return point;
}

// the center of an element's own bounding box, in its own coordinates
- (NSPoint)localCenterOfDOMElement:(DOMElement *)domElement
{
    MacSVGAppDelegate * appDelegate = (MacSVGAppDelegate *)NSApp.delegate;
    NSRect box = [[appDelegate webKitInterface] bBoxForDOMElement:domElement];
    return NSMakePoint(box.origin.x + box.size.width / 2.0, box.origin.y + box.size.height / 2.0);
}

// manager indexes of the selected elements that can be animated: not the root, not animation elements, and not
// elements inside another selected element (they move with it)
- (NSArray<NSNumber *> *)selectedManagerIndexes
{
    SelectedElementsManager * manager = self.documentWindowController.svgXMLDOMSelectionManager.selectedElementsManager;
    NSMutableArray<NSXMLElement *> * all = [NSMutableArray array];
    for (NSUInteger i = 0; i < manager.selectedElementsCount; i++)
    {
        NSXMLElement * element = [manager xmlElementAtIndex:i];
        [all addObject:element ?: (NSXMLElement *)[NSNull null]];
    }
    NSSet * animationNames = [NSSet setWithArray:@[@"animate", @"animateTransform", @"animateMotion", @"animateColor", @"set", @"mpath"]];
    NSMutableArray * indexes = [NSMutableArray array];
    for (NSUInteger i = 0; i < all.count; i++)
    {
        NSXMLElement * element = all[i];
        if ((id)element == [NSNull null] || element == [self documentRoot] || [animationNames containsObject:(element.localName ?: element.name)])
        {
            continue;
        }
        BOOL insideAnother = NO;
        for (NSXMLNode * ancestor = element.parent; ancestor != nil; ancestor = ancestor.parent)
        {
            if ([all containsObject:(NSXMLElement *)ancestor])
            {
                insideAnother = YES;
                break;
            }
        }
        if (!insideAnother)
        {
            [indexes addObject:@(i)];
        }
    }
    return indexes;
}

// the pivot or center for each target: one entry per selected element, or a single entry for the new group
- (NSArray<NSValue *> *)targetCentersForGroup:(BOOL)group
{
    SelectedElementsManager * manager = self.documentWindowController.svgXMLDOMSelectionManager.selectedElementsManager;
    NSArray<NSNumber *> * indexes = [self selectedManagerIndexes];
    NSInteger mode = self.pivotPopup.indexOfSelectedItem;
    BOOL sum = [self anyAnimationAddsToTransform];

    BOOL havePivot = NO;
    NSPoint pivot = NSZeroPoint;
    if (mode == 1)
    {
        havePivot = YES;
        pivot = NSMakePoint(self.pivotXField.doubleValue, self.pivotYField.doubleValue);
    }
    else if (mode == 2 && indexes.count > 0)
    {
        NSInteger which = MAX(0, MIN(self.pivotElementPopup.indexOfSelectedItem, (NSInteger)indexes.count - 1));
        DOMElement * domElement = [manager domElementAtIndex:[indexes[which] unsignedIntegerValue]];
        double box[4];
        if (domElement != nil && [self boundsOfDOMElement:domElement into:box])
        {
            havePivot = YES;
            pivot = NSMakePoint((box[0] + box[2]) / 2.0, (box[1] + box[3]) / 2.0);
        }
    }

    NSMutableArray<NSValue *> * centers = [NSMutableArray array];
    if (group)
    {
        if (!havePivot)
        {
            double union_[4] = {1e30, 1e30, -1e30, -1e30};
            for (NSNumber * index in indexes)
            {
                DOMElement * domElement = [manager domElementAtIndex:index.unsignedIntegerValue];
                double box[4];
                if (domElement != nil && [self boundsOfDOMElement:domElement into:box])
                {
                    union_[0] = MIN(union_[0], box[0]);
                    union_[1] = MIN(union_[1], box[1]);
                    union_[2] = MAX(union_[2], box[2]);
                    union_[3] = MAX(union_[3], box[3]);
                }
            }
            if (union_[0] < 1e29)
            {
                pivot = NSMakePoint((union_[0] + union_[2]) / 2.0, (union_[1] + union_[3]) / 2.0);
            }
        }
        [centers addObject:[NSValue valueWithPoint:pivot]];
        return centers;
    }

    for (NSNumber * index in indexes)
    {
        DOMElement * domElement = [manager domElementAtIndex:index.unsignedIntegerValue];
        NSPoint center = NSZeroPoint;
        if (domElement != nil)
        {
            center = havePivot ? [self localPoint:pivot forDOMElement:domElement addingToTransform:sum] : [self localCenterOfDOMElement:domElement];
        }
        [centers addObject:[NSValue valueWithPoint:center]];
    }
    return centers;
}

- (void)applyToSelection:(id)sender
{
    MacSVGDocument * document = (MacSVGDocument *)self.documentWindowController.document;
    if (document == nil)
    {
        [self setStatus:@"The document has been closed."];
        return;
    }
    if (animations.count == 0)
    {
        [self setStatus:@"Add at least one animation first."];
        return;
    }
    NSString * busy = [MCPDocumentEditor busyReasonForDocument:document];
    if (busy != nil)
    {
        [self setStatus:busy];
        return;
    }
    NSArray<NSXMLElement *> * targets = [self selectedXMLElements];
    if (targets.count == 0)
    {
        [self setStatus:@"Select an element in the drawing first."];
        return;
    }

    BOOL group = (self.groupCheckbox.state == NSControlStateValueOn);
    NSXMLElement * parent = nil;
    NSArray<NSXMLElement *> * members = nil;
    if (group)
    {
        parent = (NSXMLElement *)targets.firstObject.parent;
        for (NSXMLElement * element in targets)
        {
            if (element.parent != parent)
            {
                [self setStatus:@"To group them, the selected elements must be in the same parent. Select elements side by side, or turn off grouping."];
                return;
            }
        }
        if (![parent isKindOfClass:[NSXMLElement class]])
        {
            [self setStatus:@"These elements cannot be grouped."];
            return;
        }
        members = [targets sortedArrayUsingComparator:^NSComparisonResult(NSXMLElement * a, NSXMLElement * b) {
            return [@(a.index) compare:@(b.index)];
        }];
    }

    // each target gets its own copy of the animations, aimed at its own pivot or center
    NSArray<NSValue *> * centers = [self targetCentersForGroup:group];
    NSMutableArray<NSArray<NSString *> *> * markupPerTarget = [NSMutableArray array];
    for (NSValue * value in centers)
    {
        NSPoint center = value.pointValue;
        [markupPerTarget addObject:[self allMarkupForCenterX:center.x centerY:center.y]];
    }

    NSString * groupID = group ? [self uniqueIDFromName:self.groupIdField.stringValue] : nil;
    __block NSString * problem = nil;
    __block NSUInteger added = 0;
    __block NSXMLElement * newGroup = nil;
    [MCPDocumentEditor changeDocument:document actionName:(group ? @"Group and Animate" : @"Add Animation") block:^{
        NSArray<NSXMLElement *> * animated = targets;
        if (group)
        {
            NSUInteger position = members.firstObject.index;
            problem = [MCPDocumentEditor insertSVG:[NSString stringWithFormat:@"<g id=\"%@\"/>", groupID] intoParent:parent document:document];
            if (problem != nil)
            {
                return;
            }
            NSXMLElement * created = (NSXMLElement *)parent.children.lastObject;
            [created detach];
            [parent insertChild:created atIndex:position];
            for (NSXMLElement * member in members)
            {
                [member detach];
                [created addChild:member];
            }
            newGroup = created;
            animated = @[created];
        }
        for (NSUInteger t = 0; t < animated.count && t < markupPerTarget.count; t++)
        {
            for (NSString * markup in markupPerTarget[t])
            {
                problem = [MCPDocumentEditor insertSVG:markup intoParent:animated[t] document:document];
                if (problem != nil)
                {
                    return;
                }
                added++;
            }
        }
    }];

    if (problem != nil)
    {
        [self setStatus:problem];
        return;
    }
    if (group)
    {
        [self.documentWindowController.svgXMLDOMSelectionManager selectXMLElement:newGroup];
        [self setStatus:[NSString stringWithFormat:@"Grouped %lu element%@ in “%@” and added %lu animation element%@ to the group. It is selected, so you can group it again for another level. Turn on Animate to see it play. Undo reverses it.",
                (unsigned long)members.count, members.count == 1 ? @"" : @"s", groupID, (unsigned long)added, added == 1 ? @"" : @"s"]];
        self.groupIdField.stringValue = [self uniqueIDFromName:groupID];
    }
    else
    {
        [self setStatus:[NSString stringWithFormat:@"Added %lu animation element%@ to %lu element%@. Turn on Animate to see them play. Undo reverses it.",
                (unsigned long)added, added == 1 ? @"" : @"s", (unsigned long)targets.count, targets.count == 1 ? @"" : @"s"]];
    }
    [self refreshSelectionState];
}

- (void)copyAnimationCode:(id)sender
{
    // the code for the first selected element (or the group), or for a center at the origin
    NSPoint center = NSZeroPoint;
    NSArray<NSValue *> * centers = [self targetCentersForGroup:(self.groupCheckbox.state == NSControlStateValueOn)];
    if (centers.count > 0)
    {
        center = centers.firstObject.pointValue;
    }
    NSString * code = [[self allMarkupForCenterX:center.x centerY:center.y] componentsJoinedByString:@"\n"];
    NSPasteboard * pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:code forType:NSPasteboardTypeString];
    [self setStatus:@"Copied the animation elements to the clipboard. Paste them inside the element or group to animate."];
}

- (void)closeWindow:(id)sender
{
    [self.window close];
}

@end
