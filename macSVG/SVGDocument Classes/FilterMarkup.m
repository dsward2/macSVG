//
//  FilterMarkup.m
//  macSVG
//

#import "FilterMarkup.h"
#import "SVGtoCoreGraphicsConverter.h"

NSString * const kFilterKeptAnimationMark = @"macsvg-kept";

#pragma mark - elements

NSArray<NSXMLElement *> * FilterChildElements(NSXMLElement * element)
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            [result addObject:child];
        }
    }
    return result;
}

BOOL FilterIsAnimationElement(NSXMLNode * node)
{
    return node.kind == NSXMLElementKind && [@[@"animate", @"set", @"animateTransform", @"animateMotion", @"animateColor"] containsObject:node.localName];
}

void FilterRemoveAttributeEverywhere(NSXMLElement * element, NSString * name)
{
    [element removeAttributeForName:name];
    for (NSXMLElement * child in FilterChildElements(element))
    {
        FilterRemoveAttributeEverywhere(child, name);
    }
}

static void SetAttribute(NSXMLElement * element, NSString * name, NSString * value)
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

static void MoveStyleToAttributes(NSXMLElement * element)
{
    NSString * style = [element attributeForName:@"style"].stringValue;
    if (style != nil)
    {
        NSMutableArray * rest = [NSMutableArray array];
        BOOL moved = NO;
        for (NSString * declaration in [style componentsSeparatedByString:@";"])
        {
            NSRange colon = [declaration rangeOfString:@":"];
            NSCharacterSet * blanks = [NSCharacterSet whitespaceAndNewlineCharacterSet];
            NSString * name = (colon.location == NSNotFound) ? @"" :
                    [[declaration substringToIndex:colon.location] stringByTrimmingCharactersInSet:blanks];
            NSString * value = (colon.location == NSNotFound) ? @"" :
                    [[declaration substringFromIndex:NSMaxRange(colon)] stringByTrimmingCharactersInSet:blanks];
            if ([@[@"flood-color", @"flood-opacity", @"lighting-color", @"color-interpolation-filters"] containsObject:name]
                    && ![value containsString:@"!"])
            {
                SetAttribute(element, name, value);
                moved = YES;
            }
            else if ([declaration stringByTrimmingCharactersInSet:blanks].length > 0)
            {
                [rest addObject:declaration];
            }
        }
        if (moved)
        {
            if (rest.count > 0)
            {
                SetAttribute(element, @"style", [rest componentsJoinedByString:@";"]);
            }
            else
            {
                [element removeAttributeForName:@"style"];
            }
        }
    }
    for (NSXMLElement * child in FilterChildElements(element))
    {
        MoveStyleToAttributes(child);
    }
}

NSXMLElement * FilterNormalizedCopy(NSXMLElement * element)
{
    NSXMLElement * copy = [element copy];
    FilterRemoveAttributeEverywhere(copy, @"macsvgid");
    MoveStyleToAttributes(copy);
    return copy;
}

static void RemoveAnimations(NSXMLElement * element)
{
    for (NSXMLElement * child in FilterChildElements(element))
    {
        if (FilterIsAnimationElement(child))
        {
            [child detach];
        }
        else
        {
            RemoveAnimations(child);
        }
    }
}

NSXMLElement * FilterCopyWithoutAnimations(NSXMLElement * element)
{
    NSXMLElement * copy = [element copy];
    RemoveAnimations(copy);
    return copy;
}

#pragma mark - values

