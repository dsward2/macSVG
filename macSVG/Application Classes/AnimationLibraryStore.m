//
//  AnimationLibraryStore.m
//  macSVG
//

#import "AnimationLibraryStore.h"
#import <CommonCrypto/CommonDigest.h>

@implementation AnimationLibraryStore

+ (NSString *)fingerprintOfData:(NSData *)data
{
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString * fingerprint = [NSMutableString string];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
    {
        [fingerprint appendFormat:@"%02x", digest[i]];
    }
    return fingerprint;
}

+ (NSURL *)fileForLibrary:(NSDictionary *)library
{
    NSURL * caches = [[NSFileManager defaultManager] URLsForDirectory:NSCachesDirectory
            inDomains:NSUserDomainMask].firstObject;
    return [[caches URLByAppendingPathComponent:@"com.arkphone.macsvg.AnimationLibraries" isDirectory:YES]
            URLByAppendingPathComponent:[library[@"name"] stringByAppendingPathExtension:@"js"]];
}

+ (NSString *)sourceOfLibrary:(NSDictionary *)library
{
    NSData * data = [NSData dataWithContentsOfURL:[self fileForLibrary:library]];
    if (data == nil || ![[self fingerprintOfData:data] isEqualToString:library[@"sha256"]])
    {
        return nil;
    }
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

+ (NSURLSessionTask *)downloadLibrary:(NSDictionary *)library
        completion:(void (^)(NSString * source, NSString * problem, BOOL isWrongFile))completion
{
    NSURLRequest * request = [NSURLRequest requestWithURL:[NSURL URLWithString:library[@"url"]]
            cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30.0];

    NSURLSessionTask * task = [[NSURLSession sharedSession] dataTaskWithRequest:request
            completionHandler:^(NSData * data, NSURLResponse * response, NSError * error)
    {
        if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled)
        {
            return;
        }

        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        NSString * source = nil;
        NSString * problem = nil;
        BOOL isWrongFile = NO;

        if (error != nil || data == nil || status != 200)
        {
            problem = error.localizedDescription
                    ?: [NSString stringWithFormat:@"The server answered with HTTP status %ld.", (long)status];
        }
        else if (![[self fingerprintOfData:data] isEqualToString:library[@"sha256"]])
        {
            isWrongFile = YES;
            problem = @"The downloaded file does not match the fingerprint stored in macSVG, so it was not used.";
        }
        else
        {
            source = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            NSURL * file = [self fileForLibrary:library];
            [[NSFileManager defaultManager] createDirectoryAtURL:file.URLByDeletingLastPathComponent
                    withIntermediateDirectories:YES attributes:nil error:NULL];
            [data writeToURL:file atomically:YES];      // if this fails, it is downloaded again next time
        }

        // the main dispatch queue does not run if the modal window was opened from it, as at startup
        CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
            completion(source, problem, isWrongFile);
        });
        CFRunLoopWakeUp(CFRunLoopGetMain());
    }];
    [task resume];
    return task;
}

+ (NSXMLElement *)scriptElementForLibrary:(NSDictionary *)library source:(NSString *)source
{
    NSXMLElement * script = [NSXMLElement elementWithName:@"script"];
    NSString * code = [NSString stringWithFormat:@"/* macSVG embedded library: %@ | %@ | sha256 %@ */\n%@",
            library[@"name"], library[@"url"], library[@"sha256"], source];

    // "]]>" ends a CDATA section, so it is divided between two of them
    NSArray * parts = [code componentsSeparatedByString:@"]]>"];
    for (NSUInteger i = 0; i < parts.count; i++)
    {
        NSXMLNode * section = [[NSXMLNode alloc] initWithKind:NSXMLTextKind options:NSXMLNodeIsCDATA];
        section.stringValue = [NSString stringWithFormat:@"%@%@%@", (i > 0) ? @">" : @"", parts[i],
                (i + 1 < parts.count) ? @"]]" : @""];
        [script addChild:section];
    }
    return script;
}

@end
