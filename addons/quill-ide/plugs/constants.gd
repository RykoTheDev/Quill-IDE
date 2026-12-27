@tool
extends RefCounted

## Every setting name, default, colour, size and timing the plugin uses.
##
## Setting paths, metadata keys, node names and outline category names are stored on users'
## machines. Renaming one silently loses what they saved.
##
## Depends on nothing, so any script can preload it.

#region Paths and markers
const ICON_DIR: String = "res://addons/quill-ide/icons/"
const ADDONS_DIR: String = "res://addons/"
## Same folder without the trailing slash, which also matches e.g. "res://addons_old".
const ADDONS_PREFIX: StringName = &"res://addons"
const BUILT_IN_SCRIPT: StringName = &"::GDScript"
const SUB_RESOURCE_MARKER: String = "::"
## Nodes we add start with this, so leftovers from a dead instance can be found.
const NODE_PREFIX: String = "Quill"
const PROJECT_METADATA_SECTION: String = "quill_ide"
const LAYOUT_SECTION: String = "Quill-IDE"
const LAYOUT_OUTLINE_WIDTH_KEY: String = "outline_width"
#endregion

#region Godot's own editor settings
const GODOT_BASE_COLOR: StringName = &"interface/theme/base_color"
const GODOT_ACCENT_COLOR: StringName = &"interface/theme/accent_color"
const GODOT_ICON_SATURATION: StringName = &"interface/theme/icon_saturation"
const GODOT_CARET_COLOR: StringName = &"text_editor/theme/highlighting/caret_color"
const GODOT_CODE_THEME_ROOT: String = "text_editor/theme/"
const GODOT_CODE_BG_COLOR: String = "text_editor/theme/highlighting/background_color"
const GODOT_CODE_TEXT_COLOR: String = "text_editor/theme/highlighting/text_color"
## We never change it; we only override it per editor while guides are drawn.
const GODOT_DRAW_TABS: StringName = &"text_editor/appearance/whitespace/draw_tabs"
const GODOT_SORT_OUTLINE: StringName = &"text_editor/script_list/sort_members_outline_alphabetically"
#endregion

#region Quill settings
const SETTINGS_ROOT: StringName = &"Quill/"

const GENERAL: StringName = SETTINGS_ROOT + &"General/"
const HIDE_PRIVATE_MEMBERS: StringName = GENERAL + &"hide_private_members"
const AUTO_NAVIGATE_IN_FS: StringName = GENERAL + &"auto_navigate_in_filesystem_dock"
const AUTO_CLOSE_SCRIPTS: StringName = GENERAL + &"auto_close_scripts"
const MINIMALISM: StringName = GENERAL + &"minimalism"
const SCRIPT_LIST_VISIBLE: StringName = GENERAL + &"script_list_visible"
const SCRIPT_TABS_VISIBLE: StringName = GENERAL + &"script_tabs_visible"
const SHOW_BREADCRUMBS: StringName = GENERAL + &"show_breadcrumbs"
## Whether project-wide scans (TODOs) also look inside res://addons.
const SCAN_ADDONS: StringName = GENERAL + &"scan_addons"
const FADE_ON_SCRIPT_SWITCH: StringName = GENERAL + &"fade_on_script_switch"

const OUTLINE: StringName = SETTINGS_ROOT + &"Outline/"
const OUTLINE_ORDER: StringName = OUTLINE + &"outline_order"
const OUTLINE_POSITION_RIGHT: StringName = OUTLINE + &"outline_position_right"
const SHOW_FUNCS: StringName = OUTLINE + &"show_funcs"
const SHOW_SIGNALS: StringName = OUTLINE + &"show_signals"
const SHOW_CONSTANTS: StringName = OUTLINE + &"show_constants"
const SHOW_EXPORTED: StringName = OUTLINE + &"show_exported"
const SHOW_PROPERTIES: StringName = OUTLINE + &"show_properties"
const SHOW_CLASSES: StringName = OUTLINE + &"show_classes"
const SHOW_ENGINE_FUNCS: StringName = OUTLINE + &"show_engine_funcs"
const OUTLINE_COLLAPSED: StringName = OUTLINE + &"outline_collapsed"
const OUTLINE_BOOKMARKS: StringName = OUTLINE + &"outline_bookmarks"
const HIDE_OUTLINE_PANEL: StringName = OUTLINE + &"hide_outline_panel"
const OUTLINE_FOLLOW_CURSOR: StringName = OUTLINE + &"follow_cursor"
const SHOW_TODOS: StringName = OUTLINE + &"show_todos"
const SHOW_SCENE_USAGES: StringName = OUTLINE + &"show_scene_usages"

