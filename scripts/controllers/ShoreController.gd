extends RefCounted
## 从 Main.gd 原样搬出（Wave 2A 拆解控制器）。


## 按页型重排岸带：终局后港口页 / 兴化守城页 / 寻常港页三选一。进港与「再候一日」都走这里，
## 每次先 _clear_shore() 把岸带与旧左右栏清空，旧节点不会残留，也不会翻倍。只是 UI 状态，不入存档。
static func build_shore(main: Control) -> void:
	main._clear_shore()
	# 本地 main 的终局线入口：终局后港口页 / 兴化守城页（函数在文件末尾补回段）
	if GameState.is_ended():
		main._shore_kind_now = "ended"
		main._shore_title_once("ended", main._setup_ended_port)
		return
	if main._siege_active():
		main._shore_kind_now = "siege"
		# 进港换底图时城防记录还没开（_siege_active 才开），守城专用的战况档在这里补换
		main._refresh_port_bg()
		main._shore_title_once("siege", main._setup_siege_port)
		return
	main._shore_kind_now = "port"
	main._shore_mode = "port"
	main._fit_port_title()
	var shore_list: Array = main._port_scene_facilities.duplicate()
	shore_list.append_array(main._special_cards())
	main._shore_facilities = shore_list
	main._refresh_shore(); main._shore_life()  # 寻常岸带行首注下添一行岸上见闻（开关 port_life，lane w54-port）
	if main.has_method("_should_auto_open_town_map") and main._should_auto_open_town_map(main.current_scene_id):
		main._open_town_map(main._town_map_return_landmark)


## 清岸带：岸门带、旧左右栏（云端港页已不用，守城 / 终局旧代码往里塞过卡）一律清空并按页型设可见。
static func clear_shore(main: Control) -> void:
	for col in [main.left_facilities, main.right_facilities]:
		var stale_col: Array = (col as Node).get_children()
		for child in stale_col:
			(col as Node).remove_child(child)
			child.queue_free()
		(col as Control).visible = false
	var band: Node = main.port_mode.get_node_or_null("ShoreBand")
	if band != null:
		var stale: Array = band.get_children()
		for child in stale:
			band.remove_child(child)
			child.queue_free()
	main.shore_hand = PackedStringArray()


## 首次进守城 / 终局岸带：墨幕全黑时再排岸带（揭开就是新页），题签同序章文法——「兴化军・围城」印「城」，
## 「港名・结局名」印「终」；副题是日期或终局时地。已演过就当帧直排。全黑前若已换页，不再补排旧页。
static func shore_title_once(main: Control, kind: String, build: Callable) -> void:
	if main._shore_title_seen.has(kind):
		build.call()
		return
	main._shore_title_seen[kind] = true
	var sid: String = main.current_scene_id
	var title: String = main._UI_TRANSITION.siege_title()
	var sub := Calendar.get_date_string()
	var seal := "城"
	if kind == "ended":
		title = main._UI_TRANSITION.endgame_title(main._ended_port_base(), GameState.ended)
		sub = GameState.ended_at if GameState.ended_at != "" else sub
		seal = "终"
	main.play_transition(title, sub, func() -> void:
		if main.current_scene_id == sid and main.port_mode.visible:
			build.call()
	, seal)


## 港名匾字号：长题（终局「泉州・泉州蒲氏的船」、守城「兴化军・围城」）按字数收小，不冲出墨刷
static func fit_port_title(main: Control) -> void:
	var n: int = main.port_title.text.length()
	var px := UiTheme.SIZE_PORT
	if UiTheme.IS_JUANBEN and n > 5:
		px = clampi(int(round(float(UiTheme.SIZE_PORT) * 5.0 / float(n))), 34, UiTheme.SIZE_PORT)
	main.port_title.add_theme_font_size_override("font_size", px)


static func shore_pin_shipyard(main: Control) -> bool:
	return (not Fleet.can_sail()) or Fleet.supply_days() < 2


