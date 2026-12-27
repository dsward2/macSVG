//
//  AnimationTimelineView.m
//  macSVG
//
//  Created by Douglas Ward on 12/17/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "AnimationTimelineView.h"
#import "AnimationTimelineMetrics.h"
#import "AnimationTimescaleView.h"
#import "MacSVGDocumentWindowController.h"
#import "MacSVGDocument.h"
#import "SynchroScrollView.h"
#import "TimelineLabelsTableViewDelegate.h"
#import "ElementIDController.h"
#import "AnimationLoopEstimator.h"
#import "SVGWebKitController.h"
#import "MCPDocumentEditor.h"
#import "XMLOutlineController.h"
#import "NSOutlineView_Extensions.h"
#import "macSVG-Swift.h"

//#import "SMILTime.h"
//#import "SMILTimeContainer.h"
//#import "SVGSMILElement.h"

//#define topItemYOffset 54

//#define timelineSeconds 30.0f

static const float kMaximumTimelineRepeats = 6000.0f;

@implementation AnimationTimelineView

//==================================================================================
//	dealloc
//==================================================================================

- (void)dealloc
{
    self.timelineElementsArray = NULL;

    self.whiteColor = NULL;
    self.blackColor = NULL;
    self.lightGrayColor = NULL;
    self.grayColor = NULL;
    self.darkGrayColor = NULL;
    self.redColor = NULL;
    self.greenColor = NULL;
    self.blueColor = NULL;
    self.cyanColor = NULL;
    self.magentaColor = NULL;
    self.yellowColor = NULL;
    self.lightBlueColor = NULL;
    self.lightGreenColor = NULL;
    self.lighterGreenColor = NULL;
    self.lightYellowColor = NULL;
    
    self.separationSet = NULL;
    self.whitespaceSet = NULL;
}

//==================================================================================
//	initIvars
//==================================================================================

- (void)initIvars
{
    self.timeValue = 0;
    self.pixelsPerSecond = 100.0f;
    self.timelineMaxSeconds = 60.0f;

    self.whiteColor = [NSColor whiteColor];
    self.blackColor = [NSColor blackColor];
    self.lightGrayColor = [NSColor lightGrayColor];
    self.grayColor = [NSColor grayColor];
    self.darkGrayColor = [NSColor darkGrayColor];
    self.redColor = [NSColor redColor];
    self.greenColor = [NSColor greenColor];
    self.blueColor = [NSColor blueColor];
    self.cyanColor = [NSColor cyanColor];
    self.magentaColor = [NSColor magentaColor];
    self.yellowColor = [NSColor yellowColor];
    self.lightBlueColor = [NSColor colorWithCalibratedRed:0.5 green:0.5 blue:1.0 alpha:1.0];
    self.lightGreenColor = [NSColor colorWithCalibratedRed:0.5 green:1.0 blue:0.5 alpha:1.0];
    self.lighterGreenColor = [NSColor colorWithCalibratedRed:0.8 green:1.0 blue:0.8 alpha:1.0];
    self.lightYellowColor = [NSColor colorWithCalibratedRed:1.0 green:1.0 blue:0.5 alpha:1.0];
    
    self.timelineElementsArray = [[NSMutableArray alloc] init];

    self.separationSet = [NSCharacterSet characterSetWithCharactersInString:@" ,;"];
    self.whitespaceSet = [NSCharacterSet whitespaceAndNewlineCharacterSet];

    //NSWindow * myWindow = self.window;

    NSNotificationCenter * aNotificationCenter = [NSNotificationCenter defaultCenter]; 
        
    //[aNotificationCenter addObserver:self selector:@selector(windowResized:) 
    //        name:NSApplicationWillBecomeActiveNotification object:nil]; 
    //[aNotificationCenter addObserver:self selector:@selector(windowResized:) 
    //        name:NSWindowDidResizeNotification object:myWindow]; 

    [aNotificationCenter addObserver:self
            selector:@selector(viewResized:)
            name:NSViewFrameDidChangeNotification
            object:self];
}

//==================================================================================
//	initWithFrame:
//==================================================================================

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        // Initialization code here.
        [self initIvars];
    }
    
    return self;
}

//==================================================================================
//	initWithCoder:
//==================================================================================

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    self = [super initWithCoder:aDecoder];
    if (self) {
        // Initialization code here.
        [self initIvars];
    }
    
    return self;
}

//==================================================================================
//	allocFloatString:
//==================================================================================

- (NSMutableString *)allocFloatString:(float)aFloat
{
    NSMutableString * aString = [[NSMutableString alloc] initWithFormat:@"%f", aFloat];

    BOOL continueTrim = YES;
    while (continueTrim == YES)
    {
        NSUInteger stringLength = aString.length;
        
        if (stringLength <= 1)
        {
            continueTrim = NO;
        }
        else
        {
            unichar lastChar = [aString characterAtIndex:(stringLength - 1)];
            
            if (lastChar == '0')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
            }
            else if (lastChar == '.')
            {
                NSRange deleteRange = NSMakeRange(stringLength - 1, 1);
                [aString deleteCharactersInRange:deleteRange];
                continueTrim = NO;
            }
            else
            {
                continueTrim = NO;
            }
        }
    }
    return aString;
}

//==================================================================================
//	SecondsForClockValue()
//==================================================================================

// Reads a SMIL clock value: "32s", ".32s", "500ms", "2min", "1h", "12.5", "01:30", "1:02:03.5".
// Returns NO for anything else, such as "indefinite" or a syncbase value like "other.end".
static BOOL SecondsForClockValue(NSString * string, float * outSeconds)
{
    static NSRegularExpression * timecountExpression;
    static NSRegularExpression * clockExpression;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        timecountExpression = [[NSRegularExpression alloc]
                initWithPattern:@"^\\+?([0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(h|min|s|ms)?$" options:0 error:NULL];
        clockExpression = [[NSRegularExpression alloc]
                initWithPattern:@"^\\+?(?:([0-9]+):)?([0-5]?[0-9]):([0-5]?[0-9](?:\\.[0-9]+)?)$" options:0 error:NULL];
    });

    NSRange wholeRange = NSMakeRange(0, string.length);

    NSTextCheckingResult * match = [timecountExpression firstMatchInString:string options:0 range:wholeRange];
    if (match != nil)
    {
        float value = [string substringWithRange:[match rangeAtIndex:1]].floatValue;
        NSRange unitRange = [match rangeAtIndex:2];
        NSString * unit = (unitRange.location == NSNotFound) ? @"s" : [string substringWithRange:unitRange];

        if ([unit isEqualToString:@"h"] == YES)
        {
            value *= 3600.0f;
        }
        else if ([unit isEqualToString:@"min"] == YES)
        {
            value *= 60.0f;
        }
        else if ([unit isEqualToString:@"ms"] == YES)
        {
            value /= 1000.0f;
        }

        *outSeconds = value;
        return YES;
    }

    match = [clockExpression firstMatchInString:string options:0 range:wholeRange];
    if (match != nil)
    {
        float hours = 0;
        NSRange hoursRange = [match rangeAtIndex:1];
        if (hoursRange.location != NSNotFound)
        {
            hours = [string substringWithRange:hoursRange].floatValue;
        }
        float minutes = [string substringWithRange:[match rangeAtIndex:2]].floatValue;
        float seconds = [string substringWithRange:[match rangeAtIndex:3]].floatValue;

        *outSeconds = (hours * 3600.0f) + (minutes * 60.0f) + seconds;
        return YES;
    }

    return NO;
}

//==================================================================================
//	allocTimeComponentsDictionary:
//==================================================================================

- (NSMutableDictionary *)allocTimeComponentsDictionary:(NSString *)beginTime
{
    NSMutableDictionary * resultDictionary = [[NSMutableDictionary alloc] init];
    
    NSString * trimmedBeginTime = [beginTime stringByTrimmingCharactersInSet:self.whitespaceSet];

    if (trimmedBeginTime.length == 0)
    {
        NSLog(@"allocTimeComponentsDictionary - Error: stringLength is zero");
        
        trimmedBeginTime = @"0";
    }
    
    float seconds = 0;
    
    if (SecondsForClockValue(trimmedBeginTime, &seconds) == YES)
    {
        resultDictionary[@"method"] = @"absoluteTime";
        resultDictionary[@"value"] = [self allocFloatString:seconds];
        resultDictionary[@"timeUnit"] = @"s";
    }
    else
    {
        // a syncbase value, "elementID.begin" or "elementID.end" with an optional offset
        unichar firstChar = [trimmedBeginTime characterAtIndex:0];
        NSRange dotRange = [trimmedBeginTime rangeOfString:@"."];
        
        if (((firstChar < '0') || (firstChar > '9')) && (dotRange.location != NSNotFound))
        {
            resultDictionary[@"method"] = @"eventTime";
            resultDictionary[@"eventID"] = [trimmedBeginTime substringToIndex:dotRange.location];
            resultDictionary[@"eventQualifier"] = [trimmedBeginTime substringFromIndex:NSMaxRange(dotRange)];
        }
    }
    
    return resultDictionary;
}

