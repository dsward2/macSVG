//
//  AnimationHelperWindowController.m
//  macSVG
//

#import "AnimationHelperWindowController.h"
#import <WebKit/WebKit.h>
#import "MacSVGAppDelegate.h"
#import "WebKitInterface.h"
#import "SafePage.h"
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

static NSString * const RigPasteboardType = @"com.arkphone.macsvg.animationhelper.row";

static BOOL IsAnimationName(NSString * name)
{
    static NSSet * names = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [NSSet setWithArray:@[@"animate", @"animateTransform", @"animateMotion", @"animateColor", @"set", @"mpath"]];
    });
    return [names containsObject:name ?: @""];
}

static BOOL IsAnimationNode(NSXMLNode * node)
{
    return IsAnimationName(node.localName ?: node.name);
}

static BOOL CanHoldGroupedElements(NSXMLElement * element)
{
    NSString * name = element.localName ?: element.name;
    return [name isEqualToString:@"g"] || [name isEqualToString:@"a"] || [name isEqualToString:@"switch"];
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
    @"function artEl(){return document.getElementById('art');}"
    @"function byKey(k){return artEl().querySelector('[data-ah=\"'+k+'\"]');}"
    @"function setArt(o){var s=document.getElementById('s');s.setAttribute('viewBox',o.viewBox);fill(document.getElementById('userdefs'),o.defs||'');fill(artEl(),o.art);"
    @"var m=document.getElementById('marks');while(m.firstChild)m.removeChild(m.firstChild);restart(s);}"
    @"function bbox(e){try{return e.getBBox();}catch(x){return {x:0,y:0,width:0,height:0};}}"
    @"function mat(e){try{if(e.transform&&e.transform.baseVal.numberOfItems)return e.transform.baseVal.consolidate().matrix;}catch(x){}return null;}"
    @"function applyM(m,p){return m?[m.a*p[0]+m.c*p[1]+m.e,m.b*p[0]+m.d*p[1]+m.f]:p;}"
    @"function chain(e,incl){var m=document.getElementById('s').createSVGMatrix(),st=[],a=artEl();for(var n=e;n&&n!==a;n=n.parentNode)st.push(n);st.reverse();"
    @"for(var i=0;i<st.length;i++){if(st[i]!==e||incl){var t=mat(st[i]);if(t)m=m.multiply(t);}}return m;}"
    @"function absBox(e){var b=bbox(e),m=chain(e,true),p=[[b.x,b.y],[b.x+b.width,b.y],[b.x,b.y+b.height],[b.x+b.width,b.y+b.height]],r=[1e30,1e30,-1e30,-1e30];"
    @"for(var i=0;i<4;i++){var q=applyM(m,p[i]);r[0]=Math.min(r[0],q[0]);r[1]=Math.min(r[1],q[1]);r[2]=Math.max(r[2],q[0]);r[3]=Math.max(r[3],q[1]);}return r;}"
    @"function centersFor(o){var out={targets:[],pivots:[]},shared=null,a=artEl();"
    @"if(o.mode==1)shared=[o.px,o.py];else if(o.mode==2){var pe=byKey(o.pivotKey)||a.firstElementChild;if(pe){var b=absBox(pe);shared=[(b[0]+b[2])/2,(b[1]+b[3])/2];}}"
    @"(o.ids||[]).forEach(function(k){var e=byKey(k);if(!e){out.targets.push([0,0]);return;}var pv=shared;"
    @"if(o.mode==3){var dp=e.getAttribute('data-pivot');if(dp){var q=dp.split(/[ ,]+/);pv=[parseFloat(q[0]),parseFloat(q[1])];}else{var bb=absBox(e);pv=[(bb[0]+bb[2])/2,(bb[1]+bb[3])/2];}"
    @"if(!/^s/.test(k))out.pivots.push([pv[0],pv[1],k]);}"
    @"if(pv)out.targets.push(applyM(chain(e,o.sum).inverse(),pv));"
    @"else{var b2=bbox(e),c=[b2.x+b2.width/2,b2.y+b2.height/2];out.targets.push(o.sum?c:applyM(mat(e),c));}});"
    @"if(o.mode==1&&shared)out.pivots.push([shared[0],shared[1],'*']);if(o.mode==2&&shared)out.pivots.push([shared[0],shared[1],null]);return out;}"
    @"function drawMarks(pivots){var m=document.getElementById('marks');while(m.firstChild)m.removeChild(m.firstChild);"
    @"var s=document.getElementById('s'),w=s.viewBox.baseVal.width||300,r=w/70;"
    @"(pivots||[]).forEach(function(pv){var g=document.createElementNS(NS,'g');g.setAttribute('transform','translate('+pv[0]+' '+pv[1]+')');g.__x=pv[0];g.__y=pv[1];g.__k=pv[2];"
    @"function mk(n,at){var e=document.createElementNS(NS,n);for(var k in at)e.setAttribute(k,at[k]);g.appendChild(e);}"
    @"mk('circle',{r:r*2.4,fill:'#d0021b','fill-opacity':'0.001'});mk('circle',{r:r,fill:'none',stroke:'#d0021b','stroke-width':r/4});"
    @"mk('line',{x1:-r*1.8,y1:0,x2:r*1.8,y2:0,stroke:'#d0021b','stroke-width':r/4});mk('line',{x1:0,y1:-r*1.8,x2:0,y2:r*1.8,stroke:'#d0021b','stroke-width':r/4});"
    @"if(pv[2]!==null)g.style.cursor='move';m.appendChild(g);});}"
    @"function setPending(o){var a=artEl(),old=a.querySelectorAll('[data-anim]');for(var j=0;j<old.length;j++)old[j].parentNode.removeChild(old[j]);"
    @"var it=o.items||{};for(var k in it){var e=byKey(k);if(!e)continue;it[k].forEach(function(mk){var p=parse(mk).firstElementChild;if(p){p=document.importNode(p,true);p.setAttribute('data-anim','1');e.appendChild(p);}});}"
    @"drawMarks(o.pivots);var sv=document.getElementById('s');restart(sv);}"
    @"function setPose(o){var all=artEl().querySelectorAll('[data-ah]');for(var i=0;i<all.length;i++){var e=all[i];if(e.__posed){"
    @"if(e.__t0)e.setAttribute('transform',e.__t0);else e.removeAttribute('transform');if(e.__op)e.setAttribute('opacity',e.__op);else e.removeAttribute('opacity');e.__posed=0;}}"
    @"if(!o.on)return;var an=artEl().querySelectorAll('animate,animateTransform,animateMotion,animateColor,set');for(var j=0;j<an.length;j++)an[j].parentNode.removeChild(an[j]);"
    @"(o.ids||[]).forEach(function(k,n){var e=byKey(k),c=(o.centers||[])[n]||[0,0];if(!e)return;e.__t0=e.getAttribute('transform')||'';e.__op=e.getAttribute('opacity')||'';e.__posed=1;"
    @"var t='translate('+o.x+' '+o.y+') translate('+c[0]+' '+c[1]+') rotate('+o.rot+') scale('+o.s+') translate('+(-c[0])+' '+(-c[1])+')';"
    @"e.setAttribute('transform',(e.__t0?e.__t0+' ':'')+t);if(o.op<1)e.setAttribute('opacity',o.op);});}"
    @"var drag=null;function svgPoint(ev){var s=document.getElementById('s'),p=s.createSVGPoint();p.x=ev.clientX;p.y=ev.clientY;return p.matrixTransform(s.getScreenCTM().inverse());}"
    @"document.addEventListener('mousedown',function(ev){var g=ev.target.parentNode;if(g&&g.parentNode&&g.parentNode.id==='marks'&&g.__k!==null&&g.__k!==undefined){drag=g;ev.preventDefault();}});"
    @"document.addEventListener('mousemove',function(ev){if(!drag)return;var p=svgPoint(ev);drag.__x=p.x;drag.__y=p.y;drag.setAttribute('transform','translate('+p.x+' '+p.y+')');});"
    @"document.addEventListener('mouseup',function(ev){if(!drag)return;var g=drag;drag=null;window.webkit.messageHandlers.pivot.postMessage({k:g.__k,x:g.__x,y:g.__y});});"
    @"var held=false,paused=false;"
    @"function stripAnims(){var an=artEl().querySelectorAll('animate,animateTransform,animateMotion,animateColor,set');for(var j=0;j<an.length;j++)an[j].parentNode.removeChild(an[j]);}"
    // while paused, new artwork and animations are shown at the same time; while playing they start from the beginning
    @"function restart(s){if(held){stripAnims();}s.setCurrentTime(paused?s.getCurrentTime():0);if(paused){s.pauseAnimations();}else{s.unpauseAnimations();}}"
    @"function pauseAnim(o){paused=o.p;var s=document.getElementById('s');if(paused){s.pauseAnimations();}else{s.unpauseAnimations();}}"
    @"function goStart(){document.getElementById('s').setCurrentTime(0);}"
    @"function stepAnim(o){pauseAnim({p:true});var s=document.getElementById('s');s.setCurrentTime(Math.max(0,s.getCurrentTime()+o.dt));}"
    @"function seekAnim(o){pauseAnim({p:true});document.getElementById('s').setCurrentTime(o.t);}"
    @"function hold(o){held=o.h;if(held){stripAnims();}}"
    @"</script></body></html>";

static NSString * const SampleArtwork =
    @"<rect data-ah='s0' x='40' y='28' width='110' height='84' rx='14' fill='#e8554e'/>"
    @"<circle data-ah='s1' cx='205' cy='78' r='44' fill='#3b82c4'/>"
    @"<path data-ah='s2' d='M82 190 L96 156 L128 156 L102 136 L112 104 L82 124 L52 104 L62 136 L36 156 L68 156 Z' fill='#f2c14e' stroke='#7a5a00' stroke-width='3'/>"
    @"<text data-ah='s3' x='132' y='186' font-family='Helvetica,Arial,sans-serif' font-size='46' font-weight='bold' fill='#2e7d4f'>Hello</text>";

// one rotation animation about a point, going back and forth
static NSString * SwingAnimation(double from, double to, double cx, double cy, double duration, double begin)
{
    NSString * a = [NSString stringWithFormat:@"%@ %@ %@", Num(from), Num(cx), Num(cy)];
    NSString * b = [NSString stringWithFormat:@"%@ %@ %@", Num(to), Num(cx), Num(cy)];
    return [NSString stringWithFormat:@"<animateTransform attributeName=\"transform\" type=\"rotate\" additive=\"sum\" calcMode=\"spline\" "
            @"values=\"%@;%@;%@\" keySplines=\"0.42 0 0.58 1;0.42 0 0.58 1\" begin=\"%@s\" dur=\"%@s\" repeatCount=\"indefinite\"/>",
            a, b, a, Num(begin), Num(duration)];
}

// the jointed arm, with a group and a pivot at each joint, with or without the animation elements
static NSString * ExampleArmMarkup(BOOL animated)
{
    NSMutableString * m = [NSMutableString string];
    [m appendString:@"<g id=\"shoulder\" data-pivot=\"50 110\">"];
    if (animated) { [m appendString:SwingAnimation(-6, 6, 50, 110, 3, 0)]; }
    [m appendString:@"<rect id=\"upper-arm\" x=\"50\" y=\"97\" width=\"100\" height=\"26\" rx=\"13\" fill=\"#e8554e\"/>"
        @"<circle id=\"shoulder-joint\" cx=\"50\" cy=\"110\" r=\"9\" fill=\"#7a2a26\"/>"
        @"<g id=\"elbow\" data-pivot=\"150 110\">"];
    if (animated) { [m appendString:SwingAnimation(-35, 35, 150, 110, 1.5, 0)]; }
    [m appendString:@"<rect id=\"forearm\" x=\"150\" y=\"100\" width=\"80\" height=\"20\" rx=\"10\" fill=\"#3b82c4\"/>"
        @"<circle id=\"elbow-joint\" cx=\"150\" cy=\"110\" r=\"8\" fill=\"#1d4468\"/>"
        @"<g id=\"wrist\" data-pivot=\"230 110\">"];
    if (animated) { [m appendString:SwingAnimation(-25, 25, 230, 110, 1.5, 0.3)]; }
    [m appendString:@"<rect id=\"palm\" x=\"230\" y=\"96\" width=\"32\" height=\"28\" rx=\"6\" fill=\"#f2c14e\"/>"
        @"<circle id=\"wrist-joint\" cx=\"230\" cy=\"110\" r=\"6\" fill=\"#7a5a00\"/>"];
    double centers[4] = {99, 105.5, 112, 118.5};
    double widths[4] = {28, 30, 29, 25};
    for (int i = 0; i < 4; i++)
    {
        [m appendFormat:@"<g id=\"finger%d\" data-pivot=\"262 %@\">", i + 1, Num(centers[i])];
        if (animated) { [m appendString:SwingAnimation(0, 18, 262, centers[i], 0.75, 0.4 + 0.12 * i)]; }
        [m appendFormat:@"<rect id=\"finger%d-bone\" x=\"262\" y=\"%@\" width=\"%@\" height=\"5\" rx=\"2.5\" fill=\"#e0a82e\"/></g>", i + 1, Num(centers[i] - 2.5), Num(widths[i])];
    }
    [m appendString:@"</g></g></g>"];
    return m;
}

@interface AnimPivotMessageProxy : NSObject <WKScriptMessageHandler>
@property (weak) id<WKScriptMessageHandler> target;
@end

@implementation AnimPivotMessageProxy
- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message
{
    [self.target userContentController:userContentController didReceiveScriptMessage:message];
}
@end

#pragma mark - the window

@interface AnimationHelperWindowController () <NSTableViewDataSource, NSTableViewDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate, NSTextFieldDelegate, WKScriptMessageHandler, NSComboBoxDelegate, WKNavigationDelegate>
{
    NSMutableArray<NSMutableDictionary *> * animations;     // the list, first animation first
    BOOL previewLoaded;
    BOOL previewPaused;
    NSXMLElement * workRoot;                        // a copy of the selected elements, edited here before going back
    NSArray<NSXMLElement *> * originals;            // the drawing elements the copy came from
    BOOL workDirty;
    NSInteger nextKey;
    NSArray<NSString *> * pivotKeys;
    NSArray<NSXMLElement *> * draggedElements;
    BOOL poseShown;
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
@property (strong) NSButton * pauseButton;
@property (strong) NSButton * restPoseCheckbox;
@property (strong) MacSVGTimeField * timeLabel;
@property (strong) NSTimer * timeTimer;
@property (strong) NSTextField * statusLabel;
@property (strong) NSButton * applyButton;
@property (strong) NSButton * removeButton;
@property (strong) NSOutlineView * rigOutline;
@property (strong) NSButton * loadButton;
@property (strong) NSButton * groupButton;
@property (strong) NSButton * ungroupButton;
@property (strong) NSButton * deleteAnimationButton;
@property (strong) NSButton * attachButton;
@property (strong) NSPopUpButton * exampleButton;
@property (strong) NSButton * poseCheckbox;
@property (strong) NSMutableDictionary<NSString *, NSSlider *> * poseSliders;
@property (strong) NSMutableDictionary<NSString *, NSTextField *> * poseFields;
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
    NSWindow * window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1320, 800)
            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
            backing:NSBackingStoreBuffered defer:NO];
    window.title = @"SMIL Animation Helper";
    window.minSize = NSMakeSize(1180, 700);
    window.releasedWhenClosed = NO;

    self = [super initWithWindow:window];
    if (self)
    {
        _documentWindowController = documentWindowController;
        animations = [NSMutableArray array];
        workRoot = [NSXMLElement elementWithName:@"g"];
        originals = @[];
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

    NSTextField * listLabel = [self label:@"Animations to attach, all running together" bold:YES];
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

    // middle column: the working copy as an outline, with grouping and attaching
    NSView * middle = [[NSView alloc] init];
    middle.translatesAutoresizingMaskIntoConstraints = NO;

    self.rigOutline = [[NSOutlineView alloc] initWithFrame:NSZeroRect];
    NSTableColumn * rowColumn = [[NSTableColumn alloc] initWithIdentifier:@"row"];
    rowColumn.resizingMask = NSTableColumnAutoresizingMask;
    [self.rigOutline addTableColumn:rowColumn];
    self.rigOutline.outlineTableColumn = rowColumn;
    self.rigOutline.headerView = nil;
    self.rigOutline.dataSource = self;
    self.rigOutline.delegate = self;
    self.rigOutline.allowsMultipleSelection = YES;
    self.rigOutline.rowHeight = 20;
    [self.rigOutline registerForDraggedTypes:@[RigPasteboardType]];
    NSScrollView * outlineScroll = [[NSScrollView alloc] init];
    outlineScroll.documentView = self.rigOutline;
    outlineScroll.hasVerticalScroller = YES;
    outlineScroll.borderType = NSBezelBorder;
    outlineScroll.translatesAutoresizingMaskIntoConstraints = NO;

    self.loadButton = [self button:@"Use Selection" action:@selector(useSelectionTapped:)];
    self.loadButton.toolTip = @"Replaces the working copy with the elements now selected in the drawing.";
    self.groupButton = [self button:@"Group" action:@selector(groupTapped:)];
    self.groupButton.toolTip = @"Wraps the highlighted rows, which must share a parent, in a new group.";
    self.ungroupButton = [self button:@"Ungroup" action:@selector(ungroupTapped:)];
    self.ungroupButton.toolTip = @"Moves the contents of the highlighted groups out into their parents.";
    NSStackView * rigButtons = [NSStackView stackViewWithViews:@[self.loadButton, self.groupButton, self.ungroupButton]];
    rigButtons.spacing = 6;

    self.groupIdField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.groupIdField.font = [NSFont systemFontOfSize:11];
    self.groupIdField.controlSize = NSControlSizeSmall;
    self.groupIdField.stringValue = @"group1";
    self.groupIdField.delegate = self;
    [self.groupIdField.widthAnchor constraintEqualToConstant:100].active = YES;
    self.deleteAnimationButton = [self button:@"Delete Animation" action:@selector(deleteAnimationTapped:)];
    self.deleteAnimationButton.toolTip = @"Removes the highlighted animation rows from the working copy.";
    NSStackView * groupRow = [NSStackView stackViewWithViews:@[[self label:@"New group id" bold:NO], self.groupIdField, self.deleteAnimationButton]];
    groupRow.spacing = 6;
    groupRow.alignment = NSLayoutAttributeCenterY;

    self.exampleButton = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.exampleButton.controlSize = NSControlSizeSmall;
    [self.exampleButton addItemsWithTitles:@[@"Load Example…", @"Jointed arm: shoulder, elbow, wrist, fingers", @"Swinging arm: the jointed arm with its animations"]];
    self.exampleButton.target = self;
    self.exampleButton.action = @selector(exampleChosen:);
    self.attachButton = [self button:@"Attach Animations to Highlighted Rows" action:@selector(attachTapped:)];
    NSTextField * rigHint = [NSTextField wrappingLabelWithString:@"Highlight rows, then attach the animations from the list on the left. Drag rows into groups to build a hierarchy. Apply to Drawing puts the working copy back as one Undo step."];
    rigHint.font = [NSFont systemFontOfSize:11];
    rigHint.textColor = NSColor.secondaryLabelColor;

    NSStackView * middleStack = [NSStackView stackViewWithViews:@[[self label:@"Working copy of the selected elements" bold:YES], outlineScroll, rigButtons, groupRow, self.exampleButton, self.attachButton, rigHint]];
    middleStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    middleStack.alignment = NSLayoutAttributeLeading;
    middleStack.spacing = 6;
    middleStack.translatesAutoresizingMaskIntoConstraints = NO;
    [middle addSubview:middleStack];
    [NSLayoutConstraint activateConstraints:@[
        [middleStack.topAnchor constraintEqualToAnchor:middle.topAnchor],
        [middleStack.bottomAnchor constraintEqualToAnchor:middle.bottomAnchor],
        [middleStack.leadingAnchor constraintEqualToAnchor:middle.leadingAnchor],
        [middleStack.trailingAnchor constraintEqualToAnchor:middle.trailingAnchor],
        [outlineScroll.widthAnchor constraintEqualToAnchor:middleStack.widthAnchor],
        [outlineScroll.heightAnchor constraintGreaterThanOrEqualToConstant:200],
        [rigHint.widthAnchor constraintEqualToAnchor:middleStack.widthAnchor],
    ]];

    // right column: preview and the buttons
    NSView * right = [[NSView alloc] init];
    right.translatesAutoresizingMaskIntoConstraints = NO;

    self.previewSourcePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.previewSourcePopup addItemsWithTitles:@[@"Sample artwork", @"Working copy, with the animations to add", @"Working copy, as it will be"]];
    self.previewSourcePopup.target = self;
    self.previewSourcePopup.action = @selector(previewSourceChanged:);
    NSStackView * previewRow = [NSStackView stackViewWithViews:@[[self label:@"Preview" bold:YES], self.previewSourcePopup, [self makeTransportRow], [self makeTimeLabel]]];
    previewRow.spacing = 8;

    WKWebViewConfiguration * configuration = [[WKWebViewConfiguration alloc] init];
    AnimPivotMessageProxy * proxy = [[AnimPivotMessageProxy alloc] init];
    proxy.target = self;
    [configuration.userContentController addScriptMessageHandler:proxy name:@"pivot"];
    self.previewView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:configuration];
    self.previewView.navigationDelegate = self;
    self.previewView.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewView.wantsLayer = YES;
    self.previewView.layer.borderWidth = 1;
    self.previewView.layer.borderColor = NSColor.separatorColor.CGColor;
    [self loadPreviewPage];

    self.pivotPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.pivotPopup.controlSize = NSControlSizeSmall;
    self.pivotPopup.font = [NSFont systemFontOfSize:11];
    [self.pivotPopup addItemsWithTitles:@[@"The center of each element", @"A point I choose (drag the marker)", @"The center of one element in the working copy", @"Each row's own pivot (drag its marker)"]];
    self.pivotPopup.target = self;
    self.pivotPopup.action = @selector(optionsChanged:);
    self.pivotPopup.toolTip = @"The point that spin and scale turn or grow about. A point shared by several elements, such as a joint, keeps them together. Points are in the coordinates of the elements' parent.";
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
    self.restPoseCheckbox = [NSButton checkboxWithTitle:@"Rest pose" target:self action:@selector(restPoseChanged:)];
    self.restPoseCheckbox.toolTip = @"Shows the artwork without its animations, so a pivot marker sits exactly on its joint and can be dragged.";
    NSStackView * pivotRow = [NSStackView stackViewWithViews:@[[self label:@"Pivot" bold:NO], self.pivotPopup, self.restPoseCheckbox]];
    pivotRow.spacing = 8;
    pivotRow.alignment = NSLayoutAttributeCenterY;
    self.pivotDetailRow = [NSStackView stackViewWithViews:@[[self label:@"x" bold:NO], self.pivotXField, [self label:@"y" bold:NO], self.pivotYField, self.pivotElementPopup]];
    self.pivotDetailRow.spacing = 8;
    self.pivotDetailRow.alignment = NSLayoutAttributeCenterY;
    [self updatePivotDetailVisibility];

    self.poseSliders = [NSMutableDictionary dictionary];
    self.poseFields = [NSMutableDictionary dictionary];
    self.poseCheckbox = [NSButton checkboxWithTitle:@"Test a pose on the highlighted rows" target:self action:@selector(poseControlChanged:)];
    self.poseCheckbox.controlSize = NSControlSizeSmall;
    self.poseCheckbox.font = [NSFont systemFontOfSize:11];
    self.poseCheckbox.toolTip = @"Moves the highlighted rows in the preview, about the pivot, so you can try values before using them in an animation. Animations are paused while you test.";
    NSButton * poseReset = [self button:@"Reset" action:@selector(resetPose:)];
    NSButton * useFrom = [self button:@"Use as From" action:@selector(usePoseAsFrom:)];
    useFrom.toolTip = @"Copies the matching value into From of the selected animation in the list.";
    NSButton * useTo = [self button:@"Use as To" action:@selector(usePoseAsTo:)];
    useTo.toolTip = @"Copies the matching value into To of the selected animation in the list.";
    NSStackView * poseHeader = [NSStackView stackViewWithViews:@[self.poseCheckbox, poseReset, useFrom, useTo]];
    poseHeader.spacing = 8;
    poseHeader.alignment = NSLayoutAttributeCenterY;
    NSStackView * poseLeft = [NSStackView stackViewWithViews:@[
        [self poseRowForKey:@"rot" title:@"Rotate" min:-180 max:180 value:0],
        [self poseRowForKey:@"x" title:@"Move x" min:-200 max:200 value:0],
        [self poseRowForKey:@"y" title:@"Move y" min:-200 max:200 value:0]]];
    poseLeft.orientation = NSUserInterfaceLayoutOrientationVertical;
    poseLeft.alignment = NSLayoutAttributeLeading;
    poseLeft.spacing = 4;
    NSStackView * poseRight = [NSStackView stackViewWithViews:@[
        [self poseRowForKey:@"s" title:@"Scale" min:0 max:3 value:1],
        [self poseRowForKey:@"op" title:@"Opacity" min:0 max:1 value:1]]];
    poseRight.orientation = NSUserInterfaceLayoutOrientationVertical;
    poseRight.alignment = NSLayoutAttributeLeading;
    poseRight.spacing = 4;
    NSStackView * poseColumns = [NSStackView stackViewWithViews:@[poseLeft, poseRight]];
    poseColumns.spacing = 16;
    poseColumns.alignment = NSLayoutAttributeTop;

    self.applyButton = [self button:@"Apply to Drawing" action:@selector(applyToDrawing:)];
    NSButton * copyButton = [self button:@"Copy Code" action:@selector(copyAnimationCode:)];
    NSButton * closeButton = [self button:@"Close" action:@selector(closeWindow:)];
    NSStackView * buttonRow = [NSStackView stackViewWithViews:@[copyButton, self.applyButton, closeButton]];
    buttonRow.spacing = 8;

    self.statusLabel = [self label:@"" bold:NO];
    self.statusLabel.textColor = NSColor.secondaryLabelColor;
    self.statusLabel.font = [NSFont systemFontOfSize:11];
    self.statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    NSStackView * rightStack = [NSStackView stackViewWithViews:@[previewRow, self.previewView, pivotRow, self.pivotDetailRow, poseHeader, poseColumns, self.statusLabel, buttonRow]];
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
        [self.previewView.heightAnchor constraintGreaterThanOrEqualToConstant:200],
        [buttonRow.trailingAnchor constraintEqualToAnchor:rightStack.trailingAnchor],
        [self.statusLabel.widthAnchor constraintEqualToAnchor:rightStack.widthAnchor],
    ]];

    [content addSubview:left];
    [content addSubview:middle];
    [content addSubview:right];
    [NSLayoutConstraint activateConstraints:@[
        [left.topAnchor constraintEqualToAnchor:content.topAnchor constant:16],
        [left.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [left.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [left.widthAnchor constraintEqualToConstant:330],
        [middle.topAnchor constraintEqualToAnchor:content.topAnchor constant:16],
        [middle.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [middle.leadingAnchor constraintEqualToAnchor:left.trailingAnchor constant:16],
        [middle.widthAnchor constraintEqualToConstant:330],
        [right.topAnchor constraintEqualToAnchor:content.topAnchor constant:16],
        [right.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [right.leadingAnchor constraintEqualToAnchor:middle.trailingAnchor constant:16],
        [right.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
    ]];
}

#pragma mark - pose controls

- (NSStackView *)poseRowForKey:(NSString *)key title:(NSString *)title min:(double)min max:(double)max value:(double)value
{
    NSTextField * label = [self label:title bold:NO];
    label.font = [NSFont systemFontOfSize:11];
    [label.widthAnchor constraintEqualToConstant:50].active = YES;
    NSSlider * slider = [NSSlider sliderWithValue:value minValue:min maxValue:max target:self action:@selector(poseControlChanged:)];
    slider.controlSize = NSControlSizeSmall;
    slider.identifier = key;
    [slider.widthAnchor constraintEqualToConstant:120].active = YES;
    NSTextField * field = [[NSTextField alloc] initWithFrame:NSZeroRect];
    field.font = [NSFont systemFontOfSize:11];
    field.controlSize = NSControlSizeSmall;
    field.identifier = key;
    field.stringValue = Num(value);
    field.target = self;
    field.action = @selector(poseControlChanged:);
    [field.widthAnchor constraintEqualToConstant:52].active = YES;
    self.poseSliders[key] = slider;
    self.poseFields[key] = field;
    NSStackView * row = [NSStackView stackViewWithViews:@[label, slider, field]];
    row.spacing = 6;
    row.alignment = NSLayoutAttributeCenterY;
    return row;
}

- (double)poseValueForKey:(NSString *)key
{
    return self.poseFields[key].doubleValue;
}

- (void)poseControlChanged:(id)sender
{
    NSString * key = [sender isKindOfClass:[NSView class]] ? ((NSView *)sender).identifier : nil;
    if ([sender isKindOfClass:[NSSlider class]] && key != nil)
    {
        // sliders give tidy values: a tenth for angles and distances, a hundredth for scale and opacity
        double precision = ([key isEqualToString:@"s"] || [key isEqualToString:@"op"]) ? 100.0 : 10.0;
        double rounded = round([(NSSlider *)sender doubleValue] * precision) / precision;
        self.poseFields[key].stringValue = Num(rounded);
    }
    else if ([sender isKindOfClass:[NSTextField class]] && key != nil)
    {
        self.poseSliders[key].doubleValue = [(NSTextField *)sender doubleValue];
    }
    if (self.poseCheckbox.state == NSControlStateValueOn && self.previewSourcePopup.indexOfSelectedItem == 0 && [self elementChildrenOf:workRoot].count > 0)
    {
        [self.previewSourcePopup selectItemAtIndex:1];
        [self updatePreviewArtwork];
        return;
    }
    [self sendPose];
}

- (void)resetPose:(id)sender
{
    NSDictionary * defaults = @{@"rot": @0, @"x": @0, @"y": @0, @"s": @1, @"op": @1};
    for (NSString * key in defaults)
    {
        self.poseSliders[key].doubleValue = [defaults[key] doubleValue];
        self.poseFields[key].stringValue = Num([defaults[key] doubleValue]);
    }
    [self sendPose];
}

// shows the pose on the highlighted rows in the preview, or restores the preview when the pose is off
- (void)sendPose
{
    if (!previewLoaded)
    {
        return;
    }
    NSArray<NSXMLElement *> * targets = [self highlightedTargets];
    BOOL on = (self.poseCheckbox.state == NSControlStateValueOn) && targets.count > 0 && self.previewSourcePopup.indexOfSelectedItem != 0;
    if (!on)
    {
        if (poseShown)
        {
            poseShown = NO;
            [self updatePreviewArtwork];
        }
        return;
    }
    poseShown = YES;
    NSMutableArray<NSString *> * keys = [NSMutableArray array];
    for (NSXMLElement * element in targets)
    {
        [keys addObject:[self keyOfElement:element] ?: @""];
    }
    NSDictionary * values = @{@"rot": @([self poseValueForKey:@"rot"]), @"x": @([self poseValueForKey:@"x"]), @"y": @([self poseValueForKey:@"y"]),
            @"s": @([self poseValueForKey:@"s"]), @"op": @([self poseValueForKey:@"op"])};
    __weak AnimationHelperWindowController * weakSelf = self;
    [self centersForKeys:keys sum:YES completion:^(NSArray * centers, NSArray * pivots) {
        NSMutableDictionary * payload = [values mutableCopy];
        payload[@"on"] = @YES;
        payload[@"ids"] = keys;
        payload[@"centers"] = centers;
        [weakSelf runPreviewScript:@"setPose" payload:payload];
    }];
}

- (void)usePoseAsFrom:(id)sender { [self usePoseForKey:@"from"]; }
- (void)usePoseAsTo:(id)sender { [self usePoseForKey:@"to"]; }

// copies the pose value that matches the selected animation into its From or To
- (void)usePoseForKey:(NSString *)key
{
    NSMutableDictionary * animation = [self selectedAnimation];
    if (animation == nil)
    {
        [self setStatus:@"Select an animation in the list first."];
        return;
    }
    NSString * kind = animation[@"kind"];
    NSString * value = nil;
    if ([kind isEqualToString:@"transform"])
    {
        NSString * ttype = animation[@"ttype"];
        if ([ttype isEqualToString:@"rotate"]) { value = Num([self poseValueForKey:@"rot"]); }
        else if ([ttype isEqualToString:@"scale"]) { value = Num([self poseValueForKey:@"s"]); }
        else if ([ttype isEqualToString:@"translate"]) { value = [NSString stringWithFormat:@"%@ %@", Num([self poseValueForKey:@"x"]), Num([self poseValueForKey:@"y"])]; }
    }
    else if ([kind isEqualToString:@"animate"] && [[Trim(animation[@"attr"]) lowercaseString] isEqualToString:@"opacity"])
    {
        value = Num([self poseValueForKey:@"op"]);
    }
    if (value == nil)
    {
        [self setStatus:@"This animation has no matching pose control. Rotate, move, scale and opacity animations do."];
        return;
    }
    animation[key] = value;
    [self rebuildSettings];
    [self updatePreview];
    [self setStatus:[NSString stringWithFormat:@"Set %@ of the selected animation to %@.", [key isEqualToString:@"from"] ? @"From" : @"To", value]];
}

#pragma mark - moving a pivot in the preview

- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message
{
    if (![message.body isKindOfClass:[NSDictionary class]])
    {
        return;
    }
    NSDictionary * body = message.body;
    NSString * key = [body[@"k"] isKindOfClass:[NSString class]] ? body[@"k"] : nil;
    double x = round([body[@"x"] doubleValue] * 10.0) / 10.0;
    double y = round([body[@"y"] doubleValue] * 10.0) / 10.0;
    if ([key isEqualToString:@"*"])
    {
        self.pivotXField.stringValue = Num(x);
        self.pivotYField.stringValue = Num(y);
        [self updatePreview];
        [self setStatus:[NSString stringWithFormat:@"Pivot moved to %@, %@.", Num(x), Num(y)]];
    }
    else if (key != nil)
    {
        NSXMLElement * element = [self elementForKey:key];
        if (element != nil)
        {
            [element removeAttributeForName:@"data-pivot"];
            [element addAttribute:[NSXMLNode attributeWithName:@"data-pivot" stringValue:[NSString stringWithFormat:@"%@ %@", Num(x), Num(y)]]];
            workDirty = YES;
            [self updatePreviewArtwork];
            [self setStatus:[NSString stringWithFormat:@"Moved the pivot of %@ to %@, %@. Animations attached from now on use it; ones already attached keep their old pivot.",
                    [self rowTitleForElement:element], Num(x), Num(y)]];
        }
    }
}

#pragma mark - examples

- (void)exampleChosen:(NSPopUpButton *)sender
{
    NSInteger index = sender.indexOfSelectedItem;
    [sender selectItemAtIndex:0];
    if (index == 1 || index == 2)
    {
        [self loadArmAnimated:(index == 2)];
    }
}

- (void)loadArmAnimated:(BOOL)animated
{
    NSString * markup = ExampleArmMarkup(animated);
    // keep the ids unique within the drawing, in case the example was added before
    NSMutableSet * used = [NSMutableSet set];
    for (NSXMLNode * node in [((MacSVGDocument *)self.documentWindowController.document).svgXmlDocument nodesForXPath:@"//@id" error:NULL])
    {
        [used addObject:node.stringValue];
    }
    NSRegularExpression * idPattern = [NSRegularExpression regularExpressionWithPattern:@"id=\"([^\"]+)\"" options:0 error:NULL];
    NSString * suffix = @"";
    for (NSInteger n = 2; n < 1000; n++)
    {
        BOOL clash = NO;
        for (NSTextCheckingResult * match in [idPattern matchesInString:markup options:0 range:NSMakeRange(0, markup.length)])
        {
            NSString * name = [markup substringWithRange:[match rangeAtIndex:1]];
            if ([used containsObject:[name stringByAppendingString:suffix]])
            {
                clash = YES;
            }
        }
        if (!clash)
        {
            break;
        }
        suffix = [NSString stringWithFormat:@"%ld", (long)n];
    }
    if (suffix.length > 0)
    {
        markup = [idPattern stringByReplacingMatchesInString:markup options:0 range:NSMakeRange(0, markup.length) withTemplate:[NSString stringWithFormat:@"id=\"$1%@\"", suffix]];
    }
    NSXMLElement * arm = [self elementFromMarkup:markup];
    if (arm == nil)
    {
        [self setStatus:@"The example could not be loaded."];
        return;
    }
    workRoot = [NSXMLElement elementWithName:@"g"];
    originals = @[];
    [self tagKeysIn:arm];
    [workRoot addChild:arm];
    workDirty = YES;
    [self.pivotPopup selectItemAtIndex:3];
    [self updatePivotDetailVisibility];
    [self.previewSourcePopup selectItemAtIndex:1];
    [self refreshWorkingCopyViews];
    if (animated)
    {
        [self setStatus:@"Loaded the swinging arm. Its animations are the ↻ rows: highlight a group to see its pivot, drag the marker, and attach more. Apply to Drawing adds the arm to the drawing."];
    }
    else
    {
        [self setStatus:@"Loaded the jointed arm. Highlight a group such as elbow, add an animation on the left, and attach it: each group turns about its own pivot. Apply to Drawing adds the arm to the drawing."];
    }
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

#pragma mark - the drawing and its selection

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
    NSMutableArray * indexes = [NSMutableArray array];
    for (NSUInteger i = 0; i < all.count; i++)
    {
        NSXMLElement * element = all[i];
        if ((id)element == [NSNull null] || element == [self documentRoot] || IsAnimationNode(element))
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

- (NSArray<NSXMLElement *> *)selectedXMLElements
{
    NSMutableArray * elements = [NSMutableArray array];
    SelectedElementsManager * manager = self.documentWindowController.svgXMLDOMSelectionManager.selectedElementsManager;
    for (NSNumber * index in [self selectedManagerIndexes])
    {
        NSXMLElement * element = [manager xmlElementAtIndex:index.unsignedIntegerValue];
        if (element != nil)
        {
            [elements addObject:element];
        }
    }
    return elements;
}

- (BOOL)element:(NSXMLElement *)element isInArray:(NSArray<NSXMLElement *> *)array
{
    return [array indexOfObjectIdenticalTo:element] != NSNotFound;
}

#pragma mark - the working copy

- (NSArray<NSXMLElement *> *)elementChildrenOf:(NSXMLElement *)parent
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSXMLNode * child in parent.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [result addObject:child];
        }
    }
    return result;
}

- (NSString *)keyOfElement:(NSXMLElement *)element
{
    return [element attributeForName:@"data-ah"].stringValue;
}

// every drawing element in the working copy carries a key, which the preview uses to find it
- (void)tagKeysIn:(NSXMLElement *)element
{
    if (!IsAnimationNode(element))
    {
        nextKey++;
        [element removeAttributeForName:@"data-ah"];
        [element addAttribute:[NSXMLNode attributeWithName:@"data-ah" stringValue:[NSString stringWithFormat:@"%ld", (long)nextKey]]];
    }
    for (NSXMLElement * child in [self elementChildrenOf:element])
    {
        [self tagKeysIn:child];
    }
}

- (void)stripWorkingAttributesFrom:(NSXMLElement *)element
{
    [element removeAttributeForName:@"data-ah"];
    [element removeAttributeForName:@"data-pivot"];
    for (NSXMLElement * child in [self elementChildrenOf:element])
    {
        [self stripWorkingAttributesFrom:child];
    }
}

- (NSXMLElement *)elementFromMarkup:(NSString *)markup
{
    NSString * wrapped = [NSString stringWithFormat:@"<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\">%@</svg>", markup];
    NSXMLDocument * parsed = [[NSXMLDocument alloc] initWithXMLString:wrapped options:0 error:NULL];
    NSXMLElement * element = [self elementChildrenOf:parsed.rootElement].firstObject;
    [element detach];
    return element;
}

- (NSXMLElement *)elementForKey:(NSString *)key
{
    if (key.length == 0)
    {
        return nil;
    }
    NSArray * found = [workRoot nodesForXPath:[NSString stringWithFormat:@".//*[@data-ah='%@']", key] error:NULL];
    return found.firstObject;
}

- (void)loadWorkingCopyFromElements:(NSArray<NSXMLElement *> *)elements
{
    workRoot = [NSXMLElement elementWithName:@"g"];
    originals = [elements copy];
    for (NSXMLElement * element in elements)
    {
        NSXMLElement * copy = [element copy];
        [self tagKeysIn:copy];
        [workRoot addChild:copy];
    }
    workDirty = NO;
    if (elements.count > 0 && self.previewSourcePopup.indexOfSelectedItem == 0)
    {
        [self.previewSourcePopup selectItemAtIndex:1];
    }
    [self refreshWorkingCopyViews];
}

- (void)loadWorkingCopyFromSelection
{
    NSArray<NSXMLElement *> * selected = [self selectedXMLElements];
    BOOL sameParent = YES;
    for (NSXMLElement * element in selected)
    {
        if (element.parent != selected.firstObject.parent)
        {
            sameParent = NO;
        }
    }
    if (sameParent)
    {
        selected = [selected sortedArrayUsingComparator:^NSComparisonResult(NSXMLElement * a, NSXMLElement * b) {
            return [@(a.index) compare:@(b.index)];
        }];
    }
    [self loadWorkingCopyFromElements:selected];
}

// the working copy changed by the user's action
- (void)workingCopyChanged
{
    workDirty = YES;
    [self refreshWorkingCopyViews];
}

- (void)refreshWorkingCopyViews
{
    [self reloadOutlineKeepingSelection];
    [self refreshPivotElementPopup];
    [self updatePreviewArtwork];
    [self refreshButtons];
}

- (void)reloadOutlineKeepingSelection
{
    NSMutableArray<NSString *> * keys = [NSMutableArray array];
    for (NSXMLElement * element in [self highlightedElements])
    {
        NSString * key = [self keyOfElement:element];
        if (key != nil)
        {
            [keys addObject:key];
        }
    }
    [self.rigOutline reloadData];
    [self.rigOutline expandItem:nil expandChildren:YES];
    NSMutableIndexSet * rows = [NSMutableIndexSet indexSet];
    for (NSString * key in keys)
    {
        NSXMLElement * element = [self elementForKey:key];
        NSInteger row = element ? [self.rigOutline rowForItem:element] : -1;
        if (row >= 0)
        {
            [rows addIndex:(NSUInteger)row];
        }
    }
    [self.rigOutline selectRowIndexes:rows byExtendingSelection:NO];
}

- (void)selectElementsInOutline:(NSArray<NSXMLElement *> *)elements
{
    NSMutableIndexSet * rows = [NSMutableIndexSet indexSet];
    for (NSXMLElement * element in elements)
    {
        NSInteger row = [self.rigOutline rowForItem:element];
        if (row >= 0)
        {
            [rows addIndex:(NSUInteger)row];
        }
    }
    [self.rigOutline selectRowIndexes:rows byExtendingSelection:NO];
}

- (NSArray<NSXMLElement *> *)highlightedElements
{
    NSMutableArray * result = [NSMutableArray array];
    [self.rigOutline.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger row, BOOL * stop) {
        id item = [self.rigOutline itemAtRow:(NSInteger)row];
        if (item != nil)
        {
            [result addObject:item];
        }
    }];
    return result;
}

- (NSArray<NSXMLElement *> *)highlightedTargets
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSXMLElement * element in [self highlightedElements])
    {
        if (!IsAnimationNode(element))
        {
            [result addObject:element];
        }
    }
    return result;
}

