extends Control
## 伙伴舱单浮页：浏览名册、五维、港务与海战被动，调派上船 / 下船。
## 只读名册与存档；上船名额按职衔档序受 CompanionRoster 约束。
## 入档尽力而为：规范化 companions_v5 写回 GameState 元数据，并保留既有的六键与额外键。

signal closed
signal formation_changed(active_ids: Array)
signal deployed(companion_id: String)
signal undeployed(companion_id: String)

const Art := preload("res://scripts/ui/CharacterArt.gd")
const _Roster := preload("res://scripts/companions/CompanionRoster.gd")

const FILTERS := [
	["all", "全册"],
	["recruited", "已识"],
	["onboard", "在船"],
]
const ATTR_KEYS := ["hang", "shang", "wu", "xue", "wang"]
const ATTR_LABELS := {
	"hang": "航术",
	"shang": "商才",
	"wu": "武勇",
	"xue": "学识",
	"wang": "人望",
}
const ROLE_LABELS := {
	"huozhang": "火长",
	"duogong": "舵工",
	"zongguan": "总管",
	"zashi": "杂事",
	"tongshi": "通事",
	"yiren": "医人",
}
const ROLE_ORDER := ["huozhang", "duogong", "zongguan", "zashi", "tongshi", "yiren"]
const BATTLE_LABELS := {
	"yazhen": "押阵",
	"shenu": "射手",
	"chihou": "斥候",
	"chuanzhang": "船长",
}
const RANK_LABELS := ["白身", "纲首", "赐绯・提举", "最高"]
const EFFECT_LABELS := {
	"bargain_10pct": "牙行议价减一成",
	"bargain_5pct": "限定货类让半成",
	"customs_exempt": "市舶司免检一回",
}

static var _port_names: Dictionary = {}

var _sheet: PanelContainer
var _summary_lbl: Label
var _cap_lbl: Label
var _list_host: VBoxContainer
var _scroll: ScrollContainer
var _filter_buttons: Dictionary = {}
var _closing := false
var _live := true
var _built := false

var _active_ids: Array = []
var _recruited_ids: Array = []
var _rank: int = 0
var _current_block: Dictionary = {}
var _filter := "all"
var _focus_id := ""
var _persist_enabled := true

var _override_active = null
var _override_recruited = null
var _override_v5 = null
var _override_rank = null


func _init() -> void:
	name = "CompanionDeckPage"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_live = DisplayServer.get_name() != "headless"


## 打开浮页。opts 可传 active_ids / recruited_ids / title_rank / companions_v5 / persist / filter。
func open_page(focus_id := "", opts: Dictionary = {}) -> void:
	_focus_id = focus_id
	if not opts.is_empty():
		_apply_opts(opts)
	if not _built:
		_build()
	_closing = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	refresh()
	if _live and is_inside_tree():
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE)


func begin(focus_id := "", opts: Dictionary = {}) -> void:
	open_page(focus_id, opts)


func close_page() -> void:
	close_overlay()


func close_overlay() -> void:
	if _closing:
		return
	_closing = true
	closed.emit()
	if not _live or not is_inside_tree():
		queue_free()
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(queue_free)


## 从头读一遍状态并重画名单；外部改过存档元数据后可随时调用。
func refresh() -> void:
	_load_state()
	if not _built:
		_build()
	_update_header()
	_rebuild_list()


func _apply_opts(opts: Dictionary) -> void:
	for key in opts.keys():
		match str(key):
			"active_ids":
				_override_active = _copy_string_array(opts[key])
			"recruited_ids", "recruited":
				_override_recruited = _copy_string_array(opts[key])
			"companions_v5":
				if typeof(opts[key]) == TYPE_DICTIONARY:
					_override_v5 = (opts[key] as Dictionary).duplicate(true)
			"title_rank", "rank":
				_override_rank = int(opts[key])
			"persist":
				_persist_enabled = bool(opts[key])
			"filter":
				var f := str(opts[key])
				if _filter_valid(f):
					_filter = f


## 供探针直接注入口径，不改全局存档；persist 为假时只在内存里调派。
func set_state_override(active: Array, recruited: Array = [], rank: int = 0, persist := false) -> void:
	_override_active = _copy_string_array(active)
	_override_recruited = _copy_string_array(recruited)
	_override_rank = maxi(0, rank)
	_persist_enabled = persist
	if _built:
		refresh()


func active_ids() -> Array:
	_load_state()
	return _active_ids.duplicate()


func recruited_ids() -> Array:
	_load_state()
	return _recruited_ids.duplicate()


func current_title_rank() -> int:
	_load_state()
	return _rank


func cap() -> int:
	_load_state()
	return int(_Roster.cap_for_title_rank(_rank))


func filter_name() -> String:
	return _filter


func set_filter(filter_name: String) -> void:
	if not _filter_valid(filter_name):
		return
	_filter = filter_name
	if _built:
		refresh()


