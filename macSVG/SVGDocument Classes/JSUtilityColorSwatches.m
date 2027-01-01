//
//  JSUtilityColorSwatches.m
//  macSVG
//

#import "JSUtilityColorSwatches.h"
#import "SVGtoCoreGraphicsConverter.h"

static const NSUInteger kMostSwatches = 12;

#pragma mark - colors in a text

// nil if the text is not a color that can be shown, such as none or the address of a gradient
static NSColor * colorFromText(NSString * text)
{
    text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;

    static NSMutableDictionary<NSString *, NSString *> * names = nil;
    if (names == nil)
    {
        names = [NSMutableDictionary dictionary];
        for (NSDictionary * color in [[SVGtoCoreGraphicsConverter alloc] init].webColorsArray)
        {
            if (color[@"name"] != nil && color[@"hex"] != nil)
            {
                names[[color[@"name"] lowercaseString]] = color[@"hex"];
            }
        }
    }
    text = names[text] ?: text;

    if ([text hasPrefix:@"#"])
    {
        NSMutableString * digits = [NSMutableString string];
        for (NSUInteger i = 1; i < text.length; i++)
        {
            NSString * digit = [text substringWithRange:NSMakeRange(i, 1)];
            if ([@"0123456789abcdef" containsString:digit] == NO)
            {
                return nil;
            }
            [digits appendString:digit];
            if (text.length == 4 || text.length == 5)
            {
                [digits appendString:digit];    // #rgb and #rgba
            }
        }
        unsigned int value = 0, alpha = 255;
        if ((digits.length != 6 && digits.length != 8) || [[NSScanner scannerWithString:[digits substringToIndex:6]] scanHexInt:&value] == NO)
        {
            return nil;
        }
        if (digits.length == 8)
        {
            [[NSScanner scannerWithString:[digits substringFromIndex:6]] scanHexInt:&alpha];
        }
        return [NSColor colorWithSRGBRed:((value >> 16) & 0xff) / 255.0 green:((value >> 8) & 0xff) / 255.0
                blue:(value & 0xff) / 255.0 alpha:alpha / 255.0];
    }

    if ([text hasPrefix:@"rgb"])
    {
        NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:
                @"^rgba?\\(\\s*([0-9.]+)(%?)[\\s,]+([0-9.]+)(%?)[\\s,]+([0-9.]+)(%?)(?:[\\s,/]+([0-9.]+)(%?))?" options:0 error:NULL];
        NSTextCheckingResult * match = [expression firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
        if (match != nil)
        {
            CGFloat parts[3];
            for (NSUInteger i = 0; i < 3; i++)
            {
                double number = [text substringWithRange:[match rangeAtIndex:2 * i + 1]].doubleValue;
                parts[i] = MIN(1.0, number / (([match rangeAtIndex:2 * i + 2].length > 0) ? 100.0 : 255.0));
            }
            double alpha = 1.0;
            if ([match rangeAtIndex:7].location != NSNotFound)
            {
                alpha = [text substringWithRange:[match rangeAtIndex:7]].doubleValue / (([match rangeAtIndex:8].length > 0) ? 100.0 : 1.0);
            }
            return [NSColor colorWithSRGBRed:parts[0] green:parts[1] blue:parts[2] alpha:MIN(1.0, alpha)];
        }
    }
    return nil;
}

// #rrggbb, or #rrggbbaa if it is see-through
static NSString * hexOfColor(NSColor * color)
{
    NSColor * rgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
    if (rgb == nil)
    {
        return nil;
    }
    int (^byte)(CGFloat) = ^(CGFloat part) {
        return (int)lround(255.0 * MAX(0.0, MIN(1.0, part)));
    };
    int alpha = byte(rgb.alphaComponent);
    return [NSString stringWithFormat:@"#%02x%02x%02x%@", byte(rgb.redComponent), byte(rgb.greenComponent), byte(rgb.blueComponent),
            (alpha < 255) ? [NSString stringWithFormat:@"%02x", alpha] : @""];
}