// those among the elements that are not inside another one of them
- (NSArray<NSXMLElement *> *)outermostAmong:(NSArray<NSXMLElement *> *)elements
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSXMLElement * element in elements)
    {
        BOOL inside = NO;
        for (NSXMLNode * ancestor = element.parent; ancestor != nil; ancestor = ancestor.parent)
        {
            if ([elements indexOfObjectIdenticalTo:(NSXMLElement *)ancestor] != NSNotFound)
            {
                inside = YES;
                break;
            }
        }
        if (!inside)
        {
            [result addObject:element];
        }
    }
    return result;
}

- (void)flattenDrawingElementsIn:(NSXMLElement *)parent depth:(NSUInteger)depth into:(NSMutableArray *)list
{
    for (NSXMLElement * child in [self elementChildrenOf:parent])
    {
        if (!IsAnimationNode(child))
        {
            [list addObject:@[child, @(depth)]];
            [self flattenDrawingElementsIn:child depth:depth + 1 into:list];
        }
    }
}

- (void)refreshPivotElementPopup
{
    NSString * keepKey = (self.pivotElementPopup.indexOfSelectedItem >= 0 && self.pivotElementPopup.indexOfSelectedItem < (NSInteger)pivotKeys.count) ?
            pivotKeys[self.pivotElementPopup.indexOfSelectedItem] : nil;
    NSMutableArray * flat = [NSMutableArray array];
    [self flattenDrawingElementsIn:workRoot depth:0 into:flat];
    NSMutableArray * keys = [NSMutableArray array];
    [self.pivotElementPopup removeAllItems];
    for (NSArray * entry in flat)
    {
        NSXMLElement * element = entry[0];
        NSString * indent = [@"" stringByPaddingToLength:[entry[1] unsignedIntegerValue] * 2 withString:@" " startingAtIndex:0];
        [self.pivotElementPopup addItemWithTitle:[NSString stringWithFormat:@"%@%@", indent, [self rowTitleForElement:element]]];
        [keys addObject:[self keyOfElement:element] ?: @""];
    }
    pivotKeys = keys;
    NSUInteger keep = keepKey ? [keys indexOfObject:keepKey] : NSNotFound;
    if (keep != NSNotFound)
    {
        [self.pivotElementPopup selectItemAtIndex:(NSInteger)keep];
    }
}

