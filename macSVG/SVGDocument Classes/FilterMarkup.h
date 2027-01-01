//
//  FilterMarkup.h
//  macSVG
//
//  Reads filter markup back into the settings that the Filter Generator works with, and puts changed
//  settings back into the original markup without disturbing the rest of it.
//

#import <Cocoa/Cocoa.h>

// a temporary mark on the animations that the generator cannot edit; it is never written out
extern NSString * const kFilterKeptAnimationMark;

NSArray<NSXMLElement *> * FilterChildElements(NSXMLElement * element);
BOOL FilterIsAnimationElement(NSXMLNode * node);
void FilterRemoveAttributeEverywhere(NSXMLElement * element, NSString * name);

// a copy to work on: no macsvgid attributes, and color properties moved from style to attributes
NSXMLElement * FilterNormalizedCopy(NSXMLElement * element);
NSXMLElement * FilterCopyWithoutAnimations(NSXMLElement * element);

// "#rrggbb" for any opaque CSS color that needs no context, otherwise nil
NSString * FilterHexColor(NSString * text);

// the same numbers (within the four decimals that the generator writes) or the same color or text
BOOL FilterValuesMatch(NSString * first, NSString * second);

// seconds, for a plain time such as 2s, 500ms or 1.5; NAN for anything else
double FilterSeconds(NSString * text);

// @{@"type":, @"params":} for an effect without its animations, or nil if the generator has no such settings
NSDictionary * FilterReadEffect(NSXMLElement * element);

// @{@"element":, @"attribute":, @"from":, @"to":, @"dur":, @"delay":, @"forever":, @"reverse":, @"smooth":}
// or nil if it is not the kind of animation the generator makes
NSDictionary * FilterReadAnimation(NSXMLElement * animate, NSXMLElement * parent);

// The original effect with only what the user changed. "loaded" is what the generator wrote for the effect
// when it was read, and "generated" is what it writes now; where they agree, the original text stays.
NSXMLElement * FilterMergeEffect(NSXMLElement * generated, NSXMLElement * loaded, NSXMLElement * source);

// A fade is two elements: a small picture that goes from opaque to clear and fills the region of the filter, and a
// composite that keeps its input where the picture is opaque. The picture is a PNG, since that is what every program
// and the checks of AI edits accept. Its settings are in a comment inside it: @"toward" (bottom, top, left or right),
// @"start" and @"end" (percent of the object) and @"margin" (percent of the region around the object).
NSString * FilterFadePicture(NSDictionary * settings);
NSDictionary * FilterReadFadePicture(NSString * address);      // nil if it is another picture