static NSString * Trimmed(NSString * text)
{
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

// a plain number and nothing else
static BOOL ReadNumber(NSString * text, double * value)
{
    NSString * trimmed = Trimmed(text ?: @"");
    if (trimmed.length == 0)
    {
        return NO;
    }
    NSScanner * scanner = [NSScanner scannerWithString:trimmed];
    return [scanner scanDouble:value] && scanner.atEnd && isfinite(*value);
}

// numbers with spaces or commas between them, or nil
static NSArray<NSNumber *> * ReadNumbers(NSString * text)
{
    NSMutableArray * result = [NSMutableArray array];
    for (NSString * part in [text componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ,\t\n\r"]])
    {
        double value = 0;
        if (part.length == 0)
        {
            continue;
        }
        if (!ReadNumber(part, &value))
        {
            return nil;
        }
        [result addObject:@(value)];
    }
    return (result.count > 0) ? result : nil;
}

NSString * FilterHexColor(NSString * text)
{
    static NSMutableDictionary * names = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [NSMutableDictionary dictionary];
        for (NSDictionary * color in [[SVGtoCoreGraphicsConverter alloc] init].webColorsArray)
        {
            names[[color[@"name"] lowercaseString]] = [color[@"hex"] lowercaseString];
        }
    });

    NSString * color = Trimmed(text ?: @"").lowercaseString;
    if ([color hasPrefix:@"#"])
    {
        NSString * digits = [color substringFromIndex:1];
        if ([digits rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location != NSNotFound)
        {
            return nil;
        }
        if (digits.length == 3)
        {
            unichar r = [digits characterAtIndex:0], g = [digits characterAtIndex:1], b = [digits characterAtIndex:2];
            return [NSString stringWithFormat:@"#%C%C%C%C%C%C", r, r, g, g, b, b];
        }
        return (digits.length == 6) ? color : nil;
    }
    if ([color hasPrefix:@"rgb("] && [color hasSuffix:@")"])
    {
        NSString * inside = [color substringWithRange:NSMakeRange(4, color.length - 5)];
        BOOL percent = [inside containsString:@"%"];
        if (percent && [inside componentsSeparatedByString:@"%"].count != 4)
        {
            return nil;
        }
        NSArray<NSNumber *> * parts = ReadNumbers([inside stringByReplacingOccurrencesOfString:@"%" withString:@" "]);
        if (parts.count != 3)
        {
            return nil;
        }
        int channel[3];
        for (int i = 0; i < 3; i++)
        {
            double value = parts[i].doubleValue * (percent ? 2.55 : 1);
            channel[i] = (int)lround(MAX(0, MIN(255, value)));
        }
        return [NSString stringWithFormat:@"#%02x%02x%02x", channel[0], channel[1], channel[2]];
    }
    return names[color];
}

BOOL FilterValuesMatch(NSString * first, NSString * second)
{
    if (first == nil || second == nil)
    {
        return first == second;
    }
    if ([Trimmed(first) isEqualToString:Trimmed(second)])
    {
        return YES;
    }
    NSArray<NSNumber *> * a = ReadNumbers(first), * b = ReadNumbers(second);
    if (a != nil && b != nil)
    {
        // one number can stand for two equal ones, as in stdDeviation
        if (a.count == 1 && b.count == 2) { a = @[a[0], a[0]]; }
        if (b.count == 1 && a.count == 2) { b = @[b[0], b[0]]; }
        if (a.count != b.count)
        {
            return NO;
        }
        for (NSUInteger i = 0; i < a.count; i++)
        {
            if (fabs(a[i].doubleValue - b[i].doubleValue) > 0.00011)
            {
                return NO;
            }
        }
        return YES;
    }
    NSString * color = FilterHexColor(first);
    return color != nil && [color isEqualToString:FilterHexColor(second)];
}

double FilterSeconds(NSString * text)
{
    NSString * time = Trimmed(text ?: @"");
    double scale = 1;
    for (NSArray * unit in @[@[@"ms", @0.001], @[@"min", @60], @[@"s", @1], @[@"h", @3600]])
    {
        if ([time hasSuffix:unit[0]])
        {
            scale = [unit[1] doubleValue];
            time = [time substringToIndex:time.length - [unit[0] length]];
            break;
        }
    }
    double value = 0;
    return ReadNumber(time, &value) ? value * scale : NAN;
}

#pragma mark - reading one effect

// Reads the attributes of an element, with the defaults of the SVG standard; "ok" turns NO at the first value
// that the generator could not show.
@interface FilterAttributeReader : NSObject
@property (strong) NSXMLElement * element;
@property (assign) BOOL ok;
@end

@implementation FilterAttributeReader

+ (instancetype)readerFor:(NSXMLElement *)element
{
    FilterAttributeReader * reader = [[self alloc] init];
    reader.element = element;
    reader.ok = (element != nil);
    return reader;
}

- (NSNumber *)number:(NSString *)name or:(double)standard
{
    NSString * text = [self.element attributeForName:name].stringValue;
    double value = standard;
    if (text != nil && !ReadNumber(text, &value))
    {
        self.ok = NO;
    }
    return @(value);
}

- (NSNumber *)opacity
{
    NSString * text = Trimmed([self.element attributeForName:@"flood-opacity"].stringValue ?: @"1");
    double value = 1;
    if ([text hasSuffix:@"%"])
    {
        if (!ReadNumber([text substringToIndex:text.length - 1], &value)) { self.ok = NO; }
        return @(value / 100);
    }
    if (!ReadNumber(text, &value)) { self.ok = NO; }
    return @(value);
}

// one number, or two
- (NSArray<NSNumber *> *)pair:(NSString *)name or:(double)standard
{
    NSString * text = [self.element attributeForName:name].stringValue;
    if (text == nil)
    {
        return @[@(standard), @(standard)];
    }
    NSArray * numbers = ReadNumbers(text);
    if (numbers.count == 1)
    {
        return @[numbers[0], numbers[0]];
    }
    if (numbers.count == 2)
    {
        return numbers;
    }
    self.ok = NO;
    return @[@(standard), @(standard)];
}

- (NSNumber *)equalPair:(NSString *)name or:(double)standard
{
    NSArray<NSNumber *> * both = [self pair:name or:standard];
    if (fabs(both[0].doubleValue - both[1].doubleValue) > 0.0001)
    {
        self.ok = NO;
    }
    return both[0];
}

- (NSString *)color:(NSString *)name or:(NSString *)standard
{
    NSString * text = [self.element attributeForName:name].stringValue;
    NSString * hex = (text == nil) ? standard : FilterHexColor(text);
    if (hex == nil)
    {
        self.ok = NO;
    }
    return hex ?: standard;
}

- (NSString *)word:(NSString *)name or:(NSString *)standard from:(NSArray *)allowed
{
    NSString * text = Trimmed([self.element attributeForName:name].stringValue ?: standard);
    if (![allowed containsObject:text])
    {
        self.ok = NO;
    }
    return text;
}

@end

static BOOL MatrixMatches(NSArray<NSNumber *> * matrix, const double * wanted)
{
    for (NSUInteger i = 0; i < 20; i++)
    {
        if (fabs(matrix[i].doubleValue - wanted[i]) > 0.0002)
        {
            return NO;
        }
    }
    return YES;
}

static NSDictionary * ReadColorMatrix(FilterAttributeReader * reader)
{
    NSString * type = [reader word:@"type" or:@"matrix" from:@[@"matrix", @"saturate", @"hueRotate", @"luminanceToAlpha"]];
    if ([type isEqualToString:@"saturate"])
    {
        return @{@"mode": type, @"saturate": [reader number:@"values" or:1]};
    }
    if ([type isEqualToString:@"hueRotate"])
    {
        return @{@"mode": type, @"hue": [reader number:@"values" or:0]};
    }
    if ([type isEqualToString:@"luminanceToAlpha"])
    {
        return @{@"mode": type};
    }
    NSArray<NSNumber *> * m = ReadNumbers([reader.element attributeForName:@"values"].stringValue ?: @"");
    if (m.count != 20)
    {
        reader.ok = NO;
        return @{};
    }
    static const double sepia[20] = {0.393, 0.769, 0.189, 0, 0, 0.349, 0.686, 0.168, 0, 0, 0.272, 0.534, 0.131, 0, 0, 0, 0, 0, 1, 0};
    static const double invert[20] = {-1, 0, 0, 0, 1, 0, -1, 0, 0, 1, 0, 0, -1, 0, 1, 0, 0, 0, 1, 0};
    if (MatrixMatches(m, sepia))
    {
        return @{@"mode": @"sepia"};
    }
    if (MatrixMatches(m, invert))
    {
        return @{@"mode": @"invert"};
    }
    double k = m[0].doubleValue, o = 0.5 * (1 - k);
    const double brightness[20] = {k, 0, 0, 0, 0, 0, k, 0, 0, 0, 0, 0, k, 0, 0, 0, 0, 0, 1, 0};
    if (MatrixMatches(m, brightness))
    {
        return @{@"mode": @"brightness", @"brightness": @(k)};
    }
    const double contrast[20] = {k, 0, 0, 0, o, 0, k, 0, 0, o, 0, 0, k, 0, o, 0, 0, 0, 1, 0};
    if (MatrixMatches(m, contrast))
    {
        return @{@"mode": @"contrast", @"contrast": @(k)};
    }
    reader.ok = NO;
    return @{};
}

static NSDictionary * ReadTransfer(FilterAttributeReader * reader)
{
    NSMutableDictionary * channels = [NSMutableDictionary dictionary];
    for (NSXMLElement * function in FilterChildElements(reader.element))
    {
        FilterAttributeReader * values = [FilterAttributeReader readerFor:function];
        [values word:@"type" or:@"" from:@[@"linear"]];
        NSArray * line = @[[values number:@"slope" or:1], [values number:@"intercept" or:0]];
        if (!values.ok || ![function.localName hasPrefix:@"feFunc"] || channels[function.localName] != nil)
        {
            reader.ok = NO;
            return @{};
        }
        channels[function.localName] = line;
    }
    NSArray * red = channels[@"feFuncR"], * green = channels[@"feFuncG"], * blue = channels[@"feFuncB"];
    BOOL same = (red == nil && green == nil && blue == nil) || ([red isEqual:green] && [red isEqual:blue]);
    if (!same)
    {
        reader.ok = NO;
        return @{};
    }
    NSArray * color = red ?: @[@1, @0], * alpha = channels[@"feFuncA"] ?: @[@1, @0];
    return @{@"slope": color[0], @"intercept": color[1], @"alphaSlope": alpha[0], @"alphaIntercept": alpha[1]};
}

NSDictionary * FilterReadEffect(NSXMLElement * element)
{
    NSString * name = element.localName;
    FilterAttributeReader * reader = [FilterAttributeReader readerFor:element];
    NSString * type = nil;
    NSDictionary * params = nil;
    NSArray * children = FilterChildElements(element);
    NSUInteger expectedChildren = 0;

    if ([name isEqualToString:@"feGaussianBlur"])
    {
        type = @"blur";
        NSArray * both = [reader pair:@"stdDeviation" or:0];
        params = @{@"stdX": both[0], @"stdY": both[1]};
    }
    else if ([name isEqualToString:@"feOffset"])
    {
        type = @"offset";
        params = @{@"dx": [reader number:@"dx" or:0], @"dy": [reader number:@"dy" or:0]};
    }
    else if ([name isEqualToString:@"feDropShadow"])
    {
        type = @"dropshadow";
        params = @{@"dx": [reader number:@"dx" or:2], @"dy": [reader number:@"dy" or:2], @"blur": [reader equalPair:@"stdDeviation" or:2],
                @"color": [reader color:@"flood-color" or:@"#000000"], @"opacity": [reader opacity]};
    }
    else if ([name isEqualToString:@"feFlood"])
    {
        type = @"flood";
        params = @{@"color": [reader color:@"flood-color" or:@"#000000"], @"opacity": [reader opacity]};
    }
    else if ([name isEqualToString:@"feColorMatrix"])
    {
        type = @"colormatrix";
        params = ReadColorMatrix(reader);
    }
    else if ([name isEqualToString:@"feComponentTransfer"])
    {
        type = @"transfer";
        params = ReadTransfer(reader);
        expectedChildren = children.count;
    }
    else if ([name isEqualToString:@"feBlend"])
    {
        type = @"blend";
        params = @{@"mode": [reader word:@"mode" or:@"normal" from:@[@"normal", @"multiply", @"screen", @"darken", @"lighten", @"overlay",
                @"color-dodge", @"color-burn", @"hard-light", @"soft-light", @"difference", @"exclusion"]]};
    }
    else if ([name isEqualToString:@"feComposite"])
    {
        type = @"composite";
        params = @{@"operator": [reader word:@"operator" or:@"over" from:@[@"over", @"in", @"out", @"atop", @"xor", @"arithmetic"]],
                @"k1": [reader number:@"k1" or:0], @"k2": [reader number:@"k2" or:0],
                @"k3": [reader number:@"k3" or:0], @"k4": [reader number:@"k4" or:0]};
    }
    else if ([name isEqualToString:@"feMerge"])
    {
        type = @"merge";
        params = @{};
        expectedChildren = 2;
        for (NSXMLElement * child in children)
        {
            if (![child.localName isEqualToString:@"feMergeNode"]) { reader.ok = NO; }
        }
    }
    else if ([name isEqualToString:@"feMorphology"])
    {
        type = @"morphology";
        params = @{@"operator": [reader word:@"operator" or:@"erode" from:@[@"dilate", @"erode"]], @"radius": [reader equalPair:@"radius" or:0]};
    }
    else if ([name isEqualToString:@"feTurbulence"])
    {
        type = @"turbulence";
        NSArray * both = [reader pair:@"baseFrequency" or:0];
        params = @{@"type": [reader word:@"type" or:@"turbulence" from:@[@"fractalNoise", @"turbulence"]], @"freqX": both[0], @"freqY": both[1],
                @"octaves": [reader number:@"numOctaves" or:1], @"seed": [reader number:@"seed" or:0]};
    }
    else if ([name isEqualToString:@"feDisplacementMap"])
    {
        type = @"displace";
        NSArray * channels = @[@"R", @"G", @"B", @"A"];
        params = @{@"scale": [reader number:@"scale" or:0], @"xChannel": [reader word:@"xChannelSelector" or:@"A" from:channels],
                @"yChannel": [reader word:@"yChannelSelector" or:@"A" from:channels]};
    }
    else if ([name isEqualToString:@"feDiffuseLighting"] || [name isEqualToString:@"feSpecularLighting"])
    {
        BOOL specular = [name isEqualToString:@"feSpecularLighting"];
        type = specular ? @"specular" : @"diffuse";
        expectedChildren = 1;
        NSXMLElement * light = children.firstObject;
        if (![light.localName isEqualToString:@"feDistantLight"])
        {
            return nil;
        }
        FilterAttributeReader * lightReader = [FilterAttributeReader readerFor:light];
        NSMutableDictionary * values = [@{@"surfaceScale": [reader number:@"surfaceScale" or:1],
                @"constant": [reader number:(specular ? @"specularConstant" : @"diffuseConstant") or:1],
                @"color": [reader color:@"lighting-color" or:@"#ffffff"],
                @"azimuth": [lightReader number:@"azimuth" or:0], @"elevation": [lightReader number:@"elevation" or:0]} mutableCopy];
        if (specular)
        {
            values[@"exponent"] = [reader number:@"specularExponent" or:1];
        }
        if (!lightReader.ok) { reader.ok = NO; }
        params = values;
    }
    if (type == nil || !reader.ok || children.count != expectedChildren)
    {
        return nil;
    }
    return @{@"type": type, @"params": params};
}

#pragma mark - reading one animation

NSDictionary * FilterReadAnimation(NSXMLElement * animate, NSXMLElement * parent)
{
    if (![animate.localName isEqualToString:@"animate"] || FilterChildElements(animate).count > 0)
    {
        return nil;
    }
    NSMutableDictionary<NSString *, NSString *> * a = [NSMutableDictionary dictionary];
    NSArray * known = @[@"attributeName", @"attributeType", @"values", @"from", @"to", @"dur", @"begin", @"repeatCount", @"fill",
            @"calcMode", @"keySplines", @"keyTimes"];
    for (NSXMLNode * attribute in animate.attributes)
    {
        if (![known containsObject:attribute.name])
        {
            return nil;     // such as an id, which another animation may be waiting for
        }
        a[attribute.name] = Trimmed(attribute.stringValue);
    }

    NSMutableArray<NSString *> * values = [NSMutableArray array];
    if (a[@"values"] != nil)
    {
        for (NSString * value in [a[@"values"] componentsSeparatedByString:@";"])
        {
            [values addObject:Trimmed(value)];
        }
        if (values.lastObject.length == 0)
        {
            [values removeLastObject];
        }
    }
    else if (a[@"from"] != nil && a[@"to"] != nil)
    {
        [values addObjectsFromArray:@[a[@"from"], a[@"to"]]];
    }
    BOOL reverse = (values.count == 3);
    if (a[@"attributeName"].length == 0 || values.count < 2 || values.count > 3 || (reverse && !FilterValuesMatch(values[0], values[2])))
    {
        return nil;
    }

    double duration = FilterSeconds(a[@"dur"]);
    double delay = (a[@"begin"] == nil) ? 0 : FilterSeconds(a[@"begin"]);
    if (!(duration > 0) || !(delay >= 0))
    {
        return nil;
    }
    BOOL forever = [a[@"repeatCount"] isEqualToString:@"indefinite"];
    if (!forever && (![a[@"fill"] isEqualToString:@"freeze"] || (a[@"repeatCount"] != nil && a[@"repeatCount"].doubleValue != 1)))
    {
        return nil;
    }
    if (a[@"keyTimes"] != nil && !FilterValuesMatch([a[@"keyTimes"] stringByReplacingOccurrencesOfString:@";" withString:@" "], reverse ? @"0 0.5 1" : @"0 1"))
    {
        return nil;
    }
    BOOL smooth = [a[@"calcMode"] isEqualToString:@"spline"];
    if (smooth)
    {
        NSString * splines = [a[@"keySplines"] ?: @"" stringByReplacingOccurrencesOfString:@";" withString:@" "];
        if (!FilterValuesMatch(splines, reverse ? @"0.42 0 0.58 1 0.42 0 0.58 1" : @"0.42 0 0.58 1"))
        {
            return nil;
        }
    }
    else if (a[@"calcMode"] != nil && ![a[@"calcMode"] isEqualToString:@"linear"])
    {
        return nil;
    }

    // before a delay is over the ordinary value shows, so it has to be the one the animation starts from
    if (delay > 0 && !FilterValuesMatch([parent attributeForName:a[@"attributeName"]].stringValue, values[0]))
    {
        return nil;
    }
    return @{@"element": animate, @"attribute": a[@"attributeName"], @"from": values[0], @"to": values[1], @"dur": @(duration),
            @"delay": @(delay), @"forever": @(forever), @"reverse": @(reverse), @"smooth": @(smooth)};
}

#pragma mark - putting changes back

static NSString * AnimationText(NSXMLElement * element)
{
    NSMutableString * text = [NSMutableString string];
    for (NSXMLElement * child in FilterChildElements(element))
    {
        if (FilterIsAnimationElement(child))
        {
            [text appendString:child.XMLString];
        }
    }
    return text;
}

// child elements that are not animations, under names such as "feFuncR 0" and "feMergeNode 1"
static NSDictionary<NSString *, NSXMLElement *> * ChildrenByPosition(NSXMLElement * element, NSMutableArray * order)
{
    NSMutableDictionary * result = [NSMutableDictionary dictionary];
    NSCountedSet * seen = [NSCountedSet set];
    for (NSXMLElement * child in FilterChildElements(element))
    {
        if (!FilterIsAnimationElement(child))
        {
            NSString * key = [NSString stringWithFormat:@"%@ %lu", child.localName, (unsigned long)[seen countForObject:child.localName]];
            [seen addObject:child.localName];
            result[key] = child;
            [order addObject:key];
        }
    }
    return result;
}

static void MergeInto(NSXMLElement * target, NSXMLElement * generated, NSXMLElement * loaded)
{
    for (NSXMLNode * attribute in generated.attributes)
    {
        NSString * before = [loaded attributeForName:attribute.name].stringValue;
        if (![before isEqualToString:attribute.stringValue])
        {
            SetAttribute(target, attribute.name, attribute.stringValue);
        }
    }
    for (NSXMLNode * attribute in loaded.attributes)
    {
        if ([generated attributeForName:attribute.name] == nil)
        {
            [target removeAttributeForName:attribute.name];
        }
    }

    NSMutableArray * order = [NSMutableArray array];
    NSDictionary * now = ChildrenByPosition(generated, order);
    NSDictionary * before = ChildrenByPosition(loaded, [NSMutableArray array]);
    NSDictionary * original = ChildrenByPosition(target, [NSMutableArray array]);
    for (NSString * key in order)
    {
        if (original[key] != nil)
        {
            MergeInto(original[key], now[key], before[key]);
        }
        else
        {
            [target addChild:[now[key] copy]];
        }
    }
    for (NSString * key in before)
    {
        if (now[key] == nil)
        {
            [original[key] detach];
        }
    }

    if (![AnimationText(generated) isEqualToString:AnimationText(loaded)])
    {
        for (NSXMLElement * child in FilterChildElements(target))
        {
            if (FilterIsAnimationElement(child) && [child attributeForName:kFilterKeptAnimationMark] == nil)
            {
                [child detach];
            }
        }
        for (NSXMLElement * child in FilterChildElements(generated))
        {
            if (FilterIsAnimationElement(child))
            {
                [target addChild:[child copy]];
            }
        }
    }
}

NSXMLElement * FilterMergeEffect(NSXMLElement * generated, NSXMLElement * loaded, NSXMLElement * source)
{
    NSXMLElement * result = [source copy];
    MergeInto(result, generated, loaded);
    return result;
}

#pragma mark - fade

static NSString * const kFadeComment = @"macSVG fade";

static uint32_t BigEndian(uint32_t value)
{
    return CFSwapInt32HostToBig(value);
}

static void AppendPNGChunk(NSMutableData * png, const char * type, NSData * content)
{
    NSMutableData * body = [NSMutableData dataWithBytes:type length:4];
    [body appendData:content];
    uint32_t crc = 0xffffffff;
    const uint8_t * bytes = body.bytes;
    for (NSUInteger i = 0; i < body.length; i++)
    {
        crc ^= bytes[i];
        for (int bit = 0; bit < 8; bit++)
        {
            crc = (crc >> 1) ^ ((crc & 1) ? 0xedb88320 : 0);
        }
    }
    uint32_t length = BigEndian((uint32_t)content.length), check = BigEndian(~crc);
    [png appendBytes:&length length:4];
    [png appendData:body];
    [png appendBytes:&check length:4];
}

// Written here and without compression, so that the same settings always give the same text.
NSString * FilterFadePicture(NSDictionary * settings)
{
    NSString * toward = settings[@"toward"];
    BOOL across = [toward isEqualToString:@"left"] || [toward isEqualToString:@"right"];
    BOOL backward = [toward isEqualToString:@"left"] || [toward isEqualToString:@"top"];
    double margin = [settings[@"margin"] doubleValue];
    double start = [settings[@"start"] doubleValue], end = MAX([settings[@"end"] doubleValue], start + 0.5);

    // some programs soften the edges of a picture by half a pixel, which has to stay within the margin
    enum { kSteps = 128, kBreadth = 6 };
    uint32_t width = across ? kSteps : kBreadth, height = across ? kBreadth : kSteps;
    NSMutableData * pixels = [NSMutableData data];
    for (uint32_t y = 0; y < height; y++)
    {
        uint8_t noFilter = 0;
        [pixels appendBytes:&noFilter length:1];
        for (uint32_t x = 0; x < width; x++)
        {
            double place = ((across ? x : y) + 0.5) / kSteps * (100 + 2 * margin) - margin;
            double amount = ((backward ? 100 - place : place) - start) / (end - start);
            amount = MAX(0, MIN(1, amount));
            amount = amount * amount * (3 - 2 * amount);        // no visible edge where the fade begins and ends
            uint8_t pixel[2] = {255, (uint8_t)lround(255 * (1 - amount))};
            [pixels appendBytes:pixel length:2];
        }
    }

    uint32_t a = 1, b = 0;
    const uint8_t * bytes = pixels.bytes;
    for (NSUInteger i = 0; i < pixels.length; i++)
    {
        a = (a + bytes[i]) % 65521;
        b = (b + a) % 65521;
    }
    uint16_t count = CFSwapInt16HostToLittle((uint16_t)pixels.length), others = (uint16_t)~count;
    uint32_t check = BigEndian((b << 16) | a);
    NSMutableData * stream = [NSMutableData dataWithBytes:(uint8_t[]){0x78, 0x01, 0x01} length:3];
    [stream appendBytes:&count length:2];
    [stream appendBytes:&others length:2];
    [stream appendData:pixels];
    [stream appendBytes:&check length:4];

    uint32_t size[2] = {BigEndian(width), BigEndian(height)};
    NSMutableData * header = [NSMutableData dataWithBytes:size length:8];
    [header appendBytes:(uint8_t[]){8, 4, 0, 0, 0} length:5];       // 8 bits, gray with alpha
    NSMutableData * comment = [NSMutableData dataWithBytes:"Comment" length:8];
    [comment appendData:[[NSString stringWithFormat:@"%@ %@ %g %g %g", kFadeComment, toward, [settings[@"start"] doubleValue],
            [settings[@"end"] doubleValue], margin] dataUsingEncoding:NSASCIIStringEncoding]];

    NSMutableData * png = [NSMutableData dataWithBytes:(uint8_t[]){0x89, 'P', 'N', 'G', 13, 10, 26, 10} length:8];
    AppendPNGChunk(png, "IHDR", header);
    AppendPNGChunk(png, "tEXt", comment);
    AppendPNGChunk(png, "IDAT", stream);
    AppendPNGChunk(png, "IEND", [NSData data]);
    return [@"data:image/png;base64," stringByAppendingString:[png base64EncodedStringWithOptions:0]];
}

NSDictionary * FilterReadFadePicture(NSString * address)
{
    NSString * prefix = @"data:image/png;base64,";
    if (![address hasPrefix:prefix] || address.length > 4000)
    {
        return nil;
    }
    NSData * png = [[NSData alloc] initWithBase64EncodedString:[address substringFromIndex:prefix.length] options:0];
    // the signature and the header come first: 33 bytes, then the length and name of the comment and its keyword
    if (png.length < 60)
    {
        return nil;
    }
    uint32_t length = 0;
    [png getBytes:&length range:NSMakeRange(33, 4)];
    length = CFSwapInt32BigToHost(length);
    if (length < 9 || length > 200 || 41 + length > png.length || memcmp((const char *)png.bytes + 37, "tEXtComment", 12) != 0)
    {
        return nil;
    }
    NSString * text = [[NSString alloc] initWithData:[png subdataWithRange:NSMakeRange(49, length - 8)] encoding:NSASCIIStringEncoding];
    NSArray<NSString *> * words = [text componentsSeparatedByString:@" "];
    double start, end, margin;
    if (words.count != 6 || ![text hasPrefix:kFadeComment] || ![@[@"bottom", @"top", @"left", @"right"] containsObject:words[2]] ||
            !ReadNumber(words[3], &start) || !ReadNumber(words[4], &end) || !ReadNumber(words[5], &margin))
    {
        return nil;
    }
    NSDictionary * settings = @{@"toward": words[2], @"start": @(start), @"end": @(end), @"margin": @(margin)};
    return [FilterFadePicture(settings) isEqualToString:address] ? settings : nil;
}
