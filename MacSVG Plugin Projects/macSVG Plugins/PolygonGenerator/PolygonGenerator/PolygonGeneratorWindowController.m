//
//  PolygonGeneratorWindowController.m
//  PolygonGenerator
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import "PolygonGeneratorWindowController.h"
#import "PolygonGenerator.h"

// Order matches the items of the Shape pop-up
typedef NS_ENUM(NSInteger, PolygonGeneratorShape) {
    PolygonShape,
    StarShape,
    GearShape,
    SpiralShape,
    HexagonGridShape,
    ArrowShape,
    DoubleArrowShape,
    CrossShape,
    HeartShape
};

// The preview page. It shows the drawing area (white) and the shape in the document's own coordinates, so
// the position of the shape is visible. The view can be zoomed and panned; until it is, it fits both.
static NSString * const previewPageHTML =
@"<html><head><style>"
"html,body{margin:0;height:100%;overflow:hidden;background:#d9d9d9;font:12px -apple-system,sans-serif}"
"svg{display:block;width:100%;height:100%;cursor:grab}svg.pan{cursor:grabbing}svg.nopan{cursor:default}"
"#msg{position:absolute;left:0;right:0;top:0;padding:10px;color:#555;display:none}"
"</style></head><body><svg id='s' xmlns='http://www.w3.org/2000/svg'>"
"<rect id='doc' fill='#fff' stroke='#888' stroke-width='1' vector-effect='non-scaling-stroke'/>"
"<path id='axes' stroke='#bbb' stroke-width='1' vector-effect='non-scaling-stroke' stroke-dasharray='4 3' fill='none'/>"
"<g id='g'></g></svg><div id='msg'></div><script>"
"var s=document.getElementById('s'),g=document.getElementById('g'),doc=document.getElementById('doc'),"
"axes=document.getElementById('axes'),msg=document.getElementById('msg');"
"var cx=0,cy=0,k=1,auto=true,handOn=true,data=null,drag=null;"
"function W(){return window.innerWidth||300}function H(){return window.innerHeight||300}"
"function apply(){var w=W()/k,h=H()/k;s.setAttribute('viewBox',(cx-w/2)+' '+(cy-h/2)+' '+w+' '+h);"
"var e=1e5;axes.setAttribute('d','M'+(-e)+' 0H'+e+'M0 '+(-e)+'V'+e);}"
"function fit(){if(!data)return;var x0=data.doc[0],y0=data.doc[1],x1=x0+data.doc[2],y1=y0+data.doc[3];"
"try{var b=g.getBBox();if(b.width>0||b.height>0){x0=Math.min(x0,b.x);y0=Math.min(y0,b.y);"
"x1=Math.max(x1,b.x+b.width);y1=Math.max(y1,b.y+b.height);}}catch(e){}"
"var bw=Math.max(x1-x0,1),bh=Math.max(y1-y0,1);cx=(x0+x1)/2;cy=(y0+y1)/2;"
"k=Math.min(W()/(bw*1.1),H()/(bh*1.1));apply();}"
"function setData(d){data=d;msg.style.display='none';s.style.visibility='visible';"
"doc.setAttribute('x',d.doc[0]);doc.setAttribute('y',d.doc[1]);doc.setAttribute('width',d.doc[2]);"
"doc.setAttribute('height',d.doc[3]);g.innerHTML=d.markup;if(auto)fit();else apply();}"
"function setMessage(t){msg.textContent=t;msg.style.display='block';g.innerHTML='';}"
"function zoomBy(f){auto=false;k=Math.max(0.01,Math.min(1000,k*f));apply();}"
"function fitView(){auto=true;fit();}"
"function setHand(on){handOn=on;s.className=on?'':'nopan';}"
"s.addEventListener('mousedown',function(e){if(!handOn)return;drag={x:e.clientX,y:e.clientY,cx:cx,cy:cy};"
"s.className='pan';e.preventDefault();});"
"window.addEventListener('mousemove',function(e){if(!drag)return;auto=false;"
"cx=drag.cx-(e.clientX-drag.x)/k;cy=drag.cy-(e.clientY-drag.y)/k;apply();});"
"window.addEventListener('mouseup',function(){drag=null;s.className=handOn?'':'nopan';});"
"window.addEventListener('wheel',function(e){e.preventDefault();auto=false;"
"if(e.ctrlKey||e.metaKey){k=Math.max(0.01,Math.min(1000,k*Math.exp(-e.deltaY*0.01)));}"
"else{cx+=e.deltaX/k;cy+=e.deltaY/k;}apply();},{passive:false});"
"window.addEventListener('resize',function(){if(auto)fit();else apply();});apply();"
"</script></body></html>";

