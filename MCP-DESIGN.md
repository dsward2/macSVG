# Design: an MCP server in macSVG (draft, 2026-12-07)

Status: phases 1 and 2 merged (PR #44); phase 3 (editing) merged (PR #45); phase 4 merged; phase 5 desktop chat helper built 2026-12-10, in-app prompt box not started. See the phase results at the end.

## Goal

Let an AI app (Claude first, any MCP client later) read the open SVG document,
change it, and look at the result, while the user keeps full control in macSVG.

Out of scope for the first version: a prompt box inside macSVG, calling model or
image-generator APIs, opening or saving files, and access from other computers.

## Shape

    Claude Code ──HTTP──▶ 127.0.0.1:<port>/mcp ──▶ macSVG ──▶ open document
    Claude desktop chat ──stdio──▶ helper ──HTTP──▶ (same)      [later phase]

The server lives inside macSVG, built on the GCDWebServer already in the
project. It is a second server instance, separate from the web preview:

| | Web preview (existing) | MCP (new) |
|---|---|---|
| Port | 8080 default | 8765 default (proposed) |
| Binding | this Mac, or LAN if allowed | this Mac only, no option |
| Default | off | off |

macSVG's entitlements already include `network.server`, so the App Sandbox
should not need a change.

## Protocol

Streamable HTTP with plain `application/json` replies (the spec allows this
instead of SSE). Tools only: no resources, prompts, sampling or subscriptions.

Two protocol generations should be answered:

- **2026-07-28:** no handshake. Implement `server/discover`, `tools/list`,
  `tools/call`. Check that `MCP-Protocol-Version`, `Mcp-Method` and (for tool
  calls) `Mcp-Name` match the body (else 400, error -32020). Results carry
  `resultType`; list and discover results also need `ttlMs` and `cacheScope`.
- **2025-11-25 and older:** `initialize`, `notifications/initialized` (202),
  `tools/list`, `tools/call`. No session ID. GET and DELETE return 405.
  The older revisions' pages were not read for this draft; confirm before coding.

Claude Code's documentation says it supports both generations.

Write the JSON-RPC layer in Objective-C with `NSJSONSerialization`. The official
SDKs would mean adding a Swift or other runtime for three or four methods. The
cost is that spec changes are ours to follow.

## Tools

Elements are addressed by short handles (`e1`, `e2`) that the server maps to
`macsvgid`s, which are unique and survive undo (the raw strings are too long to
repeat in results). Handles last until macSVG quits.
Every call takes a `document` handle from `list_documents`, so switching windows
cannot redirect an edit to another file.

| Tool | Does | Changes document |
|---|---|---|
| `list_documents` | open documents, frontmost first, canvas size | no |
| `get_outline` | element tree: tag, id, macsvgid, key attributes | no |
| `get_elements` | SVG source of chosen elements, or all | no |
| `get_selection` | what the user has selected | no |
| `render_preview` | PNG of the document or one element | no |
| `add_elements` | insert an SVG fragment under a parent, at a position | yes |
| `set_attributes` | set or remove attributes, set text content | yes |
| `replace_element` | swap an element for new SVG | yes |
| `delete_elements` | remove elements | yes |

`render_preview` matters most for quality: it lets the model see its drawing and
correct it.

Keep results small. Claude Code limits MCP output (25,000 tokens by default), so
`get_outline` and `get_elements` should shorten long path data and always omit
embedded base64 images, and say that they did.

## Fitting into macSVG

New folder `macSVG/MCP Server Classes/`:

- `MCPServerController`: server, authentication, JSON-RPC
- `MCPDocumentTools`: the tools, all on the main thread
- `MCPSVGSanitizer`: checks incoming SVG
- `MCPSnapshotRenderer`: PNG previews

Existing code to use:

- **Undo:** `pushUndoRedoDocumentChanges` snapshots the whole document. Call it
  once before each editing tool, giving one Undo step per call.
- **IDs:** `assignNewMacsvgidsForNode:` is recursive.
  `assignElementIDIfUnassigned:` is not, so walk the fragment.
- **Refresh:** `reloadAllViews`, then restore the outline's expansion and
  selection.
- **Selection:** `SelectedElementsManager`.

Code **not** to reuse as it stands: `insertElementToXmlDocument:item:childIndex:`
inserts only the first element of a fragment, and places it according to the
current selection (`validParentForNewElement:`), not a requested parent. MCP needs
its own insertion that:

1. parses the whole fragment (reject it entirely on a parse error);
2. renames `id`s that collide, rewriting `url(#…)` and `href="#…"` references;
3. checks that each element is allowed under the parent (`SVGDTDData`).

**Preview rendering:** an offscreen `WKWebView` loaded with the filtered document
(`filteredSvgXmlDocumentStringWithOptions:`), with JavaScript off and remote
loads blocked, then `takeSnapshotWithConfiguration:`. This avoids selection
handles and does not disturb the editing view. It is asynchronous, so use
GCDWebServer's `asyncProcessBlock` handler. **Untested; prototype first.** It may
render differently from the editor's legacy WebView.

**Threading:** HTTP requests arrive on background threads. Do all document reads
and writes on the main thread. Refuse edits with a clear message while the user
is mid-drag, in a plug-in tool mode, or in a modal dialog.

## Security

A local port that edits documents can be reached by other programs on the Mac
and, if careless, by web pages in a browser.

- Bind to loopback only.
- Require `Authorization: Bearer <token>`; random token, made on first enable,
  with a button to regenerate it.
- Reject any request carrying an `Origin` header (the intended clients are not
  browsers), and any `Host` other than `localhost` or `127.0.0.1`.
- Limit request size (for example 2 MB).
- **Scripts need the user's approval each time** (`propose_script`, see "Proposed scripts"
  at the end). Every other tool refuses them.