#pragma mark - one swatch

@interface JSUtilityColorSwatch : NSButton
@property (strong) NSColor * color;         // nil for no color
@property (assign) BOOL isPicking;          // the color panel is open for it
@end

@implementation JSUtilityColorSwatch

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect box = NSInsetRect(self.bounds, 1.5, 1.5);
    NSBezierPath * path = [NSBezierPath bezierPathWithRoundedRect:box xRadius:3 yRadius:3];
    [[NSColor whiteColor] setFill];
    [path fill];
    if (self.color.alphaComponent < 1 && self.color != nil)
    {
        // squares behind a see-through color
        [NSGraphicsContext saveGraphicsState];
        [path addClip];
        [[NSColor colorWithWhite:0.7 alpha:1] setFill];
        for (int i = 0; i * 5.0 < NSWidth(box); i++)
        {
            for (int j = i % 2; j * 5.0 < NSHeight(box); j += 2)
            {
                NSRectFill(NSMakeRect(NSMinX(box) + i * 5.0, NSMinY(box) + j * 5.0, 5, 5));
            }
        }
        [NSGraphicsContext restoreGraphicsState];
    }
    if (self.color != nil)
    {
        [self.color setFill];
        [path fill];
    }
    if (self.color == nil)
    {
        [NSGraphicsContext saveGraphicsState];
        [path addClip];
        NSBezierPath * line = [NSBezierPath bezierPath];
        [line moveToPoint:NSMakePoint(NSMinX(box), NSMinY(box))];
        [line lineToPoint:NSMakePoint(NSMaxX(box), NSMaxY(box))];
        line.lineWidth = 1.5;
        [[NSColor systemRedColor] setStroke];
        [line stroke];
        [NSGraphicsContext restoreGraphicsState];
    }
    path.lineWidth = self.isPicking ? 2.5 : 1;
    [(self.isPicking ? [NSColor controlAccentColor] : [NSColor tertiaryLabelColor]) setStroke];
    [path stroke];
}

- (void)drawFocusRingMask
{
    NSRectFill(NSInsetRect(self.bounds, 1, 1));
}

- (NSRect)focusRingMaskBounds
{
    return self.bounds;
}

@end

#pragma mark - all of a field

@interface JSUtilityColorSwatches ()

@property (strong) NSTextField * field;
@property (assign) BOOL isList;
@property (strong) NSArray<JSUtilityColorSwatch *> * swatches;
@property (strong) NSArray<NSValue *> * ranges;         // where the color of each swatch is in the text
@property (assign) NSInteger picking;                   // the swatch that the color panel is open for, or -1

@end

@implementation JSUtilityColorSwatches

static __weak JSUtilityColorSwatches * ownerOfPanel = nil;

- (instancetype)initWithFrame:(NSRect)frame field:(NSTextField *)field isList:(BOOL)isList
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.field = field;
        self.isList = isList;
        self.picking = -1;
        self.allowsAlpha = YES;
        self.swatches = @[];
        [self readField];
    }
    return self;
}

- (NSArray<NSValue *> *)rangesOfColorsInText:(NSString *)text
{
    if (self.isList == NO)
    {
        return @[[NSValue valueWithRange:NSMakeRange(0, text.length)]];
    }
    NSMutableArray * ranges = [NSMutableArray array];
    NSRegularExpression * expression = [NSRegularExpression regularExpressionWithPattern:
            @"#[0-9a-zA-Z]+|[a-zA-Z]+\\([^)]*\\)|[a-zA-Z]+" options:0 error:NULL];
    for (NSTextCheckingResult * match in [expression matchesInString:text options:0 range:NSMakeRange(0, text.length)])
    {
        if (ranges.count < kMostSwatches)
        {
            [ranges addObject:[NSValue valueWithRange:match.range]];
        }
    }
    return ranges;
}

