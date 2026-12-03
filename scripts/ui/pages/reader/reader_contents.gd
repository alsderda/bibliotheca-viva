class_name ReaderContents
extends RefCounted
## The reader's Contents tab: the book's chapter list, split into collapsible groups when
## it is long. The ReaderPage keeps the tabs and the text view; this helper builds its own
## view and reads the page's book and chapter.

var page: ReaderPage
var view: Control
var list: VBoxContainer
var scroll: ScrollContainer
var open_groups := {}  # start index -> true for each expanded group
var _contents_book := ""  # book id open_groups belongs to

## Menu item ids for the Volumes button menu and the volume right-click menus.
const MENU_DETECT := 1
const MENU_START_HERE := 2
const MENU_REMOVE_ALL := 3
const MENU_START := 11
const MENU_RENAME := 12
const MENU_REMOVE := 13


func _init(p: ReaderPage) -> void:
	page = p


func build_view() -> void:
	list = UI.vbox(2)
	scroll = UI.scroll(UI.margin(list, 0, 20, 0, 40))
	view = UI.margin(scroll, 8 if page.compact else 24, 0, 8 if page.compact else 24, 0)
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.hide()
	page.add_child(view)


func build() -> void:
	UI.clear(list)
	var head := UI.hbox(10)
	head.add_child(UI.label("%d chapters" % page.book.chapters.size(), "H2"))
	if page.book.kind == "web":
		var cached := Library.cached_count(page.book.id)
		head.add_child(UI.chip("%d downloaded" % cached))
		head.add_child(UI.spacer())
		var check := UI.button("" if page.compact else "Check for new", "refresh", "", page._refresh_book)
		check.tooltip_text = "Check for new chapters"
		head.add_child(check)
	var vols := UI.button("" if page.compact else "Volumes", "list", "", Callable())
	vols.tooltip_text = "Volume options"
	vols.pressed.connect(_show_volumes_menu.bind(vols))
	head.add_child(vols)
	list.add_child(UI.margin(head, 6 if page.compact else 12, 0, 6 if page.compact else 12, 12))
	if page.book.get("id", "") != _contents_book:
		_contents_book = page.book.get("id", "")
		open_groups.clear()
	var groups := BookGroups.for_book(page.book, int(Settings.get_value("contents_group_size")))
	if groups.is_empty():
		for i in page.book.chapters.size():
			list.add_child(_chapter_button(i))
		return
	for g in groups:
		if int(g.start) <= page.chapter and page.chapter < int(g.end):
			open_groups[int(g.start)] = true
	for g in groups:
		var box := UI.vbox(2)
		if open_groups.has(int(g.start)):
			_fill_group(box, int(g.start), int(g.end))
		else:
			box.hide()
		list.add_child(_group_header(g, box))
		list.add_child(box)


## One Contents chapter row: the title, muted once read, with a download badge for web books.
func _chapter_button(i: int) -> Button:
	var ch: Dictionary = page.book.chapters[i]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size.y = 44
	var current_ch: bool = i == page.chapter
	var pad := Vector4(14, 10, 14, 10)
	b.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.ACCENT_DIM if current_ch else Color.TRANSPARENT, 8, Color.TRANSPARENT, 0, pad))
	b.add_theme_stylebox_override("hover", UiTheme.box(UiTheme.SURFACE_2, 8, Color.TRANSPARENT, 0, pad))
	b.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.SURFACE_3, 8, Color.TRANSPARENT, 0, pad))
	b.add_theme_color_override("font_color", UiTheme.TEXT if (current_ch or i > page.book.progress.chapter or page.book.last_read == 0) else UiTheme.MUTED)
	b.text = "%d.   %s" % [i + 1, ch.title]
	if page.book.kind == "web":
		var have := Library.has_chapter(page.book.id, i)
		b.icon = Icons.get_icon("check" if have else "download", UiTheme.GOOD if have else UiTheme.FAINT, 16)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.tooltip_text = "Downloaded" if have else "Not downloaded yet"
	b.pressed.connect(func(): page.go_to_chapter(i); page.main.pages.reader.select_tab(0); page.header_changed.emit())
	b.gui_input.connect(_on_chapter_input.bind(i, b))
	return b


func _on_chapter_input(e: InputEvent, i: int, b: Button) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		_show_volume_menu(i, b.get_global_mouse_position())


## A Contents group header: the group's label and chapter count, with a chevron
## showing whether its chapter list (built lazily) is expanded.
func _group_header(g: Dictionary, box: VBoxContainer) -> Button:
	var start := int(g.start)
	var end := int(g.end)
	var n := end - start
	var b := Button.new()
	b.set_meta("group_start", start)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size.y = 44
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := Vector4(14, 10, 14, 10)
	b.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.SURFACE, 8, Color.TRANSPARENT, 0, pad))
	b.add_theme_stylebox_override("hover", UiTheme.box(UiTheme.SURFACE_2, 8, Color.TRANSPARENT, 0, pad))
	b.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.SURFACE_3, 8, Color.TRANSPARENT, 0, pad))
	b.add_theme_font_override("font", UiTheme.sans_semibold)
	b.add_theme_color_override("font_color", UiTheme.TEXT)
	b.text = "%s  ·  %d %s" % [g.label, n, "chapter" if n == 1 else "chapters"]
	b.icon = Icons.get_icon("chev_down" if open_groups.has(start) else "chev_right", UiTheme.MUTED, 18)
	b.pressed.connect(func(): _toggle_group(b, box, start, end))
	if bool(g.get("manual", false)):
		b.gui_input.connect(_on_header_input.bind(start, b))
	return b


func _on_header_input(e: InputEvent, start: int, b: Button) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		_show_volume_menu(start, b.get_global_mouse_position())


