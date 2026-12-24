class_name EncyclopediaView
extends Control
## Encyclopedia (GDD §11.1): a catalogue of every discovery by category.
## Undiscovered entries are shown as "???" with a hint where to find them.
## Discoveries persist through every reset. Reads [GameModel] only.

signal closed

const COLUMNS: int = 3
const THUMB_WIDTH: float = 74.0

var model: GameModel
var palette: Dictionary = {}

var _category: String = ""
var _selected: String = ""
var _tabs: HBoxContainer
var _tabs_scroll: ScrollContainer
var _grid: GridContainer
var _details: VBoxContainer
var _progress: Label
var _form_planet: String = "" ## world whose form is shown; "" is the typical one
var _rebuild_queued: bool = false


func _init(p_model: GameModel, p_palette: Dictionary) -> void:
	model = p_model
	palette = p_palette


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(palette["bg"], 0.9)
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
	title.text = "encyclopedia.title"
	title.theme_type_variation = "SubtitleLabel"
	top.add_child(title)
	_progress = Label.new()
	_progress.theme_type_variation = "DimLabel"
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_progress)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "research.close"
	close.pressed.connect(_on_close_pressed)
	top.add_child(close)

	_tabs_scroll = ScrollContainer.new()
	_tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs_scroll.custom_minimum_size = Vector2(0, 48)
	root.add_child(_tabs_scroll)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	_tabs_scroll.add_child(_tabs)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)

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

	model.entry_discovered.connect(_on_entry_discovered)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	_rebuild()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _on_close_pressed() -> void:
	closed.emit()


## Several species can appear in one frame; the grid is rebuilt once.
func _on_entry_discovered(_entry_id: String) -> void:
	if not _rebuild_queued:
		_rebuild_queued = true
		_rebuild.call_deferred()


func _on_locale_changed(_code: String) -> void:
	_rebuild()


## Categories in catalogue order that have at least one entry.
func categories() -> Array[String]:
	var out: Array[String] = []
	for cat in ContentValidator.ENTRY_CATEGORIES:
		for id in model.content.entry_ids():
			if str(model.content.entry(id).get("category", "")) == cat:
				out.append(cat)
				break
	return out


func select_category(category: String) -> void:
	_category = category
	_selected = ""
	_rebuild()


func select_entry(entry_id: String) -> void:
	_selected = entry_id
	var met := model.species_planets(entry_id)
	_form_planet = model.planet_id if met.has(model.planet_id) else (met[0] if not met.is_empty() else "")
	_rebuild_details()
	_refresh_grid_selection()