- **Sanitize incoming SVG.** The model may be steered by text it has read, and
  the canvas is a web view. Reject `script`, `foreignObject`, `on*` attributes,
  `javascript:` URLs, and any `href` or `url()` that points outside the document
  (allow `data:image/png` and `jpeg`). Check `style` text and attribute changes
  the same way, including animation elements that set `href`.
- Existing document content is returned to the model as is. Anything in it,
  including hidden text, is sent to the AI service.

## Settings

Preferences, below the web server:

- [ ] Allow AI apps to view and edit documents (MCP)
- Port: 8765
- **Copy setup command** button, which copies for example:

      claude mcp add --transport http macsvg http://127.0.0.1:8765/mcp \
        --header "Authorization: Bearer <token>"

Also show a small indicator in the document window while the server is on.

## Other generators

macSVG needs no code for them. The AI app connects to a generator's MCP server
and to macSVG, and passes SVG from one to the other through `add_elements`.
Their output goes through the same sanitizer and size limit; a large traced
image could exceed it.

## Claude desktop chat

Its local-server documentation shows only programs it launches itself (stdio).
Whether it can use a localhost URL directly was not established. If it cannot,
add a small command-line helper in the app bundle that forwards stdio to the
HTTP server, with the token copied into `claude_desktop_config.json`. Signing and
sandbox behaviour of such a helper need checking.

## Phases

1. **Spike:** server skeleton with token checks and `list_documents`; the
   offscreen preview. Connect Claude Code. Decide whether the preview is faithful.
2. **Read-only:** the five non-changing tools. Useful on its own.
3. **Editing:** the four changing tools, sanitizer, insertion, undo.
4. **Settings and polish.**
5. **Optional:** desktop chat helper; in-app prompt box.

## Testing

- Scripted `curl` calls for both protocol generations and each rejection case.
- Sanitizer tests with hostile SVG.
- Undo and redo after each editing tool, including with a selection active.
- End to end from Claude Code: "draw an outline of a man with cubic splines,
  black stroke, green fill", then ask it to correct what it sees.

## Questions for you

1. Claude Code first, or is the desktop chat app what you would actually use?
2. Should edits apply immediately (with Undo), or wait for your approval in
   macSVG? Proposed: apply immediately; the AI app has its own permission prompts.
3. Is 8765 acceptable as the default port?
4. Should the AI be able to create a new untitled document? Proposed: yes, later.

## Sources

- https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http
- https://modelcontextprotocol.io/specification/2026-07-28/changelog
- https://code.claude.com/docs/en/mcp
- https://modelcontextprotocol.io/docs/develop/connect-local-servers

## Phase 1 results (2026-12-07)