func can_deploy(companion_id: String) -> Dictionary:
	_load_state()
	return _Roster.can_recruit(_active_ids, companion_id, _rank)


## 调一人上船：名额、重复与名册存在性都交给 CompanionRoster 判。
func deploy(companion_id: String) -> Dictionary:
	_load_state()
	var res: Dictionary = _Roster.can_recruit(_active_ids, companion_id, _rank)
	if not bool(res.get("ok", false)):
		return res
	_active_ids.append(companion_id)
	if _override_active != null:
		_override_active = _active_ids.duplicate()
	_save_state()
	formation_changed.emit(_active_ids.duplicate())
	deployed.emit(companion_id)
	if _built:
		refresh()
	return res


## 调一人下船；不在船上返回 false。
func undeploy(companion_id: String) -> bool:
	_load_state()
	var idx := _active_ids.find(companion_id)
	if idx < 0:
		return false
	_active_ids.remove_at(idx)
	if _override_active != null:
		_override_active = _active_ids.duplicate()
	_save_state()
	formation_changed.emit(_active_ids.duplicate())
	undeployed.emit(companion_id)
	if _built:
		refresh()
	return true


func companion_entry(companion_id: String) -> Dictionary:
	_load_state()
	var rec := _Roster.get_by_id(companion_id)
	if rec.is_empty():
		return {}
	return {
		"id": companion_id,
		"name": str(rec.get("name", companion_id)),
		"attrs": attr_rows(rec),
		"port_passive": derive_port_passive(rec),
		"naval_passive": derive_naval_passive(rec),
		"active": _active_ids.has(companion_id),
		"cap": cap(),
		"can_deploy": can_deploy(companion_id),
	}


# ── 状态读取 ──────────────────────────────────────────

func _load_state() -> void:
	var block := _load_companions_block()
	_current_block = block
	var active_src = _query_game_active()
	var active: Array = _copy_string_array(active_src) if active_src != null else _copy_string_array(block.get("active_ids", []))
	_active_ids = _clean_roster_ids(active)
	if _override_active != null:
		_active_ids = _clean_roster_ids(_copy_string_array(_override_active))

	var recruited_src = _query_game_recruited()
	var recruited: Array = _copy_string_array(recruited_src) if recruited_src != null else []
	if recruited.is_empty():
		recruited = _recruited_from_block(block)
	if _override_recruited != null:
		recruited = _copy_string_array(_override_recruited)
	_recruited_ids = _clean_roster_ids(recruited)
	for cid in _active_ids:
		if not _recruited_ids.has(cid):
			_recruited_ids.append(cid)

	if _override_rank != null:
		_rank = maxi(0, int(_override_rank))
	else:
		_rank = _query_title_rank()


func _save_state() -> void:
	if not _persist_enabled:
		return
	var block := _normalize_block(_current_block)
	block["active_ids"] = _active_ids.duplicate()
	_current_block = block
	if _override_v5 != null:
		_override_v5 = block.duplicate(true)
	var gs := _root_node("GameState")
	if gs == null:
		return
	if gs.has_method("set_companions_v5"):
		gs.call("set_companions_v5", block.duplicate(true))
	elif gs.has_method("set_companion_state"):
		gs.call("set_companion_state", block.duplicate(true))
	gs.set_meta("companions_v5", block.duplicate(true))
	if gs.has_method("set_active_companion_ids"):
		gs.call("set_active_companion_ids", _active_ids.duplicate())


func _load_companions_block() -> Dictionary:
	var raw: Dictionary = {}
	var gs := _root_node("GameState")
	var sl := _root_node("SaveLoad")
	if sl != null:
		var cached = sl.get("_companions_v5_cache")
		if typeof(cached) == TYPE_DICTIONARY:
			_merge_block(raw, cached)
	if gs != null:
		var meta = gs.get_meta("companions_v5", {})
		if typeof(meta) == TYPE_DICTIONARY:
			_merge_block(raw, meta)
		var prop = gs.get("companions_v5")
		if typeof(prop) == TYPE_DICTIONARY:
			_merge_block(raw, prop)
		for m in ["get_companions_v5", "companions_v5_state", "get_companion_state"]:
			if gs.has_method(m):
				var got = gs.call(m)
				if typeof(got) == TYPE_DICTIONARY:
					_merge_block(raw, got)
					break
	if _override_v5 != null:
		_merge_block(raw, _override_v5)
	return _normalize_block(raw)


func _merge_block(dst: Dictionary, src: Dictionary) -> void:
	for key in src.keys():
		var val = src[key]
		if typeof(val) == TYPE_DICTIONARY and typeof(dst.get(key)) == TYPE_DICTIONARY:
			_merge_block(dst[key], val)
		elif typeof(val) == TYPE_DICTIONARY:
			dst[key] = (val as Dictionary).duplicate(true)
		else:
			dst[key] = val


