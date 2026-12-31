extends RefCounted
## 从 Main.gd 原样搬出（Wave 2A 拆解控制器）。
## SceneRunner：场景装载、底图、调查页 / 对白条、画上可点物事、决选回调、效果结算与过场题签。
## 自 Main.gd 搬出，Main 留同名同签名的一行转发（传 self 作 main）；状态与节点仍归 Main，经 main 取；这里不存状态。
## 正文上屏时交 VoiceLines 配已录台词（headless 安全）；切场景 / 择项时停声。


const _VO := preload("res://scripts/audio/VoiceLines.gd")


static func load_scene(main: Control, scene_id: String) -> void:
	var overdue := GameState.tick_contract()
	main._load_scene_inner(scene_id)
	if overdue != "":
		main.log_msg(overdue)
	main.update_status_panel()


static func load_scene_inner(main: Control, scene_id: String) -> void:
	_VO.stop()
	_prologue_autoplay_leave(main)
	if main.has_method("_close_town_map"):
		main.call("_close_town_map", false)
	# 旧档：兴化海口从前也开守城页，在海口开过城防的档读回海口，直接入城（城防没了结，不给带「看风」的寻常港页）
	if scene_id == "xinghua_harbor" and GameState.siege_open() and not GameState.is_ended():
		main.log_msg(main.SIEGE_ENTER_LOG); main._SFX.play(main, &"siege_gate")  # lane w54-audio：城门合上（同行接，拍板清单按行号引着下文）
		scene_id = "xinghua"
	if main.current_scene_id != "" and main.current_scene_id != scene_id:
		main.previous_scene_id = main.current_scene_id
	main.current_scene_id = scene_id
	main._clear_stage_spots()

	# 设施场景由代码动态生成，不走 scenes.json。
	# city_* 是序章共用 id，不能按后缀收成 _setup_*(「city」)。
	if not scene_id.begins_with("city_"):
		for suffix in main.FACILITY_SUFFIXES:
			if scene_id.ends_with(suffix):
				main._setup_dynamic_scene(scene_id, suffix)
				return

	var scene_data = GameManager.get_scene_by_id(scene_id)
	if not scene_data.is_empty() and not GameState.scene_unlocked(scene_data):
		main.log_msg("这条路还没到时候。")
		var fallback := GameState.last_port
		if fallback == "" or fallback == scene_id:
			fallback = "quanzhou"
		main.load_scene(fallback)
		return
	if scene_data.is_empty():
		# scenes.json 只为少数港口写了剧情场景；其余按 ports.json 生成通用港口界面。
		# 流求、博多的正文不占用港口 id（ryukyu_bay / hakata_ledger，按云端 00b4 定名），
		# 否则海图回港进剧情、不记 visited_ports，牙行也进不去。
		var pdef := GameManager.get_port_by_id(scene_id)
		if not pdef.is_empty():
			GameState.last_port = scene_id
			main._apply_background("port", scene_id)
			main._setup_port_mode({
				"title": pdef.get("name", scene_id),
				"facilities": main.GENERIC_FACILITIES,
			})
			main._on_enter_port(scene_id)
			return
		main._setup_missing_scene(scene_id)
		return

	var type = scene_data.get("type", "scene")
	var loc = scene_data.get("location", "")
	var own_bg := str(scene_data.get("bg", ""))
	if str(scene_id).begins_with("cg_"):
		# 卷首题名压标题主视觉；没登记专属图的 title 页（四方沙盘里还缺的）也回落它。
		# 其余 cg_ 序章页缺专属图时压兴化海口酒棚。底图按油画原色，不再压夜色：
		# 夜色把饱和度砍到 0.58、再偏蓝，和厚涂油画不是一路。
		# H4：PROLOGUE_PAGE_BG 里登记了、文件也在的页换专属底图；缺图照旧回落这两张，不走 _set_background_file 的海路图兜底
		var page_bg: String = main._prologue_page_bg(scene_id)
		if page_bg != "":
			main._set_background_file(page_bg)
		elif type == "title":
			main._set_background_file("bg_world_map.jpg")
		else:
			main._set_background_file(main.PROLOGUE_BG)
		# 序章页不再压 night。_set_background_file 已按结局/其余分开调色。
	elif own_bg != "":
		main._set_background_file(own_bg)
	else:
		main._apply_background(type, loc)

	if type == "title":
		main._setup_title_mode(scene_data)
		_prologue_autoplay_enter(main, scene_data)
	elif type == "port":
		GameState.last_port = scene_id
		main._setup_port_mode(scene_data)
		main._on_enter_port(scene_id)
	else:
		# 节拍幕不论从哪条路演到（抵港节拍 / 上一幕的选项 / 序章一路点下来）都记名，演过的不再重演（lane w53-6）
		main._note_beat_scene(scene_id)
		main._setup_investigation_mode(scene_data)
		var spoken_body: String = str(main.body_text.text).strip_edges()
		if spoken_body != "":
			_VO.try_play_from_text(main, spoken_body)
		_prologue_autoplay_enter(main, scene_data)


static func prologue_page_bg(main: Control, scene_id: String, table: Dictionary = main.PROLOGUE_PAGE_BG) -> String:
	var file := str(table.get(scene_id, ""))
	if file != "" and FileAccess.file_exists("res://assets/" + file):
		return file
	return ""


static func apply_background(main: Control, type: String, loc: String) -> void:
	var file: String = main.FALLBACK_BG
	if GameState.is_ended() and main.ENDING_BG.has(GameState.ended):
		file = main.ENDING_BG[GameState.ended]
	elif type == "title":
		file = "bg_world_map.jpg"
	elif main.PORT_BG.has(loc):
		file = main._port_bg(loc)
	main._set_background_file(file)


static func port_bg(main: Control, loc: String) -> String:
	var status := Economy.war_status(loc)
	var status_ok := status != "loyal"
	if str(main.PORT_STATUS_BG_SIEGE_ONLY.get(loc, "")) == status and not GameState.siege_open():
		status_ok = false
	if status_ok and main._port_bg_has("bg_%s_%s.jpg" % [loc, status]):
		return "bg_%s_%s.jpg" % [loc, status]
	var year := 0
	for y in main.PORT_YEAR_BG.get(loc, []):
		if int(y) <= Calendar.year and int(y) > year:
			year = int(y)
	if year > 0 and main._port_bg_has("bg_%s_%d.jpg" % [loc, year]):
		return "bg_%s_%d.jpg" % [loc, year]
	var season := str(main.PORT_SEASON_BY_MONTH[clampi(Calendar.month, 1, 12) - 1])
	season = str(main.PORT_SEASON_BORROW.get(loc, {}).get(season, season))
	if main._port_bg_has("bg_%s_%s.jpg" % [loc, season]):
		return "bg_%s_%s.jpg" % [loc, season]
	return str(main.PORT_BG.get(loc, main.FALLBACK_BG))


