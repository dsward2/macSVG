//
//  HiddenPageClock.m
//  macSVG
//

#import "HiddenPageClock.h"
#import "ScriptNetworkPolicy.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static const double kStepsPerSecond = 60.0;     // how often requestAnimationFrame is called

// Added before the page's own scripts.  WebKit itself stops requestAnimationFrame, SMIL and CSS
// animations in a page that is not on screen, so nothing else moves them.
static NSString * const kClockScript =
        @"(function () {"
        @"  var now = 0, isStepping = false, lastID = 0, nesting = 0, timers = [], frames = [];"
        @"  var later = window.setTimeout.bind(window), realNow = performance.now.bind(performance);"
        @"  var RealDate = Date, startDate = RealDate.now(), reads = 0, stepStart = realNow(), waited = 0;"

        // A script that waits in a loop for the time to pass would never end.  What it waited is
        // kept, so that the time scripts read never goes back.
        @"  function read() {"
        @"    if (++reads > 100000) { var t = realNow(); waited += t - stepStart; stepStart = t; }"
        @"    else if (reads === 100000) { stepStart = realNow(); }"
        @"    return now + waited;"
        @"  }"
        @"  performance.now = read;"
        @"  function dateNow() { return Math.floor(startDate + read()); }"
        @"  window.Date = new Proxy(RealDate, {"
        @"    apply: function () { return new RealDate(dateNow()).toString(); },"
        @"    construct: function (target, a, newTarget) {"
        @"      return Reflect.construct(target, a.length ? a : [dateNow()], newTarget);"
        @"    },"
        @"    get: function (target, name) { return name === 'now' ? dateNow : target[name]; }"
        @"  });"
        @"  RealDate.prototype.constructor = window.Date;"
        @"  Object.defineProperty(document, 'hidden', {get: function () { return false; }});"
        @"  Object.defineProperty(document, 'visibilityState', {get: function () { return 'visible'; }});"

        // errors are reported as usual, and do not stop the clock
        @"  function call(f, a) {"
        @"    try { typeof f === 'function' ? f.apply(window, a) : (0, eval)(String(f)); }"
        @"    catch (x) { later(function () { throw x; }, 0); }"
        @"  }"

        @"  function runTimers(until) {"
        @"    for (;;) {"
        @"      var next = null;"
        @"      timers.forEach(function (t) {"
        @"        if (t.due <= until && (!next || t.due < next.due || (t.due === next.due && t.id < next.id))) { next = t; }"
        @"      });"
        @"      if (!next) { return; }"
        @"      now = Math.max(now, next.due);"
        @"      if (next.every) { next.due += next.every; } else { timers.splice(timers.indexOf(next), 1); }"
        @"      nesting = next.nesting;"
        @"      call(next.f, next.a);"
        @"      nesting = 0;"
        @"    }"
        @"  }"
        @"  function add(f, delay, repeats, a) {"
        @"    delay = Math.max(0, Number(delay) || 0);"
        @"    if (repeats || nesting >= 5) { delay = Math.max(4, delay); }"   // as in browsers
        @"    timers.push({id: ++lastID, f: f, a: a, due: now + delay, every: repeats ? delay : 0, nesting: nesting + 1});"
        // without delay, also while the clock stands still: loading and promises may depend on it
        @"    if (delay === 0 && !isStepping) { later(function () { if (!isStepping) { runTimers(now); } }, 0); }"
        @"    return lastID;"
        @"  }"
        @"  function remove(id) { timers = timers.filter(function (t) { return t.id !== id; }); }"
        @"  window.setTimeout = function (f, delay) { return add(f, delay, false, [].slice.call(arguments, 2)); };"
        @"  window.setInterval = function (f, delay) { return add(f, delay, true, [].slice.call(arguments, 2)); };"
        @"  window.clearTimeout = window.clearInterval = remove;"
        @"  window.requestAnimationFrame = function (f) { frames.push({id: ++lastID, f: f}); return lastID; };"
        @"  window.cancelAnimationFrame = function (id) {"
        @"    frames.forEach(function (c) { if (c.id === id) { c.f = null; } });"
        @"  };"

        // SMIL stays paused for WebKit.  Its time is ours plus an offset, which scripts can change.
        @"  var P = SVGSVGElement.prototype, offset = 0, isPausedByScript = false;"
        @"  var pause = P.pauseAnimations, unpause = P.unpauseAnimations, isPaused = P.animationsPaused;"
        @"  var setTime = P.setCurrentTime, getTime = P.getCurrentTime;"
        @"  function isRoot(svg) { return svg === document.documentElement; }"
        @"  P.pauseAnimations = function () { if (isRoot(this)) { isPausedByScript = true; } else { pause.call(this); } };"
        @"  P.unpauseAnimations = function () {"
        @"    if (!isRoot(this)) { unpause.call(this); }"
        @"    else if (isPausedByScript) { isPausedByScript = false; offset = getTime.call(this) - now / 1000; }"
        @"  };"
        @"  P.animationsPaused = function () { return isRoot(this) ? isPausedByScript : isPaused.call(this); };"
        @"  P.setCurrentTime = function (t) { if (isRoot(this)) { offset = t - now / 1000; } setTime.call(this, t); };"

        @"  function moveAnimations(milliseconds) {"
        @"    var svg = document.documentElement;"
        @"    if (svg && svg.setCurrentTime) {"
        @"      pause.call(svg);"
        @"      if (!isPausedByScript) { setTime.call(svg, now / 1000 + offset); }"
        @"    }"
        @"    (document.getAnimations ? document.getAnimations() : []).forEach(function (a) {"
        @"      if (a.playState === 'running') { a.currentTime = (a.currentTime || 0) + milliseconds * a.playbackRate; }"
        @"    });"
        @"  }"

        @"  Object.defineProperty(window, '__macSVGClock', {value: {"
        @"    isBusy: function () { return timers.length + frames.length > 0; },"
        @"    step: function (time, movesAnimations) {"
        @"      var last = now, due;"
        @"      isStepping = true; reads = 0;"
        @"      runTimers(time + 0.001);"      // for rounding
        @"      now = time;"
        @"      if (movesAnimations) {"
        @"        moveAnimations(time - last);"
        @"        due = frames; frames = [];"
        @"        due.forEach(function (c) { if (c.f) { call(c.f, [now + waited]); } });"
        @"      } else { offset -= (time - last) / 1000; }"
        @"      isStepping = false;"
        @"    }"
        @"  }});"
        @"})();";


