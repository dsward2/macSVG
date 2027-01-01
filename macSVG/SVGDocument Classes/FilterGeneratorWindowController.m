//
//  FilterGeneratorWindowController.m
//  macSVG
//

#import "FilterGeneratorWindowController.h"
#import <WebKit/WebKit.h>
#import "SafePage.h"
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MCPDocumentEditor.h"
#import "macSVG-Swift.h"
#import "FilterMarkup.h"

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
                SliderParam(@"alphaSlope", @"Alpha slope", 0, 30, 1, 0.1),
                SliderParam(@"alphaIntercept", @"Alpha offset", -15, 15, 0, 0.1)]},
            @{@"type": @"blend", @"title": @"Blend", @"inputs": @[@"Top layer", @"Bottom layer"], @"params": @[
                PopupParam(@"mode", @"Mode", @[@"normal", @"multiply", @"screen", @"darken", @"lighten", @"overlay", @"color-dodge", @"color-burn", @"hard-light", @"soft-light", @"difference", @"exclusion"], @"multiply")]},
            @{@"type": @"composite", @"title": @"Composite", @"inputs": @[@"First", @"Second"], @"params": @[
                PopupParam(@"operator", @"Operator", @[@"over", @"in", @"out", @"atop", @"xor", @"arithmetic"], @"in"),
                When(SliderParam(@"k1", @"k1 (first × second)", -2, 2, 0, 0.05), @"operator", @[@"arithmetic"]),
                When(SliderParam(@"k2", @"k2 (first)", -2, 2, 1, 0.05), @"operator", @[@"arithmetic"]),
                When(SliderParam(@"k3", @"k3 (second)", -2, 2, 1, 0.05), @"operator", @[@"arithmetic"]),
                When(SliderParam(@"k4", @"k4 (constant)", -2, 2, 0, 0.05), @"operator", @[@"arithmetic"])]},
            @{@"type": @"fade", @"title": @"Fade Out", @"inputs": @[@"Input"], @"params": @[
                PopupParam(@"toward", @"Fades toward the", @[@"bottom", @"top", @"left", @"right"], @"bottom"),
                SliderParam(@"start", @"Fade starts at (%)", 0, 100, 30, 1),
                SliderParam(@"end", @"Gone at (%)", 0, 100, 100, 1)]},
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

// Presets, and the sections of their menu. "in" and "in2" are src (the graphic), alpha, prev (the effect before) or #n (effect n of the preset, from 0).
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
            @{@"name": @"Gooey", @"effects": @[
                @{@"type": @"blur", @"in": @"src", @"p": @{@"stdX": @8, @"stdY": @8}},
                @{@"type": @"transfer", @"p": @{@"alphaSlope": @18, @"alphaIntercept": @-7}}]},
            @{@"name": @"Outline", @"effects": @[
                @{@"type": @"morphology", @"in": @"alpha", @"p": @{@"operator": @"dilate", @"radius": @3}},
                @{@"type": @"flood", @"p": @{@"color": @"#000000", @"opacity": @1}},
                @{@"type": @"composite", @"in": @"#1", @"in2": @"#0", @"p": @{@"operator": @"in"}},
                @{@"type": @"merge", @"in": @"#2", @"in2": @"src"}]},
            // Textures. Paper, fabric and leather keep the colors of the graphic; the others have colors of their own, and take
            // only its shape. Two floods are mixed where the noise is, after its alpha got more contrast.
            @{@"section": @"Textures"},
            @{@"name": @"Paper Texture", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.04, @"freqY": @0.04, @"octaves": @5, @"seed": @2}},
                @{@"type": @"diffuse", @"in": @"#0", @"p": @{@"surfaceScale": @7, @"constant": @1.1, @"azimuth": @45, @"elevation": @60}},
                @{@"type": @"composite", @"in": @"src", @"in2": @"#1", @"p": @{@"operator": @"arithmetic", @"k1": @1, @"k2": @0, @"k3": @0, @"k4": @0}}]},
            @{@"name": @"Fabric", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.2, @"freqY": @0.01, @"octaves": @2, @"seed": @1}},
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.01, @"freqY": @0.2, @"octaves": @2, @"seed": @2}},
                @{@"type": @"composite", @"in": @"#0", @"in2": @"#1", @"p": @{@"operator": @"arithmetic", @"k1": @0, @"k2": @0.5, @"k3": @0.5, @"k4": @0}},
                @{@"type": @"diffuse", @"in": @"#2", @"p": @{@"surfaceScale": @5, @"constant": @1.25, @"azimuth": @45, @"elevation": @55}},
                @{@"type": @"composite", @"in": @"src", @"in2": @"#3", @"p": @{@"operator": @"arithmetic", @"k1": @1, @"k2": @0, @"k3": @0, @"k4": @0}}]},
            @{@"name": @"Leather", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"turbulence", @"freqX": @0.08, @"freqY": @0.08, @"octaves": @2, @"seed": @5}},
                @{@"type": @"diffuse", @"in": @"#0", @"p": @{@"surfaceScale": @5, @"constant": @1.2, @"azimuth": @45, @"elevation": @58}},
                @{@"type": @"composite", @"in": @"src", @"in2": @"#1", @"p": @{@"operator": @"arithmetic", @"k1": @1, @"k2": @0, @"k3": @0, @"k4": @0}}]},
            @{@"name": @"Wood", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.004, @"freqY": @0.09, @"octaves": @4, @"seed": @3}},
                @{@"type": @"transfer", @"in": @"#0", @"p": @{@"alphaSlope": @5, @"alphaIntercept": @-2}},
                @{@"type": @"flood", @"p": @{@"color": @"#c68b4f"}},
                @{@"type": @"flood", @"p": @{@"color": @"#7d4a21"}},
                @{@"type": @"composite", @"in": @"#3", @"in2": @"#1", @"p": @{@"operator": @"in"}},
                @{@"type": @"merge", @"in": @"#2", @"in2": @"#4"},
                @{@"type": @"composite", @"in": @"#5", @"in2": @"alpha", @"p": @{@"operator": @"in"}}]},
            @{@"name": @"Marble", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"turbulence", @"freqX": @0.008, @"freqY": @0.014, @"octaves": @5, @"seed": @8}},
                @{@"type": @"transfer", @"in": @"#0", @"p": @{@"alphaSlope": @4.5, @"alphaIntercept": @-0.1}},
                @{@"type": @"flood", @"p": @{@"color": @"#8d929b"}},
                @{@"type": @"flood", @"p": @{@"color": @"#f5f4f0"}},
                @{@"type": @"composite", @"in": @"#3", @"in2": @"#1", @"p": @{@"operator": @"in"}},
                @{@"type": @"merge", @"in": @"#2", @"in2": @"#4"},
                @{@"type": @"composite", @"in": @"#5", @"in2": @"alpha", @"p": @{@"operator": @"in"}}]},
            @{@"name": @"Stone", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.05, @"freqY": @0.05, @"octaves": @6, @"seed": @9}},
                @{@"type": @"diffuse", @"in": @"#0", @"p": @{@"surfaceScale": @7, @"constant": @1.1, @"azimuth": @45, @"elevation": @50, @"color": @"#b9b4aa"}},
                @{@"type": @"composite", @"in": @"#1", @"in2": @"alpha", @"p": @{@"operator": @"in"}}]},
            @{@"name": @"Brushed Metal", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.003, @"freqY": @0.2, @"octaves": @3, @"seed": @6}},
                @{@"type": @"diffuse", @"in": @"#0", @"p": @{@"surfaceScale": @3, @"constant": @1.15, @"azimuth": @90, @"elevation": @60, @"color": @"#d5dae0"}},
                @{@"type": @"composite", @"in": @"#1", @"in2": @"alpha", @"p": @{@"operator": @"in"}}]},
            // the clouds get fainter toward the bottom, as they do in the distance
            @{@"name": @"Clouds", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.009, @"freqY": @0.018, @"octaves": @5, @"seed": @4}},
                @{@"type": @"transfer", @"in": @"#0", @"p": @{@"alphaSlope": @3.5, @"alphaIntercept": @-1.4}},
                @{@"type": @"flood", @"p": @{@"color": @"#4f93d8"}},
                @{@"type": @"flood", @"p": @{@"color": @"#ffffff"}},
                @{@"type": @"composite", @"in": @"#3", @"in2": @"#1", @"p": @{@"operator": @"in"}},
                @{@"type": @"fade", @"in": @"#4", @"p": @{@"toward": @"bottom", @"start": @10, @"end": @95}},
                @{@"type": @"merge", @"in": @"#2", @"in2": @"#5"},
                @{@"type": @"composite", @"in": @"#6", @"in2": @"alpha", @"p": @{@"operator": @"in"}}]},
            // no blue of its own: for a shape in front of a sky
            @{@"name": @"Clouds over a Sky", @"effects": @[
                @{@"type": @"turbulence", @"p": @{@"type": @"fractalNoise", @"freqX": @0.009, @"freqY": @0.018, @"octaves": @5, @"seed": @4}},
                @{@"type": @"transfer", @"in": @"#0", @"p": @{@"alphaSlope": @3.5, @"alphaIntercept": @-1.4}},
                @{@"type": @"flood", @"p": @{@"color": @"#ffffff"}},
                @{@"type": @"composite", @"in": @"#2", @"in2": @"#1", @"p": @{@"operator": @"in"}},
                @{@"type": @"fade", @"in": @"#3", @"p": @{@"toward": @"bottom", @"start": @10, @"end": @95}},
                @{@"type": @"composite", @"in": @"#4", @"in2": @"alpha", @"p": @{@"operator": @"in"}}]},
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
    @"#s{width:100%;height:100%;display:block;overflow:visible}#drawing{overflow:visible}"
    @"</style></head><body>"
    @"<svg id='s' xmlns='http://www.w3.org/2000/svg' xmlns:xlink='http://www.w3.org/1999/xlink' viewBox='0 0 300 220'>"
    // the inner svg has the size of the drawing, so that percentages mean the same there; the outer one zooms
    @"<svg id='drawing' x='0' y='0' width='300' height='220' viewBox='0 0 300 220'>"
    @"<defs id='userdefs'></defs><defs id='fdefs'></defs><g id='art'></g></svg></svg>"
    @"<script>"
    @"var NS='http://www.w3.org/2000/svg';"
    @"function parse(m){var d=new DOMParser().parseFromString('<svg xmlns=\"'+NS+'\" xmlns:xlink=\"http://www.w3.org/1999/xlink\">'+m+'</svg>','image/svg+xml');return d.documentElement;}"
    @"function fill(t,m){while(t.firstChild)t.removeChild(t.firstChild);var p=parse(m);if(p.getElementsByTagName('parsererror').length)return;"
    @"while(p.firstChild){t.appendChild(document.importNode(p.firstChild,true));p.removeChild(p.firstChild);}}"
    @"var artBox='0 0 300 220',artFit=false;"
    @"function setArt(o){artBox=o.viewBox;artFit=!!o.fit;var d=document.getElementById('drawing'),b=o.viewBox.split(' ');"
    @"d.setAttribute('x',b[0]);d.setAttribute('y',b[1]);d.setAttribute('width',b[2]);d.setAttribute('height',b[3]);d.setAttribute('viewBox',o.viewBox);"
    @"fill(document.getElementById('userdefs'),o.defs||'');fill(document.getElementById('art'),o.art);zoomToArt();"
    // an image without a size of its own has none until it is loaded
    @"var l=document.querySelectorAll('#drawing image');for(var i=0;i<l.length;i++){l[i].addEventListener('load',zoomToArt);}}"
    @"function moves(e,seen){var l=e.querySelectorAll('animateTransform,animateMotion,animate,set'),i;for(i=0;i<l.length;i++){"
    @"if(l[i].localName==='animateTransform'||l[i].localName==='animateMotion'||"
    @"/^(x|y|x1|y1|x2|y2|dx|dy|cx|cy|r|rx|ry|width|height|d|points|transform|viewBox|font-size|stroke-width|startOffset)$/.test(l[i].getAttribute('attributeName'))){return true;}}"
    @"l=Array.prototype.slice.call(e.querySelectorAll('use'));if(e.localName==='use'){l.push(e);}for(i=0;i<l.length;i++){"
    @"var h=l[i].getAttribute('href')||l[i].getAttributeNS('http://www.w3.org/1999/xlink','href')||'',t=h.charAt(0)==='#'?document.getElementById(h.slice(1)):null;"
    @"if(t&&seen.indexOf(t)<0){seen.push(t);if(moves(t,seen)){return true;}}}return false;}"
    // Zooms to the artwork, with room around it for shadows and glows.  Artwork that moves could leave
    // such a close view, so it is shown in the whole drawing.
    @"function zoomToArt(){var s=document.getElementById('s'),art=document.getElementById('art'),box=artBox;"
    @"if(artFit&&!moves(art,[])&&!(document.getAnimations&&document.getAnimations().length)){var b=null;try{b=art.getBBox();}catch(e){}"
    @"if(b&&(b.width>0||b.height>0)){var w=0,l=art.querySelectorAll('*');for(var i=0;i<l.length;i++){var c=getComputedStyle(l[i]);if(c.stroke!=='none'){w=Math.max(w,parseFloat(c.strokeWidth)||0);}}"
    @"var m=0.22*Math.max(b.width,b.height)+w/2;box=[b.x-m,b.y-m,b.width+2*m,b.height+2*m].join(' ');}}s.setAttribute('viewBox',box);}"
    @"function setFilter(o){fill(document.getElementById('fdefs'),o.markup);document.getElementById('art').setAttribute('filter','url(#'+o.id+')');startAnims();}"
    // The filter's animate elements are written into the saved drawing as they are, but the preview plays them with script