static func port_bg_has(main: Control, file_name: String) -> bool:
	if main._port_bg_probe is Dictionary:
		return (main._port_bg_probe as Dictionary).has(file_name)
	return FileAccess.file_exists("res://assets/" + file_name)


static func refresh_port_bg(main: Control) -> void:
	if GameState.is_ended() or not main.PORT_BG.has(main.current_scene_id):
		return
	var file: String = main._port_bg(main.current_scene_id)
	if file != main._bg_file:
		main._set_background_file(file)


static func set_background_file(main: Control, file_name: String) -> void:
	var tex := GameManager.load_texture("res://assets/" + file_name)
	if tex == null and file_name != main.FALLBACK_BG:
		# bg_world_map.jpg 等尚未落地的资产：宁可显示通用航海图，也不留上一屏或黑底
		push_warning("背景图缺失：%s，回落 %s" % [file_name, main.FALLBACK_BG])
		tex = GameManager.load_texture("res://assets/" + main.FALLBACK_BG)
		file_name = main.FALLBACK_BG
	if tex != null:
		main.background.texture = tex
		main._bg_file = file_name  # 云端 load_texture 按字节解码，纹理没有 resource_path，门禁靠这个名字核对
		main._grade_backdrop(file_name)


static func drop_children(main: Control, box: Node) -> void:
	var stale: Array = box.get_children()
	for child in stale:
		box.remove_child(child)
		child.queue_free()


static func enter_panel_mode(main: Control) -> void:
	main._dismiss_banner()
	main._clear_stage_spots()
	main._frame_sheet(false)
	main.title_mode.visible = false
	main.port_mode.visible = false
	main.npc_mode.visible = false
	main.investigation_mode.visible = true
	main._drop_children(main.interactive_container)
	main._drop_children(main.choices_container)
	main._clear_page_footer()
	main._slip_host = null
	main._uncenter_benches()
	main._show_investigation_chrome(false)
	main.scene_title.visible = true
	# 设施页题头统一 SIZE_HEAD，不沿用上一页（序章 cg_ 对白页 24、剧情页 28 会漏到下一张设施页）；
	# 调查页 cg_ 分支在 _setup_investigation_mode 里照旧再覆盖成 24
	main.scene_title.add_theme_font_size_override("font_size", UiTheme.SIZE_HEAD)
	var title_rule := main.scene_title.get_parent().get_node_or_null("HSeparator") as Control
	if title_rule != null:
		title_rule.visible = true
	main.choices_label.visible = false
	main.choices_label.text = "决断"  # 市场会改写它，此处复位避免上一屏文字残留
	main.update_status_panel()


static func show_investigation_chrome(main: Control, show: bool) -> void:
	main.interactive_label.visible = show
	main.interactive_container.visible = show
	main.interactive_container.custom_minimum_size = Vector2(0, 100) if show else Vector2.ZERO


static func unescape_scene_text(main: Control, s: String) -> String:
	return s.replace("\\A", "\n\n").replace("\\n", "\n")


static func setup_missing_scene(main: Control, scene_id: String) -> void:
	main._enter_panel_mode()
	if main.FACILITY_PLACEHOLDER.has(scene_id):
		var ph: Dictionary = main.FACILITY_PLACEHOLDER[scene_id]
		main.scene_title.text = ph.get("title", scene_id)
		main.body_text.text = ph.get("body", "")
	else:
		main.scene_title.text = "无人应门"
		main.body_text.text = "这条路眼下还走不通。先回港口去。"

	var base_loc = GameState.last_port
	if base_loc == "" or base_loc == scene_id:
		base_loc = "quanzhou" if scene_id.begins_with("quanzhou") else "xinghua"
	main._add_leave_button(base_loc)
	main.update_status_panel()


static func setup_dynamic_scene(main: Control, scene_id: String, suffix: String) -> void:
	main._enter_panel_mode()
	var base_loc := scene_id.trim_suffix(suffix)
	if suffix == "_tavern":
		main._set_background_file(str(main.TAVERN_BG.get(base_loc, main.FACILITY_BG["_tavern"])))
	elif suffix == "_inn":
		main._set_background_file(str(main.INN_BG.get(base_loc, main.FACILITY_BG["_inn"])))
	elif suffix == "_residence":
		main._set_background_file(str(main.ROOM_BG.get(base_loc, main.FACILITY_BG["_residence"])))
	elif main.FACILITY_BG.has(suffix):
		main._set_background_file(main.FACILITY_BG[suffix])

	match suffix:
		"_market":
			main._setup_market(base_loc)
		"_tavern":
			main._setup_tavern(base_loc)
		"_yamen":
			main._setup_yamen(base_loc); main._tutorial_yamen()  # 新手小笺（lane w54-tutorial）
		"_shipyard":
			main._setup_shipyard(base_loc)
		"_inn":
			main._setup_inn(base_loc)
		"_guild":
			main._setup_guild(base_loc)
		"_exam":
			main._setup_exam(base_loc)
		"_residence":
			main._setup_residence(base_loc)
		"_temple":
			main._setup_temple(base_loc)
	main.update_status_panel()


static func setup_investigation_mode(main: Control, scene_data: Dictionary) -> void:
	main._enter_panel_mode()
	var cinematic := str(scene_data.get("id", "")).begins_with("cg_")
	# 剧情页一律收成对白条：画留在上头，决断和可看的物事摆在画上。铺满中栏时，有图也只剩一篇文字。
	# type=title 的卷首四页走 _setup_title_mode，不到这里。设施页不走这个函数。
	main._frame_sheet(true, true)
	main.scene_title.add_theme_font_size_override("font_size", 24)

	var shown_title := str(scene_data.get("title", "")).strip_edges()
	if shown_title == "":
		shown_title = str(scene_data.get("cg_title", "")).strip_edges()
	if shown_title == "":
		var speaker := str(scene_data.get("speaker", "")).strip_edges()
		if speaker != "" and speaker != "——":
			shown_title = speaker
	if shown_title == "内景":
		shown_title = main._interior_title(str(scene_data.get("id", "")))
	main.scene_title.visible = shown_title != ""
	main.scene_title.text = shown_title
	var title_rule := main.scene_title.get_parent().get_node_or_null("HSeparator") as Control
	if title_rule != null:
		# 对白条的旁白页（说话人「——」）没有名牌，名牌下那道金线也收起
		title_rule.visible = main.scene_title.visible or not cinematic
	var shown_body := str(scene_data.get("body", "")).strip_edges()
	if shown_body == "":
		shown_body = str(scene_data.get("cg_sub", "")).strip_edges()
	if shown_body == "" and str(scene_data.get("title", "")).strip_edges() == "内景":
		shown_body = main._interior_lead(str(scene_data.get("id", "")))
	main.body_text.text = main._unescape_scene_text(main._late_text(shown_body))

	var investigations = scene_data.get("investigations", [])
	# 可调查的物事摆到画上，不收进文稿里那一排字钮
	main._show_investigation_chrome(false)
	main._mount_stage_spots(main._bg_file, investigations)

	var choices = scene_data.get("choices", [])
	main.show_choices(choices)

	if investigations.size() == 0 and choices.size() == 0:
		main._add_fallback_return_button()
	main._fit_dialogue.call_deferred()


