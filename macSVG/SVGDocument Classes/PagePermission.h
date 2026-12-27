//
//  PagePermission.h
//  macSVG
//
//  What a SafePage may do besides showing its content. ContentPermission.swift has the rules.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Used on several threads, so it never changes
NS_SWIFT_SENDABLE
@protocol MacSVGPagePermission <NSObject>

// macSVG's own scripts in the page are allowed too
- (NSString *)contentSecurityPolicyWithOwnScripts:(NSArray<NSString *> *)ownScripts;
- (BOOL)allowsURL:(NSURL *)url;

@end

NS_ASSUME_NONNULL_END
