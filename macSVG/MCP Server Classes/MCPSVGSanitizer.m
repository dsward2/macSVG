//
//  MCPSVGSanitizer.m
//  macSVG
//

#import "MCPSVGSanitizer.h"

@implementation MCPSVGSanitizer

+ (BOOL)isAllowedElementName:(NSString *)name
{
    static NSSet * allowed = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        allowed = [NSSet setWithArray:@[
            @"svg", @"g", @"defs", @"symbol", @"use", @"switch", @"a", @"view",
            @"title", @"desc", @"metadata", @"style",
            @"path", @"rect", @"circle", @"ellipse", @"line", @"polyline", @"polygon", @"image",
            @"text", @"tspan", @"textPath",
            @"linearGradient", @"radialGradient", @"stop", @"pattern", @"marker", @"clipPath", @"mask",
            @"filter", @"feBlend", @"feColorMatrix", @"feComponentTransfer", @"feComposite", @"feConvolveMatrix",
            @"feDiffuseLighting", @"feDisplacementMap", @"feDistantLight", @"feDropShadow", @"feFlood",
            @"feFuncA", @"feFuncB", @"feFuncG", @"feFuncR", @"feGaussianBlur", @"feImage", @"feMerge",
            @"feMergeNode", @"feMorphology", @"feOffset", @"fePointLight", @"feSpecularLighting",
            @"feSpotLight", @"feTile", @"feTurbulence",
            @"animate", @"animateTransform", @"animateMotion", @"mpath", @"set"]];
    });
    return [allowed containsObject:name];
}

// lower case, without the spaces and control characters that browsers ignore inside URLs
+ (NSString *)compacted:(NSString *)value
{
    NSMutableString * result = [NSMutableString stringWithCapacity:value.length];
    for (NSUInteger i = 0; i < value.length; i++)
    {
        unichar character = [value characterAtIndex:i];
        if (character > 0x20 && character != 0x7f)
        {
            [result appendFormat:@"%C", character];
        }
    }
    return result.lowercaseString;
}

// every url() must point inside the document
+ (NSString *)problemWithURLFunctionsIn:(NSString *)value
{
    NSString * compact = [self compacted:value];
    NSRange search = NSMakeRange(0, compact.length);
    while (search.length > 0)
    {
        NSRange found = [compact rangeOfString:@"url(" options:0 range:search];
        if (found.location == NSNotFound)
        {
            break;
        }
        NSString * rest = [compact substringFromIndex:NSMaxRange(found)];
        if (!([rest hasPrefix:@"#"] || [rest hasPrefix:@"\"#"] || [rest hasPrefix:@"'#"]))
        {
            return @"url() may only refer to something in this document, like url(#name).";
        }
        search = NSMakeRange(NSMaxRange(found), compact.length - NSMaxRange(found));
    }
    return nil;
}

// Comments are deliberately not removed first: "/*" inside a quoted string would hide what follows it
+ (NSString *)problemWithStyleText:(NSString *)css
{
    if ([css rangeOfString:@"\\"].location != NSNotFound)
    {
        return @"Backslash escapes are not allowed in style sheets.";
    }

    NSString * compact = [self compacted:css];
    for (NSString * forbidden in @[@"javascript:", @"expression(", @"image(", @"image-set(", @"-moz-binding", @"behavior:"])
    {
        if ([compact rangeOfString:forbidden].location != NSNotFound)
        {
            return [NSString stringWithFormat:@"\"%@\" is not allowed in styles.", forbidden];
        }
    }

    // of the at-rules, only these two cannot load anything
    NSRegularExpression * atRules = [NSRegularExpression regularExpressionWithPattern:@"@(?!media|keyframes)"
            options:0 error:NULL];
    if ([atRules firstMatchInString:compact options:0 range:NSMakeRange(0, compact.length)] != nil)
    {
        return @"Only @media and @keyframes rules are allowed.";
    }

    return [self problemWithURLFunctionsIn:css];
}