const SESSIONS: StringName = SETTINGS_ROOT + &"Sessions/"
## Save the open scripts when the git branch changes, and restore the new branch's set.
const SESSION_PER_BRANCH: StringName = SESSIONS + &"per_branch"
## Loading a session closes tabs that aren't part of it (pinned tabs always stay).
const SESSION_CLOSE_OTHERS: StringName = SESSIONS + &"close_others_on_load"

const ZEN: StringName = SETTINGS_ROOT + &"Zen/"
## Zen mode also makes the editor window fullscreen (and puts it back on leaving).
const ZEN_FULLSCREEN: StringName = ZEN + &"fullscreen"

const EDITOR: StringName = SETTINGS_ROOT + &"Editor/"
## Keep the func / class / if lines you scrolled past pinned at the top.
const STICKY_SCROLL: StringName = EDITOR + &"sticky_scroll"
## Mark lines changed since the last git commit.
const GIT_MARKERS: StringName = EDITOR + &"git_change_markers"
const RENAME_ENABLED: StringName = EDITOR + &"rename_symbol"
const PEEK_ENABLED: StringName = EDITOR + &"peek_definition"
const LAST_EDIT_ENABLED: StringName = EDITOR + &"go_to_last_edit"
## Drag a script tab to the edge of the code to open it in the split view.
const DRAG_TO_SPLIT: StringName = EDITOR + &"drag_tab_to_split"
## Open the split view again after a restart. Unsaved edits come back either way.
const REOPEN_SPLIT: StringName = EDITOR + &"reopen_split_view"
const USAGES_PREVIEW: StringName = EDITOR + &"find_usages_preview"
## ":42" goes to a line and "#" searches TODOs in quick open.
const QUICK_PREFIXES: StringName = EDITOR + &"quick_open_line_and_todo_search"
const QUICK_UNDERLINES: StringName = EDITOR + &"quick_open_underline_matches"

## Every on/off setting and its default.
const SETTING_DEFAULTS: Dictionary[StringName, bool] = {
	OUTLINE_POSITION_RIGHT: true,
	HIDE_PRIVATE_MEMBERS: false,
	SCRIPT_LIST_VISIBLE: false,
	AUTO_NAVIGATE_IN_FS: true,
	AUTO_CLOSE_SCRIPTS: false,
	MINIMALISM: false,
	SCRIPT_TABS_VISIBLE: true,
	HIDE_OUTLINE_PANEL: false,
	SHOW_BREADCRUMBS: true,
	OUTLINE_FOLLOW_CURSOR: true,
	SCAN_ADDONS: false,
	FADE_ON_SCRIPT_SWITCH: true,
	SHOW_TODOS: true,
	SHOW_SCENE_USAGES: true,
	SESSION_PER_BRANCH: false,
	SESSION_CLOSE_OTHERS: true,
	ZEN_FULLSCREEN: true,
	STICKY_SCROLL: true,
	GIT_MARKERS: true,
	RENAME_ENABLED: true,
	PEEK_ENABLED: true,
	LAST_EDIT_ENABLED: true,
	DRAG_TO_SPLIT: true,
	REOPEN_SPLIT: true,
	USAGES_PREVIEW: true,
	QUICK_PREFIXES: true,
	QUICK_UNDERLINES: true,
	SHOW_FUNCS: true,
	SHOW_SIGNALS: true,
	SHOW_CONSTANTS: true,
	SHOW_EXPORTED: true,
	SHOW_PROPERTIES: true,
	SHOW_CLASSES: true,
	SHOW_ENGINE_FUNCS: true,
}
#endregion

#region Shortcuts
const QUICK_OPEN: StringName = SETTINGS_ROOT + &"QuickOpen/"
const OPEN_QUICK_SEARCH_POPUP: StringName = QUICK_OPEN + &"open_quick_search_popup"
const OPEN_QUICK_SEARCH_POPUP_SCENES: StringName = QUICK_OPEN + &"open_quick_search_popup_scenes"
const OPEN_QUICK_SEARCH_POPUP_GDSCRIPTS: StringName = QUICK_OPEN + &"open_quick_search_popup_gdscripts"
const OPEN_QUICK_SEARCH_POPUP_RESOURCES: StringName = QUICK_OPEN + &"open_quick_search_popup_resources"
const TAB_CYCLE_FORWARD: StringName = QUICK_OPEN + &"tab_cycle_forward"
const TAB_CYCLE_BACKWARD: StringName = QUICK_OPEN + &"tab_cycle_backward"