func _normalize_block(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY:
		out = (raw as Dictionary).duplicate(true)
	out["active_ids"] = _copy_string_array(out.get("active_ids", []))
	var posts: Dictionary = {}
	var raw_posts = out.get("assigned_posts", {})
	for role in ROLE_ORDER:
		posts[role] = ""
	if typeof(raw_posts) == TYPE_DICTIONARY:
		for role in ROLE_ORDER:
			var v = (raw_posts as Dictionary).get(role, "")
			if typeof(v) == TYPE_STRING:
				posts[role] = v
	out["assigned_posts"] = posts
	var bonds: Dictionary = {}
	var raw_bonds = out.get("bond_flags", {})
	if typeof(raw_bonds) == TYPE_DICTIONARY:
		for key in (raw_bonds as Dictionary).keys():
			var v = (raw_bonds as Dictionary)[key]
			if typeof(key) == TYPE_STRING and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT):
				bonds[str(key)] = int(v)
	out["bond_flags"] = bonds
	out["unpaid_months"] = maxi(0, int(out.get("unpaid_months", 0)))
	out["exempt_skip_years"] = true
	var locks: Dictionary = {}
	var raw_locks = out.get("fate_locks", {})
	if typeof(raw_locks) == TYPE_DICTIONARY:
		for key in (raw_locks as Dictionary).keys():
			var v = (raw_locks as Dictionary)[key]
			if typeof(key) == TYPE_STRING and typeof(v) == TYPE_DICTIONARY:
				locks[str(key)] = (v as Dictionary).duplicate(true)
	out["fate_locks"] = locks
	return out


func _recruited_from_block(block: Dictionary) -> Array:
	var out: Array = []
	for key in ["recruited_ids", "recruited", "roster_ids"]:
		out.append_array(_copy_string_array(block.get(key, [])))
	var bonds = block.get("bond_flags", {})
	if typeof(bonds) == TYPE_DICTIONARY:
		for cid in (bonds as Dictionary).keys():
			if typeof(cid) == TYPE_STRING and not out.has(cid):
				out.append(cid)
	return out


func _query_game_active():
	var gs := _root_node("GameState")
	if gs == null:
		return null
	for m in ["get_active_companion_ids", "active_companion_ids", "get_active_companions", "active_companions", "companion_active_ids"]:
		if gs.has_method(m):
			var got = _parse_id_list(gs.call(m))
			if got != null:
				return got
	for p in ["active_companion_ids", "active_companions", "companion_active_ids"]:
		var got = _parse_id_list(gs.get(p))
		if got != null:
			return got
	return null


func _query_game_recruited():
	var gs := _root_node("GameState")
	if gs == null:
		return null
	for m in ["get_recruited_companion_ids", "get_recruited_companions", "recruited_companions", "companion_roster_ids"]:
		if gs.has_method(m):
			var got = _parse_id_list(gs.call(m))
			if got != null:
				return got
	for p in ["recruited_companion_ids", "recruited_companions"]:
		var got = _parse_id_list(gs.get(p))
		if got != null:
			return got
	var flags = gs.get("flags")
	if typeof(flags) == TYPE_DICTIONARY:
		var out: Array = []
		for key in (flags as Dictionary).keys():
			var ks := str(key)
			if ks.begins_with("comp_bond_"):
				out.append(ks.trim_prefix("comp_bond_"))
		return out
	return null


func _parse_id_list(val):
	if typeof(val) == TYPE_ARRAY:
		var out: Array = []
		for item in val:
			if typeof(item) == TYPE_STRING:
				out.append(str(item))
			elif typeof(item) == TYPE_DICTIONARY:
				var id := str((item as Dictionary).get("id", ""))
				if id != "":
					out.append(id)
		return out
	if typeof(val) == TYPE_DICTIONARY:
		var d: Dictionary = val
		if d.has("active_ids"):
			return _parse_id_list(d.get("active_ids"))
		return null
	return null


func _query_title_rank() -> int:
	var gs := _root_node("GameState")
	if gs == null:
		return 0
	for m in ["companion_title_rank", "get_title_rank", "title_rank"]:
		if gs.has_method(m):
			var got = _rank_from_value(gs.call(m), gs)
			if got >= 0:
				return got
	for p in ["companion_title_rank", "title_rank"]:
		var got = _rank_from_value(gs.get(p), gs)
		if got >= 0:
			return got
	return 0


func _rank_from_value(val, gs: Node) -> int:
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return maxi(0, int(val))
	if typeof(val) == TYPE_DICTIONARY:
		var d: Dictionary = val
		for key in ["rank", "tier", "rank_index", "title_rank"]:
			if d.has(key) and (typeof(d[key]) == TYPE_INT or typeof(d[key]) == TYPE_FLOAT):
				return maxi(0, int(d[key]))
		var idx := _title_index(d, gs)
		if idx >= 0:
			return idx
		return -1
	if typeof(val) == TYPE_STRING:
		var idx := _title_index({"id": str(val)}, gs)
		return idx if idx >= 0 else -1
	return -1


