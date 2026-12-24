class_name EraMap
extends VBoxContainer
## Era map with search (GDD §6.1): a card per era with its progress, or, when
## a search text or a filter is set, the matching research of every reached
## era. Picking a card or a result only reports it; ResearchView does the rest.

signal era_picked(era_id: String)
signal node_picked(node_id: String)

enum Filter { ALL, AFFORDABLE, OPEN }

const CARD_WIDTH: float = 270.0
const REFRESH_SEC: float = 0.5
const FILTER_KEYS: Dictionary = {
	Filter.ALL: "research.filter_all",
	Filter.AFFORDABLE: "research.filter_affordable",
	Filter.OPEN: "research.filter_open",
}

var model: GameModel
var palette: Dictionary = {}

var _search: LineEdit
var _filter: Filter = Filter.ALL
var _filter_buttons: Dictionary = {}
var _grid: GridContainer
var _scroll: ScrollContainer
var _empty: Label
var _timer: float = 0.0
var _shown: String = ""


func _init(p_model: GameModel, p_palette: Dictionary) -> void:
	model = p_model
	palette = p_palette


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 8)
	add_child(bar)
	_search = LineEdit.new()
	_search.name = "SearchField"
	_search.placeholder_text = "research.search_hint"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(320, 44)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(_on_text_changed)
	bar.add_child(_search)
	var group := ButtonGroup.new()
	for f: Filter in FILTER_KEYS:
		var b := Button.new()
		b.text = FILTER_KEYS[f]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = f == _filter
		b.pressed.connect(set_filter.bind(f))
		bar.add_child(b)
		_filter_buttons[f] = b

	_empty = Label.new()
	_empty.text = "research.no_results"
	_empty.theme_type_variation = "DimLabel"
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_empty)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)
	resized.connect(_fit_columns)
	visibility_changed.connect(refresh)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	_fit_columns()
	refresh()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0 and is_visible_in_tree():
		_timer = REFRESH_SEC
		refresh()


func focus_search() -> void:
	_search.grab_focus()


func set_query(text: String) -> void:
	_search.text = text
	refresh()


func set_filter(value: Filter) -> void:
	_filter = value
	(_filter_buttons[value] as Button).set_pressed_no_signal(true)
	refresh()


func _on_text_changed(_text: String) -> void:
	refresh()


func _on_locale_changed(_code: String) -> void:
	_shown = ""
	refresh()


func _fit_columns() -> void:
	_grid.columns = maxi(int(size.x / (CARD_WIDTH * SettingsManager.text_scale)), 1)


## Research of the reached eras that matches the search text and filter.
func matches() -> Array[String]:
	var out: Array[String] = []
	var words := _normalized(_search.text).split(" ", false)
	for era_id in model.content.era_ids():
		if not model.is_era_unlocked(era_id):
			continue
		for id in model.content.nodes_in_era(era_id):
			if _passes_filter(id) and _passes_search(id, words):
				out.append(id)
	return out


func _passes_filter(id: String) -> bool:
	match _filter:
		Filter.AFFORDABLE:
			return model.can_purchase(id)
		Filter.OPEN:
			return model.node_state(id) == GameModel.NodeState.AVAILABLE
	return true


## Every word must occur somewhere in the name, description or effects.
func _passes_search(id: String, words: PackedStringArray) -> bool:
	if words.is_empty():
		return true
	var def := model.content.node(id)
	var parts := PackedStringArray([tr(StringName(str(def.get("name_key", "")))), tr(StringName(str(def.get("desc_key", ""))))])
	for effect: Variant in def.get("effects", []):
		parts.append(EffectText.describe(effect, model.content, self, model.max_level(id) > 1))
	var text := _normalized(" ".join(parts))
	for word in words:
		if not text.contains(word):
			return false
	return true


static func _normalized(text: String) -> String:
	return text.to_lower().replace("ё", "е")