const NAVIGATION: StringName = SETTINGS_ROOT + &"Navigation/"
const HISTORY_BACK: StringName = NAVIGATION + &"history_back"
const HISTORY_FORWARD: StringName = NAVIGATION + &"history_forward"
const TOGGLE_BOOKMARK: StringName = NAVIGATION + &"toggle_bookmark"
const NEXT_BOOKMARK: StringName = NAVIGATION + &"next_bookmark"
const PREVIOUS_BOOKMARK: StringName = NAVIGATION + &"previous_bookmark"
const FIND_USAGES: StringName = NAVIGATION + &"find_usages"
const TOGGLE_PIN: StringName = NAVIGATION + &"toggle_pin_tab"
const TOGGLE_SPLIT: StringName = NAVIGATION + &"toggle_split_view"
const TOGGLE_ZEN: StringName = NAVIGATION + &"toggle_zen_mode"
const LAST_EDIT: StringName = NAVIGATION + &"go_to_last_edit"
const PEEK_DEFINITION: StringName = NAVIGATION + &"peek_definition"
const RENAME_SYMBOL: StringName = NAVIGATION + &"rename_symbol"

## Default keys. "cmd" is Ctrl, or Cmd on macOS; "ctrl" is literally Ctrl everywhere.
## These avoid Godot's own editor shortcuts. Alt+Left/Right are the exception, on purpose: history
## takes over from Godot's script history.
const SHORTCUT_DEFAULTS: Dictionary[StringName, Dictionary] = {
	OPEN_QUICK_SEARCH_POPUP: { &"key": KEY_SHIFT },
	OPEN_QUICK_SEARCH_POPUP_SCENES: { &"key": KEY_T, &"shift": true, &"alt": true },
	OPEN_QUICK_SEARCH_POPUP_GDSCRIPTS: { &"key": KEY_G, &"shift": true, &"alt": true },
	OPEN_QUICK_SEARCH_POPUP_RESOURCES: { &"key": KEY_R, &"shift": true, &"alt": true },
	TAB_CYCLE_FORWARD: { &"key": KEY_TAB, &"ctrl": true },
	TAB_CYCLE_BACKWARD: { &"key": KEY_TAB, &"shift": true, &"ctrl": true },
	HISTORY_BACK: { &"key": KEY_LEFT, &"alt": true },
	HISTORY_FORWARD: { &"key": KEY_RIGHT, &"alt": true },
	TOGGLE_BOOKMARK: { &"key": KEY_B, &"alt": true },
	NEXT_BOOKMARK: { &"key": KEY_M, &"alt": true },
	PREVIOUS_BOOKMARK: { &"key": KEY_M, &"alt": true, &"shift": true },
	FIND_USAGES: { &"key": KEY_U, &"shift": true, &"alt": true },
	TOGGLE_PIN: { &"key": KEY_P, &"alt": true },
	TOGGLE_SPLIT: { &"key": KEY_V, &"shift": true, &"alt": true },
	TOGGLE_ZEN: { &"key": KEY_Z, &"shift": true, &"alt": true },
	LAST_EDIT: { &"key": KEY_N, &"shift": true, &"alt": true },
	PEEK_DEFINITION: { &"key": KEY_W, &"shift": true, &"alt": true },
	RENAME_SYMBOL: { &"key": KEY_E, &"shift": true, &"alt": true },
}
## Earlier defaults that clashed with Godot. A stored shortcut still set to one of these is moved
## to the new default, once. A key the user chose stays.
const SHORTCUT_VERSION: StringName = SETTINGS_ROOT + &"_shortcut_version"
const SHORTCUT_CURRENT_VERSION: int = 1
const OLD_SHORTCUT_DEFAULTS: Dictionary[StringName, Array] = {
	OPEN_QUICK_SEARCH_POPUP_SCENES: [{ &"key": KEY_F, &"shift": true, &"cmd": true }],
	OPEN_QUICK_SEARCH_POPUP_GDSCRIPTS: [{ &"key": KEY_O, &"shift": true, &"cmd": true }],
	OPEN_QUICK_SEARCH_POPUP_RESOURCES: [{ &"key": KEY_R, &"shift": true, &"cmd": true }],
	NEXT_BOOKMARK: [{ &"key": KEY_N, &"alt": true }],
	PREVIOUS_BOOKMARK: [{ &"key": KEY_N, &"alt": true, &"shift": true }],
	FIND_USAGES: [{ &"key": KEY_F12, &"shift": true }],
	TOGGLE_SPLIT: [{ &"key": KEY_S, &"alt": true }, { &"key": KEY_BACKSLASH, &"cmd": true }],
	TOGGLE_ZEN: [{ &"key": KEY_Z, &"alt": true }],
}