## Opens or closes a Contents group in place, so the list keeps its scroll position.
func _toggle_group(header: Button, box: VBoxContainer, start: int, end: int) -> void:
	if open_groups.has(start):
		open_groups.erase(start)
		box.hide()
		header.icon = Icons.get_icon("chev_right", UiTheme.MUTED, 18)
	else:
		open_groups[start] = true
		_fill_group(box, start, end)
		box.show()
		header.icon = Icons.get_icon("chev_down", UiTheme.MUTED, 18)


## Builds a group's chapter rows the first time it is shown, so opening
## Contents stays fast even with thousands of chapters.
func _fill_group(box: VBoxContainer, start: int, end: int) -> void:
	if box.get_child_count() > 0:
		return
	for i in range(start, end):
		box.add_child(_chapter_button(i))


## The header's Volumes menu: finding volumes in the chapter titles, starting
## one at the current chapter, or clearing all hand-marked volumes.
func _show_volumes_menu(btn: Button) -> void:
	var menu := PopupMenu.new()
	menu.add_check_item("Find volumes in chapter titles", MENU_DETECT)
	menu.set_item_checked(menu.get_item_index(MENU_DETECT), bool(page.book.get("volume_detect", true)))
	menu.add_item("Start a volume at chapter %d…" % (page.chapter + 1), MENU_START_HERE)
	if not Array(page.book.get("volumes", [])).is_empty():
		menu.add_separator()
		menu.add_item("Remove all hand-made volumes…", MENU_REMOVE_ALL)
	page.add_child(menu)
	menu.id_pressed.connect(_on_volumes_menu)
	menu.popup_hide.connect(menu.queue_free)
	var r := btn.get_global_rect()
	menu.position = Vector2i((r.position + Vector2(0, r.size.y + 4)) * page.get_window().content_scale_factor)
	menu.popup()


func _on_volumes_menu(id: int) -> void:
	match id:
		MENU_DETECT:
			Library.set_volume_detect(page.book.get("id", ""), not bool(page.book.get("volume_detect", true)))
			_after_volumes_changed()
		MENU_START_HERE:
			_ask_volume_name(page.chapter)
		MENU_REMOVE_ALL:
			ConfirmDialog.open(page.main, {
				"title": "Remove all hand-made volumes?", "icon": "trash",
				"text": "The chapters stay; only the volume starts you marked go away.",
				"confirm": "Remove all", "confirm_icon": "trash", "danger": true,
			}, _remove_all_volumes)


## Right-click menu for a chapter row, or for a hand-made volume's header:
## renames or removes the volume start there, or starts one.
func _show_volume_menu(i: int, at: Vector2) -> void:
	var menu := PopupMenu.new()
	if _volume_start_at(i).is_empty():
		menu.add_item("Start a volume here…", MENU_START)
	else:
		menu.add_item("Rename volume…", MENU_RENAME)
		menu.add_item("Remove volume start", MENU_REMOVE)
	page.add_child(menu)
	menu.id_pressed.connect(_on_volume_menu.bind(i))
	menu.popup_hide.connect(menu.queue_free)
	menu.position = Vector2i(at * page.get_window().content_scale_factor)
	menu.popup()


func _on_volume_menu(id: int, i: int) -> void:
	match id:
		MENU_START, MENU_RENAME:
			_ask_volume_name(i)
		MENU_REMOVE:
			var book_id: String = page.book.get("id", "")
			Library.remove_volume_start(book_id, i)
			_after_volumes_changed()
			page.main.toast("Volume start removed.", "info")


## Asks for a volume's name (empty means the automatic "Volume N" label), then
## starts one at [param chapter] or renames the start already there.
func _ask_volume_name(chapter: int) -> void:
	var old := _volume_start_at(chapter)
	var book_id: String = page.book.get("id", "")
	ConfirmDialog.open(page.main, {
		"title": "Rename volume" if not old.is_empty() else "Start a volume at chapter %d" % (chapter + 1),
		"icon": "pencil" if not old.is_empty() else "list",
		"text": "An empty name shows as “Volume N”.",
		"input": str(old.get("name", "")), "input_hint": "Name (optional)",
		"confirm": "Save" if not old.is_empty() else "Add volume", "confirm_icon": "check",
	}, func(typed: String):
		if page.book.get("id", "") != book_id:
			return
		Library.add_volume_start(book_id, chapter, typed)
		_after_volumes_changed()
		page.main.toast("Volume renamed." if not old.is_empty() else "Volume starts at chapter %d." % (chapter + 1), "ok"))


func _remove_all_volumes() -> void:
	var book_id: String = page.book.get("id", "")
	for v in Array(page.book.get("volumes", [])).duplicate():
		Library.remove_volume_start(book_id, int(v.get("chapter", -1)))
	_after_volumes_changed()
	page.main.toast("Hand-made volumes removed.", "info")


## The hand-marked volume start at [param chapter], or {}.
func _volume_start_at(chapter: int) -> Dictionary:
	for v in page.book.get("volumes", []):
		if v is Dictionary and int(v.get("chapter", -1)) == chapter:
			return v
	return {}


## Refreshes the book and rebuilds the list in place, keeping its scroll
## position; the group with the current chapter expands again by itself.
## The reader doesn't rebuild Contents on book changes, so volume edits call
## this themselves.
func _after_volumes_changed() -> void:
	var fresh := Library.get_book(page.book.get("id", ""))
	if fresh.is_empty():
		return
	page.book = fresh
	open_groups.clear()
	var sv := 0
	if scroll != null:
		sv = scroll.scroll_vertical
	build()
	if scroll != null:
		scroll.set_deferred("scroll_vertical", sv)
