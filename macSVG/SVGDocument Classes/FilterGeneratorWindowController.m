//
//  FilterGeneratorWindowController.m
//  macSVG
//

#import "FilterGeneratorWindowController.h"
#import <WebKit/WebKit.h>
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MCPDocumentEditor.h"

#pragma mark - small helpers

@interface FilterFlippedView : NSView
@end

@implementation FilterFlippedView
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

static NSString * HexForColor(NSColor * color)
{
    NSColor * rgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
    if (rgb == nil)
    {
        return @"#000000";
    }
    return [NSString stringWithFormat:@"#%02x%02x%02x",
            (int)lround(rgb.redComponent * 255.0), (int)lround(rgb.greenComponent * 255.0), (int)lround(rgb.blueComponent * 255.0)];
}

static NSColor * ColorForHex(NSString * hex)
{
    NSString * text = [hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([text hasPrefix:@"#"])
    {
        text = [text substringFromIndex:1];
    }
    if (text.length == 3)
    {
        unichar c0 = [text characterAtIndex:0], c1 = [text characterAtIndex:1], c2 = [text characterAtIndex:2];
        text = [NSString stringWithFormat:@"%C%C%C%C%C%C", c0, c0, c1, c1, c2, c2];
    }
    unsigned int value = 0;
    if (text.length != 6 || ![[NSScanner scannerWithString:text] scanHexInt:&value])
    {
        return nil;
    }
    return [NSColor colorWithSRGBRed:((value >> 16) & 0xff) / 255.0 green:((value >> 8) & 0xff) / 255.0
            blue:(value & 0xff) / 255.0 alpha:1.0];
}

#pragma mark - what the generator can build

static NSDictionary * SliderParam(NSString * key, NSString * label, double min, double max, double defaultValue, double step)
{
    return @{@"key": key, @"label": label, @"kind": @"slider", @"min": @(min), @"max": @(max),
            @"default": @(defaultValue), @"step": @(step)};
}

static NSDictionary * PopupParam(NSString * key, NSString * label, NSArray * options, NSString * defaultValue)
{
    return @{@"key": key, @"label": label, @"kind": @"popup", @"options": options, @"default": defaultValue};
}

static NSDictionary * ColorParam(NSString * key, NSString * label, NSString * defaultValue)
{
    return @{@"key": key, @"label": label, @"kind": @"color", @"default": defaultValue};
}

// the setting is only shown while another setting has one of the values
static NSDictionary * When(NSDictionary * param, NSString * key, NSArray * values)
{
    NSMutableDictionary * copy = [param mutableCopy];
    copy[@"whenKey"] = key;
    copy[@"whenValues"] = values;
    return copy;
}

static NSArray * EffectDefinitions(void)
{
    static NSArray * definitions = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray * channels = @[@"R", @"G", @"B", @"A"];
        definitions = @[
            @{@"type": @"blur", @"title": @"Gaussian Blur", @"inputs": @[@"Input"], @"params": @[
                SliderParam(@"stdX", @"Horizontal blur", 0, 50, 4, 0.1),
                SliderParam(@"stdY", @"Vertical blur", 0, 50, 4, 0.1)]},
            @{@"type": @"offset", @"title": @"Offset", @"inputs": @[@"Input"], @"params": @[
                SliderParam(@"dx", @"Horizontal", -100, 100, 5, 1),
                SliderParam(@"dy", @"Vertical", -100, 100, 5, 1)]},
            @{@"type": @"dropshadow", @"title": @"Drop Shadow", @"inputs": @[@"Input"], @"params": @[
                SliderParam(@"dx", @"Horizontal offset", -50, 50, 4, 1),
                SliderParam(@"dy", @"Vertical offset", -50, 50, 4, 1),
                SliderParam(@"blur", @"Blur", 0, 30, 3, 0.5),
                ColorParam(@"color", @"Color", @"#000000"),
                SliderParam(@"opacity", @"Opacity", 0, 1, 0.5, 0.01)]},
            @{@"type": @"flood", @"title": @"Flood (solid color)", @"inputs": @[], @"params": @[
                ColorParam(@"color", @"Color", @"#ff3366"),
                SliderParam(@"opacity", @"Opacity", 0, 1, 1, 0.01)]},
            @{@"type": @"colormatrix", @"title": @"Color Adjust", @"inputs": @[@"Input"], @"params": @[
                PopupParam(@"mode", @"Adjustment", @[@"saturate", @"hueRotate", @"brightness", @"contrast", @"sepia", @"invert", @"luminanceToAlpha"], @"saturate"),
                When(SliderParam(@"saturate", @"Saturation", 0, 3, 1, 0.05), @"mode", @[@"saturate"]),
                When(SliderParam(@"hue", @"Hue rotation (degrees)", 0, 360, 0, 1), @"mode", @[@"hueRotate"]),
                When(SliderParam(@"brightness", @"Brightness", 0, 3, 1, 0.05), @"mode", @[@"brightness"]),
                When(SliderParam(@"contrast", @"Contrast", 0, 3, 1, 0.05), @"mode", @[@"contrast"])]},
            @{@"type": @"transfer", @"title": @"Levels / Alpha Curve", @"inputs": @[@"Input"], @"params": @[
                SliderParam(@"slope", @"Color slope", 0, 3, 1, 0.05),
                SliderParam(@"intercept", @"Color offset", -1, 1, 0, 0.02),
                SliderParam(@"alphaSlope", @"Alpha slope", 0, 30, 1, 0.5),
                SliderParam(@"alphaIntercept", @"Alpha offset", -15, 15, 0, 0.5)]},
            @{@"type": @"blend", @"title": @"Blend", @"inputs": @[@"Top layer", @"Bottom layer"], @"params": @[
                PopupParam(@"mode", @"Mode", @[@"normal", @"multiply", @"screen", @"darken", @"lighten", @"overlay", @"color-dodge", @"color-burn", @"hard-light", @"soft-light", @"difference", @"exclusion"], @"multiply")]},
            @{@"type": @"composite", @"title": @"Composite", @"inputs": @[@"First", @"Second"], @"params": @[
                PopupParam(@"operator", @"Operator", @[@"over", @"in", @"out", @"atop", @"xor", @"arithmetic"], @"in"),
                When(SliderParam(@"k1", @"k1 (first × second)", -2, 2, 0, 0.05), @"operator", @[@"arithmetic"]),
                When(SliderParam(@"k2", @"k2 (first)", -2, 2, 1, 0.05), @"operator", @[@"arithmetic"]),
                When(SliderParam(@"k3", @"k3 (second)", -2, 2, 1, 0.05), @"operator", @[@"arithmetic"]),
                When(SliderParam(@"k4", @"k4 (constant)", -2, 2, 0, 0.05), @"operator", @[@"arithmetic"])]},
            @{@"type": @"merge", @"title": @"Merge Layers", @"inputs": @[@"Bottom layer", @"Top layer"], @"params": @[]},
            @{@"type": @"morphology", @"title": @"Grow / Shrink", @"inputs": @[@"Input"], @"params": @[
                PopupParam(@"operator", @"Operation", @[@"dilate", @"erode"], @"dilate"),
                SliderParam(@"radius", @"Radius", 0, 30, 2, 0.5)]},
            @{@"type": @"turbulence", @"title": @"Turbulence (noise)", @"inputs": @[], @"params": @[
                PopupParam(@"type", @"Kind", @[@"fractalNoise", @"turbulence"], @"fractalNoise"),
                SliderParam(@"freqX", @"Horizontal frequency", 0, 0.2, 0.02, 0.001),
                SliderParam(@"freqY", @"Vertical frequency", 0, 0.2, 0.02, 0.001),
                SliderParam(@"octaves", @"Octaves", 1, 8, 3, 1),
                SliderParam(@"seed", @"Seed", 0, 100, 1, 1)]},
            @{@"type": @"displace", @"title": @"Displacement (warp)", @"inputs": @[@"Image to warp", @"Displacement map"], @"params": @[
                SliderParam(@"scale", @"Scale", 0, 100, 20, 1),
                PopupParam(@"xChannel", @"Horizontal channel", channels, @"R"),
                PopupParam(@"yChannel", @"Vertical channel", channels, @"G")]},
            @{@"type": @"diffuse", @"title": @"Diffuse Lighting", @"inputs": @[@"Height map (uses alpha)"], @"params": @[
                SliderParam(@"surfaceScale", @"Surface height", 0, 10, 2, 0.1),
                SliderParam(@"constant", @"Diffuse amount", 0, 3, 1, 0.05),
                SliderParam(@"azimuth", @"Light direction", 0, 360, 45, 1),
                SliderParam(@"elevation", @"Light height", 0, 90, 55, 1),
                ColorParam(@"color", @"Light color", @"#ffffff")]},
            @{@"type": @"specular", @"title": @"Specular Lighting", @"inputs": @[@"Height map (uses alpha)"], @"params": @[
                SliderParam(@"surfaceScale", @"Surface height", 0, 10, 3, 0.1),
                SliderParam(@"constant", @"Specular amount", 0, 3, 1, 0.05),
                SliderParam(@"exponent", @"Shininess", 1, 128, 20, 1),
                SliderParam(@"azimuth", @"Light direction", 0, 360, 235, 1),
                SliderParam(@"elevation", @"Light height", 0, 90, 30, 1),
                ColorParam(@"color", @"Light color", @"#ffffff")]},
        ];
    });
    return definitions;
}

static NSDictionary * DefinitionForType(NSString * type)
{
    for (NSDictionary * definition in EffectDefinitions())
    {
        if ([definition[@"type"] isEqualToString:type])
        {
            return definition;
        }
    }
    return nil;
}