func _title_index(rec: Dictionary, gs: Node) -> int:
	var titles: Array = []
	if gs != null and gs.has_method("title_ranks"):
		var got = gs.call("title_ranks")
		if typeof(got) == TYPE_ARRAY:
			titles = got
	var rid := str(rec.get("id", ""))
	var rname := str(rec.get("name", ""))
	for i in range(titles.size()):
		var t = titles[i]
		if typeof(t) != TYPE_DICTIONARY:
			continue
		var td: Dictionary = t
		if rid != "" and str(td.get("id", "")) == rid:
			return i
		if rname != "" and str(td.get("name", "")) == rname:
			return i
	return -1


func _root_node(node_name: String) -> Node:
	if is_inside_tree():
		var own := get_node_or_null("/root/" + node_name)
		if own != null:
			return own
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var r := (loop as SceneTree).root
		if r != null:
			return r.get_node_or_null(NodePath(node_name))
	return null


func _clean_roster_ids(ids: Array) -> Array:
	var out: Array = []
	for item in ids:
		var cid := str(item)
		if cid == "" or out.has(cid):
			continue
		if _Roster.get_by_id(cid).is_empty():
			continue
		out.append(cid)
	return out


func _copy_string_array(val) -> Array:
	var out: Array = []
	if typeof(val) != TYPE_ARRAY:
		return out
	for item in val:
		if typeof(item) == TYPE_STRING:
			var s := str(item)
			if s != "" and not out.has(s):
				out.append(s)
	return out


func _filter_valid(f: String) -> bool:
	for row in FILTERS:
		if str(row[0]) == f:
			return true
	return false


# ── 版面 ─────────────────────────────────────────────

func _build() -> void:
	if _built:
		return
	_built = true
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.024, 0.018, 0.82) if UiTheme.IS_JUANBEN else Color(UiTheme.DIM, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	_sheet = PanelContainer.new()
	_sheet.name = "CompanionDeckSheet"
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.offset_left = 34
	_sheet.offset_top = 14
	_sheet.offset_right = -34
	_sheet.offset_bottom = -18
	_sheet.add_theme_stylebox_override("panel", UiTheme.panel())
	add_child(_sheet)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 16)
	_sheet.add_child(margin)

	var col := VBoxContainer.new()
	col.name = "Layout"
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var head := HBoxContainer.new()
	head.name = "Header"
	head.add_theme_constant_override("separation", 12)
	col.add_child(head)

	var title := Art.label("随船伙伴", UiTheme.SIZE_HEAD, UiTheme.GOLD)
	title.name = "Title"
	UiTheme.style_heading(title)
	head.add_child(title)

	var sub := VBoxContainer.new()
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_theme_constant_override("separation", 1)
	head.add_child(sub)
	_summary_lbl = Art.label("", UiTheme.SIZE_FOOT, UiTheme.TEXT_DIM)
	_summary_lbl.name = "Summary"
	_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_child(_summary_lbl)
	_cap_lbl = Art.label("", UiTheme.SIZE_FOOT, UiTheme.TIDE)
	_cap_lbl.name = "Cap"
	sub.add_child(_cap_lbl)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "合上"
	UiTheme.style_button(close_btn)
	close_btn.pressed.connect(close_page)
	head.add_child(close_btn)

	var tabs := HBoxContainer.new()
	tabs.name = "Filters"
	tabs.add_theme_constant_override("separation", 8)
	col.add_child(tabs)
	for row in FILTERS:
		var key := str(row[0])
		var btn := Button.new()
		btn.name = "Filter_" + key
		btn.text = str(row[1])
		btn.toggle_mode = false
		UiTheme.style_chip(btn)
		btn.pressed.connect(func(): set_filter(key))
		tabs.add_child(btn)
		_filter_buttons[key] = btn
	var hint := Art.label("点「上船」调派随行；随船人数受职衔档序约束。", UiTheme.SIZE_FOOT, UiTheme.TEXT_DIM)
	hint.name = "Hint"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tabs.add_child(hint)

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)

	_list_host = VBoxContainer.new()
	_list_host.name = "List"
	_list_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_host.add_theme_constant_override("separation", 10)
	_scroll.add_child(_list_host)


func _update_header() -> void:
	var rank_label := _rank_label(_rank)
	if _summary_lbl != null:
		_summary_lbl.text = "在船 %d 人　已识 %d 人　全册 %d 人" % [
			_active_ids.size(), _recruited_ids.size(), _Roster.count()
		]
	if _cap_lbl != null:
		_cap_lbl.text = "职衔：%s　随船名额：%d / %d" % [rank_label, _active_ids.size(), cap()]
	for key in _filter_buttons.keys():
		var btn: Button = _filter_buttons[key]
		if btn == null or not is_instance_valid(btn):
			continue
		UiTheme.style_chip(btn, key == _filter)


