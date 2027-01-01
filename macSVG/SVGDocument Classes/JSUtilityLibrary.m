//
//  JSUtilityLibrary.m
//  macSVG
//

#import "JSUtilityLibrary.h"
#import <JavaScriptCore/JavaScriptCore.h>
#include <ctype.h>

@implementation JSUtilityLibrary

static NSString * const bundledSuffix = @".macsvgutility.js";

+ (instancetype)sharedLibrary
{
    static JSUtilityLibrary * library = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        library = [[JSUtilityLibrary alloc] init];
    });
    return library;
}

+ (NSString *)bundledUtilitySuffix
{
    return bundledSuffix;
}

+ (NSURL *)userUtilitiesFolderURL
{
    NSURL * support = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory
            inDomains:NSUserDomainMask].firstObject;
    NSURL * folder = [[support URLByAppendingPathComponent:@"macSVG" isDirectory:YES]
            URLByAppendingPathComponent:@"Utilities" isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES
            attributes:nil error:NULL];
    return folder;
}

- (NSString *)helpersSource
{
    NSString * path = [[NSBundle mainBundle] pathForResource:@"macsvg-utility-helpers" ofType:@"js"];
    return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] ?: @"";
}

// Reads the name, description and parameters of a utility by running its text in JavaScriptCore, where
// macsvgUtility() only records its argument and run() is never called.
- (NSDictionary *)utilityFromSource:(NSString *)source path:(NSString *)path builtIn:(BOOL)builtIn
        error:(NSString **)error
{
    if (source.length == 0)
    {
        if (error != NULL) { *error = @"The file is empty."; }
        return nil;
    }

    JSContext * context = [[JSContext alloc] init];
    __block NSString * problem = nil;
    context.exceptionHandler = ^(JSContext * c, JSValue * exception) {
        if (problem == nil)
        {
            int line = [exception[@"line"] toInt32];
            problem = [NSString stringWithFormat:@"%@%@", exception.toString,
                    (line > 0) ? [NSString stringWithFormat:@" (line %d)", line] : @""];
        }
    };

    [context evaluateScript:
        @"var __info = null; var macsvg = {};"
        @"function macsvgUtility(definition) {"
        @"  __info = JSON.stringify({name: definition.name, description: definition.description,"
        @"      usesSelection: !!definition.usesSelection,"
        @"      selectionLabel: String(definition.selectionLabel || ''), preview: !!definition.preview, previewPlays: !!definition.previewPlays, parameters: definition.parameters || [],"
        @"      examples: definition.examples || [],"
        @"      hasRun: typeof definition.run === 'function'});"
        @"}"];
    [context evaluateScript:source];

    JSValue * info = context[@"__info"];
    if (problem == nil && (info.isNull || info.isUndefined))
    {
        problem = @"The file does not call macsvgUtility({...}).";
    }

    NSDictionary * parsed = nil;
    if (problem == nil)
    {
        NSData * data = [info.toString dataUsingEncoding:NSUTF8StringEncoding];
        parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        if ([parsed isKindOfClass:[NSDictionary class]] == NO)
        {
            problem = @"The utility definition could not be read.";
        }
        else if ([parsed[@"name"] isKindOfClass:[NSString class]] == NO || [parsed[@"name"] length] == 0)
        {
            problem = @"The utility needs a name.";
        }
        else if ([parsed[@"hasRun"] boolValue] == NO)
        {
            problem = @"The utility needs a run function.";
        }
    }

    if (problem != nil)
    {
        if (error != NULL) { *error = problem; }
        return nil;
    }

    return @{@"name": parsed[@"name"],
        @"summary": parsed[@"description"] ?: @"",
        @"parameters": parsed[@"parameters"] ?: @[],
        @"examples": parsed[@"examples"] ?: @[],
        @"usesSelection": parsed[@"usesSelection"] ?: @NO,
        @"selectionLabel": parsed[@"selectionLabel"] ?: @"",
        @"preview": parsed[@"preview"] ?: @NO,
        @"previewPlays": parsed[@"previewPlays"] ?: @NO,
        @"source": [source copy],        // the text of an editor goes on changing
        @"path": path ?: @"",
        @"builtIn": @(builtIn)};
}

- (NSDictionary *)utilityForFileAtPath:(NSString *)path builtIn:(BOOL)builtIn
{
    NSString * source = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    NSString * problem = nil;
    NSDictionary * utility = [self utilityFromSource:source ?: @"" path:path builtIn:builtIn error:&problem];
    if ((utility == nil) && (builtIn == NO))
    {
        utility = @{@"name": path.lastPathComponent, @"summary": @"", @"parameters": @[], @"usesSelection": @NO,
            @"source": source ?: @"", @"path": path, @"builtIn": @NO, @"error": problem ?: @"Unreadable."};
    }
    return utility;
}

