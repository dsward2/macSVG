//
//  CropToContentsController.m
//  macSVG
//

#import "CropToContentsController.h"
#import <WebKit/WebKit.h>
#import "MacSVGDocument.h"
#import "MacSVGDocumentWindowController.h"
#import "SVGWebKitController.h"
#import "SVGWebView.h"
#import "SVGXMLDOMSelectionManager.h"
#import "SelectedElementsManager.h"
#import "MCPDocumentEditor.h"

@implementation CropToContentsController

#pragma mark - measuring

// JavaScript that returns "x y width height" in the user units of the root svg element: the union of the
// boxes of the visible shapes, text and images, including half the stroke width. selectedIds is an array of
// macsvgid values to measure only those elements and their descendants, or empty to measure everything.
static NSString * const boundsScript =
    @"(function(selectedIds) {"
    @"  var svg = document.documentElement;"
    @"  var screenMatrix = svg.getScreenCTM();"
    @"  if (!screenMatrix) { return ''; }"
    @"  var inverse = screenMatrix.inverse();"
    @"  var skip = {defs:1, clipPath:1, mask:1, pattern:1, marker:1, symbol:1, linearGradient:1,"
    @"      radialGradient:1, filter:1, style:1, script:1, title:1, desc:1, metadata:1};"
    @"  var measured = {path:1, rect:1, circle:1, ellipse:1, line:1, polyline:1, polygon:1,"
    @"      text:1, image:1, use:1, foreignObject:1};"
    @"  var onlySelected = selectedIds.length > 0;"
    @"  var minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;"
    @"  function addPoint(m, x, y) {"
    @"    var px = m.a * x + m.c * y + m.e, py = m.b * x + m.d * y + m.f;"
    @"    if (px < minX) { minX = px; } if (px > maxX) { maxX = px; }"
    @"    if (py < minY) { minY = py; } if (py > maxY) { maxY = py; }"
    @"  }"
    @"  function visit(el, selected) {"
    @"    if (el.nodeType !== 1) { return; }"
    @"    var name = el.localName;"
    @"    if (skip[name]) { return; }"
    @"    var style = window.getComputedStyle(el);"
    @"    if (style.display === 'none') { return; }"
    @"    if (!selected && onlySelected && selectedIds.indexOf(el.getAttribute('macsvgid')) >= 0) { selected = true; }"
    @"    if (measured[name] && (selected || !onlySelected) && el !== svg) {"
    @"      var box = null;"
    @"      try { box = el.getBBox(); } catch (e) { box = null; }"
    @"      var elementMatrix = el.getScreenCTM();"
    @"      if (box && elementMatrix && (box.width > 0 || box.height > 0 || name === 'line' || name === 'path')) {"
    @"        var half = 0;"
    @"        if (style.stroke !== 'none' && name !== 'image' && name !== 'text') {"
    @"          half = (parseFloat(style.strokeWidth) || 0) / 2;"
    @"        }"
    @"        var m = inverse.multiply(elementMatrix);"
    @"        addPoint(m, box.x - half, box.y - half);"
    @"        addPoint(m, box.x + box.width + half, box.y - half);"
    @"        addPoint(m, box.x - half, box.y + box.height + half);"
    @"        addPoint(m, box.x + box.width + half, box.y + box.height + half);"
    @"      }"
    @"    }"
    @"    if (name !== 'use' && name !== 'foreignObject') {"
    @"      for (var child = el.firstChild; child; child = child.nextSibling) { visit(child, selected); }"
    @"    }"
    @"  }"
    @"  visit(svg, false);"
    @"  if (minX === Infinity) { return ''; }"
    @"  return minX + ' ' + minY + ' ' + (maxX - minX) + ' ' + (maxY - minY);"
    @"})";

