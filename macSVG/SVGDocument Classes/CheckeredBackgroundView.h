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
{
    IBOutlet id<MacSVGToolSettingsReading> toolSettings;
}
@end