// instead: in a sandboxed app WebKit does not redraw an SVG filter that is animated by SMIL.
@"var anims=[],t0=0,pt=0,paused=false,rafId=0;"
    @"function nums(t){t=t.trim();if(t.charAt(0)==='#'){return [1,3,5].map(function(i){return parseInt(t.substr(i,2),16);});}return t.split(/[\\s,]+/).map(Number);}"
    @"function hex(c){return '#'+c.map(function(v){return ('0'+Math.max(0,Math.min(255,Math.round(v))).toString(16)).slice(-2);}).join('');}"
    @"function ease(k,x){var x1=k[0],y1=k[1],x2=k[2],y2=k[3],lo=0,hi=1,t=x;for(var i=0;i<24;i++){var cx=3*x1*t*(1-t)*(1-t)+3*x2*t*t*(1-t)+t*t*t;if(cx<x){lo=t;}else{hi=t;}t=(lo+hi)/2;}return 3*y1*t*(1-t)*(1-t)+3*y2*t*t*(1-t)+t*t*t;}"
    @"function pathOf(e,r){var p=[];while(e&&e!==r){var par=e.parentNode;p.unshift(Array.prototype.indexOf.call(par.children,e));e=par;}return p;}"
    @"function at(r,p){for(var i=0;i<p.length;i++){r=r.children[p[i]];}return r;}"
    @"function css(c){var x=document.createElement('canvas').getContext('2d');x.fillStyle='#000';x.fillStyle=c;return x.fillStyle;}"
    @"function secs(t){var m=/^([+-]?[\\d.]+)(h|min|ms|s)?$/.exec((t||'').trim());return m?parseFloat(m[1])*{h:3600000,min:60000,ms:1,s:1000}[m[2]||'s']:NaN;}"
    // An animation that waits for an event, or that adds to a value, is not played; the ordinary value shows.
    @"function startAnims(){anims=[];var list=document.querySelectorAll('#fdefs animate');"
    @"for(var i=0;i<list.length;i++){var a=list[i],el=a.parentNode,attr=a.getAttribute('attributeName'),mode=a.getAttribute('calcMode')||'linear',"
    @"t=a.getAttribute('values'),to=a.getAttribute('to'),base=el.getAttribute(attr);"
    @"if(t===null&&to!==null){t=(a.getAttribute('from')||base||'')+';'+to;}"
    @"var raw=(t||'').split(';').map(function(v){return v.trim();});if(raw[raw.length-1]===''){raw.pop();}"
    @"var dur=secs(a.getAttribute('dur')),begin=secs((a.getAttribute('begin')||'0').split(';')[0]);"
    @"if(!raw.length||!(dur>0)||isNaN(begin)){continue;}"
    @"var color=/color$/.test(attr),vals=(color?raw.map(css):raw).map(nums),len=Math.max.apply(null,vals.map(function(v){return v.length;}));"
    @"vals=vals.map(function(v){return v.length===1&&len===2?[v[0],v[0]]:v;});"
    @"var plain=vals.some(function(v){return v.length!==len||v.some(isNaN);});"
    @"var kt=a.getAttribute('keyTimes');kt=kt?kt.split(';').map(Number):null;if(kt&&(kt.length!==raw.length||kt.some(isNaN))){kt=null;}"
    @"var rc=a.getAttribute('repeatCount'),count=rc==='indefinite'||a.getAttribute('repeatDur')==='indefinite'?Infinity:(parseFloat(rc)||1);"
    @"anims.push({el:el,path:null,base:base,raw:raw,color:color,attr:attr,vals:vals,kt:kt,discrete:plain||mode==='discrete',"
    @"ks:mode==='spline'?(a.getAttribute('keySplines')||'').split(';').map(nums):null,dur:dur,begin:begin,count:count,freeze:a.getAttribute('fill')==='freeze'});}"
    @"for(i=list.length-1;i>=0;i--){list[i].parentNode.removeChild(list[i]);}"
    @"var root=document.getElementById('fdefs').firstElementChild;for(i=0;i<anims.length;i++){anims[i].path=pathOf(anims[i].el,root);}"
    @"if(!paused){t0=performance.now();resetClock();}else{render(pt);}if(!rafId&&anims.length){rafId=requestAnimationFrame(tick);}}"
    @"function tick(now){rafId=0;if(!anims.length){return;}rafId=requestAnimationFrame(tick);if(!paused){render(now);}}"
    @"function render(now){"
    @"var fd=document.getElementById('fdefs'),root=fd.firstElementChild;if(!root){return;}var clone=root.cloneNode(true);"
    @"var i,a,el;for(i=0;i<anims.length;i++){a=anims[i];el=at(clone,a.path);if(a.base===null){el.removeAttribute(a.attr);}else{el.setAttribute(a.attr,a.base);}}"
    @"for(i=0;i<anims.length;i++){a=anims[i];var e=now-t0-a.begin,ph,total=a.dur*a.count;if(e<0){continue;}"
    @"if(e>=total){if(!a.freeze){continue;}ph=(a.count%1)||1;}else{ph=(e%a.dur)/a.dur;}"
    @"var n=a.vals.length-1,seg,loc,k=a.kt;el=at(clone,a.path);"
    @"if(a.discrete||n===0){seg=Math.min(Math.floor(ph*(n+1)),n);if(k){for(seg=n;seg>0&&k[seg]>ph;seg--){}}el.setAttribute(a.attr,a.raw[seg]);continue;}"
    @"if(k){for(seg=n-1;seg>0&&k[seg]>ph;seg--){}loc=k[seg+1]>k[seg]?Math.min(1,(ph-k[seg])/(k[seg+1]-k[seg])):1;}else{seg=Math.min(Math.floor(ph*n),n-1);loc=ph*n-seg;}"
    @"if(a.ks&&a.ks[seg]){loc=ease(a.ks[seg],loc);}"
    @"var from=a.vals[seg],to=a.vals[seg+1],out=[];for(var j=0;j<from.length;j++){out.push(from[j]+(to[j]-from[j])*loc);}el.setAttribute(a.attr,a.color?hex(out):out.join(' '));}"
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

    // while a filter that is already in the drawing is being edited
    NSString * editingFilterID;             // nil when making a new filter
    NSXMLElement * filterShell;             // its element with its attributes and no children
    NSArray<NSXMLNode *> * filterKeptNodes; // what it contains besides effects, such as a title
    NSArray<NSXMLNode *> * filterLastComments;  // after the last effect
    NSString * loadedDocumentText;          // the filter in the drawing when it was read
    NSString * loadedMarkup;                // what the generator wrote before any change
    NSString * finishedMarkup;              // for a new filter: what is not worth keeping, as it is unchanged or already added
    BOOL regionChanged;                     // the margin has been moved, so the original region no longer counts
    BOOL loadedAsSRGB;
    BOOL warnedAboutOutsideChange;
    BOOL writingPlainMarkup;                // leave out what other editors added, such as inkscape:label
}

