//
//  XMLAttributesTableView.m
//  macSVG
//
//  Created by Douglas Ward on 10/15/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "XMLAttributesTableView.h"
#import "XMLAttributesTableController.h"
#import "MacSVGDocumentWindowController.h"

@implementation XMLAttributesTableView

- (void)dealloc
{
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        // Initialization code here.
    }
    
    return self;
}

// right-click on a row whose value refers to another element
- (NSMenu *)menuForEvent:(NSEvent *)event
{
    NSPoint localPoint = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger clickedRow = [self rowAtPoint:localPoint];

    if ((clickedRow < 0) || (clickedRow >= (NSInteger)self.xmlAttributesTableController.xmlAttributesArray.count))
    {
        return [super menuForEvent:event];
    }

    NSDictionary * attributeRecord = self.xmlAttributesTableController.xmlAttributesArray[clickedRow];
    NSXMLNode * attributeNode = [NSXMLNode attributeWithName:attributeRecord[@"name"]
            stringValue:attributeRecord[@"value"]];

    MacSVGDocumentWindowController * windowController = self.window.windowController;
    NSArray * referenceItems = [windowController referenceMenuItemsForAttributes:@[attributeNode]];

    if (referenceItems.count == 0)
    {
        return [super menuForEvent:event];
    }

    NSMenu * menu = [[NSMenu alloc] initWithTitle:@"Attribute"];
    menu.autoenablesItems = NO;
    for (NSMenuItem * referenceItem in referenceItems)
    {
        [menu addItem:referenceItem];
    }
    return menu;
}

/*
- (void) textDidEndEditing: (NSNotification *) notification
{
    // NSTableView textDidEndEditing - Deprecated - Use a view-based table view with an NSTextField object instead.

    // make return and tab only end editing, and not cause other cells to edit
    NSDictionary *userInfo = notification.userInfo;

    int textMovement = [[userInfo valueForKey:@"NSTextMovement"] intValue];

    if (textMovement == NSReturnTextMovement
            || textMovement == NSTabTextMovement
            || textMovement == NSBacktabTextMovement) 
    {
        NSMutableDictionary *newInfo;
        newInfo = [NSMutableDictionary dictionaryWithDictionary: userInfo];

        newInfo[@"NSTextMovement"] = @(NSIllegalTextMovement);

        notification = [NSNotification notificationWithName: notification.name
                object: notification.object
                userInfo: newInfo];
    }

    [super textDidEndEditing: notification];
         
    [self.window makeFirstResponder:self];

} // textDidEndEditing
*/

@end
