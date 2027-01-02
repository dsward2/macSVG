# macSVG 1.9

<img src="https://cdn.rawgit.com/dsward2/macSVG/7cf2b09884673e1bb65a0a9ab5df184741bb7c65/README_images/macsvg-logo-animation.svg?sanitize=true" width="660" height="105">

**January 1, 2027 – [macSVG 2.0 beta 7](https://github.com/dsward2/macSVG/releases/tag/v2.0.0-beta.7) is ready to test.** It has 18 new [utilities](https://macsvg.org/user-guide/javascript-utilities/#artwork-generators), most of them generators for charts, patterns, badges, animations and other artwork. Up to five people can join your drawing and edit it with you, on your local network or over the internet. See the [pre-release page](https://macsvg.org/prerelease/). The latest finished version is [macSVG 1.9](https://github.com/dsward2/macSVG/releases/tag/v1.9.0).

**Main features**

- **Edit a drawing together**, live, with View Only or Can Edit for each person, and a chat. [Sharing a Document Live](https://macsvg.org/user-guide/sharing-documents/) *(2.0 beta)*
- **Lock elements** with the padlock in the [outline](https://macsvg.org/user-guide/macsvg-user-interface/svg-document-outline/#locking-elements). *(2.0 beta)*
- **AI apps** such as Claude Code and OpenAI Codex can view and edit your drawings, and propose scripts that you [review and approve](https://macsvg.org/user-guide/using-ai-apps-with-macsvg/).
- **Animation tools:** a [SMIL Animation Helper](https://macsvg.org/user-guide/animation-helper/) with ready-made animations, and a [timeline](https://macsvg.org/user-guide/macsvg-user-interface/animation-timeline/) with frame stepping, breakpoints, zoom and loop playback.
- **[Filter Generator](https://macsvg.org/user-guide/filter-generator/)** for SVG filters, including animated ones.
- **[JavaScript utilities](https://macsvg.org/user-guide/javascript-utilities/)** with live previews, such as Combine Shapes and Crop to Contents.
- **JavaScript animation libraries:** SVG.js, GSAP, D3, Anime.js and Snap.svg, with a [script editor](https://macsvg.org/user-guide/macsvg-user-interface/plug-in-editors/script-element-editor/).
- **Export** to images, HTML5 video and animated GIF.

What changed in each version is in the [release notes](RELEASE-NOTES.md).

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


Apple’s free Xcode system is required to build the macOS application from the source code. Most of the application source code is written in the Objective-C language, and newer parts are written in Swift.  To build macSVG.app, open "macSVG.xcworkspace" in Xcode, set the build target to "macSVG Debug", build and run.

**See the macSVG.org Developer page for more info: https://macsvg.org/developer/**


# Future project goals:

Continue the migration to the Swift language. The document window layout, its small panels and live sharing are now written in Swift. Most of the other code is still Objective-C.

Use Swift Package Manager for importing more of the third-party code.

We are monitoring the WebKit project concerning their plans to remove the Legacy WebView framework, which is used extensively in macSVG.  

#

Copyright (c) 2016-2022 by ArkPhone, LLC.

All trademarks are the property of their respective holders.