- (NSString *)rowTitleForElement:(NSXMLElement *)element
{
    NSString * name = element.localName ?: element.name;
    if (IsAnimationName(name))
    {
        NSString * detail = [element attributeForName:@"type"].stringValue ?: [element attributeForName:@"attributeName"].stringValue ?: @"";
        if ([name isEqualToString:@"animateMotion"])
        {
            detail = @"path";
        }
        return [NSString stringWithFormat:@"↻ %@ %@", name, detail];
    }
    NSString * elementID = [element attributeForName:@"id"].stringValue;
    return elementID.length ? [NSString stringWithFormat:@"%@  “%@”", name, elementID] : name;
}

- (void)refreshButtons
{
    NSArray<NSXMLElement *> * highlighted = [self highlightedElements];
    NSArray<NSXMLElement *> * targets = [self highlightedTargets];
    BOOL anyGroup = NO;
    for (NSXMLElement * element in targets)
    {
        if ([(element.localName ?: element.name) isEqualToString:@"g"])
        {
            anyGroup = YES;
        }
    }
    BOOL anyAnimation = (highlighted.count > targets.count);
    self.attachButton.enabled = (targets.count > 0 && animations.count > 0);
    self.groupButton.enabled = (targets.count > 0);
    self.ungroupButton.enabled = anyGroup;
    self.deleteAnimationButton.enabled = anyAnimation;
    self.loadButton.enabled = ([self selectedXMLElements].count > 0);
    self.applyButton.enabled = ([self elementChildrenOf:workRoot].count > 0);
}

