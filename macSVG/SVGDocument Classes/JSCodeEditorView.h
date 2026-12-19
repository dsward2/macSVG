//
//  JSCodeEditorView.h
//  macSVG
//
//  A small JavaScript code editor: monospaced text with line numbers and syntax colors.
//

#import <Cocoa/Cocoa.h>

@interface JSCodeEditorView : NSScrollView

@property (readonly) NSTextView * textView;
@property (copy) NSString * code;
@property (assign) BOOL editable;

// called after every change the user makes to the code
@property (copy) void (^changeHandler)(void);

// moves the insertion point to the start of a line (1 based) and shows it
- (void)goToLine:(NSUInteger)line;

@end