static func add_fallback_return_button(main: Control) -> void:
	var target = main.previous_scene_id
	if target == "":
		target = GameState.last_port
	if target == "" or target == main.current_scene_id:
		return
	var btn = Button.new()
	btn.text = "返回上一处"
	btn.pressed.connect(func(): main.load_scene(target))
	main._choice_host().add_child(btn)
	UiTheme.style_leave_button(btn)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	main.choices_label.visible = false


static func add_leave_button(main: Control, port_id: String) -> void:
	var btn = Button.new()
	btn.text = "离开"
	btn.custom_minimum_size = Vector2(160, 42)
	btn.pressed.connect(func(): main.load_scene(port_id))
	var host: Node = main._page_footer if main._page_footer != null else main.choices_container
	host.add_child(btn)
	UiTheme.style_leave_button(btn)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	main.choices_label.visible = false


static func on_investigate_pressed(main: Control, inv_data: Dictionary, btn: Button) -> void:
	var msg = inv_data.get("text", "")
	if msg != "":
		main.body_text.text += "\n\n" + msg
	main.apply_effects(inv_data.get("effects", {}))

	var next_sc = inv_data.get("next", "")
	if next_sc != "":
		main.load_scene(next_sc)
	else:
		btn.disabled = true
		if main._cg_dialogue:
			main._fit_dialogue()


static func show_choices(main: Control, choices: Array) -> void:
	if choices.is_empty():
		return
	var host: Node = main._choice_host()
	main.choices_label.visible = false
	var shown := 0
	var page_turns := 0
	for choice in choices:
		if not GameState.choice_visible(choice):
			continue
		var label := str(choice.get("label", "继续"))
		var btn = Button.new()
		btn.text = label
		btn.pressed.connect(main._on_choice_pressed.bind(choice)); main._fork_no_enter(btn, choices)
		host.add_child(btn)
		UiTheme.style_choice_button(btn)
		if not main._is_page_turn(label):
			btn.custom_minimum_size = Vector2(0, 42)
		# 翻页只有一串省略号，收成靠右的小「续 ▼」（点画面任意处也续读）。真正的岔路留挑签。
		# ▾（U+25BE）文楷子集里没有，用 ▼
		if main._cg_dialogue and main._is_page_turn(label):
			btn.text = "续 ▼"
			btn.set_meta(&"page_turn", true)
			UiTheme.style_button(btn, false)
			btn.add_theme_font_size_override("font_size", 16)
			btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
			btn.custom_minimum_size = Vector2(88, 34)
			btn.size_flags_horizontal = Control.SIZE_SHRINK_END
			page_turns += 1
		shown += 1
	if shown > 0 and page_turns == shown:
		main.choices_label.visible = false
	if shown == 0:
		main._add_fallback_return_button()


static func choice_host(main: Control) -> Node:
	if not main._cg_dialogue or main._page_footer == null:
		return main.choices_container
	var box := main._page_footer.get_node_or_null("StageChoices") as VBoxContainer
	if box == null:
		box = VBoxContainer.new()
		box.name = "StageChoices"
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 6)
		main._page_footer.add_child(box)
	return box


static func dialogue_choice_buttons(main: Control) -> Array:
	var host: Node = main.choices_container
	if main._cg_dialogue and main._page_footer != null:
		var box: VBoxContainer = main._page_footer.get_node_or_null("StageChoices")
		if box != null:
			host = box
	var out: Array = []
	for c in host.get_children():
		if c is Button:
			out.append(c)
	return out


static func ensure_stage_spots(main: Control) -> Control:
	if main._stage_spots != null and is_instance_valid(main._stage_spots):
		return main._stage_spots
	var layer := Control.new()
	layer.name = "StageSpots"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.anchor_right = 1.0
	layer.anchor_bottom = 1.0
	layer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.grow_vertical = Control.GROW_DIRECTION_BOTH
	(main.get_node("HBoxContainer/CenterArea") as Control).add_child(layer)
	main._stage_spots = layer
	return layer


static func clear_stage_spots(main: Control) -> void:
	if main._stage_spots == null or not is_instance_valid(main._stage_spots):
		return
	for c in main._stage_spots.get_children():
		main._stage_spots.remove_child(c)
		c.queue_free()
	main._stage_spots.visible = false


static func mount_stage_spots(main: Control, file: String, investigations: Array) -> void:
	var layer: Control = main._ensure_stage_spots()
	main._clear_stage_spots()
	var n := 0
	for inv in investigations:
		if typeof(inv) != TYPE_DICTIONARY:
			continue
		var btn: Button = main._stage_spot_button(str((inv as Dictionary).get("label", "看一眼")))
		main._place_stage_spot(btn, n, inv)
		btn.pressed.connect(main._on_investigate_pressed.bind(inv, btn))
		layer.add_child(btn)
		n += 1
	if n > 0:
		layer.visible = true
		layer.move_to_front()
		return
	for spot in main.STAGE_SPOTS.get(file, []):
		if typeof(spot) != TYPE_DICTIONARY:
			continue
		var btn: Button = main._stage_spot_button(str((spot as Dictionary).get("label", "看")))
		main._place_stage_spot(btn, n, spot)
		btn.pressed.connect(main._on_stage_look.bind(spot, btn))
		layer.add_child(btn)
		n += 1
	layer.visible = n > 0
	if n > 0:
		layer.move_to_front()


static func place_stage_spot(main: Control, btn: Button, index: int, spot: Dictionary) -> void:
	var fallback: Vector2 = main._SPOT_ANCHOR[index % main._SPOT_ANCHOR.size()]
	var x := float(spot.get("x", fallback.x))
	var y := float(spot.get("y", fallback.y))
	btn.anchor_left = x
	btn.anchor_top = y
	btn.anchor_right = x
	btn.anchor_bottom = y
	btn.offset_left = 0.0
	btn.offset_top = 0.0
	btn.offset_right = 156.0
	btn.offset_bottom = 36.0
	btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	btn.grow_vertical = Control.GROW_DIRECTION_BEGIN