#pragma mark - the outline

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item
{
    return (NSInteger)[self elementChildrenOf:item ?: workRoot].count;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item
{
    return [self elementChildrenOf:item ?: workRoot][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item
{
    return [self elementChildrenOf:item].count > 0;
}

// the element as XML, as in the main window's outline: its own tag and attributes with child elements shown as an ellipsis
// (the helper's own working attributes are left out, since they are not part of the drawing)
- (NSString *)toolTipXMLForElement:(NSXMLElement *)element
{
    NSXMLElement * copy = [element copy];
    for (NSString * name in @[@"data-ah", @"data-pivot"])
    {
        [copy removeAttributeForName:name];
    }
    NSInteger removedChildren = 0;
    for (NSXMLNode * child in [copy.children copy])
    {
        if (child.kind != NSXMLTextKind)
        {
            [child detach];
            removedChildren++;
        }
    }
    if (removedChildren > 0)
    {
        NSXMLNode * ellipsis = [[NSXMLNode alloc] initWithKind:NSXMLTextKind];
        ellipsis.stringValue = @" … ";
        [copy addChild:ellipsis];
    }
    return copy.XMLString;
}

- (NSView *)outlineView:(NSOutlineView *)outlineView viewForTableColumn:(NSTableColumn *)tableColumn item:(id)item
{
    NSTextField * field = [NSTextField labelWithString:[self rowTitleForElement:item]];
    field.lineBreakMode = NSLineBreakByTruncatingTail;
    field.toolTip = [self toolTipXMLForElement:item];
    if (IsAnimationNode(item))
    {
        field.textColor = NSColor.secondaryLabelColor;
    }
    return field;
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification
{
    [self refreshButtons];
    [self updatePreview];
}

- (id<NSPasteboardWriting>)outlineView:(NSOutlineView *)outlineView pasteboardWriterForItem:(id)item
{
    if (IsAnimationNode(item))
    {
        return nil;
    }
    NSPasteboardItem * pasteboardItem = [[NSPasteboardItem alloc] init];
    [pasteboardItem setString:[self keyOfElement:item] ?: @"" forType:RigPasteboardType];
    return pasteboardItem;
}

- (void)outlineView:(NSOutlineView *)outlineView draggingSession:(NSDraggingSession *)session willBeginAtPoint:(NSPoint)screenPoint forItems:(NSArray *)draggedItems
{
    draggedElements = [self outermostAmong:draggedItems];
}

- (void)outlineView:(NSOutlineView *)outlineView draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)screenPoint operation:(NSDragOperation)operation
{
    draggedElements = nil;
}

- (NSDragOperation)outlineView:(NSOutlineView *)outlineView validateDrop:(id<NSDraggingInfo>)info proposedItem:(id)item proposedChildIndex:(NSInteger)index
{
    if (draggedElements.count == 0)
    {
        return NSDragOperationNone;
    }
    NSXMLElement * target = item ?: workRoot;
    if (item != nil && (IsAnimationNode(item) || !CanHoldGroupedElements(item)))
    {
        return NSDragOperationNone;
    }
    for (NSXMLElement * dragged in draggedElements)
    {
        for (NSXMLNode * node = target; node != nil; node = node.parent)
        {
            if (node == dragged)
            {
                return NSDragOperationNone;
            }
        }
    }
    if (item == nil && index == NSOutlineViewDropOnItemIndex)
    {
        [outlineView setDropItem:nil dropChildIndex:(NSInteger)[self elementChildrenOf:workRoot].count];
    }
    return NSDragOperationMove;
}

- (BOOL)outlineView:(NSOutlineView *)outlineView acceptDrop:(id<NSDraggingInfo>)info item:(id)item childIndex:(NSInteger)index
{
    NSXMLElement * target = item ?: workRoot;
    NSArray<NSXMLElement *> * moving = [draggedElements copy];
    NSArray<NSXMLElement *> * siblings = [self elementChildrenOf:target];
    NSXMLElement * reference = nil;
    if (index >= 0)
    {
        for (NSInteger i = index; i < (NSInteger)siblings.count; i++)
        {
            if (![self element:siblings[(NSUInteger)i] isInArray:moving])
            {
                reference = siblings[(NSUInteger)i];
                break;
            }
        }
    }
    for (NSXMLElement * element in moving)
    {
        [element detach];
    }
    NSUInteger position = reference ? reference.index : target.childCount;
    for (NSXMLElement * element in moving)
    {
        [target insertChild:element atIndex:position++];
    }
    [self workingCopyChanged];
    [self selectElementsInOutline:moving];
    [self setStatus:[NSString stringWithFormat:@"Moved %lu row%@. Apply to Drawing puts the working copy back into the drawing.",
            (unsigned long)moving.count, moving.count == 1 ? @"" : @"s"]];
    return YES;
}

#pragma mark - grouping, ungrouping and deleting animations

- (void)useSelectionTapped:(id)sender
{
    if ([self selectedXMLElements].count == 0)
    {
        [self setStatus:@"Select elements in the drawing first."];
        return;
    }
    [self loadWorkingCopyFromSelection];
    [self setStatus:@"Loaded the selected elements into the working copy."];
}

- (void)groupTapped:(id)sender
{
    NSArray<NSXMLElement *> * picked = [self outermostAmong:[self highlightedTargets]];
    if (picked.count == 0)
    {
        [self setStatus:@"Highlight the rows to group first."];
        return;
    }
    NSXMLElement * parent = (NSXMLElement *)picked.firstObject.parent;
    for (NSXMLElement * element in picked)
    {
        if (element.parent != parent)
        {
            [self setStatus:@"To group them, the highlighted rows must be in the same parent. Drag them together first."];
            return;
        }
    }
    NSArray<NSXMLElement *> * sorted = [picked sortedArrayUsingComparator:^NSComparisonResult(NSXMLElement * a, NSXMLElement * b) {
        return [@(a.index) compare:@(b.index)];
    }];
    NSString * groupID = [self uniqueIDFromName:self.groupIdField.stringValue];
    NSXMLElement * group = [self elementFromMarkup:[NSString stringWithFormat:@"<g id=\"%@\"/>", groupID]];
    [self tagKeysIn:group];
    [parent insertChild:group atIndex:sorted.firstObject.index];
    for (NSXMLElement * element in sorted)
    {
        [element detach];
        [group addChild:element];
    }
    [self workingCopyChanged];
    [self selectElementsInOutline:@[group]];
    self.groupIdField.stringValue = [self uniqueIDFromName:groupID];
    [self setStatus:[NSString stringWithFormat:@"Grouped %lu row%@ in “%@”. Highlight it and attach animations, or group it again for another level.",
            (unsigned long)sorted.count, sorted.count == 1 ? @"" : @"s", groupID]];
}

- (void)ungroupTapped:(id)sender
{
    NSMutableArray<NSXMLElement *> * groups = [NSMutableArray array];
    for (NSXMLElement * element in [self highlightedTargets])
    {
        if ([(element.localName ?: element.name) isEqualToString:@"g"])
        {
            [groups addObject:element];
        }
    }
    if (groups.count == 0)
    {
        [self setStatus:@"Highlight a group to ungroup."];
        return;
    }
    // check them all before changing any
    for (NSXMLElement * group in groups)
    {
        NSString * label = [group attributeForName:@"id"].stringValue ?: @"the group";
        for (NSXMLElement * child in [self elementChildrenOf:group])
        {
            if (IsAnimationNode(child))
            {
                [self setStatus:[NSString stringWithFormat:@"“%@” has animation elements. Highlight them and use Delete Animation first.", label]];
                return;
            }
        }
        for (NSXMLNode * attribute in group.attributes)
        {
            if (![@[@"id", @"transform", @"data-ah"] containsObject:attribute.name])
            {
                [self setStatus:[NSString stringWithFormat:@"“%@” has the attribute %@, which its contents inherit, so it cannot be ungrouped here.", label, attribute.name]];
                return;
            }
        }
    }
    NSMutableArray<NSXMLElement *> * moved = [NSMutableArray array];
    for (NSXMLElement * group in groups)
    {
        NSXMLElement * parent = (NSXMLElement *)group.parent;
        NSUInteger position = group.index;
        NSString * transform = [group attributeForName:@"transform"].stringValue;
        for (NSXMLNode * child in [group.children copy])
        {
            [child detach];
            if (child.kind == NSXMLElementKind && transform.length > 0)
            {
                NSXMLElement * element = (NSXMLElement *)child;
                NSString * own = [element attributeForName:@"transform"].stringValue;
                NSString * combined = own.length ? [NSString stringWithFormat:@"%@ %@", transform, own] : transform;
                [element removeAttributeForName:@"transform"];
                [element addAttribute:[NSXMLNode attributeWithName:@"transform" stringValue:combined]];
            }
            [parent insertChild:child atIndex:position++];
            if (child.kind == NSXMLElementKind)
            {
                [moved addObject:(NSXMLElement *)child];
            }
        }
        [group detach];
    }
    [self workingCopyChanged];
    [self selectElementsInOutline:moved];
    [self setStatus:[NSString stringWithFormat:@"Ungrouped %lu group%@.", (unsigned long)groups.count, groups.count == 1 ? @"" : @"s"]];
}

- (void)deleteAnimationTapped:(id)sender
{
    NSMutableArray<NSXMLElement *> * doomed = [NSMutableArray array];
    for (NSXMLElement * element in [self highlightedElements])
    {
        if (IsAnimationNode(element))
        {
            [doomed addObject:element];
        }
    }
    if (doomed.count == 0)
    {
        [self setStatus:@"Highlight animation rows (marked ↻) to delete."];
        return;
    }
    for (NSXMLElement * element in doomed)
    {
        [element detach];
    }
    [self workingCopyChanged];
    [self setStatus:[NSString stringWithFormat:@"Deleted %lu animation element%@ from the working copy.", (unsigned long)doomed.count, doomed.count == 1 ? @"" : @"s"]];
}

#pragma mark - the preview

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

- (NSString *)workingCopyMarkup
{
    NSMutableString * art = [NSMutableString string];
    for (NSXMLElement * element in [self elementChildrenOf:workRoot])
    {
        [art appendString:element.XMLString];
    }
    return art;
}

- (void)sendArtwork
{
    BOOL haveWork = ([self elementChildrenOf:workRoot].count > 0);
    [self.previewSourcePopup itemAtIndex:1].enabled = haveWork;
    [self.previewSourcePopup itemAtIndex:2].enabled = haveWork;
    if (!haveWork && self.previewSourcePopup.indexOfSelectedItem > 0)
    {
        [self.previewSourcePopup selectItemAtIndex:0];
    }

    NSDictionary * payload;
    if (self.previewSourcePopup.indexOfSelectedItem == 0)
    {
        payload = @{@"viewBox": @"0 0 300 220", @"defs": @"", @"art": SampleArtwork};
    }
    else
    {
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
        NSString * viewBox = (originals.count == 0) ? @"0 0 320 220" : [self documentViewBox];
        payload = @{@"viewBox": viewBox, @"defs": defs, @"art": [self workingCopyMarkup]};
    }
    [self runPreviewScript:@"setArt" payload:payload];
}

- (void)updatePreviewArtwork
{
    [self sendArtwork];
    [self sendPendingToPreview];
}

- (void)previewSourceChanged:(id)sender
{
    [self updatePreviewArtwork];
}

- (void)setPreviewPaused:(BOOL)paused
{
    previewPaused = paused;
    self.pauseButton.image = [MacSVGDocumentWindowController playPauseButtonImageShowingPause:!paused];
}

- (void)togglePause:(id)sender
{
    [self setPreviewPaused:!previewPaused];
    [self runPreviewScript:@"pauseAnim" payload:@{@"p": @(previewPaused)}];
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

- (void)restPoseChanged:(id)sender
{
    BOOL rest = (self.restPoseCheckbox.state == NSControlStateValueOn);
    [self runPreviewScript:@"hold" payload:@{@"h": @(rest)}];
    if (!rest)
    {
        // the animations were taken out of the preview; send the artwork again
        [self updatePreviewArtwork];
    }
}

- (void)updatePreview
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(sendPendingToPreview) object:nil];
    [self performSelector:@selector(sendPendingToPreview) withObject:nil afterDelay:0.15];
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

// the center or pivot for each element key, worked out in the preview, which has the elements laid out
- (void)centersForKeys:(NSArray<NSString *> *)keys sum:(BOOL)sum completion:(void (^)(NSArray * targets, NSArray * pivots))completion
{
    NSInteger pivotIndex = self.pivotElementPopup.indexOfSelectedItem;
    NSString * pivotKey = (pivotIndex >= 0 && pivotIndex < (NSInteger)pivotKeys.count) ? pivotKeys[(NSUInteger)pivotIndex] : @"";
    NSDictionary * options = @{@"mode": @(self.pivotPopup.indexOfSelectedItem), @"px": @(self.pivotXField.doubleValue),
            @"py": @(self.pivotYField.doubleValue), @"pivotKey": pivotKey, @"sum": @(sum), @"ids": keys};
    NSData * json = [NSJSONSerialization dataWithJSONObject:options options:0 error:NULL];
    NSString * literal = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    NSString * script = [NSString stringWithFormat:@"JSON.stringify(centersFor(%@))", literal];
    [self.previewView evaluateJavaScript:script completionHandler:^(id result, NSError * error) {
        if (![result isKindOfClass:[NSString class]])
        {
            completion(@[], @[]);
            return;
        }
        NSDictionary * centers = [NSJSONSerialization JSONObjectWithData:[(NSString *)result dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
        completion(centers[@"targets"] ?: @[], centers[@"pivots"] ?: @[]);
    }];
}

- (NSArray<NSString *> *)markupForCenter:(id)center
{
    double cx = ([center isKindOfClass:[NSArray class]] && [center count] > 0 && [center[0] isKindOfClass:[NSNumber class]]) ? [center[0] doubleValue] : 0.0;
    double cy = ([center isKindOfClass:[NSArray class]] && [center count] > 1 && [center[1] isKindOfClass:[NSNumber class]]) ? [center[1] doubleValue] : 0.0;
    return [self allMarkupForCenterX:cx centerY:cy];
}

// shows the animations that are about to be attached, on the highlighted rows, and the pivot markers
- (void)sendPendingToPreview
{
    if (!previewLoaded)
    {
        return;
    }
    NSInteger source = self.previewSourcePopup.indexOfSelectedItem;
    BOOL poseOn = (self.poseCheckbox.state == NSControlStateValueOn);
    NSMutableArray<NSString *> * keys = [NSMutableArray array];
    if (source == 0 && animations.count > 0)
    {
        [keys addObjectsFromArray:@[@"s0", @"s1", @"s2", @"s3"]];
    }
    else if (source == 1)
    {
        for (NSXMLElement * element in [self highlightedTargets])
        {
            [keys addObject:[self keyOfElement:element] ?: @""];
        }
    }
    if (keys.count == 0)
    {
        [self runPreviewScript:@"setPending" payload:@{@"items": @{}, @"pivots": @[]}];
        [self sendPose];
        return;
    }
    BOOL showAnimations = (animations.count > 0 && !poseOn);
    __weak AnimationHelperWindowController * weakSelf = self;
    [self centersForKeys:keys sum:[self anyAnimationAddsToTransform] completion:^(NSArray * targets, NSArray * pivots) {
        AnimationHelperWindowController * strongSelf = weakSelf;
        if (strongSelf == nil)
        {
            return;
        }
        NSMutableDictionary * items = [NSMutableDictionary dictionary];
        for (NSUInteger i = 0; showAnimations && i < keys.count && i < targets.count; i++)
        {
            items[keys[i]] = [strongSelf markupForCenter:targets[i]];
        }
        [strongSelf runPreviewScript:@"setPending" payload:@{@"items": items, @"pivots": pivots}];
        [strongSelf sendPose];
    }];
}

// go to start, previous frame, pause or play, next frame: the same controls as the main window's timeline
- (NSStackView *)makeTransportRow
{
    NSButton * startButton = [MacSVGDocumentWindowController transportButtonWithSymbol:@"backward.end.fill"
            toolTip:@"Go to the start of the animation" target:self action:@selector(goToStart:)];
    NSButton * previousButton = [MacSVGDocumentWindowController transportButtonWithSymbol:@"backward.frame.fill"
            toolTip:@"Previous frame" target:self action:@selector(previousFrame:)];
    self.pauseButton = [MacSVGDocumentWindowController transportButtonWithSymbol:@"pause.fill"
            toolTip:@"Pause or resume the animation" target:self action:@selector(togglePause:)];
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
        [strongSelf.previewView evaluateJavaScript:@"document.getElementById('s').getCurrentTime()" completionHandler:^(id result, NSError * error) {
            if ([result isKindOfClass:[NSNumber class]])
            {
                weakSelf.timeLabel.stringValue = [NSString stringWithFormat:@"%.2f s", [result doubleValue]];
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
}

#pragma mark - using the animation

- (void)windowBecameKey:(NSNotification *)notification
{
    [self refreshSelectionState];
}

- (void)refreshSelectionState
{
    NSArray<NSXMLElement *> * selected = [self selectedXMLElements];
    // a selection made of some of the elements already loaded (for example after Apply to Drawing) changes nothing
    BOOL withinLoaded = YES;
    for (NSXMLElement * element in selected)
    {
        if ([originals indexOfObjectIdenticalTo:element] == NSNotFound)
        {
            withinLoaded = NO;
        }
    }
    if (selected.count > 0 && !withinLoaded)
    {
        if (!workDirty)
        {
            [self loadWorkingCopyFromSelection];
        }
        else
        {
            [self setStatus:@"The selection in the drawing has changed. Use Selection loads it, replacing your edits here."];
        }
    }
    [self refreshButtons];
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
    self.pivotDetailRow.hidden = (mode == 0 || mode == 3);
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
    for (NSXMLNode * node in [workRoot nodesForXPath:@".//@id" error:NULL])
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

#pragma mark - attaching animations and applying the working copy

- (void)attachTapped:(id)sender
{
    NSArray<NSXMLElement *> * targets = [self highlightedTargets];
    if (animations.count == 0)
    {
        [self setStatus:@"Add at least one animation to the list first."];
        return;
    }
    if (targets.count == 0)
    {
        [self setStatus:@"Highlight the rows to animate in the working copy first."];
        return;
    }
    if (!previewLoaded)
    {
        [self setStatus:@"The preview is still loading. Try again in a moment."];
        return;
    }
    // the preview must hold the working copy, because it measures the elements
    if (self.previewSourcePopup.indexOfSelectedItem == 0)
    {
        [self.previewSourcePopup selectItemAtIndex:1];
    }
    [self sendArtwork];

    NSMutableArray<NSString *> * keys = [NSMutableArray array];
    for (NSXMLElement * element in targets)
    {
        [keys addObject:[self keyOfElement:element] ?: @""];
    }
    __weak AnimationHelperWindowController * weakSelf = self;
    [self centersForKeys:keys sum:[self anyAnimationAddsToTransform] completion:^(NSArray * centers, NSArray * pivots) {
        AnimationHelperWindowController * strongSelf = weakSelf;
        if (strongSelf == nil)
        {
            return;
        }
        NSUInteger added = 0;
        for (NSUInteger i = 0; i < targets.count && i < centers.count; i++)
        {
            for (NSString * markup in [strongSelf markupForCenter:centers[i]])
            {
                NSXMLElement * animation = [strongSelf elementFromMarkup:markup];
                if (animation != nil)
                {
                    [targets[i] addChild:animation];
                    added++;
                }
            }
        }
        [strongSelf workingCopyChanged];
        [strongSelf.rigOutline deselectAll:nil];
        [strongSelf setStatus:[NSString stringWithFormat:@"Attached %lu animation element%@ to %lu row%@, which are now playing in the preview. Apply to Drawing puts them into the drawing.",
                (unsigned long)added, added == 1 ? @"" : @"s", (unsigned long)targets.count, targets.count == 1 ? @"" : @"s"]];
    }];
}

- (void)applyToDrawing:(id)sender
{
    MacSVGDocument * document = (MacSVGDocument *)self.documentWindowController.document;
    if (document == nil)
    {
        [self setStatus:@"The document has been closed."];
        return;
    }
    NSString * busy = [MCPDocumentEditor reasonAgainstEditingDocument:document];
    if (busy != nil)
    {
        [self setStatus:busy];
        return;
    }
    NSArray<NSXMLElement *> * top = [self elementChildrenOf:workRoot];
    if (top.count == 0)
    {
        [self setStatus:@"The working copy is empty. Select elements in the drawing and use Use Selection."];
        return;
    }
    // Undo and Redo put new objects for the same elements into the drawing
    NSArray<NSXMLElement *> * present = [document xmlElementsWithSameMacsvgids:originals];
    if (present.count == originals.count)
    {
        originals = present;
    }
    // with no originals the working copy is new, such as the example, and goes at the end of the drawing
    NSXMLElement * parent = (originals.count == 0) ? [self documentRoot] : (NSXMLElement *)originals.firstObject.parent;
    for (NSXMLElement * original in originals)
    {
        if (original.parent == nil)
        {
            [self setStatus:@"The elements this working copy came from are no longer in the drawing. Use Selection to start again."];
            return;
        }
        if (original.parent != parent)
        {
            [self setStatus:@"The elements came from different parents, so they cannot be put back together. Select elements that are side by side."];
            return;
        }
    }
    if (!workDirty)
    {
        [self setStatus:@"There are no changes to apply yet."];
        return;
    }

    NSUInteger position = (originals.count == 0) ? parent.childCount : NSUIntegerMax;
    for (NSXMLElement * original in originals)
    {
        position = MIN(position, original.index);
    }
    NSMutableArray<NSXMLElement *> * copies = [NSMutableArray array];
    NSArray<NSXMLElement *> * oldElements = originals;
    NSString * problem = [MCPDocumentEditor changeDocument:document actionName:@"Animate Elements"
            inCopy:^NSString *(MacSVGDocument * changedDocument) {
        NSXMLElement * changedParent = [changedDocument xmlElementsWithSameMacsvgids:@[parent]].firstObject;
        if (changedParent == nil)
        {
            return @"The elements cannot be put into the drawing.";
        }
        for (NSXMLElement * original in [changedDocument xmlElementsWithSameMacsvgids:oldElements])
        {
            [original detach];
        }
        NSUInteger at = MIN(position, changedParent.childCount);
        for (NSXMLElement * element in top)
        {
            NSXMLElement * copy = [element copy];
            [self stripWorkingAttributesFrom:copy];
            [changedParent insertChild:copy atIndex:at++];
            [document assignNewMacsvgidsForNode:copy];
            [copies addObject:copy];
        }
        return nil;
    }];
    if (problem != nil)
    {
        [self setStatus:problem];
        return;
    }
    NSArray<NSXMLElement *> * inserted = [document xmlElementsWithSameMacsvgids:copies];

    [self.documentWindowController.svgXMLDOMSelectionManager selectXMLElement:inserted.firstObject];
    // the working copy already matches what went in, so it stays as it is and now stands for the new elements
    originals = inserted;
    workDirty = NO;
    [self refreshWorkingCopyViews];
    [self setStatus:[NSString stringWithFormat:@"Put %lu element%@ in the drawing. Turn on Animate to see them play. Undo reverses it.",
            (unsigned long)inserted.count, inserted.count == 1 ? @"" : @"s"]];
}

- (void)copyAnimationCode:(id)sender
{
    NSMutableArray<NSString *> * pieces = [NSMutableArray array];
    for (NSXMLElement * element in [self elementChildrenOf:workRoot])
    {
        NSXMLElement * copy = [element copy];
        [self stripWorkingAttributesFrom:copy];
        [pieces addObject:copy.XMLString];
    }
    NSString * what = @"the working copy";
    if (pieces.count == 0)
    {
        [pieces addObjectsFromArray:[self allMarkupForCenterX:0 centerY:0]];
        what = @"the animation elements";
    }
    NSPasteboard * pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:[pieces componentsJoinedByString:@"\n"] forType:NSPasteboardTypeString];
    [self setStatus:[NSString stringWithFormat:@"Copied %@ to the clipboard.", what]];
}

- (void)closeWindow:(id)sender
{
    [self.window close];
}

@end
