extends RefCounted
## Self-test checks for this area. `t` is the self-test node: call t.check(name, got, want) for each check.
## Plays real touches through the engine on every kind of tappable list: a tap picks, a drag never does.

## Ways to decide on a tap without TouchGate, and the files that may use each
## (none of those pick from a list).
const HAND_ROLLED := {
	"OptionButton.new": [],
	"MenuButton.new": [],
	"ItemList.new": [],
	"Tree.new": [],
	"ACTION_MODE_BUTTON_PRESS": [],
	"MOUSE_BUTTON_LEFT": [],
	"InputEventScreenTouch": ["touch_gate.gd", "reader_selection.gd", "reader_tts.gd", "book_card.gd"],
}

class FakeReader extends ReaderPage:
	var picked: Array
	func show_match(index: int, _paragraph: int, _from: int, _matched: String) -> void:
		picked.append(index)


var t: Node
var _box: Control


func run(test: Node) -> void:
	t = test
	_no_hand_rolled_taps()
	# Headless has no touch screen, and ScrollContainers ignore drags without one.
	var before := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	_box = Panel.new()
	_box.size = Vector2(400, 300)
	t.get_tree().root.add_child(_box)
	await _button_list()
	await _short_list()
	await _search_results()
	await _picker_list()
	await _tag_chips()
	_box.queue_free()
	Input.emulate_touch_from_mouse = before


func _no_hand_rolled_taps() -> void:
	var files := PackedStringArray()
	t._find_scripts("res://scripts/ui", files)
	var found := []
	for path in files:
		var code := FileAccess.get_file_as_string(path)
		for word in HAND_ROLLED:
			if code.contains(word) and not HAND_ROLLED[word].has(path.get_file()):
				found.append("%s in %s" % [word, path])
	t.check("no list decides on taps by itself (see touch_gate.gd)", found, [])


func _button_list() -> void:
	var picked := []
	var list := UI.vbox(0)  # no gaps, so every tap is on a row
	for i in 60:
		var b := UI.button("Row %d" % i, "", "", func(): picked.append(i))
		b.custom_minimum_size.y = 40
		list.add_child(b)
	var sc := await _show(list)
	await _gestures("button list", sc, picked)

	# A touch that only stops a gliding list is no tap either.
	sc.scroll_vertical = 0
	await _swipe(Vector2(100, 250), Vector2(0, -160), false)
	var at := sc.scroll_vertical
	await _frames(2)
	t.check("a flicked list glides on", sc.scroll_vertical > at, true)
	await _tap(Vector2(100, 150))
	t.check("a touch that stops a gliding list picks nothing", picked, [])
	at = sc.scroll_vertical
	await _frames(3)
	t.check("and the list has stopped", sc.scroll_vertical, at)
	await _tap(Vector2(100, 150))
	t.check("the next tap picks again", picked.size(), 1)
	picked.clear()

	await _touch(0, Vector2(100, 250), true)
	await _touch(1, Vector2(200, 150), true)
	await _move(0, Vector2(100, 250), Vector2(0, -60))
	await _touch(1, Vector2(200, 150), false)
	await _touch(0, Vector2(100, 190), false)
	t.check("a second finger during a drag picks nothing", picked, [])


## Too short to scroll, so no ScrollContainer ever cancels the press.
func _short_list() -> void:
	var picked := []
	var b := UI.button("Only row", "", "", func(): picked.append(0))
	b.custom_minimum_size.y = 200
	await _show(b)
	await _swipe(Vector2(100, 150), Vector2(0, -60))
	t.check("a drag on a list too short to scroll picks nothing", picked, [])
	await _tap(Vector2(100, 150))
	t.check("a tap on it picks", picked, [0])


func _search_results() -> void:
	var picked := []
	var reader := FakeReader.new()
	reader.picked = picked
	var view := SearchView.new(reader)
	var list := UI.vbox(4)
	for i in 40:
		list.add_child(view._result_row(i, 0, Vector2i(0, 5), "Alder grove in the evening light.", "ffffff"))
	var sc := await _show(list)
	await _gestures("search results", sc, picked)
	view.free()
	reader.free()