## Window for the second press of the quick open double tap.
const DOUBLE_TAP_SECONDS: float = 0.4
## Pause after the second press before the popup opens.
const QUICK_OPEN_DELAY_SECONDS: float = 0.2
## Fade-in of the script editor after switching to another script.
const SCRIPT_FADE_SECONDS: float = 0.12
#endregion

#region Lists and dialogs
const LIST_PAGE_STEP: int = 5
const QUICK_OPEN_SIZE: Vector2 = Vector2(700, 400)
const USAGES_DIALOG_SIZE: Vector2 = Vector2(720, 420)
const USAGES_TREE_MIN_SIZE: Vector2 = Vector2(0, 200)
const PREVIEW_MIN_SIZE: Vector2 = Vector2(0, 150)
const DIMMED_RESULT_COLOR: Color = Color(1, 1, 1, 0.45)
## Height grows to fit.
const TEXT_DIALOG_SIZE: Vector2 = Vector2(320, 0)
## EditorToaster.SEVERITY_WARNING, spelled out so older versions still parse the caller.
const TOAST_WARNING: int = 1
#endregion

#region Quick open
## Typing this first switches from files to symbols across all scripts.
const SYMBOL_PREFIX: String = "@"
const LINE_PREFIX: String = ":"
const TODO_PREFIX: String = "#"
const MATCH_UNDERLINE_HEIGHT: float = 2.0
const MAX_SYMBOL_RESULTS: int = 200
const QUICK_OPEN_FOLDER_SEPARATOR: String = " - "
const RECENT_FILE_BG_ALPHA: float = 0.08
const FILE_TYPE_ORDER: Dictionary[StringName, int] = {
	&"PackedScene": 0,
	&"GDScript": 1,
	&"Object": 2,
}
const SHOW_ADDONS_META: StringName = &"quick_open_show_addons"
const USAGES_POPUP_NAME: StringName = &"QuillUsagesPopup"
#endregion

#region Outline
const CATEGORY_ENGINE_FUNCS: StringName = &"Engine Callbacks"
const CATEGORY_FUNCS: StringName = &"Functions"
const CATEGORY_SIGNALS: StringName = &"Signals"
const CATEGORY_EXPORTED: StringName = &"Exported Properties"
const CATEGORY_PROPERTIES: StringName = &"Properties"
const CATEGORY_CLASSES: StringName = &"Classes"
const CATEGORY_CONSTANTS: StringName = &"Constants"
const CATEGORY_BOOKMARKS: StringName = &"Bookmarks"
const DEFAULT_OUTLINE_ORDER: PackedStringArray = [
	"Classes", "Properties", "Exported Properties", "Constants", "Signals", "Engine Callbacks", "Functions",
]
## Also the default: everything starts collapsed.
const ALL_CATEGORIES: PackedStringArray = [
	"Engine Callbacks", "Functions", "Signals", "Exported Properties", "Properties", "Constants", "Classes",
]
## Sort position of a category that isn't in the order list.
const UNLISTED_RANK: int = 999

const GETTER_PREFIX: String = "get"
const SETTER_PREFIX: String = "set"
const PRIVATE_PREFIX: String = "_"
const INLINE_FUNC_PREFIX: String = "@"

const OUTLINE_TREE_NAME: StringName = &"QuillOutlineTree"
const BOOKMARKS_NAME: StringName = &"QuillBookmarks"
const COLLAPSE_BAR_NAME: StringName = &"QuillOutlineCollapse"
const SCROLL_BAR_NAME: StringName = &"QuillOutlineScroll"
const TODOS_NAME: StringName = &"QuillTodos"
const NATIVE_OUTLINE_META: StringName = &"_quill_native_outline"

const DEFAULT_OUTLINE_WIDTH: int = 250
const BOOKMARKS_MAX_HEIGHT: int = 150
const TODOS_MAX_HEIGHT: int = 150
const SECTION_HEADER_HEIGHT: int = 24
const SECTION_FONT_SIZE: int = 12
const COLLAPSE_BAR_HEIGHT: int = 28
const SCROLL_BAR_HEIGHT: int = 60
const TEXT_BUTTON_WIDTH: int = 80
const SMALL_BUTTON_WIDTH: int = 60

const HEADER_CORNER_RADIUS: int = 8
const HEADER_EXPAND_MARGIN: int = -2
const SCROLL_CORNER_RADIUS: int = 12
const SCROLL_EXPAND_MARGIN: int = -3
## Button shades, relative to the editor's base colour.
const BUTTON_DARKEN: float = 0.2
const BUTTON_HOVER_LIGHTEN: float = 0.1
const BUTTON_PRESSED_DARKEN: float = 0.3

