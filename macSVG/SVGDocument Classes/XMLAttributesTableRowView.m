//
//  XMLAttributesTableRowView.m
//  
//
//  Created by Douglas Ward on 12/20/17.
//
//

#import "XMLAttributesTableRowView.h"

@implementation XMLAttributesTableRowView

/*
- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    
    // Drawing code here.
}
*/

- (NSBackgroundStyle)interiorBackgroundStyle
{
    return NSBackgroundStyleNormal;
}

- (NSTableViewSelectionHighlightStyle)selectionHighlightStyle
{
    // NSTableViewSelectionHighlightStyleSourceList is deprecated in macOS 12.0, but the replacement
    // (NSTableView.style) applies to the whole table, not to an individual row view.
    // Keep the existing source list highlight appearance for these rows.
    #pragma clang diagnostic push
    #pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return NSTableViewSelectionHighlightStyleSourceList;
    #pragma clang diagnostic pop
}


@end
