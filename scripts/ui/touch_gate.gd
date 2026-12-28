class_name TouchGate
extends Node
## Decides for the whole app whether a touch is a tap or a drag. Main has one, and
## it watches every button: a touch that moved further than the slop, or that caught
## a list still gliding, never presses anything.
##
## So anything tappable must be a Button (UI.tap_row for rows with rich content,
## Picker or Popover.show_list for lists of choices). Never pick on a raw press or
## release in gui_input, and don't use OptionButton, MenuButton or ItemList: they
## decide on their own, and pick the row a drag ends on. The self-test checks this.

var _touches := {}            # finger index -> where it went down
var _dragging := false        # the current touch is not a tap (any more)
var _pressed: Array = []      # buttons held down now
var _scrolling: Array = []    # ScrollContainers being dragged or gliding


## The same distance at which ScrollContainers start to scroll, so a touch is
## always one or the other.
static func slop() -> float:
	return float(ProjectSettings.get_setting("gui/common/default_scroll_deadzone"))


## Call for every node that enters the tree.
func watch(node: Node) -> void:
	if node is BaseButton:
		var down := _on_button_down.bind(node)
		if not node.button_down.is_connected(down):
			node.button_down.connect(down)
			node.button_up.connect(_on_button_up.bind(node))
	elif node is ScrollContainer:
		var started := _on_scroll_started.bind(node)
		if not node.scroll_started.is_connected(started):
			node.scroll_started.connect(started)
			node.scroll_ended.connect(_on_scroll_ended.bind(node))
	if node is Control:
		_let_scroll_through.call_deferred(node)  # after the builder has set it up


# Runs before the controls get the event, so a drag's release finds the button
# already let go.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		# Godot sends a touch as a mouse press first, and that one already stops
		# a gliding list, so this is the last moment to see it glide.
		if event.pressed and event.device == InputEvent.DEVICE_ID_EMULATION:
			_touches.clear()
			_dragging = _is_gliding_at(event.position)
		elif _dragging:
			_let_go()
	elif event is InputEventScreenTouch:
		if _dragging:
			_let_go()
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				_dragging = false
	elif event is InputEventScreenDrag:
		if _touches.has(event.index) and event.position.distance_to(_touches[event.index]) > slop():
			_dragging = true
		if _dragging:
			_let_go()


func _on_button_down(b: BaseButton) -> void:
	if not _pressed.has(b):
		_pressed.append(b)


func _on_button_up(b: BaseButton) -> void:
	_pressed.erase(b)


func _on_scroll_started(s: ScrollContainer) -> void:
	if not _scrolling.has(s):
		_scrolling.append(s)


func _on_scroll_ended(s: ScrollContainer) -> void:
	_scrolling.erase(s)


## Makes the held buttons forget their press. They stay in the list until button_up:
## a touch presses twice (as a mouse, then as a touch), with one button_down.
func _let_go() -> void:
	_pressed = _pressed.filter(func(b): return is_instance_valid(b))
	for b in _pressed:
		b.notification(Control.NOTIFICATION_SCROLL_BEGIN)


func _is_gliding_at(at: Vector2) -> bool:
	_scrolling = _scrolling.filter(func(s): return is_instance_valid(s))
	return _scrolling.any(func(s): return s.is_visible_in_tree() and s.get_global_rect().has_point(at))


# A ScrollContainer only drag-scrolls on touch when the touch reaches it, but
# buttons, panels and cards stop it first. Let those pass the touch up to the
# scroll instead. Text fields, sliders and selectable text keep their own drags.
func _let_scroll_through(node) -> void:  # untyped: the node may be freed by now
	if not is_instance_valid(node):
		return
	var c := node as Control
	if c.mouse_filter != Control.MOUSE_FILTER_STOP:
		return
	if c is ScrollContainer or c is LineEdit or c is TextEdit or c is Slider:
		return
	if c is RichTextLabel and (c as RichTextLabel).selection_enabled:
		return
	var p := c.get_parent()
	while p and not p is ScrollContainer:
		p = p.get_parent()
	if p:
		c.mouse_filter = Control.MOUSE_FILTER_PASS
