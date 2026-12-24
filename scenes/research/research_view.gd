class_name ResearchView
extends Control
## Research screen (GDD §6.1): era tabs (era map), the tree of the selected
## era, and a details panel with cost, effects and the research action.
## Reads [GameModel] and calls [method GameModel.purchase]; no rules here.

signal closed

const CELL: Vector2 = Vector2(225, 100)
const MARGIN: Vector2 = Vector2(30, 30)
const REFRESH_SEC: float = 0.25
## Tree zoom (GDD §14.2: the tree can be zoomed and panned, also by touch).
const ZOOM_MIN: float = 0.6
const ZOOM_MAX: float = 1.5
const ZOOM_STEP: float = 1.12

var model: GameModel
var palette: Dictionary = {}

var _era_id: String = ""
var _selected: String = ""
var _tabs: HBoxContainer
var _tabs_scroll: ScrollContainer
var _scroll: ScrollContainer
var _canvas: Control
var _holder: Control
var _canvas_size: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _touches: Dictionary = {} ## index -> position, for pinch zoom
var _pinch_distance: float = 0.0
var _buttons: Dictionary = {} ## node id -> ResearchNodeButton
var _details: VBoxContainer
var _body: HBoxContainer
var _map: EraMap
var _map_button: Button
var _zoom_buttons: Array[Button] = []
var _refresh_timer: float = 0.0
var _dirty: bool = true


func _init(p_model: GameModel, p_palette: Dictionary) -> void:
	model = p_model
	palette = p_palette


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(palette["bg"], 0.88)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -16
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	var title := Label.new()
	title.text = "research.title"
	title.theme_type_variation = "SubtitleLabel"
	top.add_child(title)
	_map_button = Button.new()
	_map_button.name = "MapButton"
	_map_button.text = "research.map"
	_map_button.pressed.connect(toggle_map)
	top.add_child(_map_button)
	# Nine and more eras do not fit in one row: the era tabs scroll sideways.
	_tabs_scroll = ScrollContainer.new()
	_tabs_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs_scroll.custom_minimum_size = Vector2(0, 48)
	top.add_child(_tabs_scroll)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	_tabs_scroll.add_child(_tabs)
	for step: int in [-1, 1]:
		var zb := Button.new()
		zb.name = "ZoomOut" if step < 0 else "ZoomIn"
		zb.text = "−" if step < 0 else "+"
		zb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		zb.tooltip_text = "research.zoom_tip"
		zb.custom_minimum_size = Vector2(46, 46)
		zb.pressed.connect(zoom_by.bind(ZOOM_STEP if step > 0 else 1.0 / ZOOM_STEP))
		top.add_child(zb)
		_zoom_buttons.append(zb)
	var close := Button.new()
	close.text = "research.close"
	close.pressed.connect(func() -> void: closed.emit())
	top.add_child(close)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)
	_body = body
	_map = EraMap.new(model, palette)
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.visible = false
	_map.era_picked.connect(_on_map_era_picked)
	_map.node_picked.connect(show_node)
	root.add_child(_map)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_scroll)
	_scroll.gui_input.connect(_on_tree_input)
	# The scroll area sizes itself to the holder; the canvas inside is scaled.
	_holder = Control.new()
	_holder.name = "TreeHolder"
	_scroll.add_child(_holder)
	_canvas = Control.new()
	_canvas.draw.connect(_draw_links)
	_holder.add_child(_canvas)

	var details_panel := PanelContainer.new()
	details_panel.custom_minimum_size = Vector2(380, 0)
	body.add_child(details_panel)
	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_panel.add_child(details_scroll)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 10)
	details_scroll.add_child(_details)

	model.resources_changed.connect(_mark_dirty)
	model.research_completed.connect(_on_research_completed)
	LocalizationManager.locale_changed.connect(_on_locale_changed)

	_era_id = model.current_era()
	_rebuild_tabs()
	_build_tree()
	_select_default()


func _process(delta: float) -> void:
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		# Production changes affordability continuously; refresh a few times a second.
		_refresh_timer = REFRESH_SEC
		_dirty = true
	if _dirty:
		_dirty = false
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _map.visible:
			toggle_map()
		else:
			closed.emit()
	elif event is InputEventKey and (event as InputEventKey).pressed:
		match (event as InputEventKey).physical_keycode:
			KEY_EQUAL, KEY_KP_ADD:
				get_viewport().set_input_as_handled()
				zoom_by(ZOOM_STEP)
			KEY_MINUS, KEY_KP_SUBTRACT:
				get_viewport().set_input_as_handled()
				zoom_by(1.0 / ZOOM_STEP)


