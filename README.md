<div align="center">
  <img src="assets/logo.png" width="104" alt="Notes app icon" />

  # Notes

  **Your thoughts. Your canvas. Your way.**

  A personal workspace for writing, handwriting and ideas — on Android and Windows.

  ![Android](https://img.shields.io/badge/Android-phone%20%26%20tablet-3DDC84?style=flat-square&logo=android&logoColor=white)
  ![Windows](https://img.shields.io/badge/Windows-x64-0078D4?style=flat-square&logo=windows&logoColor=white)
  ![Flutter](https://img.shields.io/badge/Built%20with-Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
  ![Status](https://img.shields.io/badge/Personal%20project-work%20in%20progress-DCB12C?style=flat-square)

  **[Download from GitHub Releases](https://github.com/jared-dot/Luma-Notes/releases)**
  · [Features](#features) · [Across devices](#across-devices) · [Installation](#installation) · [About](#about)

  <img src="assets/readme/hero.webp" width="100%" alt="Illustration of Notes on Windows, tablet and phone" />

  <sub>All interface artwork below is source-informed, static illustration with synthetic sample content. It is not a screenshot or recording of the running app. Some details are simplified; actual appearance and platform behavior may differ.</sub>
</div>

## A note-taking space without the ecosystem lock-in

After leaving the Samsung ecosystem, I struggled to find an app that gave equal importance to typing and handwriting, while still allowing my notes to synchronize across different devices. Some apps were excellent for text. Others were excellent for handwriting. I wanted both, in one place.

Notes began as a personal project inspired by the versatility of Samsung Notes and the interface simplicity of Apple Notes. It is my attempt to bring notebook organization, flexible editing and a creative canvas together, without tying that experience to a particular device manufacturer.

## Across devices

### Windows · A workspace for getting things done

<img src="assets/readme/platforms/windows-workspace.webp" width="100%" alt="Illustration of floating desktop Library and document panes, an active note and the formatting toolbar" />

Work with a collapsible Library, an independently sized document list and a live editor. Floating controls keep the page at the center of the experience. Use keyboard shortcuts, mouse-wheel scrolling, cursor-anchored zoom and desktop context menus. Windows pen input uses the shared Flutter ink renderer with native pressure samples; Android's native front-buffer ink acceleration is not available on Windows.

<img src="assets/readme/platforms/windows-focus.webp" width="100%" alt="Illustration of Windows Editor Focus mode with navigation panes hidden" />

**Make room to concentrate.** Hide the surrounding panes with Editor Focus and return to your workspace when you need it.

### Android tablet · A notebook and a canvas

<img src="assets/readme/platforms/tablet-library.webp" width="100%" alt="Illustration of the landscape tablet Library with floating sidebar, covers, upper-right search and floating creation button" />

The tablet Library adapts to the available screen, with a floating collapsible sidebar, notebook covers and a gallery designed to keep its column count stable through sidebar transitions. Write, draw or type on a larger page with touch-oriented controls and a compact vertical page navigator in wide layouts.

<table>
  <tr>
    <td width="66%" align="center"><img src="assets/readme/platforms/tablet-handwriting.webp" width="100%" alt="Tablet landscape illustration with five-pen tray and vertical page controls" /><br/><sub>Landscape handwriting workspace</sub></td>
    <td width="34%" align="center"><img src="assets/readme/platforms/tablet-portrait.webp" width="100%" alt="Portrait tablet Library illustration" /><br/><sub>Portrait Library</sub></td>
  </tr>
</table>

### Android phone · Capture an idea wherever you are

<p align="center"><img src="assets/readme/platforms/phone.webp" width="78%" alt="Two phone illustrations showing the notebook gallery and mixed-media note editor" /></p>

A compact, touch-first Library and editor put your notes within reach. Organize notebooks, type formatted notes and annotate pages, using the same document format as the larger workspaces. Layouts respond to the available logical viewport, including split-screen.

## Features

### Write the way you think

<img src="assets/readme/features/mixed-note.webp" width="100%" alt="Illustrated notebook page combining formatted text, highlighting and synthetic handwriting" />

Rich-text editing and word wrapping, handwritten annotations, drawings and movable attachments share the page. Add tables, text boxes, images and audio; import PDFs for annotation. Choose Letter or Long paper, customize individual pages and use continuous or page-by-page navigation. Text can flow across pages where the document layout permits it.

<table>
  <tr>
    <td width="50%" valign="top"><img src="assets/readme/features/easy-writing-pad.webp" width="100%" alt="Illustration of Easy Writing Pad with magnified writing area and yellow target region" /><h3>Write with precision</h3>Easy Writing Pad magnifies a small region of the page, helping with precise handwriting and drawing. Android supports native pressure-sensitive ink on compatible devices.</td>
    <td width="50%" valign="top"><img src="assets/readme/features/change-style.webp" width="100%" alt="Illustration of ink style controls on a tablet note" /><h3>Make your mark</h3>Switch among pen, fountain pen, pencil, highlighter and eraser. Use lasso selection, hold-to-shape and Change Style to edit existing ink. The illustrated styling panel is a simplified representation of the shared controls.</td>
  </tr>
</table>

### Think beyond the page

<img src="assets/readme/features/creative-board.webp" width="100%" alt="Illustration of a Creative Board with connected cards, checklist, nested board and minimap" />

Creative Boards give ideas room to grow. Arrange notes, checklists, references, images and other objects on a spatial canvas. Connect related ideas, organize nested boards and use the minimap to explore larger projects. Boards and notebooks share the same Library and local storage.

### A workspace that feels like yours

<img src="assets/readme/features/appearance.webp" width="100%" alt="Illustration of dark Appearance settings with glass material, transparency, blur and accent options" />

Choose a light, dark or AMOLED appearance, adjust accent colors, and customize the Frosted or Glass material, blur and transparency. Reduce motion and transparency if you prefer a simpler interface. Journal, hardcover and spiral covers help distinguish your notebooks and boards at a glance.

### Keep your notes together

- **Local-first:** documents remain on your device without requiring a cloud account.
- **Optional Nextcloud synchronization:** connect your own Nextcloud account to synchronize compatible documents. Conflicting revisions require review; neither version is automatically overwritten in a conflict.
- **Organization and recovery:** folders, pinned and frequently opened notes, Recently Deleted, undo/redo, backups and import/export options.
- **Portable content:** shared document format across Android and Windows; PDF import and page export, including all-page PNG archives.

Platform-specific rendering, input methods, accessibility and performance differ. These features are implemented in source; device compatibility and release validation are not universal guarantees.

## Installation

Visit **[GitHub Releases](https://github.com/jared-dot/Luma-Notes/releases)** for published versions. If the newest release is not yet available, see the release status before using development artifacts.

| Android | Windows x64 |
|:---|:---|
| Download the signed `Notes.apk` from a published release. | Download `Notes-Windows-x64.zip` from a published release. |
| Install the APK using Android's normal installation process. Updates require the same application ID and signing certificate. | Extract the entire ZIP to a writable folder. Keep the EXE, DLLs, `data` and `icons` together, then launch `notes.exe`. |
| Back up important notes before updating. | Back up important notes before updating. Verify the published SHA-256 and review signing evidence. |

**Windows signing:** releases can be unsigned unless a legitimate Authenticode signing certificate has been configured. Check the specific artifact's signature and checksum. A successful build or a signature does not guarantee antivirus clearance. See [release integrity and security](SECURITY_RELEASE.md). Do not bypass security warnings or malware detections.

Development packages may also be available from [GitHub Actions](https://github.com/jared-dot/Luma-Notes/actions). Artifacts can expire and may require signing in; only use artifacts from successful builds. The [development guide](DEVELOPMENT.md) describes the source build process.

## About

**Created by Jared Alasa-as.** A personal project vibe-coded with the assistance of ChatGPT.

Notes is an independent work in progress, developed around my own needs and available time. Bugs and unfinished features are possible. I don't have a guaranteed roadmap, update schedule or commitment to future features. Feedback is welcome through [GitHub Issues](https://github.com/jared-dot/Luma-Notes/issues), but not every request can be addressed.

Notes is based in part on [Saber](https://github.com/saber-notes/saber), an open-source note-taking project. The retained Saber license is available in [LICENSE-SABER.txt](LICENSE-SABER.txt); additional dependency notices are available in the app's About and Licenses screens. Samsung Notes and Apple Notes inspired the experience, but Notes is not affiliated with either company. Built with [Flutter](https://flutter.dev/) and open-source libraries; Nextcloud integration is optional.

<p align="center"><img src="assets/logo.png" width="48" alt="Notes logo" /><br/><sub>Inspired by what I missed. Built around what I wanted.</sub></p>
