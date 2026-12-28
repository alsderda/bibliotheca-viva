class_name Picker
extends Button
## A drop-down picker with the parts of OptionButton's API the pages use. Unlike
## OptionButton's, its list can be scrolled on a touch screen without picking the
## row the drag ends on (see TouchGate). Its width is capped to the window and long
## texts end in "…", so it never runs off a narrow screen.

signal item_selected(index: int)

## Widest the button gets, as a share of the window width.
const MAX_WIDTH_SHARE := 0.9

## The button's narrowest and widest width; between them it follows the text.
var width_range := Vector2(0, INF):
	set(value):
		width_range = value
		_refresh_width()
var _items: Array[String] = []
var _disabled := {}  # index -> true
var _selected := -1
var _popover: Popover = null


func _init() -> void:
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Once clipped, the minimum size no longer tracks the text, so the width
	# is pinned by hand in _refresh_width; without that the cap below would
	# never take effect inside an HFlowContainer.
	clip_text = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pressed.connect(_open)


func _ready() -> void:
	_refresh_chrome()
	if not get_viewport().size_changed.is_connected(_on_resized):
		get_viewport().size_changed.connect(_on_resized)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		_refresh_chrome()
		_refresh_width()
	elif what == NOTIFICATION_EXIT_TREE:
		# The list lives on the window root, so a page rebuild that frees this
		# picker would otherwise leave it open, pointing at nothing.
		_close_list()


## Popover doesn't follow its anchor, so a resize closes the list.
func _on_resized() -> void:
	_close_list()
	_refresh_width()


func _close_list() -> void:
	if is_instance_valid(_popover):
		var p := _popover
		_popover = null
		p.close()


func add_item(label: String) -> void:
	_items.append(label)
	if _selected == -1:
		_selected = 0
	_refresh()


func clear() -> void:
	_close_list()
	_items.clear()
	_disabled.clear()
	_selected = -1
	_refresh()


func set_item_disabled(index: int, value: bool) -> void:
	if value:
		_disabled[index] = true
	else:
		_disabled.erase(index)


func get_item_count() -> int:
	return _items.size()


func get_item_text(index: int) -> String:
	return _items[index] if index >= 0 and index < _items.size() else ""


## Shows [param index] as picked, without emitting item_selected (like OptionButton.select).
func select(index: int) -> void:
	if index < 0 or index >= _items.size():
		return
	_selected = index
	_refresh()


func get_selected() -> int:
	return _selected


func _refresh() -> void:
	text = _items[_selected] if _selected >= 0 and _selected < _items.size() else ""
	_refresh_width()


func _refresh_chrome() -> void:
	icon = Icons.get_icon("chev_down", UiTheme.TEXT, 18)


func _cap() -> float:
	var vp := get_viewport()
	if vp == null:
		return 0.0
	return vp.get_visible_rect().size.x * MAX_WIDTH_SHARE


func _refresh_width() -> void:
	if not is_inside_tree():
		return
	var cap := _cap()
	if cap <= 0.0:
		return
	custom_minimum_size.x = minf(clampf(_natural_width(text), width_range.x, width_range.y), cap)


func _natural_width(s: String) -> float:
	var w := 0.0
	if s != "":
		var font := get_theme_font("font")
		if font != null:
			w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
	var chrome := 0.0
	if has_theme_stylebox("normal"):
		var sb := get_theme_stylebox("normal")
		chrome += sb.content_margin_left + sb.content_margin_right
	if icon != null:
		chrome += icon.get_width() + get_theme_constant("h_separation")
	return w + chrome + 1.0


func _open() -> void:
	if _items.is_empty() or not is_inside_tree() or is_instance_valid(_popover):
		return
	var rows := []
	for i in _items.size():
		rows.append({"text": _items[i], "selected": i == _selected, "disabled": _disabled.has(i)})
	_popover = Popover.show_list(self, rows, _pick)
	_popover.tree_exited.connect(func(): _popover = null)


func _pick(index: int) -> void:
	_close_list()
	if index == _selected:
		return
	_selected = index
	_refresh()
	item_selected.emit(index)
