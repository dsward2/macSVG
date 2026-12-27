//
//  MacSVGToolModes.h
//  macSVG
//
//  The tools in the tool palette, for Objective-C and Swift. Each number is also the
//  button's position in the window controller's toolButtonsArray.
//

#import <Foundation/Foundation.h>

#define toolModeNone 0
#define toolModeArrowCursor 1
#define toolModeRect 2
#define toolModeCircle 3
#define toolModeEllipse 4
#define toolModeCrosshairCursor 5
#define toolModePolyline 6
#define toolModePolygon 7
#define toolModeLine 8
#define toolModePlugin 9
#define toolModeText 10
#define toolModeImage 11
#define toolModePath 12
#define toolModeMagnifier 13
#define toolModeHand 14
#define toolModeFreehand 15
#define toolModeTransform 16    // palette button only; while active, currentToolMode is toolModePlugin

// The tools that change nothing. The others are not there while someone can only view a document.
static inline BOOL MacSVGIsViewingToolMode(NSUInteger toolMode)
{
    return (toolMode == toolModeArrowCursor) || (toolMode == toolModeMagnifier) || (toolMode == toolModeHand);
}
