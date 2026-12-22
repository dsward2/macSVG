//
//  ApprovedScriptsList.h
//  macSVG
//
//  A sheet that lists the scripts from AI apps that the user allowed to load data from the
//  network, where that permission can be withdrawn.  Changes take effect at once.
//

#import <Cocoa/Cocoa.h>

@interface ApprovedScriptsList : NSObject

+ (void)showOnWindow:(NSWindow *)window;

@end