@implementation PolygonGeneratorWindowController

- (void)prepareForDisplay
{
    NSPoint center = [polygonGenerator documentCenter];
    centerXTextField.stringValue = [NSString stringWithFormat:@"%g", center.x];
    centerYTextField.stringValue = [NSString stringWithFormat:@"%g", center.y];
    [self showShape];
    [self setUpPreview];
    [self updatePreview];
}

// Widens the window and adds a small web view that shows the shape as the values are edited
- (void)setUpPreview
{
    if (previewWebView != NULL)
    {
        return;
    }

    NSView * contentView = self.window.contentView;
    NSSize size = contentView.frame.size;
    CGFloat previewWidth = 240;
    NSRect frame = self.window.frame;   // widen only, so the existing layout keeps its place
    frame.size.width += previewWidth;
    [self.window setFrame:frame display:NO];
    // widening the frame moves the content view up by the title bar height, so put it back
    contentView.frame = NSMakeRect(0, 0, size.width + previewWidth, size.height);

    NSTextField * label = [NSTextField labelWithString:@"Preview:"];
    label.frame = NSMakeRect(size.width + 8, size.height - 39, 200, 17);
    [contentView addSubview:label];

    previewWebView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:[[WKWebViewConfiguration alloc] init]];
    previewWebView.navigationDelegate = self;
    NSBox * box = [[NSBox alloc] initWithFrame:NSMakeRect(size.width + 8, 100, previewWidth - 24, size.height - 148)];
    box.boxType = NSBoxCustom;
    box.titlePosition = NSNoTitle;
    box.borderColor = [NSColor grayColor];
    box.borderWidth = 1;
    box.cornerRadius = 0;
    box.contentViewMargins = NSZeroSize;
    box.contentView = previewWebView;
    [contentView addSubview:box];

    // zoom out, zoom in, pan (hand) and fit buttons under the preview
    NSArray * titles = @[@"\u2212", @"+", @"Fit"];
    CGFloat x = size.width + 8;
    for (NSInteger i = 0; i < 3; i++)
    {
        NSButton * button = [NSButton buttonWithTitle:titles[i] target:self action:@selector(previewButtonAction:)];
        button.tag = i;
        button.bezelStyle = NSBezelStyleRounded;
        button.frame = NSMakeRect(x, 66, (i == 2) ? 50 : 40, 28);
        button.toolTip = @[@"Zoom out", @"Zoom in", @"Fit the drawing area and the shape"][i];
        [contentView addSubview:button];
        x += button.frame.size.width + 4;
        if (i == 1)
        {
            previewHandButton = [NSButton buttonWithTitle:@"" target:self action:@selector(previewHandButtonAction:)];
            previewHandButton.image = [NSImage imageWithSystemSymbolName:@"hand.raised" accessibilityDescription:@"Pan"];
            [previewHandButton setButtonType:NSButtonTypePushOnPushOff];
            previewHandButton.bezelStyle = NSBezelStyleRounded;
            previewHandButton.state = NSControlStateValueOn;
            previewHandButton.frame = NSMakeRect(x, 66, 40, 28);
            previewHandButton.toolTip = @"Pan: drag the preview with the hand. The scroll wheel also pans, and Command-scroll zooms.";
            [contentView addSubview:previewHandButton];
            x += 44;
        }
    }

    countsLabel = [NSTextField wrappingLabelWithString:@""];
    countsLabel.selectable = NO;
    countsLabel.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
    countsLabel.textColor = [NSColor secondaryLabelColor];
    countsLabel.maximumNumberOfLines = 3;
    countsLabel.frame = NSMakeRect(size.width + 6, 14, previewWidth - 20, 46);
    [contentView addSubview:countsLabel];

    [previewWebView loadHTMLString:previewPageHTML baseURL:NULL];

    for (NSTextField * field in @[sidesTextField, radiusTextField, innerRadiusTextField, extraTextField,
            centerXTextField, centerYTextField, rotationTextField, fillTextField, strokeTextField,
            strokeWidthTextField])
    {
        field.delegate = self;
    }

    [self setUpSteppersAndColorWells];
}

