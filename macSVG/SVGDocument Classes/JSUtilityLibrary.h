//
//  JSUtilityLibrary.h
//  macSVG
//
//  The JavaScript utilities listed in the SVG > Utilities menu: a starter set inside the app and the
//  user's own files in the Utilities folder. Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@interface JSUtilityLibrary : NSObject

+ (instancetype)sharedLibrary;

// the folder for the user's own utilities, created if needed
+ (NSURL *)userUtilitiesFolderURL;

// the file extension of utilities inside the app; the user's utilities can be any .js file
+ (NSString *)bundledUtilitySuffix;

// The utilities, built-in ones first, each a dictionary with the keys name, summary, parameters (array),
// usesSelection (NSNumber), source (the file's text), path and builtIn (NSNumber). A user file that cannot
// be read as a utility is listed too, with its file name as the name and the problem in the key error.
// The files are read again on every call, so changes to them show without restarting.
- (NSArray<NSDictionary *> *)utilities;

// Reads the definition from the text of a utility. Returns nil and sets error (with the line number when
// known) if the text is not a valid utility.
- (NSDictionary *)utilityFromSource:(NSString *)source path:(NSString *)path builtIn:(BOOL)builtIn
        error:(NSString **)error;

// the text of the helper script that is loaded in front of every utility
- (NSString *)helpersSource;

// the text of a new utility, ready to edit
+ (NSString *)templateSourceForName:(NSString *)name;

// A file in the user's Utilities folder for a utility of this name, with a number added if the file exists.
+ (NSURL *)newUserFileURLForName:(NSString *)name;

@end