func _rebuild() -> void:
	_rebuild_queued = false
	var cats := categories()
	if _category.is_empty() and not cats.is_empty():
		_category = cats[0]
	_progress.text = tr(&"encyclopedia.progress").format({
		"found": model.discovered.size(), "total": model.content.entry_ids().size()})

	for c in _tabs.get_children():
		c.queue_free()
	for cat in cats:
		var found := 0
		var total := 0
		for id in model.content.entry_ids():
			if str(model.content.entry(id).get("category", "")) == cat:
				total += 1
				if model.is_discovered(id):
					found += 1
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = cat == _category
		b.text = "%s  %d/%d" % [tr(StringName("entry_category." + cat)), found, total]
		b.pressed.connect(select_category.bind(cat))
		_tabs.add_child(b)
		if cat == _category:
			_scroll_tab_into_view.call_deferred(b)

	for c in _grid.get_children():
		c.queue_free()
	for id in model.content.entry_ids():
		var def := model.content.entry(id)
		if str(def.get("category", "")) != _category:
			continue
		var b := Button.new()
		b.name = "Entry_" + id
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(180, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.text = tr(StringName(str(def.get("name_key", "")))) if model.is_discovered(id) else tr(&"research.unknown")
		if def.has("art") and model.is_discovered(id):
			_add_thumbnail(b, def)
		b.set_meta("entry", id)
		if not model.is_discovered(id):
			b.add_theme_color_override("font_color", palette["text_dim"])
		b.pressed.connect(select_entry.bind(id))
		_grid.add_child(b)
	_refresh_grid_selection()
	_rebuild_details()


## Small picture at the left edge; the text keeps to the right of it.
func _add_thumbnail(b: Button, def: Dictionary) -> void:
	var art := SpeciesArt.new(def["art"])
	art.framed = false
	art.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	art.offset_left = 4
	art.offset_right = THUMB_WIDTH
	b.add_child(art)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Long names wrap to a second line next to the picture.
	b.clip_text = false
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := get_theme_stylebox(state, "Button").duplicate() as StyleBox
		box.content_margin_left = THUMB_WIDTH + 6
		b.add_theme_stylebox_override(state, box)


## Known species show their form on the chosen world; undiscovered species of
## a reached era show a silhouette.
func _add_picture(def: Dictionary, silhouette: bool) -> void:
	if not def.has("art"):
		return
	var form := {} if silhouette else model.species_form(_selected, _form_planet)
	var art := SpeciesArt.new(def["art"], form, silhouette)
	art.name = "Picture"
	art.custom_minimum_size = Vector2(0, 210)
	_details.add_child(art)


func select_form(planet: String) -> void:
	_form_planet = planet
	_rebuild_details()


func _add_forms(def: Dictionary) -> void:
	if not Species.is_species(def) or (def["requires"] as Dictionary).has("planet"):
		return
	var met := model.species_planets(_selected)
	if met.is_empty():
		_details.add_child(_label(tr(&"encyclopedia.forms_more"), "DimLabel"))
		return
	_details.add_child(_label(tr(&"encyclopedia.forms").format({
		"found": met.size(), "total": model.content.planet_ids().size()}), "DimLabel"))
	var row := HFlowContainer.new()
	row.name = "Forms"
	_details.add_child(row)
	for planet in met:
		var b := Button.new()
		b.name = "Form_" + planet
		b.toggle_mode = true
		b.set_pressed_no_signal(planet == _form_planet)
		b.text = tr(StringName(model.content.name_key("planet", planet)))
		b.pressed.connect(select_form.bind(planet))
		row.add_child(b)
	var words := PackedStringArray()
	for t: String in model.species_form(_selected, _form_planet).get("traits", []):
		words.append(tr(StringName("form_trait." + t)))
	_details.add_child(_label(tr(&"encyclopedia.form_typical") if words.is_empty()
		else tr(&"encyclopedia.form_here").format({"traits": ", ".join(words)})))
	if met.size() == 1:
		_details.add_child(_label(tr(&"encyclopedia.forms_more"), "DimLabel"))


func _scroll_tab_into_view(tab: Button) -> void:
	if is_instance_valid(tab):
		_tabs_scroll.ensure_control_visible(tab)


func _refresh_grid_selection() -> void:
	for b: Node in _grid.get_children():
		if b is Button:
			(b as Button).set_pressed_no_signal(str(b.get_meta("entry", "")) == _selected)


func _rebuild_details() -> void:
	for c in _details.get_children():
		c.queue_free()
	if _selected.is_empty():
		_details.add_child(_label(tr(&"encyclopedia.select"), "DimLabel"))
		return
	var def := model.content.entry(_selected)
	var era_id := str(def.get("era_id", ""))
	var era_name := tr(StringName(model.content.name_key("era", era_id)))
	if not model.is_discovered(_selected):
		if model.is_era_unlocked(era_id):
			_add_picture(def, true)
		_details.add_child(_label(tr(&"research.unknown"), "SubtitleLabel"))
		_details.add_child(_label(tr(&"encyclopedia.unknown"), "DimLabel"))
		var source := model.content.entry_source(_selected)
		if Species.is_rare(def):
			_details.add_child(_rare_label())
		if model.is_era_unlocked(era_id):
			_details.add_child(_label(tr(&"encyclopedia.era").format({"era": era_name}), "DimLabel"))
			if not source.is_empty():
				_details.add_child(_label(tr(&"encyclopedia.discovered_by").format({
					"node": tr(StringName(model.content.name_key("node", source)))})))
			_add_conditions(def)
		else:
			_details.add_child(_label(tr(&"encyclopedia.hint"), "DimLabel"))
		return
	_add_picture(def, false)
	_details.add_child(_label(tr(StringName(str(def.get("name_key", "")))), "SubtitleLabel"))
	var cat := _label(tr(StringName("entry_category." + str(def.get("category", "")))), "DimLabel")
	cat.add_theme_color_override("font_color", palette["accent_alt"])
	_details.add_child(cat)
	if Species.is_rare(def):
		_details.add_child(_rare_label())
	_details.add_child(_label(tr(&"encyclopedia.era").format({"era": era_name}), "DimLabel"))
	_details.add_child(_label(tr(StringName(str(def.get("desc_key", ""))))))
	_add_forms(def)
	var src := model.content.entry_source(_selected)
	if not src.is_empty():
		_details.add_child(_label(tr(&"encyclopedia.discovered_by").format({
			"node": tr(StringName(model.content.name_key("node", src)))}), "DimLabel"))


func _rare_label() -> Label:
	var l := _label(tr(&"encyclopedia.rare"), "DimLabel")
	l.add_theme_color_override("font_color", ResearchNodeButton.KEY_COLOR)
	return l


## What an undiscovered species needs, with what already holds marked.
func _add_conditions(def: Dictionary) -> void:
	if not Species.is_species(def):
		return
	_details.add_child(_label(tr(&"encyclopedia.appears"), "DimLabel"))
	for cond in Species.conditions(model, def):
		var id: String = cond["id"]
		var text := ""
		match str(cond["kind"]):
			"planet":
				var known := model.is_planet_unlocked(id) or model.planet_id == id
				text = tr(&"encyclopedia.needs_planet").format({
					"planet": tr(StringName(model.content.name_key("planet", id))) if known else tr(&"research.unknown")})
			"node":
				text = tr(&"encyclopedia.needs_node").format({"node": tr(StringName(model.content.name_key("node", id)))})
			"biome":
				text = tr(&"encyclopedia.needs_biome").format({
					"biome": tr(StringName(model.content.name_key("biome", id))),
					"have": mini(model.territories.count(id), int(cond["count"])), "count": cond["count"]})
		var line := _label(("✓ " if cond["met"] else "• ") + text)
		if cond["met"]:
			line.add_theme_color_override("font_color", palette["accent_alt"])
		_details.add_child(line)


func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(340, 0)
	if not variation.is_empty():
		l.theme_type_variation = variation
	return l