const CONNECTION_TEXT_COLOR: Color = Color(1, 1, 1, 0.65)
const FOLLOW_HIGHLIGHT_ALPHA: float = 0.25
## How far a multi-line parameter list is followed.
const PARAM_SCAN_LINES: int = 30
#endregion

#region Tabs
## Fixed dark shade, whatever the editor theme.
const TAB_HOVER_COLOR: Color = Color(0.146, 0.167, 0.2)
const TAB_CONTEXT_MENU_NAME: StringName = &"QuillTabContextMenu"
## Positive on purpose: PopupMenu reports an item with a negative id by its position instead, and
## position 2 handed to Godot is its "Open File" command. Large enough not to clash with Godot's ids.
const CLOSE_TABS_LEFT_ID: int = 900001
const CLOSE_TABS_RIGHT_ID: int = 900002
const CLOSE_BELOW_TEXTS: PackedStringArray = ["Close Tabs Below"]
const MOVE_UP_TEXTS: PackedStringArray = ["Move Document Up", "Move Up"]
const MOVE_DOWN_TEXTS: PackedStringArray = ["Move Document Down", "Move Down"]

## Project metadata key; OUTLINE_BOOKMARKS is the old list shared by every project.
const BOOKMARKS_KEY: String = "bookmarks"
const PINNED_KEY: String = "pinned_tabs"
const GROUPS_KEY: String = "tab_groups"
const SESSIONS_KEY: String = "sessions"
const BRANCH_SESSION_PREFIX: String = "branch: "
const GROUP_FILTER_PREFIX: String = "group:"
const FOLDER_FILTER_PREFIX: String = "folder:"
const TABS_MENU_NAME: StringName = &"QuillTabsMenu"
const TABS_DIALOG_NAME: StringName = &"QuillTabsNameDialog"
## Tabs menu entries get ids from these ranges.
const FILTER_ID_BASE: int = 1000
const LOAD_ID_BASE: int = 2000
const DELETE_SESSION_ID_BASE: int = 3000
## How many folders above the project are searched for .git.
const GIT_SEARCH_DEPTH: int = 4
#endregion

#region Breadcrumbs
const BREADCRUMBS_NAME: StringName = &"QuillBreadcrumbs"
const BREADCRUMB_REPARSE_SECONDS: float = 0.3
const BREADCRUMB_SEPARATOR: String = "›"
const BREADCRUMB_SEPARATOR_ALPHA: float = 0.5
#endregion

#region History
const MAX_HISTORY_ENTRIES: int = 50
const MAX_RECENT_FILES: int = 30
## Smaller caret moves update the current entry instead of adding one.
const MIN_JUMP_LINES: int = 10
const RECENT_FILES_KEY: String = "recent_files"
#endregion

#region TODO panel
## The tags searched for, and the colour of each.
const TODO_TAG_COLORS: Dictionary[String, Color] = {
	"TODO": Color(0.95, 0.8, 0.35),
	"FIXME": Color(1.0, 0.45, 0.4),
	"BUG": Color(1.0, 0.45, 0.4),
	"HACK": Color(1.0, 0.65, 0.3),
	"XXX": Color(1.0, 0.65, 0.3),
	"NOTE": Color(0.5, 0.75, 1.0),
}
#endregion

#region Split view and zen mode
const SPLIT_NAME: StringName = &"QuillSplitView"
const SPLIT_LAYOUT_KEY: String = "split_view"
const SPLIT_DRAFT_KEY: String = "split_draft"
const DROP_ZONE_NAME: String = "QuillDropZone"
const DROP_ZONE_SHARE: float = 0.25
const DROP_ZONE_ALPHA: float = 0.7
## Dashed outline of a drop zone, in unscaled pixels.
const DROP_OUTLINE_WIDTH: float = 2.0
const DROP_OUTLINE_DASH: float = 8.0
const DROP_OUTLINE_INSET: float = 4.0
const SPLIT_CONFIRM_NAME: StringName = &"QuillSplitCloseConfirm"
const SPLIT_PANE_NAME: StringName = &"QuillSplitPane"
const SPLIT_DISCARD_ACTION: StringName = &"discard"
## Theme items copied from the main editor so the pane looks the same.
const SPLIT_COPIED_COLORS: PackedStringArray = [
	"background_color", "font_color", "font_selected_color", "font_placeholder_color",
	"selection_color", "current_line_color", "caret_color", "word_highlighted_color",
	"search_result_color", "search_result_border_color", "line_number_color", "code_folding_color",
	"brace_mismatch_color", "bookmark_color", "line_length_guideline_color",
]
const SPLIT_COPIED_STYLEBOXES: PackedStringArray = ["normal", "focus"]
const SPLIT_COPIED_PROPERTIES: Array[StringName] = [
	&"gutters_draw_line_numbers", &"gutters_zero_pad_line_numbers", &"gutters_draw_fold_gutter",
	&"line_folding", &"indent_size", &"indent_use_spaces", &"indent_automatic",
	&"auto_brace_completion_enabled", &"auto_brace_completion_highlight_matching",
	&"highlight_current_line", &"highlight_all_occurrences", &"draw_tabs", &"draw_spaces",
	&"caret_blink", &"caret_blink_interval", &"scroll_smooth", &"wrap_mode", &"line_length_guidelines",
	&"delimiter_comments", &"delimiter_strings",
]
## Editor parts zen mode hides, by class name.
const ZEN_CLASSES_TO_HIDE: PackedStringArray = ["EditorTitleBar", "EditorSceneTabs", "EditorBottomPanel"]
#endregion