static func refresh_shore(main: Control) -> void:
	for col in [main.left_facilities, main.right_facilities]:
		var stale_col: Array = (col as Node).get_children()
		for child in stale_col:
			(col as Node).remove_child(child)
			child.queue_free()
		(col as Control).visible = false
	# 「今日只开三处」只在寻常设施里发牌；本地 main 的终局特殊卡（special_* / siege_*）是历史节点，来了就一定在岸上——行首注另报几事，不再「三处」配四扇门（lane w53-6）
	var regular: Array = []
	var specials: PackedStringArray = PackedStringArray()
	for raw_fac in main._shore_facilities:
		if typeof(raw_fac) != TYPE_DICTIONARY:
			continue
		var fid_raw := str(raw_fac.get("id", ""))
		if fid_raw.begins_with("special_") or fid_raw.begins_with("siege_"):
			if fid_raw not in specials:
				specials.append(fid_raw)
		else:
			regular.append(raw_fac)
	main.shore_hand = ShoreDraft.deal(regular, GameState.shore_salt + Calendar.absolute_day(), main._shore_pin_today(), Economy.is_market_open(main.current_scene_id))  # 盐位带上日子：每到新的一天进港重发（待拍板 20e）
	for fid_sp in specials:
		if fid_sp not in main.shore_hand:
			main.shore_hand.append(fid_sp)
	var band: VBoxContainer = main._shore_band()
	# 发信号的钮还在这排里。先摘下来再排新门，否则新节点会被改名。
	var stale: Array = band.get_children()
	for child in stale:
		band.remove_child(child)
		child.queue_free()

	if main._shore_mode == "siege":
		band.add_child(main._siege_band_row())
	elif main._shore_mode == "ended":
		band.add_child(main._epilogue_slip())
	else:
		var hint := Label.new()
		hint.text = "今日只开三处。" if specials.is_empty() else "今日只开三处，另有%s事。" % main._cn_num(specials.size(), true)
		UiTheme.style_footnote(hint)
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 行首注：左齐第一扇岸门（门排铺满整行，第一扇门就从行首起）。原先是 14px 悬在画面正中的一行，
		# 像漏掉的调试字（第 1 轮评审 minor 7）。绢本下注文落在一方墨底小笺上，16px。
		if UiTheme.IS_JUANBEN:
			hint.add_theme_font_size_override("font_size", 16)
			var note := PanelContainer.new()
			note.name = "ShoreNote"
			note.mouse_filter = Control.MOUSE_FILTER_IGNORE
			note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			note.add_theme_stylebox_override("panel", UiTheme.log_well())
			note.add_child(hint)
			band.add_child(note)
		else:
			UiTheme.style_overlay(hint)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			band.add_child(hint)

	var doors := HBoxContainer.new()
	doors.name = "ShoreDoors"
	doors.add_theme_constant_override("separation", 12)
	doors.alignment = BoxContainer.ALIGNMENT_CENTER
	doors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(doors)
	var by_id := {}
	for raw in main._shore_facilities:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var fac: Dictionary = raw
		by_id[str(fac.get("id", ""))] = fac
	var pin_yard: bool = main._shore_pin_shipyard()
	for fid in main.shore_hand:
		if not by_id.has(fid):
			continue
		var open_fac: Dictionary = by_id[fid]
		doors.add_child(main._make_shore_door(open_fac, fid == "city_shipyard" and pin_yard))

	var shut := HBoxContainer.new()
	shut.name = "ShoreShut"
	shut.add_theme_constant_override("separation", 8)
	shut.alignment = BoxContainer.ALIGNMENT_CENTER
	shut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(shut)
	for raw_shut in main._shore_facilities:
		if typeof(raw_shut) != TYPE_DICTIONARY:
			continue
		var shut_fac: Dictionary = raw_shut
		var shut_id := str(shut_fac.get("id", ""))
		if shut_id != "" and shut_id not in main.shore_hand:
			shut.add_child(main._make_shore_shut(shut_fac))

	var actions := HBoxContainer.new()
	actions.name = "ShoreActions"
	actions.add_theme_constant_override("separation", 8)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(actions)
	if main._shore_mode == "ended":
		# 终局：不出海、不候日，只留重读与读档
		if GameState.ended_text != "":
			# 仍是动作行主钮，热区略大；点按只翻开既有结局册页，不重播岸带题签、不过日子、不入存档
			var reread: Button = main._shore_action("重读结局", Vector2(240, 52), true, main._on_reread_ending)
			reread.name = "RereadEnding"
			reread.tooltip_text = "再翻开结局册页。不过日子，不改存档。"
			actions.add_child(reread)
	elif main._shore_mode == "siege":
		# 围城中不出海：动作行去掉「看风」
		actions.add_child(main._shore_action("再候一日", Vector2(160, 42), false, main._on_shore_wait))
	else:
		actions.add_child(main._shore_action("看风", Vector2(154, 48), true, main._on_set_sail))
		actions.add_child(main._shore_action("再候一日", Vector2(136, 42), false, main._on_shore_wait))
	actions.add_child(main._shore_action("航海日志", Vector2(118, 42), false, main._show_save_dialog))
	# characters 线：人物志（浮页，不过日子、不入存档）
	if not GameManager.all_characters().is_empty():
		actions.add_child(main._shore_action("人物志", Vector2(98, 42), false, main._open_codex.bind("")))
		# chars 线薄接入：名册 / 立绘面板（CharRoster + CharPortraitPanel）
		actions.add_child(main._shore_action("名册", Vector2(82, 42), false, main._open_chars_wire.bind(""))); actions.add_child(main._shore_action("伙伴", Vector2(82, 42), false, main._open_companion_deck.bind("")))
	# Lane L：市舶纪事册页（立像裱框 + 海战定格示意）；论文纪实题签，不入存档
	actions.add_child(main._shore_action("市舶纪事", Vector2(116, 42), false, main._open_vision_stage)); main._tutorial_shore()  # 新手小笺（lane w54-tutorial）


