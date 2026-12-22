# Design: Script Element Editor plug-in (draft, 2026-12-18)

Status: all four phases built 2026-12-18 (see the results at the end).

## Why

Selecting a `<script>` element in macSVG today gives the generic attribute table
and a plain text node. Editing the code goes through the "Edit XML Text" sheet
(`TextEditorController`), which already stores script text as CDATA. That is
enough to change one number, but it is awkward for what the SVG.js demo
(`svgjs-demo.svg`, 2026-12-18) showed: a script that animates shapes by id, and
a second `<script>` that loads a library from a CDN.

What the demo showed about the current state:

- JavaScript runs in the web view. The library loaded and both shapes animated.
- Scripted motion is invisible to the animation timeline, which edits SMIL only.
- `render_preview` and the MCP `add_elements` tool refuse or skip script on
  purpose (`MCPSnapshotRenderer` sets `allowsContentJavaScript = NO`). That is a
  safety rule for Claude, not a limitation of the app.
- `SVGWebKitController` already has `enableJavaScript` / `disableJavaScript`.

## Goals

1. Edit script code comfortably, with the shapes it refers to visible beside it.
2. Add and manage library links without typing URLs.
3. See the effect of an edit immediately ("Run again").
4. Warn about the portability cost of scripted SVG, once, plainly.

Non-goals: a debugger, a JS linter bundled from npm, editing scripted motion on
the timeline, running script in exports (see Open questions).

## Where it fits

A standard element-editor plug-in in `MacSVG Plugin Projects/macSVG Plugins/`,
named `ScriptElementEditor`, like `ImageElementEditor`:

- subclass `MacSVGPlugin`;
- `isEditorForElement:elementName:` returns the plug-in name when
  `elementName` is `script`;
- `editorPriority` 30 (same as the image editor);
- `beginEditForXMLElement:` loads the target's text or `href` into the view;
- changes go to `pluginTargetXMLElement` (the master XML), then
  `updateDocumentViews`.

No change to the plug-in framework is needed. The app-side changes are small and
listed at the end.

## The editor panel

The editor panel is narrow (it shares the column with the attributes table), so
the layout is a vertical stack. The panel shows one of two modes, chosen from
the element:

### Mode A: library link (`<script href=...>` with no text)

