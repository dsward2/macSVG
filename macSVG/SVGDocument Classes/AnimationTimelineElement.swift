//
//  AnimationTimelineElement.swift
//  macSVG
//
//  Created by Douglas Ward on 12/18/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

import CoreGraphics
import Foundation

/// One row in the animation timeline: an animation element, its target, and its bars.
@objc(AnimationTimelineElement)
@objcMembers
final class AnimationTimelineElement: NSObject {
    var tagName: String? = ""
    var macsvgid: String? = ""
    var elementID: String? = ""

    var parentTagName: String? = ""
    var parentMacsvgid: String? = ""
    var parentID: String? = ""

    var elementDescription: String? = ""

    /// Holds `AnimationTimespan` objects. `AnimationTimelineView` reads it as an NSMutableArray.
    var animationTimespanArray = NSMutableArray()

    var repeatCount: Int32 = 0

    @objc(addTimespanAtBegin:dur:colorIndex:pixelPerSecond:frameRect:rowIndex:)
    func addTimespan(atBegin beginSeconds: Float, dur durationSeconds: Float, colorIndex: Int32,
                     pixelPerSecond pixelsPerSecond: Float, frameRect: NSRect, rowIndex: UInt) {
        let timespan = AnimationTimespan()
        timespan.beginSeconds = beginSeconds
        timespan.durationSeconds = durationSeconds
        timespan.colorIndex = colorIndex

        let x = CGFloat(beginSeconds * pixelsPerSecond)
        let width = CGFloat(durationSeconds * pixelsPerSecond)
        let height = CGFloat(timelineItemHeight)
        let y = CGFloat(rowIndex) * height
        timespan.timelineRect = NSRect(x: x, y: y, width: width, height: height)

        animationTimespanArray.add(timespan)
    }

    /// The first bar with the earliest start.
    private var earliestTimespan: AnimationTimespan? {
        animationTimespanArray
            .compactMap { $0 as? AnimationTimespan }
            .min { $0.beginSeconds < $1.beginSeconds }
    }

    var earliestBeginSeconds: Float {
        earliestTimespan?.beginSeconds ?? 0
    }

    var earliestDurationSeconds: Float {
        earliestTimespan?.durationSeconds ?? 0
    }
}