Built in `macSVG/MCP Server Classes/`: `list_documents` and `render_preview`,
enabled by the hidden `MCPServerEnabled` default (port `MCPServerPort`, default
8765; token generated into `MCPServerToken`). No settings UI yet.

Tested with a sandboxed test copy:

- Both protocol generations and the refusal cases (token, Origin, Host, path,
  method, size) behaved as designed, using scripted requests.
- The offscreen preview matched the editor for gradients, marker, filter, clip
  path, dashes, opacity, text and textPath. Not tried: web fonts, animation,
  foreignObject, large documents.
- A preview made no requests for a remote image or from a script. Linked
  external images therefore do not appear in previews.
- The editor itself ran that script and fetched that image when the file was
  opened. The sanitizer is required before any editing tool.
- Claude Code 2.1.251 connected to the server. A model calling the tools was not
  tested: the command-line client was not signed in.
- The renderer loads the SVG as an image, so no content-blocking rules are needed.

## Phase 2 results (2026-12-07)

Added `get_outline`, `get_elements`, `get_selection`, and an `element` option to
`render_preview` (shows that element in place by hiding the rest; definitions
stay available). Outlines page with `skip` (500 lines a call); source is cut at
45,000 characters; embedded data is always omitted; values over 300 characters
are shortened unless `full_values` is set.

Tested with a sandboxed test copy and scripted requests: a 901-element document
listed completely in two pages; selection made on the canvas and in the element
list was reported correctly; no document was marked as changed by any call.
Not tried: documents with scripts that alter the DOM, the path or polyline
editing modes' selection, or a model calling the tools.

## Settings added early (2026-12-07)

`defaults write` failed for the real app's sandbox container from the Terminal,
so the on/off checkbox, port field and "Copy Setup Command" button were added to
Preferences. Still to do from the Settings section: regenerating the token and an
indicator in the document window.

## Phase 3 results (2026-12-07)

Added `add_elements`, `set_attributes`, `replace_element` and `delete_elements`,
with `MCPSVGSanitizer` and `MCPDocumentEditor`. Changes from the design above:

- Editing has its own setting, "Allow AI apps to change documents"
  (`MCPServerAllowEditing`, default off), so allowing viewing never allows changes.
- The sanitizer is an allow list of SVG element names. The `SVGDTDData` check of
  what each parent may contain was not done.
- Style sheets are checked with comments left in: removing them first would let a
  quoted "/*" hide a remote `url()`.
- Each call opens and closes its own undo group. Without that, requests (which are
  not events) shared one group and a single Undo took back several calls.

Tested with a sandboxed test copy: scripted hostile and invalid requests were all
refused with the document unchanged; id collisions were renamed with references
followed; a document without the xlink namespace saved as well-formed XML;
selection survived an edit; undo and redo stepped one call at a time, also mixed
with a manual delete; edits were refused while the settings window was open.
Undo was driven through a debugger because the menu item is disabled while the
app is in the background.

Not tried at that point: a model calling the editing tools, editing during a
drag or plug-in tool, animations, large documents.

2026-12-10: the editing tools were used from Claude Code to draw, correct and
animate figures. Drag, plug-in tool and large documents are still untried.

Known limits:

- The Element Info panel keeps old values until the element is selected again.
- Ids inside `begin="name.end"` timing values and CSS selectors are not renamed
  with a colliding id.
- Existing unsafe content in an opened file is left as it is; the filter only
  checks what the AI app sends.

## Phase 4 results (2026-12-10)

- "Reset Token…" in Settings, confirmed with a sheet; the server restarts with the
  new token.
- Document windows show "AI access: can edit", "view only" or "not running" in
  the title bar while the setting is on; clicking it opens Settings.
- The Element Info panel refreshes after the page reloads.
- A renamed id is now followed in `begin`/`end` timing values and in style sheet
  selectors; colours that look like the id are left alone.

Tested with a sandboxed test copy: the three indicator states and none when off,
old token refused after a reset, the id cases above, and the hostile requests
again. Not tried: the indicator in full screen.

Of the earlier known limits, one remains: existing unsafe content in an opened
file is left as it is.

## Phase 5 results (2026-12-10): desktop chat helper

- No separate program: `macSVG --mcp-stdio` runs the bridge (`MCPStdioBridge`)
  with no window or Dock icon, so there is no new target or signing step.
