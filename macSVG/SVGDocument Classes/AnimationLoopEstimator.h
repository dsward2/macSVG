//
//  AnimationLoopEstimator.h
//  macSVG
//
//  Works out how long an exported video or animated GIF should be, from the animations in
//  a document, and keeps the length the user or an AI app has chosen.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocument;

// the root svg attribute that holds the chosen export length, in seconds
extern NSString * const kExportDurationAttribute;

@interface AnimationLoopEstimate : NSObject

@property (assign) double seconds;              // 0 when nothing in the document animates
@property (assign) BOOL seamless;               // every repeating animation finishes whole cycles
@property (copy) NSString * explanation;        // one sentence for the user

@end

@interface AnimationLoopEstimator : NSObject

+ (AnimationLoopEstimate *)estimateForRootElement:(NSXMLElement *)rootElement;

// the length stored in the document, or 0 if none
+ (double)storedExportSecondsForRootElement:(NSXMLElement *)rootElement;
// stores a length; 0 or less removes it
+ (void)setStoredExportSeconds:(double)seconds onRootElement:(NSXMLElement *)rootElement;

// The length to offer in an export dialog: the stored length, else the estimate, else 5 seconds.
// note receives a short explanation of where the number came from.
+ (double)defaultExportSecondsForDocument:(MacSVGDocument *)document note:(NSString **)note;

+ (NSString *)stringForSeconds:(double)seconds;

@end