func _rebuild_list() -> void:
	if _list_host == null:
		return
	for child in _list_host.get_children():
		_list_host.remove_child(child)
		child.queue_free()
	var shown := 0
	var recs := _Roster.get_all()
	recs.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	var grid := GridContainer.new()
	grid.name = "CardGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_list_host.add_child(grid)
	for rec in recs:
		if typeof(rec) != TYPE_DICTIONARY:
			continue
		var cid := str((rec as Dictionary).get("id", ""))
		if cid == "" or not _visible_in_filter(cid):
			continue
		grid.add_child(_make_card(rec as Dictionary))
		shown += 1
	if shown == 0:
		var empty := Art.label("这一类暂无伙伴。", UiTheme.SIZE_BODY, UiTheme.TEXT_DIM)
		empty.name = "Empty"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list_host.add_child(empty)


func _visible_in_filter(cid: String) -> bool:
	if _filter == "onboard":
		return _active_ids.has(cid)
	if _filter == "recruited":
		return _recruited_ids.has(cid)
	return true


func _ink(c: Color) -> Color:
	return UiTheme.on_paper(c) if UiTheme.IS_JUANBEN else c


func _make_card(rec: Dictionary) -> PanelContainer:
	var cid := str(rec.get("id", ""))
	var card := PanelContainer.new()
	card.name = "Card_" + cid
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UiTheme.card())
	card.set_meta("companion_id", cid)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	card.add_child(pad)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	pad.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	var nm := Art.label(str(rec.get("name", cid)), UiTheme.SIZE_CARD, _ink(UiTheme.TEXT))
	nm.name = "Name"
	top.add_child(nm)
	if bool(rec.get("p1", false)):
		var p1 := Art.label("P1", UiTheme.SIZE_FOOT, _ink(UiTheme.TIDE))
		p1.name = "P1"
		top.add_child(p1)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var active := _active_ids.has(cid)
	var status := Art.label("在船" if active else "未在船", UiTheme.SIZE_FOOT, _ink(UiTheme.MOSS if active else UiTheme.TEXT_DIM))
	status.name = "Status"
	top.add_child(status)

	var btn := Button.new()
	btn.name = "ToggleButton"
	UiTheme.style_button(btn, active)
	if active:
		btn.text = "下船"
		btn.pressed.connect(func(): _on_toggle_pressed(cid))
	else:
		var chk: Dictionary = _Roster.can_recruit(_active_ids, cid, _rank)
		if bool(chk.get("ok", false)):
			btn.text = "上船"
			btn.pressed.connect(func(): _on_toggle_pressed(cid))
		else:
			btn.text = "名额已满" if str(chk.get("reason", "")) == _Roster.REASON_CAP_REACHED else "不可调派"
			btn.disabled = true
	top.add_child(btn)

	var duty_lbl := Art.label(_duty_line(rec), UiTheme.SIZE_FOOT, _ink(UiTheme.TEXT_DIM))
	duty_lbl.name = "Duty"
	duty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(duty_lbl)

	var attrs_row := HBoxContainer.new()
	attrs_row.name = "Attrs"
	attrs_row.add_theme_constant_override("separation", 12)
	col.add_child(attrs_row)
	var rows := attr_rows(rec)
	for row in rows:
		var key := str(row["key"])
		var lbl := Art.label("%s %d" % [str(row["label"]), int(row["value"])], UiTheme.SIZE_FOOT, _ink(UiTheme.TEXT))
		lbl.name = "Attr_" + key
		lbl.set_meta("attr_key", key)
		lbl.set_meta("attr_value", int(row["value"]))
		attrs_row.add_child(lbl)

	var port_lbl := Art.label("港务：" + derive_port_passive(rec), UiTheme.SIZE_FOOT, _ink(UiTheme.TIDE))
	port_lbl.name = "PortPassive"
	port_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(port_lbl)

	var naval_lbl := Art.label("海战：" + derive_naval_passive(rec), UiTheme.SIZE_FOOT, _ink(UiTheme.GOLD))
	naval_lbl.name = "NavalPassive"
	naval_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(naval_lbl)

	return card


func _on_toggle_pressed(cid: String) -> void:
	if _active_ids.has(cid):
		undeploy(cid)
	else:
		deploy(cid)


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		close_page()


func _unhandled_input(event: InputEvent) -> void:
	if _closing:
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventAction):
		return
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and (event as InputEventKey).keycode == KEY_ESCAPE):
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		close_page()


# ── 文案派生 ──────────────────────────────────────────