// Presets. "in" and "in2" are src (the graphic), alpha, prev (the effect before) or #n (effect n of the preset, from 0).
static NSArray * PresetDefinitions(void)
{
    static NSArray * presets = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        presets = @[
            @{@"name": @"Drop Shadow", @"effects": @[
                @{@"type": @"dropshadow", @"p": @{@"dx": @4, @"dy": @4, @"blur": @4, @"opacity": @0.55}}]},
            @{@"name": @"Soft Glow", @"effects": @[
                @{@"type": @"blur", @"in": @"src", @"p": @{@"stdX": @6, @"stdY": @6}},
                @{@"type": @"merge", @"in": @"#0", @"in2": @"src"}]},
            @{@"name": @"Blur", @"effects": @[
                @{@"type": @"blur", @"p": @{@"stdX": @5, @"stdY": @5}}]},
            @{@"name": @"Grayscale", @"effects": @[
                @{@"type": @"colormatrix", @"p": @{@"mode": @"saturate", @"saturate": @0}}]},
            @{@"name": @"Sepia", @"effects": @[
                @{@"type": @"colormatrix", @"p": @{@"mode": @"sepia"}}]},
            @{@"name": @"Invert Colors", @"effects": @[
                @{@"type": @"colormatrix", @"p": @{@"mode": @"invert"}}]},
            @{@"name": @"Wavy Warp", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"turbulence", @"freqX": @0.008, @"freqY": @0.025, @"octaves": @2, @"seed": @3}},
                @{@"type": @"displace", @"in": @"src", @"in2": @"#0", @"p": @{@"scale": @24}}]},
            @{@"name": @"Rough Edges", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"turbulence", @"freqX": @0.06, @"freqY": @0.06, @"octaves": @2, @"seed": @7}},
                @{@"type": @"displace", @"in": @"src", @"in2": @"#0", @"p": @{@"scale": @7}}]},
            @{@"name": @"Bevel", @"effects": @[
                @{@"type": @"blur", @"in": @"alpha", @"p": @{@"stdX": @3, @"stdY": @3}},
                @{@"type": @"specular", @"in": @"#0", @"p": @{@"surfaceScale": @5, @"constant": @1, @"exponent": @20, @"azimuth": @235, @"elevation": @30}},
                @{@"type": @"composite", @"in": @"#1", @"in2": @"alpha", @"p": @{@"operator": @"in"}},
                @{@"type": @"composite", @"in": @"src", @"in2": @"#2", @"p": @{@"operator": @"arithmetic", @"k1": @0, @"k2": @1, @"k3": @1, @"k4": @0}}]},
            @{@"name": @"Paper Texture", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.04, @"freqY": @0.04, @"octaves": @5, @"seed": @2}},
                @{@"type": @"diffuse", @"in": @"#0", @"p": @{@"surfaceScale": @2, @"constant": @1.2, @"azimuth": @45, @"elevation": @60}},
                @{@"type": @"composite", @"in": @"src", @"in2": @"#1", @"p": @{@"operator": @"arithmetic", @"k1": @1, @"k2": @0, @"k3": @0, @"k4": @0}}]},
            @{@"name": @"Gooey", @"effects": @[
                @{@"type": @"blur", @"in": @"src", @"p": @{@"stdX": @8, @"stdY": @8}},
                @{@"type": @"transfer", @"p": @{@"alphaSlope": @18, @"alphaIntercept": @-7}}]},
            @{@"name": @"Outline", @"effects": @[
                @{@"type": @"morphology", @"in": @"alpha", @"p": @{@"operator": @"dilate", @"radius": @3}},
                @{@"type": @"flood", @"p": @{@"color": @"#000000", @"opacity": @1}},
                @{@"type": @"composite", @"in": @"#1", @"in2": @"#0", @"p": @{@"operator": @"in"}},
                @{@"type": @"merge", @"in": @"#2", @"in2": @"src"}]},
        ];
    });
    return presets;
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
    @"<defs id='userdefs'></defs><defs id='fdefs'></defs><g id='art'></g></svg>"
    @"<script>"
    @"var NS='http://www.w3.org/2000/svg';"
    @"function parse(m){var d=new DOMParser().parseFromString('<svg xmlns=\"'+NS+'\" xmlns:xlink=\"http://www.w3.org/1999/xlink\">'+m+'</svg>','image/svg+xml');return d.documentElement;}"
    @"function fill(t,m){while(t.firstChild)t.removeChild(t.firstChild);var p=parse(m);if(p.getElementsByTagName('parsererror').length)return;"
    @"while(p.firstChild){t.appendChild(document.importNode(p.firstChild,true));p.removeChild(p.firstChild);}}"
    @"function setArt(o){document.getElementById('s').setAttribute('viewBox',o.viewBox);fill(document.getElementById('userdefs'),o.defs||'');fill(document.getElementById('art'),o.art);}"
    @"function setFilter(o){fill(document.getElementById('fdefs'),o.markup);document.getElementById('art').setAttribute('filter','url(#'+o.id+')');startAnims();}"
    // The filter's animate elements are written into the saved drawing as they are, but the preview plays them with script
// instead: in a sandboxed app WebKit does not redraw an SVG filter that is animated by SMIL.
@"var anims=[],t0=0,pt=0,paused=false,rafId=0;"
    @"function nums(t){t=t.trim();if(t.charAt(0)==='#'){return [1,3,5].map(function(i){return parseInt(t.substr(i,2),16);});}return t.split(/[\\s,]+/).map(Number);}"
    @"function hex(c){return '#'+c.map(function(v){return ('0'+Math.max(0,Math.min(255,Math.round(v))).toString(16)).slice(-2);}).join('');}"
    @"function ease(k,x){var x1=k[0],y1=k[1],x2=k[2],y2=k[3],lo=0,hi=1,t=x;for(var i=0;i<24;i++){var cx=3*x1*t*(1-t)*(1-t)+3*x2*t*t*(1-t)+t*t*t;if(cx<x){lo=t;}else{hi=t;}t=(lo+hi)/2;}return 3*y1*t*(1-t)*(1-t)+3*y2*t*t*(1-t)+t*t*t;}"
    @"function pathOf(e,r){var p=[];while(e&&e!==r){var par=e.parentNode;p.unshift(Array.prototype.indexOf.call(par.children,e));e=par;}return p;}"
    @"function at(r,p){for(var i=0;i<p.length;i++){r=r.children[p[i]];}return r;}"
    @"function startAnims(){anims=[];var list=document.querySelectorAll('#fdefs animate');"
    @"for(var i=0;i<list.length;i++){var a=list[i],spline=a.getAttribute('calcMode')==='spline';"
    @"anims.push({el:a.parentNode,path:null,color:(a.getAttribute('values')||'').trim().charAt(0)==='#',attr:a.getAttribute('attributeName'),vals:(a.getAttribute('values')||'').split(';').map(nums),"
    @"ks:spline?(a.getAttribute('keySplines')||'').split(';').map(nums):null,dur:parseFloat(a.getAttribute('dur'))*1000,"
    @"begin:parseFloat(a.getAttribute('begin')||'0')*1000,forever:a.getAttribute('repeatCount')==='indefinite'});}"
    @"for(i=list.length-1;i>=0;i--){list[i].parentNode.removeChild(list[i]);}"
    @"var root=document.getElementById('fdefs').firstElementChild;for(i=0;i<anims.length;i++){anims[i].path=pathOf(anims[i].el,root);}"
    @"if(!paused){t0=performance.now();resetClock();}else{render(pt);}if(!rafId&&anims.length){rafId=requestAnimationFrame(tick);}}"
    @"function tick(now){rafId=0;if(!anims.length){return;}rafId=requestAnimationFrame(tick);if(!paused){render(now);}}"
    @"function render(now){"
    @"var fd=document.getElementById('fdefs'),root=fd.firstElementChild;if(!root){return;}var clone=root.cloneNode(true);"
    @"for(var i=0;i<anims.length;i++){var a=anims[i],e=now-t0-a.begin;if(!(a.dur>0)){continue;}if(e<0){e=0;}var n=a.vals.length-1,ph;"
    @"if(!a.forever&&e>=a.dur){ph=1;}else{ph=(e%a.dur)/a.dur;}var seg=Math.min(Math.floor(ph*n),n-1),loc=ph*n-seg;if(a.ks&&a.ks[seg]){loc=ease(a.ks[seg],loc);}"
    @"var from=a.vals[seg],to=a.vals[seg+1],out=[];for(var j=0;j<from.length;j++){out.push(from[j]+(to[j]-from[j])*loc);}at(clone,a.path).setAttribute(a.attr,a.color?hex(out):out.join(' '));}"
    @"fd.replaceChild(clone,root);document.getElementById('art').setAttribute('filter','url(#'+clone.getAttribute('id')+')');}"
    @"function pauseAnim(o){var p=o.p;if(p&&!paused){pt=performance.now();}if(!p&&paused){t0+=performance.now()-pt;}paused=p;"
    @"var s=document.getElementById('s');if(p){s.pauseAnimations();}else{s.unpauseAnimations();}}"
    @"function seek(t){var s=document.getElementById('s');s.setCurrentTime(t/1000);if(paused){t0=pt-t;render(pt);}else{t0=performance.now()-t;}}"
    @"function goStart(){seek(0);}"
    @"function stepAnim(o){pauseAnim({p:true});seek(Math.max(0,pt-t0+o.dt*1000));}"
    @"function seekAnim(o){pauseAnim({p:true});seek(o.t*1000);}"
    @"function resetClock(){var s=document.getElementById('s');s.setCurrentTime(0);s.unpauseAnimations();}"
    @"function previewTime(){return ((paused?pt:performance.now())-t0)/1000;}"
    @"function clearFilter(){anims=[];if(!paused){t0=performance.now();resetClock();}fill(document.getElementById('fdefs'),'');document.getElementById('art').removeAttribute('filter');}"
    @"</script></body></html>";

static NSString * const SampleArtwork =
    @"<rect x='40' y='28' width='110' height='84' rx='14' fill='#e8554e'/>"
    @"<circle cx='205' cy='78' r='44' fill='#3b82c4'/>"
    @"<path d='M82 190 L96 156 L128 156 L102 136 L112 104 L82 124 L52 104 L62 136 L36 156 L68 156 Z' fill='#f2c14e' stroke='#7a5a00' stroke-width='3'/>"
    @"<text x='132' y='186' font-family='Helvetica,Arial,sans-serif' font-size='46' font-weight='bold' fill='#2e7d4f'>Filter</text>";

static NSString * const PreviewFilterID = @"macsvg_filter_preview";

#pragma mark - the window

static NSPasteboardType const kEffectRowPasteboardType = @"com.arkphone.macsvg.filtergenerator.effectrow";

@interface FilterGeneratorWindowController () <NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate, WKNavigationDelegate>
{
    NSMutableArray<NSMutableDictionary *> * effects;     // the pipeline, first effect first
    NSInteger nextUid;
    NSMutableDictionary<NSString *, NSDictionary *> * paramControls;   // key -> @{slider, field, well}
    NSMutableDictionary<NSString *, NSDictionary *> * animControls;    // key -> @{check, slider, field}
    BOOL animationPaused;
    BOOL previewLoaded;
    BOOL rebuildingSettings;
    double loopDelay;       // of the animation that takes longest to get through once, for the scrub slider
    double loopDuration;
    BOOL loopForever;       // whether that animation repeats
}

@property (weak) MacSVGDocumentWindowController * documentWindowController;
@property (strong) NSTableView * effectsTable;
@property (strong) FilterFlippedView * settingsContainer;
@property (strong) NSScrollView * settingsScrollView;
@property (strong) NSStackView * settingsStack;
@property (strong) WKWebView * previewView;
@property (strong) NSPopUpButton * presetPopup;
@property (strong) NSPopUpButton * addEffectButton;
@property (strong) NSPopUpButton * previewSourcePopup;
@property (strong) NSButton * pauseButton;
@property (strong) MacSVGTimeField * timeLabel;
@property (strong) NSTimer * timeTimer;
@property (strong) NSSlider * scrubSlider;
@property (strong) NSTextField * filterIdField;
@property (strong) NSSlider * marginSlider;
@property (strong) NSTextField * marginLabel;
@property (strong) NSButton * srgbCheckbox;
@property (strong) NSTextField * statusLabel;
@property (strong) NSButton * applyButton;
@property (strong) NSButton * removeButton;
@property (strong) NSButton * upButton;
@property (strong) NSButton * downButton;

@end

@implementation FilterGeneratorWindowController