## 岸带上方的墨底小笺（守城城防账、终局航海札记共用）：log_well 暗墨底、泥金淡边，16px 起。
static func band_slip(main: Control, slip_name: String) -> Array:
	var slip := PanelContainer.new()
	slip.name = slip_name
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := UiTheme.log_well()
	if box is StyleBoxFlat:
		var well := (box as StyleBoxFlat).duplicate() as StyleBoxFlat
		well.bg_color = Color(UiTheme.INK_SOLID, 0.86) if UiTheme.IS_JUANBEN else well.bg_color
		well.content_margin_left = 18
		well.content_margin_right = 18
		well.content_margin_top = 10
		well.content_margin_bottom = 12
		box = well
	slip.add_theme_stylebox_override("panel", box)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	slip.add_child(col)
	return [slip, col]


## 小笺抬头，同序章题签文法：马善政泥金题 24 + 一枚小朱印（守城「城」、终局「终」）+ 可选 16px 淡字旁注，
## 下接一道泥金细线（主题 HSeparator），正文由调用方逐行 16px 接在线下。
static func band_head(main: Control, col: Node, title: String, seal := "", aside := "") -> HBoxContainer:
	var head := HBoxContainer.new()
	head.name = "BandHead"
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 12)
	col.add_child(head)
	var head_l: Label = main._band_line(head, title, UiTheme.GOLD_HI, 24, true)
	head_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if seal != "":
		head.add_child(main._seal_mark(seal))
	if aside != "":
		var gap := Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.custom_minimum_size = Vector2(6, 0)
		head.add_child(gap)
		var aside_l: Label = main._band_line(head, aside, UiTheme.TEXT_DIM, 16, true)
		aside_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rule := HSeparator.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)
	return head