func _picker_list() -> void:
	var picked := []
	var pick := Picker.new()
	for i in 80:
		pick.add_item("Item %d" % i)
	pick.select(60)
	pick.item_selected.connect(func(i): picked.append(i))
	await _show(pick)
	pick._open()
	await _frames(6)
	var sc := pick._popover.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	t.check("a tall picker opens at the picked row", sc.scroll_vertical > 0, true)
	sc.scroll_vertical = 0
	await _frames(2)
	await _gestures("picker", sc, picked)
	t.check("picking closes the picker's list", is_instance_valid(pick._popover), false)


func _tag_chips() -> void:
	var edit := LineEdit.new()
	var suggest := TagSuggest.attach(edit, func(): return [["Water", "Fire", "Earth"], []])
	suggest.only_while_focused = true
	await _show(UI.vbox(4, [edit, suggest]))
	edit.grab_focus()
	await _frames(3)
	var chip := suggest.find_children("*", "Button", true, false)[0] as Button
	await _swipe(chip.get_global_rect().get_center(), Vector2(0, 40))
	t.check("a drag starting on a tag chip adds no tag", edit.text, "")
	var tag := chip.text
	await _tap(chip.get_global_rect().get_center())
	t.check("a tap on a tag chip adds it", edit.text, tag + ", ")
	if DisplayServer.get_name() == "headless":
		return  # nothing is ever hovered there, so no mouse click lands
	edit.text = ""
	edit.release_focus()
	edit.grab_focus()
	await _frames(3)
	chip = suggest.find_children("*", "Button", true, false)[0] as Button
	await _click(chip.get_global_rect().get_center())
	t.check("so does a mouse click", edit.text, tag + ", ")


# --- gestures ----------------------------------------------------------------

## Scrolls, drags sideways and taps on a scrollable list that adds to `picked`.
func _gestures(what: String, sc: ScrollContainer, picked: Array) -> void:
	var mid := sc.get_global_rect().get_center()
	await _swipe(mid, Vector2(0, -80))
	t.check("%s: a drag scrolls" % what, sc.scroll_vertical > 20, true)
	t.check("%s: a drag picks nothing" % what, picked, [])
	# Ends on the row it started on, where a plain button would count a press.
	await _swipe(mid, Vector2(0, -12))
	await _swipe(mid, Vector2(40, 0))
	t.check("%s: short and sideways drags pick nothing" % what, picked, [])
	await _tap(mid, Vector2(3, 2))
	t.check("%s: a slightly shaky tap picks one" % what, picked.size(), 1)
	picked.clear()


## Shows `content` alone in a scroll box at the window's top left.
func _show(content: Control) -> ScrollContainer:
	UI.clear(_box)
	var sc := UI.scroll(content)
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.add_child(sc)
	await _frames(3)
	return sc


func _swipe(from: Vector2, by: Vector2, hold := true) -> void:
	await _touch(0, from, true)
	await _move(0, from, by)
	if hold:  # a finger that rests before it lifts leaves no glide
		await t.get_tree().create_timer(0.3).timeout
	await _touch(0, from + by, false)


func _tap(at: Vector2, shake := Vector2.ZERO) -> void:
	await _touch(0, at, true)
	if shake != Vector2.ZERO:
		await _move(0, at, shake)
	await _touch(0, at + shake, false)
	await _frames(2)


func _move(finger: int, from: Vector2, by: Vector2) -> void:
	const STEPS := 4
	for i in STEPS:
		var e := InputEventScreenDrag.new()
		e.index = finger
		e.position = _px(from + by * (i + 1) / STEPS)
		e.relative = _px(by / STEPS)
		await _send(e)


func _touch(finger: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = _px(at)
	e.pressed = down
	await _send(e)


func _click(at: Vector2) -> void:
	Input.emulate_touch_from_mouse = false
	var move := InputEventMouseMotion.new()
	move.position = _px(at)
	await _send(move)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = _px(at)
		e.pressed = down
		await _send(e)
	await _frames(2)
	Input.emulate_touch_from_mouse = true


## Window pixels for a point in the UI's own units.
func _px(v: Vector2) -> Vector2:
	return v * t.get_window().content_scale_factor


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await t.get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await t.get_tree().process_frame
