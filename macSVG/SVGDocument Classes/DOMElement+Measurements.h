//
//  DOMElement+Measurements.h
//  macSVG
//
//  Reads matrices, boxes and points from an element of the web page as plain numbers.
//
//  Do not read them with callWebScriptMethod:. It returns a wrapper object, and WebKit finds
//  wrappers by memory address. After a reload it can return one that belongs to the old page,
//  and every value of that is missing.
//

#import <WebKit/WebKit.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface DOMElement (MacSVGMeasurements)

// Calls a JavaScript method of the element, and returns the named properties of its result.
// Returns nil unless every one is a finite number.
- (NSArray<NSNumber *> *)macSVGNumbersFromMethod:(NSString *)methodName
        arguments:(NSArray<NSNumber *> *)arguments properties:(NSArray<NSString *> *)propertyNames;

// These return NO, and leave the value alone, if the element cannot be measured.
- (BOOL)getMacSVGCTM:(CGAffineTransform *)matrix;           // to the coordinates of the drawing
- (BOOL)getMacSVGScreenCTM:(CGAffineTransform *)matrix;     // to client coordinates, including zoom
- (BOOL)getMacSVGBBox:(NSRect *)box;

@end

#pragma clang diagnostic pop