//==================================================================================
//	setPlayHeadPosition:
//==================================================================================

- (void)setPlayHeadPosition:(float)newTimeValue
{
    self.timeValue = newTimeValue;
    
    [self.animationTimescaleView setPlayHeadPosition];
}

//==================================================================================
//	findAnimationElementsInElement:
//==================================================================================

- (void)findAnimationElementsInElement:(NSXMLElement *)aElement animationElementsArray:(NSMutableArray *)animationElementsArray
{
    // recursive search for elements
    NSString * tagName = aElement.name;
    
    BOOL isAnimationElement = NO;
    
    if ([tagName isEqualToString:@"set"] == YES)
    {
        isAnimationElement = YES;
    } 
    
    if ([tagName isEqualToString:@"animate"] == YES)
    {
        isAnimationElement = YES;
    } 
    
    if ([tagName isEqualToString:@"animateColor"] == YES)
    {
        isAnimationElement = YES;
    } 
    
    if ([tagName isEqualToString:@"animateMotion"] == YES)
    {
        isAnimationElement = YES;
    } 
    
    if ([tagName isEqualToString:@"animateTransform"] == YES)
    {
        isAnimationElement = YES;
    }
    
    if (isAnimationElement == YES)
    {
        NSMutableDictionary * animationElementDictionary = [[NSMutableDictionary alloc] init];
        
        animationElementDictionary[@"element"] = aElement;
        animationElementDictionary[@"tagName"] = tagName;
        
        NSMutableDictionary * attributesDictionary = [[NSMutableDictionary alloc] init];
    
        NSArray * attributesArray = aElement.attributes;
        
        for (NSXMLNode * aNode in attributesArray)
        {
            NSString * attributeName = aNode.name;
            NSString * attributeString = aNode.stringValue;
            
            NSString * attributeValue = [[NSString alloc] initWithString:attributeString];
            attributesDictionary[attributeName] = attributeValue;
        }
        
        animationElementDictionary[@"attributes"] = attributesDictionary;

        [animationElementsArray addObject:animationElementDictionary];
    }
    
    NSUInteger childCount = aElement.childCount;
    
    int i;
    for (i = 0; i < childCount; i++) 
    {
        NSXMLNode * aNode = [aElement childAtIndex:i];
        NSXMLNodeKind nodeKind = aNode.kind;
        if (nodeKind == NSXMLElementKind)
        {
            NSXMLElement * childElement = (NSXMLElement *)aNode;
            [self findAnimationElementsInElement:childElement animationElementsArray:animationElementsArray]; // recursive call
        }
    }
}

//==================================================================================
//	indexOfAnimationElementInTimeline
//==================================================================================

- (NSUInteger) indexOfAnimationElementInTimeline:(NSMutableDictionary *)animationElementDictionary
{
    NSUInteger result = NSNotFound;
    
    NSMutableDictionary * attributesDictionary = animationElementDictionary[@"attributes"];
    NSString * searchMacsvgid = attributesDictionary[@"macsvgid"];
    
    NSUInteger timelineElementsArrayCount = (self.timelineElementsArray).count;
    
    if (timelineElementsArrayCount > 0)
    {
        BOOL continueSearch = YES;
        NSUInteger timelineElementIndex = 0;
        while (continueSearch == YES) 
        {
            AnimationTimelineElement * animationTimelineElement = (self.timelineElementsArray)[timelineElementIndex];
                    
            //NSMutableDictionary * aAttributesDictionary = [itemDictionary objectForKey:@"attributes"];
            //NSString * aMacsvgid = [aAttributesDictionary objectForKey:@"macsvgid"];

            NSString * aMacsvgid = animationTimelineElement.macsvgid;
            
            if ([aMacsvgid isEqualToString:searchMacsvgid] == YES)
            {
                result = timelineElementIndex;
                continueSearch = NO;
            }
            
            timelineElementIndex++;
            
            if (timelineElementIndex >= timelineElementsArrayCount)
            {
                continueSearch = NO;
            }
        }
    }    
    
    return result;
}

//==================================================================================
//	indexOfElementIdInTimeline
//==================================================================================

- (NSUInteger) indexOfElementIdInTimeline:(NSString *)animationElementID
{
    NSUInteger result = NSNotFound;
    
    NSUInteger timelineElementsArrayCount = (self.timelineElementsArray).count;
    
    if (timelineElementsArrayCount > 0)
    {
        BOOL continueSearch = YES;
        NSUInteger timelineElementIndex = 0;
        while (continueSearch == YES) 
        {
            AnimationTimelineElement * timelineElement = (self.timelineElementsArray)[timelineElementIndex];
                    
            NSString * elementID = timelineElement.elementID;
            
            if ([elementID isEqualToString:animationElementID] == YES)
            {
                result = timelineElementIndex;
                continueSearch = NO;
            }
            
            timelineElementIndex++;
            
            if (timelineElementIndex >= timelineElementsArrayCount)
            {
                continueSearch = NO;
            }
        }
    }    
    
    return result;
}

//==================================================================================
//	timelineSort()
//==================================================================================

/*
NSComparisonResult timelineSort(id element1, id element2, void *context)
{
    NSComparisonResult sortResult = NSOrderedSame;
    
    AnimationTimelineElement * animationElement1 = element1;
    AnimationTimelineElement * animationElement2 = element2;

    NSString * parentID1 = animationElement1.parentID;
    NSString * parentID2 = animationElement2.parentID;

    sortResult = [parentID1 compare:parentID2];
        
    if (sortResult == NSOrderedSame)
    {
        NSString * elementID1 = animationElement1.elementID;
        NSString * elementID2 = animationElement2.elementID;

        sortResult = [elementID1 compare:elementID2];
        
        if (sortResult == NSOrderedSame)
        {
            float beginSeconds1 = [element1 earliestBeginSeconds];
            float beginSeconds2 = [element2 earliestBeginSeconds];

            if (beginSeconds1 > beginSeconds2) 
            {
                sortResult = (NSComparisonResult)NSOrderedDescending;
            }
            else if (beginSeconds1 < beginSeconds2) 
            {
                sortResult = (NSComparisonResult)NSOrderedAscending;
            }
            else
            {
                sortResult = (NSComparisonResult)NSOrderedSame;
            }
        }
    }
    
    return sortResult;
}
*/

// sort by earliest begin time
NSComparisonResult timelineSort(id element1, id element2, void *context)
{
    NSComparisonResult sortResult = NSOrderedSame;

    float beginSeconds1 = [element1 earliestBeginSeconds];
    float beginSeconds2 = [element2 earliestBeginSeconds];

    if (beginSeconds1 > beginSeconds2) 
    {
        sortResult = (NSComparisonResult)NSOrderedDescending;
    }
    else if (beginSeconds1 < beginSeconds2) 
    {
        sortResult = (NSComparisonResult)NSOrderedAscending;
    }
    else
    {
        //sortResult = (NSComparisonResult)NSOrderedSame;
        
        AnimationTimelineElement * animationElement1 = element1;
        AnimationTimelineElement * animationElement2 = element2;

        NSString * parentID1 = animationElement1.parentID;
        NSString * parentID2 = animationElement2.parentID;
        sortResult = [parentID1 compare:parentID2];
        
        if (sortResult == NSOrderedSame)
        {
            float durationSeconds1 = [element1 earliestDurationSeconds];
            float durationSeconds2 = [element2 earliestDurationSeconds];
            
            if (durationSeconds1 > durationSeconds2)
            {
                sortResult = (NSComparisonResult)NSOrderedDescending;
            }
            else if (durationSeconds1 < durationSeconds2)
            {
                sortResult = (NSComparisonResult)NSOrderedAscending;
            }
            else
            {
            }
        }
    }
    
    return sortResult;
}


//==================================================================================
//	durationForAnimationElement:
//==================================================================================

