# macSVG Release Notes

## macSVG v2.0 beta 7 - January 2027

This is a test version. It adds 18 JavaScript utilities, most of them generators for ready-made artwork, with examples of what each utility makes. Please keep a copy of important drawings, and [report problems](https://github.com/dsward2/macSVG/issues). It requires macOS 14.6 or later. The latest finished version is still [1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0). What else is new since 1.9 is in the notes of [2.0 beta 6](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.6), [beta 5](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.5), [beta 4](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.4), [beta 3](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.3) and [beta 1](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.1).

Sharing works as in 2.0 beta 3 to 6.

### New utilities

They are in the Utilities menu, and all show a live preview. The [guide](https://macsvg.org/user-guide/javascript-utilities/) describes them.

* **Backgrounds and patterns:** Pattern Generator, Blob and Wave Generator, Sky Background, and Mosaics and Mazes.
* **Decoration:** Badges and Banners (also pictures for Open Badges), Borders and Frames, and Kaleidoscope and Mandala, which repeats your own drawing around a center.
* **Mathematical shapes:** Math Curves and Fractals.
* **Information:** Charts, Pie Chart, Scales and Dials (rulers, graph paper, clocks and gauges), QR Codes and Barcodes, and Calendars and Tables.
* **Animation:** Loading Spinner, and Motion Generator with bubbles, snow, waves, gears and lines that draw themselves. They need no script.
* **Editing:** Edit Multiple Elements moves, scales, rotates or flips all selected elements, and converts or reverses several paths at once. Bezier Circle makes a circle from as many curves as you like.

### Also new

* **Examples.** The JavaScript Utilities window shows typical results of each utility, with the settings that made them. Click Source to see the code.
* **Color swatches.** Click the swatch beside a color setting to choose the color, and for most settings its opacity, in the color panel.
* **Steppers and counts.** Numbers in the utilities have stepper buttons. Spirograph and the Polygon Generator show how many path commands or points the shape has.
* **Filter Generator.** New textures: Fabric, Leather, Wood, Marble, Stone, Brushed Metal and Clouds. The Fade Out effect makes an element fade away toward one side.
* **Gradients.** The gradient editor has ready-made color sets, such as Sunset, Rainbow and Gold, and sets made from the color of the selected stop. Space Evenly and Reverse rearrange the stops.
* **For your own utilities:** settings that appear only when they are needed, color settings, examples, previews that play animations, and more helper functions.

### Changed

* The playback buttons of the animation timeline are at the bottom of the window, beside the horizontal scroller. The list on the left can be narrow again, which leaves more room for the timeline.
* The Pie Chart and Bezier Circle utilities replace the plug-ins Pie Chart Generator and Bezier Circle Path Generator.
* The plug-in Convert Selected Paths is gone. Use Edit Multiple Elements, or the path editor for a single path.

### Fixed

* Gradient editor: short colors such as `#abc` were shown with the wrong blue.
* The JavaScript Utilities window did not fill its width when it opened again at another size.
* Dragging a group moves everything in it. Parts inside a group that was folded in the outline stayed behind, and so did text lines with their own position. Groups with animations and copies also stay together.
* The buttons of the tool palette fill the width of their panel again.
* Printing has the right size. A drawing came out a third too large, and the zoom of the window changed the size on paper too. At 100 percent in Page Setup, 96 pixels are now one inch.

## macSVG v2.0 beta 6 - December 2026

This is a test version. It adds previews to six more utilities and links width and height in more places, and it fixes faults in 2.0 beta 5. Please keep a copy of important drawings, and [report problems](https://github.com/dsward2/macSVG/issues). It requires macOS 14.6 or later. The latest finished version is still [1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0). What else is new since 1.9 is in the notes of [2.0 beta 5](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.5), [beta 4](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.4), [beta 3](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.3) and [beta 1](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.1).

Sharing works as in 2.0 beta 3, 4 and 5.

### New

* **Previews in more utilities.** Align and Distribute, Crop to Contents, Round Numbers, Remove Unused IDs, Convert Shapes to Paths and Merge Paths now show the result beside their options before you click Run. The margin and the number of decimals have sliders. All the utilities that come with macSVG now have a preview.
* **Linked width and height.** The Proportional Width/Height option is now also in Export Images, in the video and GIF export, and for scaling in the Transform editors. A bracket with a link symbol joins the two values while the option is on. The Coordinates editor shows the bracket too.
* **Unapplied script code.** The script editor asks before it discards code that you typed and did not apply, when you select another script, close the drawing or quit.

### Fixed

* Round Numbers could damage a path or a list of points whose numbers are written without spaces between them, such as "1.999.5".
* Saving to a server that allows only file transfer (SFTP) and no commands now works, and Save As lists its folders. The file is sent under a temporary name and checked before it replaces the old one.
* New Folder failed on a server when the path in Save As ended with a file name.
* The outline no longer offers to drop an element inside a locked group.
* Polyline and polygon: ending a drawing could remove a real point or leave an extra one.
* Transform Elements Base Coordinates lost units such as "cm" and "%".
* Style attribute editor: a semicolon inside quotes or brackets split the declaration.
* Transform editor: Undo could fail while the cursor was in a value field.

## macSVG v2.0 beta 5 - December 2026

This is a test version. It repairs Find and the server file preview, and fixes faults in 2.0 beta 4. Please keep a copy of important drawings, and [report problems](https://github.com/dsward2/macSVG/issues). It requires macOS 14.6 or later. The latest finished version is still [1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0). What else is new since 1.9 is in the notes of 2.0 beta 4, 2.0 beta 3 and 2.0 beta 1 below.

Sharing works as in 2.0 beta 3 and beta 4, and these versions can share a drawing with each other.

### New

* **Size of the drawing.** The title of a document window shows how large the SVG file is, such as "drawing.svg (24 KB)". The size follows your changes after a moment.
* **Find in the outline.** Edit > Find > Find… now shows its search field, above the outline. Before, the field was hidden behind other controls. Press Escape to close it; the element it found stays selected.
* **Preview File.** When you open a drawing with File > Open With Network Connection…, the Preview File button in the file browser now shows the selected SVG or SVGZ file. Before, it did nothing.

### Fixed

* Find: on macOS 14, macSVG could freeze when you typed something that was not found and then pressed Command-Z.
* Find Next stopped after the last match inside a group. It now goes on with the rest of the drawing.
* Drawings with embedded pictures of more than about 5 MB took very long to open.
* Image editor: an embedded picture showed the picture of the element selected before, and Set could put that one into the drawing.
* Remove did nothing for path shape animations and for animations of text on a path.
* The editor panel closed after Undo and Redo, and after a color stop was added or deleted.
* Crosshair tool: the tool and its point handles went away after Undo and Redo.
* The rulers could be drawn wrong after the window changed its size, for example with the green button.

## macSVG v2.0 beta 4 - December 2026

This is a test version. It fixes drawing and path editing faults in 2.0 beta 3. Please keep a copy of important drawings, and [report problems](https://github.com/dsward2/macSVG/issues). It requires macOS 14.6 or later. The latest finished version is still [1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0). What else is new since 1.9 is in the notes of 2.0 beta 3 and 2.0 beta 1 below.

Sharing works as in 2.0 beta 3, and the two versions can share a drawing with each other.

### Changed

* The tool palette has a new order. The third row is now Text, Image, Freehand and Path, and the fourth row is Magnifier, Hand, Plugin and Transform. The first two rows are the same.
* Path editor, Segments tab: Edit, Delete and Subdivide are dimmed until you select a segment. Add is always available. Without a selection, it adds after the last segment.

### Fixed

* A shape drawn while another element was selected went right after that element in the file, but the canvas showed it on top of everything until the drawing was loaded again. The canvas now shows it in the right place at once. To draw on top, select nothing first.
* Crosshair tool: dragging the point after a smooth curve could write invalid numbers (`nan`) into the path, and the rest of the path disappeared.
* Crosshair tool: dragging a point also moved or bent the segment after it, if that segment used relative (lower case) commands. It now stays in place, also after horizontal and vertical lines and in closed paths.
* Path tool, Freestyle Path: with relative coordinates, the curve was drawn far from the mouse. With both kinds of coordinates, the first curve had a large bulge.
* Path editor, Segments tab: Add did nothing for a path without segments.

## macSVG v2.0 beta 3 - December 2026

This is a test version. People who join a shared drawing can now edit it with you, also over the internet. Please keep a copy of important drawings, and [report problems](https://github.com/dsward2/macSVG/issues). It requires macOS 14.6 or later. The latest finished version is still [1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0). What else is new since 1.9 is in the notes of 2.0 beta 1 below. Beta 2 was never released.

**Everyone who shares a drawing needs this version.** 2.0 beta 1 cannot join it, and macSVG says which Mac needs an update.

### New: editing together

* **Edit a drawing together.** When someone asks to join, choose View Only or Can Edit. A menu beside the person's name changes it at any time. See [Sharing a Document Live](https://macsvg.org/user-guide/sharing-documents/).
* **See who does what.** Each person has a name and a color. Circles in the title bar show who has the drawing open, outlines show what others have selected, and arrows show where they point. None of this is ever part of the drawing or of exported pictures.
* **Two people can change the same path.** Each one can drag other points of the same path, polyline or polygon at the same time. The same goes for different properties in a `style` attribute. While someone moves an element or has its XML text open, nobody else can change that element, and macSVG says who is changing it.
* **Chat.** Click the speech bubble in the title bar, or choose File > Show Chat. People with View Only can write too. macSVG does not save the chat.
* **Go on without a connection.** If a Mac that joined loses the connection, you can keep editing. When it is back within 24 hours, macSVG sends your changes by itself. If others changed the same thing meanwhile, theirs stays. macSVG then lists what did not fit, and can open your version as a separate document.

### New: sharing over the internet

* **No VPN needed.** In the Share window, turn on "Allow people on the internet". It is off each time you start. macSVG asks your router to open one port, puts the internet address in the invitation link, and closes the port when you stop sharing or quit. You can also open a port in the router yourself.
* **Use a relay if your router cannot open a port.** The relay is one small Python file in the macSVG source code, and runs on a computer that everyone can reach. It passes on encrypted data and cannot read your drawing. See its [instructions](https://github.com/dsward2/macSVG/tree/master/relay).
* When someone asks to join from the internet, macSVG shows their address. After ten wrong invitation codes, or three requests that you declined, it ignores that address for 10 minutes.

### New: editing

* **Lock elements.** The padlock checkboxes in the outline now work. A locked element, with everything in it, can be selected, but not changed: not by dragging, attributes, plug-ins, Delete or AI apps. Lock and Unlock can be undone. The lock is saved in the file as `data-locked="true"`, which other apps ignore, and a lock made in Inkscape works too.
* **Transform matrixes.** For a `matrix(a b c d e f)` in `transform`, the Transform editor shows a small grid with the six numbers, which you can change.

### Changed

* Undo takes back only your own changes, also when others edit at the same time. If someone else has changed the same thing after you, macSVG asks whether to go back past that change. The Edit menu now always shows whether there is something to undo or redo, and what it is.
* What you are typing stays when others or an AI app change the drawing. If they change the same value, macSVG tells you. If your text has no place anymore, you can copy it.
* When a change is not kept, a short line above the attributes says why.
* Your own scripts and internet links are protected when others can edit. A new link does not load on your Mac until you allow it. When someone adds or changes a script, all scripts and links stop until you allow them. The script stays in the document, so delete it if you do not want it.
* The canvas loads the drawing again much less often. Changes of texts, style sheets, gradients, patterns, filters and embedded pictures now show in place, so running animations continue and the canvas does not flash. A drawing with scripts still loads again after most changes, and so do changes of animations, of pictures from the internet, and of style sheets that contain animations or fonts.
* If an element was changed while its XML text was open, also by an AI app, the first click on Apply warns you before your text replaces it.
* An AI app no longer switches back to the arrow tool, unless you are drawing something at that moment.

### Fixed

* Path editor: Subdivide drew a wrong curve for smooth, quadratic and tilted elliptical segments, and for relative (lower case) commands. The path now always keeps its shape.
* Path functions: Convert to Absolute, Convert to Cubic, Reverse, Mirror, Flip, Scale, Rotate, Close and changing the start of a path gave wrong results for some paths, mainly for paths with relative commands, arcs, or several parts.
* Pictures from the internet sometimes stayed empty, or showed an icon with a question mark, until the page was loaded again, because macSVG asked the server for them too often.
* A space between two differently formatted parts of a text (`<tspan>`) could be missing on the canvas and in exported pictures, although it was in the file.
* The Text Content Editor keeps each text in its place when an element also has child elements, such as `<tspan>`. Before, Save moved the text behind them.
* Transform editor: transforms written without spaces between the numbers, such as `matrix(1 0 0-1 0 0)`, were left out of the list, and the next change removed them from the drawing.
* SFTP and SSH: macSVG checks that the server is the right one before it sends your password. It asks the first time you connect to a server and shows its key fingerprint, and it warns you if the key changes later. With keyboard-interactive login, it no longer writes the password to its output.
* SFTP and SSH: Save says so if the file could not be written, did not arrive complete or could not be put in place, and the old file stays. Before, macSVG could say that a drawing was saved when it was not. The Save button of the Save With Network Connection window now saves; before, it only closed the window.
* SFTP and SSH: file, folder and user names can have spaces, quotes, accents and other special characters. Before, some of them could crash macSVG, and a command hidden in a name could run on the server.

## macSVG v2.0 beta 1 - December 2026

This is a test version. It adds sharing a drawing live with other people, who can watch but not edit. Much of the app was also rebuilt inside, so please keep a copy of important drawings, and [report problems](https://github.com/dsward2/macSVG/issues). It requires macOS 14.6 or later. The latest finished version is still [1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0).

### New

* **Share a drawing with others while you work on it.** File > Share Document… makes an invitation code and a link for people on the same local network or VPN. You decide about each person, and up to five can watch at the same time. They choose File > Join Shared Document…, or click the link. They can look and copy, but not edit. The connection is encrypted. After a lost connection, macSVG keeps trying for up to 10 minutes. Everyone needs this version of macSVG. See [Sharing a Document Live](https://macsvg.org/user-guide/sharing-documents/).
* In a joined document, scripts do not run and nothing loads from the internet, until you allow it with Enable JavaScript… or Load Internet Links…. Linked video, sound and frames stay off.

### Changed

* Undo and Redo take back only what a step changed, instead of replacing the whole document. Path functions, script changes and saving in the attribute and text editors are now Undo steps with their own names.
* Adding, deleting, moving and grouping ordinary shapes no longer loads the canvas again, so animations keep running.
* Drawings with thousands of elements are much faster to edit. With 6,000 elements and the whole outline open, adding one took about 30 seconds and now takes less than one.
* A closed document is released from memory. Before, each one kept about 27 MB until you quit. Its Animation Helper and Filter Generator windows now close with it.
* Option-arrow in the outline can be undone, also moves polylines, polygons and `<use>` elements, and follows the direction on the canvas in rotated or scaled groups.
* The window's zoom is no longer saved in the drawing.
* In the Transform editor, the center of rotation is shown as a circle with a crosshair.
* When you drag from the start point of a new path, its first segment shows at once.

### Fixed

* Opening a file that is empty or not an SVG drawing could crash macSVG. Now a message says why it cannot be opened.
* SFTP and SSH: `localhost`, `.local` names and ports other than 22 work, messages give the reason when a connection fails, and a server that does not answer is given up after 10 seconds.
* Path data with repeated points after `M`, arc flags without spaces, or a capital `E` in numbers was read wrongly, and could change when edited.
* Save in the plain Attribute Editor and the Text Content Editor did not mark the document as changed, so it could close without asking to save.
* Edit XML Text accepts elements with `xlink:href`, such as `<use>`.
* The Create New MacSVG Document window no longer blocks the rest of macSVG. Quit (Command-Q), Open, Join Shared Document and the other windows work while it is open. It closes when any document opens, and has a close button.
* Width and height of a new document accept only numbers. Before, letters gave an empty canvas.
* The JavaScript Utilities window shows the whole description of a utility. Before, long ones were cut off after two lines.
* In the JavaScript Utilities window, the line numbers no longer cover the first letter of each line of code in utilities with 100 or more lines.

## macSVG v1.9 - December 2026

macSVG 1.9 has five new JavaScript utilities, live previews with sliders, and utilities that AI apps can run. It requires macOS 14.6 or later.

### New

* JavaScript utilities can show a live preview beside their settings, with sliders for numbers. Spirograph, Randomize Colors, Duplicate in Grid, Transform Around Center and the new utilities below, except Merge Paths, do. The preview follows a slider as you move it, and your drawing does not change until you click Run. "Whole Drawing" shows the result in place, and "Changes Only" shows just the new or changed elements on gray. A value beyond a slider's range can still be typed. Your own utilities can use both, with `preview: true` and `slider: [from, to, step]`.
* Combine Shapes, a new utility, makes one path from the areas of the selected shapes: unite, subtract, intersect or exclude. Curves stay curves.
* Duplicate Around Circle, a new utility, copies the selected elements around a circle or part of one.
* Scale Document, a new utility, makes the whole drawing and its canvas larger or smaller, by percent or to a new width.
* Clean Up Attributes, a new utility, deletes empty attributes and those that only repeat SVG's defaults, without changing how the drawing looks.
* Merge Paths, a new utility, puts the selected paths into one path element. The lowest path keeps its place, id and look. An option cuts holes where the paths overlap.
* AI apps can list and run the JavaScript utilities, the built-in ones and your own, if "Allow AI apps to change documents" is on. Each run is one Undo step. With these tools they cannot add or change the code of a utility.
* Utilities can delete elements, by returning `delete` with a list of `macsvgid` values.

### Changed

* Spirograph draws smooth curves instead of short straight lines, and most patterns make smaller files.
* The Filter Generator opens the filter that the selected element uses. If you have unsaved work in the window, it stays, and a message says so.
* The Filter Generator preview zooms to the selected elements, and opens with them instead of the sample artwork. Elements that move are still shown in the whole drawing.
* In the JavaScript Utilities window, hold the mouse over a name in the list to see all of it.
* When JavaScript is off, the sheet for a script from an AI app says if other scripts in the drawing will also run.

### Fixed

* The outline no longer folds up after several edits in a row by a utility or an AI app.
* Running a utility could turn JavaScript on in a document window where it was off, and reloading a drawing could turn it off for a utility that was running.
* Filter Generator: the preview no longer applies a filter twice when it is set in the style of an element.

## macSVG v1.8 - December 2026

macSVG 1.8 edits the SVG filters already in a drawing, and makes new documents with an animation library that works offline. It requires macOS 14.6 or later.

### New

* The Filter Generator can edit filters that are already in the drawing, including their animations. Choose one from the new Edit menu, or select the filter before you open the window. "Update Filter" changes it as one Undo step, and "Save as New Filter" leaves the original alone. Effects that the window cannot edit are kept as they are, and can still be moved or removed.
* The Create New MacSVG Document window can put the animation library inside the new file, instead of linking to it, so the drawing works without an internet connection. Tick "Embed a copy in the file (works offline)". macSVG downloads a library the first time you embed it, checks it, and keeps it for later documents.
* The Filter Generator preview plays more kinds of filter animation, such as those with several steps or a set number of repeats.

### Changed

* The Snap.svg starter code has a comment that explains which animations do not work with Snap.svg's `element.animate`, and what to use instead.

### Fixed

* Look Up keeps names with hyphens whole, such as `stroke-width`. Before, it offered only `stroke` or `width`.
* Look Up marks the right library with "(used here)" when a library is embedded in the drawing, and no longer offers MDN pages that do not exist.
* Debug in WebKit Inspector no longer changes how scripts run. Before, a script could not see names that an earlier script made with `let`, `const` or `class`, or in strict mode, and scripts that hold data, such as JSON, were run as code. Saved files were not affected.
* The Script Element Editor says that the drawing is still loading while it waits for a linked library. Before, it could say that the script ran without errors.
* Filter Generator: animating Levels / Alpha Curve from its neutral setting works.

## macSVG v1.7.1 - December 2026

macSVG 1.7.1 makes it easier to connect AI apps. It requires macOS 14.6 or later.

### New

* Settings has a new "Show Token…" button, for AI apps that have no setup button in macSVG or that ask you for the token. It shows the private token, command and arguments. "Copy Token" copies only the token, and "Copy Setup" copies the complete setup to paste into the AI app.

### Fixed

* AI apps can connect as soon as macSVG opens. Before, they could not connect until you closed the "Create New MacSVG Document" window that appears at startup.
* When macSVG refuses an AI app's token, the message now says where to find the current one.

## macSVG v1.7 - December 2026

macSVG 1.7 lets AI apps propose scripts that you review and approve, limits what those scripts can reach on the network, animates more in the Filter Generator, and fixes the image and video exports. It requires macOS 14.6 or later.

### New

* AI apps can propose scripts. When the new setting "Allow AI apps to propose scripts, which you approve" is on, an AI app connected to macSVG can suggest JavaScript for a drawing. A sheet shows the complete code, and you choose Decline, Insert with JavaScript Off, or Insert and Run. The script is inserted as one Undo step, and the AI app can read its run-time errors to correct it. The setting is off by default.
* Scripts from AI apps have limited network access. In macSVG, a drawing that contains one can load only the addresses the drawing itself links to and the https addresses you approved with the script. Changing the code ends its approval. These limits do not apply when the file is opened in a web browser.
* Settings > Approved Scripts… lists the scripts you gave network access, with their addresses, and can withdraw that access.
* AI apps can ask for previews that play the drawing's scripts, so they can check scripted motion. These previews always have the network limits.
* The Filter Generator can animate color settings, in addition to numbers.
* The Filter Generator has a Scrub slider under the preview, to step through an animated filter by hand.

### Changed

* SVG > Export Images no longer has the iOS and macOS icon set options. Apple's Icon Composer, which comes with Xcode, makes app icons from SVG files.
* macSVG no longer lets drawings look up host names in advance (DNS prefetch), because a script could use that to send data out. Links and images load as before.

### Fixed

* Video, GIF and image exports show CSS animations and JavaScript animation at the right time in each frame. Before, they could stay at their start or run at the wrong speed.
* SVG > Export Images: "Animation Images" saves every frame as its own numbered file in a new folder. Before, only the last frame was left.
* SVG > Export Images: Width and Height resize the drawing, and are kept when you change another option. Sizes in cm, mm, in, pt and pc are understood.
* SVG > Export Images suggests a file name with the right extension for the chosen format.
* The HTML5 video and GIF export suggests the right size for drawings sized in units such as cm.

## macSVG v1.6 - December 2026

macSVG 1.6 is about animation: a new SMIL Animation Helper, animated SVG filters, and more control over time in the previews and the timeline. It requires macOS 14.6 or later.

### New

* Utilities > SMIL Animation Helper… helps you get started with animation. Choose a preset (fade, pulse, blink, grow and shrink, spin, wiggle, bounce, slide in, move along a path, color change) or build your own list of animations, watch them in a live preview, and add them to the selected elements as one Undo step. Spin and scale can be about each element's own center, a point you choose, or the center of a selected element.
* The helper works on an outline of a working copy of your selection: group and ungroup rows, drag rows into groups, and attach animations to any highlighted rows, so nested groups can move like a jointed arm. Hover a row to see its element as XML. Pivots can be dragged in the preview (Rest pose shows the artwork without its animations), and test sliders preview rotation, movement, scale and opacity values and copy them into an animation. Two jointed-arm examples can be loaded, one of them already animated.
* The Filter Generator can animate filters. Tick any slider setting to make it move to a second value, and set the duration, delay, repeat, easing and back-and-forth. Every element using the filter animates.
* The previews in both windows have the timeline's controls: go to start, previous frame, pause or resume, next frame, and the current time in seconds.
* Type a time: click the current time in the main window, the SMIL Animation Helper or the Filter Generator, enter a number of seconds and press Return. The animation goes there and pauses.
* Loop playback: in the timeline options, tick "Loop playback at the export length" to start again from zero at the export length (or the estimated loop length).

### Fixed

* When the drawing is zoomed in and the web view reloads, for example when the Animate checkbox is turned on or off, or the timeline Restart button is pressed, the drawing stays scrolled to the same place instead of jumping back to the top left corner.

## macSVG v1.5.1 - December 2026

macSVG 1.5.1 is a small update to the Filter Generator. It requires macOS 14.6 or later.

### New

* Filter Generator: drag an effect up or down in the Effects list to change the order, in addition to the Up and Down buttons.

For what was new in 1.5, see the [1.5 release](https://github.com/dsward2/macSVG/releases/tag/v1.5.0).

## macSVG v1.5 - December 2026

macSVG 1.5 adds JavaScript utilities, a Filter Generator, and new animation timeline tools: frame stepping, pause and play for JavaScript animation, breakpoints and zoom. It requires macOS 14.6 or later.

### New

* Utilities > Utility Scripts…: a window for JavaScript utilities, small programs that change the whole document or the selected elements. macSVG includes Crop to Contents, Round Numbers, Remove Unused IDs, Align and Distribute, Transform Around Center (scale, rotate, flip), Randomize Colors, Duplicate in Grid, Convert Shapes to Paths and Spirograph, which draws spirograph-like paths. The window lists the built-in utilities and the `.js` files in your Utilities folder, with a search field, and creates (New), edits (code editor with line numbers, syntax colors and a validity check), duplicates, deletes (to the Trash), shows in Finder and runs them. A file with an error stays in the list so it can be fixed. The "Use only the selected elements" box is checked by default when something is selected. A utility runs on a script-free copy of the document in a hidden web view and returns a list of changes that is applied as one Undo step (GitHub issue 14).
* Crop to Contents sets the document's viewBox, width and height to the bounds of its drawing, including stroke widths, with an optional margin and an option to use only the selected elements.
* The macsvg.org website shows animated pictures as still images when the visitor's system has Reduce Motion turned on (GitHub issue 13).
* Utilities > Polygon Generator shows a live preview of the shape beside the fields, drawn over the drawing area in the document's own coordinates so you can see where it lands, even outside the page. It redraws as you change the shape or any value, explains what is wrong when a value is not valid yet, and has Zoom Out, Zoom In, Pan (hand) and Fit buttons. The numeric fields have steppers, and Fill and Stroke have color wells.
* The Plug-Ins menu is now called Utilities. Utility Scripts… is its first item, followed by the plug-ins. Fixed menu plug-ins running the wrong plug-in, and a spelling error in the Transform Elements dialog.
* The animation timeline has Go to Start, Previous Frame and Next Frame buttons and a frames per second field, for stepping through an animation picture by picture (GitHub issue 11). The frame rate is remembered and is the starting value in the image, video and GIF export dialogs. Restart, Go to Start, Previous Frame, Play/Pause and Next Frame form one row of matching buttons, and Pause, Play and the frame buttons also hold and step CSS animations and JavaScript animation (requestAnimationFrame, timers, Date).
* Timeline breakpoints: right-click the timeline to add a breakpoint, and the animation pauses exactly there. Drag a marker to move it. Breakpoints last while the document is open.
* Utilities > Filter Generator… builds SVG filters from a pipeline of effects (blur, shadow, color, noise, warp, lighting and more) with sliders and a live preview, 12 presets, and applies the filter to the selected elements as one Undo step.
* The timeline has a Timeline options popover (frame rate, export length, horizontal zoom with Fit), so its left side is narrower and shows more of the timeline. The list of animation elements fills its pane and shows the full text as a tooltip.

### Fixed

* SVG > Export Images writes images of exactly the width and height chosen, instead of twice that size on a Retina display (GitHub issue 25).
* Printing uses the orientation and scale chosen in File > Page Setup (issue 17).
* Edit > Cut, Edit > Copy and Command-C work in the Edit XML Text sheet and in editor windows such as the Script Element Editor, not only with the right-click menu (issue 26).
* The About panel's scrolling text no longer says macSVG 1.3, and its text can be copied with Edit > Copy and Command-C (issue 5).

## macSVG v1.4 - December 2026

macSVG 1.4 adds support for JavaScript animation libraries. It requires macOS 14.6 or later.

### New

* Script Element Editor plug-in for `script` elements. Edit JavaScript with syntax colors and a syntax check, insert snippets and element ids, link a library (SVG.js, D3, GSAP, Anime.js, Snap.svg or another URL) by name and version, check that it loaded, and embed a verified copy of it in the file for offline use.
* Script Element Editor window: open the code in its own resizable window with line numbers, wrap lines, text size, go to line, matching bracket highlight, auto-indent, indent and outdent, comment and uncomment, and find.
* Script Element Editor shows run-time errors from the script, such as a misspelled library method, after Apply, Run Again or selecting the script.
* Script Element Editor window: Debug in WebKit Inspector opens the Inspector with its debugger on and lists each inline script by name in Sources, with its own line numbers, to pause at errors and breakpoints.
* The Create New MacSVG Document window has an Open Recent button (the same list as File > Open Recent, plus Open Other…), so you can reopen a document instead of creating one.
* Script Element Editor: the message lines in the panel and the editor window wrap to fit their width instead of being cut off.
* Help > JavaScript Library Documentation links to the official documentation of SVG.js, GSAP, D3, Anime.js and Snap.svg, and to the MDN JavaScript and SVG references.
* Script Element Editor: right-click a word in the code for Look Up, which searches the documentation of SVG.js, GSAP, D3, Anime.js and Snap.svg (those used in the drawing first), the MDN JavaScript reference, and the MDN SVG element or attribute page when the word is one.
* Edit XML Text: the same right-click Look Up menu is available in the Edit XML Text sheet.
* JavaScript editor window: the "Line 1 of 21, column 1" position label no longer clips; the window's minimum width is a little larger.
* The Create New MacSVG Document window has an Animation library choice (None, SVG.js, GSAP, D3, Anime.js or Snap.svg). A new SVG document then links the library from the jsDelivr CDN and includes a script that animates the sample text, as a starting point.
* MCP: the new_document tool takes an optional animation_library (none, SVG.js, GSAP, D3, Anime.js or Snap.svg), which does what the Animation library menu of the New window does.
* Help > macSVG User Guide (was macSVG Help) opens the User Guide on macsvg.org. The unfinished built-in Help Book, which only showed a placeholder page, has been removed from the app.
* Help > Browse SVG Examples… includes a new example, a roulette wheel animated with the SVG.js library.
* Help menu: removed the W3C SVG Specification PDF (it was disabled), O'Reilly Commons, W3Schools and Clker.com commands.
* Settings: the AI app buttons are named Set Up Grok Build, Set Up ChatGPT Codex and Set Up Google Antigravity, and a note names the trademark owners.
* Script Element Editor: a Disable JavaScript / Enable JavaScript button, in the panel and in the editor window, does what WebKit > Disable JavaScript does, so scripts stop changing shapes while you edit. Enabling JavaScript, by the button or the WebKit menu, now reloads the drawing as the timeline's reload button does, so the animation restarts without a manual reload.
* The buttons below the Elements outline (add, delete, duplicate, edit XML text, info) are dimmed when no element is selected.

### Fixed

* The Script Element Editor's menus no longer overlap when the editor panel is resized.

## macSVG v1.3.1 - December 2026

A maintenance release. macSVG 1.3.1 requires macOS 14.6 or later.

### Fixed

* Generate Core Graphics Code: paths with arcs, smooth curves and closed subpaths, paint set by style or inherited from a group, opacity, linear and radial gradients, stroke widths under transforms, and text are now generated correctly, and the contents of defs are no longer drawn.
* Spaces in text, such as those around entities, are kept when opening SVG files.
* The Transform Attribute Editor places new operations in the order translate, rotate, skew, scale, and its buttons are in the same order.
* The share button beside the preview server address opens the share menu.

## macSVG v1.3 - December 2026

**macSVG 1.3 requires macOS 14.6 or later.** It runs natively on Apple Silicon and Intel Macs. For older versions of macOS, use macSVG 1.2.

### New

* AI apps (Claude, Codex, VS Code, Grok, Antigravity and others) can view and edit your documents through a built-in MCP server, with one-click setup in the Settings window. It is off until you allow it.
* Magnifier, hand, freehand and transform tools in the tool palette.
* Path Element Editor: split, join, close and linearly duplicate paths, convert to relative coordinates, transform points, set the center of rotation, and use a path as a clip path or motion path.
* Polygon Generator plug-in.
* Animated GIF export.
* Export length for video and GIF: stored in the document, estimated from the animations as a seamless loop, set in the timeline or the SVG menu.
* Animation timeline: drag to scroll, click to select, and right-click menus.
* Element ID Tools: assign missing ids, rename duplicate ids, or replace every id.
* Jump to a referenced element (href, url(#id), animation timing) from the outline, the drawing or the attributes table.
* Right-click menus for the drawing and the Elements outline, Reveal Selected Items in Outline, and Reveal in Finder.
* Settings for new image elements: link or embed the picture, and keep it in defs with use elements.
* A setting to allow or block other devices from the built-in HTTP server.
* The SVG 2 href and paint-order attributes are recognized.

### Fixed

* Selection handles for use elements, animated text and lines, animateMotion with mpath, transformed elements and selected groups.
* Dragged elements and transform handles follow the mouse under transforms.
* Closed paths losing their closing segment, and translating paths with arcs or relative commands.
* Drag reordering in the Elements outline.
* Negative positions in the Coordinates Attribute Editor, and units lost from negative values.
* Pasting elements that use xlink:href.
* Scaling in exported HTML5 video.
* Crashes opening some animation durations, selecting some animated elements and editing text paths.
* A save failure caused by a repeated namespace declaration.
* The Image Element Editor showing "Link to Image" for embedded pictures.
* Placement of new pie charts, and the layout of the web color table.
* The default image link and the embedded video and iframe examples.

## macSVG v1.2 - July 16, 2022

This release of macSVG 1.2 adds support for Macs with Apple Silicon M1/M2 processors.

Update build architectures for X86_64 and Apple Silicon.

Replace the libssh2 library with the Swift package Libssh2Prebuild.

Made a minor change in text_on_an_animated_path.svg to work around a WebKit animation bug.

## macSVG v1.1.7 - May 12, 2020

This release of macSVG 1.1.7 contains several bug fixes, notably with copy, paste and drag commands.  Several views containing stepper controls have bug fixes.

Editing for SVG paths with relative coordinates is improved.

Some improvements were made for editing animation with keyTimes/keySplines/keyPoints animate, animateMotion and animateTransform elements.  

The built-in HTTP server was migrated to use GCDWebServer.

## macSVG v1.1.6 - December 9, 2019

Several deprecation warnings about WebKit were supressed with #pragma statements.

Several deprecated API calls were fixed, such as updating NSURLRequest to use NSURLSessionDataTask instead.  Several drag-and-drop functions were also updated.

JavaScript is now programatically enabled when a document window is opened.

Several bugs were fixed in NSTableViews and the NSOutlineView for the SVG XML document.  Some bugs were fixed for tool tips in the outline view to display the full text of an element when the mouse hovers over an outline item.

All remaining cell-based table views were converted to view-based.  In most cases for table views, MakeViewWithIdentifier:owner: now passes NULL as the owner.

The user interface for editing the keyTimes, keySpines and keyPoints attributes for the animate, animateMotion and animateTransform elements were updated.  Each row in the table view contains a combo box which allows linear, ease-in, ease-out or ease-in/out animation timings to be set.  The keySplines curve is displayed for each item.  The user interface tries to make sure that the correct number of parameters are availabe for editing based on the number of items in the values attribute.

Some third-party libraries were updated: libssh2, CocoaLumberjack and CocoaAsyncSocket.

Stepper controls were added in the AnimateTransform editor for the transform values.

The URL for viewing SVG documentation was fixed to match the new location at the w3c website.

A bug was fixed in several places where an extra semicolon was added after the final item in values attributes.

The tool panel now contains a Share button.  It can be used with AirDrop to quickly open the current SVG document on an iPhone, iPad or another Mac.

The URL for the Google SVG Search under the Help menu was fixed.

The OpenClipArt.org website under the Help menu is currently offline due to the murder of one of the developers getting murdered in Syria, and then that website got hacked.  Hopefully, the OpenClipArt website will return soon.

## macSVG v1.1.5 - February 1, 2019

MacSVG v1.1.5 provides a temporary fix for the application to work in macOS Mojave Dark Mode.  For now, the app will "opt-out" of Dark Mode, and render views as a Light Mode application.  Specifically, the NSRequiresAquaSystemAppearance is set to true in Info.plist to force Light Mode rendering.  The next release will adjust the views to provide a proper Dark Mode user interface.

## macSVG v1.1.4 - May 8, 2018

MacSVG v1.1.4 fixes a bug in the Element Info plugin.  The bug prevented the Element Info panel from displaying live updates as elements were moved, resized, etc.

## macSVG v1.1.3 - May 8, 2018

MacSVG v1.1.3 features several bug fixes, mostly for the <path>, <image> and <animateTransform> elements, and the user interface for those elements.

In the Image Element Editor, the image box labeled "Drag image or SVG into box" now works as described.

In previous releases, the Image and Text tools remained the active tool after clicking in the SVG web view.  That is changed in this release, those tools will switch to the Arrow tool after clicking in the web view, consistent with the behavior of other drawing tools like the Rect and Circle tools.

## macSVG v1.1.2 - November 26, 2017

MacSVG v1.1.2 introduces a new plug-in called Element Info.  This plug-in displays information about the currently selected element, and is especially helpful when drawing a new element or editing an existing one.  The ElementInfoEditor shows these attribute values, depending on the element: x, y, width, height, cx, cy, r, rx and ry.  The plug-in also show the current bounding box in the web view for the selected element, and the current DOM mouse page coordinates.

When the center-of-rotation handle is dragged to new coordinates, if the selected element contains an "animateTransform" element, the app will attempt to sync the new center-of-rotation coordinates to the animateTransform element.  This works best if the SVG animation is stopped or paused.

Added ToolTips to the XMLOutlineView view.  When the mouse hovers over the Element column in the outline view, the XML representation of the element will be displayed.

## macSVG v1.1.1 - November 20, 2017

MacSVG v1.1.1 features improvements to the SVG web view rulers, the XML outline view, and drag-and-drop functions.

The new web view rulers now display numerical values at the major marks.  The rulers will scale and translate to match the web view zoom factor and the scroll bar knobs.

The XML outline view was converted from cell-based to view-based, and the layout and fonts were adjusted slightly.

The XML outline view was improved for drag-and-drop operations, especially when multiple items are selected.  The user interface has a new rule for using the mouse to select a single item within an existing selection; in that situation, use a double-click to select the single item.

This release changes the format of the downloadable application file to use simple Zip compression only.  Previously, a DMG disk image was contained within the Zip file.  To install the application, expand the Zip file, then drag macSVG.app to the /Applications folder.  

## macSVG v1.1 - October 24, 2017

Several improvements and bug fixes were made for using the "transform" attribute for translate, scale, rotate, skewX and skewY operations.  The interactive controls in the web view now work better with nested transformations using &lt;g&gt; group elements.  Although a transform attribute can contain multiple operations, the controls may work better if the transform operations are divided into nested groups.

A new center of rotation control handle is now displayed in the web view while editing a rotate transform.  The new handle can be dragged in the web view to change the center of rotation point, and the other handles can be dragged to rotate around the center of rotation point.

A new item is added to the Plug-Ins menu called "Path Text Generator".  The user can enter a line of text and select a font, then click a button to generate a &lt;path&gt; element to draw the shape of the text.  User settings are available for font size and origin offset.  Two options are available for generating the path: 1) the whole string converted to a single path element, or 2) each character in the string is converted as a separate path element.


<hr>

macSVG - [https://macsvg.org](https://macsvg.org)

macSVG project - [https://github.com/dsward2/macsvg](https://github.com/dsward2/macsvg)

Copyright (c) 2016-2019 by ArkPhone, LLC.

All trademarks are the property of their respective holders.

