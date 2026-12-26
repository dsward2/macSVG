//
//  CheckeredBackgroundView.h
//  macSVG
//
//  Created by Douglas Ward on 8/13/13.
//
//

#import <Cocoa/Cocoa.h>
#import "MacSVGPanelProtocols.h"


@interface CheckeredBackgroundView : NSView

@property (weak) id<MacSVGToolSettingsReading> toolSettings;

@end
