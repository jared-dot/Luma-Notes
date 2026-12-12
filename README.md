<div align="center">

<img src="assets/logo.png" width="120" alt="Notes app icon"/>

# N O T E S

### Beyond the ecosystem. Without compromising creativity.

*Write naturally. Think freely. Create without limits.*

<br>

<img src="assets/banner.png" width="100%" alt="Notes — Make room for your ideas"/>

<br>

**A little space for everything on your mind.**

![Android](https://img.shields.io/badge/Android-3DDC84?style=flat-square&logo=android&logoColor=white) ![Windows](https://img.shields.io/badge/Windows-0078D4?style=flat-square&logo=windows&logoColor=white) ![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white) ![Work in progress](https://img.shields.io/badge/Work%20in%20progress-E0B12C?style=flat-square)

[Our Story](#-the-story-behind-notes) • [Experience](#-the-experience) • [Design](#-designed-around-you) • [Download](#-getting-notes) • [Development](#-development)

</div>

---

## ✦ The Story Behind Notes

After leaving the Samsung ecosystem, I struggled to find a note-taking app that offered the same flexibility and experience as Samsung Notes.

Many note-taking apps are excellent for typing, while others are designed primarily for handwriting and drawing. However, finding an app that gives equal importance to both — while allowing notes to synchronize across different devices — proved difficult.

**That's why I started building Notes.**

The idea is simple: a unified workspace where typing, handwriting, drawing, and creative thinking coexist naturally, without being tied to a particular device manufacturer's ecosystem.

Inspired by the versatility of Samsung Notes and the visual simplicity of Apple Notes, Notes is my personal attempt to recreate the experience I've been missing while exploring ideas of my own.

Something clean, flexible, customizable, and enjoyable to use.

<div align="center">

**Not just a text editor. Not just a drawing app.**

*One workspace for the different ways we think.*

</div>

---

## ✦ The Experience

<table>
<tr>
<td width="50%" valign="top">
<img src="assets/editor.png" width="100%" alt="Source-based Notes editor illustration"/>
<h3>📝 Write naturally</h3>
Typing and handwriting shouldn't have to exist separately. Combine rich text, handwritten notes, sketches, and annotations within a flexible workspace.
</td>
<td width="50%" valign="top">
<img src="assets/creative-board.png" width="100%" alt="Source-based Creative Board illustration"/>
<h3>🎨 Think freely</h3>
Not every idea fits neatly onto a page. Explore concepts, brainstorm, and express your creativity beyond the boundaries of traditional notebooks.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="assets/handwriting.png" width="100%" alt="Source-based Easy Writing Pad illustration in dark mode"/>
<h3>✏️ Make it personal</h3>
Everyone has their own way of taking notes. Customize your writing tools, paper styles, colors, and appearance to suit yours.
</td>
<td width="50%" valign="top">
<img src="assets/library.png" width="100%" alt="Source-based Notes library illustration"/>
<h3>📂 Keep it together</h3>
A personal workspace for your notes, documents, sketches, and everything in between, with optional Nextcloud synchronization.
</td>
</tr>
</table>

<div align="center">

<sub>Illustrations reconstructed from the app's Flutter source, with example content. These are not actual device screenshots. They depict an earlier interface; current controls and layouts may differ.</sub>

</div>

### One workspace, different devices

| Android | Windows |
|---|---|
| Touch-first phone and tablet layouts | Three-pane desktop workspace |
| Native Android ink and realistic writing tools | Collapsible library and independent document list |
| Easy Writing Pad for precise handwriting | Floating formatting controls and page navigation |
| Notebook covers and Creative Boards | Editor Focus mode and dedicated desktop Settings |

Both platforms share the document format, rich-text editing, notebook organization, Creative Boards, local-first storage and optional Nextcloud synchronization. Platform-specific capabilities and performance may differ.

---

## ✦ Designed Around You

Notes is built around the belief that a note-taking app should adapt to the user, not the other way around.

| Philosophy | The idea |
|---|---|
| 🖋️ **Natural expression** | Give typing, handwriting, and drawing equal importance. |
| 🪄 **Thoughtful design** | Keep the interface modern, intuitive, and visually enjoyable. |
| 🎨 **Personalization** | Create an experience that reflects individual preferences. |
| ☁️ **Connected workspace** | Keep notes accessible across devices through synchronization. |
| 🔒 **Local-first** | Give users greater control over their notes with local storage and Nextcloud integration. |
| 📱 **Beyond ecosystems** | Reduce dependence on a particular device manufacturer. |
| ♾️ **Creative freedom** | Allow ideas to grow beyond traditional notebook pages. |

---

## ✦ Beyond the Ecosystem

Your notes shouldn't have to stay behind when you switch devices.

One of the main motivations behind Notes is to create a more flexible note-taking experience that isn't dependent on a specific manufacturer's ecosystem.

With a local-first approach and Nextcloud synchronization, Notes aims to give users greater control over where their notes are stored and how they access them.

The goal isn't simply to recreate Samsung Notes, but to capture what makes that experience enjoyable while exploring a more independent and customizable alternative.

---

## ✦ Getting Notes

Check [GitHub Releases](https://github.com/jared-dot/Luma-Notes/releases) for published downloads, or [GitHub Actions](https://github.com/jared-dot/Luma-Notes/actions) for artifacts from successful development builds. Development artifacts may require signing in to GitHub and may expire.

| Platform | Artifact |
|---|---|
| Android | `Notes-Android` — signed APK and release checksum |
| Windows | `Notes-Windows-x64` — portable desktop package and release checksum |

On Windows, extract the portable package and keep the executable, DLLs and data together. Back up important notes before updating. See [release security information](SECURITY_RELEASE.md) for verification and signing details.

---

## ✦ Development

> [!IMPORTANT]
> **Notes is a work in progress.**
>
> This is an independent personal passion project, not a finished commercial product. Bugs, performance issues, experimental features, and unfinished functionality are to be expected.

Notes is developed in my spare time, at my own pace.

My main focus is improving the existing experience, fixing bugs, refining performance, and making the application more enjoyable to use. New features may occasionally be introduced whenever inspiration strikes.

There is no fixed development roadmap, update schedule, or guarantee of future updates.

The application may change significantly as development continues.

### Building from source

Notes now uses a conventional Git repository. Android and Windows builds run directly from checked-in source through GitHub Actions, with native platform preparation scripts and shared Flutter code.

For setup, local builds, CI, persistent Android signing and performance diagnostics, see the [Development Guide](DEVELOPMENT.md). For current implementation and validation limitations, see [Build 63 status](BUILD63_STATUS.md).

---

## ✦ Behind the Project

### Built with curiosity.

Notes is proudly vibe-coded with the assistance of ChatGPT.

This project is an ongoing exploration of creativity, technology, and AI-assisted development. It began with a personal need and grew into an opportunity to experiment, learn, and create something useful.

Rather than trying to compete with established commercial note-taking applications, Notes is simply my attempt to build something that fits the way I like to take notes.

And perhaps something that others who have left the Samsung ecosystem might find useful too.

---

## ✦ Feedback

Bug reports, suggestions, and constructive feedback are always appreciated.

However, as this is a personal project developed in my spare time, not every issue or feature request may be addressed.

Thank you for understanding and for taking an interest in Notes.

---

## ✦ Acknowledgements

Notes would not have been possible without the work and inspiration of others.

- **[Saber](https://github.com/saber-notes/saber)** — the open-source foundation that helped make this project possible. See [Saber's license](LICENSE-SABER.txt).
- **Samsung Notes** — the inspiration behind combining typing and handwriting into a unified experience.
- **Apple Notes** — an inspiration for visual simplicity and interface design.
- **Flutter & the open-source community** — the technologies and contributions that make projects like this possible.
- **ChatGPT** — for assisting throughout the development, experimentation, and creative process.

Notes is an independent project and is not affiliated with Samsung or Apple.

---

<div align="center">

<img src="assets/logo.png" width="64" alt="Notes app icon"/>

# N O T E S

**Your thoughts. Your canvas. Your way.**

*Inspired by what I missed.*

*Built around what I wanted.*

*Created for the freedom to choose.*

<br>

**Created by Jared Alasa-as**

Made with 💛 and ChatGPT.

*An independent passion project — always a work in progress.*

</div>
