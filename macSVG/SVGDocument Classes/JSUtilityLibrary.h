//
//  JSUtilityLibrary.h
//  macSVG
//
//  The JavaScript utilities listed in the SVG > Utilities menu: a starter set inside the app and the
//  user's own files in the Utilities folder. Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@interface JSUtilityLibrary : NSObject <NSMenuDelegate>

+ (instancetype)sharedLibrary;

// the folder for the user's own utilities, created if needed
+ (NSURL *)userUtilitiesFolderURL;

// the file extension of utilities inside the app; the user's utilities can be any .js file
+ (NSString *)bundledUtilitySuffix;

// The utilities, built-in ones first, each a dictionary with the keys name, summary, parameters (array),
// usesSelection (NSNumber), source (the file's text), path and builtIn (NSNumber). The files are read
// again on every call, so changes to them show without restarting.
- (NSArray<NSDictionary *> *)utilities;

// the text of the helper script that is loaded in front of every utility
- (NSString *)helpersSource;

// finds the Utilities submenu of the SVG menu and makes the library its delegate
- (void)installMenuDelegate;

@end