static func band_line(main: Control, col: Node, text: String, color: Color, px := 16, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UiTheme.title_font() if title else UiTheme.font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	col.add_child(l)
	return l


static func shore_band(main: Control) -> VBoxContainer:
	var existing: Node = main.port_mode.get_node_or_null("ShoreBand")
	if existing is VBoxContainer:
		return existing
	var band := VBoxContainer.new()
	band.name = "ShoreBand"
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	band.offset_left = 16
	band.offset_top = -372
	band.offset_right = -16
	band.offset_bottom = -12
	band.add_theme_constant_override("separation", 8)
	band.alignment = BoxContainer.ALIGNMENT_END
	main.port_mode.add_child(band)
	return band


static func shore_action(main: Control, label: String, size: Vector2, accent: bool, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = size
	btn.pressed.connect(callback)
	UiTheme.style_button(btn, accent)
	return btn


static func make_shore_door(main: Control, fac: Dictionary, pinned_yard: bool) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(220, 104 if UiTheme.IS_JUANBEN else 128)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.paper_card(card)
	if UiTheme.IS_JUANBEN:
		# 工席是港画上最亮的一块（宣纸 v≈0.85，港画均值 0.21–0.29）：纸面压到旧绢调，字不压（self_modulate 只染面板自身）
		card.self_modulate = UiTheme.DOOR_PAPER_TINT
		card.add_child(main._door_watermark(fac))

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12 if not UiTheme.IS_JUANBEN else 8)
	margin.add_theme_constant_override("margin_bottom", 10 if not UiTheme.IS_JUANBEN else 8)
	card.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 10)
	margin.add_child(hbox)

	var icon_id := str(fac.get("id", "")).replace("city_", "")
	# 本地终局线的守城卡 / 特殊卡没有自己的图标文件，借同性质设施的图标，别留空框
	if main.SPECIAL_ICON.has(icon_id):
		icon_id = main.SPECIAL_ICON[icon_id]
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(46, 46)
	frame.clip_contents = true
	frame.add_theme_stylebox_override("panel", UiTheme.icon_frame())
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex_rect := TextureRect.new()
	tex_rect.custom_minimum_size = Vector2(40, 40)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_tex := GameManager.load_texture("res://assets/icon_%s.png" % icon_id)
	if icon_tex != null:
		tex_rect.texture = icon_tex
	frame.add_child(tex_rect)
	hbox.add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = str(fac.get("title", "去处"))
	title_lbl.add_theme_font_override("font", UiTheme.font())
	title_lbl.add_theme_font_size_override("font_size", UiTheme.SIZE_CARD)
	title_lbl.add_theme_color_override("font_color", UiTheme.TIDE)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = main._siege_door_sub(fac)
	UiTheme.style_footnote(sub_lbl)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sub_lbl)

	if pinned_yard:
		var why := Label.new()
		why.text = "船还开不出去"
		why.add_theme_font_override("font", UiTheme.font())
		why.add_theme_font_size_override("font_size", UiTheme.SIZE_FOOT)
		why.add_theme_color_override("font_color", UiTheme.CINNABAR)
		why.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(why)

	var btn := Button.new()
	btn.flat = true
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var tip_key := str(fac.get("id", "")).replace("city_", "")
	var tip := str(main.DOOR_TIP.get(tip_key, ""))
	if tip == "":
		var sub := str(fac.get("subtitle", "")).strip_edges()
		tip = ("%s　%s" % [str(fac.get("title", "去处")), sub]).strip_edges() if sub != "" else str(fac.get("title", "去处"))
	if pinned_yard:
		tip = "船还开不出去。\n" + tip
	btn.tooltip_text = tip
	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", UiTheme.theme().get_stylebox("focus", "Button"))  # lane w54-a11y：原是空框，Tab 落在门上看不出（鼠标点出的焦点引擎不画）
	btn.pressed.connect(main._on_facility_pressed.bind(fac))
	btn.mouse_entered.connect(func(): card.add_theme_stylebox_override("panel", UiTheme.shore_door_hover()))
	btn.mouse_exited.connect(func(): card.add_theme_stylebox_override("panel", UiTheme.shore_door()))
	card.add_child(btn)
	return card


static func door_watermark(main: Control, fac: Dictionary) -> Control:
	var holder := Control.new()
	holder.name = "DoorMark"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.clip_contents = true
	var key := str(fac.get("id", "")).replace("city_", "")
	var ch := str(main.DOOR_MARK.get(key, str(fac.get("title", "")).left(1)))
	var mark := Label.new()
	mark.text = ch
	mark.set_meta(&"nk1_title", true)  # 纸上换色 / 换字体只做一次的记号：水印自带字体与色，不再改
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.add_theme_font_override("font", UiTheme.title_font())
	mark.add_theme_font_size_override("font_size", 90)
	mark.add_theme_color_override("font_color", Color(UiTheme.PAPER_TEXT, 0.08))
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	mark.offset_left = -130
	mark.offset_right = -14
	mark.offset_top = -10
	mark.offset_bottom = 14
	holder.add_child(mark)
	return holder


