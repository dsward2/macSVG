//
//  TransformDragMath.h
//  TransformAttributeEditor
//
//  Math for dragging one operation of an SVG transform list with the mouse.
//
//  For an element with the transform list  T0 T1 ... Tn, a point in the element's
//  coordinates reaches the page as:   parentCTM * T0 * ... * Tn * point
//
//  When operation Ti is edited, everything is computed in Ti's "output" space,
//  which is reached from the page by the inverse of (parentCTM * T0 ... Ti-1).
//  That space does not change while Ti is dragged.  The grabbed handle, after
//  the operations that follow Ti, is Ti's fixed input point.  Solving for the
//  parameters of Ti which move that point by the same amount as the mouse keeps
//  the handle under the mouse.
//
//  CGAffineTransform uses the same layout as the SVG matrix(a b c d e f).
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <math.h>

static const CGFloat kTransformDragEpsilon = 0.001;

static inline CGFloat TransformDragRadians(CGFloat degrees)
{
    return degrees * M_PI / 180.0;
}

static inline CGFloat TransformDragDegrees(CGFloat radians)
{
    return radians * 180.0 / M_PI;
}

static inline CGFloat TransformDragValue(NSDictionary * transform, NSString * key, CGFloat defaultValue)
{
    NSString * string = transform[key];

    return (string.length > 0) ? string.doubleValue : defaultValue;
}

// The plug-in does not link CoreGraphics, so only its inline functions are used,
// and the others are defined here.
static inline CGAffineTransform TransformDragIdentity(void)
{
    return CGAffineTransformMake(1, 0, 0, 1, 0, 0);
}

// the transform which applies 'first' and then 'second'
static inline CGAffineTransform TransformDragConcat(CGAffineTransform first, CGAffineTransform second)
{
    return CGAffineTransformMake(
            (first.a * second.a) + (first.b * second.c),
            (first.a * second.b) + (first.b * second.d),
            (first.c * second.a) + (first.d * second.c),
            (first.c * second.b) + (first.d * second.d),
            (first.tx * second.a) + (first.ty * second.c) + second.tx,
            (first.tx * second.b) + (first.ty * second.d) + second.ty);
}

static inline BOOL TransformDragCanInvert(CGAffineTransform matrix)
{
    return fabs((matrix.a * matrix.d) - (matrix.b * matrix.c)) > 1e-9;
}

// check TransformDragCanInvert() first
static inline CGAffineTransform TransformDragInvert(CGAffineTransform matrix)
{
    CGFloat determinant = (matrix.a * matrix.d) - (matrix.b * matrix.c);
    
    return CGAffineTransformMake(
            matrix.d / determinant, -matrix.b / determinant,
            -matrix.c / determinant, matrix.a / determinant,
            ((matrix.c * matrix.ty) - (matrix.d * matrix.tx)) / determinant,
            ((matrix.b * matrix.tx) - (matrix.a * matrix.ty)) / determinant);
}

// matrix for one entry of the transforms array
static inline CGAffineTransform TransformDragMatrix(NSDictionary * transform)
{
    NSString * function = transform[@"function"];
    CGAffineTransform matrix = TransformDragIdentity();

    if ([function isEqualToString:@"translate"])
    {
        matrix = CGAffineTransformMake(1, 0, 0, 1,
                TransformDragValue(transform, @"x", 0), TransformDragValue(transform, @"y", 0));
    }
    else if ([function isEqualToString:@"scale"])
    {
        CGFloat scaleX = TransformDragValue(transform, @"x", 1);
        matrix = CGAffineTransformMake(scaleX, 0, 0, TransformDragValue(transform, @"y", scaleX), 0, 0);
    }
    else if ([function isEqualToString:@"rotate"])
    {
        CGFloat angle = TransformDragRadians(TransformDragValue(transform, @"degrees", 0));
        CGFloat x = TransformDragValue(transform, @"x", 0);
        CGFloat y = TransformDragValue(transform, @"y", 0);
        CGFloat cosine = cos(angle);
        CGFloat sine = sin(angle);

        matrix = CGAffineTransformMake(cosine, sine, -sine, cosine,
                x - (cosine * x) + (sine * y), y - (sine * x) - (cosine * y));
    }
    else if ([function isEqualToString:@"skewX"])
    {
        CGFloat angle = TransformDragRadians(TransformDragValue(transform, @"degrees", 0));
        matrix = CGAffineTransformMake(1, 0, tan(angle), 1, 0, 0);
    }
    else if ([function isEqualToString:@"skewY"])
    {
        CGFloat angle = TransformDragRadians(TransformDragValue(transform, @"degrees", 0));
        matrix = CGAffineTransformMake(1, tan(angle), 0, 1, 0, 0);
    }
    else if ([function isEqualToString:@"matrix"])
    {
        matrix = CGAffineTransformMake(
                TransformDragValue(transform, @"m1", 1), TransformDragValue(transform, @"m2", 0),
                TransformDragValue(transform, @"m3", 0), TransformDragValue(transform, @"m4", 1),
                TransformDragValue(transform, @"m5", 0), TransformDragValue(transform, @"m6", 0));
    }

    return matrix;
}