- (float) durationForAnimationElement:(NSMutableDictionary *)animationElementDictionary
{
    float durationTime = 0;
    
    NSMutableDictionary * attributesDictionary = animationElementDictionary[@"attributes"];
    
    NSString * durationAttribute = attributesDictionary[@"dur"];
    
    if (durationAttribute != NULL)
    {
        // FIXME: also needs support for 'end' time value attribute
        
        NSMutableDictionary * durationTimeDictionary = [self allocTimeComponentsDictionary:durationAttribute];
        
        NSString * timeMethod = durationTimeDictionary[@"method"];
        
        if ([timeMethod isEqualToString:@"absoluteTime"] == YES)
        {
            NSString * aTimeValue = durationTimeDictionary[@"value"];
            durationTime = aTimeValue.floatValue;
        }
        else if ([timeMethod isEqualToString:@"eventTime"] == YES)
        {
            NSLog(@"syncbase events are not valid clocktimes for dur attributes %@", animationElementDictionary);
        }
    }
    
    return durationTime;
}

//==================================================================================
//	descriptionForTagName:type:parentID:
//==================================================================================

-(NSString *)descriptionForTagName:(NSString *)tagName type:(NSString *)typeAttribute parentID:(NSString *)parentID
{
    NSMutableString * infoString = [[NSMutableString alloc] init];
            
    if ([tagName isEqualToString:@"set"] == YES)
    {
        [infoString appendString:@"Set "];
    }
    else if ([tagName isEqualToString:@"animate"] == YES)
    {
        [infoString appendString:@"Animate "];
    }
    else if ([tagName isEqualToString:@"animateColor"] == YES)
    {
        [infoString appendString:@"Color "];
    }
    else if ([tagName isEqualToString:@"animateMotion"] == YES)
    {
        [infoString appendString:@"Motion "];
    }
    else if ([tagName isEqualToString:@"animateTransform"] == YES)
    {
        if ([typeAttribute isEqualToString:@"translate"] == YES) 
        {
            [infoString appendString:@"Translate "];
        }
        else if ([typeAttribute isEqualToString:@"rotate"] == YES) 
        {
            [infoString appendString:@"Rotate "];
        }
        else if ([typeAttribute isEqualToString:@"scale"] == YES) 
        {
            [infoString appendString:@"Scale "];
        }
        else if ([typeAttribute isEqualToString:@"matrix"] == YES) 
        {
            [infoString appendString:@"Matrix "];
        }
        else
        {
            [infoString appendString:typeAttribute];
        }
    }
    
    [infoString appendString:parentID];

    if ([tagName isEqualToString:@"set"] == YES)
    {
        [infoString appendString:@" \""];
        [infoString appendString:typeAttribute];
        [infoString appendString:@"\""];
    }
    else if ([tagName isEqualToString:@"animate"] == YES)
    {
        [infoString appendString:@" \""];
        [infoString appendString:typeAttribute];
        [infoString appendString:@"\""];
    }
    
    return infoString;
}

//==================================================================================
//	addTimelineItemForElement:beginSeconds:durationSeconds:method
//==================================================================================

- (BOOL) addTimelineItemForElement:(NSMutableDictionary *)animationElementDictionary 
        beginSeconds:(NSString *)beginSeconds durationSeconds:(float)durationSeconds
        method:(NSString *)method
{
    BOOL result = NO;
    
    float beginSecondsFloat = beginSeconds.floatValue;
    
    if (beginSecondsFloat < self.timelineMaxSeconds)
    {
        BOOL isRepeatElement = NO;

        unsigned long elementIndex = [self indexOfAnimationElementInTimeline:animationElementDictionary];
        
        AnimationTimelineElement * animationTimelineElement = NULL;

        if (elementIndex != NSNotFound)
        {
            isRepeatElement = YES;  // a timeline element already exists, so this is a repeating timeline element
            animationTimelineElement = (self.timelineElementsArray)[elementIndex];
        }
        else
        {
            // create a new animationTimelineElement
            animationTimelineElement = [[AnimationTimelineElement alloc] init];
                        
            NSMutableDictionary * attributesDictionary = animationElementDictionary[@"attributes"];
            
            NSXMLElement * xmlElement = animationElementDictionary[@"element"];
            
            NSString * aTagName = animationElementDictionary[@"tagName"];
            
            NSString * aMacsvgid = attributesDictionary[@"macsvgid"];
            
            NSString * aElementID = @"";
            NSString * aElementIDTry = attributesDictionary[@"id"];
            if (aElementIDTry != NULL)
            {
                aElementID = aElementIDTry;
            }
            
            NSString * transformType = attributesDictionary[@"type"];
            if ([aTagName isEqualToString:@"animate"] == YES)
            {
                transformType = attributesDictionary[@"attributeName"];
            }
            if ([aTagName isEqualToString:@"set"] == YES)
            {
                transformType = attributesDictionary[@"attributeName"];
            }
            if (transformType == NULL)
            {
                transformType = @"";
            }
            
            NSString * tagName = [[NSString alloc] initWithString:aTagName];
            NSString * macsvgid = [[NSString alloc] initWithString:aMacsvgid];
            NSString * elementID = [[NSString alloc] initWithString:aElementID];
            
            NSString * aParentTagName = @"";
            NSString * aParentMacsvgid = @"";
            NSString * aParentID = @"";
            
            NSXMLNode * parentNode = xmlElement.parent;
            if (parentNode != NULL)
            {
                NSXMLElement * parentElement = (NSXMLElement *)parentNode;
                
                aParentTagName = parentElement.name;
                
                NSXMLNode * parentMacsvgidNode = [parentElement attributeForName:@"macsvgid"];
                aParentMacsvgid = parentMacsvgidNode.stringValue;

                NSXMLNode * parentIDNode = [parentElement attributeForName:@"id"];
                if (parentIDNode != NULL)
                {
                    aParentID = parentIDNode.stringValue;
                }
                else
                {
                    aParentID = [NSString stringWithFormat:@"(%@)", aParentTagName];
                }
            }
            
            NSString * parentTagName = [[NSString alloc] initWithString:aParentTagName];
            NSString * parentMacsvgid = [[NSString alloc] initWithString:aParentMacsvgid];
            NSString * parentID = [[NSString alloc] initWithString:aParentID];

            animationTimelineElement.tagName = tagName;
            animationTimelineElement.macsvgid = macsvgid;
            animationTimelineElement.elementID = elementID;
            
            animationTimelineElement.parentTagName = parentTagName;
            animationTimelineElement.parentMacsvgid = parentMacsvgid;
            animationTimelineElement.parentID = parentID;
                        
            animationTimelineElement.elementDescription = [self descriptionForTagName:tagName type:transformType parentID:parentID];

            [self.timelineElementsArray addObject:animationTimelineElement];
            
            elementIndex = (self.timelineElementsArray).count - 1;
        }
        
        NSMutableArray * animationTimespanArray = animationTimelineElement.animationTimespanArray;
        
        BOOL duplicateTimespanExists = NO;
        
        if (animationTimespanArray != NULL)
        {
            if (animationTimespanArray.count > 0)
            {
                 for (AnimationTimespan * animationTimespan in animationTimespanArray)
                {
                    float existingBeginSeconds = animationTimespan.beginSeconds;
                    if (beginSecondsFloat == existingBeginSeconds)
                    {
                        duplicateTimespanExists = YES;
                    }
                }
            }
        }
        
        if (duplicateTimespanExists == NO)
        {
            int colorIndex = 0;
            
            if ([method isEqualToString:@"eventTime"] == YES)
            {
                colorIndex = 2;
            }
            
            NSRect frameRect = self.frame;
            
            [animationTimelineElement addTimespanAtBegin:beginSecondsFloat dur:durationSeconds colorIndex:colorIndex
                    pixelPerSecond:self.pixelsPerSecond frameRect:frameRect rowIndex:elementIndex];
                    
            NSMutableDictionary * attributesDictionary = animationElementDictionary[@"attributes"];
            NSString * repeatCount = attributesDictionary[@"repeatCount"];
            int repeatCountValue = 0;
            // A repeat needs a positive duration, and only repeats that start on the timeline are drawn
            if ((repeatCount != NULL) && (durationSeconds > 0.0f))
            {
                float repeatCountFloat = 0;
                if ([repeatCount isEqualToString:@"indefinite"] == YES)
                {
                    float remainingTime = self.timelineMaxSeconds - (beginSecondsFloat + durationSeconds);
                    repeatCountFloat = ceilf(remainingTime / durationSeconds);
                }
                else
                {
                    repeatCountFloat = repeatCount.intValue;
                }
                
                // limit very short durations and very large counts
                repeatCountValue = (int)fminf(fmaxf(repeatCountFloat, 0.0f), kMaximumTimelineRepeats);
                
                if (repeatCountValue > 0)
                {
                    colorIndex = 1;
                    
                    float nextBeginSecondsFloat = beginSecondsFloat + durationSeconds;
                    for (int j = 1; (j < repeatCountValue) && (nextBeginSecondsFloat < self.timelineMaxSeconds); j++)
                    {
                        [animationTimelineElement addTimespanAtBegin:nextBeginSecondsFloat dur:durationSeconds colorIndex:colorIndex
                                pixelPerSecond:self.pixelsPerSecond frameRect:frameRect rowIndex:elementIndex];
                                
                        nextBeginSecondsFloat += durationSeconds;
                    }
                }
            }
           
            result = YES;
        }
    }
    else
    {
        result = NO;
    }
    
    return result;
}