static func make_shore_shut(main: Control, fac: Dictionary) -> Button:
	var btn := Button.new()
	btn.text = str(fac.get("title", "去处"))
	# 热区 ≥64×32（美术规范小钮）；关着的门略宽一点，字不挤
	btn.custom_minimum_size = Vector2(120, 36)
	btn.set_meta("shore_shut", true)
	var tip_key := str(fac.get("id", "")).replace("city_", "")
	var open_tip := str(main.DOOR_TIP.get(tip_key, str(fac.get("subtitle", ""))))
	# 围城 / 封港时牙行上了门闸：不是轮转没轮到，候一日也不开，提示照实写。
	# 在身委办的交货地就是本港：这扇门仍在「未开」一排、不占今日三门，但点得进闭门页交货 / 毁约（见 _setup_market）
	if tip_key == "market" and not Economy.is_market_open(main.current_scene_id):
		var shut_line: String = main._market_shut_line(main.current_scene_id, false)
		if main._contract_due_here(main.current_scene_id):
			# 门字写明「交货」：关着的门一排里只有这扇点得进，不靠悬停才知道
			btn.text = "%s・交货" % btn.text
			btn.tooltip_text = "%s\n%s" % [shut_line, main.MARKET_SIDE_DOOR]
			btn.set_meta("side_door", true)
			btn.pressed.connect(func() -> void:
				main.load_scene(main.current_scene_id + "_market")
			)
		else:
			btn.tooltip_text = shut_line
			btn.pressed.connect(func() -> void:
				main.log_msg(shut_line)
				main.update_status_panel()
			)
	else:
		btn.pressed.connect(main._on_shore_shut)
		if open_tip != "":
			btn.tooltip_text = "今日未开。再候一日，门或另换。\n%s" % open_tip
		else:
			btn.tooltip_text = "今日未开。再候一日，门或另换。"
	UiTheme.style_button(btn, false)
	var shut_box := UiTheme.shore_shut()
	btn.add_theme_stylebox_override("normal", shut_box)
	btn.add_theme_stylebox_override("hover", shut_box)
	btn.add_theme_stylebox_override("pressed", shut_box)
	btn.add_theme_stylebox_override("focus", UiTheme.theme().get_stylebox("focus", "Button"))  # lane w54-a11y：焦点框原同 shut_box，Tab 停在未开的门上看不出
	btn.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	btn.add_theme_color_override("font_hover_color", UiTheme.TEXT_DIM)
	btn.add_theme_color_override("font_pressed_color", UiTheme.TEXT_DIM)
	return btn


static func on_shore_shut(main: Control) -> void:
	main.log_msg("今日此门未开。")
	main.update_status_panel()


static func on_shore_wait(main: Control) -> void:
	GameState.shore_salt += 1
	# 候日这句先写、再推日子：当天的月初通告（战况、月息、辞船）排在它上面，不被压住。
	# 守城页五扇门是固定的，候一日不换门，另写一句守城的
	main.log_msg("城上又守了一日。" if main._shore_mode == "siege" else "在岸上又候了一日，门又换了几处。")
	var before_ym := "%04d-%02d" % [Calendar.year, Calendar.month]
	var here: String = main.current_scene_id
	GameManager.advance_days(1)
	# 守城页候过城破时点：先记一句城破那天，再按城破结算，不退回寻常岸带
	if main._siege_overdue():
		main.log_msg("%s%s。援兵没有来。" % [Calendar.get_month_name(), Calendar.get_day_name()])
	if main._settle_overdue_siege():
		main.update_status_panel()
		return
	# 士人线没进城（停在兴化海口不点「入城」、或在别港）候进城破那个月：跨月当下就结「未归」，
	# 不等下次进港；岸带先清，册页底下不留昨日的「入城」卡、也不冒出新月的寻常卡
	if main._check_absent_from_xinghua():
		main._clear_shore()
		main.update_status_panel()
		return
	var miss: String = main._hanjiang_miss(before_ym, here)
	if miss == "death":
		main._clear_shore()
		main._hanjiang_miss_death(here)
		main.update_status_panel()
		return
	main._refresh_port_bg()
	# 按页型重排（守城页候一日仍是守城页，不会退回寻常岸带多出「看风」）
	main._build_shore()
	if miss == "letter":
		main._hanjiang_miss_letter()
	main.update_status_panel()


static func shore_pin_today(main: Control) -> bool:
	var hand := "%s|%d|%d" % [main.current_scene_id, Calendar.absolute_day(), GameState.shore_salt]
	if main._shore_pin_shipyard():
		main._shore_pin_hand = hand
		return true
	return main._shore_pin_hand == hand


static func shore_life(main: Control) -> void:
	if not main._SIEGE_SWITCHES.on("port_life") or main._shore_mode != "port":
		return
	var season := "calm"
	match Calendar.get_monsoon():
		Calendar.Monsoon.NORTHEAST:
			season = "ne"
		Calendar.Monsoon.SOUTHWEST:
			season = "sw"
	var text: String = main._PORT_LIFE.line(main.current_scene_id, season, Economy.war_status(main.current_scene_id))
	if text == "":
		return
	var band: VBoxContainer = main._shore_band()
	var life := Label.new()
	life.name = "ShoreLife"
	life.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_footnote(life)
	var note: Node = band.get_node_or_null("ShoreNote")
	if note is PanelContainer and note.get_child_count() == 1 and note.get_child(0) is Label:
		# 小笺里原只一枚行首注：换成上下两行，行首注在上，字号同行首注
		var hint := note.get_child(0) as Label
		note.remove_child(hint)
		var col := VBoxContainer.new()
		col.name = "ShoreNoteLines"
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 2)
		note.add_child(col)
		col.add_child(hint)
		life.add_theme_font_size_override("font_size", 16)
		col.add_child(life)
	else:
		# 夜潮皮肤：行首注直挂在岸带头一行，见闻跟在它下面，同一套浮字
		UiTheme.style_overlay(life)
		life.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		band.add_child(life)
		band.move_child(life, 1)
	life.text = text


