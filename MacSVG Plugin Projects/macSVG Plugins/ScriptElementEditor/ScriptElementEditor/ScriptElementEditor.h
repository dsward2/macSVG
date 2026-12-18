//
//  ScriptElementEditor.h
//  ScriptElementEditor
//
//  Created by Douglas Ward and Claude on 12/18/26.
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/MacSVGPlugin.h>

// Element editor for <script>.  Phase 1 of SCRIPT-EDITOR-DESIGN.md: a code view
// with Apply, Revert and Run Again.  The panel is built in code, so there is no xib.

@interface ScriptElementEditor : MacSVGPlugin <NSTextViewDelegate>

@property (strong) NSTextView * codeTextView;
@property (strong) NSTextField * statusTextField;
@property (strong) NSTextField * infoTextField;
@property (strong) NSButton * applyButton;
@property (strong) NSButton * revertButton;
@property (strong) NSButton * runAgainButton;
@property (assign) BOOL codeIsEdited;
@property (assign) BOOL loadingCode;
@property (strong) NSXMLElement * loadedElement;

@end