- (instancetype)initWithDocumentWindowController:(MacSVGDocumentWindowController *)documentWindowController
{
    NSWindow * window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 680)
            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
            backing:NSBackingStoreBuffered defer:NO];
    window.title = @"Filter Generator";
    window.minSize = NSMakeSize(860, 560);
    window.releasedWhenClosed = NO;

    self = [super initWithWindow:window];
    if (self)
    {
        _documentWindowController = documentWindowController;
        effects = [NSMutableArray array];
        nextUid = 1;
        paramControls = [NSMutableDictionary dictionary];
        animControls = [NSMutableDictionary dictionary];
        [self buildInterface];
        [self loadPresetNamed:@"Drop Shadow"];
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

    // left column: preset, pipeline, settings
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

    self.effectsTable = [[NSTableView alloc] initWithFrame:NSZeroRect];
    NSTableColumn * column = [[NSTableColumn alloc] initWithIdentifier:@"effect"];
    column.resizingMask = NSTableColumnAutoresizingMask;
    [self.effectsTable addTableColumn:column];
    self.effectsTable.headerView = nil;
    self.effectsTable.dataSource = self;
    self.effectsTable.delegate = self;
    self.effectsTable.rowHeight = 22;
    [self.effectsTable registerForDraggedTypes:@[kEffectRowPasteboardType]];
    [self.effectsTable setDraggingSourceOperationMask:NSDragOperationMove forLocal:YES];
    NSScrollView * tableScroll = [[NSScrollView alloc] init];
    tableScroll.documentView = self.effectsTable;
    tableScroll.hasVerticalScroller = YES;
    tableScroll.borderType = NSBezelBorder;
    tableScroll.translatesAutoresizingMaskIntoConstraints = NO;

    self.addEffectButton = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:YES];
    self.addEffectButton.controlSize = NSControlSizeSmall;
    [self.addEffectButton addItemWithTitle:@"Add Effect"];
    for (NSDictionary * definition in EffectDefinitions())
    {
        NSMenuItem * item = [self.addEffectButton.menu addItemWithTitle:definition[@"title"] action:@selector(addEffectChosen:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = definition[@"type"];
    }
    self.removeButton = [self button:@"Remove" action:@selector(removeEffect:)];
    self.upButton = [self button:@"Up" action:@selector(moveEffectUp:)];
    self.downButton = [self button:@"Down" action:@selector(moveEffectDown:)];
    NSStackView * pipelineButtons = [NSStackView stackViewWithViews:@[self.addEffectButton, self.removeButton, self.upButton, self.downButton]];
    pipelineButtons.spacing = 6;

    self.settingsContainer = [[FilterFlippedView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
    self.settingsContainer.autoresizingMask = NSViewWidthSizable;
    self.settingsScrollView = [[NSScrollView alloc] init];
    self.settingsScrollView.documentView = self.settingsContainer;
    self.settingsScrollView.hasVerticalScroller = YES;
    self.settingsScrollView.drawsBackground = NO;
    self.settingsScrollView.borderType = NSBezelBorder;
    self.settingsScrollView.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField * pipelineLabel = [self label:@"Effects, applied from the top down" bold:YES];
    NSTextField * settingsLabel = [self label:@"Settings of the selected effect" bold:YES];

    NSStackView * leftStack = [NSStackView stackViewWithViews:@[presetRow, pipelineLabel, tableScroll, pipelineButtons, settingsLabel, self.settingsScrollView]];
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
        [tableScroll.heightAnchor constraintEqualToConstant:150],
        [self.settingsScrollView.widthAnchor constraintEqualToAnchor:leftStack.widthAnchor],
        [self.settingsScrollView.heightAnchor constraintGreaterThanOrEqualToConstant:160],
    ]];

    // right column: preview and the buttons
    NSView * right = [[NSView alloc] init];
    right.translatesAutoresizingMaskIntoConstraints = NO;

    self.previewSourcePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.previewSourcePopup addItemsWithTitles:@[@"Sample artwork", @"Selected elements"]];
    self.previewSourcePopup.target = self;
    self.previewSourcePopup.action = @selector(previewSourceChanged:);
    NSStackView * previewRow = [NSStackView stackViewWithViews:@[[self label:@"Preview" bold:YES], self.previewSourcePopup, [self makeTransportRow], [self makeTimeLabel]]];
    previewRow.spacing = 8;

    WKWebViewConfiguration * configuration = [[WKWebViewConfiguration alloc] init];
    self.previewView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:configuration];
    self.previewView.navigationDelegate = self;
    self.previewView.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewView.wantsLayer = YES;
    self.previewView.layer.borderWidth = 1;
    self.previewView.layer.borderColor = NSColor.separatorColor.CGColor;
    [self.previewView loadHTMLString:PreviewPageHTML baseURL:nil];

    self.scrubSlider = [NSSlider sliderWithValue:0 minValue:0 maxValue:1 target:self action:@selector(scrubChanged:)];
    self.scrubSlider.controlSize = NSControlSizeSmall;
    self.scrubSlider.enabled = NO;
    self.scrubSlider.accessibilityLabel = @"Scrub through the animation";
    self.scrubSlider.toolTip = @"Drag to step through the animation by hand. The preview pauses where you leave it.";
    NSStackView * scrubRow = [NSStackView stackViewWithViews:@[[self label:@"Scrub" bold:NO], self.scrubSlider]];
    scrubRow.spacing = 8;
    scrubRow.alignment = NSLayoutAttributeCenterY;

    self.filterIdField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.filterIdField.stringValue = @"filter1";
    self.filterIdField.delegate = self;
    [self.filterIdField.widthAnchor constraintEqualToConstant:120].active = YES;
    self.marginSlider = [NSSlider sliderWithValue:20 minValue:0 maxValue:100 target:self action:@selector(marginChanged:)];
    self.marginSlider.controlSize = NSControlSizeSmall;
    [self.marginSlider.widthAnchor constraintEqualToConstant:110].active = YES;
    self.marginLabel = [self label:@"20%" bold:NO];
    self.srgbCheckbox = [NSButton checkboxWithTitle:@"sRGB colors" target:self action:@selector(marginChanged:)];
    self.srgbCheckbox.state = NSControlStateValueOn;
    self.srgbCheckbox.toolTip = @"Adds color-interpolation-filters=\"sRGB\", which makes blurs and color changes look like they do in most editors. SVG's own default is linearRGB.";
    NSStackView * optionsRow = [NSStackView stackViewWithViews:@[[self label:@"Filter id" bold:NO], self.filterIdField,
            [self label:@"Margin" bold:NO], self.marginSlider, self.marginLabel, self.srgbCheckbox]];
    optionsRow.spacing = 8;
    optionsRow.alignment = NSLayoutAttributeCenterY;

    self.applyButton = [self button:@"Apply to Selection" action:@selector(applyToSelection:)];
    self.applyButton.keyEquivalent = @"\r";
    NSButton * addButton = [self button:@"Add to Defs Only" action:@selector(addToDefs:)];
    NSButton * copyButton = [self button:@"Copy Filter Code" action:@selector(copyFilterCode:)];
    NSButton * closeButton = [self button:@"Close" action:@selector(closeWindow:)];
    NSStackView * buttonRow = [NSStackView stackViewWithViews:@[copyButton, addButton, self.applyButton, closeButton]];
    buttonRow.spacing = 8;

    self.statusLabel = [self label:@"" bold:NO];
    self.statusLabel.textColor = NSColor.secondaryLabelColor;
    self.statusLabel.font = [NSFont systemFontOfSize:11];
    self.statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    NSStackView * rightStack = [NSStackView stackViewWithViews:@[previewRow, self.previewView, scrubRow, optionsRow, self.statusLabel, buttonRow]];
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
        [scrubRow.widthAnchor constraintEqualToAnchor:rightStack.widthAnchor],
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

#pragma mark - the pipeline

- (NSMutableDictionary *)newEffectOfType:(NSString *)type
{
    NSDictionary * definition = DefinitionForType(type);
    NSMutableDictionary * params = [NSMutableDictionary dictionary];
    for (NSDictionary * param in definition[@"params"])
    {
        params[param[@"key"]] = param[@"default"];
    }
    NSMutableDictionary * effect = [NSMutableDictionary dictionary];
    effect[@"uid"] = @(nextUid++);
    effect[@"type"] = type;
    effect[@"params"] = params;
    effect[@"in"] = @"prev";
    effect[@"in2"] = [type isEqualToString:@"displace"] ? @"prev" : @"SourceGraphic";
    if ([type isEqualToString:@"displace"])
    {
        effect[@"in"] = @"SourceGraphic";
    }
    return effect;
}

- (void)loadPresetNamed:(NSString *)name
{
    for (NSDictionary * preset in PresetDefinitions())
    {
        if (![preset[@"name"] isEqualToString:name])
        {
            continue;
        }
        [effects removeAllObjects];
        NSString * (^resolve)(NSString *) = ^NSString *(NSString * spec)
        {
            if ([spec isEqualToString:@"src"]) { return @"SourceGraphic"; }
            if ([spec isEqualToString:@"alpha"]) { return @"SourceAlpha"; }
            if ([spec hasPrefix:@"#"])
            {
                NSInteger index = [spec substringFromIndex:1].integerValue;
                if (index >= 0 && index < (NSInteger)self->effects.count)
                {
                    return [NSString stringWithFormat:@"uid:%@", self->effects[index][@"uid"]];
                }
            }
            return @"prev";
        };
        for (NSDictionary * item in preset[@"effects"])
        {
            NSMutableDictionary * effect = [self newEffectOfType:item[@"type"]];
            [effect[@"params"] addEntriesFromDictionary:item[@"p"] ?: @{}];
            if (item[@"in"] != nil) { effect[@"in"] = resolve(item[@"in"]); }
            if (item[@"in2"] != nil) { effect[@"in2"] = resolve(item[@"in2"]); }
            [effects addObject:effect];
        }
        break;
    }
    [self.effectsTable reloadData];
    if (effects.count > 0)
    {
        [self.effectsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    }
    [self effectSelectionChanged];
}

- (void)presetChosen:(NSPopUpButton *)sender
{
    if (sender.indexOfSelectedItem > 0)
    {
        [self loadPresetNamed:sender.titleOfSelectedItem];
    }
}

- (void)addEffectChosen:(NSMenuItem *)sender
{
    NSMutableDictionary * effect = [self newEffectOfType:sender.representedObject];
    NSInteger selected = self.effectsTable.selectedRow;
    NSInteger index = (selected >= 0) ? selected + 1 : (NSInteger)effects.count;
    [effects insertObject:effect atIndex:index];
    [self.effectsTable reloadData];
    [self.effectsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
    [self fixInputReferences];
    [self effectSelectionChanged];
}

- (void)removeEffect:(id)sender
{
    NSInteger row = self.effectsTable.selectedRow;
    if (row < 0)
    {
        return;
    }
    [effects removeObjectAtIndex:row];
    [self fixInputReferences];
    [self.effectsTable reloadData];
    if (effects.count > 0)
    {
        [self.effectsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:MIN(row, (NSInteger)effects.count - 1)] byExtendingSelection:NO];
    }
    [self effectSelectionChanged];
}

- (void)moveEffectBy:(NSInteger)delta
{
    NSInteger row = self.effectsTable.selectedRow;
    NSInteger target = row + delta;
    if (row < 0 || target < 0 || target >= (NSInteger)effects.count)
    {
        return;
    }
    [effects exchangeObjectAtIndex:row withObjectAtIndex:target];
    [self fixInputReferences];
    [self.effectsTable reloadData];
    [self.effectsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:target] byExtendingSelection:NO];
    [self effectSelectionChanged];
}

