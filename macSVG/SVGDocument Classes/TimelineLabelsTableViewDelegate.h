//
//  TimelineLabelsTableViewDelegate.h
//  macSVG
//
//  Created by Douglas Ward on 12/22/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

@class AnimationTimelineView;
@class MacSVGDocumentWindowController;
@class MacSVGTimelinePaneController;

@interface TimelineLabelsTableViewDelegate : NSObject <NSTableViewDelegate, NSTableViewDataSource, NSMenuDelegate>
{
    __weak NSTableView * timelineLabelsTableView;
    __weak AnimationTimelineView * animationTimelineView;
    __weak MacSVGDocumentWindowController * macSVGDocumentWindowController;
}

// Makes the list of the pane show the animation elements. The window controller calls this once, before the other methods here.
- (void)connectToPane:(MacSVGTimelinePaneController *)pane windowController:(MacSVGDocumentWindowController *)windowController;

- (void)reloadData;
- (void)reloadView;
- (void)selectTimelineRow:(NSInteger)rowIndex;

@end