//==================================================================================
//	steppers and color wells
//==================================================================================

static NSString * hexStringForColor(NSColor * color)
{
    NSColor * rgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
    if (rgb == NULL)
    {
        return @"#000000";
    }
    return [NSString stringWithFormat:@"#%02lx%02lx%02lx", lround(rgb.redComponent * 255),
            lround(rgb.greenComponent * 255), lround(rgb.blueComponent * 255)];
}

// #rgb or #rrggbb; NULL for anything else, such as none or a color name
static NSColor * colorForHexString(NSString * text)
{
    NSString * hex = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (![hex hasPrefix:@"#"] || (hex.length != 4 && hex.length != 7))
    {
        return NULL;
    }
    hex = [hex substringFromIndex:1];
    if (hex.length == 3)
    {
        NSMutableString * wide = [NSMutableString string];
        for (NSUInteger i = 0; i < 3; i++)
        {
            NSString * digit = [hex substringWithRange:NSMakeRange(i, 1)];
            [wide appendString:digit];
            [wide appendString:digit];
        }
        hex = wide;
    }
    unsigned int value = 0;
    NSScanner * scanner = [NSScanner scannerWithString:hex];
    if (![scanner scanHexInt:&value] || !scanner.atEnd)
    {
        return NULL;
    }
    return [NSColor colorWithSRGBRed:((value >> 16) & 255) / 255.0 green:((value >> 8) & 255) / 255.0
            blue:(value & 255) / 255.0 alpha:1];
}

- (void)setUpSteppersAndColorWells
{
    NSView * contentView = self.window.contentView;
    steppers = [NSMutableArray array];
    stepperFields = [NSMutableArray array];

    // field, amount of one click
    NSArray * specs = @[@[sidesTextField, @1], @[radiusTextField, @1], @[innerRadiusTextField, @1],
            @[extraTextField, @1], @[centerXTextField, @1], @[centerYTextField, @1],
            @[rotationTextField, @5], @[strokeWidthTextField, @0.5]];
    for (NSArray * spec in specs)
    {
        NSTextField * field = spec[0];
        NSStepper * stepper = [[NSStepper alloc] initWithFrame:
                NSMakeRect(NSMaxX(field.frame) + 4, field.frame.origin.y - 1, 19, 24)];
        stepper.minValue = -1000000;
        stepper.maxValue = 1000000;
        stepper.increment = [spec[1] doubleValue];
        stepper.doubleValue = 0;       // each click is read as the change from zero, then put back
        stepper.valueWraps = NO;
        stepper.target = self;
        stepper.action = @selector(stepperAction:);
        [contentView addSubview:stepper];
        [steppers addObject:stepper];
        [stepperFields addObject:field];
    }

    [[NSColorPanel sharedColorPanel] setWorksWhenModal:YES];   // this dialog runs modally
    fillColorWell = [self colorWellBesideField:fillTextField];
    strokeColorWell = [self colorWellBesideField:strokeTextField];
    [self syncColorWells];
    [self syncSteppers];
}

