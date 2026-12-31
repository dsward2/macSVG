//
//  ScriptElementEditor.h
//  ScriptElementEditor
//
//  Created by Douglas Ward and Claude on 12/18/26.
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

#import <MacSVGPlugin/MacSVGPlugin.h>

// Element editor for <script>.  Phase 1 of SCRIPT-EDITOR-DESIGN.md: a code view
// with Apply, Revert and Run Again.  Phase 2: library link mode, with library and
// version pickers, a URL field and a check that the library loaded.
// The panel is built in code, so there is no xib.

@interface ScriptElementEditor : MacSVGPlugin <NSTextViewDelegate, NSTextFieldDelegate, NSMenuDelegate>

@property (strong) NSSegmentedControl * modeControl;
@property (strong) NSTextView * codeTextView;
@property (strong) NSScrollView * codeScrollView;
@property (strong) NSView * libraryView;
@property (strong) NSTextField * noteTextField;
@property (strong) NSPopUpButton * snippetPopUp;
@property (strong) NSPopUpButton * idPopUp;
@property (strong) NSTextField * syntaxTextField;
@property (strong) NSPopUpButton * libraryPopUp;
@property (strong) NSPopUpButton * versionPopUp;
@property (strong) NSTextField * urlTextField;
@property (strong) NSTextField * checkTextField;
@property (strong) NSTextField * statusTextField;
@property (strong) NSTextField * infoTextField;
@property (strong) NSButton * applyButton;
@property (strong) NSButton * revertButton;
@property (strong) NSButton * runAgainButton;
@property (strong) NSButton * checkButton;
@property (strong) NSButton * embedCheckBox;
@property (strong) NSTextField * embedSizeTextField;
@property (copy) NSString * embeddedLibraryName;       // set when the loaded script holds an embedded copy
@property (copy) NSString * embeddedLibraryVersion;
@property (assign) BOOL downloadInProgress;
@property (strong) NSArray * knownLibraries;
@property (assign) BOOL codeIsEdited;
@property (assign) BOOL loadingCode;
@property (strong) NSString * loadedMacsvgid;     // the script that the panel shows
@property (copy) NSString * selectedMacsvgid;       // another script that waits for the question about unapplied code
@property (assign) BOOL isAskingAboutCode;
@property (strong) NSArray * loadedState;           // its link and code in the document, see stateOfScriptElement:
@property (strong) NSArray * stateBeforeDownload;
@property (strong) NSUndoManager * codeUndoManager;

// the separate editor window (see openEditorWindowAction:)
@property (strong) NSWindow * editorWindow;
@property (strong) NSTextView * windowTextView;
@property (strong) NSScrollView * windowScrollView;
@property (strong) NSButton * openWindowButton;
@property (strong) NSButton * javaScriptButton;            // panel: Disable / Enable JavaScript
@property (strong) NSButton * windowJavaScriptButton;      // editor window: the same
@property (strong) NSTextField * windowPlaceholderTextField;
@property (strong) NSButton * windowApplyButton;
@property (strong) NSButton * windowRevertButton;
@property (strong) NSPopUpButton * windowSnippetPopUp;
@property (strong) NSPopUpButton * windowIDPopUp;
@property (strong) NSButton * windowWrapCheckBox;
@property (strong) NSTextField * windowPositionTextField;
@property (strong) NSTextField * windowSyntaxTextField;
@property (strong) NSTextField * windowStatusTextField;
@property (assign) CGFloat windowMessagesTop;   // y of the first message row in the editor window
@property (strong) NSArray * bracketHighlightRanges;
@property (assign) BOOL windowObserversAdded;
@property (strong) NSFont * codeFont;       // the font of the code, in the panel or the window

@end