static func attr_rows(rec: Dictionary) -> Array:
	var attrs = rec.get("attrs", {})
	var out: Array = []
	for key in ATTR_KEYS:
		var val := 0
		if typeof(attrs) == TYPE_DICTIONARY and (attrs as Dictionary).has(key):
			var v = (attrs as Dictionary)[key]
			if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				val = int(v)
		out.append({"key": key, "label": str(ATTR_LABELS.get(key, key)), "value": val})
	return out


static func derive_port_passive(rec: Dictionary) -> String:
	var parts: Array = []
	var hook = rec.get("port_hook", null)
	if typeof(hook) == TYPE_DICTIONARY and not (hook as Dictionary).is_empty():
		var h: Dictionary = hook
		var ports: Array = []
		var raw_ports = h.get("ports", [])
		if typeof(raw_ports) == TYPE_ARRAY:
			for p in raw_ports:
				ports.append(_port_label(str(p)))
		var where := "、".join(PackedStringArray(ports)) if not ports.is_empty() else "列港"
		var facility := str(h.get("facility", ""))
		var effect := str(h.get("effect", ""))
		var effect_text := str(EFFECT_LABELS.get(effect, effect))
		var seg := "%s%s" % [where, facility]
		if effect_text != "":
			seg += "：" + effect_text
		var cd := int(h.get("cooldown_days", 0))
		if cd > 0:
			seg += "；%d 日一回" % cd
		parts.append(seg)
	var duty_bonus = rec.get("duty_bonus", null)
	if typeof(duty_bonus) == TYPE_DICTIONARY and not (duty_bonus as Dictionary).is_empty():
		var db: Dictionary = duty_bonus
		var role := str(db.get("role", ""))
		var role_text := str(ROLE_LABELS.get(role, role))
		var add := int(db.get("level_add", 1))
		var regions: Array = []
		var rr = db.get("region_match", [])
		if typeof(rr) == TYPE_ARRAY:
			for rg in rr:
				regions.append(_port_label(str(rg)))
		var seg2 := "兼领%s，%s品级增 %d（封顶三级）" % [role_text, "、".join(PackedStringArray(regions)), add]
		parts.append(seg2)
	if not parts.is_empty():
		return "；".join(PackedStringArray(parts))

	var niche_parts := _niche_notes(rec, ["leg", "tariff", "wage_discount", "goods"])
	if not niche_parts.is_empty():
		return "；".join(PackedStringArray(niche_parts))
	var home := _port_label(str(_duty(rec).get("home_port", "")))
	var role_bits := _role_bits(rec)
	var fallback: Array = []
	if home != "":
		fallback.append("常泊" + home)
	if not role_bits.is_empty():
		fallback.append("可任" + "、".join(PackedStringArray(role_bits)))
	if fallback.is_empty():
		return "港务未录"
	return "；".join(PackedStringArray(fallback))


static func derive_naval_passive(rec: Dictionary) -> String:
	var parts: Array = []
	var duty := _duty(rec)
	var battle: Array = _string_list(duty.get("battle", []))
	var note := str(duty.get("battle_note", ""))
	var tr := _traits(rec)
	var applicable := battle.has("yazhen") or battle.has("chihou") or battle.has("chuanzhang")
	var hook = rec.get("combat_hook", null)
	if typeof(hook) == TYPE_DICTIONARY and not (hook as Dictionary).is_empty():
		var h: Dictionary = hook
		var add := int(h.get("captain_power_add", 0))
		if add > 0:
			if applicable:
				var label := "押阵" if battle.has("yazhen") else "副位押阵"
				parts.append("%s：武勇余量增 %d（封顶 1.5）" % [label, add])
			else:
				parts.append("不预接舷战位，押阵增量按 0 计")
		if _is_steady_default(rec):
			parts.append("临阵稳住士气一次")
		if note != "":
			parts.append(note)
		_append_combat_niches(parts, rec)
		if battle.has("shenu") and not _has_archer_note(rec):
			var mul := _archer_multiplier(rec)
			if mul < 0.999:
				parts.append("射手：接舷前弓弩压阵，敌方白刃 ×%.2f" % mul)
		if battle.has("chihou") and (_scout_ok(rec) or h.has("flee_bonus") or h.has("scout_bonus")) and not _has_scout_note(rec):
			parts.append("斥候：弃战掷骰 +0.05（封顶 0.9）")
		var hook_dive := h.has("dive_loss_mul") or h.has("loss_mul") or h.has("sailor_loss_mul")
		if battle.has("chihou") and (tr.has("qianshui") or tr.has("yinshui") or hook_dive) and not _has_dive_note(rec):
			parts.append("%s：白刃失利折损 ×0.75" % ("潜水" if tr.has("qianshui") else "泅水"))
		if battle.has("yazhen") and tr.has("xianqu") and not _has_xianqu_note(rec):
			parts.append("先驱：押阵余量 8 → 12")
		if parts.is_empty():
			parts.append("海战被动未录")
		return "；".join(PackedStringArray(parts))

	var slots: Array = []
	for s in battle:
		slots.append(str(BATTLE_LABELS.get(s, s)))
	if not battle.is_empty():
		var xianqu := tr.has("xianqu")
		var allowance := 12 if xianqu else 8
		if battle.has("yazhen"):
			parts.append("押阵：接舷领阵，武勇余量增 %d（封顶 1.5）" % allowance)
		elif battle.has("chihou") or battle.has("chuanzhang"):
			parts.append("副位押阵：武勇余量增 %d；战位%s" % [allowance, "、".join(PackedStringArray(slots))])
		else:
			parts.append("战位：" + "、".join(PackedStringArray(slots)))
		if battle.has("shenu") and not _has_archer_note(rec):
			var mul2 := _archer_multiplier(rec)
			if mul2 < 0.999:
				parts.append("射手：接舷前弓弩压阵，敌方白刃 ×%.2f" % mul2)
		if battle.has("chihou") and _scout_ok(rec) and not _has_scout_note(rec):
			parts.append("斥候：弃战掷骰 +0.05（封顶 0.9）")
	if note != "":
		parts.append(note)
	_append_combat_niches(parts, rec)
	if battle.has("chihou") and (tr.has("qianshui") or tr.has("yinshui")) and not _has_dive_note(rec):
		var word := "潜水" if tr.has("qianshui") else "泅水"
		parts.append("%s：白刃失利折损 ×0.75" % word)
	if battle.has("yazhen") and tr.has("xianqu") and not _has_xianqu_note(rec):
		parts.append("先驱：押阵余量 8 → 12")
	if _is_steady_default(rec) and not _has_steady_note(parts):
		parts.append("临阵稳住士气一次")
	if parts.is_empty():
		return "随船同行，不预接舷战位"
	return "；".join(PackedStringArray(parts))


