//
//  AnimationTimelineView.h
//  macSVG
//
//  Created by Douglas Ward on 12/17/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

#import <Cocoa/Cocoa.h>

@class MacSVGDocumentWindowController;
@class AnimationTimescaleView;
@class SynchroScrollView;
@class TimelineLabelsTableViewDelegate;

@interface AnimationTimelineView : NSView
{
}

@property(weak) IBOutlet MacSVGDocumentWindowController * macSVGDocumentWindowController;
@property(weak) IBOutlet AnimationTimescaleView * animationTimescaleView; 
@property(weak) IBOutlet SynchroScrollView * timelineScrollView;
@property(weak) IBOutlet SynchroScrollView * timescaleScrollView;
@property(weak) IBOutlet SynchroScrollView * labelScrollView;
    
@property(weak) IBOutlet TimelineLabelsTableViewDelegate * timelineLabelsTableViewDelegate;    

@property(strong) NSMutableArray * timelineElementsArray;
@property(assign) float timeValue;
@property(assign) float pixelsPerSecond;
@property(assign) float timelineMaxSeconds;

@property(strong) NSColor * whiteColor;
@property(strong) NSColor * blackColor;
@property(strong) NSColor * lightGrayColor;
@property(strong) NSColor * grayColor;
@property(strong) NSColor * darkGrayColor;
@property(strong) NSColor * redColor;
@property(strong) NSColor * greenColor;
@property(strong) NSColor * blueColor;
@property(strong) NSColor * cyanColor;
@property(strong) NSColor * magentaColor;
@property(strong) NSColor * yellowColor;
@property(strong) NSColor * lightBlueColor;
@property(strong) NSColor * lightGreenColor;
@property(strong) NSColor * lighterGreenColor;
@property(strong) NSColor * lightYellowColor;

@property(strong) NSCharacterSet * separationSet;
@property(strong) NSCharacterSet * whitespaceSet;

// click-and-drag scrolling state
@property(assign) NSPoint dragStartWindowPoint;
@property(assign) NSPoint dragStartOrigin;
@property(assign) BOOL timelineDragged;
@property(assign) BOOL exportMarkerDragging;

// Breakpoints: times, in seconds, where the animation pauses by itself. They last while the document is open.
@property(strong) NSMutableArray<NSNumber *> * breakpoints;
@property(assign) NSInteger draggingBreakpointIndex;     // -1 when none is being dragged
- (void)addBreakpointAtSeconds:(double)seconds;
- (void)timelineRemoveAllBreakpoints:(id)sender;
- (NSArray<NSMenuItem *> *)breakpointMenuItemsForClickSeconds:(double)clickSeconds;

// Horizontal zoom. The ticks and labels of the scale adapt to the zoom level.
- (double)majorTickSeconds;      // seconds between the numbered ticks at the current zoom
- (void)setZoomPixelsPerSecond:(float)pixelsPerSecond;   // keeps the left edge of the visible time in place
- (void)fitZoomToSeconds:(double)seconds;


@property(assign) double exportMarkerDragSeconds;
@property(assign) double displayedExportSeconds;
@property(assign) BOOL displayedExportIsStored;

- (void)setPlayHeadPosition:(float)newTimeValue;

- (void)reloadData;
- (NSString *)timeDisplayStringForSeconds:(float)seconds;
- (NSMenu *)contextMenuForRow:(NSInteger)rowIndex clickSeconds:(double)clickSeconds;
- (void)commitExportSeconds:(double)seconds;
- (void)timelinePromptExportLength:(id)sender;

@end