## Multiplies the tree zoom by [param factor], within limits.
func zoom_by(factor: float) -> void:
	set_zoom(_zoom * factor)


func set_zoom(value: float) -> void:
	_zoom = clampf(value, ZOOM_MIN, ZOOM_MAX)
	_apply_zoom()


func zoom() -> float:
	return _zoom


func _apply_zoom() -> void:
	_canvas.size = _canvas_size
	_canvas.scale = Vector2.ONE * _zoom
	_holder.custom_minimum_size = _canvas_size * _zoom


## Ctrl + wheel, trackpad pinch and two-finger pinch zoom the tree; plain
## wheel and one-finger drag keep scrolling.
func _on_tree_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.ctrl_pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_by(ZOOM_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP)
		_scroll.accept_event()
	elif event is InputEventMagnifyGesture:
		zoom_by((event as InputEventMagnifyGesture).factor)
		_scroll.accept_event()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		_pinch_distance = _current_pinch()
	elif event is InputEventScreenDrag and _touches.size() >= 2:
		var sd: InputEventScreenDrag = event
		_touches[sd.index] = sd.position
		var d := _current_pinch()
		if _pinch_distance > 0.0 and d > 0.0:
			zoom_by(d / _pinch_distance)
		_pinch_distance = d
		_scroll.accept_event()


func _current_pinch() -> float:
	if _touches.size() < 2:
		return 0.0
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _on_research_completed(_id: String, _level: int) -> void:
	_rebuild_tabs()
	_mark_dirty()


func _on_locale_changed(_code: String) -> void:
	_rebuild_tabs()
	_mark_dirty()


func select_node(node_id: String) -> void:
	_selected = node_id
	_mark_dirty()


# --- Era map and search --------------------------------------------------------------

func toggle_map() -> void:
	_map.visible = not _map.visible
	_body.visible = not _map.visible
	# The tabs and zoom belong to the tree; the empty tab strip keeps the layout.
	_tabs.visible = not _map.visible
	for zb in _zoom_buttons:
		zb.visible = not _map.visible
	_map_button.text = "research.back_to_tree" if _map.visible else "research.map"
	if _map.visible:
		_map.refresh()
		if not DisplayServer.is_touchscreen_available():
			_map.focus_search()


func is_map_open() -> bool:
	return _map.visible


## Opens the tree at [param node_id], wherever it is.
func show_node(node_id: String) -> void:
	if _map.visible:
		toggle_map()
	_switch_era(str(model.content.node(node_id).get("era_id", "")))
	select_node(node_id)
	_scroll_to_selected.call_deferred()


func _on_map_era_picked(era_id: String) -> void:
	toggle_map()
	_switch_era(era_id)


func _scroll_to_selected() -> void:
	var btn: ResearchNodeButton = _buttons.get(_selected)
	if btn == null:
		return
	await get_tree().process_frame # the scroll area learns the new tree's size
	if is_instance_valid(btn):
		var center := (btn.position + btn.size * 0.5) * _zoom
		_scroll.scroll_horizontal = int(center.x - _scroll.size.x * 0.5)
		_scroll.scroll_vertical = int(center.y - _scroll.size.y * 0.5)


# --- Tabs (era map) ------------------------------------------------------------------

func _rebuild_tabs() -> void:
	for c in _tabs.get_children():
		c.queue_free()
	var shown_locked := false
	for era_id in model.content.era_ids():
		var unlocked := model.is_era_unlocked(era_id)
		if not unlocked and shown_locked:
			break
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = era_id == _era_id
		b.text = tr(StringName(model.content.name_key("era", era_id))) if unlocked else tr(&"research.unknown")
		b.disabled = not unlocked
		if not unlocked:
			b.tooltip_text = tr(&"research.era_locked")
			shown_locked = true
		b.pressed.connect(_switch_era.bind(era_id))
		_tabs.add_child(b)
		if era_id == _era_id:
			_scroll_tab_into_view.call_deferred(b)


func _scroll_tab_into_view(tab: Button) -> void:
	if is_instance_valid(tab):
		_tabs_scroll.ensure_control_visible(tab)


func _switch_era(era_id: String) -> void:
	_era_id = era_id
	_rebuild_tabs()
	_build_tree()
	_select_default()


# --- Tree --------------------------------------------------------------------------

