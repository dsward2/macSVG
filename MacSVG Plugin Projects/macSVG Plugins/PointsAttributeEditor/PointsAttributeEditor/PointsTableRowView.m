//
//  PointsTableRowView.m
//  PointsAttributeEditor
//
//  Created by Douglas Ward on 9/10/16.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import "PointsTableRowView.h"

@implementation PointsTableRowView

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

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
- (NSTableViewSelectionHighlightStyle)selectionHighlightStyle
{
    return NSTableViewSelectionHighlightStyleSourceList;
}
#pragma clang diagnostic pop

@end
