//
//  AnimationTimespan.swift
//  macSVG
//
//  Created by Douglas Ward on 12/18/11.
//  Copyright © 2016 ArkPhone LLC. All rights reserved.
//

import CoreGraphics
import Foundation

/// One bar in the animation timeline.
@objc(AnimationTimespan)
@objcMembers
final class AnimationTimespan: NSObject {
    var beginSeconds: Float = 0
    var durationSeconds: Float = 0
    var timelineRect = NSRect.zero
    var colorIndex: Int32 = 0
}
