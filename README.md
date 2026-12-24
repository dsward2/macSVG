# macSVG 1.9

<img src="https://cdn.rawgit.com/dsward2/macSVG/7cf2b09884673e1bb65a0a9ab5df184741bb7c65/README_images/macsvg-logo-animation.svg?sanitize=true" width="660" height="105">

**December 23, 2026 – [macSVG 1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0) adds five JavaScript utilities (Combine Shapes, Duplicate Around Circle, Scale Document, Clean Up Attributes and Merge Paths), shows live previews with sliders, and lets AI apps run the utilities.**

**December 23, 2026 – [macSVG 1.8](https://github.com/dsward2/macSVG/releases/tag/v1.8.0) edits filters already in a drawing with the Filter Generator, including their animations, embeds animation libraries in new documents so they work offline, and improves Look Up and script debugging.**

**December 22, 2026 – [macSVG 1.7.1](https://github.com/dsward2/macSVG/releases/tag/v1.7.1) adds a "Show Token…" button for connecting any AI app that supports MCP, and lets AI apps connect as soon as macSVG opens.**

**December 22, 2026 – [macSVG 1.7](https://github.com/dsward2/macSVG/releases/tag/v1.7.0) lets AI apps propose scripts that you review and approve, with limited network access, animates colors and adds a scrub slider in the Filter Generator, and fixes CSS and JavaScript animation in image, GIF and video exports.**

**December 21, 2026 – [macSVG 1.6](https://github.com/dsward2/macSVG/releases/tag/v1.6.0) adds a SMIL Animation Helper, animated SVG filters, timeline controls and typed times in the previews, and loop playback in the timeline.**

**December 20, 2026 – [macSVG 1.5.1](https://github.com/dsward2/macSVG/releases/tag/v1.5.1) adds drag-and-drop reordering of effects in the Filter Generator.**

**December 20, 2026 – [macSVG 1.5](https://github.com/dsward2/macSVG/releases/tag/v1.5.0) adds a Utilities menu with JavaScript utilities, a Polygon Generator, a Filter Generator for SVG filters, and animation timeline tools: frame stepping, pause and play for JavaScript animation, breakpoints and zoom.**

**December 19, 2026 – [macSVG 1.4](https://github.com/dsward2/macSVG/releases/tag/v1.4.0) adds a Script Element Editor and support for JavaScript animation libraries (SVG.js, GSAP, D3, Anime.js and Snap.svg), a roulette wheel example, and a Help > macSVG User Guide command.**

**December 16, 2026 – [macSVG 1.3.1](https://github.com/dsward2/macSVG/releases/tag/v1.3.1) fixes Generate Core Graphics Code, keeps spaces in text when opening files, improves the order of transform operations, and fixes the share button.**

**December 16, 2026  – The new release of macSVG 1.3 adds support for A.I. agents such as Claude Code, OpenAI Codex, Google Antigravity, Grok Build, Microsoft VSCode, and other agents that conform to Model Context Protocol (MCP).  Many UI enhancements and bug fixes are also included.**

<hr>

**macSVG is a MIT-licensed open-source macOS app for designing HTML5 SVG 1.1 (Scalable Vector Graphics) art and animation.**

![macSVG Screenshot](https://raw.githubusercontent.com/dsward2/macSVG/master/README_images/macsvg-screenshot.jpg)

macSVG can produce dynamic, high-quality graphics and animation for HTML5 web views that work on most major desktop and mobile platforms, including iOS, Android, macOS, Microsoft Windows and Linux.

macSVG uses the standard macOS WebKit framework for interactive editing and rendering of SVG documents, in addition to several Cocoa plug-in bundles for editing SVG elements and attributes.

**The latest version of macSVG.app – signed with a Developer ID and notarized by Apple – is available for download at the Github project release page:** 

**[https://github.com/dsward2/macSVG/releases/tag/v1.9.0](https://github.com/dsward2/macSVG/releases/tag/v1.9.0)**

**See the macSVG website for more documentation and release notes - [https://macsvg.org/](https://macsvg.org/)**

# Examples:

<img src="https://cdn.rawgit.com/dsward2/macSVG/master/macSVG/Resources/macsvg_examples/svg/path_animation_and_shape_morphing.svg">

#

<img src="https://cdn.rawgit.com/dsward2/macSVG/master/macSVG/Resources/macsvg_examples/svg/animated_text_on_a_continuous_loop.svg">

#

<img src="https://cdn.rawgit.com/dsward2/macSVG/238a59b65010ad2e77c8da4005fb37338b2669c4/macSVG/Resources/macsvg_examples/svg/animate_stroke-dasharray_on_path.svg">


Apple’s free Xcode system is required to build the macOS application from the source code. Most of the application source code is written in Objective-C language, but a Swift language target has been added recently for a plug-in editor bundle.  To build macSVG.app, open "macSVG.xcworkspace" in Xcode, set the build target to "macSVG Debug", build and run.

**See the macSVG.org Developer page for more info: https://macsvg.org/developer/**


# Future project goals:

Migration to Swift language, and Swift Package Manager for importing third-party code.

We are monitoring the WebKit project concerning their plans to remove the Legacy WebView framework, which is used extensively in macSVG.  

#

Copyright (c) 2016-2022 by ArkPhone, LLC.

All trademarks are the property of their respective holders.