//==================================================================================
//	addTimelineElement:forBeginTime:timeUnit
//==================================================================================

- (BOOL) addTimelineElement:(NSMutableDictionary *)animationElementDictionary forBeginTime:(NSString *)valueString timeUnit:(NSString *)timeUnit
{
    // for begin values specifying absolute seconds, e.g. "0s"
    BOOL result = NO;
    
    NSUInteger elementIndex = [self indexOfAnimationElementInTimeline:animationElementDictionary];
    
    if (elementIndex == NSNotFound)
    {
        float duration = [self durationForAnimationElement:animationElementDictionary];
        
        result = [self addTimelineItemForElement:animationElementDictionary 
                beginSeconds:valueString durationSeconds:duration method:@"absoluteTime"];
    }
            
    return result;  // YES if timeline item was added
}

//==================================================================================
//	addTimelineElement:forEventID:eventQualifier
//==================================================================================

- (BOOL) addTimelineElement:(NSMutableDictionary *)animationElementDictionary forEventID:(NSString *)eventID eventQualifier:(NSString *)eventQualifier
{
    // for begin values specifying an event by animation element id and qualifier, e.g. "aAnimateElement.end"
        
    BOOL result = NO;

    NSUInteger timelineIndex = [self indexOfElementIdInTimeline:eventID];
    
    if (timelineIndex != NSNotFound)
    {
        // the event was found in timeline
        float duration = [self durationForAnimationElement:animationElementDictionary];
        
        AnimationTimelineElement * animationTimelineElement = (self.timelineElementsArray)[timelineIndex];
        
        NSMutableArray * animationTimespanArray = animationTimelineElement.animationTimespanArray;
        
        //AnimationTimespan * animationTimespan = animationTimespanArray.lastObject;
        
        // copy: with begin="ownID.end", timespans are added to this same array inside the loop
        for (AnimationTimespan * animationTimespan in [animationTimespanArray copy])
        {
            float previousBeginSeconds = animationTimespan.beginSeconds;
            float previousDurationSeconds = animationTimespan.durationSeconds;
            
            float beginSeconds = 0;
            
            /*
            if ([eventQualifier isEqualToString:@"begin"] == YES)
            {
                beginSeconds = previousBeginSeconds;
            }
            else if ([eventQualifier isEqualToString:@"end"] == YES)
            {
                beginSeconds = previousBeginSeconds + previousDurationSeconds;
            }
            */
            
            NSString * syncbaseOffsetString = @"";

            NSRange beginRange = [eventQualifier rangeOfString:@"begin"];
            NSRange endRange = [eventQualifier rangeOfString:@"end"];
            if (beginRange.location == 0)
            {
                beginSeconds = previousBeginSeconds;
                
                syncbaseOffsetString = [eventQualifier stringByReplacingOccurrencesOfString:@"begin" withString:@""];
            }
            else if (endRange.location == 0)
            {
                beginSeconds = previousBeginSeconds + previousDurationSeconds;
                
                syncbaseOffsetString = [eventQualifier stringByReplacingOccurrencesOfString:@"end" withString:@""];
            }
            
            float syncbaseOffsetFloat = syncbaseOffsetString.floatValue;
            beginSeconds += syncbaseOffsetFloat;
            
            //NSLog(@"%@.%@ %@", eventID, eventQualifier, beginSecondsString);
            
            NSString * beginSecondsString = [self allocFloatString:beginSeconds];

            result = result | [self addTimelineItemForElement:animationElementDictionary
                    beginSeconds:beginSecondsString durationSeconds:duration method:@"eventTime"]; // OR the result
        }
    }
            
    return result;
}

//==================================================================================
//	addTimelineElement:forBeginTime:beginMode:
//==================================================================================

- (BOOL)addTimelineElement:(NSMutableDictionary *)animationElementDictionary forBeginTime:(NSString *)beginTime beginMode:(NSString *)beginMode
{
    BOOL result = NO;
    
    NSMutableDictionary * timeComponentsDictionary = [self allocTimeComponentsDictionary:beginTime];

    NSString * method = timeComponentsDictionary[@"method"];

    if ([method isEqualToString:@"absoluteTime"] == YES)
    {
        if ([beginMode isEqualToString:@"absoluteTime"] == YES)
        {
            NSString * valueString = timeComponentsDictionary[@"value"];
            NSString * timeUnit = timeComponentsDictionary[@"timeUnit"];
            
            BOOL aResult = [self addTimelineElement:animationElementDictionary forBeginTime:valueString timeUnit:timeUnit];
            if (aResult == YES)
            {
                result = YES;
            }
        }
    }
    else
    {
        if ([beginMode isEqualToString:@"eventTime"] == YES)
        {
            NSString * eventID = timeComponentsDictionary[@"eventID"];
            NSString * eventQualifier = timeComponentsDictionary[@"eventQualifier"];

            BOOL aResult = [self addTimelineElement:animationElementDictionary forEventID:eventID eventQualifier:eventQualifier];
            if (aResult == YES)
            {
                result = YES;
            }
        }
    }
    
    return result;
}

//==================================================================================
//	addTimelineElement:beginMode
//==================================================================================

- (BOOL)addTimelineElement:(NSMutableDictionary *)animationElementDictionary beginMode:(NSString *)beginMode
{
    BOOL result = NO;
        
    //NSString * beginAttribute = [animationElementDictionary objectForKey:@"beginAttribute"];
    
    NSMutableDictionary * attributesDictionary = animationElementDictionary[@"attributes"];
    NSString * beginAttribute = attributesDictionary[@"begin"];
    
    if (beginAttribute == NULL)
    {
        beginAttribute = @"0s";
    }
    
    NSArray * beginArray = [beginAttribute componentsSeparatedByCharactersInSet:self.separationSet];
    
    for (NSString * untrimmedBeginTime in beginArray) 
    {
        NSString * beginTime = [untrimmedBeginTime stringByTrimmingCharactersInSet:self.separationSet];
    
        NSUInteger beginTimeLength = beginTime.length;
        
        if (beginTimeLength > 0)
        {
            BOOL aResult = [self addTimelineElement:animationElementDictionary 
                    forBeginTime:beginTime beginMode:beginMode];
            if (aResult == YES)
            {
                result = YES;
            }
        }
    }

    return result;
}

//==================================================================================
//	addAbsoluteTimeElementsToTimeline:
//==================================================================================

- (void)addAbsoluteTimeElementsToTimeline:(NSMutableArray *)animationElementsArray
{
    // build timelineItemsArray - first pass for absolute begin times
    NSUInteger changeCount = 0;
    BOOL continueBuild = YES;
    while (continueBuild == YES)
    {
        BOOL timelineChanged = NO;
        for (NSMutableDictionary * animationElementDictionary in animationElementsArray)
        {
            BOOL aTimelineChanged = [self addTimelineElement:animationElementDictionary beginMode:@"absoluteTime"];
            if (aTimelineChanged == YES)
            {
                timelineChanged = YES;
                changeCount++;
            }
        }
        if (timelineChanged == NO)
        {
            continueBuild = NO;
        }
        if (changeCount > 1000)
        {
            continueBuild = NO;
            NSLog(@"addAbsoluteTimeElementsToTimeline changeCount > 1000");
        }
    }
}

//==================================================================================
//	addEventElementsToTimeline:
//==================================================================================

- (void)addEventElementsToTimeline:(NSMutableArray *)animationElementsArray
{
    NSUInteger changeCount = 0;
    BOOL continueBuild = YES;
    while (continueBuild == YES)
    {
        BOOL timelineChanged = NO;
        for (NSMutableDictionary * animationElementDictionary in animationElementsArray)
        {
            BOOL aTimelineChanged = [self addTimelineElement:animationElementDictionary beginMode:@"eventTime"];
            if (aTimelineChanged == YES)
            {
                timelineChanged = YES;
                changeCount++;
            }
        }
        if (timelineChanged == NO)
        {
            continueBuild = NO;
        }
        if (changeCount > 1000)
        {
            continueBuild = NO;
            NSLog(@"addEventElementsToTimeline changeCount > 1000");
        }
    }
}