// combined matrix for the transforms in the index range [start, end)
static inline CGAffineTransform TransformDragMatrixForRange(NSArray * transforms, NSInteger start, NSInteger end)
{
    CGAffineTransform matrix = TransformDragIdentity();

    for (NSInteger i = MAX(start, 0); i < MIN(end, (NSInteger)transforms.count); i++)
    {
        // the later operation in the list is applied to the point first
        matrix = TransformDragConcat(TransformDragMatrix(transforms[i]), matrix);
    }

    return matrix;
}

// New parameter values for the dragged operation.
//   start       - the operation as it was at mouse down
//   handlePoint - the grabbed handle, in the input space of the operation (scale and skew)
//   changeX/Y   - whether the handle may change the x or y scale factor
//   startPoint, point - mouse at mouse down and now, in the output space of the operation
// Returns only the values which can be determined from this handle.
static inline NSDictionary<NSString *, NSNumber *> * TransformDragSolve(NSDictionary * start,
        CGPoint handlePoint, BOOL changeX, BOOL changeY, CGPoint startPoint, CGPoint point)
{
    NSMutableDictionary<NSString *, NSNumber *> * result = [NSMutableDictionary dictionary];

    NSString * function = start[@"function"];

    CGFloat deltaX = point.x - startPoint.x;
    CGFloat deltaY = point.y - startPoint.y;

    // where the handle itself was at mouse down, so that a click off center does not cause a jump
    CGPoint handleStart = CGPointApplyAffineTransform(handlePoint, TransformDragMatrix(start));

    if ([function isEqualToString:@"translate"])
    {
        result[@"x"] = @(TransformDragValue(start, @"x", 0) + deltaX);
        result[@"y"] = @(TransformDragValue(start, @"y", 0) + deltaY);
    }
    else if ([function isEqualToString:@"scale"])
    {
        if (changeX && (fabs(handlePoint.x) > kTransformDragEpsilon))
        {
            result[@"x"] = @((handleStart.x + deltaX) / handlePoint.x);
        }
        if (changeY && (fabs(handlePoint.y) > kTransformDragEpsilon))
        {
            result[@"y"] = @((handleStart.y + deltaY) / handlePoint.y);
        }
    }
    else if ([function isEqualToString:@"rotate"])
    {
        CGFloat centerX = TransformDragValue(start, @"x", 0);
        CGFloat centerY = TransformDragValue(start, @"y", 0);

        if ((hypot(startPoint.x - centerX, startPoint.y - centerY) > kTransformDragEpsilon) &&
                (hypot(point.x - centerX, point.y - centerY) > kTransformDragEpsilon))
        {
            CGFloat turn = TransformDragDegrees(atan2(point.y - centerY, point.x - centerX) -
                    atan2(startPoint.y - centerY, startPoint.x - centerX));

            turn = remainder(turn, 360.0);

            result[@"degrees"] = @(TransformDragValue(start, @"degrees", 0) + turn);
        }
    }
    else if ([function isEqualToString:@"skewX"])
    {
        // x' = x + y * tan(angle), a handle on the line y = 0 does not move
        if (fabs(handlePoint.y) > kTransformDragEpsilon)
        {
            CGFloat tangent = (handleStart.x + deltaX - handlePoint.x) / handlePoint.y;
            result[@"degrees"] = @(TransformDragDegrees(atan(tangent)));
        }
    }
    else if ([function isEqualToString:@"skewY"])
    {
        // y' = y + x * tan(angle), a handle on the line x = 0 does not move
        if (fabs(handlePoint.x) > kTransformDragEpsilon)
        {
            CGFloat tangent = (handleStart.y + deltaY - handlePoint.y) / handlePoint.x;
            result[@"degrees"] = @(TransformDragDegrees(atan(tangent)));
        }
    }

    return result;
}