#region Indent guides
enum GuidelinesStyle { LINE, LINE_CLOSE }
enum GuidelinesOffset { LEFT = 0, MIDDLE, RIGHT }
enum RainbowMode { OFF, KEYWORD, DEPTH }

const INDENT_ROOT: StringName = SETTINGS_ROOT + &"IndentGuidelines/"
const INDENT_VERSION: StringName = SETTINGS_ROOT + &"_indent_version"
const INDENT_CURRENT_VERSION: int = 3

const GUIDELINES_DRAW: StringName = INDENT_ROOT + &"general/draw"
## Keep Godot's "Draw Tabs" markers visible alongside the guides (they're hidden otherwise).
const GUIDELINES_SHOW_TAB_MARKERS: StringName = INDENT_ROOT + &"general/show_tab_markers"
const GUIDELINES_COLOR: StringName = INDENT_ROOT + &"appearance/color"
const GUIDELINES_ACTIVE_COLOR: StringName = INDENT_ROOT + &"appearance/active_color"
const GUIDELINES_STYLE: StringName = INDENT_ROOT + &"appearance/style"
const GUIDELINES_DRAW_SIDE: StringName = INDENT_ROOT + &"appearance/draw_side"
const GUIDELINES_WIDTH: StringName = INDENT_ROOT + &"appearance/width"
const GUIDELINES_Y_OFFSET: StringName = INDENT_ROOT + &"appearance/y_offset"
const GUIDELINES_DRAW_ROOT_GUIDES: StringName = INDENT_ROOT + &"appearance/draw_root_guides"
const GUIDELINES_ACTIVE_WIDTH: StringName = INDENT_ROOT + &"appearance/active_width"
const GUIDELINES_KEEP_CARET: StringName = INDENT_ROOT + &"behavior/keep_caret"
const RAINBOW_MODE: StringName = INDENT_ROOT + &"rainbow/mode"
## Replaced by RAINBOW_MODE in settings version 3; only read when migrating.
const RAINBOW_ENABLED_OLD: StringName = INDENT_ROOT + &"rainbow/enabled"
const FOLDMARKS_DRAW: StringName = INDENT_ROOT + &"foldmarks/draw"
const FOLDMARKS_COLOR: StringName = INDENT_ROOT + &"foldmarks/color"
const FOLDMARKS_WIDTH: StringName = INDENT_ROOT + &"foldmarks/width"
const FOLDMARKS_X_OFFSET: StringName = INDENT_ROOT + &"foldmarks/x_offset"
const FOLDMARKS_Y_OFFSET: StringName = INDENT_ROOT + &"foldmarks/y_offset"
const COMPLETION_LINES: StringName = INDENT_ROOT + &"tweaks/completion_lines"
const COMPLETION_MAX_WIDTH: StringName = INDENT_ROOT + &"tweaks/completion_max_width"

## Old setting path -> new one, applied when the stored version is out of date.
const INDENT_RENAMES: Dictionary[String, String] = {
	"Quill/IndentGuidelines/guidelines/draw": "Quill/IndentGuidelines/general/draw",
	"Quill/IndentGuidelines/guidelines/color": "Quill/IndentGuidelines/appearance/color",
	"Quill/IndentGuidelines/guidelines/active_color": "Quill/IndentGuidelines/appearance/active_color",
	"Quill/IndentGuidelines/guidelines/style": "Quill/IndentGuidelines/appearance/style",
	"Quill/IndentGuidelines/guidelines/draw_side": "Quill/IndentGuidelines/appearance/draw_side",
	"Quill/IndentGuidelines/guidelines/width": "Quill/IndentGuidelines/appearance/width",
	"Quill/IndentGuidelines/guidelines/keep_caret": "Quill/IndentGuidelines/behavior/keep_caret",
	"Quill/IndentGuidelines/guidelines/y_offset": "Quill/IndentGuidelines/appearance/y_offset",
	"Quill/IndentGuidelines/guidelines/draw_root_guides": "Quill/IndentGuidelines/appearance/draw_root_guides",
}