//==================================================================================
//	reorderTimelineRows
//==================================================================================

- (void)reorderTimelineRows
{
    int rowIndex = 0;
    for (AnimationTimelineElement * animationTimelineElement in self.timelineElementsArray)
    {
        NSMutableArray * animationTimespanArray = animationTimelineElement.animationTimespanArray;
        
        for (AnimationTimespan * animationTimespan in animationTimespanArray)
        {
            NSRect timespanRect = animationTimespan.timelineRect;
            
            timespanRect.origin.y = rowIndex * timelineItemHeight;
            
            animationTimespan.timelineRect = timespanRect;
        }
        
        rowIndex++;
    }
}

//==================================================================================
//	setTimelineViewSize
//==================================================================================

- (void)setTimelineViewSize
{
    [self.timescaleScrollView setSynchronizedScrollView:self.timelineScrollView];
    self.timescaleScrollView.scrollHorizontal = YES;
    
    [self.timelineScrollView setSynchronizedScrollView:self.labelScrollView];
    
    NSRect documentVisibleRect = (self.timelineScrollView).documentVisibleRect;
    
    [self.labelScrollView setSynchronizedScrollView:self.timelineScrollView];
     
    NSRect frameRect = self.frame;
    
    frameRect.origin.x = 0;
    frameRect.origin.y = 0;
    
    frameRect.size.width = self.timelineMaxSeconds * self.pixelsPerSecond;
    frameRect.size.height = (self.timelineElementsArray).count * timelineItemHeight;
        
    if (frameRect.size.height < documentVisibleRect.size.height)
    {
        frameRect.size.height = documentVisibleRect.size.height;
    }
    
    self.frame = frameRect;
    self.bounds = frameRect;
    
    NSRect timescaleFrameRect = self.animationTimescaleView.frame;
    timescaleFrameRect.origin.x = 0;
    timescaleFrameRect.origin.y = 0;
    timescaleFrameRect.size.width = frameRect.size.width;
    (self.animationTimescaleView).frame = timescaleFrameRect;
    (self.animationTimescaleView).bounds = timescaleFrameRect;
}

//==================================================================================
//	viewResized
//==================================================================================

- (void)viewResized:(NSNotification *)aNotification
{
    [self setTimelineViewSize];
}

//==================================================================================
//	reloadData
//==================================================================================

- (void)reloadData
{
    // build arrays for timeline display -
    // 1) build timelineElementsArray containing all animation elements
    // 2) first pass build of timelineItemsArray for animation elements with absolute begin time
    // 3) second pass build of timelineItemsArray for animation elements with event-driven begin time
    // 4) reorder timelineItemsArray for rows in timeline display

    NSMutableArray * animationElementsArray = [[NSMutableArray alloc] init];

    MacSVGDocument * macSVGDocument = (self.macSVGDocumentWindowController).document;
    NSXMLDocument * svgXmlDocument = macSVGDocument.svgXmlDocument;
    NSXMLElement * rootElement = [svgXmlDocument rootElement];
    
    [self findAnimationElementsInElement:rootElement animationElementsArray:animationElementsArray];
    
    [self.timelineElementsArray removeAllObjects];
    
    [self addAbsoluteTimeElementsToTimeline:animationElementsArray];
    
    [self addEventElementsToTimeline:animationElementsArray];
    
    NSArray * sortedArray = [self.timelineElementsArray sortedArrayUsingFunction:timelineSort context:NULL];
    
    [self.timelineElementsArray setArray:sortedArray];

    [self reorderTimelineRows];
    
    [self setTimelineViewSize];

    [self.timelineLabelsTableViewDelegate reloadView];

    [self refreshDisplayedExportLength];
    [self updateTimeDisplay];
   
    [self setNeedsDisplay:YES];
}

//==================================================================================
//	drawTimelineScale:
//==================================================================================

- (void)drawTimelineScale:(NSRect)dirtyRect
{
    // Drawing code here.
    NSRect frameRect = self.frame;
        
    NSMutableDictionary * textAttributes = [[NSMutableDictionary alloc] init];
    textAttributes[NSForegroundColorAttributeName] = self.grayColor;
    
    if (self.pixelsPerSecond == 0.0f)
    {
        self.pixelsPerSecond = 100.0f;
    }
    
    float tenthInterval = self.pixelsPerSecond * [self majorTickSeconds] / 10.0f;
    
    for (int tickCounter = 0; tickCounter * tenthInterval < frameRect.size.width; tickCounter++)
    {
        float x = floorf(tickCounter * tenthInterval);
        if (x > 0)
        {
            float tickWidth = 1.0f;
            float markerOffset = 0.5f;

            [self.lightGrayColor set];
            
            if ((tickCounter % 10) == 0)
            {
                tickWidth = 2.0f;
                markerOffset = 0.0f;
                [self.grayColor set];
            }
            
            // Set the line width for a single NSBezierPath object.
            NSBezierPath* thePath = [NSBezierPath bezierPath];
            
            float topY = frameRect.size.height;
            
            [thePath moveToPoint:NSMakePoint(x + markerOffset, topY)];
            [thePath lineToPoint:NSMakePoint(x + markerOffset, 0)];

            thePath.lineWidth = tickWidth;

            [thePath stroke];
        }
    }
    
    [self setPlayHeadPosition:self.timeValue];
}

//==================================================================================
//	drawTimelineElements:
//==================================================================================

- (void)drawTimelineElements:(NSRect)dirtyRect
{
    //NSRect frameRect = self.frame;

    for (AnimationTimelineElement * animationTimelineElement in self.timelineElementsArray)
    {
        NSMutableArray * animationTimespanArray = 
                animationTimelineElement.animationTimespanArray;
        
        for (AnimationTimespan * animationTimespan in animationTimespanArray)
        {
            int colorIndex = animationTimespan.colorIndex;

            NSRect timelineRect = animationTimespan.timelineRect;
    
            NSRect offsetTimelineRect = timelineRect;
            offsetTimelineRect.origin.y += 1;
                        
            NSBezierPath * rectPath = [NSBezierPath bezierPathWithRect:offsetTimelineRect];
                        
            switch (colorIndex) 
            {
                case 0:
                    [self.lightGreenColor set];
                    break;
                case 1:
                    [self.lightYellowColor set];
                    break;
                case 2:
                    [self.cyanColor set];
                    break;
                default:
                    [self.redColor set];
                    break;
            }
            
            [rectPath fill];
            
            [self.blackColor set];
            [rectPath stroke];

            NSPoint descriptionPoint = NSMakePoint(offsetTimelineRect.origin.x + 5, offsetTimelineRect.origin.y + 5);
            
            NSString * description = animationTimelineElement.elementDescription;
            
            [description drawAtPoint:descriptionPoint withAttributes:0];

        }
    }
}

//==================================================================================
//	isFlipped
//==================================================================================

- (BOOL) isFlipped
{
    return YES;
}

//==================================================================================
//	mouse handling - click and drag to scroll, click to select, right-click for a menu
//==================================================================================

static const CGFloat kTimelineDragThreshold = 3.0;
static const CGFloat kExportMarkerGrab = 5.0;

#pragma mark Zoom

static const float kMinPixelsPerSecond = 10.0f;
static const float kMaxPixelsPerSecond = 400.0f;

// seconds between the numbered ticks: enough room for the label, and a tidy number
- (double)majorTickSeconds
{
    double pixels = MAX(self.pixelsPerSecond, 1.0);
    NSArray * choices = @[@1, @2, @5, @10, @30, @60];
    for (NSNumber * choice in choices)
    {
        if (choice.doubleValue * pixels >= 64.0)
        {
            return choice.doubleValue;
        }
    }
    return 120.0;
}

- (void)setZoomPixelsPerSecond:(float)pixelsPerSecond
{
    pixelsPerSecond = MAX(kMinPixelsPerSecond, MIN(kMaxPixelsPerSecond, pixelsPerSecond));
    if (fabs(pixelsPerSecond - self.pixelsPerSecond) < 0.01)
    {
        return;
    }
    NSScrollView * scrollView = [self scrollViewForPanning];
    double leftSeconds = scrollView.contentView.bounds.origin.x / MAX(self.pixelsPerSecond, 1.0);

    self.pixelsPerSecond = pixelsPerSecond;
    [self reloadData];

    NSClipView * clipView = scrollView.contentView;
    NSRect proposed = clipView.bounds;
    proposed.origin.x = leftSeconds * pixelsPerSecond;
    NSPoint origin = [clipView constrainBoundsRect:proposed].origin;
    [clipView scrollToPoint:origin];
    [scrollView reflectScrolledClipView:clipView];

    [self.window invalidateCursorRectsForView:self];
    [self.animationTimescaleView setNeedsDisplay:YES];
    [self setNeedsDisplay:YES];
}

