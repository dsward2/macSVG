//
//  AnimationLibraryStore.h
//  macSVG
//
//  Copies of the JavaScript animation libraries, to embed in new documents. A library is downloaded
//  once, checked against the SHA-256 fingerprint of its pinned version, and kept for later documents.
//

#import <Foundation/Foundation.h>

@interface AnimationLibraryStore : NSObject

// the kept copy, or nil if there is none or it does not match the fingerprint
+ (NSString *)sourceOfLibrary:(NSDictionary *)library;

// The completion is called on the main thread, also while a modal window is open, unless the task is
// cancelled. isWrongFile is YES if something was downloaded that is not the expected library.
+ (NSURLSessionTask *)downloadLibrary:(NSDictionary *)library
        completion:(void (^)(NSString * source, NSString * problem, BOOL isWrongFile))completion;

// a script element with the library as inline code, marked as the Script Element Editor marks it
+ (NSXMLElement *)scriptElementForLibrary:(NSDictionary *)library source:(NSString *)source;

@end