const DEFAULT_DRAW_GUIDELINES: bool = true
const DEFAULT_SHOW_TAB_MARKERS: bool = false
const DEFAULT_GUIDELINE_COLOR: Color = Color(0.8, 0.8, 0.8, 0.3)
const DEFAULT_GUIDELINE_ACTIVE_COLOR: Color = Color(0.8, 0.8, 0.8, 0.55)
const DEFAULT_GUIDELINE_STYLE: GuidelinesStyle = GuidelinesStyle.LINE_CLOSE
const DEFAULT_GUIDELINE_SIDE: GuidelinesOffset = GuidelinesOffset.MIDDLE
const DEFAULT_GUIDELINE_WIDTH: float = 1.0
const DEFAULT_GUIDELINE_ACTIVE_WIDTH: float = 2.0
const DEFAULT_KEEP_CARET: bool = true
const DEFAULT_DRAW_ROOT_GUIDES: bool = false
const DEFAULT_DRAW_FOLDMARKS: bool = false
const DEFAULT_FOLDMARK_COLOR: Color = Color(0.9, 0.9, 0.9, 0.9)
const DEFAULT_FOLDMARK_WIDTH: float = 3.0
const DEFAULT_FOLDMARK_X_OFFSET: float = -3.0
const DEFAULT_COMPLETION_LINES: int = 7
const DEFAULT_COMPLETION_MAX_WIDTH: int = 50
const DEFAULT_RAINBOW_MODE: RainbowMode = RainbowMode.OFF
## Line positions shifted a bit in 4.4, so the vertical offsets depend on the version.
const VERSION_4_4: int = 0x040400
const VERSION_4_6: int = 0x040600
const GUIDELINE_Y_OFFSET_4_4: float = -2.0
const GUIDELINE_Y_OFFSET_OLD: float = -1.0
const FOLDMARK_Y_OFFSET_4_4: float = 0.0
const FOLDMARK_Y_OFFSET_OLD: float = 2.0

## Cycled through by nesting depth in RainbowMode.DEPTH.
const DEPTH_COLORS: Array[Color] = [
	Color(0.95, 0.75, 0.3),
	Color(0.85, 0.45, 0.85),
	Color(0.35, 0.7, 1.0),
	Color(0.4, 0.9, 0.55),
	Color(1.0, 0.5, 0.45),
	Color(0.4, 0.9, 0.9),
]
## Guide colour by the block's keyword in RainbowMode.KEYWORD.
const KEYWORD_COLORS: Dictionary[String, Color] = {
	"func": Color(1.0, 0.33, 0.33),
	"if": Color(0.33, 0.53, 1.0),
	"elif": Color(0.33, 0.53, 1.0),
	"else": Color(0.33, 0.53, 1.0),
	"for": Color(0.33, 1.0, 0.53),
	"while": Color(0.33, 1.0, 0.53),
	"match": Color(1.0, 0.67, 0.2),
	"class": Color(1.0, 1.0, 0.4),
	"class_name": Color(1.0, 1.0, 0.4),
	"enum": Color(0.33, 1.0, 1.0),
	"signal": Color(1.0, 0.4, 0.8),
	"var": Color(0.2, 0.8, 0.8),
	"const": Color(0.67, 0.67, 0.67),
	"extends": Color(0.67, 0.4, 1.0),
	"@export": Color(0.4, 0.87, 0.4),
	"@onready": Color(0.4, 0.87, 0.4),
}
## A caret on one of these lines also lights up the guide below it.
const SCOPE_KEYWORDS: PackedStringArray = [
	"func", "if", "elif", "else", "for", "while", "match", "class", "class_name", "enum", "signal",
]
const DEPTH_ACTIVE_ALPHA: float = 0.85
const INACTIVE_GUIDE_ALPHA: float = 0.35
const ACTIVE_BRIGHTEN: float = 1.6
const ACTIVE_ALPHA_BOOST: float = 1.8
const ACTIVE_MAX_ALPHA: float = 0.85
## Lines built past the bottom of the view so guides don't pop in while scrolling.
const GUIDE_LOOKAHEAD_LINES: int = 10
## How far a blank caret line looks for a neighbouring indent.
const BLANK_LINE_SCAN: int = 100
#endregion

