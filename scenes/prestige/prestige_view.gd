class_name PrestigeView
extends Control
## Prestige screen (GDD §10, §10.5) for one prestige type: before confirming,
## shows exactly what resets, what is kept, how much currency the reset
## grants and what it opens; next to it, the meta-progression tree bought
## with that currency. A planet-changing prestige also lets the player pick
## the next planet. The reset table comes from data (prestige.json); no rules here.

signal closed

const CELL: Vector2 = Vector2(195, 84)
const MARGIN: Vector2 = Vector2(12, 12)
const REFRESH_SEC: float = 0.5

var model: GameModel
var palette: Dictionary = {}
var prestige_id: String = "evolution"

var _summary: VBoxContainer
var _canvas: Control
var _buttons: Dictionary = {} ## meta id -> ResearchNodeButton
var _details: VBoxContainer
var _actions: HBoxContainer ## Cost and buy button: always visible below the scrolled text.
var _currency: Label
var _selected: String = ""
var _confirming: bool = false
var _summary_key: String = ""
var _details_key: String = ""
var _timer: float = 0.0
var _next_planet: String = ""


func _init(p_model: GameModel, p_palette: Dictionary, p_prestige_id: String = "evolution") -> void:
	model = p_model
	palette = p_palette
	prestige_id = p_prestige_id


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(palette["bg"], 0.92)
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
	top.add_theme_constant_override("separation", 14)
	root.add_child(top)
	var title := Label.new()
	title.text = str(model.content.prestige(prestige_id).get("title_key", "prestige.title"))
	title.theme_type_variation = "SubtitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_currency = Label.new()
	_currency.theme_type_variation = "ValueLabel"
	top.add_child(_currency)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "research.close"
	close.pressed.connect(_on_close_pressed)
	top.add_child(close)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	var left := PanelContainer.new()
	left.custom_minimum_size = Vector2(430, 0)
	body.add_child(left)
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(left_scroll)
	_summary = VBoxContainer.new()
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.add_theme_constant_override("separation", 8)
	left_scroll.add_child(_summary)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	var tree_title := Label.new()
	tree_title.text = str(model.content.prestige(prestige_id).get("tree_key", "prestige.tree"))
	tree_title.theme_type_variation = "DimLabel"
	right.add_child(tree_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scroll)
	_canvas = Control.new()
	_canvas.draw.connect(_draw_links)
	scroll.add_child(_canvas)
	var details_panel := PanelContainer.new()
	details_panel.custom_minimum_size = Vector2(0, clampf(get_viewport_rect().size.y * 0.36, 190.0, 300.0))
	right.add_child(details_panel)
	var details_box := VBoxContainer.new()
	details_box.add_theme_constant_override("separation", 8)
	details_panel.add_child(details_box)
	# Some nodes list many effects: the text scrolls, the buy button does not.
	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details_box.add_child(details_scroll)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 6)
	details_scroll.add_child(_details)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 12)
	details_box.add_child(_actions)

	model.resources_changed.connect(_refresh)
	model.meta_purchased.connect(_on_meta_purchased)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	_build_tree()
	_refresh()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH_SEC
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _on_close_pressed() -> void:
	closed.emit()


func _on_meta_purchased(_id: String, _level: int) -> void:
	_refresh()


func _on_locale_changed(_code: String) -> void:
	_summary_key = ""
	_details_key = ""
	_refresh()


func select_meta(meta_id: String) -> void:
	_selected = meta_id
	_details_key = ""
	_refresh()


# --- Summary: the reset comparison (GDD §10.5) -----------------------------------------

func _refresh() -> void:
	var currency := str(model.content.prestige(prestige_id).get("currency", ""))
	_currency.text = "%s: %s" % [tr(StringName(model.content.name_key("resource", currency))),
		LocalizationManager.format_number(model.amount(currency))]
	if model.prestige_changes_planet(prestige_id) and not model.is_planet_unlocked(_next_planet):
		_next_planet = _default_planet()
	var key := "%s|%s|%s|%s|%s|%d|%d|%d" % [model.is_prestige_unlocked(prestige_id), model.prestige_gain(prestige_id),
		_confirming, TranslationServer.get_locale(), _next_planet, model.colony_count(), model.next_world_seed,
		model.world_depth]
	if key != _summary_key:
		_summary_key = key
		_build_summary()
	_refresh_tree()