- (NSColorWell *)colorWellBesideField:(NSTextField *)field
{
    NSColorWell * well = [[NSColorWell alloc] initWithFrame:
            NSMakeRect(NSMaxX(field.frame) + 4, field.frame.origin.y - 1, 44, 24)];
    well.target = self;
    well.action = @selector(colorWellAction:);
    if ([well respondsToSelector:@selector(setColorWellStyle:)])
    {
        well.colorWellStyle = NSColorWellStyleMinimal;
    }
    well.toolTip = @"Choose a color";
    [self.window.contentView addSubview:well];
    return well;
}

- (void)stepperAction:(NSStepper *)stepper
{
    NSTextField * field = stepperFields[[steppers indexOfObject:stepper]];
    double delta = stepper.doubleValue;
    stepper.doubleValue = 0;
    double value = 0;
    [self readNumber:&value fromTextField:field];     // a blank or invalid field counts as 0
    value = round((value + delta) * 10000) / 10000;
    field.stringValue = [NSString stringWithFormat:@"%g", value];
    [self updatePreview];
}

- (void)colorWellAction:(NSColorWell *)well
{
    NSTextField * field = (well == fillColorWell) ? fillTextField : strokeTextField;
    field.stringValue = hexStringForColor(well.color);
    [self updatePreview];
}

// the color wells follow the Fill and Stroke text, when it is a hex color
- (void)syncColorWells
{
    NSColor * fill = colorForHexString(fillTextField.stringValue);
    if (fill != NULL)
    {
        fillColorWell.color = fill;
    }
    NSColor * stroke = colorForHexString(strokeTextField.stringValue);
    if (stroke != NULL)
    {
        strokeColorWell.color = stroke;
    }
    fillColorWell.enabled = fillTextField.enabled;
}

// the steppers hide and disable with their fields
- (void)syncSteppers
{
    for (NSUInteger i = 0; i < steppers.count; i++)
    {
        NSTextField * field = stepperFields[i];
        NSStepper * stepper = steppers[i];
        stepper.hidden = field.hidden;
        stepper.enabled = field.enabled;
    }
    fillColorWell.enabled = fillTextField.enabled;
}

- (void)controlTextDidChange:(NSNotification *)notification
{
    [self syncColorWells];
    [self updatePreview];
}