static NSString * numberString(double value)
{
    NSString * text = [NSString stringWithFormat:@"%.3f", value];
    if ([text containsString:@"."])
    {
        while ([text hasSuffix:@"0"])
        {
            text = [text substringToIndex:text.length - 1];
        }
        if ([text hasSuffix:@"."])
        {
            text = [text substringToIndex:text.length - 1];
        }
    }
    if ([text isEqualToString:@"-0"])
    {
        text = @"0";
    }
    return text;
}

// splits "120px" into 120 and "px"; returns NO if there is no number
static BOOL parseLength(NSString * string, double * number, NSString ** unit)
{
    NSString * trimmed = [string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (trimmed.length == 0)
    {
        return NO;
    }
    NSScanner * scanner = [NSScanner scannerWithString:trimmed];
    double value = 0;
    if ([scanner scanDouble:&value] == NO)
    {
        return NO;
    }
    *number = value;
    *unit = [trimmed substringFromIndex:scanner.scanLocation];
    return YES;
}

// the bounds of the drawing as {x, y, width, height}, or an empty array if there is nothing to measure
+ (NSArray<NSNumber *> *)contentBoundsForWindowController:(MacSVGDocumentWindowController *)windowController
        selectedIds:(NSArray<NSString *> *)selectedIds
{
    WebView * webView = windowController.svgWebKitController.svgWebView;

    NSData * idsData = [NSJSONSerialization dataWithJSONObject:selectedIds options:0 error:NULL];
    NSString * idsJSON = [[NSString alloc] initWithData:idsData encoding:NSUTF8StringEncoding] ?: @"[]";
    NSString * call = [NSString stringWithFormat:@"(%@)(%@)", boundsScript, idsJSON];

    NSString * result = [webView stringByEvaluatingJavaScriptFromString:call];
    NSArray * parts = [result componentsSeparatedByString:@" "];
    if (parts.count != 4)
    {
        return @[];
    }
    NSMutableArray * numbers = [NSMutableArray array];
    for (NSString * part in parts)
    {
        [numbers addObject:@(part.doubleValue)];
    }
    return numbers;
}

#pragma mark - applying

+ (void)applyBounds:(NSArray<NSNumber *> *)bounds
        margin:(double)margin
        windowController:(MacSVGDocumentWindowController *)windowController
{
    MacSVGDocument * document = windowController.document;
    NSXMLElement * root = document.svgXmlDocument.rootElement;

    double x = bounds[0].doubleValue - margin;
    double y = bounds[1].doubleValue - margin;
    double w = bounds[2].doubleValue + (2 * margin);
    double h = bounds[3].doubleValue + (2 * margin);

    // the scale between the width and height attributes and the user units, if both are known
    double scaleX = 1.0;
    double scaleY = 1.0;
    NSString * widthUnit = @"";
    NSString * heightUnit = @"";
    double oldWidth = 0, oldHeight = 0;
    BOOL hasWidth = parseLength([root attributeForName:@"width"].stringValue, &oldWidth, &widthUnit);
    BOOL hasHeight = parseLength([root attributeForName:@"height"].stringValue, &oldHeight, &heightUnit);
    BOOL percentSize = [widthUnit isEqualToString:@"%"] || [heightUnit isEqualToString:@"%"];

    NSString * oldViewBox = [root attributeForName:@"viewBox"].stringValue;
    NSArray * oldParts = [[oldViewBox stringByReplacingOccurrencesOfString:@"," withString:@" "]
            componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSMutableArray * oldNumbers = [NSMutableArray array];
    for (NSString * part in oldParts)
    {
        if (part.length > 0)
        {
            [oldNumbers addObject:@(part.doubleValue)];
        }
    }
    if ((oldNumbers.count == 4) && ([oldNumbers[2] doubleValue] > 0) && ([oldNumbers[3] doubleValue] > 0))
    {
        if (hasWidth && (percentSize == NO))
        {
            scaleX = oldWidth / [oldNumbers[2] doubleValue];
        }
        if (hasHeight && (percentSize == NO))
        {
            scaleY = oldHeight / [oldNumbers[3] doubleValue];
        }
    }

    [MCPDocumentEditor changeDocument:document actionName:@"Crop to Contents" block:^{
        void (^setAttribute)(NSString *, NSString *) = ^(NSString * name, NSString * value) {
            NSXMLNode * node = [root attributeForName:name];
            if (node != nil)
            {
                node.stringValue = value;
            }
            else
            {
                [root addAttribute:[NSXMLNode attributeWithName:name stringValue:value]];
            }
        };

        setAttribute(@"viewBox", [NSString stringWithFormat:@"%@ %@ %@ %@",
                numberString(x), numberString(y), numberString(w), numberString(h)]);

        if (hasWidth && (percentSize == NO))
        {
            setAttribute(@"width", [numberString(w * scaleX) stringByAppendingString:widthUnit]);
        }
        if (hasHeight && (percentSize == NO))
        {
            setAttribute(@"height", [numberString(h * scaleY) stringByAppendingString:heightUnit]);
        }
    }];
}

#pragma mark - sheet

+ (void)showSheetForWindowController:(MacSVGDocumentWindowController *)windowController
{
    NSMutableArray<NSString *> * selectedIds = [NSMutableArray array];
    SelectedElementsManager * manager = windowController.svgXMLDOMSelectionManager.selectedElementsManager;
    for (NSUInteger i = 0; i < manager.selectedElementsCount; i++)
    {
        NSXMLElement * element = [manager xmlElementAtIndex:i];
        NSString * macsvgid = [element attributeForName:@"macsvgid"].stringValue;
        if (macsvgid.length > 0)
        {
            [selectedIds addObject:macsvgid];
        }
    }

    NSAlert * alert = [[NSAlert alloc] init];
    alert.messageText = @"Crop to Contents";
    alert.informativeText = @"Sets the viewBox, width and height of the document to the bounds of its drawing, "
            @"including stroke widths. Elements keep their coordinates. A background rectangle that fills the "
            @"document counts as part of the drawing.";
    [alert addButtonWithTitle:@"Crop"];
    [alert addButtonWithTitle:@"Cancel"];

    NSView * accessory = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 54)];

    NSTextField * label = [NSTextField labelWithString:@"Margin (user units):"];
    label.frame = NSMakeRect(0, 30, 140, 17);
    [accessory addSubview:label];

    NSTextField * marginField = [[NSTextField alloc] initWithFrame:NSMakeRect(144, 27, 70, 22)];
    marginField.stringValue = @"0";
    [accessory addSubview:marginField];

    NSButton * selectedOnlyCheckbox = [NSButton checkboxWithTitle:@"Use only the selected elements"
            target:nil action:nil];
    selectedOnlyCheckbox.frame = NSMakeRect(0, 2, 300, 20);
    selectedOnlyCheckbox.enabled = (selectedIds.count > 0);
    [accessory addSubview:selectedOnlyCheckbox];

    alert.accessoryView = accessory;

    [alert beginSheetModalForWindow:windowController.window completionHandler:^(NSModalResponse response) {
        if (response != NSAlertFirstButtonReturn)
        {
            return;
        }

        double margin = MAX(0.0, marginField.doubleValue);
        BOOL selectedOnly = (selectedOnlyCheckbox.state == NSControlStateValueOn) && (selectedIds.count > 0);

        NSArray<NSNumber *> * bounds = [self contentBoundsForWindowController:windowController
                selectedIds:(selectedOnly ? selectedIds : @[])];
        if (bounds.count != 4)
        {
            NSAlert * emptyAlert = [[NSAlert alloc] init];
            emptyAlert.messageText = @"Nothing to crop to";
            emptyAlert.informativeText = @"The document has no visible shapes, text or images to measure.";
            [emptyAlert beginSheetModalForWindow:windowController.window completionHandler:nil];
            return;
        }

        [self applyBounds:bounds margin:margin windowController:windowController];
    }];
}

@end