- "Copy Desktop Setup" in Settings copies the `claude_desktop_config.json` entry,
  with the token and port in `env`. A reset token means copying it again.
- The bridge forwards to the HTTP server and keeps its checks. When macSVG is not
  reachable it answers `initialize` and `tools/list` itself, and tool calls say why
  they failed, so the AI app can start before macSVG does.

Tested with an ad-hoc signed test copy and scripted input: app closed, app open,
wrong token, both protocol generations, an unknown method and an unreadable line.
Not tried: the Claude desktop app itself.

"Show Token…" in Settings (2026-12-22) is for AI apps with no button of their own, or that
ask the user for the token. Its sheet shows the token, command and arguments, with Copy Token
and Copy Setup (the same JSON as the Claude desktop setup). An app that cannot store
environment values can run `/usr/bin/env MACSVG_MCP_TOKEN=<token> <command> --mcp-stdio`.
Not tried with Grok.

The in-app prompt box is not started. It needs a choice of AI service and a place
to keep an API key, and calling model APIs was out of scope for the first version.

## One-click setup (2026-12-10)

"Set Up Claude Code…" and "Set Up Claude Desktop…" in Settings add the `macsvg`
entry to `~/.claude.json` or `claude_desktop_config.json` (`MCPClientSetup`,
using `NSJSONSerialization`). The sandbox requires the user to choose the file or
folder once in an Open panel. Other settings are kept, the old file is backed up,
and a file that is not valid JSON is left alone. "Copy Instead" keeps the manual
route. Claude Desktop must be quit first.

"Set Up VS Code…" does the same for `~/Library/Application Support/Code/User/mcp.json`,
which uses the key `servers` and an entry with `"type": "stdio"` that starts the
`--mcp-stdio` helper. A file with comments is left alone, with "Copy Instead" as
the way through.

"Set Up Codex…" writes `~/.codex/config.toml`, which Codex and the ChatGPT desktop
app share. There is no TOML parser: macSVG removes any `[mcp_servers.macsvg]`
tables and appends a new one, and leaves the file alone if it ends inside a string
or bracket, or defines `macsvg` or `mcp_servers` another way. Not tried with Codex.

"Set Up Grok…" does the same for `~/.grok/config.toml`, for Grok Build (the
Terminal agent; the Grok chat apps cannot reach a local server). Grok Build also
reads `~/.claude.json`, so a Claude Code setup reaches it too. Not tried with Grok.

"Set Up Antigravity…" adds the Claude Desktop form of the entry to
`~/.gemini/config/mcp_config.json`. The person chooses `.gemini`, and macSVG makes
`config` if it is missing. Not tried with Antigravity.

Tested: the merge rules with a standalone harness, and the write from inside the
sandbox on a file opened in a test copy. Not tried: a complete run through the
Open panel.

## Upgrade stage 1 (2026-12-12): instructions, prompts, timed previews

- The server's instructions are in the `MCPServerInstructions` default, editable in
  Settings, with "Restore Default". Blank or unchanged text is not saved, so a later
  default is picked up. The default stays under 2,000 characters because some
  clients cut off longer ones. Like the rest of the window, changes apply with OK.
- `prompts` capability with `prompts/list` and `prompts/get` (`MCPPrompts`):
  `animate-scene`, `draw-incrementally`, `explain-document`. The stdio bridge
  answers both while macSVG is closed. For 2026-07-28, `prompts/get` needs a
  matching `Mcp-Name` header.
- `render_preview` takes `time`, or `times` (up to six, 512 pixels by default).
  The clock of an SVG shown in `<img>` cannot be set, so these previews put the SVG
  inline in an XHTML page and pause and seek its SMIL and CSS animations. The
  document's JavaScript stays off and the same Content-Security-Policy blocks
  loading. Previews without a time are drawn as before.

Tested with a sandboxed test copy (its own bundle id, port 8799) and scripted
requests in both protocol generations: capabilities, instructions, both prompt
methods, an unknown prompt, `tools/list`; timed previews of SMIL `animate` and
`set` and of a CSS animation; bad `time` and `times` values; a document with
scripts, `onload`, remote images, `@import` and an iframe made no request and ran
nothing while being previewed; the bridge with macSVG open and closed; typing new
instructions in Settings, then Restore Default. `"time": true` is accepted as 1.