+ (NSString *)problemWithAttributeName:(NSString *)name value:(NSString *)value elementName:(NSString *)elementName
{
    NSString * lowerName = name.lowercaseString;

    NSRegularExpression * validName = [NSRegularExpression
            regularExpressionWithPattern:@"^(xlink:|xml:)?[A-Za-z_][A-Za-z0-9_.-]*$" options:0 error:NULL];
    if ([validName firstMatchInString:name options:0 range:NSMakeRange(0, name.length)] == nil)
    {
        return [NSString stringWithFormat:@"The attribute name \"%@\" is not allowed.", name];
    }
    if ([lowerName hasPrefix:@"on"])
    {
        return [NSString stringWithFormat:@"Event handlers such as %@ are not allowed.", name];
    }
    if ([lowerName isEqualToString:@"macsvgid"] || [lowerName hasPrefix:@"xmlns"])
    {
        return [NSString stringWithFormat:@"The attribute %@ cannot be set.", name];
    }
    if ([lowerName hasPrefix:@"xml:"] && ![@[@"xml:space", @"xml:lang"] containsObject:lowerName])
    {
        return [NSString stringWithFormat:@"The attribute %@ is not allowed.", name];
    }
    if ([lowerName hasPrefix:@"xlink:"] && ![@[@"xlink:href", @"xlink:title"] containsObject:lowerName])
    {
        return [NSString stringWithFormat:@"The attribute %@ is not allowed.", name];
    }

    NSString * compact = [self compacted:value];

    if ([lowerName isEqualToString:@"href"] || [lowerName isEqualToString:@"xlink:href"])
    {
        if ([value hasPrefix:@"#"])
        {
            return nil;
        }
        if ([@[@"image", @"feImage"] containsObject:elementName])
        {
            NSRegularExpression * embedded = [NSRegularExpression
                    regularExpressionWithPattern:@"^data:image/(png|jpeg|gif|webp);base64,[a-z0-9+/=]*$"
                    options:0 error:NULL];
            if ([embedded firstMatchInString:compact options:0 range:NSMakeRange(0, compact.length)] != nil)
            {
                return nil;
            }
        }
        return @"A link may only point inside this document (#name), or for images be embedded PNG, JPEG, GIF or WebP data.";
    }

    if ([value rangeOfString:@"\\"].location != NSNotFound)
    {
        return [NSString stringWithFormat:@"Backslashes are not allowed in the value of %@.", name];
    }
    if ([compact rangeOfString:@"javascript:"].location != NSNotFound)
    {
        return @"javascript: is not allowed.";
    }
    // presentation attributes such as cursor can load files through these too
    if ([compact rangeOfString:@"image("].location != NSNotFound
            || [compact rangeOfString:@"image-set("].location != NSNotFound)
    {
        return [NSString stringWithFormat:@"image() is not allowed in the value of %@.", name];
    }
    // animations must not be able to turn a safe link into another one
    if ([lowerName isEqualToString:@"attributename"] && ([compact hasPrefix:@"on"] || [compact hasSuffix:@"href"]))
    {
        return [NSString stringWithFormat:@"Animating %@ is not allowed.", value];
    }
    if ([lowerName isEqualToString:@"style"])
    {
        return [self problemWithStyleText:value];
    }
    return [self problemWithURLFunctionsIn:value];
}

+ (NSString *)problemWithElement:(NSXMLElement *)element
{
    if (![self isAllowedElementName:element.name])
    {
        return [NSString stringWithFormat:@"The element <%@> is not allowed.", element.name];
    }

    for (NSXMLNode * namespaceNode in element.namespaces)
    {
        NSString * uri = namespaceNode.stringValue;
        if (![@[@"http://www.w3.org/2000/svg", @"http://www.w3.org/1999/xlink"] containsObject:uri])
        {
            return [NSString stringWithFormat:@"The namespace %@ is not allowed.", uri];
        }
    }

    for (NSXMLNode * attribute in element.attributes)
    {
        NSString * problem = [self problemWithAttributeName:attribute.name value:attribute.stringValue ?: @""
                elementName:element.name];
        if (problem != nil)
        {
            return problem;
        }
    }

    BOOL isStyle = [element.name isEqualToString:@"style"];

    for (NSXMLNode * child in element.children)
    {
        if (child.kind == NSXMLElementKind)
        {
            if (isStyle)
            {
                return @"A style element may only contain text.";
            }
            NSString * problem = [self problemWithElement:(NSXMLElement *)child];
            if (problem != nil)
            {
                return problem;
            }
        }
        else if (child.kind != NSXMLTextKind && child.kind != NSXMLCommentKind)
        {
            return @"Processing instructions and declarations are not allowed.";
        }
    }

    return isStyle ? [self problemWithStyleText:element.stringValue ?: @""] : nil;
}

@end