@interface HiddenPageClock () <WebFrameLoadDelegate>
@property (weak) WebView * webView;
@property (strong) ScriptNetworkPolicy * networkPolicy;
@property (assign) double time;
@end


@implementation HiddenPageClock

- (instancetype)initWithWebView:(WebView *)webView networkPolicy:(ScriptNetworkPolicy *)networkPolicy
{
    self = [super init];
    if (self)
    {
        _webView = webView;
        _networkPolicy = networkPolicy;
        webView.resourceLoadDelegate = networkPolicy;
        webView.frameLoadDelegate = self;
    }
    return self;
}

- (void)webView:(WebView *)sender didClearWindowObject:(WebScriptObject *)windowObject forFrame:(WebFrame *)frame
{
    [self.networkPolicy removeFeaturesFromWindowObject:windowObject];
    if (frame == sender.mainFrame)
    {
        [windowObject evaluateWebScript:kClockScript];
    }
}

- (void)advanceToTime:(double)time
{
    [self advanceToTime:time movesAnimations:YES];
}

- (void)advanceTimersToTime:(double)time
{
    [self advanceToTime:time movesAnimations:NO];
}

// In small steps while scripts are waiting for the time to pass.  Each step is a call of its own,
// so that promises are settled in between.
- (void)advanceToTime:(double)time movesAnimations:(BOOL)movesAnimations
{
    double start = self.time;
    time = MAX(time, start);
    NSInteger count = MAX(1, (NSInteger)ceil((time - start) * kStepsPerSecond - 0.001));
    for (NSInteger i = 1; i <= count; i++)
    {
        if (i < count && ![[self.webView stringByEvaluatingJavaScriptFromString:
                @"String(window.__macSVGClock.isBusy())"] isEqualToString:@"true"])
        {
            i = count;
        }
        double next = (i == count) ? time : start + (time - start) * i / count;
        [self.webView stringByEvaluatingJavaScriptFromString:[NSString stringWithFormat:
                @"window.__macSVGClock.step(%.17g, %@)", next * 1000.0, movesAnimations ? @"true" : @"false"]];
    }
    self.time = time;
}

@end

#pragma clang diagnostic pop