Not tried: the prompts in Claude desktop or Claude Code, Settings in dark mode or
on a small screen.

## Upgrade stage 2 (2026-12-12): animation, new and save

| Tool | Does | Changes a file | Needs "change documents" |
|---|---|---|---|
| `set_animation_state` | playing, paused or off in the document window | no | no |
| `new_document` | a new untitled SVG, as File > New | no | yes |
| `save_document` | asks the user to save | only if the user agrees | yes |

- "Claude's view" (`MCPPreviewPanel`): an optional floating panel, off by default (Settings,
  "Show what AI apps preview in a floating window", default `MCPShowPreviewPanel`). After each
  `render_preview` it shows copies of the PNGs the AI app received, with the document name, the
  time into the animation and the pixel size, and a strip of the last 18 pictures to click
  through. The pictures still come from the offscreen renderer, so the panel never touches the
  document windows or their animation state. It does not take focus.
- `set_animation_state` drives the Animate checkbox and the play/pause button, so
  the window shows the same state. It changes only the view, so viewing access is
  enough. `list_documents` reports `animation` and `has_file`.
- `new_document` takes optional `width` and `height`; without them it uses the New
  dialog's values. The optional `animation_library` (`none`, `SVG.js`, `GSAP`, `D3`,
  `Anime.js`, `Snap.svg`) does what the New dialog's Animation library menu does: it
  links the library from the CDN and adds a script that animates the sample text. The default instructions tell the AI app to read the size of the
  document that is already open (`list_documents` reports `width` and `height`) and pass
  it, so that a new drawing, for example the next scene of an animation, matches it. The sample text of the Untitled prototype is left in, as with
  File > New. It replies after the window's web view has loaded.
- `save_document` never writes by itself. A document with a file gets a
  confirmation sheet; a new one gets the standard Save panel, which is also how the
  sandbox grants access to the new file. It returns at once, so that a slow answer
  cannot time out the client; `list_documents` shows the outcome. Documents opened
  over a network connection are refused. While the sheet is open, editing tools are
  refused. Elicitation (stage 4) could later ask in the AI app instead.

Tested with a sandboxed test copy: each animation state and a bad one, with the
checkbox, button and clock checked on screen; `new_document` with and without a
size and with a bad one; save declined (file unchanged), accepted (written, well
formed) and with nothing to save; the Save panel for an untitled document,
cancelled; both write tools refused with editing off; the tool list and
annotations from the bridge with macSVG closed.

Not tried: completing the Save panel, XHTML documents, a model calling the tools.

## Upgrade stage 3 (2026-12-12): resources

`resources` capability, without subscriptions or change notifications.

- `resources/list` gives one resource for each open document,
  `macsvg://document/<handle>`; `resources/read` gives its source with the same
  omissions and 45,000 character limit as `get_elements`.
  `resources/templates/list` is empty.
- Unknown resource: error -32002 up to 2025-11-25, -32602 for 2026-07-28, which also
  requires `Mcp-Name` to repeat the URI. 2026-07-28 results carry `ttlMs: 0` and
  `cacheScope: private`.
- Document handles are now shared across server restarts, so that a URI or handle
  does not come to mean another document after OK in Settings. Element handles
  still start again.
- With macSVG closed the stdio bridge lists no resources.

Tested with a sandboxed test copy and scripted requests in both protocol
generations: capabilities, list, templates, read (long path data shortened, image
data omitted, no `macsvgid`), unknown and missing URI, wrong `Mcp-Name`, no token,
the bridge with macSVG open and closed.

Not tried: @-mentions in Claude Code or attachment in Claude desktop, XHTML
documents, a source over the limit.

## Upgrade stage 4 (2026-12-12): push channel, design only

Nothing was built. Recommendation: defer; the gain is small and client support
is only partly documented.

### What the specifications require

| | 2025-11-25 and older | 2026-07-28 |
|---|---|---|
| Server notifications | `GET /mcp` kept open as an SSE stream (sessions optional) | `POST subscriptions/listen`, whose reply is a long-lived SSE stream; GET stays 405 |
| Elicitation | `elicitation/create` on an SSE reply to the `tools/call`; the answer arrives as another POST | the call returns `resultType: "input_required"`; the client calls again with `inputResponses` and `requestState`; no stream needed |