- (void)moveEffectUp:(id)sender { [self moveEffectBy:-1]; }
- (void)moveEffectDown:(id)sender { [self moveEffectBy:1]; }

// an input may only use the result of an effect that comes earlier; anything else falls back to the previous effect
- (void)fixInputReferences
{
    for (NSUInteger index = 0; index < effects.count; index++)
    {
        for (NSString * key in @[@"in", @"in2"])
        {
            NSString * spec = effects[index][key];
            if ([spec hasPrefix:@"uid:"] && [self indexOfEarlierEffectWithSpec:spec before:index] < 0)
            {
                effects[index][key] = @"prev";
            }
        }
    }
}

- (NSInteger)indexOfEarlierEffectWithSpec:(NSString *)spec before:(NSUInteger)limit
{
    for (NSUInteger index = 0; index < limit; index++)
    {
        if ([[NSString stringWithFormat:@"uid:%@", effects[index][@"uid"]] isEqualToString:spec])
        {
            return (NSInteger)index;
        }
    }
    return -1;
}

#pragma mark - table of effects

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return (NSInteger)effects.count;
}

// drag and drop to reorder the effects
- (id<NSPasteboardWriting>)tableView:(NSTableView *)tableView pasteboardWriterForRow:(NSInteger)row
{
    NSPasteboardItem * item = [[NSPasteboardItem alloc] init];
    [item setString:[NSString stringWithFormat:@"%ld", (long)row] forType:kEffectRowPasteboardType];
    return item;
}

- (NSDragOperation)tableView:(NSTableView *)tableView validateDrop:(id<NSDraggingInfo>)info proposedRow:(NSInteger)row proposedDropOperation:(NSTableViewDropOperation)dropOperation
{
    if (info.draggingSource != tableView)
    {
        return NSDragOperationNone;
    }
    if (dropOperation == NSTableViewDropOn)
    {
        [tableView setDropRow:row dropOperation:NSTableViewDropAbove];
    }
    return NSDragOperationMove;
}

- (BOOL)tableView:(NSTableView *)tableView acceptDrop:(id<NSDraggingInfo>)info row:(NSInteger)row dropOperation:(NSTableViewDropOperation)dropOperation
{
    NSString * rowString = [info.draggingPasteboard.pasteboardItems.firstObject stringForType:kEffectRowPasteboardType];
    if (rowString == nil)
    {
        return NO;
    }
    NSInteger from = rowString.integerValue;
    if (from < 0 || from >= (NSInteger)effects.count)
    {
        return NO;
    }
    NSInteger to = row;
    if (from < to)
    {
        to--;
    }
    if (to < 0) { to = 0; }
    if (to >= (NSInteger)effects.count) { to = (NSInteger)effects.count - 1; }
    if (to == from)
    {
        return NO;
    }
    NSMutableDictionary * moved = effects[from];
    [effects removeObjectAtIndex:from];
    [effects insertObject:moved atIndex:to];
    [self fixInputReferences];
    [self.effectsTable reloadData];
    [self.effectsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:to] byExtendingSelection:NO];
    [self effectSelectionChanged];
    return YES;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSDictionary * definition = DefinitionForType(effects[row][@"type"]);
    NSTextField * field = [NSTextField labelWithString:[NSString stringWithFormat:@"%ld.  %@", (long)row + 1, definition[@"title"]]];
    field.lineBreakMode = NSLineBreakByTruncatingTail;
    return field;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
    [self effectSelectionChanged];
}

- (void)effectSelectionChanged
{
    NSInteger row = self.effectsTable.selectedRow;
    self.removeButton.enabled = (row >= 0);
    self.upButton.enabled = (row > 0);
    self.downButton.enabled = (row >= 0 && row < (NSInteger)effects.count - 1);
    [self rebuildSettings];
    [self updatePreview];
}

#pragma mark - settings of the selected effect

- (NSArray<NSMenuItem *> *)inputItemsForEffectAtIndex:(NSInteger)index
{
    NSMutableArray * items = [NSMutableArray array];
    NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:(index == 0 ? @"The graphic (first effect)" : @"The previous effect") action:nil keyEquivalent:@""];
    item.representedObject = @"prev";
    [items addObject:item];
    item = [[NSMenuItem alloc] initWithTitle:@"The graphic" action:nil keyEquivalent:@""];
    item.representedObject = @"SourceGraphic";
    [items addObject:item];
    item = [[NSMenuItem alloc] initWithTitle:@"The graphic's shape only (alpha)" action:nil keyEquivalent:@""];
    item.representedObject = @"SourceAlpha";
    [items addObject:item];
    for (NSInteger earlier = 0; earlier < index; earlier++)
    {
        NSDictionary * definition = DefinitionForType(effects[earlier][@"type"]);
        item = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"Effect %ld: %@", (long)earlier + 1, definition[@"title"]]
                action:nil keyEquivalent:@""];
        item.representedObject = [NSString stringWithFormat:@"uid:%@", effects[earlier][@"uid"]];
        [items addObject:item];
    }
    return items;
}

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

- (void)rebuildSettings
{
    for (NSDictionary * controls in paramControls.allValues)
    {
        NSColorWell * well = controls[@"well"];
        [well deactivate];
    }
    for (NSDictionary * controls in animControls.allValues)
    {
        NSColorWell * well = controls[@"well"];
        [well deactivate];
    }
    [paramControls removeAllObjects];
    [animControls removeAllObjects];
    [self.settingsStack removeFromSuperview];
    self.settingsStack = nil;

    NSInteger row = self.effectsTable.selectedRow;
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

    if (row < 0 || row >= (NSInteger)effects.count)
    {
        NSTextField * hint = [self label:@"Choose an effect in the list, or add one with Add Effect." bold:NO];
        hint.textColor = NSColor.secondaryLabelColor;
        [stack addArrangedSubview:hint];
        [self sizeSettingsContainer];
        return;
    }

    NSMutableDictionary * effect = effects[row];
    NSDictionary * definition = DefinitionForType(effect[@"type"]);

    // inputs
    NSArray * inputLabels = definition[@"inputs"];
    for (NSUInteger i = 0; i < inputLabels.count && i < 2; i++)
    {
        NSPopUpButton * popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        popup.controlSize = NSControlSizeSmall;
        popup.font = [NSFont systemFontOfSize:11];
        for (NSMenuItem * item in [self inputItemsForEffectAtIndex:row])
        {
            [popup.menu addItem:item];
        }
        NSString * key = (i == 0) ? @"in" : @"in2";
        NSString * current = effect[key];
        for (NSMenuItem * item in popup.itemArray)
        {
            if ([item.representedObject isEqualToString:current])
            {
                [popup selectItem:item];
            }
        }
        popup.identifier = key;
        popup.target = self;
        popup.action = @selector(inputChanged:);
        [popup.widthAnchor constraintGreaterThanOrEqualToConstant:150].active = YES;
        [stack addArrangedSubview:[self rowWithLabel:[NSString stringWithFormat:@"%@ from", inputLabels[i]] control:popup]];
    }

    NSDictionary * values = effect[@"params"];
    for (NSDictionary * param in definition[@"params"])
    {
        if (param[@"whenKey"] != nil && ![param[@"whenValues"] containsObject:values[param[@"whenKey"]]])
        {
            continue;
        }
        NSString * key = param[@"key"];
        NSString * kind = param[@"kind"];
        if ([kind isEqualToString:@"slider"])
        {
            double step = [param[@"step"] doubleValue];
            NSSlider * slider = [NSSlider sliderWithValue:[values[key] doubleValue] minValue:[param[@"min"] doubleValue]
                    maxValue:[param[@"max"] doubleValue] target:self action:@selector(sliderChanged:)];
            slider.controlSize = NSControlSizeSmall;
            slider.identifier = key;
            [slider.widthAnchor constraintGreaterThanOrEqualToConstant:90].active = YES;
            NSTextField * field = [[NSTextField alloc] initWithFrame:NSZeroRect];
            field.controlSize = NSControlSizeSmall;
            field.font = [NSFont systemFontOfSize:11];
            field.alignment = NSTextAlignmentRight;
            field.identifier = key;
            field.stringValue = Num([values[key] doubleValue]);
            field.target = self;
            field.action = @selector(fieldChanged:);
            [field.widthAnchor constraintEqualToConstant:58].active = YES;
            NSStackView * pair = [NSStackView stackViewWithViews:@[slider, field]];
            pair.spacing = 6;
            pair.alignment = NSLayoutAttributeCenterY;
            paramControls[key] = @{@"slider": slider, @"field": field, @"step": @(step)};
            [stack addArrangedSubview:[self rowWithLabel:param[@"label"] control:pair]];
        }
        else if ([kind isEqualToString:@"popup"])
        {
            NSPopUpButton * popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
            popup.controlSize = NSControlSizeSmall;
            popup.font = [NSFont systemFontOfSize:11];
            [popup addItemsWithTitles:param[@"options"]];
            [popup selectItemWithTitle:values[key]];
            popup.identifier = key;
            popup.target = self;
            popup.action = @selector(popupChanged:);
            [stack addArrangedSubview:[self rowWithLabel:param[@"label"] control:popup]];
        }
        else if ([kind isEqualToString:@"color"])
        {
            NSColorWell * well = [[NSColorWell alloc] initWithFrame:NSMakeRect(0, 0, 40, 22)];
            if (@available(macOS 13.0, *))
            {
                well.colorWellStyle = NSColorWellStyleMinimal;
            }
            well.color = ColorForHex(values[key]) ?: NSColor.blackColor;
            well.identifier = key;
            well.target = self;
            well.action = @selector(colorWellChanged:);
            [well.widthAnchor constraintEqualToConstant:40].active = YES;
            [well.heightAnchor constraintEqualToConstant:22].active = YES;
            NSTextField * field = [[NSTextField alloc] initWithFrame:NSZeroRect];
            field.controlSize = NSControlSizeSmall;
            field.font = [NSFont systemFontOfSize:11];
            field.identifier = key;
            field.stringValue = values[key];
            field.target = self;
            field.action = @selector(hexFieldChanged:);
            [field.widthAnchor constraintEqualToConstant:80].active = YES;
            NSStackView * pair = [NSStackView stackViewWithViews:@[well, field]];
            pair.spacing = 6;
            pair.alignment = NSLayoutAttributeCenterY;
            paramControls[key] = @{@"well": well, @"field": field};
            [stack addArrangedSubview:[self rowWithLabel:param[@"label"] control:pair]];
        }
    }
    if (definition[@"params"] == nil || [definition[@"params"] count] == 0)
    {
        NSTextField * note = [self label:@"This effect has no settings of its own; choose its inputs above." bold:NO];
        note.font = [NSFont systemFontOfSize:11];
        note.textColor = NSColor.secondaryLabelColor;
        [stack addArrangedSubview:note];
    }
    [self addAnimationSectionToStack:stack effect:effect definition:definition];
    [self sizeSettingsContainer];
}

