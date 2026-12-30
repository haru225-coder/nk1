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
