//
//  AnimationLoopEstimator.m
//  macSVG
//

#import "AnimationLoopEstimator.h"
#import "MacSVGDocument.h"

NSString * const kExportDurationAttribute = @"data-export-duration";

static const unsigned long long kMaxLoopMilliseconds = 120000;     // two minutes
static const double kFallbackSeconds = 5.0;

@implementation AnimationLoopEstimate
@end

@implementation AnimationLoopEstimator

#pragma mark - parsing

// A SMIL clock value, in seconds.  Returns NO for anything else (indefinite, events, syncbase).
static BOOL parseClockValue(NSString * text, double * seconds)
{
    NSString * value = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (value.length == 0)
    {
        return NO;
    }

    double multiplier = 1.0;
    NSString * number = value;
    if ([value hasSuffix:@"ms"])        { multiplier = 0.001; number = [value substringToIndex:value.length - 2]; }
    else if ([value hasSuffix:@"min"])  { multiplier = 60.0;  number = [value substringToIndex:value.length - 3]; }
    else if ([value hasSuffix:@"h"])    { multiplier = 3600.0; number = [value substringToIndex:value.length - 1]; }
    else if ([value hasSuffix:@"s"])    { number = [value substringToIndex:value.length - 1]; }

    if ([value containsString:@":"])
    {
        double total = 0;
        for (NSString * part in [value componentsSeparatedByString:@":"])
        {
            NSScanner * scanner = [NSScanner scannerWithString:part];
            double partValue = 0;
            if (![scanner scanDouble:&partValue] || !scanner.isAtEnd)
            {
                return NO;
            }
            total = total * 60.0 + partValue;
        }
        *seconds = total;
        return YES;
    }

    NSScanner * scanner = [NSScanner scannerWithString:number];
    double parsed = 0;
    if (![scanner scanDouble:&parsed] || !scanner.isAtEnd)
    {
        return NO;
    }
    *seconds = parsed * multiplier;
    return YES;
}

static unsigned long long greatestCommonDivisor(unsigned long long a, unsigned long long b)
{
    while (b != 0)
    {
        unsigned long long t = a % b;
        a = b;
        b = t;
    }
    return a;
}

static BOOL isAnimationElement(NSString * name)
{
    return [@[@"animate", @"animateTransform", @"animateMotion", @"animateColor", @"set"] containsObject:name];
}

static void collectAnimations(NSXMLElement * element, NSMutableArray * result)
{
    if (isAnimationElement(element.localName ?: element.name))
    {
        [result addObject:element];
    }
    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            collectAnimations((NSXMLElement *)child, result);
        }
    }
}

#pragma mark - estimate