func _build_summary() -> void:
	# Detach before freeing so rebuilt controls keep their names (tests look them up).
	for c in _summary.get_children():
		_summary.remove_child(c)
		c.queue_free()
	var def := model.content.prestige(prestige_id)
	_summary.add_child(_label(tr(StringName(str(def.get("name_key", "")))), "SubtitleLabel"))
	_summary.add_child(_label(tr(StringName(str(def.get("desc_key", "")))), "DimLabel"))
	var count := int(model.prestige_counts.get(prestige_id, 0))
	if count > 0:
		_summary.add_child(_label(tr(&"prestige.count").format({"count": count}), "DimLabel"))
	if not model.is_prestige_unlocked(prestige_id):
		var milestone := str(def.get("unlock_milestone", ""))
		_summary.add_child(_label(tr(&"prestige.locked").format({
			"milestone": tr(StringName("game.milestone." + milestone))})))
		return

	var currency := str(def.get("currency", ""))
	var currency_name := tr(StringName(model.content.name_key("resource", currency)))
	var gain_res := str((def.get("gain", {}) as Dictionary).get("resource", ""))
	var gain_res_name := tr(StringName(model.content.name_key("resource", gain_res)))
	var gain := model.prestige_gain(prestige_id)
	var gain_label := _label(tr(&"prestige.gain").format({
		"amount": LocalizationManager.format_number(gain), "currency": currency_name}), "ValueLabel")
	gain_label.name = "GainLabel"
	_summary.add_child(gain_label)
	_summary.add_child(_label(tr(&"prestige.gain_formula").format({
		"resource": gain_res_name, "produced": LocalizationManager.format_number(model.produced_total(gain_res))}), "DimLabel"))
	var bonus := model.prestige_milestone_bonus(prestige_id)
	if bonus > 0.0:
		_summary.add_child(_label(tr(&"prestige.milestone_bonus").format({
			"amount": LocalizationManager.format_number(BigNumber.from_float(bonus))}), "DimLabel"))
	var depth_factor := model.prestige_depth_factor(prestige_id)
	if depth_factor > 1.0:
		_summary.add_child(_label(tr(&"prestige.depth_bonus").format({
			"depth": model.world_depth, "factor": "%.2f" % depth_factor}), "DimLabel"))
	_summary.add_child(_label(tr(&"prestige.next_point").format({
		"amount": LocalizationManager.format_number(model.prestige_next_threshold(prestige_id)),
		"resource": gain_res_name}), "DimLabel"))

	if model.prestige_changes_planet(prestige_id):
		_build_planet_picker()

	var reset_eras := model.prestige_reset_eras(prestige_id)
	var era_names := PackedStringArray()
	var kept_eras := PackedStringArray()
	for era_id in model.content.era_ids():
		var n := tr(StringName(model.content.name_key("era", era_id)))
		if reset_eras.has(era_id):
			if model.is_era_unlocked(era_id):
				era_names.append(n)
		else:
			kept_eras.append(n)
	var res_names := PackedStringArray()
	for id in model.unlocked_resource_ids():
		var rdef := model.content.resource(id)
		if not bool(rdef.get("persistent", false)) and reset_eras.has(str(rdef.get("era_id", ""))):
			res_names.append(tr(StringName(model.content.name_key("resource", id))))

	_summary.add_child(_heading(tr(&"prestige.resets"), Color(1.0, 0.6, 0.55)))
	_summary.add_child(_label("• " + tr(&"prestige.reset_research").format({"list": ", ".join(era_names)})))
	_summary.add_child(_label("• " + tr(&"prestige.reset_resources").format({"list": ", ".join(res_names)})))
	_summary.add_child(_label("• " + tr(&"prestige.reset_territories")))
	if model.colony_count() > 0:
		_summary.add_child(_label("• " + tr(&"prestige.reset_colonies").format({"count": model.colony_count()})))
	var reset_meta := model.prestige_reset_meta(prestige_id)
	for pid in reset_meta:
		_summary.add_child(_label("• " + _tree_text(&"prestige.reset_tree", pid)))
	if model.prestige_changes_planet(prestige_id):
		_summary.add_child(_label("• " + tr(&"prestige.reset_planet")))
	elif model.prestige_resets_planet(prestige_id):
		_summary.add_child(_label("• " + tr(&"prestige.reset_planet_start").format({
			"planet": tr(StringName(model.content.name_key("planet", model.content.starting_planet_id())))})))
	_summary.add_child(_heading(tr(&"prestige.keeps"), palette["accent_alt"]))
	if not kept_eras.is_empty():
		_summary.add_child(_label("• " + tr(&"prestige.keep_planet").format({"list": ", ".join(kept_eras)})))
	_summary.add_child(_label("• " + tr(&"prestige.keep_collection").format({"count": model.discovered.size()})))
	if not model.achievements.is_empty():
		_summary.add_child(_label("• " + tr(&"prestige.keep_achievements").format({"count": model.achievements.size()})))
	if model.prestige_changes_planet(prestige_id) or model.prestige_resets_planet(prestige_id):
		_summary.add_child(_label("• " + tr(&"prestige.keep_planets").format({"count": model.unlocked_planet_ids().size()})))
	for pid in model.content.prestige_ids():
		if not reset_meta.has(pid) and (pid == prestige_id or model.is_prestige_unlocked(pid)):
			_summary.add_child(_label("• " + _tree_text(&"prestige.keep_tree", pid)))
	_summary.add_child(_heading(tr(&"prestige.opens"), palette["accent"]))
	_summary.add_child(_label(tr(StringName(str(def.get("opens_key", ""))))))

	if not model.can_prestige(prestige_id):
		_summary.add_child(_label(tr(&"prestige.nothing"), "DimLabel"))
		return
	if _confirming:
		_summary.add_child(_label(tr(StringName(str(def.get("confirm_key", ""))))))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_summary.add_child(row)
		var yes := Button.new()
		yes.name = "ConfirmResetButton"
		yes.text = tr(&"prestige.confirm_button")
		yes.pressed.connect(_on_confirm_pressed)
		row.add_child(yes)
		var no := Button.new()
		no.text = tr(&"menu.cancel")
		no.pressed.connect(_on_cancel_pressed)
		row.add_child(no)
	else:
		var b := Button.new()
		b.name = "ResetButton"
		b.text = tr(StringName(str(def.get("button_key", ""))))
		b.pressed.connect(_on_reset_pressed)
		_summary.add_child(b)