func _build_tree() -> void:
	for c in _canvas.get_children():
		c.queue_free()
	_buttons = {}
	var max_pos := Vector2.ZERO
	for node_id in model.content.nodes_in_era(_era_id):
		var def := model.content.node(node_id)
		var cell := _cell_of(def)
		var btn := ResearchNodeButton.new()
		btn.setup(node_id, str(def.get("category", "")) == "key", palette)
		btn.position = MARGIN + cell * CELL * SettingsManager.text_scale
		btn.pressed.connect(select_node.bind(node_id))
		_canvas.add_child(btn)
		_buttons[node_id] = btn
		max_pos = max_pos.max(btn.position + ResearchNodeButton.node_size())
	_canvas_size = max_pos + MARGIN
	_apply_zoom()
	_mark_dirty()


func _select_default() -> void:
	# Prefer something the player can research right now, else the first node.
	var nodes := model.content.nodes_in_era(_era_id)
	_selected = nodes[0] if not nodes.is_empty() else ""
	for id in nodes:
		if model.node_state(id) == GameModel.NodeState.AVAILABLE:
			_selected = id
			break
	_mark_dirty()


func _cell_of(def: Dictionary) -> Vector2:
	var pos: Variant = def.get("position", [0, 0])
	if typeof(pos) == TYPE_ARRAY and (pos as Array).size() == 2:
		return Vector2(float(pos[0]), float(pos[1]))
	return Vector2(float(def.get("display_order", 0)), 0.0)


func _draw_links() -> void:
	for node_id: String in _buttons:
		var to_btn: ResearchNodeButton = _buttons[node_id]
		var def := model.content.node(node_id)
		var pres: Array = (def.get("prerequisites", []) as Array).duplicate()
		pres.append_array(def.get("prerequisites_any", []))
		for pre: Variant in pres:
			if not _buttons.has(pre):
				continue
			var from_btn: ResearchNodeButton = _buttons[pre]
			var a := from_btn.position + Vector2(ResearchNodeButton.node_size().x, ResearchNodeButton.node_size().y * 0.5)
			var b := to_btn.position + Vector2(0, ResearchNodeButton.node_size().y * 0.5)
			var done := model.level(str(pre)) > 0
			var color: Color = Color(palette["accent_alt"], 0.8) if done else Color(palette["text_dim"], 0.35)
			var mid := (a.x + b.x) * 0.5
			_canvas.draw_polyline(PackedVector2Array([a, Vector2(mid, a.y), Vector2(mid, b.y), b]), color, 2.0, true)


func _mark_dirty() -> void:
	_dirty = true


func _refresh() -> void:
	for node_id: String in _buttons:
		var btn: ResearchNodeButton = _buttons[node_id]
		var state := model.node_state(node_id)
		var look := ResearchNodeButton.Look.LOCKED
		match state:
			GameModel.NodeState.EXCLUDED:
				look = ResearchNodeButton.Look.EXCLUDED
			GameModel.NodeState.MAXED:
				look = ResearchNodeButton.Look.DONE
			GameModel.NodeState.AVAILABLE:
				if model.level(node_id) > 0 and not model.can_afford(node_id):
					look = ResearchNodeButton.Look.DONE
				else:
					look = ResearchNodeButton.Look.AFFORDABLE if model.can_afford(node_id) else ResearchNodeButton.Look.UNAFFORDABLE
		var subtitle := ""
		if model.max_level(node_id) > 1:
			subtitle = tr(&"research.level").format({"level": model.level(node_id), "max": model.max_level(node_id)})
		btn.update_view(tr(StringName(model.content.name_key("node", node_id))), subtitle, look, node_id == _selected)
	_canvas.queue_redraw()
	_refresh_details()


# --- Details -----------------------------------------------------------------------

var _details_key: String = ""
var _cost_lines: Array[Dictionary] = [] ## {label: Label, resource: String, amount: BigNumber}
var _eta_label: Label
var _buy_button: Button


## Rebuilds the panel only when the selection or its state changes; amounts,
## ETA and the button are updated in place so the button is never recreated
## under the cursor.
func _refresh_details() -> void:
	var key := "%s|%d|%d|%s" % [_selected, model.node_state(_selected) if not _selected.is_empty() else -1,
		model.level(_selected), TranslationServer.get_locale()]
	if key != _details_key:
		_details_key = key
		_build_details()
	_update_details()