In 2026-07-28 the client says what it can do in `_meta` on every request. A
server that needs elicitation and is not offered it answers -32021.

### What it would give macSVG

- `notifications/resources/list_changed`: the AI app's list of open documents
  stays current when documents open or close. The only real gain, and small:
  `list_documents` already answers this.
- `notifications/tools/list_changed`: nothing to report, as the tool list is fixed.
- Elicitation before `save_document` writes: not wanted as a replacement for the
  sheet in macSVG. The sheet works with every client and cannot be answered by the
  AI app or its hooks.

### Client support (documentation only, read 2026-12-12)

- Claude Code documents `list_changed`, elicitation, prompts and resource
  @-mentions, and says it keeps a stream open to 2026-07-28 servers.
- Claude desktop: nothing found about `list_changed`, elicitation, prompts or
  resources for local servers.

### If it is built later

1. `subscriptions/listen` and `GET /mcp` using `GCDWebServerStreamedResponse`, with
   the existing token, Origin and Host checks, a small limit on open streams, and
   keep-alive comments so that closed connections are noticed.
2. Observe documents opening and closing; send
   `notifications/resources/list_changed`; declare `resources.listChanged`.
3. The stdio bridge handles one request at a time. It would need to read standard
   input and the stream at once and serialize what it writes. This is most of the
   work and the risk, and Claude desktop, which uses the bridge, has not been shown
   to use the notifications.

First check, with a logging server, whether Claude Code and Claude desktop ever
open these streams.

## Proposed scripts (2026-12-22)

The sanitizer refuses `script`, so the user had to paste scripted animations by hand.
Two tools now cover this; `add_elements`, `replace_element` and `set_attributes` still
refuse scripts.

- `propose_script` (`document`, `code`, optional `element`, `library`, `summary`) shows the
  code in a sheet (`MCPScriptReview`) and returns at once. The user chooses **Decline**,
  **Insert with JavaScript Off** or **Insert and Run**. Exactly the code shown is inserted,
  as one Undo step. No button answers to Return, so typing cannot approve a script.
- `get_script_status` reports the answer, whether JavaScript is on in that window, and up to
  ten run-time errors (`window.__macSVGScriptErrors`), so the AI app can correct its code.
- Setting: "Allow AI apps to propose scripts, which you approve" (`MCPServerAllowScripts`),
  off by default. It also needs "Allow AI apps to change documents".
- Refused before the user sees anything: syntax errors (`JSCheckScriptSyntax`, which never
  runs the code), more than 100,000 characters, and invisible or text-reordering characters,
  which could make the code on screen differ from the code that runs.
- The sheet shows line numbers, changed lines when it replaces a script, the library link to
  be added, the AI app's own description (marked as such), and warnings from a simple text
  search (network, `eval`, endless loops). The search is a reading aid, not protection.
- When JavaScript is off in the window, the sheet says how many other scripts Insert and Run
  will also start. Linked or embedded copies of the known libraries, blocks of data, empty
  scripts and the script being replaced are not counted.
- For a document with a file and unsaved changes, the sheet offers to save first.
- A library link is one of `starterLibraries`, with its pinned version.

Not covered:

- An endless loop can freeze the app: the legacy WebView runs scripts in macSVG's process.
- "JavaScript Off" is a setting of the window, not of the file. The script runs when the file
  is opened again, exported or shown in a browser.
- `render_preview` runs scripts only with `run_scripts`; see "Previews with scripts".

Tested with a sandboxed test copy: each refusal; decline; insert and run with GSAP (code
containing `]]>`) and with SVG.js in a file without the `xlink` prefix; changing a script; a
run-time error reported back; JavaScript off; save first (file written without the script);
undo (through the debugger); the setting switched on in the Settings window. Not tested: the
Escape key, and use from a real AI app.

## Network limits for scripts from AI apps (2026-12-22)

A document that contains a script from an AI app can load only the addresses the document
itself links to and those the user approved with the script (`ScriptNetworkPolicy`). Other
documents work as before.

- **Which documents:** an approved script gets `data-macsvg-source="ai"`, and its code's
  SHA-256 goes into macSVG's settings (`MCPApprovedScripts`). Either one is enough to limit
  the document. macSVG cannot tell which script made a request, so the whole document is
  limited, including scripts the user wrote.