static func late_text(main: Control, text: String) -> String:
	var out := text
	for cid in main.LATE_LINES:
		if not main._CHAR_ART.deceased(GameManager.get_character(str(cid))):
			continue
		for pair in main.LATE_LINES[cid]:
			out = out.replace(str(pair[0]), str(pair[1]))
	return out


## 寻常港页排好：出「靠港」；蒲家已经记上一笔（无引塞钱出过港、夹带违禁过关）再出「货引」；头一回跑完一程靠港（到过两港了）、
## 本机还一卷没记过，再出「航海日志」（没有自动存档）。守城、终局页不出。离了港页（进门、换页）还没轮到的撤下，下回进港页再出
static func tutorial_shore(main: Control) -> void:
	if main._shore_mode != "port":
		return
	main._mount_districts()
	var _acts: Node = main.port_mode.find_child("ShoreActions", true, false)
	if _acts != null and _acts.get_node_or_null("SailOpenSea3D") == null and main.has_method("_on_set_sail_3d"):
		var btn3d: Button = main._shore_action("亲航", Vector2(106, 48), true, main._on_set_sail_3d)
		btn3d.name = "SailOpenSea3D"
		btn3d.tooltip_text = "亲驾福船直入 3D 开放海疆（途中按 M 可切回传统海图）"
		_acts.add_child(btn3d)
		_acts.move_child(btn3d, mini(1, _acts.get_child_count() - 1))
	var on_shore := func() -> bool: return main.port_mode.visible and main._shore_mode == "port"
	main._TUTORIAL.offer(main, "port", on_shore)
	if GameState.pu_attention > 0:
		main._TUTORIAL.offer(main, "permit", on_shore)
	if GameState.visited_ports.size() >= 2 and not main._TUTORIAL.any_save():
		main._TUTORIAL.offer(main, "logbook", on_shore)


## 市舶司页排好：出「货引」——头一回进市舶司，或头一回被蒲家记上一笔之后的港页，先到哪处在哪处出；离了这一页还没轮到的撤下
static func tutorial_yamen(main: Control) -> void:
	var page: String = main.current_scene_id
	main._TUTORIAL.offer(main, "permit", func() -> bool: return main.current_scene_id == page and main.investigation_mode.visible)


## 寻常港页、且这港在 data/districts.json 里有城区时，岸上多一枚「城中各处」。守城、终局、没写城区的港不出。
static func mount_districts(main: Control) -> void:
	if main._shore_mode != "port":
		return
	if not main._DISTRICT_BOOK.has_port(main.current_scene_id):
		return
	var actions: Node = main.port_mode.find_child("ShoreActions", true, false)
	if actions == null:
		return
	if main.has_method("_has_town_map") and main._has_town_map(main.current_scene_id):
		actions.add_child(main._shore_action("坊市全图", Vector2(118, 42), false, main._open_town_map.bind("")))
	actions.add_child(main._shore_action("城中各处", Vector2(118, 42), false, main._open_districts))


static func begin_benches(main: Control, host: Node = null) -> void:
	var flow := HFlowContainer.new()
	flow.name = "Benches"
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 8)
	var parent: Node = host if host != null else main.choices_container
	parent.add_child(flow)
	main._slip_host = flow


static func end_benches(main: Control) -> void:
	main._slip_host = null


## 工席少的设施页（贡院两卡、行会几张），卡组在正文下、离开钮上那段竖直居中，不悬上半页留一片黑空。
## 内页列与 choices_container 撑满滚动视口，Benches 吃掉余高再收回自身高度居中；卡多到溢出时余高为零，照旧从上排、可滚。
## 换页时 _uncenter_benches 复位，别的页仍从上排。
static func center_benches(main: Control) -> void:
	if not (main._slip_host is HFlowContainer):
		return
	var inner := main.choices_container.get_parent() as Control
	if inner != null:
		inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.choices_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(main._slip_host as Control).size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER


static func uncenter_benches(main: Control) -> void:
	var inner := main.choices_container.get_parent() as Control
	if inner != null:
		inner.size_flags_vertical = Control.SIZE_FILL
	main.choices_container.size_flags_vertical = Control.SIZE_FILL