static NSString * attributeEscaped(NSString * text)
{
    text = [text stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    text = [text stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    return [text stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"];
}

- (void)previewButtonAction:(id)sender
{
    NSInteger tag = ((NSButton *)sender).tag;
    NSString * script = @[@"zoomBy(1/1.25)", @"zoomBy(1.25)", @"fitView()"][tag];
    [previewWebView evaluateJavaScript:script completionHandler:NULL];
}

- (void)previewHandButtonAction:(id)sender
{
    BOOL on = (previewHandButton.state == NSControlStateValueOn);
    [previewWebView evaluateJavaScript:[NSString stringWithFormat:@"setHand(%@)", on ? @"true" : @"false"] completionHandler:NULL];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
    previewLoaded = YES;
    [self updatePreview];
}

- (void)runPreviewScript:(NSString *)function argument:(id)argument
{
    NSData * json = [NSJSONSerialization dataWithJSONObject:@[argument] options:0 error:NULL];
    NSString * text = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    text = [text substringWithRange:NSMakeRange(1, text.length - 2)];   // the argument, without the array brackets
    // a script error is shown in the preview, where it can be seen
    NSString * script = [NSString stringWithFormat:
            @"try{%@(%@)}catch(e){var m=document.getElementById('msg');m.style.display='block';m.textContent='Preview script error: '+e}",
            function, text];
    [previewWebView evaluateJavaScript:script completionHandler:NULL];
}

// What the shape is made of: the commands of a path, or the points of polygons
- (NSString *)countsForSpec:(NSDictionary *)spec
{
    if ([spec[@"kind"] isEqualToString:@"path"])
    {
        // each command has its own letter in the path data
        NSArray * commands = @[@[@"M", @"Moveto"], @[@"L", @"Lineto"], @[@"C", @"Cubic Curveto"],
                @[@"A", @"Elliptical Arc"], @[@"Z", @"Close Path"]];
        NSMutableArray * counts = [NSMutableArray array];
        for (NSArray * command in commands)
        {
            NSUInteger count = [spec[@"path"] componentsSeparatedByString:command[0]].count - 1;
            if (count > 0)
            {
                [counts addObject:[NSString stringWithFormat:@"%lu %@", (unsigned long)count, command[1]]];
            }
        }
        return [NSString stringWithFormat:@"Path commands: %@.", [counts componentsJoinedByString:@", "]];
    }

    NSArray * polygons = [spec[@"kind"] isEqualToString:@"group"] ? spec[@"cells"] : @[spec[@"points"]];
    NSUInteger points = 0;
    for (NSString * polygon in polygons)
    {
        points += [polygon componentsSeparatedByString:@" "].count;
    }
    if ([spec[@"kind"] isEqualToString:@"group"])
    {
        return [NSString stringWithFormat:@"Group: %lu polygon%@ with %lu points in all.", (unsigned long)polygons.count,
                (polygons.count == 1) ? @"" : @"s", (unsigned long)points];
    }
    return [NSString stringWithFormat:@"Polygon: %lu points.", (unsigned long)points];
}

// Draws the current shape over the drawing area, or says what is wrong with the values
- (void)updatePreview
{
    if (previewWebView == NULL || !previewLoaded)
    {
        return;
    }
    NSDictionary * spec = NULL;
    NSString * error = [self readSpec:&spec];
    countsLabel.stringValue = (error == NULL) ? [self countsForSpec:spec] : @"";
    if (error != NULL)
    {
        [self runPreviewScript:@"setMessage" argument:error];
        return;
    }

    NSString * style = [NSString stringWithFormat:@"fill=\"%@\" stroke=\"%@\" stroke-width=\"%@\"",
            attributeEscaped(spec[@"fill"]), attributeEscaped(spec[@"stroke"]), spec[@"strokeWidth"]];
    NSMutableString * shapes = [NSMutableString string];
    if ([spec[@"kind"] isEqualToString:@"path"])
    {
        [shapes appendFormat:@"<path d=\"%@\" fill-rule=\"%@\" %@/>", attributeEscaped(spec[@"path"]),
                [spec[@"evenOdd"] boolValue] ? @"evenodd" : @"nonzero", style];
    }
    else if ([spec[@"kind"] isEqualToString:@"group"])
    {
        for (NSString * points in spec[@"cells"])
        {
            [shapes appendFormat:@"<polygon points=\"%@\" %@/>", attributeEscaped(points), style];
        }
    }
    else
    {
        [shapes appendFormat:@"<polygon points=\"%@\" %@/>", attributeEscaped(spec[@"points"]), style];
    }

    NSRect doc = [polygonGenerator documentRect];
    [self runPreviewScript:@"setData" argument:@{@"markup": shapes,
            @"doc": @[@(doc.origin.x), @(doc.origin.y), @(doc.size.width), @(doc.size.height)]}];
}

- (NSArray *)defaultValuesForShape:(NSInteger)shape
{
    // the four size fields, from top to bottom
    switch (shape)
    {
        case StarShape:        return @[@"5", @"50", @"25", @""];
        case GearShape:        return @[@"12", @"50", @"40", @"12"];
        case SpiralShape:      return @[@"3", @"50", @"0", @""];
        case HexagonGridShape: return @[@"5", @"20", @"2", @"4"];
        case ArrowShape:       return @[@"40", @"120", @"20", @"60"];
        case DoubleArrowShape: return @[@"35", @"140", @"20", @"60"];
        case CrossShape:       return @[@"30", @"50", @"", @""];
        case HeartShape:       return @[@"90", @"100", @"", @""];
        default:               return @[@"6", @"50", @"25", @""];
    }
}

- (NSArray *)sizeFields
{
    return @[sidesTextField, radiusTextField, innerRadiusTextField, extraTextField];
}

// Labels and enables the fields for the selected shape
- (void)showShape
{
    NSInteger shape = shapePopUpButton.indexOfSelectedItem;
    currentShape = shape;

    sidesLabel.stringValue = @[@"Sides:", @"Points:", @"Teeth:", @"Turns:", @"Columns:",
            @"Head length:", @"Head length:", @"Arm width:", @"Height:"][shape];
    radiusLabel.stringValue = @[@"Radius:", @"Radius:", @"Outer radius:", @"Outer radius:", @"Cell radius:",
            @"Length:", @"Length:", @"Radius:", @"Width:"][shape];
    innerRadiusLabel.stringValue = @[@"Inner radius:", @"Inner radius:", @"Root radius:", @"Start radius:", @"Gap:",
            @"Shaft width:", @"Shaft width:", @"", @""][shape];
    innerRadiusTextField.enabled = (shape != PolygonShape);

    BOOL hasInner = (shape != CrossShape && shape != HeartShape);
    innerRadiusLabel.hidden = !hasInner;
    innerRadiusTextField.hidden = !hasInner;

    BOOL isArrow = (shape == ArrowShape || shape == DoubleArrowShape);
    BOOL hasExtra = (shape == GearShape || shape == HexagonGridShape || isArrow);
    extraLabel.stringValue = isArrow ? @"Head width:" :
            ((shape == HexagonGridShape) ? @"Rows:" : @"Hole radius:");
    extraLabel.hidden = !hasExtra;
    extraTextField.hidden = !hasExtra;

    fillTextField.enabled = (shape != SpiralShape);    // a spiral is an open line
    [self syncSteppers];
}

- (IBAction)shapePopUpButtonAction:(id)sender
{
    if (valuesForShape == NULL)
    {
        valuesForShape = [NSMutableDictionary dictionary];
    }
    valuesForShape[@(currentShape)] = [[self sizeFields] valueForKey:@"stringValue"];

    NSInteger shape = shapePopUpButton.indexOfSelectedItem;
    NSArray * values = valuesForShape[@(shape)];
    if (values == NULL)
    {
        values = [self defaultValuesForShape:shape];
    }
    NSArray * fields = [self sizeFields];
    for (NSInteger i = 0; i < (NSInteger)fields.count; i++)
    {
        [fields[i] setStringValue:values[i]];
    }

    [self showShape];
    [self updatePreview];
}

// Returns NO unless the whole field is one finite number
- (BOOL)readNumber:(double *)value fromTextField:(NSTextField *)textField
{
    NSString * string = [textField.stringValue stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSScanner * scanner = [NSScanner scannerWithString:string];
    return [scanner scanDouble:value] && scanner.atEnd && isfinite(*value);
}

- (void)showError:(NSString *)message
{
    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = message;
    [alert runModal];
}

// Reads and checks the fields. Returns an error message, or NULL with the shape described in spec:
// kind (polygon, path or group), points / path / cells, evenOdd, fill, stroke, strokeWidth.
- (NSString *)readSpec:(NSDictionary **)spec
{
    NSInteger shape = shapePopUpButton.indexOfSelectedItem;
    double count, radius, inner = 0, extra = 0, centerX, centerY, rotation, strokeWidth;

    BOOL countIsNumber = [self readNumber:&count fromTextField:sidesTextField];
    BOOL radiusIsValid = [self readNumber:&radius fromTextField:radiusTextField] && radius > 0;
    BOOL innerIsNumber = (shape == PolygonShape || shape == CrossShape || shape == HeartShape) ||
            [self readNumber:&inner fromTextField:innerRadiusTextField];
    BOOL extraIsNumber = extraTextField.hidden || [self readNumber:&extra fromTextField:extraTextField];
    BOOL countIsWhole = countIsNumber && count == floor(count);

    NSString * error = NULL;
    switch (shape)
    {
        case SpiralShape:
            if (!countIsNumber || count < 0.25 || count > 100)
                error = @"Turns must be a number from 0.25 to 100.";
            break;
        case HexagonGridShape:
            if (!countIsWhole || count < 1 || count > 100 || !extraIsNumber || extra != floor(extra) ||
                    extra < 1 || extra > 100)
                error = @"Columns and Rows must be whole numbers from 1 to 100.";
            else if (count * extra > 2500)
                error = @"A grid can have at most 2500 hexagons.";
            break;
        case ArrowShape:
        case DoubleArrowShape:
            if (!countIsNumber || count <= 0)
                error = @"Head length must be a number greater than zero.";
            break;
        case CrossShape:
            if (!countIsNumber || count <= 0)
                error = @"Arm width must be a number greater than zero.";
            break;
        case HeartShape:
            if (!countIsNumber || count <= 0)
                error = @"Height must be a number greater than zero.";
            break;
        default:
            if (!countIsWhole || count < 3 || count > 360)
                error = [NSString stringWithFormat:@"%@ must be a whole number from 3 to 360.",
                        @[@"Sides", @"Points", @"Teeth"][shape]];
            break;
    }

    if (error == NULL && !radiusIsValid)
    {
        error = [NSString stringWithFormat:@"%@ must be a number greater than zero.",
                [radiusLabel.stringValue stringByReplacingOccurrencesOfString:@":" withString:@""]];
    }
    if (error == NULL)
    {
        if (shape == StarShape && (!innerIsNumber || inner <= 0))
            error = @"Inner radius must be a number greater than zero.";
        else if (shape == GearShape && (!innerIsNumber || inner <= 0 || inner >= radius))
            error = @"Root radius must be greater than zero and less than the outer radius.";
        else if (shape == GearShape && (!extraIsNumber || extra < 0 || extra >= inner))
            error = @"Hole radius must be zero or more, and less than the root radius.";
        else if (shape == SpiralShape && (!innerIsNumber || inner < 0 || inner >= radius))
            error = @"Start radius must be zero or more, and less than the outer radius.";
        else if (shape == HexagonGridShape && (!innerIsNumber || inner < 0))
            error = @"Gap must be zero or a positive number.";
        else if (shape == ArrowShape && count > radius)
            error = @"Head length cannot be more than the length.";
        else if (shape == DoubleArrowShape && count * 2 > radius)
            error = @"Head length cannot be more than half the length.";
        else if ((shape == ArrowShape || shape == DoubleArrowShape) && (!innerIsNumber || inner <= 0))
            error = @"Shaft width must be a number greater than zero.";
        else if ((shape == ArrowShape || shape == DoubleArrowShape) && (!extraIsNumber || extra < inner))
            error = @"Head width must be a number no less than the shaft width.";
        else if (shape == CrossShape && count >= radius * 2)
            error = @"Arm width must be less than twice the radius.";
    }
    if (error == NULL && (![self readNumber:&centerX fromTextField:centerXTextField] ||
            ![self readNumber:&centerY fromTextField:centerYTextField] ||
            ![self readNumber:&rotation fromTextField:rotationTextField]))
    {
        error = @"Center X, Center Y and Rotation must be numbers.";
    }
    if (error == NULL && (![self readNumber:&strokeWidth fromTextField:strokeWidthTextField] || strokeWidth < 0))
    {
        error = @"Stroke width must be zero or a positive number.";
    }
    if (error != NULL)
    {
        return error;
    }

    NSString * fill = fillTextField.stringValue.length > 0 ? fillTextField.stringValue : @"none";
    NSString * stroke = strokeTextField.stringValue.length > 0 ? strokeTextField.stringValue : @"none";
    NSString * strokeWidthString = [NSString stringWithFormat:@"%g", strokeWidth];
    NSPoint center = NSMakePoint(centerX, centerY);

    NSMutableDictionary * result = [NSMutableDictionary dictionary];
    result[@"fill"] = (shape == SpiralShape) ? @"none" : fill;
    result[@"stroke"] = stroke;
    result[@"strokeWidth"] = strokeWidthString;

    if (shape == GearShape)
    {
        result[@"kind"] = @"path";
        result[@"path"] = [PolygonGenerator gearPathStringWithTeeth:(NSInteger)count center:center
                radius:radius rootRadius:inner holeRadius:extra rotation:rotation];
        result[@"evenOdd"] = @(extra > 0);
    }
    else if (shape == SpiralShape)
    {
        result[@"kind"] = @"path";
        result[@"path"] = [PolygonGenerator spiralPathStringWithTurns:count center:center
                radius:radius startRadius:inner rotation:rotation];
        result[@"evenOdd"] = @NO;
    }
    else if (shape == HexagonGridShape)
    {
        result[@"kind"] = @"group";
        result[@"cells"] = [PolygonGenerator hexagonGridPointsStringsWithColumns:(NSInteger)count
                rows:(NSInteger)extra center:center radius:radius gap:inner rotation:rotation];
    }
    else if (shape == ArrowShape || shape == DoubleArrowShape)
    {
        result[@"kind"] = @"polygon";
        result[@"points"] = [PolygonGenerator arrowPointsStringWithCenter:center length:radius headLength:count
                shaftWidth:inner headWidth:extra doubleHeaded:(shape == DoubleArrowShape) rotation:rotation];
    }
    else if (shape == CrossShape)
    {
        result[@"kind"] = @"polygon";
        result[@"points"] = [PolygonGenerator crossPointsStringWithCenter:center radius:radius
                armWidth:count rotation:rotation];
    }
    else if (shape == HeartShape)
    {
        result[@"kind"] = @"path";
        result[@"path"] = [PolygonGenerator heartPathStringWithCenter:center width:radius
                height:count rotation:rotation];
        result[@"evenOdd"] = @NO;
    }
    else
    {
        result[@"kind"] = @"polygon";
        result[@"points"] = [PolygonGenerator pointsStringForSides:(NSInteger)count star:(shape == StarShape)
                center:center radius:radius innerRadius:inner rotation:rotation];
    }
    *spec = result;
    return NULL;
}

- (IBAction)generateButtonAction:(id)sender
{
    NSDictionary * spec = NULL;
    NSString * error = [self readSpec:&spec];
    if (error != NULL)
    {
        [self showError:error];
        return;
    }

    NSString * fill = spec[@"fill"];
    NSString * stroke = spec[@"stroke"];
    NSString * strokeWidthString = spec[@"strokeWidth"];
    NSString * kind = spec[@"kind"];

    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseOK];

    [fillColorWell deactivate];
    [strokeColorWell deactivate];
    [[NSColorPanel sharedColorPanel] close];
    [self.window close];

    if ([kind isEqualToString:@"path"])
    {
        [polygonGenerator createPathWithPathString:spec[@"path"] evenOdd:[spec[@"evenOdd"] boolValue]
                fill:fill stroke:stroke strokeWidth:strokeWidthString];
    }
    else if ([kind isEqualToString:@"group"])
    {
        [polygonGenerator createGroupWithPointsStrings:spec[@"cells"] fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
    else
    {
        [polygonGenerator createPolygonWithPoints:spec[@"points"] fill:fill stroke:stroke
                strokeWidth:strokeWidthString];
    }
}

- (IBAction)cancelButtonAction:(id)sender
{
    [[NSApplication sharedApplication] stopModalWithCode:NSModalResponseCancel];

    [fillColorWell deactivate];
    [strokeColorWell deactivate];
    [[NSColorPanel sharedColorPanel] close];
    [self.window close];
}

@end
