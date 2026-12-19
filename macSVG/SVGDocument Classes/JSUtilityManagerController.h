//
//  JSUtilityManagerController.h
//  macSVG
//
//  The JavaScript Utilities window: lists the utilities found in the app and in the user's Utilities
//  folder, and creates, edits, duplicates, deletes and runs them. The list is read from the folders
//  each time, so there is no separate database. Use only on the main thread.
//

#import <Cocoa/Cocoa.h>

@interface JSUtilityManagerController : NSWindowController

+ (instancetype)sharedController;

// shows the window, with the list read again
- (void)showManagerWindow;

@end