- (void)readField
{
    NSString * text = self.field.stringValue;
    self.ranges = [self rangesOfColorsInText:text];
    NSUInteger count = self.ranges.count;
    if (count != self.swatches.count)
    {
        [self stop];        // the color panel may have been for another one
        for (NSView * swatch in self.swatches)
        {
            [swatch removeFromSuperview];
        }
        NSMutableArray * swatches = [NSMutableArray array];
        CGFloat width = MIN(self.isList ? 24.0 : NSWidth(self.bounds), NSWidth(self.bounds) / MAX(count, 1));
        for (NSUInteger i = 0; i < count; i++)
        {
            JSUtilityColorSwatch * swatch = [[JSUtilityColorSwatch alloc] initWithFrame:
                    NSMakeRect(i * width, 0, width, NSHeight(self.bounds))];
            swatch.title = @"";
            swatch.bordered = NO;
            swatch.tag = (NSInteger)i;
            swatch.target = self;
            swatch.action = @selector(swatchClicked:);
            [self addSubview:swatch];
            [swatches addObject:swatch];
        }
        self.swatches = swatches;
    }
    for (NSUInteger i = 0; i < count; i++)
    {
        JSUtilityColorSwatch * swatch = self.swatches[i];
        NSString * value = [text substringWithRange:self.ranges[i].rangeValue];
        swatch.color = colorFromText(value);
        swatch.toolTip = [NSString stringWithFormat:@"%@: click to choose another color", (value.length > 0) ? value : @"none"];
        NSString * name = self.label ?: @"Color";
        swatch.accessibilityLabel = (count > 1) ? [NSString stringWithFormat:@"%@ %lu, %@", name, (unsigned long)i + 1, value] :
                [NSString stringWithFormat:@"%@, %@", name, value];
        swatch.needsDisplay = YES;
    }
}

- (void)setPickingSwatch:(NSInteger)index
{
    self.picking = index;
    for (JSUtilityColorSwatch * swatch in self.swatches)
    {
        swatch.isPicking = (swatch.tag == index);
        swatch.needsDisplay = YES;
    }
}

- (void)swatchClicked:(JSUtilityColorSwatch *)swatch
{
    NSColorPanel * panel = [NSColorPanel sharedColorPanel];
    if (ownerOfPanel != self)
    {
        [ownerOfPanel setPickingSwatch:-1];
    }

    // a color well of another window that is active would follow the panel too
    NSColorWell * well = [[NSColorWell alloc] initWithFrame:NSZeroRect];
    [well activate:YES];
    [well deactivate];

    // without the target, so that showing the color does not count as choosing it
    [panel setTarget:nil];
    [panel setAction:NULL];
    panel.showsAlpha = self.allowsAlpha;
    panel.continuous = YES;
    if (swatch.color != nil)
    {
        panel.color = swatch.color;
    }
    ownerOfPanel = self;
    [self setPickingSwatch:swatch.tag];
    [panel setTarget:self];
    [panel setAction:@selector(colorPicked:)];
    [panel orderFront:nil];
}

- (void)colorPicked:(NSColorPanel *)panel
{
    NSString * hex = hexOfColor(panel.color);
    if (ownerOfPanel != self || self.picking < 0 || self.picking >= (NSInteger)self.ranges.count || hex == nil)
    {
        return;
    }
    [self.field abortEditing];
    [self readField];       // the ranges of what is there now
    if (self.picking < 0)
    {
        return;
    }
    NSString * text = self.field.stringValue;
    NSRange range = self.ranges[self.picking].rangeValue;
    if ([[text substringWithRange:range] isEqualToString:hex])
    {
        return;
    }
    self.field.stringValue = [text stringByReplacingCharactersInRange:range withString:hex];
    [self readField];
    if (self.changeHandler != nil)
    {
        self.changeHandler();
    }
}

- (void)viewDidHide
{
    [super viewDidHide];
    [self stop];
}

- (void)stop
{
    [self setPickingSwatch:-1];
    if (ownerOfPanel == self)
    {
        ownerOfPanel = nil;
        NSColorPanel * panel = [NSColorPanel sharedColorPanel];
        [panel setTarget:nil];
        [panel setAction:NULL];
        [panel close];
    }
}

@end