func _build_details() -> void:
	for c in _details.get_children():
		c.queue_free()
	_cost_lines = []
	_eta_label = null
	_buy_button = null
	if _selected.is_empty():
		_details.add_child(_label(tr(&"research.select_hint"), "DimLabel"))
		return
	var def := model.content.node(_selected)
	var state := model.node_state(_selected)
	var repeatable := model.max_level(_selected) > 1

	_details.add_child(_label(tr(StringName(str(def.get("name_key", "")))), "SubtitleLabel"))
	var category := str(def.get("category", ""))
	var cat_label := _label(tr(StringName("category." + category)), "DimLabel")
	if category == "key":
		cat_label.add_theme_color_override("font_color", ResearchNodeButton.KEY_COLOR)
	_details.add_child(cat_label)
	_details.add_child(_label(tr(StringName(str(def.get("desc_key", ""))))))
	if def.has("exclusive_group"):
		var note := _label(tr(&"effect.exclusive"), "DimLabel")
		note.add_theme_color_override("font_color", ResearchNodeButton.KEY_COLOR)
		_details.add_child(note)
	if repeatable:
		_details.add_child(_label(tr(&"research.level").format({
			"level": model.level(_selected), "max": model.max_level(_selected)}), "DimLabel"))

	_details.add_child(_label(tr(&"research.effects"), "DimLabel"))
	var effects: Array = def.get("effects", [])
	for effect_v: Variant in effects:
		var effect: Dictionary = effect_v
		# "Changes the world" adds nothing when other effects are listed.
		if str(effect.get("type", "")) == "world_flag" and effects.size() > 1:
			continue
		_details.add_child(_label("• " + EffectText.describe(effect, model.content, self, repeatable)))

	if state == GameModel.NodeState.MAXED:
		_details.add_child(_label(tr(&"research.maxed") if repeatable else tr(&"research.completed"), "ValueLabel"))
		return

	if state == GameModel.NodeState.EXCLUDED:
		_details.add_child(_label(tr(&"research.excluded"), "DimLabel"))
		return

	if state == GameModel.NodeState.LOCKED:
		var missing := PackedStringArray()
		for pre: Variant in def.get("prerequisites", []):
			if model.level(str(pre)) <= 0:
				missing.append(tr(StringName(model.content.name_key("node", str(pre)))))
		var any_names := PackedStringArray()
		var any_met := false
		for pre: Variant in def.get("prerequisites_any", []):
			any_names.append(tr(StringName(model.content.name_key("node", str(pre)))))
			any_met = any_met or model.level(str(pre)) > 0
		if not model.is_era_unlocked(str(def.get("era_id", ""))):
			_details.add_child(_label(tr(&"research.era_locked"), "DimLabel"))
		else:
			if not missing.is_empty():
				_details.add_child(_label(tr(&"research.locked").format({"list": ", ".join(missing)}), "DimLabel"))
			if not any_names.is_empty() and not any_met:
				_details.add_child(_label(tr(&"research.requires_any").format({"list": ", ".join(any_names)}), "DimLabel"))

	_details.add_child(_label(tr(&"research.cost"), "DimLabel"))
	for cost in model.node_cost(_selected):
		var line := _label("")
		_details.add_child(line)
		_cost_lines.append({"label": line, "resource": cost["resource"], "amount": cost["amount"]})
	_eta_label = _label("", "DimLabel")
	_details.add_child(_eta_label)

	_buy_button = Button.new()
	_buy_button.name = "BuyButton"
	if repeatable and model.level(_selected) > 0:
		_buy_button.text = tr(&"research.buy_level").format({"level": model.level(_selected) + 1})
	else:
		_buy_button.text = tr(&"research.buy")
	_buy_button.pressed.connect(_buy)
	_details.add_child(_buy_button)


func _update_details() -> void:
	for line in _cost_lines:
		var res_id: String = line["resource"]
		var amount: BigNumber = line["amount"]
		var have := model.amount(res_id)
		var label: Label = line["label"]
		label.text = "%s / %s  %s" % [LocalizationManager.format_number(have),
			LocalizationManager.format_number(amount), tr(StringName(model.content.name_key("resource", res_id)))]
		label.add_theme_color_override("font_color", palette["accent_alt"] if have.gte(amount) else Color(1.0, 0.6, 0.55))
	if _eta_label:
		var eta := INF
		if model.node_state(_selected) == GameModel.NodeState.AVAILABLE and not model.can_afford(_selected):
			eta = model.seconds_until_affordable(_selected)
		_eta_label.visible = not is_inf(eta)
		if _eta_label.visible:
			_eta_label.text = tr(&"research.eta").format({"time": LocalizationManager.format_duration(ceili(eta))})
	if _buy_button:
		_buy_button.disabled = not model.can_purchase(_selected)


func _buy() -> void:
	var btn: ResearchNodeButton = _buttons.get(_selected)
	if model.purchase(_selected):
		if btn:
			# Sparks fly from the researched node.
			var center := get_global_transform().affine_inverse() * (btn.get_global_transform() * (btn.size / 2.0))
			ScreenFx.burst(self, center, palette["accent_alt"], 22, 200.0)
	else:
		AudioManager.play("error")


func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(320, 0)
	if not variation.is_empty():
		l.theme_type_variation = variation
	return l