- (void)sizeSettingsContainer
{
    [self.settingsContainer layoutSubtreeIfNeeded];
    CGFloat height = self.settingsStack.fittingSize.height + 20;
    NSRect frame = self.settingsContainer.frame;
    frame.size.width = self.settingsScrollView.contentSize.width;
    frame.size.height = MAX(height, self.settingsScrollView.contentSize.height);
    self.settingsContainer.frame = frame;
}

- (NSMutableDictionary *)selectedEffect
{
    NSInteger row = self.effectsTable.selectedRow;
    return (row >= 0 && row < (NSInteger)effects.count) ? effects[row] : nil;
}

- (void)inputChanged:(NSPopUpButton *)sender
{
    NSMutableDictionary * effect = [self selectedEffect];
    if (effect != nil && sender.selectedItem.representedObject != nil)
    {
        effect[sender.identifier] = sender.selectedItem.representedObject;
        [self updatePreview];
    }
}

- (void)setParam:(NSString *)key toNumber:(double)value
{
    NSMutableDictionary * effect = [self selectedEffect];
    if (effect == nil)
    {
        return;
    }
    NSDictionary * controls = paramControls[key];
    double step = [controls[@"step"] doubleValue];
    NSSlider * slider = controls[@"slider"];
    if (step > 0)
    {
        value = round(value / step) * step;
    }
    value = MAX(slider.minValue, MIN(slider.maxValue, value));
    effect[@"params"][key] = @(value);
    slider.doubleValue = value;
    ((NSTextField *)controls[@"field"]).stringValue = Num(value);
    [self updatePreview];
}

- (void)sliderChanged:(NSSlider *)sender
{
    [self setParam:sender.identifier toNumber:sender.doubleValue];
}

- (void)fieldChanged:(NSTextField *)sender
{
    [self setParam:sender.identifier toNumber:sender.doubleValue];
}

- (void)popupChanged:(NSPopUpButton *)sender
{
    NSMutableDictionary * effect = [self selectedEffect];
    if (effect == nil)
    {
        return;
    }
    effect[@"params"][sender.identifier] = sender.titleOfSelectedItem;
    [self rebuildSettings];     // some settings only show for some choices
    [self updatePreview];
}

- (void)colorWellChanged:(NSColorWell *)sender
{
    NSMutableDictionary * effect = [self selectedEffect];
    if (effect == nil)
    {
        return;
    }
    NSString * hex = HexForColor(sender.color);
    effect[@"params"][sender.identifier] = hex;
    ((NSTextField *)paramControls[sender.identifier][@"field"]).stringValue = hex;
    [self updatePreview];
}

- (void)hexFieldChanged:(NSTextField *)sender
{
    NSMutableDictionary * effect = [self selectedEffect];
    NSColor * color = ColorForHex(sender.stringValue);
    if (effect == nil || color == nil)
    {
        NSBeep();
        sender.stringValue = effect[@"params"][sender.identifier] ?: @"#000000";
        return;
    }
    NSString * hex = HexForColor(color);
    effect[@"params"][sender.identifier] = hex;
    sender.stringValue = hex;
    ((NSColorWell *)paramControls[sender.identifier][@"well"]).color = color;
    [self updatePreview];
}

- (void)marginChanged:(id)sender
{
    self.marginLabel.stringValue = [NSString stringWithFormat:@"%.0f%%", self.marginSlider.doubleValue];
    [self updatePreview];
}


#pragma mark - animation of an effect

// Each animated setting moves from its normal value to the "to" value. The animation elements are found by writing the
// effect twice, once with every setting at its start and once with the animated ones at their end, then adding an
// animate element wherever an attribute differs. That covers attributes on child elements too, such as the lights.
static void AddAnimateElements(NSXMLElement * fromElement, NSXMLElement * toElement, NSDictionary * timing)
{
    NSMutableArray * fromKids = [NSMutableArray array];
    for (NSXMLNode * child in fromElement.children)
    {
        if ([child isKindOfClass:[NSXMLElement class]]) { [fromKids addObject:child]; }
    }
    NSMutableArray * toKids = [NSMutableArray array];
    for (NSXMLNode * child in toElement.children)
    {
        if ([child isKindOfClass:[NSXMLElement class]]) { [toKids addObject:child]; }
    }

    BOOL reverse = [timing[@"reverse"] boolValue];
    BOOL smooth = [timing[@"smooth"] boolValue];
    BOOL forever = [timing[@"forever"] boolValue];
    for (NSXMLNode * attribute in [fromElement.attributes copy])
    {
        NSString * toValue = [toElement attributeForName:attribute.name].stringValue;
        if (toValue == nil || [toValue isEqualToString:attribute.stringValue])
        {
            continue;
        }
        NSXMLElement * animate = [NSXMLElement elementWithName:@"animate"];
        [animate addAttribute:[NSXMLNode attributeWithName:@"attributeName" stringValue:attribute.name]];
        NSString * values = reverse ? [NSString stringWithFormat:@"%@;%@;%@", attribute.stringValue, toValue, attribute.stringValue] :
                [NSString stringWithFormat:@"%@;%@", attribute.stringValue, toValue];
        [animate addAttribute:[NSXMLNode attributeWithName:@"values" stringValue:values]];
        if (smooth)
        {
            [animate addAttribute:[NSXMLNode attributeWithName:@"calcMode" stringValue:@"spline"]];
            [animate addAttribute:[NSXMLNode attributeWithName:@"keySplines"
                    stringValue:reverse ? @"0.42 0 0.58 1;0.42 0 0.58 1" : @"0.42 0 0.58 1"]];
        }
        [animate addAttribute:[NSXMLNode attributeWithName:@"begin" stringValue:[NSString stringWithFormat:@"%@s", Num([timing[@"delay"] doubleValue])]]];
        [animate addAttribute:[NSXMLNode attributeWithName:@"dur" stringValue:[NSString stringWithFormat:@"%@s", Num([timing[@"dur"] doubleValue])]]];
        if (forever)
        {
            [animate addAttribute:[NSXMLNode attributeWithName:@"repeatCount" stringValue:@"indefinite"]];
        }
        else
        {
            [animate addAttribute:[NSXMLNode attributeWithName:@"fill" stringValue:@"freeze"]];
        }
        [fromElement addChild:animate];
    }
    for (NSUInteger i = 0; i < fromKids.count && i < toKids.count; i++)
    {
        AddAnimateElements(fromKids[i], toKids[i], timing);
    }
}

- (NSMutableDictionary *)animationOfEffect:(NSMutableDictionary *)effect create:(BOOL)create
{
    NSMutableDictionary * animation = effect[@"anim"];
    if (animation == nil && create)
    {
        animation = [@{@"to": [NSMutableDictionary dictionary], @"dur": @2, @"delay": @0, @"forever": @YES,
                @"reverse": @YES, @"smooth": @YES} mutableCopy];
        effect[@"anim"] = animation;
    }
    return animation;
}

// the settings that can be animated: numbers (sliders) and colors
- (NSDictionary *)animatableDefinitionForEffect:(NSDictionary *)effect key:(NSString *)key
{
    for (NSDictionary * param in DefinitionForType(effect[@"type"])[@"params"])
    {
        if ([param[@"key"] isEqualToString:key] && ![param[@"kind"] isEqualToString:@"popup"])
        {
            return param;
        }
    }
    return nil;
}

- (NSString *)animatedMarkupForEffectAtIndex:(NSUInteger)index
{
    NSMutableDictionary * effect = effects[index];
    NSDictionary * animation = effect[@"anim"];
    NSMutableDictionary * toParams = [effect[@"params"] mutableCopy];
    BOOL any = NO;
    for (NSString * key in animation[@"to"])
    {
        if ([self animatableDefinitionForEffect:effect key:key] != nil)
        {
            toParams[key] = animation[@"to"][key];
            any = YES;
        }
    }
    NSString * plain = [self plainMarkupForEffectAtIndex:index params:nil];
    if (!any)
    {
        return plain;
    }
    NSString * ending = [self plainMarkupForEffectAtIndex:index params:toParams];
    NSXMLElement * fromElement = [[NSXMLElement alloc] initWithXMLString:plain error:NULL];
    NSXMLElement * toElement = [[NSXMLElement alloc] initWithXMLString:ending error:NULL];
    if (fromElement == nil || toElement == nil)
    {
        return plain;
    }
    AddAnimateElements(fromElement, toElement, animation);
    return [fromElement XMLStringWithOptions:NSXMLNodePrettyPrint];
}

- (BOOL)filterHasAnimation
{
    for (NSDictionary * effect in effects)
    {
        if ([effect[@"anim"][@"to"] count] > 0)
        {
            return YES;
        }
    }
    return NO;
}

- (void)setPreviewPaused:(BOOL)paused
{
    animationPaused = paused;
    self.pauseButton.image = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:!paused];
}

- (void)pauseAnimationToggled:(id)sender
{
    [self setPreviewPaused:!animationPaused];
    [self runPreviewScript:@"pauseAnim" payload:@{@"p": @(animationPaused)}];
}

- (void)goToStart:(id)sender
{
    [self runPreviewScript:@"goStart" payload:@{}];
}

- (void)stepByFrames:(NSInteger)frames
{
    NSInteger rate = self.documentWindowController.animationFramesPerSecond;
    [self setPreviewPaused:YES];
    [self runPreviewScript:@"stepAnim" payload:@{@"dt": @((double)frames / (rate > 0 ? rate : 30))}];
}

- (void)previousFrame:(id)sender
{
    [self stepByFrames:-1];
}

- (void)nextFrame:(id)sender
{
    [self stepByFrames:1];
}