- (void)fitZoomToSeconds:(double)seconds
{
    if (seconds <= 0)
    {
        return;
    }
    CGFloat width = [self scrollViewForPanning].contentView.bounds.size.width - 16.0;
    [self setZoomPixelsPerSecond:(float)(width / seconds)];
    NSScrollView * scrollView = [self scrollViewForPanning];
    [scrollView.contentView scrollToPoint:NSMakePoint(0, scrollView.contentView.bounds.origin.y)];
    [scrollView reflectScrolledClipView:scrollView.contentView];
}

#pragma mark Breakpoints

static const CGFloat kBreakpointGrab = 6.0;

- (NSMutableArray<NSNumber *> *)breakpoints
{
    if (_breakpoints == nil)
    {
        _breakpoints = [NSMutableArray array];
        _draggingBreakpointIndex = -1;
    }
    return _breakpoints;
}

- (void)addBreakpointAtSeconds:(double)seconds
{
    seconds = round(MAX(0.01, seconds) * 100.0) / 100.0;
    for (NSNumber * existing in self.breakpoints)
    {
        if (fabs(existing.doubleValue - seconds) < 0.005)
        {
            return;
        }
    }
    [self.breakpoints addObject:@(seconds)];
    [self.breakpoints sortUsingSelector:@selector(compare:)];
    [self setNeedsDisplay:YES];
}

// index of the breakpoint marker under the point, or -1
- (NSInteger)breakpointIndexAtPoint:(NSPoint)point
{
    for (NSUInteger i = 0; i < self.breakpoints.count; i++)
    {
        CGFloat x = self.breakpoints[i].doubleValue * self.pixelsPerSecond;
        if (fabs(point.x - x) <= kBreakpointGrab)
        {
            return (NSInteger)i;
        }
    }
    return -1;
}

- (void)drawBreakpoints
{
    NSRect visible = self.visibleRect;
    NSColor * color = [NSColor colorWithCalibratedRed:0.8 green:0.05 blue:0.05 alpha:1.0];
    NSDictionary * attributes = @{NSFontAttributeName: [NSFont systemFontOfSize:9 weight:NSFontWeightSemibold],
            NSForegroundColorAttributeName: color};
    for (NSNumber * number in self.breakpoints)
    {
        CGFloat x = round(number.doubleValue * self.pixelsPerSecond) + 0.5;
        NSBezierPath * line = [NSBezierPath bezierPath];
        [line moveToPoint:NSMakePoint(x, NSMinY(self.bounds))];
        [line lineToPoint:NSMakePoint(x, NSMaxY(self.bounds))];
        line.lineWidth = 1.0;
        [[color colorWithAlphaComponent:0.7] set];
        [line stroke];

        NSRect dot = NSMakeRect(x - 5, visible.origin.y + 2, 10, 10);
        [color set];
        [[NSBezierPath bezierPathWithOvalInRect:dot] fill];
        NSString * label = [AnimationLoopEstimator stringForSeconds:number.doubleValue];
        [label drawAtPoint:NSMakePoint(x + 7, visible.origin.y + 1) withAttributes:attributes];
    }
}

// The breakpoint commands, for the right-click menus of the timeline and of its ruler.
// clickSeconds is where the user clicked, or negative when the click was not on the time axis.
- (NSMenuItem *)breakpointItemWithTitle:(NSString *)title action:(SEL)action keyEquivalent:(NSString *)key
{
    NSMenuItem * item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    return item;
}