| Control | Does |
|---|---|
| Library popup | SVG.js, D3, GSAP, Anime.js, Snap.svg, "Other URL…" |
| Version popup | pinned versions for the chosen library |
| URL field | shows the resulting URL; editable, so "Other URL…" works |
| Attribute | writes `xlink:href` (what the demo uses and what macSVG's tree already shows); also writes `href` when the document's SVG 2 usage allows it |
| "Use local copy" checkbox | see Offline copy |
| Status line | "Loaded" / "Failed to load" from the web view, so a typo or no network is visible |

The library list lives in a plist inside the plug-in bundle (name, versions,
CDN URL template, license, size). Adding a library means editing a plist, not
code.

### Mode B: inline code (`<script>` with text)

| Control | Does |
|---|---|
| Code view | monospaced `NSTextView`, line numbers, no smart quotes, tab = 2 spaces, bracket matching |
| Syntax colour | keywords, strings, comments, numbers; simple regex tokenizer, JavaScript only |
| Id completion | typing `'#` or `getElementById('` offers the `id`s in the document |
| Insert Snippet popup | library-aware templates, e.g. SVG.js "animate element by id", D3 "bind data to circles" |
| Syntax check | on pause in typing, parse with `JSContext`'s `evaluateScript` inside `new Function(...)` so nothing runs; shows the first error with line number |
| Run Again button | reloads the document views (`updateDocumentViews`) so the script restarts from the first frame |
| Apply | commits the text as CDATA (same rule as `TextEditorController`), with undo registered through the document |

Both modes show a one-line banner, dismissible and remembered per document:

> Scripted SVG runs in macSVG and in web pages. It is removed by many other
> places that accept SVG (image tags, WordPress media library, GitHub, email),
> and it does not appear on the animation timeline.

### Element ids panel

A collapsed list at the bottom: every `id` in the document with its tag, so you
can see `ball`, `square`, `label` while writing the code. Double-click inserts
`SVG('#ball')` (or `document.getElementById('ball')` when no library is linked)
at the caret. Selecting an id also selects that element on the canvas, which
helps when the script moves shapes away from where they were drawn.

## Editing scripted animations (the question from the demo)

The demo's open question was whether a JS animation can be edited afterward.
Answer for this design:

- Yes for the **code** (this editor) and for the **shapes** (ordinary elements).
- No for the **timeline**: macSVG cannot read keyframes out of arbitrary
  script. Not attempted.
- One practical consequence: while editing a shape, a running script keeps
  overwriting its attributes. macSVG already has the **WebKit > Disable JavaScript /
  Enable JavaScript** command (`SVGWebKitController`), which turns JavaScript off in the
  document's web view. Checked on screen: with it off the drawing's scripts stop
  and the selection handles and Element Info still work, because macSVG's own calls
  into the page are not affected. (An earlier version of this note assumed handles
  would break, from a code comment; that was wrong.) The editor has a **Disable /
  Enable JavaScript** button in the panel and in the editor window for the same
  command. Enabling reloads the drawing (as the timeline's reload button does), so
  the scripts start again; the WebKit menu command now does the same.

## Offline copy

CDN links break offline and in some contexts. "Use local copy" has two options:

1. **Embed**: copy the library source into an inline `<script>` as CDATA. The
   file becomes self-contained and grows (roughly 280 KB for D3 and 70 KB for
   SVG.js, minified). The editor warns with the size first.
2. **Cache only**: keep the CDN link in the document but cache the file in
   `~/Library/Application Support/macSVG/ScriptLibraries/` so the preview works
   offline.

First version: embed only, from files the plug-in downloads on request and
verifies against a SHA-256 stored in the plug-in. Never download without the
user pressing a button and confirming.

## Safety

- The editor edits what the user types or picks. It never fetches or runs
  anything on its own.
- The library plist pins versions and (for embed) SHA-256 hashes; an "Other URL"
  entry is marked "not verified".
- The MCP rule stays: `add_elements` continues to refuse `<script>`. Claude
  proposes script as text for the user to paste into this editor. Revisit only
  if the user asks for it. (Revisited 2026-12-22: `propose_script` shows the user
  the code to approve. See "Proposed scripts" in `MCP-DESIGN.md`.)
- Opening a document that contains script already runs it in the preview. A
  later option could ask first for documents from unknown sources; out of scope
  here.

## App-side changes

1. Register the plug-in (bundle build phase, like the other plug-ins).
2. `SVGWebKitController`: a public "script status" callback so Mode A can show
   Loaded / Failed (page load delegate already exists).
3. Outline buttons: nothing; the new dimming from PR #105 applies.
4. User guide page on macsvg.org under plug-in editors, using the demo file as
   the example (same pattern as the Transform Attribute Editor page).

## Phases

1. **Mode B basics**: code view, Apply as CDATA, Run Again, script on/off,
   undo. About the size of the Transform editor.
2. **Mode A**: library popup, version popup, load status.
3. **Aids**: syntax colour, id completion, id list, snippets, syntax check.
4. **Offline embed**.

Each phase is one pull request and is usable by itself.

## Open questions

1. **Exports.** Does the video/GIF exporter (`SVGtoVideoConverter`, which
   enables JavaScript) capture script-driven motion? If it steps through time
   with SMIL controls only, script animations would export as a still. Test
   with `svgjs-demo.svg` before promising anything.
2. **`href` versus `xlink:href`.** macSVG's attribute lists and the web view
   accept both; choose one default (proposal: `xlink:href`, as the demo).
3. **Which libraries first.** Proposal: SVG.js, D3, GSAP, Anime.js. Snap.svg is
   less maintained.
4. **Syntax check method.** `JSContext` parse-only is simple; a bundled JS
   parser would give better messages but adds a dependency.
5. **Should the editor also cover `<style>`?** Same layout, CSS instead of JS.
   Tempting, but a separate plug-in keeps this one small.

## Phase 1 result (2026-12-18)

Built: `MacSVG Plugin Projects/macSVG Plugins/ScriptElementEditor/`, registered in
`macSVG.xcodeproj` like the other plug-ins. The panel is built in code (no xib):
info line, Apply / Revert / Run Again buttons, status line, monospaced code view,
portability note. Priority 50.

Checked in a Debug build against a copy of `svgjs-demo.svg`:

- the editor appears for `<script>` elements and shows the animation code;
- typing enables Apply and Revert; Revert restores the stored code;
- Apply writes the code back as CDATA (plain escaped text if it contains `]]>`),
  reloads the views, and the scripted animation visibly changed (a deliberately
  broken edit stopped the square from spinning);
- Edit > Undo restored the code and the animation.

Findings:

- The Info.plist needs `NSPrincipalClass` set. The plug-in loader uses
  `bundle.principalClass`, which with an empty value is the first class in the
  bundle; a helper class in the same bundle made every plug-in fail to load.
- Unapplied edits survive a reload of the same element but are discarded if
  another element is selected (the status line shows "Edited, not applied yet.").
- Not done in phase 1: the JavaScript button (added later, see above), library popup (phase 2),
  syntax colour, id completion, syntax check (phase 3), embedding (phase 4).
- Run Again currently reloads through `updateDocumentViews`; whether that always
  restarts a script that has already finished its work was only seen working here
  after Apply.

## Phase 2 result (2026-12-18)

Built in the same plug-in. A segmented control at the top switches between
**Inline code** and **Library link**; Apply writes whichever mode is shown.

Library link mode: Library popup (SVG.js, D3, GSAP, Anime.js, Snap.svg, Other
URL…), Version popup, URL field, and a **Check Loaded** button. All pinned URLs
were fetched (HTTP 200) before use. The check asks the page whether the
library's global (`SVG`, `d3`, `gsap`, `anime`, `Snap`) exists, and runs by
itself 2 s after Apply or Run Again. Typing a URL that is not a listed one
switches the popups to Other URL; custom URLs are not checked.

Differences from the design above:

- The library list is a constant in `ScriptElementEditor.m`, not a plist (a plist
  needs a Resources build phase and was not worth it for five entries).
- Applying a link removes the element's text, and applying inline code removes
  its link, so a script never has both.
- The attribute written is `xlink:href` when the document declares the `xlink`
  prefix, otherwise plain `href`, so the file stays well formed.
- Apply refuses to write when the document was replaced by Undo or Redo and the
  panel still holds the old element ("Select the script element again").

Checked in a Debug build on a scratch copy of `svgjs-demo.svg`: the panel
recognises SVG.js 3.2.4 and opens in Library link mode; Check Loaded reports
"Loaded: SVG is available to scripts."; choosing 3.2.0 and Apply changes the URL
and the animation keeps running; switching to Inline code and Apply removes the
link; Undo restores it. Not tested: a link that fails to load (the "Not loaded"
message), Other URL, D3, GSAP, Anime.js and Snap.svg beyond their URLs resolving.

## Phase 3 result (2026-12-18)

Inline code mode gained:

- **Syntax colour:** comments grey, strings red, keywords purple, numbers blue
  (system colours, so dark mode works). Done with temporary layout-manager
  attributes, so the stored code, its undo history and the saved file are
  untouched. One regular expression, first match at a position wins, so `//`
  inside a string stays a string.
- **Syntax check:** 0.6 s after typing, the code is compiled with
  `new Function(code)` in the page's JavaScript engine. Compiling never runs the
  code. The message shows the engine's error and the code's own line number
  (the engine counts 2 lines of wrapper, checked against `jsc`), or "Syntax looks
  fine." in grey. Uses the preview's web view, so no extra framework is linked.
- **Insert Snippet** popup: two plain-JavaScript snippets always, plus one per
  linked library (SVG.js, D3, GSAP, Anime.js, Snap.svg), offered only when the
  document links that library. `ELEMENT_ID` is replaced with the first id in the
  document.
- **Insert Element ID** popup: every element with an `id` and its tag, inserted
  at the caret as `SVG('#id')` when SVG.js is linked, otherwise
  `document.getElementById('id')`.
- **Id completion:** Esc (or F5) in the code view after typing the start of an id
  offers ids from the document through the text view's completion delegate.
- **Layout:** the controls now stack at the top (mode, buttons, two menus, status,
  syntax message) with the code view below, because the editor pane is short.

Differences from the design above:

- The id list is a menu, not a collapsible panel, and picking an id inserts text
  only; it does not select the element on the canvas.
- The two menus are plain popups whose first item is the title, not pull-down
  menus, so they can also be driven by accessibility tools.

Checked in a Debug build on a scratch copy of `svgjs-demo.svg`: colours show;
"Syntax looks fine." appears; a broken edit shows `SyntaxError: Unexpected
identifier 'and' (line 7)` in red; the snippet menu lists the two plain snippets
and the SVG.js one (not D3, which is not linked); the id menu lists the six ids;
choosing a snippet and an id inserts text and marks the code edited; library
mode still lays out correctly. Not tested: Esc completion, the D3/GSAP/Anime.js/
Snap.svg snippets, and dark mode colours.

## Phase 4 result (2026-12-18)

Library link mode gained an **Embed a copy in this file (works offline)**
checkbox, enabled for the listed libraries only, with the size shown beside it.

How it works:

1. With Embed ticked, Apply shows a confirmation: library, version, download size
   and host, and that the file becomes larger. Cancel changes nothing.
2. "Download and Embed" fetches the pinned jsDelivr URL, requires HTTP 200, and
   compares the SHA-256 with the value stored in the plug-in for that exact
   version. A mismatch, a failed download, or a non-UTF-8 file embeds nothing.
3. The library source is stored as CDATA in the script element, replacing its link
   (a script never has both), after a marker line:
   `/* macSVG embedded library: D3 7.9.0 | URL | sha256 HASH */`.
   Undo is registered first. Code containing `]]>` (D3 has one) is split into
   several adjacent CDATA sections, which read back as the same text.
4. When an element is selected, a script starting with that marker is shown as
   an embedded copy: library, version and Embed ticked, Inline code disabled, and
   the 280 KB of minified code kept out of the code view. Unticking Embed and
   Apply turns it back into a link.

The SHA-256 values are of the files jsDelivr served on 2026-12-18 (trust on first
use). npm versions on jsDelivr are immutable, so a later change would mean the
file was altered.

Also fixed: inline code containing `]]>` is now split into CDATA sections instead
of being stored as escaped text.

Checked in a Debug build on a scratch copy of `svgjs-demo.svg`: the confirmation
text; Cancel leaves the document unchanged; embedding SVG.js 3.2.4 removes the
link and the animation keeps running; embedding D3 7.9.0 (280 KB) replaces it;
after saving, the file is well-formed XML (281 KB, 5 CDATA sections) and the
embedded text parsed back has exactly the original size and SHA-256; reopening
the file shows the embedded D3 copy; unticking Embed and Apply restores an
`xlink:href` link. Not tested: a failed download, a fingerprint mismatch, a
selection change during a download, the other libraries' embeds, and opening a
file with several embedded libraries.

## Editor window result (2026-12-18)

Added after phase 4, at the user's request: **Open in JavaScript Editor Window** in the panel opens
the code in its own resizable window.

- The window's text view and the panel's share one `NSTextStorage` through a second
  layout manager, so the text is the same in both. The panel's small view is hidden
  while the window is open, and its font is restored when the window closes. Syntax
  colors are applied to every layout manager of the storage.
- Line numbers come from a small `NSRulerView` subclass (`ScriptLineNumberRulerView`).
- The window repeats Apply, Revert, Run Again and the two Insert menus, and mirrors the
  panel's status and syntax messages with KVO on the panel's text fields.
- Editor features: wrap lines, font size (remembered), go to line, caret position,
  matching bracket highlight, auto-indent, Tab and Shift-Tab, comment toggle, find bar.
- The window closes when the script becomes an embedded or linked library, or when
  its document closes.

Found and fixed while testing: a method named `setCodeFont:` shadowed the `codeFont`
property setter and recursed until the app crashed; text inserted by accessibility
arrived in the wrong font, so the code font is now applied to typing attributes and
re-applied after each change.

Checked in a Debug build: window opens with the title and line numbers; Apply from the
window updates the document and the messages; typing keeps the code font; bracket
highlight shows; closing returns the code to the panel. Not tested (the test tool can
only insert text, not send these keys to a background app): Return auto-indent,
Tab/Shift-Tab, ⌘/ ⌘[ ⌘], ⌘L and the Go to Line sheet, font size buttons, Wrap off,
the find bar, and undo inside the window.

## Run-time error result (2026-12-18)

The syntax check only parses. To show errors that happen when the script runs:

- `SVGWebKitController` implements `webView:didClearWindowObject:forFrame:`, which runs
  before the page's scripts, and installs a capturing `error` listener that collects
  `{message, line}` in `window.__macSVGScriptErrors`. A script element that fails to load
  is recorded as "Could not load <url>".
- The plug-in reads that array 1.5 s and 4 s after Apply, Run Again, embedding, or selecting
  a script (the second read catches a library that loads late), and shows the first error
  in red in the syntax message, or "The script ran without errors." Edited, unapplied code is
  skipped, since it has not run. The line number is not shown: inline script line numbers in
  the error event count lines of the whole document, not the script.

Checked in a Debug build on a copy of svgjs-demo.svg: the original script shows "Syntax looks
fine. The script ran without errors."; changing `rotate` to `rotat` and pressing Apply in the
editor window shows "Run-time error: TypeError: ball.rotat is not a function. (In
'ball.rotat(360)', 'ball.rotat' is undefined)". Not tested: a library that fails to load,
several errors, errors raised later by animation callbacks, the panel (not window) display.

## Debug in WebKit Inspector result (2026-12-18)

The editor window has a **Debug in WebKit Inspector** button. It finds the document's
`SVGWebKitController` through `windowControllers` and key-value coding (the plug-in has no
header for it) and reuses its existing commands: `showWebKitInspectorAction:` (only if the
Inspector is not already open) and `startDebuggingJavaScriptAction:` (only if the debugger is
not already on, since it toggles). Then it reloads the drawing so the applied script runs with
the debugger on, and shows a hint in the status line.

Checked in a Debug build: the button opens the Web Inspector window. With a script calling
`ball.rotat(360)` and All Exceptions switched on, Run Again paused in the debugger with
"Exception with thrown value: TypeError…" and a call stack, which also froze the app window
until resumed (normal for a paused debugger).

Follow-up fix (same day): the Inspector could not show the drawing itself ("An error occurred
trying to load the resource"), because it is loaded from memory with no address and the Inspector
does not display an SVG document as a page. Tried and rejected: a `//# sourceURL=` comment inside
the inline script (the Inspector ignores it for inline script in a document), and loading the
drawing from a temporary file (the Inspector still failed on the SVG main resource).

What works: while the button's flag `SVGWebKitController.debugNamesForScripts` is on,
`dataByNamingInlineScripts:` rewrites the copy of the XML sent to the web view (both
`reloadXML` and `reloadXMLWithoutAnimation`; never the saved document). Each inline script
(no href) becomes `(0, eval)(<code as a JSON string> + "\n//# sourceURL=macsvg-<id>.js");`. A
global eval keeps var and function declarations global, as in a plain script, and eval code with
a sourceURL is listed by the Inspector as its own file. Checked in a Debug build: Sources, By Path
lists `macsvg-animation-script.js` with its text and lines from 1; with `ball.rotat(360)` the
failing line is marked "Line 2:12 ball.rotat is not a function"; the animation still runs.

Limits: the file appears under By Path, not under By Type > Extra Scripts. The flag stays on for
the window controller until the document closes. A syntax error in the script now surfaces when
the eval runs, not when the page loads. Not verified: setting a breakpoint by clicking the gutter
(my click did not register in the test tool), pausing at a breakpoint, scripts with `]]>` or
non-ASCII text, scripts in XHTML documents.

## Right-click documentation lookup (2026-12-18)

`textView:menu:forEvent:atIndex:` (both the panel's and the editor window's text view use the
plug-in as delegate) puts a `Look Up "word"` submenu at the top of the context menu.

- The word is the selection if it is a single identifier, else the identifier around the clicked
  position. A right-click selects a whole run such as `ball.animate`, so the click position
  decides, not the selection.
- No per-method table. Each library has a search site (`svgjs.dev/docs/3.2`, `gsap.com/docs/v3`,
  `d3js.org`, `snapsvg.io/docs`) and the item opens a DuckDuckGo `site:` search for the word.
  Anime.js has no usable search (its site documents version 4, the editor inserts 3.2.2), so its
  item opens the 3.2.2 documentation page on GitHub. MDN uses its own search URL.
- Libraries used by the drawing are listed first, marked "(used here)": regular expressions over
  every script's text and `href` in the document plus the code being edited (`SVG(`, `gsap.`,
  `d3.`, `anime(`, `Snap(`, and file names in addresses).
- SVG element/attribute entries use `elementsDictionary` (the DTD data the plug-in is given) to
  tell if the word is an element name or an attribute of any element, and link the MDN
  `Web/SVG/Element/<name>` or `Web/SVG/Attribute/<name>` page.

Checked in a Debug build by right-clicking `animate` in the panel and `rotate` in the editor
window: the submenu opens with SVG.js first and marked, and the SVG entry matches (element for
animate, attribute for rotate). The generated MDN and search addresses return 200. Link clicks were
not exercised, to avoid opening browser tabs.

Possible follow-ups: exact-page links for the most used methods (a short table with the search as
fallback); a Look Up command on the keyboard; the same menu in the Edit XML Text editor.