static func _duty(rec: Dictionary) -> Dictionary:
	var d = rec.get("duty", {})
	return d if typeof(d) == TYPE_DICTIONARY else {}


static func _traits(rec: Dictionary) -> Array:
	return _string_list(rec.get("traits", []))


static func _string_list(val) -> Array:
	var out: Array = []
	if typeof(val) == TYPE_ARRAY:
		for item in val:
			if typeof(item) == TYPE_STRING and str(item) != "":
				out.append(str(item))
	return out


static func _niche_notes(rec: Dictionary, kinds: Array = []) -> Array:
	var out: Array = []
	var niche = rec.get("niche", [])
	if typeof(niche) == TYPE_ARRAY:
		for item in niche:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var n: Dictionary = item
			if not kinds.is_empty() and not kinds.has(str(n.get("kind", ""))):
				continue
			var note := str(n.get("note", n.get("name", "")))
			if note != "" and not out.has(note):
				out.append(note)
				continue
			var slot := str(n.get("slot", ""))
			if note == "" and str(n.get("kind", "")) == "combat":
				out.append(str(BATTLE_LABELS.get(slot, slot)) if slot != "" else "接舷战位")
	return out


static func _append_combat_niches(parts: Array, rec: Dictionary) -> void:
	var niche = rec.get("niche", [])
	if typeof(niche) != TYPE_ARRAY:
		return
	for item in niche:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var n: Dictionary = item
		var kind := str(n.get("kind", ""))
		var slot := str(n.get("slot", ""))
		if kind != "combat" and slot == "":
			continue
		var note := str(n.get("note", ""))
		if note == "":
			continue
		if not parts.has(note):
			parts.append(note)


static func _has_explicit_enemy_mul(rec: Dictionary) -> bool:
	var hook = rec.get("combat_hook", null)
	if typeof(hook) == TYPE_DICTIONARY:
		var h: Dictionary = hook
		if h.has("enemy_melee_mul") or h.has("bow_mul") or h.has("enemy_melee_factor"):
			return true
	for note in _niche_notes(rec, ["combat"]):
		if str(note).find("敌方白刃") >= 0:
			return true
	return false


static func _has_archer_note(rec: Dictionary) -> bool:
	for note in _niche_notes(rec, ["combat"]):
		var s := str(note)
		if s.find("敌方白刃") >= 0 or s.find("弓弩") >= 0 or s.find("吹筒") >= 0 or s.find("标枪") >= 0:
			return true
	return false


static func _attr_of(rec: Dictionary, key: String, fallback: float = 0.0) -> float:
	var attrs = rec.get("attrs", {})
	if typeof(attrs) == TYPE_DICTIONARY and (attrs as Dictionary).has(key):
		var v = (attrs as Dictionary)[key]
		if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
			return float(v)
	var raw = rec.get(key, null)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return float(raw)
	return fallback


static func _scout_ok(rec: Dictionary) -> bool:
	return _traits(rec).has("chihou") and _attr_of(rec, "hang", 0.0) >= 40.0


