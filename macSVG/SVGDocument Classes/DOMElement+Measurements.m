//
//  DOMElement+Measurements.m
//  macSVG
//

#import "DOMElement+Measurements.h"
#import <JavaScriptCore/JavaScriptCore.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wdeprecated-implementations"

static JSValueRef propertyOfObject(JSContextRef context, JSObjectRef object, NSString * name)
{
    JSValueRef exception = NULL;
    JSStringRef nameString = JSStringCreateWithCFString((__bridge CFStringRef)name);
    JSValueRef value = JSObjectGetProperty(context, object, nameString, &exception);
    JSStringRelease(nameString);
    
    return (exception == NULL) ? value : NULL;
}

@implementation DOMElement (MacSVGMeasurements)

//==================================================================================
//	macSVGNumbersFromMethod:arguments:properties:
//==================================================================================

- (NSArray<NSNumber *> *)macSVGNumbersFromMethod:(NSString *)methodName
        arguments:(NSArray<NSNumber *> *)arguments properties:(NSArray<NSString *> *)propertyNames
{
    JSContextRef context = self.ownerDocument.webFrame.globalContext;   // NULL for an element of an old page
    JSObjectRef element = (context != NULL) ? [self JSObject] : NULL;
    
    if (element == NULL)
    {
        return nil;
    }
    
    JSValueRef method = propertyOfObject(context, element, methodName);
    
    if ((method == NULL) || (JSValueIsObject(context, method) == false) ||
            (JSObjectIsFunction(context, (JSObjectRef)method) == false))
    {
        return nil;     // for example, an HTML element has no getCTM
    }
    
    JSValueRef argumentValues[8];
    size_t argumentCount = MIN(arguments.count, (NSUInteger)8);
    
    for (size_t i = 0; i < argumentCount; i++)
    {
        argumentValues[i] = JSValueMakeNumber(context, arguments[i].doubleValue);
    }
    
    JSValueRef exception = NULL;
    JSValueRef result = JSObjectCallAsFunction(context, (JSObjectRef)method, element,
            argumentCount, argumentValues, &exception);
    
    if ((exception != NULL) || (result == NULL) || (JSValueIsObject(context, result) == false))
    {
        return nil;
    }
    
    NSMutableArray<NSNumber *> * numbers = [NSMutableArray arrayWithCapacity:propertyNames.count];
    
    for (NSString * propertyName in propertyNames)
    {
        JSValueRef value = propertyOfObject(context, (JSObjectRef)result, propertyName);
        double number = (value != NULL) ? JSValueToNumber(context, value, NULL) : NAN;
        
        if (isfinite(number) == 0)
        {
            return nil;
        }
        
        [numbers addObject:@(number)];
    }
    
    return numbers;
}

//==================================================================================
//	matrices and boxes
//==================================================================================

- (BOOL)getMacSVGMatrix:(CGAffineTransform *)matrix fromMethod:(NSString *)methodName
{
    NSArray<NSNumber *> * n = [self macSVGNumbersFromMethod:methodName arguments:nil
            properties:@[@"a", @"b", @"c", @"d", @"e", @"f"]];
    
    if (n == nil)
    {
        return NO;
    }
    
    *matrix = CGAffineTransformMake(n[0].doubleValue, n[1].doubleValue, n[2].doubleValue,
            n[3].doubleValue, n[4].doubleValue, n[5].doubleValue);
    return YES;
}

- (BOOL)getMacSVGCTM:(CGAffineTransform *)matrix
{
    return [self getMacSVGMatrix:matrix fromMethod:@"getCTM"];
}

- (BOOL)getMacSVGScreenCTM:(CGAffineTransform *)matrix
{
    return [self getMacSVGMatrix:matrix fromMethod:@"getScreenCTM"];
}

- (BOOL)getMacSVGBBox:(NSRect *)box
{
    NSArray<NSNumber *> * n = [self macSVGNumbersFromMethod:@"getBBox" arguments:nil
            properties:@[@"x", @"y", @"width", @"height"]];
    
    if (n == nil)
    {
        return NO;
    }
    
    *box = NSMakeRect(n[0].doubleValue, n[1].doubleValue, n[2].doubleValue, n[3].doubleValue);
    return YES;
}

@end

#pragma clang diagnostic pop