func _tree_text(key: StringName, pid: String) -> String:
	var pdef := model.content.prestige(pid)
	var currency := str(pdef.get("currency", ""))
	return tr(key).format({
		"tree": tr(StringName(str(pdef.get("title_key", "")))),
		"currency": tr(StringName(model.content.name_key("resource", currency))),
	})


## The next unlocked planet after the current one (wrapping), or the current one.
func _default_planet() -> String:
	var ids := model.unlocked_planet_ids()
	if ids.is_empty():
		return model.planet_id
	var at := ids.find(model.planet_id)
	return ids[(at + 1) % ids.size()]


func _build_planet_picker() -> void:
	_summary.add_child(_heading(tr(&"prestige.choose_planet"), palette["accent"]))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	_summary.add_child(row)
	var group := ButtonGroup.new()
	for id in model.unlocked_planet_ids():
		var b := Button.new()
		b.name = "Planet_" + id
		b.toggle_mode = true
		b.button_group = group
		var planet_name := tr(StringName(model.content.name_key("planet", id)))
		b.text = tr(&"prestige.planet_current").format({"name": planet_name}) if id == model.planet_id else planet_name
		b.button_pressed = id == _next_planet
		b.pressed.connect(select_planet.bind(id))
		row.add_child(b)
	var def := model.content.planet(_next_planet)
	_summary.add_child(_label(tr(StringName(str(def.get("desc_key", "")))), "DimLabel"))
	if model.is_procedural(_next_planet):
		def = model.preview_world(_next_planet, model.next_world_seed)
		_build_seed_row()
	for effect_v: Variant in def.get("effects", []):
		_summary.add_child(_label("  " + EffectText.describe(effect_v as Dictionary, model.content, self, false), "DimLabel"))
	if model.unlocked_planet_ids().size() < model.content.planet_ids().size():
		_summary.add_child(_label(tr(&"prestige.planet_locked"), "DimLabel"))