static func _archer_multiplier(rec: Dictionary) -> float:
	var hook = rec.get("combat_hook", null)
	if typeof(hook) == TYPE_DICTIONARY:
		var h: Dictionary = hook
		for key in ["enemy_melee_mul", "enemy_melee_factor", "bow_mul"]:
			if h.has(key):
				var hv = h[key]
				if typeof(hv) == TYPE_INT or typeof(hv) == TYPE_FLOAT:
					if float(hv) > 0.0 and float(hv) <= 1.0:
						return float(hv)
	for note in _niche_notes(rec, ["combat"]):
		var s := str(note)
		if s.find("敌方白刃") < 0 and s.find("弓弩") < 0 and s.find("吹筒") < 0 and s.find("标枪") < 0:
			continue
		var idx := s.find("×")
		if idx >= 0:
			var tail := s.substr(idx + 1)
			var num := ""
			for i in range(tail.length()):
				var ch := tail[i]
				if (ch >= "0" and ch <= "9") or ch == ".":
					num += ch
				elif num != "":
					break
			if num != "":
				var v := float(num)
				if v > 0.0 and v <= 1.0:
					return v
	var tr := _traits(rec)
	var wu := _attr_of(rec, "wu", 0.0)
	if tr.has("chuitong"):
		return 0.95 if wu >= 50.0 else 1.0
	if tr.has("biaoqiang"):
		return 0.97
	if tr.has("gongnu"):
		return 0.95 if wu >= 60.0 else 0.97
	return 0.95 if wu >= 60.0 else 0.97


static func _has_scout_note(rec: Dictionary) -> bool:
	for note in _niche_notes(rec, ["combat"]):
		if str(note).find("斥候") >= 0 or str(note).find("弃战") >= 0:
			return true
	return false


static func _has_dive_note(rec: Dictionary) -> bool:
	for note in _niche_notes(rec, ["combat"]):
		if str(note).find("潜水") >= 0 or str(note).find("泅水") >= 0:
			return true
	return false


static func _has_xianqu_note(rec: Dictionary) -> bool:
	for note in _niche_notes(rec, ["combat"]):
		if str(note).find("先驱") >= 0:
			return true
	return false


static func _has_steady_note(parts: Array) -> bool:
	for p in parts:
		if str(p).find("稳住") >= 0:
			return true
	return false


static func _is_steady_default(rec: Dictionary) -> bool:
	var hook = rec.get("combat_hook", null)
	if typeof(hook) == TYPE_DICTIONARY:
		var h: Dictionary = hook
		if h.has("morale_steady"):
			return bool(h["morale_steady"])
		return true
	if bool(rec.get("p1", false)):
		return true
	var battle := _string_list(_duty(rec).get("battle", []))
	if not battle.is_empty():
		return true
	return not _niche_notes(rec, ["combat"]).is_empty()


static func _duty_line(rec: Dictionary) -> String:
	var bits: Array = []
	var role_bits := _role_bits(rec)
	if not role_bits.is_empty():
		bits.append("职事 " + "、".join(PackedStringArray(role_bits)))
	var battle := _string_list(_duty(rec).get("battle", []))
	if not battle.is_empty():
		var slots: Array = []
		for s in battle:
			slots.append(str(BATTLE_LABELS.get(s, s)))
		bits.append("战位 " + "、".join(PackedStringArray(slots)))
	else:
		bits.append("不预接舷战位")
	var home := _port_label(str(_duty(rec).get("home_port", "")))
	if home != "":
		bits.append("常泊" + home)
	return "　".join(PackedStringArray(bits))


static func _role_bits(rec: Dictionary) -> Array:
	var out: Array = []
	var roles = _duty(rec).get("roles", {})
	if typeof(roles) == TYPE_DICTIONARY:
		for role in ROLE_ORDER:
			if (roles as Dictionary).has(role):
				var lv = int((roles as Dictionary)[role])
				out.append("%s %d 级" % [str(ROLE_LABELS.get(role, role)), lv])
		for role in (roles as Dictionary).keys():
			if not ROLE_ORDER.has(str(role)):
				out.append("%s %d 级" % [str(role), int((roles as Dictionary)[role])])
	return out


static func _rank_label(rank: int) -> String:
	return str(RANK_LABELS[clampi(rank, 0, RANK_LABELS.size() - 1)])


static func _port_label(port_id: String) -> String:
	if port_id == "":
		return ""
	_ensure_port_names()
	return str(_port_names.get(port_id, port_id))


static func _ensure_port_names() -> void:
	if not _port_names.is_empty():
		return
	_port_names = {}
	var f := FileAccess.open("res://data/ports.json", FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var raw = (parsed as Dictionary).get("ports", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY:
			var id := str((item as Dictionary).get("id", ""))
			if id != "":
				_port_names[id] = str((item as Dictionary).get("name", id))