// the "to" values and timing, under the ordinary settings of the selected effect
- (void)addAnimationSectionToStack:(NSStackView *)stack effect:(NSMutableDictionary *)effect definition:(NSDictionary *)definition
{
    NSMutableArray * animatableParams = [NSMutableArray array];
    for (NSDictionary * param in definition[@"params"])
    {
        if ([param[@"kind"] isEqualToString:@"popup"])
        {
            continue;
        }
        if (param[@"whenKey"] != nil && ![param[@"whenValues"] containsObject:effect[@"params"][param[@"whenKey"]]])
        {
            continue;
        }
        [animatableParams addObject:param];
    }
    if (animatableParams.count == 0)
    {
        return;
    }
    NSMutableDictionary * animation = [self animationOfEffect:effect create:NO];
    NSDictionary * toValues = animation[@"to"];

    NSBox * rule = [[NSBox alloc] initWithFrame:NSMakeRect(0, 0, 100, 1)];
    rule.boxType = NSBoxSeparator;
    [stack addArrangedSubview:rule];
    [rule.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    [stack addArrangedSubview:[self label:@"Animation" bold:YES]];
    NSTextField * note = [self label:@"Tick a setting to make it move from its value above to the value here." bold:NO];
    note.font = [NSFont systemFontOfSize:11];
    note.textColor = NSColor.secondaryLabelColor;
    note.lineBreakMode = NSLineBreakByWordWrapping;
    note.preferredMaxLayoutWidth = 290;
    [stack addArrangedSubview:note];

    for (NSDictionary * param in animatableParams)
    {
        NSString * key = param[@"key"];
        BOOL on = (toValues[key] != nil);
        NSButton * check = [NSButton checkboxWithTitle:@"" target:self action:@selector(animToggled:)];
        check.identifier = key;
        check.state = on ? NSControlStateValueOn : NSControlStateValueOff;
        check.controlSize = NSControlSizeSmall;
        if ([param[@"kind"] isEqualToString:@"color"])
        {
            NSString * hex = on ? toValues[key] : effect[@"params"][key];
            NSColorWell * well = [[NSColorWell alloc] initWithFrame:NSMakeRect(0, 0, 40, 22)];
            if (@available(macOS 13.0, *))
            {
                well.colorWellStyle = NSColorWellStyleMinimal;
            }
            well.color = ColorForHex(hex) ?: NSColor.blackColor;
            well.identifier = key;
            well.enabled = on;
            well.target = self;
            well.action = @selector(animToChanged:);
            [well.widthAnchor constraintEqualToConstant:40].active = YES;
            [well.heightAnchor constraintEqualToConstant:22].active = YES;
            NSTextField * field = [[NSTextField alloc] initWithFrame:NSZeroRect];
            field.controlSize = NSControlSizeSmall;
            field.font = [NSFont systemFontOfSize:11];
            field.identifier = key;
            field.stringValue = hex;
            field.enabled = on;
            field.target = self;
            field.action = @selector(animToChanged:);
            [field.widthAnchor constraintEqualToConstant:80].active = YES;
            NSStackView * colorPair = [NSStackView stackViewWithViews:@[check, well, field]];
            colorPair.spacing = 4;
            colorPair.alignment = NSLayoutAttributeCenterY;
            animControls[key] = @{@"check": check, @"well": well, @"field": field};
            [stack addArrangedSubview:[self rowWithLabel:param[@"label"] control:colorPair]];
            continue;
        }
        NSSlider * slider = [NSSlider sliderWithValue:on ? [toValues[key] doubleValue] : [effect[@"params"][key] doubleValue]
                minValue:[param[@"min"] doubleValue] maxValue:[param[@"max"] doubleValue] target:self action:@selector(animToChanged:)];
        slider.controlSize = NSControlSizeSmall;
        slider.identifier = key;
        slider.enabled = on;
        [slider.widthAnchor constraintGreaterThanOrEqualToConstant:80].active = YES;
        NSTextField * field = [[NSTextField alloc] initWithFrame:NSZeroRect];
        field.controlSize = NSControlSizeSmall;
        field.font = [NSFont systemFontOfSize:11];
        field.alignment = NSTextAlignmentRight;
        field.identifier = key;
        field.stringValue = Num(on ? [toValues[key] doubleValue] : [effect[@"params"][key] doubleValue]);
        field.enabled = on;
        field.target = self;
        field.action = @selector(animToChanged:);
        [field.widthAnchor constraintEqualToConstant:52].active = YES;
        NSStackView * pair = [NSStackView stackViewWithViews:@[check, slider, field]];
        pair.spacing = 4;
        pair.alignment = NSLayoutAttributeCenterY;
        animControls[key] = @{@"check": check, @"slider": slider, @"field": field};
        [stack addArrangedSubview:[self rowWithLabel:param[@"label"] control:pair]];
    }

    NSDictionary * values = animation ?: @{@"dur": @2, @"delay": @0, @"forever": @YES, @"reverse": @YES, @"smooth": @YES};
    NSArray * timingFields = @[@[@"dur", @"Duration (seconds)"], @[@"delay", @"Delay (seconds)"]];
    for (NSArray * item in timingFields)
    {
        NSTextField * field = [[NSTextField alloc] initWithFrame:NSZeroRect];
        field.controlSize = NSControlSizeSmall;
        field.font = [NSFont systemFontOfSize:11];
        field.alignment = NSTextAlignmentRight;
        field.identifier = item[0];
        field.stringValue = Num([values[item[0]] doubleValue]);
        field.target = self;
        field.action = @selector(animTimingChanged:);
        [field.widthAnchor constraintEqualToConstant:60].active = YES;
        [stack addArrangedSubview:[self rowWithLabel:item[1] control:field]];
    }
    NSPopUpButton * repeat = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    repeat.controlSize = NSControlSizeSmall;
    repeat.font = [NSFont systemFontOfSize:11];
    [repeat addItemsWithTitles:@[@"Forever", @"Once, then stay"]];
    [repeat selectItemAtIndex:[values[@"forever"] boolValue] ? 0 : 1];
    repeat.identifier = @"repeat";
    repeat.target = self;
    repeat.action = @selector(animTimingChanged:);
    [stack addArrangedSubview:[self rowWithLabel:@"Repeat" control:repeat]];
    NSPopUpButton * easing = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    easing.controlSize = NSControlSizeSmall;
    easing.font = [NSFont systemFontOfSize:11];
    [easing addItemsWithTitles:@[@"Start and end slowly", @"Steady (linear)"]];
    [easing selectItemAtIndex:[values[@"smooth"] boolValue] ? 0 : 1];
    easing.identifier = @"easing";
    easing.target = self;
    easing.action = @selector(animTimingChanged:);
    [stack addArrangedSubview:[self rowWithLabel:@"Easing" control:easing]];
    NSButton * reverse = [NSButton checkboxWithTitle:@"Go back and forth (return to the start)" target:self action:@selector(animTimingChanged:)];
    reverse.controlSize = NSControlSizeSmall;
    reverse.font = [NSFont systemFontOfSize:11];
    reverse.identifier = @"reverse";
    reverse.state = [values[@"reverse"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    [stack addArrangedSubview:reverse];
}

- (void)animToggled:(NSButton *)sender
{
    NSMutableDictionary * effect = [self selectedEffect];
    if (effect == nil)
    {
        return;
    }
    NSString * key = sender.identifier;
    NSMutableDictionary * animation = [self animationOfEffect:effect create:YES];
    NSMutableDictionary * toValues = animation[@"to"];
    NSDictionary * controls = animControls[key];
    BOOL on = (sender.state == NSControlStateValueOn);
    NSDictionary * param = [self animatableDefinitionForEffect:effect key:key];
    if ([param[@"kind"] isEqualToString:@"color"])
    {
        if (on)
        {
            // start with a color that is easy to tell apart from the normal one
            NSColor * from = ColorForHex(effect[@"params"][key]) ?: NSColor.blackColor;
            double luminance = 0.299 * from.redComponent + 0.587 * from.greenComponent + 0.114 * from.blueComponent;
            NSString * target = (luminance < 0.5) ? @"#ff9900" : @"#3366ff";
            toValues[key] = target;
            ((NSColorWell *)controls[@"well"]).color = ColorForHex(target);
            ((NSTextField *)controls[@"field"]).stringValue = target;
        }
        else
        {
            [toValues removeObjectForKey:key];
            [(NSColorWell *)controls[@"well"] deactivate];
        }
        ((NSColorWell *)controls[@"well"]).enabled = on;
        ((NSTextField *)controls[@"field"]).enabled = on;
        [self updatePreview];
        return;
    }
    if (on)
    {
        double minimum = [param[@"min"] doubleValue], maximum = [param[@"max"] doubleValue];
        double value = [effect[@"params"][key] doubleValue];
        double target = value + 0.25 * (maximum - minimum);
        if (target > maximum)
        {
            target = value - 0.25 * (maximum - minimum);
        }
        double step = [param[@"step"] doubleValue];
        if (step > 0) { target = round(target / step) * step; }
        target = MAX(minimum, MIN(maximum, target));
        toValues[key] = @(target);
        ((NSSlider *)controls[@"slider"]).doubleValue = target;
        ((NSTextField *)controls[@"field"]).stringValue = Num(target);
    }
    else
    {
        [toValues removeObjectForKey:key];
    }
    ((NSSlider *)controls[@"slider"]).enabled = on;
    ((NSTextField *)controls[@"field"]).enabled = on;
    [self updatePreview];
}

- (void)animToChanged:(id)sender
{
    NSMutableDictionary * effect = [self selectedEffect];
    NSString * key = [(NSControl *)sender identifier];
    NSDictionary * param = [self animatableDefinitionForEffect:effect key:key];
    NSMutableDictionary * animation = [self animationOfEffect:effect create:NO];
    if (effect == nil || param == nil || animation[@"to"][key] == nil)
    {
        return;
    }
    if ([param[@"kind"] isEqualToString:@"color"])
    {
        NSDictionary * controls = animControls[key];
        NSColorWell * well = controls[@"well"];
        NSColor * color = (sender == well) ? well.color : ColorForHex([(NSControl *)sender stringValue]);
        if (color == nil)
        {
            NSBeep();
            ((NSTextField *)controls[@"field"]).stringValue = animation[@"to"][key];
            return;
        }
        NSString * hex = HexForColor(color);
        animation[@"to"][key] = hex;
        ((NSTextField *)controls[@"field"]).stringValue = hex;
        if (sender != well)
        {
            well.color = color;
        }
        [self updatePreview];
        return;
    }
    double value = [(NSControl *)sender doubleValue];
    double step = [param[@"step"] doubleValue];
    if (step > 0) { value = round(value / step) * step; }
    value = MAX([param[@"min"] doubleValue], MIN([param[@"max"] doubleValue], value));
    animation[@"to"][key] = @(value);
    NSDictionary * controls = animControls[key];
    ((NSSlider *)controls[@"slider"]).doubleValue = value;
    ((NSTextField *)controls[@"field"]).stringValue = Num(value);
    [self updatePreview];
}

- (void)animTimingChanged:(id)sender
{
    NSMutableDictionary * effect = [self selectedEffect];
    if (effect == nil)
    {
        return;
    }
    NSMutableDictionary * animation = [self animationOfEffect:effect create:YES];
    NSString * name = [(NSControl *)sender identifier];
    if ([name isEqualToString:@"dur"])
    {
        double value = [(NSControl *)sender doubleValue];
        value = MAX(0.05, value);
        animation[@"dur"] = @(value);
        ((NSTextField *)sender).stringValue = Num(value);
    }
    else if ([name isEqualToString:@"delay"])
    {
        double value = MAX(0, [(NSControl *)sender doubleValue]);
        animation[@"delay"] = @(value);
        ((NSTextField *)sender).stringValue = Num(value);
    }
    else if ([name isEqualToString:@"repeat"])
    {
        animation[@"forever"] = @(((NSPopUpButton *)sender).indexOfSelectedItem == 0);
    }
    else if ([name isEqualToString:@"easing"])
    {
        animation[@"smooth"] = @(((NSPopUpButton *)sender).indexOfSelectedItem == 0);
    }
    else if ([name isEqualToString:@"reverse"])
    {
        animation[@"reverse"] = @(((NSButton *)sender).state == NSControlStateValueOn);
    }
    [self updatePreview];
}

#pragma mark - writing the filter

- (NSString *)inputReference:(NSString *)spec forEffectAtIndex:(NSUInteger)index
{
    if ([spec isEqualToString:@"SourceGraphic"] || [spec isEqualToString:@"SourceAlpha"])
    {
        return spec;
    }
    if ([spec hasPrefix:@"uid:"])
    {
        NSInteger earlier = [self indexOfEarlierEffectWithSpec:spec before:index];
        if (earlier >= 0)
        {
            return [NSString stringWithFormat:@"fx%@", effects[earlier][@"uid"]];
        }
    }
    return (index == 0) ? @"SourceGraphic" : [NSString stringWithFormat:@"fx%@", effects[index - 1][@"uid"]];
}

- (NSString *)markupForEffectAtIndex:(NSUInteger)index
{
    return [self animatedMarkupForEffectAtIndex:index];
}

- (NSString *)plainMarkupForEffectAtIndex:(NSUInteger)index params:(NSDictionary *)overrideParams
{
    NSDictionary * effect = effects[index];
    NSString * type = effect[@"type"];
    NSDictionary * p = overrideParams ?: effect[@"params"];
    NSString * in1 = [self inputReference:effect[@"in"] forEffectAtIndex:index];
    NSString * in2 = [self inputReference:effect[@"in2"] forEffectAtIndex:index];
    NSString * result = [NSString stringWithFormat:@"fx%@", effect[@"uid"]];

    if ([type isEqualToString:@"blur"])
    {
        double x = [p[@"stdX"] doubleValue], y = [p[@"stdY"] doubleValue];
        NSString * deviation = (fabs(x - y) < 0.0001) ? Num(x) : [NSString stringWithFormat:@"%@ %@", Num(x), Num(y)];
        return [NSString stringWithFormat:@"<feGaussianBlur in=\"%@\" stdDeviation=\"%@\" result=\"%@\"/>", in1, deviation, result];
    }
    if ([type isEqualToString:@"offset"])
    {
        return [NSString stringWithFormat:@"<feOffset in=\"%@\" dx=\"%@\" dy=\"%@\" result=\"%@\"/>",
                in1, Num([p[@"dx"] doubleValue]), Num([p[@"dy"] doubleValue]), result];
    }
    if ([type isEqualToString:@"dropshadow"])
    {
        return [NSString stringWithFormat:@"<feDropShadow in=\"%@\" dx=\"%@\" dy=\"%@\" stdDeviation=\"%@\" flood-color=\"%@\" flood-opacity=\"%@\" result=\"%@\"/>",
                in1, Num([p[@"dx"] doubleValue]), Num([p[@"dy"] doubleValue]), Num([p[@"blur"] doubleValue]),
                p[@"color"], Num([p[@"opacity"] doubleValue]), result];
    }
    if ([type isEqualToString:@"flood"])
    {
        return [NSString stringWithFormat:@"<feFlood flood-color=\"%@\" flood-opacity=\"%@\" result=\"%@\"/>",
                p[@"color"], Num([p[@"opacity"] doubleValue]), result];
    }
    if ([type isEqualToString:@"colormatrix"])
    {
        NSString * mode = p[@"mode"];
        NSString * attributes;
        if ([mode isEqualToString:@"saturate"])
        {
            attributes = [NSString stringWithFormat:@"type=\"saturate\" values=\"%@\"", Num([p[@"saturate"] doubleValue])];
        }
        else if ([mode isEqualToString:@"hueRotate"])
        {
            attributes = [NSString stringWithFormat:@"type=\"hueRotate\" values=\"%@\"", Num([p[@"hue"] doubleValue])];
        }
        else if ([mode isEqualToString:@"luminanceToAlpha"])
        {
            attributes = @"type=\"luminanceToAlpha\"";
        }
        else if ([mode isEqualToString:@"sepia"])
        {
            attributes = @"type=\"matrix\" values=\"0.393 0.769 0.189 0 0  0.349 0.686 0.168 0 0  0.272 0.534 0.131 0 0  0 0 0 1 0\"";
        }
        else if ([mode isEqualToString:@"invert"])
        {
            attributes = @"type=\"matrix\" values=\"-1 0 0 0 1  0 -1 0 0 1  0 0 -1 0 1  0 0 0 1 0\"";
        }
        else if ([mode isEqualToString:@"brightness"])
        {
            NSString * b = Num([p[@"brightness"] doubleValue]);
            attributes = [NSString stringWithFormat:@"type=\"matrix\" values=\"%@ 0 0 0 0  0 %@ 0 0 0  0 0 %@ 0 0  0 0 0 1 0\"", b, b, b];
        }
        else
        {
            double c = [p[@"contrast"] doubleValue];
            NSString * cs = Num(c);
            NSString * o = Num(0.5 * (1.0 - c));
            attributes = [NSString stringWithFormat:@"type=\"matrix\" values=\"%@ 0 0 0 %@  0 %@ 0 0 %@  0 0 %@ 0 %@  0 0 0 1 0\"", cs, o, cs, o, cs, o];
        }
        return [NSString stringWithFormat:@"<feColorMatrix in=\"%@\" %@ result=\"%@\"/>", in1, attributes, result];
    }
    if ([type isEqualToString:@"transfer"])
    {
        double slope = [p[@"slope"] doubleValue], intercept = [p[@"intercept"] doubleValue];
        double alphaSlope = [p[@"alphaSlope"] doubleValue], alphaIntercept = [p[@"alphaIntercept"] doubleValue];
        NSMutableString * functions = [NSMutableString string];
        if (fabs(slope - 1) > 0.0001 || fabs(intercept) > 0.0001)
        {
            for (NSString * channel in @[@"R", @"G", @"B"])
            {
                [functions appendFormat:@"\n      <feFunc%@ type=\"linear\" slope=\"%@\" intercept=\"%@\"/>", channel, Num(slope), Num(intercept)];
            }
        }
        if (fabs(alphaSlope - 1) > 0.0001 || fabs(alphaIntercept) > 0.0001)
        {
            [functions appendFormat:@"\n      <feFuncA type=\"linear\" slope=\"%@\" intercept=\"%@\"/>", Num(alphaSlope), Num(alphaIntercept)];
        }
        if (functions.length == 0)
        {
            return [NSString stringWithFormat:@"<feComponentTransfer in=\"%@\" result=\"%@\"/>", in1, result];
        }
        return [NSString stringWithFormat:@"<feComponentTransfer in=\"%@\" result=\"%@\">%@\n    </feComponentTransfer>", in1, result, functions];
    }
    if ([type isEqualToString:@"blend"])
    {
        return [NSString stringWithFormat:@"<feBlend in=\"%@\" in2=\"%@\" mode=\"%@\" result=\"%@\"/>", in1, in2, p[@"mode"], result];
    }
    if ([type isEqualToString:@"composite"])
    {
        NSString * extra = @"";
        if ([p[@"operator"] isEqualToString:@"arithmetic"])
        {
            extra = [NSString stringWithFormat:@" k1=\"%@\" k2=\"%@\" k3=\"%@\" k4=\"%@\"",
                    Num([p[@"k1"] doubleValue]), Num([p[@"k2"] doubleValue]), Num([p[@"k3"] doubleValue]), Num([p[@"k4"] doubleValue])];
        }
        return [NSString stringWithFormat:@"<feComposite in=\"%@\" in2=\"%@\" operator=\"%@\"%@ result=\"%@\"/>",
                in1, in2, p[@"operator"], extra, result];
    }
    if ([type isEqualToString:@"merge"])
    {
        return [NSString stringWithFormat:@"<feMerge result=\"%@\">\n      <feMergeNode in=\"%@\"/>\n      <feMergeNode in=\"%@\"/>\n    </feMerge>", result, in1, in2];
    }
    if ([type isEqualToString:@"morphology"])
    {
        return [NSString stringWithFormat:@"<feMorphology in=\"%@\" operator=\"%@\" radius=\"%@\" result=\"%@\"/>",
                in1, p[@"operator"], Num([p[@"radius"] doubleValue]), result];
    }
    if ([type isEqualToString:@"turbulence"])
    {
        double fx = [p[@"freqX"] doubleValue], fy = [p[@"freqY"] doubleValue];
        NSString * frequency = (fabs(fx - fy) < 0.00001) ? Num(fx) : [NSString stringWithFormat:@"%@ %@", Num(fx), Num(fy)];
        return [NSString stringWithFormat:@"<feTurbulence type=\"%@\" baseFrequency=\"%@\" numOctaves=\"%@\" seed=\"%@\" result=\"%@\"/>",
                p[@"type"], frequency, Num([p[@"octaves"] doubleValue]), Num([p[@"seed"] doubleValue]), result];
    }
    if ([type isEqualToString:@"displace"])
    {
        return [NSString stringWithFormat:@"<feDisplacementMap in=\"%@\" in2=\"%@\" scale=\"%@\" xChannelSelector=\"%@\" yChannelSelector=\"%@\" result=\"%@\"/>",
                in1, in2, Num([p[@"scale"] doubleValue]), p[@"xChannel"], p[@"yChannel"], result];
    }
    if ([type isEqualToString:@"diffuse"])
    {
        return [NSString stringWithFormat:@"<feDiffuseLighting in=\"%@\" surfaceScale=\"%@\" diffuseConstant=\"%@\" lighting-color=\"%@\" result=\"%@\">\n      <feDistantLight azimuth=\"%@\" elevation=\"%@\"/>\n    </feDiffuseLighting>",
                in1, Num([p[@"surfaceScale"] doubleValue]), Num([p[@"constant"] doubleValue]), p[@"color"], result,
                Num([p[@"azimuth"] doubleValue]), Num([p[@"elevation"] doubleValue])];
    }
    if ([type isEqualToString:@"specular"])
    {
        return [NSString stringWithFormat:@"<feSpecularLighting in=\"%@\" surfaceScale=\"%@\" specularConstant=\"%@\" specularExponent=\"%@\" lighting-color=\"%@\" result=\"%@\">\n      <feDistantLight azimuth=\"%@\" elevation=\"%@\"/>\n    </feSpecularLighting>",
                in1, Num([p[@"surfaceScale"] doubleValue]), Num([p[@"constant"] doubleValue]), Num([p[@"exponent"] doubleValue]),
                p[@"color"], result, Num([p[@"azimuth"] doubleValue]), Num([p[@"elevation"] doubleValue])];
    }
    return @"";
}

- (NSString *)filterMarkupWithID:(NSString *)filterID
{
    double margin = self.marginSlider.doubleValue;
    NSMutableString * markup = [NSMutableString string];
    [markup appendFormat:@"<filter id=\"%@\" x=\"-%@%%\" y=\"-%@%%\" width=\"%@%%\" height=\"%@%%\"",
            filterID, Num(margin), Num(margin), Num(100 + 2 * margin), Num(100 + 2 * margin)];
    if (self.srgbCheckbox.state == NSControlStateValueOn)
    {
        [markup appendString:@" color-interpolation-filters=\"sRGB\""];
    }
    [markup appendString:@">"];
    for (NSUInteger index = 0; index < effects.count; index++)
    {
        [markup appendFormat:@"\n    %@", [self markupForEffectAtIndex:index]];
    }
    [markup appendString:@"\n  </filter>"];
    return markup;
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
    for (NSUInteger i = 0; i < manager.selectedElementsCount; i++)
    {
        NSXMLElement * element = [manager xmlElementAtIndex:i];
        if (element != nil && element != [self documentRoot])
        {
            [elements addObject:element];
        }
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

    if (!useSelection)
    {
        [self runPreviewScript:@"setArt" payload:@{@"viewBox": @"0 0 300 220", @"defs": @"", @"art": SampleArtwork}];
        return;
    }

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
    [self runPreviewScript:@"setArt" payload:@{@"viewBox": [self documentViewBox], @"defs": defs, @"art": art}];
}

- (void)previewSourceChanged:(id)sender
{
    [self updatePreviewArtwork];
    [self updatePreview];
}

- (void)updatePreview
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(sendFilterToPreview) object:nil];
    [self performSelector:@selector(sendFilterToPreview) withObject:nil afterDelay:0.03];
}

// the scrub slider runs from the start to the end of one pass through the longest animation
- (void)updateScrubRange
{
    double longest = 0;
    loopForever = NO;
    for (NSDictionary * effect in effects)
    {
        NSDictionary * animation = effect[@"anim"];
        if ([animation[@"to"] count] == 0)
        {
            continue;
        }
        double delay = [animation[@"delay"] doubleValue], duration = [animation[@"dur"] doubleValue];
        BOOL forever = [animation[@"forever"] boolValue];
        // of two that take equally long, the one that repeats decides
        if (delay + duration > longest || (delay + duration == longest && forever))
        {
            longest = delay + duration;
            loopDelay = delay;
            loopDuration = duration;
            loopForever = forever;
        }
    }
    self.scrubSlider.enabled = (longest > 0);
    self.scrubSlider.maxValue = (longest > 0) ? longest : 1;
    if (longest == 0)
    {
        self.scrubSlider.doubleValue = 0;
    }
}

- (void)scrubChanged:(NSSlider *)sender
{
    double seconds = sender.doubleValue;
    if (loopForever)
    {
        // the exact end is already the start of the next pass, so stop just before it to show the end
        seconds = MAX(0, MIN(seconds, sender.maxValue - 0.001));
    }
    [self setPreviewPaused:YES];
    [self runPreviewScript:@"seekAnim" payload:@{@"t": @(seconds)}];
}

// keeps the slider in step with the preview, except while the mouse is held down on something
- (void)showScrubTime:(double)seconds
{
    if (!self.scrubSlider.enabled || (NSEvent.pressedMouseButtons & 1) != 0)
    {
        return;
    }
    if (seconds > self.scrubSlider.maxValue && loopForever && loopDuration > 0)
    {
        seconds = loopDelay + fmod(seconds - loopDelay, loopDuration);
    }
    self.scrubSlider.doubleValue = seconds;
}

- (void)sendFilterToPreview
{
    [self updateScrubRange];
    if (effects.count == 0)
    {
        [self runPreviewScript:@"clearFilter" payload:@{}];
    }
    else
    {
        [self runPreviewScript:@"setFilter" payload:@{@"markup": [self filterMarkupWithID:PreviewFilterID], @"id": PreviewFilterID}];
    }
}

// go to start, previous frame, pause or play, next frame: the same controls as the main window's timeline
- (NSStackView *)makeTransportRow
{
    NSButton * startButton = [MacSVGDocumentWindowController transportButtonWithSymbol:@"backward.end.fill"
            toolTip:@"Go to the start of the animation" target:self action:@selector(goToStart:)];
    NSButton * previousButton = [MacSVGDocumentWindowController transportButtonWithSymbol:@"backward.frame.fill"
            toolTip:@"Previous frame" target:self action:@selector(previousFrame:)];
    self.pauseButton = [MacSVGDocumentWindowController transportButtonWithSymbol:@"pause.fill"
            toolTip:@"Pause or resume the animation" target:self action:@selector(pauseAnimationToggled:)];
    NSButton * nextButton = [MacSVGDocumentWindowController transportButtonWithSymbol:@"forward.frame.fill"
            toolTip:@"Next frame" target:self action:@selector(nextFrame:)];
    NSStackView * row = [NSStackView stackViewWithViews:@[startButton, previousButton, self.pauseButton, nextButton]];
    row.spacing = 1;
    return row;
}

- (NSTextField *)makeTimeLabel
{
    self.timeLabel = [[MacSVGTimeField alloc] initWithFrame:NSZeroRect];
    self.timeLabel.stringValue = @"0.00 s";
    self.timeLabel.controlSize = NSControlSizeSmall;
    self.timeLabel.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];
    self.timeLabel.toolTip = @"Current time of the preview, in seconds. Type a time and press Return to go there.";
    [self.timeLabel.widthAnchor constraintEqualToConstant:66].active = YES;
    __weak typeof(self) weakSelf = self;
    self.timeLabel.commitTime = ^(double seconds) {
        [weakSelf setPreviewPaused:YES];
        [weakSelf runPreviewScript:@"seekAnim" payload:@{@"t": @(seconds)}];
    };
    return self.timeLabel;
}

// like the main window's time display: the seconds are read from the web view while the window is showing
- (void)startTimeReadout
{
    [self.timeTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.timeTimer = [NSTimer timerWithTimeInterval:0.05 repeats:YES block:^(NSTimer * timer) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil)
        {
            [timer invalidate];
            return;
        }
        if (!strongSelf.window.visible)
        {
            return;
        }
        [strongSelf.previewView evaluateJavaScript:@"previewTime()" completionHandler:^(id result, NSError * error) {
            if ([result isKindOfClass:[NSNumber class]])
            {
                weakSelf.timeLabel.stringValue = [NSString stringWithFormat:@"%.2f s", [result doubleValue]];
                [weakSelf showScrubTime:[result doubleValue]];
            }
        }];
    }];
    // common modes, so the time keeps running while a slider or marker is being dragged
    [NSRunLoop.mainRunLoop addTimer:self.timeTimer forMode:NSRunLoopCommonModes];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
    previewLoaded = YES;
    [self startTimeReadout];
    [self updatePreviewArtwork];
    [self sendFilterToPreview];
}

