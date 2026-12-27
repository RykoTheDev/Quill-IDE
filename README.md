# Quill-IDE for Godot

<img width="1280" height="720" alt="s1" src="https://github.com/user-attachments/assets/03a0adfb-3f50-4186-a89b-b4eaef1e9f30" />

## Tested on:
	Godot 4.7.1 Stable
	Godot 4.8 (new script editor layout supported)

A modern, feature-rich script editor for the **Godot Engine (4.4+)**.  
Quill IDE is a heavily modified fork of the original **Script-IDE plugin** by **Marius Hanl**, rebuilt for style, usability, and modularity.  

Think of it as **Godot's Script Editor — but sleeker and way more customizable.**

**IMPORTANT**: This was made with PassiveStar's [Minimal Theme](https://github.com/passivestar/godot-minimal-theme) in mind, this might not look good on Godot's Default theme. But with a bit of tinkering you can make it look good with default theme.

**MY PREFERRED THEME** (This might look different from the Cover Image):

>> Note: As of Godot 4.6 You don't need to add Minimal theme as this was integerated inside godot itself.
> Editor Settings > Interface > Theme (Advanced Settings Toggle turned on)"
- Base Color: `#1d222a`
- Accent Color: `#fd9700`
- Icon Saturation: `1.5`
- Corner Radius: `5`
- Base Spacing: `3`
- Custom Theme: [Minimal Theme](https://github.com/passivestar/godot-minimal-theme)


> Editor Settings > Text Editor > Theme"
- Color Theme: `One Dark` from [this Repository](https://github.com/godotengine/godot-syntax-themes)
- Background Color: `#181a20`
---

## 🚀 Features

### Tabs
- 🖊️ **Enhanced Script Tabs**  
  Tabs Layout at the top of the IDE instead of on Side, You can always turn it off and bring the old one back.  
- 📌 **Pinned tabs**  
  Pin a tab (`Alt+P` or the **Tabs ▾** menu) and auto-close, "close others", middle-click and the close button all leave it alone. Click the pin on the tab to unpin.
- 🗃️ **Tab groups**  
  The **Tabs ▾** menu (arrow at the right end of the tab bar) can show just one folder's scripts, or a named group you build yourself.
- 💾 **Sessions**  
  Save the set of open scripts under a name and load it back later. Optionally keep one session per git branch, switched automatically when you check out another branch.
- ↔️ **Better right-click menu on tabs**  
  "Close Tabs to the Left / Right" and "Move Tab Left / Right", depending on where the tab sits.
- 🪟 **Split view**  
  `Alt+Shift+V` opens a second pane next to the editor, or drag a script tab onto the right or bottom edge of the code. **Rotate** puts the pane beside or below. The pane is back after a restart, along with any edits you hadn't saved. Same script as a tab: a live read-only mirror, so you can look at two parts of one file. Another script: fully editable with its own Save.

### Navigation
- 🗂️ **Script Outline Panel**  
  Quickly navigate through functions, signals, properties, and constants — with customizable position (left/right). It highlights the member your caret is in, and lists which nodes in the open scene are connected to each signal.
- 🧭 **Breadcrumbs**  
  A bar under the code showing `file › class › func` for the caret. Click a part to jump to one of its siblings.
- ⏪ **Back / Forward history**  
  `Alt+←` / `Alt+→` or your mouse's back/forward buttons jump between places you've been, across scripts.
- 🔎 **Quick open, upgraded**  
  Recently opened files come first, and the letters you typed are underlined. Start with `@` to search functions, signals and classes across every script, `#` to search TODO comments, or `:42` to jump to line 42 of the current script.
- 🔗 **Find Usages**  
  `Alt+Shift+U` (or right-click a member in the outline) lists every use across the project, grouped by file with a code preview, including signal connections saved in `.tscn` files, which Godot's own search doesn't count. Mentions inside strings are dimmed; tick **Comments** to include comments.
- ✏️ **Rename across the project**
  `Alt+Shift+E` lists the places a name is used in your script files, including `.tscn` signal connections and saved values of exported variables. Untick anything that shouldn't change, then rename. Strings, comments and doubtful matches start unticked. A local variable is renamed only inside its function. Open Rename again for **Undo last rename**. Renaming saves all open scripts and scenes.
- 👀 **Peek definition**
  `Alt+Shift+W` shows the declaration of the name under the caret in a popup, without leaving your place. `Esc` closes it.
- 📍 **Go to last edit**
  `Alt+Shift+N` jumps back to where you were last typing.
- 🧩 **Scenes using this script**
  A list in the outline column of the scenes and nodes that use the current script. Click one to open it.
- 🔖 **Bookmark Functions/Variables**
  - Ability to bookmark any function or variable from any script
  - Quick access and navigate to that specific function in the project
  - Toggle with `Alt+B`, cycle with `Alt+M` / `Alt+Shift+M`, rename and reorder from the right-click menu
- ✅ **TODO panel**  
  Every `TODO`, `FIXME`, `BUG`, `HACK`, `XXX` and `NOTE` comment in the project, under the bookmarks. Click to jump.

### Editing
- 📎 **Sticky scroll**
  The `class` / `func` / `if` / `for` lines you have scrolled past stay pinned at the top of the code. Click one to jump to it.
- 🟩 **Git change markers**
  Bars down the left edge show lines added (green), changed (blue) or deleted (red) since the last commit. Click a bar to revert that block or copy the committed lines. `Ctrl+Z` undoes a revert.
- 🛠️ **Code generators** (right-click a member in the outline)  
  Generate a getter/setter, add an `@export_group` above an export, or add a doc comment stub with `[param]` lines.
- 🔀 **Sort Script Members**  
  Reorders the whole script to match your outline order (callbacks in lifecycle order). Export groups stay with their exported variables. One Ctrl+Z undoes it, and it refuses rather than guesses when something can't be moved safely.
- ✨ **Smooth caret**  
  VS Code style caret: glide, trail or ease-out motion, fading blink, and smooth scrolling when the caret jumps the view. Stays glued to the text while you type.
- 📏 **Indent guides**  
  Colour by keyword or by nesting depth, and the block your caret is in is drawn thicker. Godot's tab markers are hidden while guides are on (optional).

### General
- 🧘 **Zen mode**  
  `Alt+Shift+Z` hides everything but the code: docks, bottom panel, top bar, scene tabs, the script editor's menu bar, script list, outline, tabs and breadcrumbs, and (optionally) goes fullscreen. `Alt+Shift+Z` again puts it all back as it was.
- 🎨 **Custom Styling**  
  Modern tab design with rounded corners, hover/focus effects, and editor-theme-aware colors.  
- ⚡ **Better Workflow Integration**  
  - Auto-syncs with FileSystem dock.  
  - Restores state when disabling the plugin.  
  - Clean separation into modular scripts.  
  - Disabling and re-enabling the plugin (or a script reload) never leaves duplicate or missing panels.
  - If a Godot update moves part of the script editor, only the affected feature turns off and you get one notice, instead of a wall of errors.

---

## ⌨️ Shortcuts

All of these can be changed in **Editor Settings → Quill**.

| Action | Default |
|---|---|
| Quick open | Double-tap `Shift` |
| Quick open: scenes / scripts / resources | `Alt+Shift+T` / `Alt+Shift+G` / `Alt+Shift+R` |
| Back / Forward | `Alt+←` / `Alt+→` (and mouse back/forward) |
| Toggle bookmark on the member under the caret | `Alt+B` |
| Next / previous bookmark | `Alt+M` / `Alt+Shift+M` |
| Find usages of the word under the caret | `Alt+Shift+U` |
| Pin / unpin current tab | `Alt+P` |
| Toggle split view | `Alt+Shift+V` |
| Toggle Zen mode | `Alt+Shift+Z` |
| Go to last edit | `Alt+Shift+N` |
| Peek definition | `Alt+Shift+W` |
| Rename across the project | `Alt+Shift+E` |

---

## 🛠️ Installation

1. Clone or download this repo into your Godot project under: res://addons/quill-ide/
2. In Godot, open **Project → Project Settings → Plugins**.  
3. Enable **Quill-IDE**.  

<img width="205" height="64" alt="image" src="https://github.com/user-attachments/assets/2db1e2fe-676c-414b-bd64-0334e1195cb2" />

<img width="1186" height="135" alt="image" src="https://github.com/user-attachments/assets/2f5ac6a0-0843-46c7-9dcc-cbfccde113c4" />

That’s it — your script editor now levels up! ⚡

---

## 🆕 What's new

### Added
- An on/off switch in Editor Settings for every new feature (`Quill/Editor`, plus `show_scene_usages` under `Quill/Outline`).
- Sticky scroll, git change markers, project-wide rename, peek definition, go to last edit, and a "scenes using this script" list.
- Split view: drag a tab to split, pane below as well as beside, restored after a restart together with unsaved edits.
- Quick open: `#` for TODOs, `:42` to go to a line, matched letters underlined.
- Godot 4.8 support: the new outline panel (`DocumentOutline`) is detected alongside the old layout.
- Breadcrumb bar, outline follows the caret.
- Back/forward navigation history and recently opened files in quick open.
- Bookmark shortcuts (toggle / next / previous), bookmark rename and reorder.
- Project-wide symbol search in quick open (`@`).
- Find Usages popup, including `.tscn` signal connections.
- Signal connections from the open scene shown under each signal in the outline.
- Outline right-click: getter/setter, `@export_group`, doc comment generators, and Sort Script Members.
- TODO / FIXME panel.
- Indent guides coloured by depth, thicker guide for the caret's block, optional tab markers alongside the guides.
- Smooth caret (glide / trail / ease out, fading blink, smooth scrolling) with an on/off switch.
- Pinned tabs, tab groups (by folder or named), saved sessions, sessions per git branch.
- Split view.
- Zen mode (code only, optional fullscreen).
- "Close Tabs to the Left / Right" and "Move Tab Left / Right" in the tab right-click menu.
- One startup notice listing anything that couldn't hook into the editor, instead of error spam.

### Updated
- Find Usages shows a code preview, dims mentions in strings and can include comments.
- The tab right-click menu is adjusted in any editor language, not just English.
- Sort Script Members keeps `@export_group` lines with the exported variables.
- Outline on the right keeps a fixed width instead of stretching across the editor.
- Tab names are read from the script each tab really edits (no more names swapping after closing a tab).
- Tab and outline refresh, and stale-bookmark cleanup, now happen on save. The cleanup compares against the script's source, so hidden private members or a parse error can't delete valid bookmarks.
- Bookmark changes are always saved to disk.
- Closing several tabs at once never closes an unsaved one (avoids Godot's "save changes?" prompt applying to the wrong script).
- Default outline order: Classes, Properties, Exported Properties, Constants, Signals, Engine Callbacks, Functions (only for new installs; your saved order is kept).
- Rainbow indent guides setting is now a mode (Off / By keyword / By depth); an existing "on" carries over as "By keyword".
- Comments throughout the code.

### Removed
- `Quill/IndentGuidelines/rainbow/enabled` (replaced by `rainbow/mode`, migrated automatically).
- Godot's "Close Tabs Below" and "Move Document Up / Down" wording in the tab menu (replaced by left/right versions).
- The per-node error messages when an editor part couldn't be found (replaced by a single notice).

---

## 🚀 Known Bugs
1. Changing theme color bugs the Tab themeing so after changing, Disable and then Re-enable the plugin.

[Please let me know if you find any other bug]

### Limitations (by design)
- **Split view** is a plain code editor: syntax highlighting, but no autocomplete or error checking. Godot doesn't let plugins create a second real script editor.
- **Rename** matches by name, not by type, so check the list when two classes use the same name. It doesn't look inside scripts built into scenes. It doesn't update animation tracks or node names, and can't rename a `class_name`. Undo lasts until the editor closes.
- **Git change markers** need `git` on your PATH and compare against the last commit. If git says it doesn't trust the folder's owner, the markers stay off and a notice shows the command to allow it.
- **Smooth caret** steps aside for the block caret style and overtype (Insert) mode and shows Godot's own caret there.
- **Signal connections in the outline** only show connections made in the editor; ones made with `.connect()` in code exist only while the game runs (Find Usages covers those).
- **Zen mode** is toggled from the Script screen (like the other Quill shortcuts). Editor parts are found by their internal names, so anything a Godot version doesn't have is simply left as is.
- **Sort Script Members** won't sort a script that uses `#region` at the top level, or where moving a variable would change what it's initialised to.

## ⚙️ Settings

Quill IDE integrates with **Editor Settings** so you can tweak behavior:
All changes apply instantly without restarting the editor.

<img width="885" height="692" alt="image" src="https://github.com/user-attachments/assets/9054506e-280b-481c-b071-b452e22261b2" />

| Section | What's there |
|---|---|
| `Quill/General` | Script list, tabs, minimalism, breadcrumbs, `scan_addons` (include `res://addons` in the TODO scan) |
| `Quill/Editor` | On/off switches: `sticky_scroll`, `git_change_markers`, `rename_symbol`, `peek_definition`, `go_to_last_edit`, `drag_tab_to_split`, `reopen_split_view`, `find_usages_preview`, `quick_open_line_and_todo_search`, `quick_open_underline_matches` |
| `Quill/Outline` | Position, order, categories, `follow_cursor`, `show_todos`, `show_scene_usages` |
| `Quill/Navigation` | Back/forward, bookmarks, find usages, pin tab, split view, Zen mode, last edit, peek and rename shortcuts |
| `Quill/QuickOpen` | Quick open shortcuts |
| `Quill/IndentGuidelines` | Guides, rainbow mode, active width, `general/show_tab_markers`, fold marks |
| `Quill/SmoothCaret` | `enabled`, mode, motion, durations, speed, blink style, smooth scroll |
| `Quill/Sessions` | `per_branch`, `close_others_on_load` |
| `Quill/Zen` | `fullscreen` (go fullscreen in Zen mode) |

Pins, groups, sessions and recent files are stored per project on your machine (editor project metadata), never in the repository.

---

## 🤝 Contributing

Pull requests and issue reports are welcome!  
If you’d like to propose features or improvements, open an Issue.  

---

## 📜 License

This project is licensed under the MIT License.