+ (AnimationLoopEstimate *)estimateForRootElement:(NSXMLElement *)rootElement
{
    AnimationLoopEstimate * estimate = [[AnimationLoopEstimate alloc] init];
    estimate.seconds = 0;
    estimate.seamless = NO;
    estimate.explanation = @"Nothing in the document animates.";
    if (rootElement == nil)
    {
        return estimate;
    }

    NSMutableArray * animations = [NSMutableArray array];
    collectAnimations(rootElement, animations);

    NSMutableSet * periodSet = [NSMutableSet set];      // milliseconds of repeating animations
    double latestFiniteEnd = 0;
    BOOL anyFinite = NO;
    BOOL delayedRepeater = NO;

    for (NSXMLElement * animation in animations)
    {
        NSString * durText = [animation attributeForName:@"dur"].stringValue;
        NSString * repeatCountText = [animation attributeForName:@"repeatCount"].stringValue;
        NSString * repeatDurText = [animation attributeForName:@"repeatDur"].stringValue;
        NSString * beginText = [animation attributeForName:@"begin"].stringValue;

        double begin = 0;
        BOOL beginKnown = YES;
        if (beginText.length > 0)
        {
            NSString * firstBegin = [beginText componentsSeparatedByString:@";"].firstObject;
            beginKnown = parseClockValue(firstBegin, &begin);
            if (!beginKnown)
            {
                begin = 0;      // started by an event or another animation; timing unknown
            }
        }

        double dur = 0;
        BOOL durKnown = (durText != nil) && parseClockValue(durText, &dur) && (dur > 0);
        if (!durKnown)
        {
            continue;       // a set without dur, or dur="indefinite"
        }

        BOOL repeatsForever = [repeatCountText isEqualToString:@"indefinite"] ||
                [repeatDurText isEqualToString:@"indefinite"];
        double repeatDur = 0;
        BOOL repeatDurFinite = (repeatDurText != nil) && parseClockValue(repeatDurText, &repeatDur);

        if (repeatDurFinite)
        {
            anyFinite = YES;
            latestFiniteEnd = MAX(latestFiniteEnd, begin + repeatDur);
        }
        else if (repeatsForever)
        {
            [periodSet addObject:@(llround(dur * 1000.0))];
            if (beginKnown && (begin > 0))
            {
                delayedRepeater = YES;
            }
        }
        else
        {
            double count = repeatCountText.length ? repeatCountText.doubleValue : 1.0;
            if (count <= 0)
            {
                count = 1.0;
            }
            anyFinite = YES;
            latestFiniteEnd = MAX(latestFiniteEnd, begin + dur * count);
        }
    }

    if ((periodSet.count == 0) && !anyFinite)
    {
        return estimate;
    }

    // the shortest time in which every repeating animation completes whole cycles
    unsigned long long loopMs = 0;
    unsigned long long longestPeriodMs = 0;
    BOOL loopFits = YES;
    for (NSNumber * period in periodSet)
    {
        unsigned long long ms = MAX(1LL, period.longLongValue);
        longestPeriodMs = MAX(longestPeriodMs, ms);
        if (loopMs == 0)
        {
            loopMs = ms;
        }
        else if (loopFits)
        {
            unsigned long long gcd = greatestCommonDivisor(loopMs, ms);
            unsigned long long step = loopMs / gcd;
            if (step > kMaxLoopMilliseconds / ms + 1)
            {
                loopFits = NO;
            }
            else
            {
                loopMs = step * ms;
                if (loopMs > kMaxLoopMilliseconds)
                {
                    loopFits = NO;
                }
            }
        }
    }

    if (periodSet.count == 0)
    {
        estimate.seconds = latestFiniteEnd;
        estimate.seamless = NO;
        estimate.explanation = [NSString stringWithFormat:
                @"The last animation ends at %@ s.", [self stringForSeconds:latestFiniteEnd]];
        return estimate;
    }

    if (!loopFits)
    {
        NSArray * sorted = [[periodSet allObjects] sortedArrayUsingSelector:@selector(compare:)];
        NSMutableArray * names = [NSMutableArray array];
        for (NSNumber * period in sorted)
        {
            [names addObject:[NSString stringWithFormat:@"%@ s", [self stringForSeconds:period.doubleValue / 1000.0]]];
            if (names.count == 4)
            {
                break;
            }
        }
        double seconds = MAX(longestPeriodMs / 1000.0, latestFiniteEnd);
        estimate.seconds = seconds;
        estimate.seamless = NO;
        estimate.explanation = [NSString stringWithFormat:
                @"The repeating cycles (%@%@) do not line up within two minutes, so the loop cannot be seamless. "
                @"Using %@ s.", [names componentsJoinedByString:@", "], (sorted.count > 4) ? @", …" : @"",
                [self stringForSeconds:seconds]];
        return estimate;
    }

    double loopSeconds = loopMs / 1000.0;
    double seconds = loopSeconds;
    BOOL seamless = YES;
    if (latestFiniteEnd > loopSeconds)
    {
        double cycles = ceil(latestFiniteEnd / loopSeconds - 1e-9);
        if (cycles * loopMs <= kMaxLoopMilliseconds)
        {
            seconds = cycles * loopSeconds;
        }
        else
        {
            seconds = latestFiniteEnd;
            seamless = NO;
        }
    }

    estimate.seconds = seconds;
    estimate.seamless = seamless;
    if (seamless)
    {
        estimate.explanation = [NSString stringWithFormat:
                @"All repeating animations complete whole cycles in %@ s.%@", [self stringForSeconds:seconds],
                delayedRepeater ? @" Animations that start after 0 s may jump when the loop repeats." : @""];
    }
    else
    {
        estimate.explanation = [NSString stringWithFormat:
                @"Some animations run past the repeating cycle, so the loop is approximate. Using %@ s.",
                [self stringForSeconds:seconds]];
    }
    return estimate;
}

#pragma mark - stored length

+ (double)storedExportSecondsForRootElement:(NSXMLElement *)rootElement
{
    NSString * text = [rootElement attributeForName:kExportDurationAttribute].stringValue;
    double seconds = 0;
    if ((text != nil) && parseClockValue(text, &seconds) && (seconds > 0))
    {
        return seconds;
    }
    return 0;
}

+ (void)setStoredExportSeconds:(double)seconds onRootElement:(NSXMLElement *)rootElement
{
    if (seconds <= 0)
    {
        [rootElement removeAttributeForName:kExportDurationAttribute];
        return;
    }
    NSString * text = [self stringForSeconds:seconds];
    NSXMLNode * node = [rootElement attributeForName:kExportDurationAttribute];
    if (node != nil)
    {
        node.stringValue = text;
    }
    else
    {
        [rootElement addAttribute:[NSXMLNode attributeWithName:kExportDurationAttribute stringValue:text]];
    }
}

+ (NSString *)stringForSeconds:(double)seconds
{
    double rounded = round(seconds * 100.0) / 100.0;
    if (fabs(rounded - round(rounded)) < 0.005)
    {
        return [NSString stringWithFormat:@"%.1f", rounded];
    }
    NSString * text = [NSString stringWithFormat:@"%.2f", rounded];
    if ([text hasSuffix:@"0"])
    {
        text = [text substringToIndex:text.length - 1];
    }
    return text;
}

+ (double)defaultExportSecondsForDocument:(MacSVGDocument *)document note:(NSString **)note
{
    NSXMLElement * root = document.svgXmlDocument.rootElement;

    double stored = [self storedExportSecondsForRootElement:root];
    if (stored > 0)
    {
        if (note != NULL)
        {
            *note = @"Export length saved in this document.";
        }
        return stored;
    }

    AnimationLoopEstimate * estimate = [self estimateForRootElement:root];
    if (estimate.seconds > 0)
    {
        if (note != NULL)
        {
            *note = [(estimate.seamless ? @"Seamless loop. " : @"Estimated. ") stringByAppendingString:estimate.explanation];
        }
        return estimate.seconds;
    }

    if (note != NULL)
    {
        *note = nil;
    }
    return kFallbackSeconds;
}

@end