- (NSArray<NSMenuItem *> *)breakpointMenuItemsForClickSeconds:(double)clickSeconds
{
    NSMutableArray * items = [NSMutableArray array];
    NSMenuItem * item = nil;
    if (clickSeconds >= 0.01 && clickSeconds <= self.timelineMaxSeconds)
    {
        item = [self breakpointItemWithTitle:[NSString stringWithFormat:@"Add Breakpoint Here (%@ s)",
                [AnimationLoopEstimator stringForSeconds:clickSeconds]]
                action:@selector(timelineAddBreakpoint:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = @(clickSeconds);
        item.enabled = YES;
        [items addObject:item];
    }
    item = [self breakpointItemWithTitle:@"Add Breakpoint at Current Time" action:@selector(timelineAddBreakpoint:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = @(self.timeValue);
    item.enabled = YES;
    [items addObject:item];
    for (NSNumber * number in self.breakpoints)
    {
        if (clickSeconds >= 0 && fabs(number.doubleValue - clickSeconds) * self.pixelsPerSecond <= kBreakpointGrab + 4)
        {
            item = [self breakpointItemWithTitle:[NSString stringWithFormat:@"Remove Breakpoint at %@ s",
                    [AnimationLoopEstimator stringForSeconds:number.doubleValue]]
                    action:@selector(timelineRemoveBreakpoint:) keyEquivalent:@""];
            item.target = self;
            item.representedObject = number;
            item.enabled = YES;
            [items addObject:item];
        }
    }
    item = [self breakpointItemWithTitle:@"Remove All Breakpoints" action:@selector(timelineRemoveAllBreakpoints:) keyEquivalent:@""];
    item.target = self;
    item.enabled = (self.breakpoints.count > 0);
    [items addObject:item];
    return items;
}

- (void)timelineAddBreakpoint:(NSMenuItem *)sender
{
    [self addBreakpointAtSeconds:[sender.representedObject doubleValue]];
}

- (void)timelineRemoveBreakpoint:(NSMenuItem *)sender
{
    [self.breakpoints removeObject:sender.representedObject];
    [self setNeedsDisplay:YES];
}

- (void)timelineRemoveAllBreakpoints:(NSMenuItem *)sender
{
    [self.breakpoints removeAllObjects];
    [self setNeedsDisplay:YES];
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event
{
    return YES;
}

- (void)resetCursorRects
{
    NSRect visible = self.visibleRect;
    double markerSeconds = [self exportMarkerSeconds];
    if (markerSeconds > 0)
    {
        CGFloat markerX = markerSeconds * self.pixelsPerSecond;
        NSRect left = NSMakeRect(visible.origin.x, visible.origin.y, MAX(0, markerX - kExportMarkerGrab - visible.origin.x), visible.size.height);
        NSRect strip = NSMakeRect(markerX - kExportMarkerGrab, visible.origin.y, kExportMarkerGrab * 2, visible.size.height);
        NSRect right = NSMakeRect(markerX + kExportMarkerGrab, visible.origin.y, MAX(0, NSMaxX(visible) - markerX - kExportMarkerGrab), visible.size.height);
        [self addCursorRect:NSIntersectionRect(left, visible) cursor:[NSCursor openHandCursor]];
        [self addCursorRect:NSIntersectionRect(strip, visible) cursor:[NSCursor resizeLeftRightCursor]];
        [self addCursorRect:NSIntersectionRect(right, visible) cursor:[NSCursor openHandCursor]];
    }
    else
    {
        [self addCursorRect:visible cursor:[NSCursor openHandCursor]];
    }
}

// the chosen export length, in seconds, or 0 if none; follows the mouse while the marker is dragged
- (double)exportMarkerSeconds
{
    if (self.exportMarkerDragging)
    {
        return self.exportMarkerDragSeconds;
    }
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    return [AnimationLoopEstimator storedExportSecondsForRootElement:macSVGDocument.svgXmlDocument.rootElement];
}

- (BOOL)point:(NSPoint)point isOnExportMarker:(double)markerSeconds
{
    if (markerSeconds <= 0)
    {
        return NO;
    }
    return fabs(point.x - markerSeconds * self.pixelsPerSecond) <= kExportMarkerGrab;
}

- (void)drawExportMarker
{
    double seconds = [self exportMarkerSeconds];
    if (seconds <= 0)
    {
        return;
    }
    CGFloat x = round(seconds * self.pixelsPerSecond) + 0.5;
    NSRect visible = self.visibleRect;

    NSBezierPath * line = [NSBezierPath bezierPath];
    [line moveToPoint:NSMakePoint(x, NSMinY(self.bounds))];
    [line lineToPoint:NSMakePoint(x, NSMaxY(self.bounds))];
    line.lineWidth = 2.0;
    CGFloat dash[2] = {6.0, 3.0};
    [line setLineDash:dash count:2 phase:0];
    [[NSColor colorWithCalibratedRed:0.85 green:0.1 blue:0.1 alpha:0.9] set];
    [line stroke];

    NSString * label = [NSString stringWithFormat:@"Export end %@ s", [AnimationLoopEstimator stringForSeconds:seconds]];
    NSDictionary * attributes = @{NSFontAttributeName: [NSFont systemFontOfSize:10 weight:NSFontWeightSemibold],
            NSForegroundColorAttributeName: NSColor.whiteColor};
    NSSize size = [label sizeWithAttributes:attributes];
    NSRect flag = NSMakeRect(x - size.width - 10, visible.origin.y + 2, size.width + 8, size.height + 2);
    if (flag.origin.x < visible.origin.x)
    {
        flag.origin.x = x + 4;
    }
    [[NSColor colorWithCalibratedRed:0.85 green:0.1 blue:0.1 alpha:0.95] set];
    [[NSBezierPath bezierPathWithRoundedRect:flag xRadius:3 yRadius:3] fill];
    [label drawAtPoint:NSMakePoint(flag.origin.x + 4, flag.origin.y + 1) withAttributes:attributes];
}

// the length shown beside the current time: the stored export length, else the estimated loop
- (void)refreshDisplayedExportLength
{
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    NSXMLElement * root = macSVGDocument.svgXmlDocument.rootElement;
    double stored = [AnimationLoopEstimator storedExportSecondsForRootElement:root];
    if (stored > 0)
    {
        self.displayedExportSeconds = stored;
        self.displayedExportIsStored = YES;
    }
    else
    {
        self.displayedExportSeconds = [AnimationLoopEstimator estimateForRootElement:root].seconds;
        self.displayedExportIsStored = NO;
    }
}

// "15.37" or "15.37 -/- 20.4" with the export length
- (NSString *)timeDisplayStringForSeconds:(float)seconds
{
    double exportSeconds = self.exportMarkerDragging ? self.exportMarkerDragSeconds : self.displayedExportSeconds;
    NSString * current = [NSString stringWithFormat:@"%.2f", seconds];
    if (exportSeconds > 0)
    {
        return [NSString stringWithFormat:@"%@ -/- %@", current, [AnimationLoopEstimator stringForSeconds:exportSeconds]];
    }
    return current;
}

// rewrites the current time field, after the export length changes
- (void)updateTimeDisplay
{
    NSTextField * field = self.macSVGDocumentWindowController.svgWebKitController.currentTimeTextField;
    if ((field == nil) || [field.stringValue isEqualToString:@"N/A"])
    {
        return;
    }
    field.stringValue = [self timeDisplayStringForSeconds:self.timeValue];
    BOOL dragging = self.exportMarkerDragging;
    if (self.displayedExportSeconds > 0 || dragging)
    {
        field.toolTip = (self.displayedExportIsStored || dragging) ?
                @"Current time / export length" : @"Current time / estimated loop length for export";
    }
    else
    {
        field.toolTip = @"Current time";
    }
}

- (void)commitExportSeconds:(double)seconds
{
    if ([self.macSVGDocumentWindowController refusesEditing])
    {
        return;
    }
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    NSXMLElement * root = macSVGDocument.svgXmlDocument.rootElement;
    double old = [AnimationLoopEstimator storedExportSecondsForRootElement:root];
    if ((old <= 0 && seconds <= 0) || (fabs(old - seconds) < 0.0005))
    {
        return;
    }
    [MCPDocumentEditor setExportSeconds:seconds document:macSVGDocument];
    [self.window invalidateCursorRectsForView:self];
    [self setNeedsDisplay:YES];
}

- (NSScrollView *)scrollViewForPanning
{
    return self.timelineScrollView ?: self.enclosingScrollView;
}

- (NSInteger)rowIndexAtPoint:(NSPoint)point
{
    if (point.y < 0)
    {
        return -1;
    }
    NSInteger rowIndex = (NSInteger)(point.y / timelineItemHeight);
    if (rowIndex >= (NSInteger)self.timelineElementsArray.count)
    {
        return -1;
    }
    return rowIndex;
}

- (void)mouseDown:(NSEvent *)event
{
    NSPoint clickPoint = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger breakpointIndex = [self breakpointIndexAtPoint:clickPoint];
    if (breakpointIndex >= 0)
    {
        self.draggingBreakpointIndex = breakpointIndex;
        [[NSCursor resizeLeftRightCursor] push];
        return;
    }
    double markerSeconds = [self exportMarkerSeconds];
    if ([self point:clickPoint isOnExportMarker:markerSeconds] && (self.macSVGDocumentWindowController.editorState.isViewOnly == NO))
    {
        self.exportMarkerDragging = YES;
        self.exportMarkerDragSeconds = markerSeconds;
        [[NSCursor resizeLeftRightCursor] push];
        return;
    }

    NSScrollView * scrollView = [self scrollViewForPanning];
    self.dragStartWindowPoint = event.locationInWindow;
    self.dragStartOrigin = scrollView.contentView.bounds.origin;
    self.timelineDragged = NO;
}

- (void)mouseDragged:(NSEvent *)event
{
    if (self.draggingBreakpointIndex >= 0 && self.draggingBreakpointIndex < (NSInteger)self.breakpoints.count)
    {
        NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
        double seconds = round(point.x / self.pixelsPerSecond * 100.0) / 100.0;
        seconds = MAX(0.01, MIN(seconds, self.timelineMaxSeconds));
        self.breakpoints[self.draggingBreakpointIndex] = @(seconds);
        [self setNeedsDisplay:YES];
        [self autoscroll:event];
        return;
    }
    if (self.exportMarkerDragging)
    {
        NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
        double seconds = round(point.x / self.pixelsPerSecond * 10.0) / 10.0;
        seconds = MAX(0.1, MIN(seconds, self.timelineMaxSeconds));
        self.exportMarkerDragSeconds = seconds;
        [self updateTimeDisplay];
        [self setNeedsDisplay:YES];
        [self autoscroll:event];
        return;
    }

    NSScrollView * scrollView = [self scrollViewForPanning];
    NSClipView * clipView = scrollView.contentView;

    NSPoint current = event.locationInWindow;
    CGFloat deltaX = current.x - self.dragStartWindowPoint.x;
    CGFloat deltaY = current.y - self.dragStartWindowPoint.y;

    if ((self.timelineDragged == NO) && (fabs(deltaX) < kTimelineDragThreshold) && (fabs(deltaY) < kTimelineDragThreshold))
    {
        return;
    }
    if (self.timelineDragged == NO)
    {
        self.timelineDragged = YES;
        [[NSCursor closedHandCursor] push];
    }

    // the content follows the mouse, like the hand tool in a web view; this view is flipped
    NSPoint newOrigin = NSMakePoint(self.dragStartOrigin.x - deltaX, self.dragStartOrigin.y + deltaY);
    NSRect proposed = clipView.bounds;
    proposed.origin = newOrigin;
    newOrigin = [clipView constrainBoundsRect:proposed].origin;

    [clipView scrollToPoint:newOrigin];
    [scrollView reflectScrolledClipView:clipView];
}

- (void)mouseUp:(NSEvent *)event
{
    if (self.draggingBreakpointIndex >= 0)
    {
        self.draggingBreakpointIndex = -1;
        [NSCursor pop];
        [self.breakpoints sortUsingSelector:@selector(compare:)];
        [self setNeedsDisplay:YES];
        return;
    }

    if (self.exportMarkerDragging)
    {
        double seconds = self.exportMarkerDragSeconds;
        self.exportMarkerDragging = NO;
        [NSCursor pop];
        [self commitExportSeconds:seconds];
        [self.window invalidateCursorRectsForView:self];
        [self setNeedsDisplay:YES];
        return;
    }

    if (self.timelineDragged == YES)
    {
        [NSCursor pop];
        self.timelineDragged = NO;
        [self.window invalidateCursorRectsForView:self];
        return;
    }

    // a click without a drag selects the animation element in that row
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger rowIndex = [self rowIndexAtPoint:point];
    if (rowIndex >= 0)
    {
        [self.timelineLabelsTableViewDelegate selectTimelineRow:rowIndex];
    }
}

- (void)selectXMLElementWithMacsvgid:(NSString *)macsvgid
{
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    NSXMLElement * xmlElement = [macSVGDocument xmlElementForMacsvgid:macsvgid];
    if (xmlElement == nil)
    {
        NSBeep();
        return;
    }

    XMLOutlineController * outlineController = self.macSVGDocumentWindowController.xmlOutlineController;
    NSXMLNode * ancestor = xmlElement.parent;
    NSMutableArray * chain = [NSMutableArray array];
    while (ancestor != nil)
    {
        [chain insertObject:ancestor atIndex:0];
        ancestor = ancestor.parent;
    }
    for (NSXMLNode * node in chain)
    {
        if (node.kind == NSXMLElementKind)
        {
            [outlineController.xmlOutlineView expandItem:node];
        }
    }
    [outlineController selectElement:xmlElement];

    NSInteger outlineRow = outlineController.xmlOutlineView.selectedRow;
    if (outlineRow != -1)
    {
        [outlineController.xmlOutlineView scrollRowToVisible:outlineRow];
    }
}

- (NSMenu *)menuForEvent:(NSEvent *)event
{
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    double clickSeconds = round(point.x / self.pixelsPerSecond * 10.0) / 10.0;
    return [self contextMenuForRow:[self rowIndexAtPoint:point] clickSeconds:clickSeconds];
}

// The menu for a row of the timeline or of the list of elements beside it.
// clickSeconds is where the user clicked, or negative when the click was not on the time axis.
- (NSMenu *)contextMenuForRow:(NSInteger)rowIndex clickSeconds:(double)clickSeconds
{
    NSMenu * menu = [[NSMenu alloc] initWithTitle:@"Timeline"];
    menu.autoenablesItems = NO;
    BOOL canEdit = (self.macSVGDocumentWindowController.editorState.isViewOnly == NO);

    if (rowIndex >= 0)
    {
        [self.timelineLabelsTableViewDelegate selectTimelineRow:rowIndex];
        AnimationTimelineElement * timelineElement = self.timelineElementsArray[rowIndex];

        NSMenuItem * item = [menu addItemWithTitle:
                [NSString stringWithFormat:@"Select %@ Element", timelineElement.tagName]
                action:@selector(timelineSelectAnimationElement:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = timelineElement;
        item.enabled = YES;

        if (timelineElement.parentMacsvgid.length > 0)
        {
            item = [menu addItemWithTitle:
                    [NSString stringWithFormat:@"Select Target Element %@", timelineElement.parentID ?: @""]
                    action:@selector(timelineSelectTargetElement:) keyEquivalent:@""];
            item.target = self;
            item.representedObject = timelineElement;
            item.enabled = YES;
        }

        [menu addItem:[NSMenuItem separatorItem]];

        item = [menu addItemWithTitle:@"Assign Unique ID to Animation Element"
                action:@selector(timelineAssignID:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = timelineElement;
        item.enabled = canEdit && (timelineElement.elementID.length == 0);

        if (timelineElement.parentMacsvgid.length > 0)
        {
            BOOL targetHasID = ([timelineElement.parentID hasPrefix:@"("] == NO) && (timelineElement.parentID.length > 0);
            item = [menu addItemWithTitle:@"Assign Unique ID to Target Element"
                    action:@selector(timelineAssignTargetID:) keyEquivalent:@""];
            item.target = self;
            item.representedObject = timelineElement;
            item.enabled = canEdit && (targetHasID == NO);
        }

        [menu addItem:[NSMenuItem separatorItem]];
    }

    NSMenuItem * item = [menu addItemWithTitle:@"Scroll to Start" action:@selector(timelineScrollToStart:) keyEquivalent:@""];
    item.target = self;
    item.enabled = YES;

    [menu addItem:[NSMenuItem separatorItem]];

    // breakpoints: the animation pauses when it reaches one
    for (NSMenuItem * breakpointItem in [self breakpointMenuItemsForClickSeconds:clickSeconds])
    {
        [menu addItem:breakpointItem];
    }

    [menu addItem:[NSMenuItem separatorItem]];

    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    NSXMLElement * root = macSVGDocument.svgXmlDocument.rootElement;
    double stored = [AnimationLoopEstimator storedExportSecondsForRootElement:root];
    AnimationLoopEstimate * estimate = [AnimationLoopEstimator estimateForRootElement:root];

    NSString * header = (stored > 0) ?
            [NSString stringWithFormat:@"Export length: %@ s", [AnimationLoopEstimator stringForSeconds:stored]] :
            @"Export length: not set";
    item = [menu addItemWithTitle:header action:NULL keyEquivalent:@""];
    item.enabled = NO;

    if (clickSeconds >= 0.1 && clickSeconds <= self.timelineMaxSeconds)
    {
        item = [menu addItemWithTitle:[NSString stringWithFormat:@"Set Export Length Here (%@ s)",
                [AnimationLoopEstimator stringForSeconds:clickSeconds]]
                action:@selector(timelineSetExportLength:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = @(clickSeconds);
        item.enabled = canEdit;
    }

    if (estimate.seconds > 0)
    {
        item = [menu addItemWithTitle:[NSString stringWithFormat:@"Set Export Length to %@ Loop (%@ s)",
                estimate.seamless ? @"Seamless" : @"Estimated",
                [AnimationLoopEstimator stringForSeconds:estimate.seconds]]
                action:@selector(timelineSetExportLength:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = @(estimate.seconds);
        item.toolTip = estimate.explanation;
        item.enabled = canEdit;
    }

    item = [menu addItemWithTitle:@"Set Export Length…" action:@selector(timelinePromptExportLength:) keyEquivalent:@""];
    item.target = self;
    item.enabled = canEdit;

    item = [menu addItemWithTitle:@"Clear Export Length" action:@selector(timelineSetExportLength:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = @0;
    item.enabled = canEdit && (stored > 0);

    return menu;
}

- (void)timelineSelectAnimationElement:(NSMenuItem *)sender
{
    AnimationTimelineElement * timelineElement = sender.representedObject;
    [self selectXMLElementWithMacsvgid:timelineElement.macsvgid];
}

- (void)timelineSelectTargetElement:(NSMenuItem *)sender
{
    AnimationTimelineElement * timelineElement = sender.representedObject;
    [self selectXMLElementWithMacsvgid:timelineElement.parentMacsvgid];
}

- (void)assignIDToElementWithMacsvgid:(NSString *)macsvgid
{
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    NSXMLElement * xmlElement = [macSVGDocument xmlElementForMacsvgid:macsvgid];
    if (xmlElement != nil)
    {
        [ElementIDController assignMissingIDsToElements:@[xmlElement]
                windowController:self.macSVGDocumentWindowController];
    }
}

- (void)timelineAssignID:(NSMenuItem *)sender
{
    AnimationTimelineElement * timelineElement = sender.representedObject;
    [self assignIDToElementWithMacsvgid:timelineElement.macsvgid];
}

- (void)timelineAssignTargetID:(NSMenuItem *)sender
{
    AnimationTimelineElement * timelineElement = sender.representedObject;
    [self assignIDToElementWithMacsvgid:timelineElement.parentMacsvgid];
}

- (void)timelineSetExportLength:(NSMenuItem *)sender
{
    [self commitExportSeconds:[sender.representedObject doubleValue]];
}

- (void)timelinePromptExportLength:(id)sender
{
    if ([self.macSVGDocumentWindowController refusesEditing])
    {
        return;
    }
    MacSVGDocument * macSVGDocument = self.macSVGDocumentWindowController.document;
    double current = [AnimationLoopEstimator defaultExportSecondsForDocument:macSVGDocument note:NULL];

    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = @"Export Length";
    alert.informativeText = @"How many seconds of the animation should video and animated GIF exports include? "
            @"The length is saved in the document.";
    NSTextField * field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 120, 24)];
    field.stringValue = [AnimationLoopEstimator stringForSeconds:current];
    alert.accessoryView = field;
    [alert addButtonWithTitle:@"Set"];
    [alert addButtonWithTitle:@"Cancel"];
    alert.window.initialFirstResponder = field;

    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response == NSAlertFirstButtonReturn)
        {
            double seconds = field.doubleValue;
            if (seconds > 0)
            {
                [self commitExportSeconds:seconds];
            }
            else
            {
                NSBeep();
            }
        }
    }];
}

- (void)timelineScrollToStart:(id)sender
{
    NSScrollView * scrollView = [self scrollViewForPanning];
    NSClipView * clipView = scrollView.contentView;
    [clipView scrollToPoint:NSMakePoint(0, clipView.bounds.origin.y)];
    [scrollView reflectScrolledClipView:clipView];
}

//==================================================================================
//	drawRect:
//==================================================================================

- (void)drawRect:(NSRect)dirtyRect
{
    [self.whiteColor set];
    [NSBezierPath fillRect:dirtyRect];
    
    [self drawTimelineScale:dirtyRect];
    
    [self drawTimelineElements:dirtyRect];

    [self drawExportMarker];

    [self drawBreakpoints];
}

@end