#pragma mark - using the filter

- (void)windowBecameKey:(NSNotification *)notification
{
    [self refreshSelectionState];
}

- (void)refreshSelectionState
{
    NSUInteger count = [self selectedXMLElements].count;
    self.applyButton.enabled = (count > 0);
    self.applyButton.title = (count > 0) ?
            [NSString stringWithFormat:@"Apply to Selection (%lu)", (unsigned long)count] : @"Apply to Selection";
    [self updatePreviewArtwork];
    [self updatePreview];
}

- (void)showFilterGenerator
{
    [self showWindow:nil];
    [self.window makeKeyAndOrderFront:nil];
    [self refreshSelectionState];
    self.filterIdField.stringValue = [self uniqueFilterIDFromName:self.filterIdField.stringValue];
}

- (NSString *)uniqueFilterIDFromName:(NSString *)name
{
    NSMutableString * clean = [NSMutableString string];
    for (NSUInteger i = 0; i < name.length; i++)
    {
        unichar c = [name characterAtIndex:i];
        BOOL keep = [[NSCharacterSet alphanumericCharacterSet] characterIsMember:c] || c == '-' || c == '_';
        [clean appendFormat:@"%C", keep ? c : (unichar)'_'];
    }
    if (clean.length == 0)
    {
        [clean appendString:@"filter"];
    }
    if ([[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[clean characterAtIndex:0]])
    {
        [clean insertString:@"f" atIndex:0];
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
    // "filter1" -> "filter2": drop trailing digits first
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

- (void)setStatus:(NSString *)text
{
    self.statusLabel.stringValue = text ?: @"";
}

- (void)addFilterApplyingToSelection:(BOOL)applyToSelection
{
    MacSVGDocument * document = (MacSVGDocument *)self.documentWindowController.document;
    if (document == nil)
    {
        [self setStatus:@"The document has been closed."];
        return;
    }
    if (effects.count == 0)
    {
        [self setStatus:@"Add at least one effect first."];
        return;
    }
    NSString * busy = [MCPDocumentEditor busyReasonForDocument:document];
    if (busy != nil)
    {
        [self setStatus:busy];
        return;
    }
    NSArray<NSXMLElement *> * targets = applyToSelection ? [self selectedXMLElements] : @[];
    if (applyToSelection && targets.count == 0)
    {
        [self setStatus:@"Select an element in the drawing first, or use Add to Defs Only."];
        return;
    }

    NSString * filterID = [self uniqueFilterIDFromName:self.filterIdField.stringValue];
    NSString * markup = [self filterMarkupWithID:filterID];
    __block NSString * problem = nil;

    [MCPDocumentEditor changeDocument:document actionName:(applyToSelection ? @"Apply Filter" : @"Add Filter") block:^{
        NSXMLElement * root = document.svgXmlDocument.rootElement;
        NSXMLElement * defs = [root elementsForName:@"defs"].firstObject;
        if (defs == nil)
        {
            problem = [MCPDocumentEditor insertSVG:@"<defs/>" intoParent:root document:document];
            if (problem != nil)
            {
                return;
            }
            defs = [root elementsForName:@"defs"].lastObject;
            [defs detach];
            [root insertChild:defs atIndex:0];
        }
        problem = [MCPDocumentEditor insertSVG:markup intoParent:defs document:document];
        if (problem != nil)
        {
            return;
        }
        NSString * reference = [NSString stringWithFormat:@"url(#%@)", filterID];
        for (NSXMLElement * element in targets)
        {
            NSXMLNode * existing = [element attributeForName:@"filter"];
            if (existing != nil)
            {
                existing.stringValue = reference;
            }
            else
            {
                [element addAttribute:[NSXMLNode attributeWithName:@"filter" stringValue:reference]];
            }
        }
    }];

    if (problem != nil)
    {
        [self setStatus:problem];
        return;
    }
    if (applyToSelection)
    {
        [self setStatus:[NSString stringWithFormat:@"Added filter “%@” to the defs and applied it to %lu element%@. Undo reverses both.",
                filterID, (unsigned long)targets.count, targets.count == 1 ? @"" : @"s"]];
    }
    else
    {
        [self setStatus:[NSString stringWithFormat:@"Added filter “%@” to the defs. Use filter=\"url(#%@)\" on an element to apply it.", filterID, filterID]];
    }
    self.filterIdField.stringValue = [self uniqueFilterIDFromName:filterID];
    [self refreshSelectionState];
}

- (void)applyToSelection:(id)sender
{
    [self addFilterApplyingToSelection:YES];
}

- (void)addToDefs:(id)sender
{
    [self addFilterApplyingToSelection:NO];
}

- (void)copyFilterCode:(id)sender
{
    NSString * filterID = [self uniqueFilterIDFromName:self.filterIdField.stringValue];
    NSPasteboard * pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:[self filterMarkupWithID:filterID] forType:NSPasteboardTypeString];
    [self setStatus:@"Copied the <filter> element to the clipboard."];
}

- (void)closeWindow:(id)sender
{
    for (NSDictionary * controls in paramControls.allValues)
    {
        [(NSColorWell *)controls[@"well"] deactivate];
    }
    [[NSColorPanel sharedColorPanel] close];
    [self.window close];
}

- (void)controlTextDidChange:(NSNotification *)notification
{
    // typing in the filter id field changes nothing in the preview
}

@end