- **Permissions** are kept only in the settings, with the code's hash, so a file cannot bring
  its own, and any change to the code ends them, also one made by hand. They last when the
  document is closed. `propose_script` takes up to five in `network`, and the review sheet
  shows them.
- **Addresses:** https only, full host name, no port, query or wildcard. One that ends in `/`
  includes everything below it; any other is that address with any query. Paths with encoded
  dots, slashes or percent signs are refused, because a server may read them differently.
- **Requests:** only GET. An approved address cannot redirect to another. A link in the
  document can, since the script does not control it. Google Fonts style sheets may load
  their font files.
- **Two layers are needed.** `willSendRequest` sees every ordinary load, but not WebSocket or
  WebRTC, so those are removed from each frame before its scripts run, with Worker and
  SharedWorker, whose own WebSocket is out of reach.
- **Where:** the canvas, and the hidden web views of the video and image exports.
- **Blocked requests** appear with the run-time errors in the Script Element Editor, and in
  `get_script_status`.

Limits: nothing applies in a web browser; an approved site can receive data in the address of
a request; scripts inserted before this change
are not marked.

**DNS prefetch.** `<link rel="dns-prefetch">` makes WebKit look up a host name without asking
`willSendRequest`, and a script can put data in the name. `setDNSPrefetchingEnabled:` does
nothing. `DNSPrefetchBlocker.c` replaces `nw_endpoint_create_host`, which WebCore's
`DNSResolveQueue` calls with port "0", and gives it a numeric address, so that no lookup is
made. This applies to every document, because macSVG has no use for prefetching. dyld applies
such a replacement only from a library loaded at launch, so the file is a target of its own,
`libMacSVGDNSPrefetchBlocker.dylib`. If a new macOS makes WebKit use another function, the
block stops working without an error: repeat the lookup test after a major macOS update. It
must log `dnssd_getaddrinfo_set_hostname`; `getaddrinfo` is only a check for numeric addresses.

**Approved Scripts…** in Settings (`ApprovedScriptsList`) lists the scripts that may use the
network, with the drawing's name when approved, the AI app's description, the addresses and
the date. **Withdraw** removes the addresses at once, also for open pages, whether or not
Settings is then closed with OK. The code's hash stays in the settings, so that a document
without the attribute does not become unlimited. Scripts approved without addresses are not
listed, because there is nothing to withdraw.

Tested with a local server that recorded what arrived: 33 kinds of request, 11 ways round the
removed features, 74 address checks, both exports, the review sheet with a forecast from
api.weather.gov, a changed script, and reopening the file.

## Previews with scripts (2026-12-22)

`render_preview` with `run_scripts` plays the document in a hidden legacy WebView
(`MCPScriptedPreview`) and takes pictures in real time, up to 20 seconds after loading. The
normal preview is unchanged: its own process, no scripts, no network.

- It is refused while JavaScript is off in the document's window. One plays at a time.
- `previewPolicyForXMLDocument:` always limits the network, even for a document whose scripts
  are not from an AI app, because the AI app and not the user starts it. Approved addresses
  and the document's own links load, so each preview repeats those requests.
- The result has the times at which the pictures were really taken, run-time errors, and
  blocked requests.
- WebKit stops `requestAnimationFrame`, SMIL and CSS animations in a page that is not on
  screen, also in a window ordered in beyond the edge of the screen. A script added before the
  page's own replaces `requestAnimationFrame`, starts SMIL unless a script paused it, and moves
  CSS animations on, all from one timer. `document.hidden` reads false.

Limits: an endless loop freezes macSVG, as on the canvas; no mouse or keyboard input; sound
is not muted.

Tested: timer, `requestAnimationFrame`, SMIL, CSS and `element.animate` stay together at 1, 2
and 4 seconds; GSAP; a script that pauses SMIL and one that sets its time; one element; a
run-time error; approved, withdrawn and unlimited scripts; JavaScript off; two at once.

## The clock of video and image exports (2026-12-22)

The exports set the SMIL time for each frame, but `requestAnimationFrame` and CSS animations
stayed at their start, and script timers followed real time. `HiddenPageClock` now gives the
hidden page of an export a time that stands still until the export moves it to the next frame.
A script added before the page's own replaces `Date`, `performance.now`, timers,
`requestAnimationFrame` and the SMIL time functions of the root element, and moves CSS
animations. `requestAnimationFrame` is called 60 times for each second of the export, whatever
its frame rate. Downloads take real time, within the two seconds before the first frame.