## Seed of the procedural world offered next: shown, rerolled or typed in.
func _build_seed_row() -> void:
	_summary.add_child(_label(tr(&"prestige.world_info").format({
		"seed": model.next_world_seed, "depth": model.world_depth}), "ValueLabel"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_summary.add_child(row)
	var edit := LineEdit.new()
	edit.name = "SeedEdit"
	edit.text = str(model.next_world_seed)
	edit.placeholder_text = "prestige.seed_placeholder"
	edit.custom_minimum_size = Vector2(160, 0)
	edit.text_submitted.connect(_on_seed_submitted)
	row.add_child(edit)
	var apply := Button.new()
	apply.name = "SeedApply"
	apply.text = "prestige.seed_apply"
	apply.pressed.connect(_on_seed_apply.bind(edit))
	row.add_child(apply)
	var reroll := Button.new()
	reroll.name = "SeedReroll"
	reroll.text = "prestige.seed_reroll"
	reroll.pressed.connect(reroll_seed)
	row.add_child(reroll)


func set_seed(seed: int) -> void:
	model.set_next_world_seed(seed)
	_refresh()


func reroll_seed() -> void:
	set_seed(model.roll_world_seed())


func _on_seed_submitted(text: String) -> void:
	if text.strip_edges().is_valid_int():
		set_seed(text.strip_edges().to_int())


func _on_seed_apply(edit: LineEdit) -> void:
	_on_seed_submitted(edit.text)


func select_planet(id: String) -> void:
	if model.is_planet_unlocked(id):
		_next_planet = id
		_refresh()


func _on_reset_pressed() -> void:
	_confirming = true
	_refresh()


func _on_cancel_pressed() -> void:
	_confirming = false
	_refresh()


func _on_confirm_pressed() -> void:
	_confirming = false
	model.perform_prestige(prestige_id, _next_planet if model.prestige_changes_planet(prestige_id) else "")
	_summary_key = ""
	_refresh()


# --- Meta tree -------------------------------------------------------------------------

func _build_tree() -> void:
	var max_pos := Vector2.ZERO
	for id in model.content.meta_nodes_for(prestige_id):
		var def := model.content.meta_node(id)
		var pos: Array = def.get("position", [0, 0])
		var btn := ResearchNodeButton.new()
		btn.name = "Meta_" + id
		btn.setup(id, false, palette)
		btn.position = MARGIN + Vector2(float(pos[0]), float(pos[1])) * CELL * SettingsManager.text_scale
		btn.pressed.connect(select_meta.bind(id))
		_canvas.add_child(btn)
		_buttons[id] = btn
		max_pos = max_pos.max(btn.position + ResearchNodeButton.node_size())
	_canvas.custom_minimum_size = max_pos + MARGIN
	var ids := model.content.meta_nodes_for(prestige_id)
	if _selected.is_empty() and not ids.is_empty():
		_selected = ids[0]


func _refresh_tree() -> void:
	for id: String in _buttons:
		var state := model.meta_state(id)
		var look := ResearchNodeButton.Look.LOCKED
		if state == GameModel.NodeState.MAXED:
			look = ResearchNodeButton.Look.DONE
		elif state == GameModel.NodeState.AVAILABLE:
			look = ResearchNodeButton.Look.AFFORDABLE if model.can_purchase_meta(id) else ResearchNodeButton.Look.UNAFFORDABLE
		var subtitle := tr(&"research.level").format({"level": model.meta_level(id), "max": model.meta_max_level(id)})
		(_buttons[id] as ResearchNodeButton).update_view(
			tr(StringName(model.content.name_key("meta", id))), subtitle, look, id == _selected)
	_canvas.queue_redraw()
	var key := "%s|%d|%d|%s|%s" % [_selected, model.meta_level(_selected), model.meta_state(_selected),
		model.can_purchase_meta(_selected), TranslationServer.get_locale()]
	if key != _details_key:
		_details_key = key
		_build_details()


func _draw_links() -> void:
	for id: String in _buttons:
		var to_btn: ResearchNodeButton = _buttons[id]
		for pre: Variant in model.content.meta_node(id).get("prerequisites", []):
			if not _buttons.has(pre):
				continue
			var from_btn: ResearchNodeButton = _buttons[pre]
			var a := from_btn.position + Vector2(ResearchNodeButton.node_size().x, ResearchNodeButton.node_size().y * 0.5)
			var b := to_btn.position + Vector2(0, ResearchNodeButton.node_size().y * 0.5)
			var done := model.meta_level(str(pre)) > 0
			var color: Color = Color(palette["accent_alt"], 0.8) if done else Color(palette["text_dim"], 0.35)
			var mid := (a.x + b.x) * 0.5
			_canvas.draw_polyline(PackedVector2Array([a, Vector2(mid, a.y), Vector2(mid, b.y), b]), color, 2.0, true)


func _build_details() -> void:
	# Detach before freeing so rebuilt controls keep their names (tests look them up).
	for box: Container in [_details, _actions]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	if _selected.is_empty():
		return
	var def := model.content.meta_node(_selected)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_details.add_child(header)
	var name_label := _label(tr(StringName(str(def.get("name_key", "")))), "SubtitleLabel")
	name_label.custom_minimum_size = Vector2(0, 0)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	var level := model.meta_level(_selected)
	header.add_child(_label(tr(&"research.level").format({"level": level, "max": model.meta_max_level(_selected)}), "DimLabel"))
	_details.add_child(_label(tr(StringName(str(def.get("desc_key", "")))), "DimLabel"))
	for effect_v: Variant in def.get("effects", []):
		_details.add_child(_label("• " + EffectText.describe(effect_v as Dictionary, model.content, self,
			model.meta_max_level(_selected) > 1)))
	var state := model.meta_state(_selected)
	if state == GameModel.NodeState.MAXED:
		_details.add_child(_label(tr(&"research.maxed"), "ValueLabel"))
		return
	for cost in model.meta_cost(_selected):
		_actions.add_child(_label("%s: %s %s" % [tr(&"research.cost"), LocalizationManager.format_number(cost["amount"]),
			tr(StringName(model.content.name_key("resource", str(cost["resource"]))))]))
	var buy := Button.new()
	buy.name = "MetaBuyButton"
	buy.text = tr(&"meta.buy_level").format({"level": level + 1}) if level > 0 else tr(&"meta.buy")
	buy.disabled = not model.can_purchase_meta(_selected)
	buy.pressed.connect(_on_buy_pressed)
	_actions.add_child(buy)
	if state == GameModel.NodeState.LOCKED:
		var missing := PackedStringArray()
		for pre: Variant in def.get("prerequisites", []):
			if model.meta_level(str(pre)) <= 0:
				missing.append(tr(StringName(model.content.name_key("meta", str(pre)))))
		_details.add_child(_label(tr(&"research.locked").format({"list": ", ".join(missing)}), "DimLabel"))


func _on_buy_pressed() -> void:
	model.purchase_meta(_selected)


func _heading(text: String, color: Color) -> Label:
	var l := _label(text)
	l.add_theme_color_override("font_color", color)
	return l


func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	if not variation.is_empty():
		l.theme_type_variation = variation
	return l