@property (weak) MacSVGDocumentWindowController * documentWindowController;
@property (strong) NSTableView * effectsTable;
@property (strong) FilterFlippedView * settingsContainer;
@property (strong) NSScrollView * settingsScrollView;
@property (strong) NSStackView * settingsStack;
@property (strong) WKWebView * previewView;
@property (strong) NSPopUpButton * editPopup;
@property (strong) NSButton * addButton;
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
        finishedMarkup = [self filterMarkupWithID:@"filter"];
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

    self.editPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.editPopup.target = self;
    self.editPopup.action = @selector(editPopupChosen:);
    self.editPopup.toolTip = @"Make a new filter, or choose one that is already in the drawing to change it.";
    [self.editPopup setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView * editRow = [NSStackView stackViewWithViews:@[[self label:@"Edit" bold:NO], self.editPopup]];
    editRow.spacing = 8;

    self.presetPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for (NSDictionary * preset in PresetDefinitions())
    {
        if (preset[@"section"] != nil)
        {
            [self.presetPopup.menu addItem:[NSMenuItem sectionHeaderWithTitle:preset[@"section"]]];
            continue;
        }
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

    NSStackView * leftStack = [NSStackView stackViewWithViews:@[editRow, presetRow, pipelineLabel, tableScroll, pipelineButtons, settingsLabel, self.settingsScrollView]];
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
        [editRow.widthAnchor constraintLessThanOrEqualToAnchor:leftStack.widthAnchor],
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
    [self loadPreviewPage];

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
    self.addButton = [self button:@"Add to Defs Only" action:@selector(addToDefs:)];
    NSButton * copyButton = [self button:@"Copy Filter Code" action:@selector(copyFilterCode:)];
    NSButton * closeButton = [self button:@"Close" action:@selector(closeWindow:)];
    NSStackView * buttonRow = [NSStackView stackViewWithViews:@[copyButton, self.addButton, self.applyButton, closeButton]];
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

#pragma mark - what an effect is made of

static BOOL IsOtherStandardInput(NSString * name)
{
    return [@[@"BackgroundImage", @"BackgroundAlpha", @"FillPaint", @"StrokePaint"] containsObject:name];
}

// The definition of the effect's type. A slider reaches further than usual if a value read from the drawing needs it,
// and an effect that the generator has no controls for ("custom") gets a definition of its own.
- (NSDictionary *)definitionOfEffect:(NSDictionary *)effect
{
    if ([effect[@"type"] isEqualToString:@"custom"])
    {
        return @{@"type": @"custom", @"title": effect[@"title"], @"params": @[]};
    }
    NSDictionary * definition = DefinitionForType(effect[@"type"]);
    NSDictionary * limits = effect[@"limits"];
    if (limits.count == 0)
    {
        return definition;
    }
    NSMutableArray * params = [NSMutableArray array];
    for (NSDictionary * param in definition[@"params"])
    {
        NSArray<NSNumber *> * range = limits[param[@"key"]];
        if (range == nil)
        {
            [params addObject:param];
            continue;
        }
        NSMutableDictionary * wider = [param mutableCopy];
        wider[@"min"] = @(MIN([param[@"min"] doubleValue], range[0].doubleValue));
        wider[@"max"] = @(MAX([param[@"max"] doubleValue], range[1].doubleValue));
        [params addObject:wider];
    }
    NSMutableDictionary * result = [definition mutableCopy];
    result[@"params"] = params;
    return result;
}

// @{key, label, attribute, node}: where each input is kept in the effect, and where it goes in the markup
// (node is the index of a feMergeNode, or -1 for the effect's own element)
- (NSArray<NSDictionary *> *)inputsOfEffect:(NSDictionary *)effect
{
    if (effect[@"inputs"] != nil)
    {
        return effect[@"inputs"];
    }
    NSMutableArray * inputs = [NSMutableArray array];
    BOOL merge = [effect[@"type"] isEqualToString:@"merge"];
    for (NSString * label in DefinitionForType(effect[@"type"])[@"inputs"])
    {
        NSString * key = (inputs.count == 0) ? @"in" : @"in2";
        [inputs addObject:@{@"key": key, @"label": label, @"attribute": (merge ? @"in" : key), @"node": @(merge ? (NSInteger)inputs.count : -1)}];
    }
    return inputs;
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
        for (NSDictionary * input in [self inputsOfEffect:effects[index]])
        {
            NSString * key = input[@"key"];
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
    NSDictionary * definition = [self definitionOfEffect:effects[row]];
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
        NSDictionary * definition = [self definitionOfEffect:effects[earlier]];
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
    NSDictionary * definition = [self definitionOfEffect:effect];

    // inputs
    for (NSDictionary * input in [self inputsOfEffect:effect])
    {
        NSPopUpButton * popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        popup.controlSize = NSControlSizeSmall;
        popup.font = [NSFont systemFontOfSize:11];
        for (NSMenuItem * item in [self inputItemsForEffectAtIndex:row])
        {
            [popup.menu addItem:item];
        }
        NSString * key = input[@"key"];
        NSString * current = effect[key];
        if (IsOtherStandardInput(current))
        {
            [popup addItemWithTitle:current];
            popup.lastItem.representedObject = current;
        }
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
        [stack addArrangedSubview:[self rowWithLabel:[NSString stringWithFormat:@"%@ from", input[@"label"]] control:popup]];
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
    if ([effect[@"type"] isEqualToString:@"custom"])
    {
        [stack addArrangedSubview:[self note:@"The generator has no controls for this effect, so it stays exactly as it is in the drawing. You can still move it, remove it or change its inputs."]];
    }
    else if ([definition[@"params"] count] == 0)
    {
        [stack addArrangedSubview:[self note:@"This effect has no settings of its own; choose its inputs above."]];
    }
    [self addAnimationSectionToStack:stack effect:effect definition:definition];
    [self addKeptAnimationsToStack:stack effect:effect];
    [self sizeSettingsContainer];
}

- (NSTextField *)note:(NSString *)text
{
    NSTextField * note = [self label:text bold:NO];
    note.font = [NSFont systemFontOfSize:11];
    note.textColor = NSColor.secondaryLabelColor;
    note.lineBreakMode = NSLineBreakByWordWrapping;
    note.preferredMaxLayoutWidth = 290;
    return note;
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
    if (sender == self.marginSlider)
    {
        regionChanged = YES;
        self.marginLabel.stringValue = [NSString stringWithFormat:@"%.0f%%", self.marginSlider.doubleValue];
        self.marginLabel.toolTip = nil;
    }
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
    if ([effect[@"type"] isEqualToString:@"fade"])
    {
        return nil;     // its settings are in a picture
    }
    for (NSDictionary * param in [self definitionOfEffect:effect][@"params"])
    {
        if ([param[@"key"] isEqualToString:key] && ![param[@"kind"] isEqualToString:@"popup"])
        {
            return param;
        }
    }
    return nil;
}

// the effect as the generator writes it, with its animations
- (NSXMLElement *)generatedElementForEffectAtIndex:(NSUInteger)index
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
    NSXMLElement * fromElement = [[NSXMLElement alloc] initWithXMLString:[self plainMarkupForEffectAtIndex:index params:nil] error:NULL];
    if (any)
    {
        NSXMLElement * toElement = [[NSXMLElement alloc] initWithXMLString:[self plainMarkupForEffectAtIndex:index params:toParams] error:NULL];
        if (fromElement != nil && toElement != nil)
        {
            AddAnimateElements(fromElement, toElement, animation);
        }
    }
    return fromElement;
}

- (NSString *)animatedMarkupForEffectAtIndex:(NSUInteger)index
{
    NSMutableDictionary * effect = effects[index];
    if (effect[@"source"] != nil)
    {
        return [self markupForLoadedEffectAtIndex:index];
    }
    if ([effect[@"anim"][@"to"] count] == 0)
    {
        return [self plainMarkupForEffectAtIndex:index params:nil];
    }
    return [[self generatedElementForEffectAtIndex:index] XMLStringWithOptions:NSXMLNodePrettyPrint] ?: @"";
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
        if ([self animatableDefinitionForEffect:effect key:param[@"key"]] == nil)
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
    [stack addArrangedSubview:[self note:@"Tick a setting to make it move from its value above to the value here."]];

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

static NSString * ResultName(NSDictionary * effect)
{
    return effect[@"result"] ?: [NSString stringWithFormat:@"fx%@", effect[@"uid"]];
}

- (NSString *)inputReference:(NSString *)spec forEffectAtIndex:(NSUInteger)index
{
    if ([spec isEqualToString:@"SourceGraphic"] || [spec isEqualToString:@"SourceAlpha"] || IsOtherStandardInput(spec))
    {
        return spec;
    }
    if ([spec hasPrefix:@"uid:"])
    {
        NSInteger earlier = [self indexOfEarlierEffectWithSpec:spec before:index];
        if (earlier >= 0)
        {
            return ResultName(effects[earlier]);
        }
    }
    return (index == 0) ? @"SourceGraphic" : ResultName(effects[index - 1]);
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
    NSString * result = ResultName(effect);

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
        // a setting that is animated from or to its neutral value needs its function too
        NSDictionary * to = effect[@"anim"][@"to"], * from = effect[@"params"];
        BOOL (^inUse)(NSString *, double) = ^BOOL(NSString * key, double neutral)
        {
            return fabs([p[key] doubleValue] - neutral) > 0.0001 ||
                    (to[key] != nil && (fabs([to[key] doubleValue] - neutral) > 0.0001 || fabs([from[key] doubleValue] - neutral) > 0.0001));
        };
        if (inUse(@"slope", 1) || inUse(@"intercept", 0))
        {
            for (NSString * channel in @[@"R", @"G", @"B"])
            {
                [functions appendFormat:@"\n      <feFunc%@ type=\"linear\" slope=\"%@\" intercept=\"%@\"/>", channel, Num(slope), Num(intercept)];
            }
        }
        if (inUse(@"alphaSlope", 1) || inUse(@"alphaIntercept", 0))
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
    if ([type isEqualToString:@"fade"])
    {
        NSMutableDictionary * settings = [p mutableCopy];
        // the picture fills the region; one read from the drawing stays as it is until the region is changed here
        BOOL keepsMargin = editingFilterID != nil && !regionChanged && p[@"margin"] != nil;
        settings[@"margin"] = keepsMargin ? p[@"margin"] : @(round(self.marginSlider.doubleValue * 10) / 10);
        return [NSString stringWithFormat:@"<feImage href=\"%@\" preserveAspectRatio=\"none\" result=\"%@-mask\"/>\n"
                @"    <feComposite in=\"%@\" in2=\"%@-mask\" operator=\"in\" result=\"%@\"/>", FilterFadePicture(settings), result, in1, result, result];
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

// a filter that only has to work, without attributes from other editors whose prefixes would need declaring
- (NSString *)plainFilterMarkupWithID:(NSString *)filterID
{
    writingPlainMarkup = YES;
    NSString * markup = [self filterMarkupWithID:filterID];
    writingPlainMarkup = NO;
    return markup;
}

static void RemoveForeignAttributes(NSXMLElement * element)
{
    for (NSXMLNode * attribute in [element.attributes copy])
    {
        NSString * prefix = attribute.prefix;
        if (prefix.length > 0 && ![prefix isEqualToString:@"xlink"] && ![prefix isEqualToString:@"xml"])
        {
            [element removeAttributeForName:attribute.name];
        }
    }
    for (NSXMLElement * child in FilterChildElements(element))
    {
        RemoveForeignAttributes(child);
    }
}

- (NSString *)textOfNode:(NSXMLNode *)node
{
    if (writingPlainMarkup && node.kind == NSXMLElementKind)
    {
        node = [node copy];
        RemoveForeignAttributes((NSXMLElement *)node);
    }
    return [node XMLStringWithOptions:NSXMLNodePrettyPrint];
}

static void SetAttributeText(NSXMLElement * element, NSString * name, NSString * value)
{
    NSXMLNode * existing = [element attributeForName:name];
    if (existing != nil)
    {
        existing.stringValue = value;
    }
    else
    {
        [element addAttribute:[NSXMLNode attributeWithName:name stringValue:value]];
    }
}

// the start tag of the filter being edited, changed only as far as the margin and color controls were
- (NSString *)startTagOfEditedFilterWithID:(NSString *)filterID
{
    NSXMLElement * shell = [filterShell copy];
    if (writingPlainMarkup)
    {
        RemoveForeignAttributes(shell);
    }
    NSMutableDictionary * changes = [@{@"id": filterID} mutableCopy];
    if (regionChanged)
    {
        NSString * margin = Num(self.marginSlider.doubleValue), * size = Num(100 + 2 * self.marginSlider.doubleValue);
        [shell removeAttributeForName:@"filterUnits"];
        changes[@"x"] = changes[@"y"] = [NSString stringWithFormat:@"-%@%%", margin];
        changes[@"width"] = changes[@"height"] = [NSString stringWithFormat:@"%@%%", size];
    }
    BOOL sRGB = (self.srgbCheckbox.state == NSControlStateValueOn);
    if (sRGB != loadedAsSRGB)
    {
        changes[@"color-interpolation-filters"] = sRGB ? @"sRGB" : @"linearRGB";
    }
    for (NSString * name in [changes.allKeys sortedArrayUsingSelector:@selector(compare:)])
    {
        SetAttributeText(shell, name, changes[name]);
    }
    NSString * text = [shell XMLStringWithOptions:NSXMLNodeCompactEmptyElement];
    return [[text substringToIndex:text.length - 2] stringByAppendingString:@">"];
}

- (NSString *)filterMarkupWithID:(NSString *)filterID
{
    if (editingFilterID != nil)
    {
        NSMutableString * edited = [[self startTagOfEditedFilterWithID:filterID] mutableCopy];
        for (NSXMLNode * node in filterKeptNodes)
        {
            [edited appendFormat:@"\n    %@", [self textOfNode:node]];
        }
        for (NSUInteger index = 0; index < effects.count; index++)
        {
            for (NSXMLNode * comment in effects[index][@"before"])
            {
                [edited appendFormat:@"\n    %@", [self textOfNode:comment]];
            }
            [edited appendFormat:@"\n    %@", [self markupForEffectAtIndex:index]];
        }
        for (NSXMLNode * comment in filterLastComments)
        {
            [edited appendFormat:@"\n    %@", [self textOfNode:comment]];
        }
        [edited appendString:@"\n  </filter>"];
        return edited;
    }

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

- (BOOL)selectionIsDrawable
{
    NSSet * drawable = [NSSet setWithArray:@[@"rect", @"circle", @"ellipse", @"line", @"polyline", @"polygon", @"path", @"text",
            @"image", @"use", @"g", @"a", @"svg", @"switch", @"foreignObject"]];
    for (NSXMLElement * element in [self selectedXMLElements])
    {
        if ([drawable containsObject:element.localName ?: element.name])
        {
            return YES;
        }
    }
    return NO;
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
        // the preview puts its own filter on the artwork, in place of the one the element has now
        NSXMLElement * copy = [element copy];
        if (editingFilterID == nil || [[self filterIDUsedByElement:element] isEqualToString:editingFilterID])
        {
            [copy removeAttributeForName:@"filter"];
            NSXMLNode * style = [copy attributeForName:@"style"];
            if (style != nil)
            {
                style.stringValue = [style.stringValue stringByReplacingOccurrencesOfString:@"(^|;)\\s*filter\\s*:[^;]*" withString:@"$1"
                        options:NSRegularExpressionSearch range:NSMakeRange(0, style.stringValue.length)];
            }
        }
        [art appendString:copy.XMLString];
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
    [self runPreviewScript:@"setArt" payload:@{@"viewBox": [self documentViewBox], @"defs": defs, @"art": art, @"fit": @YES}];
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
    for (NSXMLElement * animate in [self keptAnimations])
    {
        double duration = FilterSeconds([animate attributeForName:@"dur"].stringValue);
        double delay = FilterSeconds([animate attributeForName:@"begin"].stringValue ?: @"0");
        NSString * repeat = [animate attributeForName:@"repeatCount"].stringValue;
        BOOL forever = [repeat isEqualToString:@"indefinite"];
        double count = (!forever && repeat.doubleValue > 0) ? repeat.doubleValue : 1;
        if (duration > 0 && delay >= 0 && (delay + duration * count > longest || (delay + duration * count == longest && forever)))
        {
            longest = delay + duration * count;
            loopDelay = delay;
            loopDuration = duration * count;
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
    [self updateUsingButtons];
    if (effects.count == 0)
    {
        [self runPreviewScript:@"clearFilter" payload:@{}];
    }
    else
    {
        [self runPreviewScript:@"setFilter" payload:@{@"markup": [self plainFilterMarkupWithID:PreviewFilterID], @"id": PreviewFilterID}];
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

- (void)loadPreviewPage
{
    [self.previewView loadHTMLString:((MacSVGDocument *)self.documentWindowController.document).isProtected
            ? [SafePage safeHTML:PreviewPageHTML] : PreviewPageHTML baseURL:nil];
}

// When others may change the document from now on. The page shows the artwork again after it has loaded.
- (void)reloadPreviewPage
{
    if (self.previewView != nil)
    {
        previewLoaded = NO;
        [self loadPreviewPage];
    }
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
    [self followChangesInDrawing];
    [self rebuildEditPopup];
    [self updateUsingButtons];
    [self updatePreviewArtwork];
    [self updatePreview];
}

- (void)updateUsingButtons
{
    if (editingFilterID != nil)
    {
        self.applyButton.title = @"Update Filter";
        self.applyButton.enabled = [self hasUnsavedChanges];
        self.addButton.title = @"Save as New Filter";
        return;
    }
    NSUInteger count = [self selectedXMLElements].count;
    self.applyButton.enabled = (count > 0);
    self.applyButton.title = (count > 0) ?
            [NSString stringWithFormat:@"Apply to Selection (%lu)", (unsigned long)count] : @"Apply to Selection";
    self.addButton.title = @"Add to Defs Only";
}

- (void)showFilterGenerator
{
    if (!self.window.visible)
    {
        // each time the window opens, the preview starts with what is selected, if that can be seen
        [self.previewSourcePopup selectItemAtIndex:[self selectionIsDrawable] ? 1 : 0];
    }
    [self showWindow:nil];
    [self.window makeKeyAndOrderFront:nil];
    [self refreshSelectionState];
    NSString * selectedID = [self filterIDOfSelection];
    if (selectedID != nil && ![selectedID isEqualToString:editingFilterID])
    {
        if ([self hasUnsavedChanges] || [self hasUnfinishedNewFilter])
        {
            [self setStatus:[NSString stringWithFormat:@"Your unsaved filter is still here. To edit “%@” instead, choose it from the Edit menu.", selectedID]];
        }
        else
        {
            [self editFilterWithID:selectedID];
        }
    }
    if (editingFilterID == nil)
    {
        self.filterIdField.stringValue = [self uniqueFilterIDFromName:self.filterIdField.stringValue];
    }
}

// the filter to edit: one that is selected, or has a selected part, or else the first one that a selected element uses
- (NSString *)filterIDOfSelection
{
    NSArray * selected = [self selectedXMLElements];
    for (NSXMLNode * node = selected.firstObject; node != nil; node = node.parent)
    {
        if (node.kind == NSXMLElementKind && [node.name isEqualToString:@"filter"])
        {
            NSString * filterID = [(NSXMLElement *)node attributeForName:@"id"].stringValue;
            return (filterID.length > 0) ? filterID : nil;
        }
    }
    for (NSXMLElement * element in selected)
    {
        NSString * filterID = [self filterIDUsedByElement:element];
        if (filterID != nil && [self filterElementWithID:filterID] != nil)
        {
            return filterID;
        }
    }
    return nil;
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

#pragma mark - editing a filter that is in the drawing

- (NSXMLElement *)filterElementWithID:(NSString *)filterID
{
    for (NSXMLElement * filter in [self filterElements])
    {
        if ([[filter attributeForName:@"id"].stringValue isEqualToString:filterID])
        {
            return filter;
        }
    }
    return nil;
}

// every filter in the drawing that has an id to refer to it by
- (NSArray<NSXMLElement *> *)filterElements
{
    NSMutableArray * filters = [NSMutableArray array];
    NSXMLDocument * drawing = ((MacSVGDocument *)self.documentWindowController.document).svgXmlDocument;
    for (NSXMLNode * node in [drawing nodesForXPath:@"//*[local-name()='filter']" error:NULL])
    {
        if ([node.name isEqualToString:@"filter"] && [(NSXMLElement *)node attributeForName:@"id"].stringValue.length > 0)
        {
            [filters addObject:node];
        }
    }
    return filters;
}

- (NSString *)filterIDUsedByElement:(NSXMLElement *)element
{
    NSString * text = [NSString stringWithFormat:@"filter:%@;%@", [element attributeForName:@"filter"].stringValue ?: @"",
            [element attributeForName:@"style"].stringValue ?: @""];
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:
            @"(?:^|;)\\s*filter\\s*:\\s*url\\(\\s*[\"']?#([^\"')\\s]+)" options:0 error:NULL];
    NSString * used = nil;
    // the last one counts: a style wins over the attribute
    for (NSTextCheckingResult * match in [expression matchesInString:text options:0 range:NSMakeRange(0, text.length)])
    {
        used = [text substringWithRange:[match rangeAtIndex:1]];
    }
    return used;
}

- (void)rebuildEditPopup
{
    NSMutableSet * onSelection = [NSMutableSet set];
    for (NSXMLElement * element in [self selectedXMLElements])
    {
        NSString * used = [self filterIDUsedByElement:element];
        if (used != nil)
        {
            [onSelection addObject:used];
        }
    }
    NSMenu * menu = self.editPopup.menu;
    [menu removeAllItems];
    [menu addItem:[[NSMenuItem alloc] initWithTitle:@"New filter" action:nil keyEquivalent:@""]];
    NSArray * filters = [self filterElements];
    if (filters.count > 0)
    {
        [menu addItem:[NSMenuItem separatorItem]];
    }
    NSMenuItem * current = menu.itemArray.firstObject;
    for (NSXMLElement * filter in filters)
    {
        NSString * filterID = [filter attributeForName:@"id"].stringValue;
        NSString * title = [onSelection containsObject:filterID] ? [filterID stringByAppendingString:@" (on the selection)"] : filterID;
        NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
        item.representedObject = filterID;
        [menu addItem:item];
        if ([filterID isEqualToString:editingFilterID])
        {
            current = item;
        }
    }
    [self.editPopup selectItem:current];
}

- (BOOL)hasUnsavedChanges
{
    return editingFilterID != nil && ![[self filterMarkupWithID:editingFilterID] isEqualToString:loadedMarkup];
}

- (BOOL)hasUnfinishedNewFilter
{
    return editingFilterID == nil && effects.count > 0 && ![[self filterMarkupWithID:@"filter"] isEqualToString:finishedMarkup];
}

- (void)editPopupChosen:(NSPopUpButton *)sender
{
    NSString * filterID = sender.selectedItem.representedObject;
    if (filterID == editingFilterID || [filterID isEqualToString:editingFilterID])
    {
        return;
    }
    if ([self hasUnsavedChanges])
    {
        NSAlert * alert = [[NSAlert alloc] init];
        alert.messageText = [NSString stringWithFormat:@"Discard your changes to “%@”?", editingFilterID];
        alert.informativeText = @"They have not been put into the drawing. To keep them, cancel and click Update Filter first.";
        [alert addButtonWithTitle:@"Cancel"];
        [alert addButtonWithTitle:@"Discard Changes"];
        if ([alert runModal] != NSAlertSecondButtonReturn)
        {
            [self rebuildEditPopup];
            return;
        }
    }
    if (filterID != nil)
    {
        [self editFilterWithID:filterID];
        return;
    }
    [self stopEditing];
    [self loadPresetNamed:@"Drop Shadow"];
    self.marginSlider.doubleValue = 20;
    self.marginLabel.stringValue = @"20%";
    self.srgbCheckbox.state = NSControlStateValueOn;
    self.filterIdField.stringValue = [self uniqueFilterIDFromName:@"filter1"];
    finishedMarkup = [self filterMarkupWithID:@"filter"];
    [self setStatus:@""];
    [self refreshSelectionState];
}

// the effects stay in the window, as a new filter
- (void)stopEditing
{
    editingFilterID = nil;
    finishedMarkup = nil;
    filterShell = nil;
    filterKeptNodes = nil;
    filterLastComments = nil;
    loadedMarkup = nil;
    loadedDocumentText = nil;
    self.filterIdField.enabled = YES;
}

static NSString * TextWithoutMacsvgids(NSXMLElement * element)
{
    NSXMLElement * copy = [element copy];
    FilterRemoveAttributeEverywhere(copy, @"macsvgid");
    return copy.XMLString;
}

// Undo, the XML outline or an AI app may have changed the filter since it was read
- (void)followChangesInDrawing
{
    if (editingFilterID == nil)
    {
        return;
    }
    NSXMLElement * filter = [self filterElementWithID:editingFilterID];
    if (filter == nil)
    {
        [self setStatus:[NSString stringWithFormat:@"The filter “%@” is no longer in the drawing. Its effects are still here, as a new filter.", editingFilterID]];
        [self stopEditing];
        for (NSMutableDictionary * effect in effects)
        {
            [effect removeObjectForKey:@"before"];
        }
        [self updatePreview];
        return;
    }
    if (![TextWithoutMacsvgids(filter) isEqualToString:loadedDocumentText] && ![self hasUnsavedChanges])
    {
        [self editFilterWithID:editingFilterID];
        [self setStatus:@"The filter was changed in the drawing, so it has been read again."];
    }
}

- (void)editFilterWithID:(NSString *)filterID
{
    NSXMLElement * filter = [self filterElementWithID:filterID];
    if (filter == nil)
    {
        return;
    }
    NSInteger selectedRow = [filterID isEqualToString:editingFilterID] ? self.effectsTable.selectedRow : 0;

    NSXMLElement * source = FilterNormalizedCopy(filter);
    [effects removeAllObjects];
    for (NSXMLElement * child in FilterChildElements(source))
    {
        // names for new results must not repeat the ones already there
        NSString * name = [child attributeForName:@"result"].stringValue;
        if ([name hasPrefix:@"fx"])
        {
            nextUid = MAX(nextUid, MIN([name substringFromIndex:2].integerValue, 1000000) + 1);
        }
    }

    NSMutableDictionary * results = [NSMutableDictionary dictionary];
    NSMutableArray * keptNodes = [NSMutableArray array];
    NSMutableArray * comments = [NSMutableArray array];
    NSXMLNode * secondOfFade = nil;
    for (NSXMLNode * child in source.children)
    {
        if (child == secondOfFade)
        {
            continue;
        }
        if (child.kind == NSXMLElementKind && [child.localName hasPrefix:@"fe"])
        {
            NSXMLNode * next = child.nextSibling;
            while (next.kind == NSXMLTextKind)
            {
                next = next.nextSibling;
            }
            if (next.kind == NSXMLElementKind && [self addFadeFromPicture:(NSXMLElement *)child composite:(NSXMLElement *)next results:results])
            {
                secondOfFade = next;
            }
            else
            {
                [self addEffectFromElement:(NSXMLElement *)child results:results];
            }
            effects.lastObject[@"before"] = [comments copy];
            [comments removeAllObjects];
        }
        else if (child.kind == NSXMLElementKind)
        {
            [keptNodes addObject:[child copy]];
        }
        else if (child.kind == NSXMLCommentKind)
        {
            [comments addObject:[child copy]];
        }
    }
    filterKeptNodes = keptNodes;
    filterLastComments = comments;
    filterShell = [source copy];
    [filterShell setChildren:nil];

    [self readRegionAndColorsOf:source];
    editingFilterID = [filterID copy];
    warnedAboutOutsideChange = NO;
    loadedDocumentText = TextWithoutMacsvgids(filter);
    loadedMarkup = [self filterMarkupWithID:filterID];
    self.filterIdField.stringValue = filterID;
    self.filterIdField.enabled = NO;
    [self.presetPopup selectItemAtIndex:0];

    [self.effectsTable reloadData];
    if (effects.count > 0)
    {
        NSInteger row = MAX(0, MIN(selectedRow, (NSInteger)effects.count - 1));
        [self.effectsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    }
    [self effectSelectionChanged];
    [self setStatus:[self summaryOfEditedFilter]];
    [self rebuildEditPopup];
    [self updateUsingButtons];
    [self updatePreviewArtwork];
}

- (NSString *)summaryOfEditedFilter
{
    NSUInteger custom = 0;
    for (NSDictionary * effect in effects)
    {
        custom += [effect[@"type"] isEqualToString:@"custom"] ? 1 : 0;
    }
    if (effects.count == 0)
    {
        return [NSString stringWithFormat:@"“%@” has no effects yet.", editingFilterID];
    }
    if (custom > 0)
    {
        return [NSString stringWithFormat:@"Editing “%@”. %lu of its effects ha%@ no controls here and will be kept as %@.", editingFilterID,
                (unsigned long)custom, custom == 1 ? @"s" : @"ve", custom == 1 ? @"it is" : @"they are"];
    }
    return [NSString stringWithFormat:@"Editing “%@”. The drawing changes when you click Update Filter.", editingFilterID];
}

- (void)readRegionAndColorsOf:(NSXMLElement *)source
{
    double (^part)(NSString *, double) = ^double(NSString * name, double standard)
    {
        NSString * text = [source attributeForName:name].stringValue;
        if (text == nil)
        {
            return standard;
        }
        return [text hasSuffix:@"%"] ? text.doubleValue : text.doubleValue * 100;
    };
    double x = part(@"x", -10), y = part(@"y", -10), width = part(@"width", 120), height = part(@"height", 120);
    BOOL even = ![[source attributeForName:@"filterUnits"].stringValue isEqualToString:@"userSpaceOnUse"] && x <= 0 && x >= -100 &&
            fabs(x - y) < 0.01 && fabs(width - height) < 0.01 && fabs(width - (100 - 2 * x)) < 0.01;
    regionChanged = NO;
    self.marginSlider.doubleValue = even ? 0 - x : 20;
    self.marginLabel.stringValue = even ? [NSString stringWithFormat:@"%.0f%%", 0 - x] : @"own";
    self.marginLabel.toolTip = even ? nil : @"This filter has a region of its own, which stays as it is unless you move the slider.";
    loadedAsSRGB = [[source attributeForName:@"color-interpolation-filters"].stringValue isEqualToString:@"sRGB"];
    self.srgbCheckbox.state = loadedAsSRGB ? NSControlStateValueOn : NSControlStateValueOff;
}

static void CollectAnimations(NSXMLElement * element, NSMutableArray * found)
{
    for (NSXMLElement * child in FilterChildElements(element))
    {
        if (FilterIsAnimationElement(child))
        {
            [found addObject:child];
        }
        else
        {
            CollectAnimations(child, found);
        }
    }
}

// the attributes of "generated", other than inputs and result, all say the same as those of "source"
static BOOL SettingsMatch(NSXMLElement * generated, NSXMLElement * source)
{
    if (![generated.localName isEqualToString:source.localName])
    {
        return NO;
    }
    for (NSXMLNode * attribute in generated.attributes)
    {
        NSString * original = [source attributeForName:attribute.name].stringValue;
        if (original != nil && ![@[@"in", @"in2", @"result"] containsObject:attribute.name] &&
                ![attribute.name isEqualToString:@"flood-opacity"] && !FilterValuesMatch(attribute.stringValue, original))
        {
            return NO;
        }
    }
    return YES;
}

static void RemoveReferences(NSXMLElement * element)
{
    for (NSString * name in @[@"in", @"in2", @"result"])
    {
        FilterRemoveAttributeEverywhere(element, name);
    }
}

static NSDictionary * AttributesOf(NSXMLElement * element)
{
    NSMutableDictionary * attributes = [NSMutableDictionary dictionary];
    for (NSXMLNode * attribute in element.attributes)
    {
        attributes[attribute.name] = attribute.stringValue;
    }
    return attributes;
}

// The two elements of a fade are one effect here, if they are exactly as the generator writes them. Otherwise, as with
// an attribute added by hand, each of them is an effect, and nothing of them is lost.
- (BOOL)addFadeFromPicture:(NSXMLElement *)picture composite:(NSXMLElement *)composite results:(NSMutableDictionary *)results
{
    NSDictionary * settings = [picture.localName isEqualToString:@"feImage"] && [composite.localName isEqualToString:@"feComposite"] ?
            FilterReadFadePicture([picture attributeForName:@"href"].stringValue) : nil;
    NSString * input = [composite attributeForName:@"in"].stringValue, * result = [composite attributeForName:@"result"].stringValue;
    if (settings == nil || input.length == 0 || result.length == 0 || results[result] != nil)
    {
        return NO;
    }
    NSString * mask = [result stringByAppendingString:@"-mask"];
    NSDictionary * ofPicture = @{@"href": [picture attributeForName:@"href"].stringValue, @"preserveAspectRatio": @"none", @"result": mask};
    NSDictionary * ofComposite = @{@"in": input, @"in2": mask, @"operator": @"in", @"result": result};
    BOOL standard = [input isEqualToString:@"SourceGraphic"] || [input isEqualToString:@"SourceAlpha"] || IsOtherStandardInput(input);
    if (![AttributesOf(picture) isEqual:ofPicture] || ![AttributesOf(composite) isEqual:ofComposite] || picture.childCount > 0 ||
            composite.childCount > 0 || (!standard && results[input] == nil))
    {
        return NO;
    }
    // another effect may use the picture too
    for (NSXMLElement * other in FilterChildElements((NSXMLElement *)picture.parent))
    {
        NSMutableArray * users = [@[other] mutableCopy];
        [users addObjectsFromArray:FilterChildElements(other)];
        for (NSXMLElement * user in users)
        {
            if (other != composite && ([[user attributeForName:@"in"].stringValue isEqualToString:mask] || [[user attributeForName:@"in2"].stringValue isEqualToString:mask]))
            {
                return NO;
            }
        }
    }

    NSMutableDictionary * effect = [self newEffectOfType:@"fade"];
    [effect[@"params"] addEntriesFromDictionary:settings];
    effect[@"in"] = standard ? input : [effects.lastObject[@"uid"] isEqual:results[input]] ? @"prev" : [NSString stringWithFormat:@"uid:%@", results[input]];
    effect[@"result"] = result;
    results[result] = effect[@"uid"];
    [effects addObject:effect];
    return YES;
}

- (void)addEffectFromElement:(NSXMLElement *)element results:(NSMutableDictionary *)results
{
    NSXMLElement * source = [element copy];
    NSDictionary * read = FilterReadEffect(FilterCopyWithoutAnimations(source));
    NSMutableDictionary * effect = nil;
    if (read != nil)
    {
        effect = [self newEffectOfType:read[@"type"]];
        [effect[@"params"] addEntriesFromDictionary:read[@"params"]];
        [effects addObject:effect];
        // to be certain that nothing would be lost, write it again and compare
        if (!SettingsMatch([self generatedElementForEffectAtIndex:effects.count - 1], source))
        {
            [effects removeLastObject];
            effect = nil;
        }
    }
    if (effect == nil)
    {
        effect = [@{@"uid": @(nextUid++), @"type": @"custom", @"params": [NSMutableDictionary dictionary],
                @"title": [self titleForCustomElement:source]} mutableCopy];
        effect[@"inputs"] = [self inputsOfCustomElement:source];
        [effects addObject:effect];
    }
    effect[@"source"] = source;

    // where the inputs come from
    NSArray * nodes = [source elementsForName:@"feMergeNode"];
    NSUInteger index = effects.count - 1;
    for (NSDictionary * input in [self inputsOfEffect:effect])
    {
        NSInteger node = [input[@"node"] integerValue];
        NSString * name = [(node < 0 ? source : nodes[node]) attributeForName:input[@"attribute"]].stringValue;
        NSString * spec = @"prev";
        if ([name isEqualToString:@"SourceGraphic"] || [name isEqualToString:@"SourceAlpha"] || IsOtherStandardInput(name))
        {
            spec = name;
        }
        else if (name != nil && results[name] != nil)
        {
            BOOL previous = (index > 0 && [effects[index - 1][@"uid"] isEqual:results[name]]);
            // the chain of main inputs follows the order of the effects when the user changes it
            spec = (previous && [input[@"key"] isEqualToString:@"in"] && node < 0) ? @"prev" : [NSString stringWithFormat:@"uid:%@", results[name]];
        }
        effect[input[@"key"]] = spec;
    }
    NSString * result = [source attributeForName:@"result"].stringValue;
    if (result.length > 0)
    {
        if (results[result] == nil)
        {
            effect[@"result"] = result;
        }
        results[result] = effect[@"uid"];
    }

    if (![effect[@"type"] isEqualToString:@"custom"])
    {
        [self readAnimationsOfEffectAtIndex:index];
        [self widenRangesOfEffect:effect];
        NSXMLElement * loaded = [self generatedElementForEffectAtIndex:index];
        RemoveReferences(loaded);
        effect[@"loaded"] = loaded;
    }
}

- (NSString *)titleForCustomElement:(NSXMLElement *)element
{
    NSString * name = element.localName;
    if ([name isEqualToString:@"feMerge"])
    {
        return [NSString stringWithFormat:@"Merge Layers (%lu)", (unsigned long)[element elementsForName:@"feMergeNode"].count];
    }
    NSString * title = @{@"feImage": @"Image", @"feTile": @"Tile", @"feConvolveMatrix": @"Convolve", @"feBlend": @"Blend", @"feComposite": @"Composite",
            @"feMorphology": @"Grow / Shrink", @"feFlood": @"Flood", @"feDropShadow": @"Drop Shadow", @"feGaussianBlur": @"Gaussian Blur",
            @"feColorMatrix": @"Color Matrix", @"feComponentTransfer": @"Color Curves", @"feDiffuseLighting": @"Diffuse Lighting",
            @"feSpecularLighting": @"Specular Lighting"}[name];
    return [NSString stringWithFormat:@"%@ (kept as it is)", title ?: name];
}

- (NSArray *)inputsOfCustomElement:(NSXMLElement *)element
{
    NSString * name = element.localName;
    NSMutableArray * inputs = [NSMutableArray array];
    if ([name isEqualToString:@"feMerge"])
    {
        NSUInteger count = [element elementsForName:@"feMergeNode"].count;
        for (NSUInteger i = 0; i < count; i++)
        {
            [inputs addObject:@{@"key": [NSString stringWithFormat:@"node%lu", (unsigned long)i], @"label": [NSString stringWithFormat:@"Layer %lu", (unsigned long)i + 1],
                    @"attribute": @"in", @"node": @(i)}];
        }
        return inputs;
    }
    if ([@[@"feImage", @"feFlood", @"feTurbulence"] containsObject:name])
    {
        return inputs;
    }
    [inputs addObject:@{@"key": @"in", @"label": @"Input", @"attribute": @"in", @"node": @(-1)}];
    if ([@[@"feBlend", @"feComposite", @"feDisplacementMap"] containsObject:name])
    {
        [inputs addObject:@{@"key": @"in2", @"label": @"Second input", @"attribute": @"in2", @"node": @(-1)}];
    }
    return inputs;
}

// The generator gives an effect one timing. The first animation that it could have made decides the timing, the others
// with that timing join it, and whatever is left is marked to be kept as it is.
- (void)readAnimationsOfEffectAtIndex:(NSUInteger)index
{
    NSMutableDictionary * effect = effects[index];
    NSXMLElement * source = effect[@"source"];
    NSMutableArray<NSXMLElement *> * all = [NSMutableArray array];
    CollectAnimations(source, all);
    if (all.count == 0)
    {
        return;
    }
    NSArray * timingKeys = @[@"dur", @"delay", @"forever", @"reverse", @"smooth"];
    NSXMLElement * start = [source copy], * end = [source copy];
    NSMutableArray<NSXMLElement *> * startAnimations = [NSMutableArray array], * endAnimations = [NSMutableArray array];
    CollectAnimations(start, startAnimations);
    CollectAnimations(end, endAnimations);

    NSDictionary * timing = nil;
    NSMutableDictionary * group = [NSMutableDictionary dictionary];
    NSMutableSet * members = [NSMutableSet set];
    for (NSUInteger i = 0; i < all.count; i++)
    {
        NSDictionary * animation = FilterReadAnimation(all[i], (NSXMLElement *)all[i].parent);
        NSDictionary * itsTiming = [animation dictionaryWithValuesForKeys:timingKeys];
        NSString * place = [NSString stringWithFormat:@"%@ %@", all[i].parent.localName, animation[@"attribute"]];
        if (animation == nil || (timing != nil && ![timing isEqual:itsTiming]) || group[place] != nil)
        {
            continue;
        }
        timing = itsTiming;
        group[place] = animation;
        [members addObject:@(i)];
        for (NSArray * side in @[@[startAnimations[i], animation[@"from"]], @[endAnimations[i], animation[@"to"]]])
        {
            NSXMLElement * parent = (NSXMLElement *)[side[0] parent];
            [parent removeAttributeForName:animation[@"attribute"]];
            [parent addAttribute:[NSXMLNode attributeWithName:animation[@"attribute"] stringValue:side[1]]];
        }
    }
    if (timing != nil && ![self takeAnimations:group timing:timing from:start to:end index:index])
    {
        [members removeAllObjects];
    }
    for (NSUInteger i = 0; i < all.count; i++)
    {
        if (![members containsObject:@(i)])
        {
            [all[i] addAttribute:[NSXMLNode attributeWithName:kFilterKeptAnimationMark stringValue:@"1"]];
        }
    }
}

- (BOOL)takeAnimations:(NSDictionary *)group timing:(NSDictionary *)timing from:(NSXMLElement *)start to:(NSXMLElement *)end index:(NSUInteger)index
{
    NSMutableDictionary * effect = effects[index];
    NSDictionary * from = FilterReadEffect(FilterCopyWithoutAnimations(start)), * to = FilterReadEffect(FilterCopyWithoutAnimations(end));
    // brightness 1 and contrast 1 are the same matrix, so the other end of the animation decides which one is meant
    from = [self readingOf:from asModeOf:to];
    to = [self readingOf:to asModeOf:from];
    if (from == nil || to == nil || ![from[@"type"] isEqual:effect[@"type"]] || ![to[@"type"] isEqual:effect[@"type"]])
    {
        return NO;
    }
    NSDictionary * oldParams = [effect[@"params"] copy];
    [effect[@"params"] addEntriesFromDictionary:from[@"params"]];
    NSMutableDictionary * toValues = [NSMutableDictionary dictionary];
    BOOL possible = YES;
    for (NSString * key in to[@"params"])
    {
        if (![to[@"params"][key] isEqual:effect[@"params"][key]])
        {
            possible = possible && ([self animatableDefinitionForEffect:effect key:key] != nil);
            toValues[key] = to[@"params"][key];
        }
    }
    NSMutableDictionary * animation = [timing mutableCopy];
    animation[@"to"] = toValues;
    effect[@"anim"] = animation;

    // write the animations again, and compare
    NSMutableArray<NSXMLElement *> * written = [NSMutableArray array];
    NSXMLElement * again = [self generatedElementForEffectAtIndex:index];     // held here, since children do not hold their parent
    CollectAnimations(again, written);
    possible = possible && toValues.count > 0 && written.count == group.count;
    for (NSXMLElement * animate in written)
    {
        NSDictionary * copy = FilterReadAnimation(animate, (NSXMLElement *)animate.parent);
        NSDictionary * original = group[[NSString stringWithFormat:@"%@ %@", animate.parent.localName, copy[@"attribute"]]];
        possible = possible && original != nil && FilterValuesMatch(copy[@"from"], original[@"from"]) && FilterValuesMatch(copy[@"to"], original[@"to"]);
    }
    again = nil;
    if (!possible)
    {
        [effect removeObjectForKey:@"anim"];
        [effect[@"params"] setDictionary:oldParams];
    }
    return possible;
}

- (NSDictionary *)readingOf:(NSDictionary *)reading asModeOf:(NSDictionary *)other
{
    NSDictionary * params = reading[@"params"];
    if ([params[@"mode"] isEqual:@"brightness"] && fabs([params[@"brightness"] doubleValue] - 1) < 0.0001 && [other[@"params"][@"mode"] isEqual:@"contrast"])
    {
        return @{@"type": reading[@"type"], @"params": @{@"mode": @"contrast", @"contrast": @1}};
    }
    return reading;
}

- (void)widenRangesOfEffect:(NSMutableDictionary *)effect
{
    NSMutableDictionary * limits = [NSMutableDictionary dictionary];
    for (NSDictionary * param in DefinitionForType(effect[@"type"])[@"params"])
    {
        if ([param[@"kind"] isEqualToString:@"slider"])
        {
            NSString * key = param[@"key"];
            double value = [effect[@"params"][key] doubleValue];
            double other = [effect[@"anim"][@"to"][key] ?: @(value) doubleValue];
            double low = MIN(value, other), high = MAX(value, other);
            if (low < [param[@"min"] doubleValue] || high > [param[@"max"] doubleValue])
            {
                // some room beyond the value itself
                limits[key] = @[@(low < [param[@"min"] doubleValue] ? low * (low < 0 ? 1.5 : 1) : low), @(high > [param[@"max"] doubleValue] ? high * 1.5 : high)];
            }
        }
    }
    effect[@"limits"] = limits;
}

// whether the markup of a later effect names the result of this one
- (BOOL)resultIsUsedOfEffectAtIndex:(NSUInteger)index
{
    for (NSUInteger later = index + 1; later < effects.count; later++)
    {
        for (NSDictionary * input in [self inputsOfEffect:effects[later]])
        {
            NSString * spec = effects[later][input[@"key"]];
            BOOL named = [spec hasPrefix:@"uid:"] && [self indexOfEarlierEffectWithSpec:spec before:later] == (NSInteger)index;
            BOOL previous = [spec isEqualToString:@"prev"] && later == index + 1 && ![self inputIsLeftOut:input ofEffect:effects[later]];
            if (named || previous)
            {
                return YES;
            }
        }
    }
    return NO;
}

// an input that the drawing left out, meaning the previous effect, and that still means that
- (BOOL)inputIsLeftOut:(NSDictionary *)input ofEffect:(NSDictionary *)effect
{
    NSXMLElement * source = effect[@"source"];
    NSInteger node = [input[@"node"] integerValue];
    NSXMLElement * holder = (node < 0) ? source : [source elementsForName:@"feMergeNode"][node];
    return source != nil && [effect[input[@"key"]] isEqualToString:@"prev"] && [holder attributeForName:input[@"attribute"]] == nil;
}

- (NSString *)markupForLoadedEffectAtIndex:(NSUInteger)index
{
    NSMutableDictionary * effect = effects[index];
    NSXMLElement * element = [effect[@"source"] copy];
    if (![effect[@"type"] isEqualToString:@"custom"])
    {
        NSXMLElement * generated = [self generatedElementForEffectAtIndex:index];
        RemoveReferences(generated);
        element = FilterMergeEffect(generated, effect[@"loaded"], effect[@"source"]);
    }
    FilterRemoveAttributeEverywhere(element, kFilterKeptAnimationMark);

    NSArray * nodes = [element elementsForName:@"feMergeNode"];
    for (NSDictionary * input in [self inputsOfEffect:effect])
    {
        if (![self inputIsLeftOut:input ofEffect:effect])
        {
            NSInteger node = [input[@"node"] integerValue];
            SetAttributeText(node < 0 ? element : nodes[node], input[@"attribute"], [self inputReference:effect[input[@"key"]] forEffectAtIndex:index]);
        }
    }
    if (effect[@"result"] != nil || [self resultIsUsedOfEffectAtIndex:index])
    {
        SetAttributeText(element, @"result", ResultName(effect));
    }
    else
    {
        [element removeAttributeForName:@"result"];
    }
    return [self textOfNode:element];
}

// the animations in one effect that the generator has no controls for
- (NSArray<NSXMLElement *> *)keptAnimationsOfEffect:(NSDictionary *)effect
{
    NSMutableArray * all = [NSMutableArray array];
    if (effect[@"source"] != nil)
    {
        CollectAnimations(effect[@"source"], all);
    }
    if ([effect[@"type"] isEqualToString:@"custom"])
    {
        return all;
    }
    return [all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSXMLElement * animate, NSDictionary * bindings) {
        return [animate attributeForName:kFilterKeptAnimationMark] != nil;
    }]];
}

- (NSArray<NSXMLElement *> *)keptAnimations
{
    NSMutableArray * all = [NSMutableArray array];
    for (NSDictionary * effect in effects)
    {
        [all addObjectsFromArray:[self keptAnimationsOfEffect:effect]];
    }
    for (NSXMLNode * node in filterKeptNodes)
    {
        if (FilterIsAnimationElement(node))
        {
            [all addObject:node];
        }
    }
    return all;
}

- (void)addKeptAnimationsToStack:(NSStackView *)stack effect:(NSDictionary *)effect
{
    NSArray<NSXMLElement *> * kept = [self keptAnimationsOfEffect:effect];
    if (kept.count == 0)
    {
        return;
    }
    [stack addArrangedSubview:[self label:@"Other animations" bold:YES]];
    [stack addArrangedSubview:[self note:@"These have steps or timing that the generator has no controls for. They stay as they are unless you remove them."]];
    for (NSXMLElement * animate in kept)
    {
        NSString * values = [animate attributeForName:@"values"].stringValue;
        if (values == nil)
        {
            values = [NSString stringWithFormat:@"%@ to %@", [animate attributeForName:@"from"].stringValue ?: @"…", [animate attributeForName:@"to"].stringValue ?: @"…"];
        }
        NSString * text = [NSString stringWithFormat:@"%@: %@, %@", [animate attributeForName:@"attributeName"].stringValue ?: animate.localName,
                values, [animate attributeForName:@"dur"].stringValue ?: @"no duration"];
        [stack addArrangedSubview:[self note:text]];
    }
    [stack addArrangedSubview:[self button:(kept.count == 1 ? @"Remove This Animation" : @"Remove These Animations") action:@selector(removeKeptAnimations:)]];
}

- (void)removeKeptAnimations:(id)sender
{
    for (NSXMLElement * animate in [self keptAnimationsOfEffect:[self selectedEffect]])
    {
        [animate detach];
    }
    [self rebuildSettings];
    [self updatePreview];
}

- (void)updateFilterInDrawing
{
    MacSVGDocument * document = (MacSVGDocument *)self.documentWindowController.document;
    if (document == nil)
    {
        [self setStatus:@"The document has been closed."];
        return;
    }
    if (effects.count == 0)
    {
        [self setStatus:@"Add at least one effect first. A filter without any would hide the elements that use it."];
        return;
    }
    NSString * busy = [MCPDocumentEditor reasonAgainstEditingDocument:document];
    if (busy != nil)
    {
        [self setStatus:busy];
        return;
    }
    NSString * filterID = editingFilterID;
    NSXMLElement * filter = [self filterElementWithID:filterID];
    if (filter == nil)
    {
        [self refreshSelectionState];
        return;
    }
    if (![TextWithoutMacsvgids(filter) isEqualToString:loadedDocumentText] && !warnedAboutOutsideChange)
    {
        warnedAboutOutsideChange = YES;
        [self setStatus:@"The filter was also changed in the drawing meanwhile. Click Update Filter again to replace it with this one."];
        return;
    }

    NSXMLElement * replacement = [self elementFromFilterMarkup:[self filterMarkupWithID:filterID]];
    if (replacement == nil)
    {
        [self setStatus:@"The filter could not be written, so the drawing has not been changed."];
        return;
    }
    // the element itself stays, so that the outline and the selection still know it
    for (NSXMLElement * child in FilterChildElements(replacement))
    {
        [document assignNewMacsvgidsForNode:child];
    }
    [replacement addAttribute:[[filter attributeForName:@"macsvgid"] copy]];
    NSString * problem = [MCPDocumentEditor changeDocument:document actionName:@"Update Filter" commands:^(NSError ** error) {
        return [[MacSVGEditCommandList alloc] initWithElement:filter shownAs:nil changedTo:replacement error:error];
    }];
    if (problem != nil)
    {
        [self setStatus:problem];
        return;
    }
    [self editFilterWithID:filterID];
    [self setStatus:[NSString stringWithFormat:@"Updated “%@” in the drawing. Undo brings the earlier one back.", filterID]];
}

- (NSXMLElement *)elementFromFilterMarkup:(NSString *)markup
{
    // the prefixes that the drawing declares, such as xlink and inkscape
    NSMutableString * declarations = [NSMutableString string];
    BOOL hasDefault = NO;
    for (NSXMLNode * space in [self documentRoot].namespaces)
    {
        NSXMLElement * holder = [NSXMLElement elementWithName:@"a"];
        [holder addNamespace:[space copy]];
        NSString * text = [holder XMLStringWithOptions:NSXMLNodeCompactEmptyElement];     // <a xmlns:x="…"/>
        [declarations appendString:[text substringWithRange:NSMakeRange(2, text.length - 4)]];
        hasDefault = hasDefault || space.name.length == 0;
    }
    if (!hasDefault)
    {
        [declarations appendString:@" xmlns=\"http://www.w3.org/2000/svg\""];
    }
    NSXMLDocument * parsed = [[NSXMLDocument alloc] initWithXMLString:[NSString stringWithFormat:@"<svg%@>%@</svg>", declarations, markup]
            options:NSXMLNodePreserveCDATA | NSXMLNodeLoadExternalEntitiesNever error:NULL];
    NSXMLElement * element = [parsed.rootElement elementsForName:@"filter"].firstObject;
    [element detach];
    return element;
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
    NSString * busy = [MCPDocumentEditor reasonAgainstEditingDocument:document];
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
    NSString * markup = [self plainFilterMarkupWithID:filterID];

    NSString * problem = [MCPDocumentEditor changeDocument:document
            actionName:(applyToSelection ? @"Apply Filter" : @"Add Filter") inCopy:^NSString *(MacSVGDocument * copy) {
        NSXMLElement * root = copy.svgXmlDocument.rootElement;
        NSXMLElement * defs = [root elementsForName:@"defs"].firstObject;
        if (defs == nil)
        {
            NSString * defsProblem = [MCPDocumentEditor insertSVG:@"<defs/>" intoParent:root document:copy];
            if (defsProblem != nil)
            {
                return defsProblem;
            }
            defs = [root elementsForName:@"defs"].lastObject;
            [defs detach];
            [root insertChild:defs atIndex:0];
        }
        NSString * filterProblem = [MCPDocumentEditor insertSVG:markup intoParent:defs document:copy];
        if (filterProblem != nil)
        {
            return filterProblem;
        }
        NSString * reference = [NSString stringWithFormat:@"url(#%@)", filterID];
        for (NSXMLElement * element in [copy xmlElementsWithSameMacsvgids:targets])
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
        return nil;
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
    if (editingFilterID != nil)
    {
        [self editFilterWithID:filterID];
        return;
    }
    finishedMarkup = [self filterMarkupWithID:@"filter"];
    self.filterIdField.stringValue = [self uniqueFilterIDFromName:filterID];
    [self refreshSelectionState];
}

- (void)applyToSelection:(id)sender
{
    if (editingFilterID != nil)
    {
        [self updateFilterInDrawing];
        return;
    }
    [self addFilterApplyingToSelection:YES];
}

- (void)addToDefs:(id)sender
{
    [self addFilterApplyingToSelection:NO];
}

- (void)copyFilterCode:(id)sender
{
    NSString * filterID = editingFilterID ?: [self uniqueFilterIDFromName:self.filterIdField.stringValue];
    NSPasteboard * pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:[self plainFilterMarkupWithID:filterID] forType:NSPasteboardTypeString];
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