## Rebuilds the cards only when what they show has changed, so a button is
## never replaced under the cursor.
func refresh() -> void:
	if _grid == null or not is_visible_in_tree():
		return
	var cards: Array[Dictionary] = []
	if _filter == Filter.ALL and _search.text.strip_edges().is_empty():
		cards = _era_cards()
	else:
		cards = _node_cards()
	var key := str(cards)
	_empty.visible = cards.is_empty()
	if key == _shown:
		return
	_shown = key
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for card in cards:
		_grid.add_child(_make_card(card))


func _era_cards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for era_id in model.content.era_ids():
		var number := model.content.era_index(era_id) + 1
		if not model.is_era_unlocked(era_id):
			out.append({"id": era_id, "title": "%d. %s" % [number, tr(&"research.unknown")],
				"lines": [tr(&"research.era_locked")], "locked": true, "current": false})
			continue
		var done := 0
		var ready := 0
		var nodes := model.content.nodes_in_era(era_id)
		for id in nodes:
			done += 1 if model.level(id) > 0 else 0
			ready += 1 if model.can_purchase(id) else 0
		var complete := true
		for id in model.content.key_nodes_in_era(era_id):
			complete = complete and model.level(id) > 0
		var lines: Array[String] = [tr(&"research.era_progress").format({"done": done, "total": nodes.size()})]
		if ready > 0:
			lines.append(tr(&"research.era_ready").format({"count": ready}))
		var current := era_id == model.current_era()
		if current:
			lines.append(tr(&"research.era_current"))
		elif complete:
			lines.append("✓ " + tr(&"research.era_complete"))
		out.append({"id": era_id, "title": "%d. %s" % [number, tr(StringName(model.content.name_key("era", era_id)))],
			"lines": lines, "locked": false, "current": current,
			"palette": str(model.content.era(era_id).get("palette", ""))})
	return out


func _node_cards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in matches():
		var era_id := str(model.content.node(id).get("era_id", ""))
		var state := tr(&"research.completed")
		match model.node_state(id):
			GameModel.NodeState.AVAILABLE:
				state = tr(&"research.can_buy") if model.can_purchase(id) else tr(&"research.saving_up")
			GameModel.NodeState.LOCKED:
				state = tr(&"research.not_open")
			GameModel.NodeState.EXCLUDED:
				state = tr(&"research.excluded")
		out.append({"id": id, "node": true, "title": tr(StringName(model.content.name_key("node", id))),
			"lines": [tr(StringName(model.content.name_key("era", era_id))), state], "locked": false,
			"current": model.can_purchase(id), "palette": str(model.content.era(era_id).get("palette", ""))})
	return out


func _make_card(card: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Card_" + str(card["id"])
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.text = "\n".join(PackedStringArray([card["title"]]) + PackedStringArray(card["lines"]))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 112) * SettingsManager.text_scale
	b.disabled = card["locked"]
	if not card["locked"]:
		var accent: Color = UiTheme.palette(str(card["palette"]))["accent"]
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(accent, 0.2 if card["current"] else 0.08).blend(Color(palette["panel"], 0.9))
			if state == "hover":
				sb.bg_color = sb.bg_color.lightened(0.08)
			sb.border_color = accent if card["current"] or state != "normal" else Color(accent, 0.45)
			sb.set_border_width_all(2 if state == "focus" else 1)
			sb.border_width_left = 5
			sb.set_corner_radius_all(12)
			sb.set_content_margin_all(12)
			sb.content_margin_left = 18
			b.add_theme_stylebox_override(state, sb)
		if card.has("node"):
			b.pressed.connect(_pick_node.bind(str(card["id"])))
		else:
			b.pressed.connect(_pick_era.bind(str(card["id"])))
	return b


func _pick_era(era_id: String) -> void:
	era_picked.emit(era_id)


func _pick_node(node_id: String) -> void:
	node_picked.emit(node_id)