#region Smooth caret
enum CaretMode { OFF, ALWAYS, EXPLICIT }
enum CaretMotion { EASE_OUT, GLIDE, TRAIL, SMOOTH }
enum CaretBlink { SOLID, FADE }

const CARET_ROOT: StringName = SETTINGS_ROOT + &"SmoothCaret/"
## Master switch. Off means Godot's own caret, whatever the other settings say.
const CARET_ENABLED: StringName = CARET_ROOT + &"enabled"
const CARET_MODE: StringName = CARET_ROOT + &"mode"
const CARET_MOTION: StringName = CARET_ROOT + &"motion"
const CARET_DURATION_MS: StringName = CARET_ROOT + &"duration_ms"
const CARET_SPEED: StringName = CARET_ROOT + &"speed"
const CARET_TYPING_DURATION_MS: StringName = CARET_ROOT + &"typing_duration_ms"
const CARET_BLINK_STYLE: StringName = CARET_ROOT + &"blink_style"
const CARET_SMOOTH_SCROLL: StringName = CARET_ROOT + &"smooth_scroll"

const DEFAULT_CARET_ENABLED: bool = true
const DEFAULT_CARET_MODE: CaretMode = CaretMode.ALWAYS
const DEFAULT_CARET_MOTION: CaretMotion = CaretMotion.SMOOTH
## Length of a Glide or Smooth move in seconds (the trail's head uses a bit less). VS Code uses 80ms.
const DEFAULT_CARET_DURATION: float = 0.08
## Catch-up rate for Ease out and for the trail's tail. Higher is snappier.
const DEFAULT_CARET_SPEED: float = 20.0
## Seconds for moves caused by editing. 0 keeps the caret stuck to the text.
const DEFAULT_CARET_TYPING_DURATION: float = 0.08
const DEFAULT_CARET_BLINK: CaretBlink = CaretBlink.SOLID
const DEFAULT_CARET_SMOOTH_SCROLL: bool = false

# Version 1 defaults -> [old, new], for _migrate.
const CARET_V1_DEFAULTS: Dictionary[StringName, Array] = {
	CARET_MOTION: [CaretMotion.GLIDE, DEFAULT_CARET_MOTION],
	CARET_DURATION_MS: [90, 80],
	CARET_TYPING_DURATION_MS: [0, 80],
	CARET_BLINK_STYLE: [CaretBlink.FADE, DEFAULT_CARET_BLINK],
	CARET_SMOOTH_SCROLL: [true, DEFAULT_CARET_SMOOTH_SCROLL],
}

const CARET_NAME: StringName = &"QuillSmoothCaret"
const CARET_SCROLL_SECONDS: float = 0.15
# Narrowest the drawn caret gets, before editor scale. VS Code's line caret is 2px.
const CARET_MIN_WIDTH: float = 2.0
const CARET_VERSION: StringName = CARET_ROOT + &"settings_version"
const CARET_CURRENT_VERSION: int = 2
## Frames to keep the old spot while Godot's draw cache catches up.
const CARET_HOLD_FRAMES: int = 2
const TRAIL_HEAD_DURATION_SCALE: float = 0.6
const MIN_BLINK_INTERVAL: float = 0.05
#endregion

#region Sticky scroll and change markers
const SCENE_USAGES_NAME: StringName = &"QuillSceneUsages"
const SCENE_USAGES_MAX_HEIGHT: float = 130.0
const SCENE_USAGES_LIMIT: int = 200
const PEEK_POPUP_NAME: String = "QuillPeekPopup"
const PEEK_SIZE: Vector2 = Vector2(640, 320)
const RENAME_DIALOG_NAME: String = "QuillRenameDialog"
const STICKY_NAME: StringName = &"QuillStickyScroll"
const STICKY_MAX_LINES: int = 5
## How far up to look for the enclosing blocks.
const STICKY_SCAN_LIMIT: int = 3000
const STICKY_NUMBER_PADDING: float = 6.0
const STICKY_BORDER_ALPHA: float = 0.25
const GIT_MARKERS_NAME: StringName = &"QuillGitMarkers"
const GIT_DIFF_DELAY_SECONDS: float = 0.3
const GIT_TIMEOUT_MS: int = 8000
const GIT_BAR_WIDTH: float = 3.0
const GIT_DELETED_WIDTH: float = 8.0
const GIT_DELETED_HEIGHT: float = 4.0
const GIT_HIT_WIDTH: float = 9.0
const GIT_ADDED_COLOR: Color = Color(0.36, 0.8, 0.4)
const GIT_CHANGED_COLOR: Color = Color(0.35, 0.6, 0.95)
const GIT_DELETED_COLOR: Color = Color(0.93, 0.35, 0.35)
#endregion
