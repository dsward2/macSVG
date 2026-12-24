//
//  PathElementEditorFunctions.h
//  PathElementEditor
//
//  Created by Douglas Ward on 8/7/16.
//
//

#import <Foundation/Foundation.h>

@class PathElementEditor;
@class DOMEvent;

@interface PathElementEditorFunctions : NSObject

@property (strong) IBOutlet PathElementEditor * pathElementEditor;
@property (strong) NSPopUpButton * choicePopUpButton;     // takes the place of the first text field

// fourth input row and status line, created on first use
@property (strong) NSTextField * extraLabel;
@property (strong) NSTextField * extraValue;
@property (strong) NSTextField * statusLabel;

// Multi-Vertex Select
@property (assign) BOOL multiVertexMode;
@property (strong) NSMutableSet * selectedPointKeys;

// center of rotation, scaling and skewing
@property (strong) NSButton * pickCenterButton;
@property (assign) BOOL pickingCenter;

- (void)setInputFieldsForFunction;
- (void)performPathFunction;
- (NSString *)transformChainForElement:(NSXMLElement *)element;

- (void)beginEditingElement;
- (void)endEditingElement;
- (void)webViewReloaded;
- (void)handleMultiVertexEvent:(DOMEvent *)event;
- (BOOL)isSelectingVertices;
- (BOOL)isPickingCenter;
- (void)handleCenterPickEvent:(DOMEvent *)event;

@end
