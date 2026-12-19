//
//  JSUtilityLibrary.m
//  macSVG
//

#import "JSUtilityLibrary.h"
#import <JavaScriptCore/JavaScriptCore.h>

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

// Reads the name, description and parameters of a utility by running its file in JavaScriptCore, where
// macsvgUtility() only records its argument and run() is never called.
- (NSDictionary *)utilityForFileAtPath:(NSString *)path builtIn:(BOOL)builtIn
{
    NSString * source = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    if (source.length == 0)
    {
        return nil;
    }

    JSContext * context = [[JSContext alloc] init];
    __block BOOL failed = NO;
    context.exceptionHandler = ^(JSContext * c, JSValue * exception) {
        failed = YES;
    };

    [context evaluateScript:
        @"var __info = null;"
        @"function macsvgUtility(definition) {"
        @"  __info = JSON.stringify({name: definition.name, description: definition.description,"
        @"      usesSelection: !!definition.usesSelection, parameters: definition.parameters || [],"
        @"      hasRun: typeof definition.run === 'function'});"
        @"}"];
    [context evaluateScript:source];

    JSValue * info = context[@"__info"];
    if (failed || info.isNull || info.isUndefined)
    {
        return nil;
    }

    NSData * data = [info.toString dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary * parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (([parsed isKindOfClass:[NSDictionary class]] == NO) || ([parsed[@"name"] length] == 0)
            || ([parsed[@"hasRun"] boolValue] == NO))
    {
        return nil;
    }

    return @{@"name": parsed[@"name"],
        @"summary": parsed[@"description"] ?: @"",
        @"parameters": parsed[@"parameters"] ?: @[],
        @"usesSelection": parsed[@"usesSelection"] ?: @NO,
        @"source": source,
        @"path": path,
        @"builtIn": @(builtIn)};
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

#pragma mark - menu

- (NSMenu *)utilitiesMenu
{
    NSMenuItem * svgItem = [NSApp.mainMenu itemWithTitle:@"SVG"];
    return [svgItem.submenu itemWithTitle:@"Utilities"].submenu;
}

- (void)installMenuDelegate
{
    [self utilitiesMenu].delegate = self;
}

- (void)menuNeedsUpdate:(NSMenu *)menu
{
    [menu removeAllItems];
    id target = NSApp.delegate;

    NSArray * utilities = [self utilities];
    BOOL addedUserSeparator = NO;
    for (NSDictionary * utility in utilities)
    {
        if (([utility[@"builtIn"] boolValue] == NO) && (addedUserSeparator == NO))
        {
            [menu addItem:[NSMenuItem separatorItem]];
            addedUserSeparator = YES;
        }
        NSMenuItem * item = [menu addItemWithTitle:[utility[@"name"] stringByAppendingString:@"…"]
                action:@selector(runUtility:) keyEquivalent:@""];
        item.target = target;
        item.representedObject = utility;
    }

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem * folderItem = [menu addItemWithTitle:@"Open Utilities Folder"
            action:@selector(openUtilitiesFolder:) keyEquivalent:@""];
    folderItem.target = target;

    NSMenuItem * guideItem = [menu addItemWithTitle:@"JavaScript Utilities Guide"
            action:@selector(openUtilitiesGuide:) keyEquivalent:@""];
    guideItem.target = target;
}

@end