- A single picture of time zero lets script timers go on for two seconds, as before, so that a
  drawing made by scripts is not empty.
- A script that waits in a loop on the clock would never end, so after 100,000 readings in one
  step real time is added.
- Pages inside `foreignObject` frames do not get the clock.

`MCPScriptedPreview` has a simpler script that follows real time, because a preview must give
downloads their time.

Tested by measuring positions in MP4, GIF and PNG files: timers, `requestAnimationFrame`, SMIL,
CSS, `element.animate`, GSAP, dates, `await`, SMIL paused by a script. Three SMIL files of the
SVG test suite give the same pixels as before.

## Utilities (2026-12-23)

- `list_utilities` gives the name, description and parameters of the JavaScript utilities, built-in ones and the
  user's own. A file that cannot be read as a utility, or a second one with the same name, is left out.
- `run_utility` (`document`, `utility`, optional `parameters`, `elements`) runs one without a sheet, as one Undo
  step. It needs "Allow AI apps to change documents". An AI app cannot add or change the code of a utility here.
- Parameters are checked against the utility's definition: unknown names, types, choices, `min` and `max`.
- The utility works on a copy, as always. For an AI app the hidden page is also limited by `ScriptNetworkPolicy`
  (only addresses the drawing links to; no web sockets, WebRTC or workers), and attribute values must pass
  `MCPSVGSanitizer`, as new elements already did. One refused value refuses the whole run.
- Nothing is applied if the document was changed or closed, or became busy, while the utility ran.
- The hidden page has its own `WebPreferences`. It used the standard ones, shared with the document windows, so
  a reload could turn JavaScript off under a running utility, and running one could turn it on in the windows.

Tested by calling the tools in a test copy, not through a connected AI app.

## Preview and sliders in the settings sheet of a utility (2026-12-23)

Two options in a utility's definition, both optional; `run` stays the same. AI apps do not see them.

- `preview: true` shows the drawing with the changes beside the settings (`JSUtilityRunner`). The utility runs in
  the hidden page, as Run does, and its changes go into a copy held by a `MacSVGDocument` that has no window. Run
  and the preview share `stepsFromResult` and `performSteps`, so they cannot differ. Run starts again with a new
  copy of the document.
- `slider: [from, to]` or `[from, to, step]` in a number parameter puts a slider beside the field. It does not
  limit what can be typed; `min` and `max` are still what AI apps are held to.
- The preview has no scripts or event handlers, does not take clicks, and shows animations paused at the time that
  the document window shows. Messages and errors of the utility appear below it.
- A switch below it shows the whole drawing, or only the elements that the utility adds or changes, on light gray.
  The choice is kept in the settings (`JSUtilityPreviewChangesOnly`).
- The preview uses one hidden page for all its runs, and undoes what a utility changed in it after each run. Run gets
  a new page.
- It follows a slider while it moves, with a pause of twice the time the last picture took (0.04 to 1 second).

Limit: a utility runs in macSVG's process, so one that never ends freezes the app, in the preview as with Run.
Therefore the preview is an option and not shown for every utility.

## Combine Shapes and the shared path helpers (2026-12-23)

- `macsvg.combinePaths(operation, shapes)` unites, subtracts, intersects or excludes filled areas. The work is done by
  Core Graphics (`CGPathCreateCopyByUnioningPath` and the like, macOS 13), which keeps curves. `JSUtilityRunner` puts one
  function for it, `__macsvgCombinePaths`, into the hidden page. It takes and returns numbers only.
- Core Graphics is less exact with small coordinates (about 0.04 percent of the area), so the shapes are enlarged to
  100,000 units first. Each shape is normalized with its own fill rule before it is combined.
- Tried with 48,000 operations on random shapes at three sizes, compared point by point: none was wrong.
- `parsePath`, `transformPath`, `shapePathData` and `referencedIds` moved from Merge Paths and Convert Shapes to Paths
  into the helpers. Both give the same result as before.
- A `transform` on a nested `svg` element has no effect in the web view, so Scale Document changes its position and size.