static func stage_spot_button(main: Control, label: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(168, 36)
	btn.add_theme_font_size_override("font_size", 16)
	UiTheme.style_button(btn, false)
	return btn


static func on_stage_look(main: Control, spot: Dictionary, btn: Button) -> void:
	var line := str(spot.get("result", ""))
	if line == "":
		line = str(spot.get("text", ""))
	if line != "":
		main.body_text.text = line
	btn.disabled = true
	main._fit_dialogue()


static func is_page_turn(main: Control, label: String) -> bool:
	var t := label.strip_edges()
	if t == "":
		return true
	for i in t.length():
		var ch := t.unicode_at(i)
		if ch != 0x2026 and ch != 0x002E and ch != 0x3002 and ch != 0x00B7:
			return false
	return true


static func on_choice_pressed(main: Control, choice_data: Dictionary) -> void:
	_VO.stop()
	main.apply_effects(choice_data.get("effects", {}))
	var next_scene = choice_data.get("next", "")
	# 晋升过场的「回港上」回脚下这一港：章在哪一港够条件就在哪一港开（博多、流求、明州都开得出），纲首幕写泉州、
	# 南海幕写广州只是戏的所在——照写的港 load，一钮就把人从博多送到泉州、从明州送到广州，不过海图、不走日子
	if next_scene != "" and GameState.is_advance_scene(main.current_scene_id) and not GameManager.get_port_by_id(str(next_scene)).is_empty():
		next_scene = GameState.last_port
	if next_scene != "":
		main.load_scene(next_scene)


static func apply_effects(main: Control, effects: Dictionary) -> void:
	for key in effects.keys():
		var val = effects[key]
		match key:
			"money":
				GameState.add_money(val)
			"fame":
				var fame_res: Dictionary = GameState.add_fame(int(val))
				if fame_res.get("promoted", false):
					main.log_msg("市舶司案册改题「%s」。" % str(fame_res.get("title", {}).get("name", "")))
			"days":
				GameManager.advance_days(val)
			"flag":
				GameState.set_flag(str(val))
			"chapter":
				GameState.chapter = maxi(GameState.chapter, int(val))
			"network":
				GameState.network += int(val)
			"merchant_credit":
				GameState.merchant_credit += int(val)
			"sea_tendency":
				GameState.sea_tendency += int(val)
			"scholar_tendency":
				GameState.scholar_tendency += int(val)
			"ledger_note":
				GameState.add_ledger_note(str(val))
			# 以下五键取自云端 21ce（此前写入即丢弃）：补给、货物、船体、货损、发现
			"supplies":
				var want := int(val)
				var got := Fleet.add_supply_pair(want)
				if want > 0 and got < want:
					push_warning("补给装不下 %d 份，实装 %d @ %s" % [want, got, main.current_scene_id])
			"cargo":
				var ids: Array = val if val is Array else [val]
				for gid in ids:
					var good := GameManager.get_good_by_id(str(gid))
					if good.is_empty():
						push_warning("未知货物 %s @ %s" % [gid, main.current_scene_id])
						continue
					if not Fleet.add_cargo(str(gid), 1, 0.0):
						push_warning("舱位不足，未装入 %s @ %s" % [gid, main.current_scene_id])
			"ship":
				Fleet.adjust_flagship_durability(int(val))
			"cargo_loss":
				main._apply_cargo_loss(str(val))
			"discovery":
				var did: String = main._discovery_id_for(str(val))
				if did == "":
					push_warning("未知发现 %s @ %s" % [val, main.current_scene_id])
				else:
					GameState.record_discovery(did)
	main.update_status_panel()


static func apply_cargo_loss(main: Control, token: String) -> void:
	if token == "qingbai_porcelain_partial_loss":
		var q := Fleet.cargo_qty("qingbai_porcelain")
		if q > 0:
			var loss := mini(q, maxi(1, int(round(float(q) * 0.3))))
			Fleet.remove_cargo("qingbai_porcelain", loss)
	elif token == "tangfang_parcel_water_stain":
		if Fleet.cargo_qty("tangfang_parcel") > 0:
			Fleet.remove_cargo("tangfang_parcel", 1)
			GameState.add_ledger_note("parcel_stained")
	else:
		GameState.add_ledger_note(token)


static func discovery_id_for(main: Control, token: String) -> String:
	var want := token.strip_edges()
	for d in GameManager.discoveries_data.get("discoveries", []):
		if str(d.get("name", "")) == want or str(d.get("id", "")) == want:
			return str(d.get("id", ""))
	return ""


static func play_transition(main: Control, title: String, subtitle := "", at_black := Callable(), seal := "") -> void:
	main._SFX.play(main, &"transition")
	var node: CanvasLayer = null
	if main._CINE.live():
		main._dismiss_banner()
		node = main._UI_TRANSITION.play(main, title, subtitle, at_black, seal)
	if node == null:
		if at_black.is_valid():
			at_black.call()
		return
	await node.finished


static func beats_book(main: Control):
	if main._beats == null:
		main._beats = main._BEATS.new()
		main._beats.init(GameManager.port_beats_data.get("beats", []))
	return main._beats


static func note_beat_scene(main: Control, scene_id: String) -> void:
	if main._BEATS.enabled() and main._beats_book().is_beat_scene(scene_id):
		GameState.beat_mark(scene_id)


static func beat_scene_chosen(main: Control, scene_id: String) -> bool:
	for raw in GameManager.get_scene_by_id(scene_id).get("choices", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var eff = (raw as Dictionary).get("effects", {})
		if typeof(eff) != TYPE_DICTIONARY:
			continue
		var f := str((eff as Dictionary).get("flag", ""))
		if f != "" and GameState.has_flag(f):
			return true
	return false


static func get_prologue_autoplay_plan() -> Dictionary:
	return PrologueAutoplay.build_plan()


static func is_scene_autoplay(scene_id: String) -> bool:
	return PrologueAutoplay.is_scene_autoplay(scene_id)


static func count_prologue_required_clicks() -> int:
	return PrologueAutoplay.count_required_clicks()


static func prologue_transition_pad(scene_id: String) -> float:
	return PrologueAutoplay.transition_pad(scene_id)


static func prologue_hold_seconds(scene_id: String, chars := -1, vo_duration := 0.0) -> float:
	return PrologueAutoplay.hold_seconds_for_scene(scene_id, chars, vo_duration)


static func simulate_autoplay_step(state: Dictionary, delta: float) -> Dictionary:
	return PrologueAutoplay.simulate_step(state, delta)


static func simulate_prologue_step(state: Dictionary, delta: float) -> Dictionary:
	return PrologueAutoplay.simulate_step(state, delta)


static func _prologue_autoplay_node(main: Control) -> PrologueAutoplay:
	if main == null:
		return null
	var node := main.get_node_or_null("PrologueAutoplay") as PrologueAutoplay
	if node != null:
		return node
	node = PrologueAutoplay.new()
	node.name = "PrologueAutoplay"
	main.add_child(node)
	node.begin(main)
	return node


static func _prologue_autoplay_enter(main: Control, scene_data: Dictionary) -> void:
	if PrologueAutoplay.is_headless() or not PrologueAutoplay.runtime_live():
		return
	var node := _prologue_autoplay_node(main)
	if node != null:
		node.on_scene_loaded(scene_data)


static func _prologue_autoplay_leave(main: Control) -> void:
	if main == null or PrologueAutoplay.is_headless() or not PrologueAutoplay.runtime_live():
		return
	var node := main.get_node_or_null("PrologueAutoplay")
	if node != null and node.has_method("on_scene_leave"):
		node.call("on_scene_leave")


class PrologueAutoplay extends Node:
	const _VOICE := preload("res://scripts/audio/VoiceLines.gd")
	const PROLOGUE_ORDER: Array[String] = [
		"cg_title",
		"cg_world_north",
		"cg_world_east",
		"cg_world_south",
		"cg_world_west",
		"cg_narrate_table",
		"cg_narrate_table_2",
		"cg_narrate_table_3",
		"cg_narrate_table_4",
		"cg_narrate_table_5",
		"cg_veteran",
		"cg_veteran_2",
		"cg_veteran_3",
		"cg_veteran_3a",
		"cg_veteran_4",
		"cg_veteran_5",
		"cg_veteran_6",
		"cg_wine_shed",
		"cg_wine_shed_2",
		"cg_wine_shed_3",
		"cg_wine_shed_4",
		"cg_wine_shed_5",
		"cg_ana_enter",
		"cg_ana_speak",
		"cg_ana_speak_2",
		"cg_ana_speak_3",
		"cg_servant_enter",
		"cg_servant_speak",
		"cg_decision",
		"cg_choice_sea",
		"cg_choice_land",
	]
	const AUTOPLAY_IDS: Array[String] = [
		"cg_world_north",
		"cg_world_east",
		"cg_world_south",
		"cg_world_west",
		"cg_narrate_table",
		"cg_narrate_table_2",
		"cg_narrate_table_3",
		"cg_narrate_table_4",
		"cg_veteran",
		"cg_veteran_2",
		"cg_veteran_3",
		"cg_veteran_4",
		"cg_veteran_5",
		"cg_veteran_6",
		"cg_wine_shed",
		"cg_wine_shed_2",
		"cg_wine_shed_3",
		"cg_wine_shed_4",
		"cg_wine_shed_5",
		"cg_ana_enter",
		"cg_ana_speak",
		"cg_ana_speak_2",
		"cg_servant_enter",
		"cg_servant_speak",
	]
	const CHOICE_IDS: Array[String] = [
		"cg_narrate_table_5",
		"cg_veteran_3a",
		"cg_ana_speak_3",
		"cg_decision",
	]
	const TRANSITION_IDS: Array[String] = [
		"cg_world_west",
		"cg_narrate_table",
		"cg_veteran",
		"cg_veteran_6",
		"cg_wine_shed_5",
		"cg_ana_enter",
		"cg_servant_enter",
		"cg_servant_speak",
	]
	const TRANSITION_PADS := {
		"cg_world_west": 0.6,
		"cg_narrate_table": 0.8,
		"cg_veteran": 0.5,
		"cg_veteran_6": 0.8,
		"cg_wine_shed_5": 0.8,
		"cg_ana_enter": 0.6,
		"cg_servant_enter": 0.5,
		"cg_servant_speak": 0.8,
	}
	const MANUAL_HINT_SCENES := {
		"cg_choice_sea": "踩进雨里 · 点击继续",
		"cg_choice_land": "掀帘上马 · 点击继续",
	}
	const MANUAL_HINT_DELAY := 5.2
	const MANUAL_ADVANCE_DEBOUNCE_MS := 180

	static var _plan_cache: Dictionary = {}

	var main: Control = null
	var scene_data: Dictionary = {}
	var scene_id: String = ""
	var chars: int = 0
	var elapsed: float = 0.0
	var _active: bool = false
	var _auto_on: bool = true
	var _advancing: bool = false
	var _manual_hint_pending: bool = false
	var _manual_hint_shown: bool = false
	var _history_open: bool = false
	var _history: Array = []
	var _esc_held: bool = false
	var _esc_time: float = 0.0
	var _esc_fired: bool = false
	var _vo_duration: float = 0.0
	var _vo_was_playing: bool = false
	var _vo_finished_elapsed: float = -1.0
	var _last_manual_advance_ms: int = -100000
	var _overlay: Control = null
	var _hint_label: Label = null
	var _toggle_btn: Button = null
	var _skip_btn: Button = null
	var _history_root: Control = null
	var _history_text: RichTextLabel = null

	static func is_headless() -> bool:
		return DisplayServer.get_name() == "headless"

	static func runtime_live() -> bool:
		if DisplayServer.get_name() == "headless":
			return false
		var ml := Engine.get_main_loop()
		return ml == null or ml.get_script() == null

	static func is_scene_autoplay(scene_id: String) -> bool:
		return scene_id in AUTOPLAY_IDS

	static func count_required_clicks() -> int:
		return int(build_plan().get("required_clicks", 0))

	static func build_plan() -> Dictionary:
		if not _plan_cache.is_empty():
			return _plan_cache
		var rows: Array = []
		var raw := FileAccess.get_file_as_string("res://data/scenes.json")
		var parsed: Variant = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY:
			rows = (parsed as Dictionary).get("scenes", [])
		elif typeof(parsed) == TYPE_ARRAY:
			rows = parsed as Array
		var by_id: Dictionary = {}
		for row in rows:
			if typeof(row) == TYPE_DICTIONARY:
				by_id[str((row as Dictionary).get("id", ""))] = row
		var autoplay_ids: Array[String] = []
		var manual_ids: Array[String] = []
		var choice_ids: Array[String] = []
		var transition_ids: Array[String] = []
		var direct_ids: Array[String] = []
		var scene_plan: Array = []
		for i in PROLOGUE_ORDER.size():
			var id: String = PROLOGUE_ORDER[i]
			var sd: Dictionary = by_id.get(id, {})
			var choices: Array = sd.get("choices", [])
			var choice_count := choices.size()
			var is_choice := choice_count >= 2
			var is_auto := id in AUTOPLAY_IDS
			var pad := float(sd.get("autoplay_pad", TRANSITION_PADS.get(id, 0.0)))
			var is_transition := id in TRANSITION_IDS
			if not is_transition:
				pad = 0.0
			var body := str(sd.get("body", ""))
			var sub := str(sd.get("cg_sub", ""))
			var title_text := str(sd.get("title", ""))
			var cg_title := str(sd.get("cg_title", ""))
			var count_chars := body.length() if body != "" else sub.length()
			if count_chars == 0:
				count_chars = title_text.length()
			var base_hold := clampf(1.8 + float(count_chars) * 0.042, 3.0, 6.8)
			if is_auto:
				autoplay_ids.append(id)
				if is_transition:
					transition_ids.append(id)
				else:
					direct_ids.append(id)
			else:
				manual_ids.append(id)
			if is_choice:
				choice_ids.append(id)
			scene_plan.append({
				"index": i + 1,
				"id": id,
				"autoplay": is_auto,
				"manual": not is_auto,
				"choice": is_choice,
				"choice_count": choice_count,
				"transition": is_auto and is_transition,
				"direct": is_auto and not is_transition,
				"transition_pad": pad,
				"chars": count_chars,
				"base_hold_sec": base_hold,
				"hold_sec": base_hold + pad,
				"title": title_text,
				"cg_title": cg_title,
			})
		var manual_button_ids: Array[String] = []
		for sid in manual_ids:
			if not sid in choice_ids:
				manual_button_ids.append(sid)
		_plan_cache = {
			"prologue_count": PROLOGUE_ORDER.size(),
			"autoplay_count": autoplay_ids.size(),
			"manual_count": manual_ids.size(),
			"required_clicks": manual_ids.size(),
			"choice_count": choice_ids.size(),
			"transition_count": transition_ids.size(),
			"direct_count": direct_ids.size(),
			"autoplay_ids": autoplay_ids,
			"manual_ids": manual_ids,
			"manual_button_ids": manual_button_ids,
			"choice_ids": choice_ids,
			"transition_ids": transition_ids,
			"direct_ids": direct_ids,
			"scenes": scene_plan,
		}
		return _plan_cache

	static func _scene_plan_row(scene_id: String) -> Dictionary:
		var plan := build_plan()
		for row in plan.get("scenes", []):
			if str((row as Dictionary).get("id", "")) == scene_id:
				return row
		return {}

	static func transition_pad(scene_id: String) -> float:
		var row := _scene_plan_row(scene_id)
		if not row.is_empty():
			return float(row.get("transition_pad", 0.0))
		return float(TRANSITION_PADS.get(scene_id, 0.0))

	static func chars_for_scene(scene_id: String) -> int:
		var row := _scene_plan_row(scene_id)
		if not row.is_empty():
			return int(row.get("chars", 0))
		return 0

	static func base_hold_seconds_for_scene(scene_id: String, chars_override := -1) -> float:
		var count := chars_override
		if count < 0:
			count = chars_for_scene(scene_id)
		var pad := transition_pad(scene_id)
		return clampf(1.8 + float(count) * 0.042, 3.0, 6.8) + pad

	static func hold_seconds_for_scene(scene_id: String, chars_override := -1, vo_duration := 0.0) -> float:
		var base := base_hold_seconds_for_scene(scene_id, chars_override)
		if vo_duration > 0.0:
			return maxf(base, float(vo_duration) + 0.6)
		return base

	static func simulate_step(state: Dictionary, delta: float) -> Dictionary:
		var out: Dictionary = state.duplicate(true)
		var sid := str(out.get("scene_id", ""))
		var dt := maxf(0.0, tween_safe_delta(delta))
		var elapsed_now := float(out.get("elapsed", 0.0)) + dt
		out["elapsed"] = elapsed_now
		if not is_scene_autoplay(sid):
			out["advance"] = false
			out["reason"] = "manual"
			out["hold_sec"] = 0.0
			out["base_hold_sec"] = 0.0
			out["vo_required_sec"] = 0.0
			out["vo_locked"] = false
			return out
		var count := int(out.get("chars", -1))
		if count < 0:
			count = chars_for_scene(sid)
		var vo_duration := maxf(0.0, float(out.get("vo_duration", 0.0)))
		var vo_playing := bool(out.get("vo_playing", false))
		var auto_on := bool(out.get("auto_on", true))
		var paused := bool(out.get("paused", false))
		var base_hold := base_hold_seconds_for_scene(sid, count)
		var vo_required := vo_duration + 0.6 if vo_duration > 0.0 else 0.0
		var effective_hold := maxf(base_hold, vo_required)
		out["base_hold_sec"] = base_hold
		out["vo_required_sec"] = vo_required
		out["hold_sec"] = effective_hold
		var vo_locked := vo_playing or (vo_duration > 0.0 and elapsed_now < vo_required)
		out["vo_locked"] = vo_locked
		if paused or not auto_on:
			out["advance"] = false
			out["reason"] = "paused"
			return out
		if vo_locked:
			out["advance"] = false
			out["reason"] = "vo_locked"
			return out
		if elapsed_now < effective_hold:
			out["advance"] = false
			out["reason"] = "hold"
			return out
		out["advance"] = true
		out["reason"] = "advance"
		return out

	static func tween_safe_delta(delta: float) -> float:
		return delta if is_finite(delta) else 0.0

	static func simulate_autoplay_step(state: Dictionary, delta: float) -> Dictionary:
		return simulate_step(state, delta)

	func begin(host: Control) -> void:
		main = host
		set_process(true)

	func _ready() -> void:
		if main == null:
			main = get_parent() as Control
		set_process(true)

	func on_scene_leave() -> void:
		_active = false
		_advancing = false
		_manual_hint_pending = false
		_manual_hint_shown = false
		_history_open = false
		_esc_held = false
		_esc_time = 0.0
		_esc_fired = false
		if _history_root != null and is_instance_valid(_history_root):
			_history_root.visible = false
		if _overlay != null and is_instance_valid(_overlay):
			_overlay.visible = false

	func on_scene_loaded(data: Dictionary) -> void:
		if main == null:
			main = get_parent() as Control
		scene_data = data
		scene_id = str(data.get("id", ""))
		elapsed = 0.0
		_advancing = false
		_history_open = false
		_manual_hint_pending = false
		_manual_hint_shown = false
		_esc_held = false
		_esc_time = 0.0
		_esc_fired = false
		_vo_duration = 0.0
		_vo_was_playing = false
		_vo_finished_elapsed = -1.0
		if _history_root != null and is_instance_valid(_history_root):
			_history_root.visible = false
		var idx := PROLOGUE_ORDER.find(scene_id)
		if idx < 0:
			_active = false
			_auto_on = true
			_history.clear()
			if _overlay != null and is_instance_valid(_overlay):
				_overlay.visible = false
			return
		if scene_id == "cg_title":
			_history.clear()
			_auto_on = true
		if _history.is_empty() or str((_history[-1] as Dictionary).get("id", "")) != scene_id:
			_history.append(_history_entry(data, idx))
		else:
			_history[-1] = _history_entry(data, idx)
		var objective := str(data.get("objective", ""))
		if objective != "":
			main.set_meta(&"prologue_objective", objective)
		_active = is_scene_autoplay(scene_id)
		_manual_hint_pending = MANUAL_HINT_SCENES.has(scene_id)
		if not _active and scene_id == "cg_title":
			var start_btn = main.get("start_button")
			if start_btn is Button:
				(start_btn as Button).visible = true
				(start_btn as Button).disabled = false
		if _active:
			_seed_scene_ui(data)
			chars = chars_for_scene(scene_id)
			_sample_voice()
		else:
			chars = 0
		_update_overlay()

	func _history_entry(data: Dictionary, idx: int) -> Dictionary:
		var id := str(data.get("id", ""))
		var title_text := str(data.get("cg_title", ""))
		if title_text == "":
			title_text = str(data.get("title", ""))
		var body := str(data.get("body", ""))
		if body == "":
			body = str(data.get("cg_sub", ""))
		if body != "" and main != null and main.has_method("_unescape_scene_text"):
			body = str(main.call("_unescape_scene_text", body))
		return {
			"id": id,
			"index": idx + 1,
			"title": title_text,
			"speaker": str(data.get("speaker", "")),
			"text": body,
		}

	func _seed_scene_ui(data: Dictionary) -> void:
		if main == null:
			return
		if str(data.get("type", "")) == "title":
			var start_btn = main.get("start_button")
			if start_btn is Button:
				(start_btn as Button).visible = false
			return
		if main.has_method("_dialogue_choice_buttons"):
			var buttons = main.call("_dialogue_choice_buttons")
			if buttons is Array:
				for item in buttons:
					if item is Button:
						var btn := item as Button
						btn.visible = false
						btn.disabled = true

	func _sample_voice() -> void:
		var playing := _voice_playing()
		var dur := _voice_duration()
		if dur > 0.0:
			_vo_duration = maxf(_vo_duration, dur)
		if playing:
			_vo_was_playing = true
		elif _vo_was_playing:
			_vo_was_playing = false
			_vo_finished_elapsed = elapsed

	func _voice_playing() -> bool:
		if main == null:
			return false
		if int(_VOICE._host_id) != main.get_instance_id():
			return false
		var player = _VOICE._player
		if not (player is AudioStreamPlayer) or not is_instance_valid(player):
			return false
		var ap := player as AudioStreamPlayer
		return ap.playing and not ap.stream_paused

	func _voice_duration() -> float:
		var player = _VOICE._player
		if not (player is AudioStreamPlayer) or not is_instance_valid(player):
			return 0.0
		var ap := player as AudioStreamPlayer
		if ap.stream == null:
			return 0.0
		return float(ap.stream.get_length())

	func _title_revealing() -> bool:
		if main == null:
			return false
		var title_mode = main.get("title_mode")
		if not (title_mode is Control) or not is_instance_valid(title_mode):
			return false
		if not (title_mode as Control).is_visible_in_tree():
			return false
		var stage = (title_mode as Node).get_node_or_null("TitleStage")
		if stage != null and stage.has_method("is_revealing"):
			return bool(stage.call("is_revealing"))
		return false

	func _has_blocking_overlay() -> bool:
		if main == null:
			return true
		for prop in ["_ledger_layer", "_save_host", "_chapter_host", "_codex", "_chars_wire", "_vision_stage", "_companion_preview"]:
			var layer = main.get(prop)
			if is_instance_valid(layer) and layer is CanvasItem and (layer as CanvasItem).is_visible_in_tree():
				return true
		return false

	func _ensure_overlay() -> void:
		if _overlay != null and is_instance_valid(_overlay):
			return
		if main == null:
			return
		var root := Control.new()
		root.name = "PrologueAutoplayOverlay"
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		main.add_child(root)
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay = root
		var hint := Label.new()
		hint.name = "Hint"
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hint.add_theme_font_override("font", UiTheme.font())
		hint.add_theme_font_size_override("font_size", 14)
		hint.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.72))
		hint.visible = false
		root.add_child(hint)
		hint.anchor_left = 0.0
		hint.anchor_right = 1.0
		hint.anchor_top = 1.0
		hint.anchor_bottom = 1.0
		hint.offset_left = 24.0
		hint.offset_right = -24.0
		hint.offset_top = -38.0
		hint.offset_bottom = -12.0
		_hint_label = hint
		var toggle := Button.new()
		toggle.name = "AutoToggle"
		toggle.text = "自动：开"
		toggle.focus_mode = Control.FOCUS_NONE
		UiTheme.style_button(toggle, false)
		toggle.pressed.connect(_on_toggle_pressed)
		root.add_child(toggle)
		toggle.anchor_left = 1.0
		toggle.anchor_right = 1.0
		toggle.anchor_top = 0.0
		toggle.anchor_bottom = 0.0
		toggle.offset_left = -198.0
		toggle.offset_right = -104.0
		toggle.offset_top = 16.0
		toggle.offset_bottom = 50.0
		_toggle_btn = toggle
		var skip := Button.new()
		skip.name = "SkipToChoice"
		skip.text = "跳至抉择"
		skip.focus_mode = Control.FOCUS_NONE
		UiTheme.style_button(skip, false)
		skip.pressed.connect(_on_skip_pressed)
		root.add_child(skip)
		skip.anchor_left = 1.0
		skip.anchor_right = 1.0
		skip.anchor_top = 0.0
		skip.anchor_bottom = 0.0
		skip.offset_left = -96.0
		skip.offset_right = -16.0
		skip.offset_top = 16.0
		skip.offset_bottom = 50.0
		_skip_btn = skip
		var hroot := Control.new()
		hroot.name = "History"
		hroot.mouse_filter = Control.MOUSE_FILTER_STOP
		hroot.visible = false
		root.add_child(hroot)
		hroot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var scrim := ColorRect.new()
		scrim.name = "Scrim"
		scrim.color = Color(0.04, 0.035, 0.03, 0.78)
		scrim.mouse_filter = Control.MOUSE_FILTER_STOP
		hroot.add_child(scrim)
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var panel := PanelContainer.new()
		panel.name = "Panel"
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.add_theme_stylebox_override("panel", UiTheme.panel())
		hroot.add_child(panel)
		panel.anchor_left = 0.5
		panel.anchor_right = 0.5
		panel.anchor_top = 0.5
		panel.anchor_bottom = 0.5
		panel.offset_left = -430.0
		panel.offset_right = 430.0
		panel.offset_top = -260.0
		panel.offset_bottom = 260.0
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 22)
		margin.add_theme_constant_override("margin_right", 22)
		margin.add_theme_constant_override("margin_top", 20)
		margin.add_theme_constant_override("margin_bottom", 20)
		panel.add_child(margin)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 12)
		margin.add_child(vb)
		var head := Label.new()
		head.text = "回看 · 序章"
		UiTheme.style_section_label(head, 20)
		vb.add_child(head)
		var rtl := RichTextLabel.new()
		rtl.name = "HistoryText"
		rtl.bbcode_enabled = false
		rtl.scroll_active = true
		rtl.selection_enabled = false
		rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rtl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		UiTheme.style_body(rtl)
		vb.add_child(rtl)
		_history_text = rtl
		var close := Button.new()
		close.text = "合上"
		close.focus_mode = Control.FOCUS_NONE
		close.size_flags_horizontal = Control.SIZE_SHRINK_END
		UiTheme.style_button(close, false)
		close.pressed.connect(_close_history)
		vb.add_child(close)
		_history_root = hroot

	func _update_overlay() -> void:
		if not runtime_live():
			return
		var need := _history_open or _active or (_manual_hint_pending and _manual_hint_shown)
		if not need:
			if _overlay != null and is_instance_valid(_overlay):
				_overlay.visible = false
			return
		_ensure_overlay()
		if _overlay == null:
			return
		_overlay.visible = true
		if _history_root != null:
			_history_root.visible = _history_open
		if _history_open:
			if _hint_label != null:
				_hint_label.visible = false
			if _toggle_btn != null:
				_toggle_btn.visible = false
			if _skip_btn != null:
				_skip_btn.visible = false
			return
		if _toggle_btn != null:
			_toggle_btn.visible = _active
			_toggle_btn.text = "自动：开" if _auto_on else "自动：关"
		if _skip_btn != null:
			_skip_btn.visible = _active
		if _hint_label == null:
			return
		if _active:
			_hint_label.visible = true
			_hint_label.text = "自动播映中 · 点击/空格翻页 · H 回看 · Esc 跳过至抉择" if _auto_on else "自动已关 · 点击/空格翻页 · H 回看 · Esc 跳过至抉择"
		elif _manual_hint_pending and _manual_hint_shown:
			_hint_label.visible = true
			_hint_label.text = str(MANUAL_HINT_SCENES.get(scene_id, ""))
		else:
			_hint_label.visible = false

	func _open_history() -> void:
		if _history.is_empty():
			return
		_ensure_overlay()
		_history_open = true
		var parts := PackedStringArray()
		for item in _history:
			var entry := item as Dictionary
			var idx := int(entry.get("index", 0))
			var title_text := str(entry.get("title", ""))
			var head := "第 %d 幕" % idx
			if title_text != "":
				head += "　" + title_text
			parts.append("〔" + head + "〕")
			var speaker := str(entry.get("speaker", ""))
			if speaker != "" and speaker != "——" and speaker != title_text:
				parts.append(speaker)
			var body := str(entry.get("text", ""))
			if body != "":
				parts.append(body)
			parts.append("")
		if _history_text != null:
			_history_text.text = "\n".join(parts)
			_history_text.scroll_to_line(0)
		_update_overlay()

	func _close_history() -> void:
		_history_open = false
		if _history_root != null and is_instance_valid(_history_root):
			_history_root.visible = false
		_update_overlay()

	func _toggle_auto() -> void:
		_auto_on = not _auto_on
		if _auto_on:
			elapsed = 0.0
		_update_overlay()

	func _on_toggle_pressed() -> void:
		if not _active:
			return
		_toggle_auto()

	func _on_skip_pressed() -> void:
		_trigger_skip()

	func _trigger_skip() -> void:
		if not _active or _advancing:
			return
		var idx := PROLOGUE_ORDER.find(scene_id)
		var target := ""
		for cid in CHOICE_IDS:
			var ci := PROLOGUE_ORDER.find(cid)
			if ci > idx:
				target = cid
				break
		if target == "":
			return
		_advancing = true
		_history_open = false
		if _overlay != null and is_instance_valid(_overlay):
			_overlay.visible = false
		main.call_deferred("load_scene", target)

	func _key_is(k: InputEventKey, code: Key) -> bool:
		return k.keycode == code or k.physical_keycode == code

	func _input(event: InputEvent) -> void:
		if main == null or not is_instance_valid(main):
			return
		if event is InputEventKey:
			var k := event as InputEventKey
			if _history_open:
				get_viewport().set_input_as_handled()
				if k.pressed and not k.echo and (_key_is(k, KEY_H) or _key_is(k, KEY_ESCAPE)):
					_close_history()
				return
			if _has_blocking_overlay():
				return
			if k.pressed and not k.echo and _key_is(k, KEY_H):
				if PROLOGUE_ORDER.has(scene_id) and not _history.is_empty():
					get_viewport().set_input_as_handled()
					_open_history()
				return
			if not _active or _advancing:
				return
			if k.pressed and not k.echo and _key_is(k, KEY_P):
				get_viewport().set_input_as_handled()
				_toggle_auto()
				return
			if _key_is(k, KEY_ESCAPE):
				get_viewport().set_input_as_handled()
				if k.pressed and not k.echo:
					_esc_held = true
					_esc_time = 0.0
					_esc_fired = false
				else:
					_esc_held = false
					_esc_time = 0.0
				return
			if k.pressed and not k.echo and (_key_is(k, KEY_SPACE) or _key_is(k, KEY_ENTER) or _key_is(k, KEY_KP_ENTER)):
				if _title_revealing():
					return
				get_viewport().set_input_as_handled()
				_manual_advance()
				return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if _history_open or _has_blocking_overlay():
				return
			if not _active or _advancing:
				return
			if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP and not _history.is_empty():
				get_viewport().set_input_as_handled()
				_open_history()
				return

	func _unhandled_input(event: InputEvent) -> void:
		if main == null or not is_instance_valid(main):
			return
		if _history_open or _has_blocking_overlay():
			return
		if not _active or _advancing:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				if _title_revealing():
					return
				get_viewport().set_input_as_handled()
				_manual_advance()

	func _manual_advance() -> void:
		if not _active or _advancing:
			return
		var now := Time.get_ticks_msec()
		if now - _last_manual_advance_ms < MANUAL_ADVANCE_DEBOUNCE_MS:
			return
		_last_manual_advance_ms = now
		_advance_now()

	func _next_scene_id() -> String:
		var choices: Array = scene_data.get("choices", [])
		for item in choices:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var choice := item as Dictionary
			if not GameState.choice_visible(choice):
				continue
			return str(choice.get("next", ""))
		if choices.size() > 0 and typeof(choices[0]) == TYPE_DICTIONARY:
			return str((choices[0] as Dictionary).get("next", ""))
		return ""

	func _advance_now() -> void:
		if _advancing:
			return
		_advancing = true
		var next_id := _next_scene_id()
		if str(scene_data.get("type", "")) == "title":
			var start_btn = main.get("start_button")
			if start_btn is Button:
				var btn := start_btn as Button
				if not btn.pressed.get_connections().is_empty():
					btn.pressed.emit()
					return
			if next_id != "" and main.has_method("_on_start_game_pressed"):
				main.call("_on_start_game_pressed", next_id)
				return
			if next_id != "":
				main.call("load_scene", next_id)
				return
			_advancing = false
			return
		var choices: Array = scene_data.get("choices", [])
		for item in choices:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var choice := item as Dictionary
			if not GameState.choice_visible(choice):
				continue
			main.call("_on_choice_pressed", choice)
			return
		_advancing = false

	func _process(delta: float) -> void:
		if main == null or not is_instance_valid(main):
			return
		if _esc_held and not _esc_fired and _active:
			_esc_time += delta
			if _esc_time >= 1.0:
				_esc_fired = true
				_trigger_skip()
				return
		if _history_open:
			return
		if _has_blocking_overlay():
			if _overlay != null and is_instance_valid(_overlay):
				_overlay.visible = false
			return
		if _overlay != null and is_instance_valid(_overlay) and not _overlay.visible:
			_update_overlay()
		if _manual_hint_pending:
			if not _manual_hint_shown:
				elapsed += delta
				if elapsed >= MANUAL_HINT_DELAY:
					_manual_hint_shown = true
					_update_overlay()
			return
		if not _active or _advancing:
			return
		if not _auto_on:
			return
		elapsed += delta
		_sample_voice()
		if _title_revealing():
			return
		if _voice_playing():
			return
		var base_hold := base_hold_seconds_for_scene(scene_id, chars)
		var vo_required := _vo_duration + 0.6 if _vo_duration > 0.0 else 0.0
		var effective_hold := maxf(base_hold, vo_required)
		if _vo_finished_elapsed >= 0.0 and elapsed < _vo_finished_elapsed + 0.6:
			return
		if elapsed < effective_hold:
			return
		_advance_now()