- (NSArray<NSDictionary *> *)utilities
{
    NSFileManager * fileManager = [NSFileManager defaultManager];
    NSMutableArray * builtIn = [NSMutableArray array];
    NSMutableArray * user = [NSMutableArray array];

    NSString * resourcePath = [NSBundle mainBundle].resourcePath;
    for (NSString * fileName in [fileManager contentsOfDirectoryAtPath:resourcePath error:NULL])
    {
        if ([fileName hasSuffix:bundledSuffix])
        {
            NSDictionary * utility = [self utilityForFileAtPath:[resourcePath stringByAppendingPathComponent:fileName]
                    builtIn:YES];
            if (utility != nil)
            {
                [builtIn addObject:utility];
            }
        }
    }

    NSURL * folder = [JSUtilityLibrary userUtilitiesFolderURL];
    for (NSString * fileName in [fileManager contentsOfDirectoryAtPath:folder.path error:NULL])
    {
        if ([fileName.pathExtension.lowercaseString isEqualToString:@"js"])
        {
            NSDictionary * utility = [self utilityForFileAtPath:[folder.path stringByAppendingPathComponent:fileName]
                    builtIn:NO];
            if (utility != nil)
            {
                [user addObject:utility];
            }
        }
    }

    NSSortDescriptor * byName = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES
            selector:@selector(localizedCaseInsensitiveCompare:)];
    [builtIn sortUsingDescriptors:@[byName]];
    [user sortUsingDescriptors:@[byName]];
    return [builtIn arrayByAddingObjectsFromArray:user];
}

#pragma mark - new utilities

+ (NSString *)templateSourceForName:(NSString *)name
{
    NSString * quoted = [name stringByReplacingOccurrencesOfString:@"'" withString:@"\\'"];
    return [NSString stringWithFormat:
        @"// %@\n"
        @"// A macSVG utility. See https://macsvg.org/user-guide/javascript-utilities/\n"
        @"\n"
        @"macsvgUtility({\n"
        @"    name: '%@',\n"
        @"    description: 'Sets the fill of the selected shapes, or of all shapes.',\n"
        @"    usesSelection: true,\n"
        @"    parameters: [\n"
        @"        {name: 'color', label: 'Fill color', type: 'string', default: '#3366cc'}\n"
        @"    ],\n"
        @"    // shown under Examples in the JavaScript Utilities window\n"
        @"    examples: [\n"
        @"        {title: 'Two shapes', parameters: {color: '#e15759'},\n"
        @"         drawing: '<circle cx=\"60\" cy=\"75\" r=\"40\"/><rect x=\"115\" y=\"40\" width=\"70\" height=\"70\"/>'}\n"
        @"    ],\n"
        @"\n"
        @"    run: function (context) {\n"
        @"        var shapes = ['rect', 'circle', 'ellipse', 'path', 'polygon', 'polyline'];\n"
        @"        var changes = macsvg.elementsInScope(context.selectedIds)\n"
        @"            .filter(function (element) { return shapes.indexOf(element.localName) >= 0; })\n"
        @"            .map(function (element) {\n"
        @"                return {target: macsvg.targetOf(element), set: {fill: context.parameters.color}};\n"
        @"            });\n"
        @"        return {changes: changes, message: changes.length + ' shapes changed.'};\n"
        @"    }\n"
        @"});\n", name, quoted];
}

+ (NSURL *)newUserFileURLForName:(NSString *)name
{
    NSMutableString * base = [NSMutableString string];
    for (NSUInteger i = 0; i < name.length; i++)
    {
        unichar c = [name characterAtIndex:i];
        if ([[NSCharacterSet alphanumericCharacterSet] characterIsMember:c])
        {
            [base appendFormat:@"%C", (unichar)tolower(c < 128 ? c : 'x')];
        }
        else if ((base.length > 0) && ([base hasSuffix:@"-"] == NO))
        {
            [base appendString:@"-"];
        }
    }
    while ([base hasSuffix:@"-"])
    {
        [base deleteCharactersInRange:NSMakeRange(base.length - 1, 1)];
    }
    if (base.length == 0)
    {
        [base appendString:@"utility"];
    }

    NSURL * folder = [JSUtilityLibrary userUtilitiesFolderURL];
    NSURL * url = [folder URLByAppendingPathComponent:[base stringByAppendingString:@".js"]];
    NSUInteger number = 2;
    while ([[NSFileManager defaultManager] fileExistsAtPath:url.path])
    {
        url = [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%lu.js", base, (unsigned long)number++]];
    }
    return url;
}

@end
