extends RefCounted
## 从 Main.gd 原样搬出（Wave 2A 拆解控制器）。
## PortSessionController：港页层、进港与启航、设施卡与进门、港页 / 终局 / 了结札记、歇息与行情、
## 旅店 / 住处 / 牙行补给钮等回调。
## 自 Main.gd 搬出，Main 留同名同签名的一行转发（传 self 作 main）；状态与节点仍归 Main，经 main 取；这里不存状态。


static func show_port_layer(main: Control, show: bool, dur := 0.2, plate_only := false) -> void:
	var nodes: Array = [main.port_mode.get_node_or_null("PortPlaqueHolder")]
	if not plate_only:
		nodes.append(main.port_mode.get_node_or_null("ShoreBand"))
	for n in nodes:
		if not (n is CanvasItem):
			continue
		var ci := n as CanvasItem
		var old: Variant = ci.get_meta(&"nk1_fade_tw") if ci.has_meta(&"nk1_fade_tw") else null
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		var target := 1.0 if show else 0.0
		if dur <= 0.0 or not ci.is_inside_tree() or not main._CINE.live():
			ci.modulate.a = target
			continue
		var tw := ci.create_tween()
		tw.tween_property(ci, "modulate:a", target, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		ci.set_meta(&"nk1_fade_tw", tw)


static func on_enter_port(main: Control, port_id: String) -> void:
	if GameManager.get_port_by_id(port_id).is_empty():
		return
	# 城防没了结的旧档过了城破时点：先按城破结算（不然「未归」见城防开着会跳过，陈文龙接着跑商）。
	# 进港时已在排岸带之前结算过（_setup_port_mode）的，这里不再往下走
	if main._siege_fell_on_entry or main._settle_overdue_siege():
		main._siege_fell_on_entry = false
		return
	if main._check_absent_from_xinghua():
		return
	var first_port := GameState.visited_ports.is_empty()
	GameState.visit_port(port_id)
	# 拍板 E-10：节拍演出账——抵达这一针条件够且未记名 = 就地演那一幕（关断开关关掉 = _beats 空账、一步不动）。
	# 接演港见 PortBeats.QUEST_PORTS：泉州主链之外，庆元 / 博多 / 占城三港只演章二后的委托线；
	# 各线的头针都带条件（章序 / 已演旧账 / 已接短札 / 记港数），航路首抵与既有 route 断言仍进港页记 visited_ports。
	# 流求 / 兴化不接：剧情幕不能冒充港口（ryukyu_bay / hakata_ledger 不记港）。
	main._beats_book()
	# 新档 / 老档 seed：开关开着、拍账一笔未记过，把序章沿途已演的戏（DEFAULT_SEED）记上——
	# 每个会话只下一回（loaded_with_beats 不入存档）：读老档（没 beats_seen）开关打开头一回到港也 seed 一回，
	# seed 过的会话不再补（玩家后头清账是自己的玩法）
	if main._BEATS.enabled() and GameState.beats_seen.is_empty() and not GameState.loaded_with_beats and not GameState.siege_open():
		for seed_entry in main._BEATS.DEFAULT_SEED:
			GameState.beat_mark(seed_entry)
		GameState.loaded_with_beats = true
	# 老档补账（lane w53-6）：拍账接回运行时之前的档（或那以后读老档、seed 只记了 start 的档）没记演幕，
	# 序章各幕其实早已演过——节拍幕的选项各带一枚旗，档里有其一 = 那一幕点过，照记名，不再从 monk 起重演
	if main._BEATS.enabled() and port_id == "quanzhou" and not GameState.siege_open() and not GameState.is_ended():
		for entry in main._beats.entries():
			if main._beat_scene_chosen(entry):
				GameState.beat_mark(entry)
	# 守城开着的会话不演拍不动账（城破了算、戏让位守城）；终局落定后回港也不演不动账
	# （wave22 待定项② 已准「终局后港口节拍一律不再演」：港页只剩回顾札记，「重读结局」、进出设施
	#  都不走这条路——守卫只拦节拍）。终局判定只读现量 GameState.is_ended()（b2 的
	#  GameState.gd 不加字段）。终局守卫已下沉进 PortBeats.due/arrive 接口（w26-k7）：
	#  末参传 is_ended()，达成「终局后不演」成为账口自身的性质、不再靠本处先截。
	var ar: Dictionary = {} if not (port_id in main._BEATS.QUEST_PORTS) or GameState.siege_open() else main._beats.arrive(port_id, GameState.beats_seen, GameState.beat_flag_names(), GameState.visited_ports, GameState.chapter, GameState.is_ended())
	if not ar.is_empty():
		var mark := str(ar.get("mark", ""))
		var entry := str(ar.get("beat", {}).get("entry", ""))
		GameState.beat_mark(mark if mark != "" else entry)
		if bool(ar.get("play", false)) and entry != "" and GameManager.get_scene_by_id(entry) != {}:
			# 就地演出那一幕（港页已排好、戏叠上面；scene_unlocked 那道不再查——节拍 requires 就是它的开锁口）
			main._load_scene_inner(entry)
			return
	var event_ready := true
	var res := GameState.try_advance_chapter()
	if res.get("advanced", false) or res.get("resolved", false):
		main._show_chapter_dialog(res)
		event_ready = false
	elif first_port and GameState.chapter == 1 and main._CINE.live():
		# 序章走完、第一次踏上港口（岸页开张）：第一章开卷。只演卡，不弹册页。
		# 卡紧跟在港页 load_scene 之后：黑场第 0 帧就压满，不先露出港页再压黑（第 2 轮美术 M1）
		main._CS_CARD.play(main, 1, main._CINE.DATA, main._CINE.year_text(Calendar.year, Calendar.ERAS), true)
		event_ready = false
	elif main._arrival_banner and main._CINE.live() and main._shore_kind_now == "port":
		# 海图回港的真正抵港：旧绢挂签报副题（港名已在顶上的墨刷匾里，同屏不写第二遍），居中挂在匾下；
		# 不拦输入、2.65 秒自退；开章 / 了结时让位给章节卡与结局过场。
		# 这次进港排的是守城 / 终局岸带（要演「兴化军・围城」一类题签）：太平时节的挂签不出，不压在题签底下白演一遍
		main._CS_BANNER.show_banner(main, port_id, main._CINE.DATA, 0.285, false)
	main.update_status_panel()
	if event_ready and main._arrival_banner:
		# 仅真正抵港（海图出航后回港；巡检直载 / 设施折返 _arrival_banner 为 false）才查动态事件。
		# 活画面有 2.65 秒抵港挂签，延后到签退再弹，免得被 CanvasLayer 40 盖住；headless 无签，立即弹。
		var wait_banner: bool = main._CINE.live() and main._shore_kind_now == "port"
		EventNet.maybe_trigger_on_port(main, port_id, wait_banner)


static func on_set_sail(main: Control) -> void:
	if GameState.is_ended():
		main.log_msg("【此局已终】%s。船不再出港了。" % GameState.ended)
		return
	if not Fleet.can_sail():
		var bad := Fleet.crew_shortfall()
		if bad.is_empty():
			main.log_msg("【无法出海】水手不足，船开不动。先去船屋雇人。")
		else:
			var parts := PackedStringArray()
			for b in bad:
				parts.append("%s　水手 %d / %d" % [b["name"], b["crew"], b["crew_min"]])
			main.log_msg("【无法出海】水手不足　%s。先去船屋雇人。" % "、".join(parts))
		main.update_status_panel()
		return
	if Fleet.supply_days() < 2:
		main.log_msg("【补给不足】水粮撑不过两日，此时出海是拿全船人的命赌。")
		main.update_status_panel()
		return

	var res: Dictionary = GameState.depart_inspection()  # 货引请领之后又装了货的先补抽解，补不起不放行（lane w54-econ）
	main.log_msg(res["msg"])
	main.update_status_panel()

	if res["passed"]:
		GameManager.depart_permit = GameState.has_customs_permit; GameState.consume_permit(); GameManager.depart_note = str(res["msg"])  # 用的是不是货引、验引那句，都交给海图（lane w54-tutorial）
		# 记下出港（港、日）：回港时据此判断是不是真正抵港，决定出不出抵港横幅（会话内，不进存档）
		main._CINE.note_departure(GameState.last_port, Calendar.absolute_day())
		main.get_tree().change_scene_to_file("res://scenes/SeaChart.tscn")


static func on_facility_pressed(main: Control, fac: Dictionary) -> void:
	var raw_id := str(fac.get("id", ""))
	# 本地 main 的终局特殊卡（涵江 / 辞呈 / 崖山 / 纲首 / 守城 siege_*）不走「今日只开三处」，先分发
	if GameState.is_ended():
		return
	if raw_id == main.CARD_HANJIANG:
		main._on_hanjiang_escape()
		return
	if raw_id == main.CARD_RESIGN:
		main._on_resign_1275()
		return
	if raw_id == main.CARD_YASHAN:
		main._on_yashan()
		return
	if raw_id == main.CARD_GANGSHOU:
		main._on_gangshou_end()
		return
	if raw_id.begins_with("siege_"):
		main._on_siege_card(raw_id)
		return
	if raw_id.begins_with("city_") and raw_id not in main.shore_hand:
		main.log_msg("今日此门未开。")
		main.update_status_panel()
		return
	var target_scene = raw_id
	# 兴化序章三张卡仍进调查页；已经踏足泉州之后再回兴化，改走动态页。
	if (
		main.current_scene_id == "xinghua"
		and target_scene in main.PROLOGUE_ONLY_FACILITIES
		and not ("quanzhou" in GameState.visited_ports)
	):
		main.load_scene(target_scene)
		return
	# 旅店 city_inn 与牙行一样在 REMAPPED_FACILITIES 里，随当前港口改写（云端 be04/c148/00b4）。
	if target_scene in main.REMAPPED_FACILITIES:
		target_scene = main.current_scene_id + "_" + target_scene.trim_prefix("city_")
		main.load_scene(target_scene)
		return
	if target_scene != "":
		main.load_scene(target_scene)


static func make_facility_card(main: Control, fac: Dictionary) -> Control:
	var card = PanelContainer.new()
	card.custom_minimum_size = Vector2(280, 90)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.1, 0.6)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.3, 0.3, 0.3, 0.5)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	card.add_theme_stylebox_override("panel", style)

	var hbox = HBoxContainer.new()
	card.add_child(hbox)

	var icon_id = fac.get("id", "").replace("city_", "")
	var icon_path = "res://assets/icon_" + icon_id + ".png"
	var tex_rect = TextureRect.new()
	tex_rect.custom_minimum_size = Vector2(80, 80)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	var icon_tex := GameManager.load_texture(icon_path)
	if icon_tex != null:
		tex_rect.texture = icon_tex

	var icon_margin = MarginContainer.new()
	icon_margin.add_theme_constant_override("margin_left", 5)
	icon_margin.add_theme_constant_override("margin_right", 5)
	icon_margin.add_child(tex_rect)
	hbox.add_child(icon_margin)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(vbox)

	var title_lbl = Label.new()
	title_lbl.text = fac.get("title", "无名之处")
	title_lbl.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title_lbl)

	var sub_lbl = Label.new()
	sub_lbl.text = fac.get("subtitle", "")
	sub_lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7, 1))
	sub_lbl.add_theme_font_size_override("font_size", 14)
	vbox.add_child(sub_lbl)

	var btn = Button.new()
	btn.flat = true
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(main._on_facility_pressed.bind(fac))
	btn.mouse_entered.connect(func(): style.bg_color = Color(0.25, 0.25, 0.3, 0.8))
	btn.mouse_exited.connect(func(): style.bg_color = Color(0.1, 0.1, 0.1, 0.6))
	card.add_child(btn)

	return card


static func setup_port_mode(main: Control, scene_data: Dictionary) -> void:
	main._show_strip(true)
	main._close_ledger()
	main.title_mode.visible = false
	main.investigation_mode.visible = false
	main.npc_mode.visible = false
	main.port_mode.visible = true
	main._show_port_layer(true, 0.0)
	# 港名先写上，再分终局 / 守城：原先两条分支在赋值前就 return，匾上留着上一港的名字，
	# 终局匾再拿旧字拼「・结局名」，进出一次设施就累加一截（第 2 轮 UX B1）
	main.port_title.text = str(scene_data.get("title", "未知港口"))
	main._port_scene_facilities = scene_data.get("facilities", []).duplicate()
	main._shore_kind_now = ""
	# 守城待结的城破（第三阵战报之后、旧档过了城破时点）在排岸带之前结算：底下不先排一遍寻常港页
	main._siege_fell_on_entry = main._settle_siege_before_shore()
	if main._siege_fell_on_entry:
		main.update_status_panel()
		return
	main._build_shore()
	main.update_status_panel()


static func setup_ended_port(main: Control) -> void:
	# 港名已由 _setup_port_mode 写好；这里只拼一次结局名（不再拿旧匾文字累加）
	main.port_title.text = main._UI_TRANSITION.endgame_title(main._ended_port_base(), GameState.ended)
	main._fit_port_title()
	# 云端港口页没有左右栏：札记是岸带上方一方墨笺，动作行只留「重读结局」「航海日志」「人物志」
	main._shore_mode = "ended"
	main._shore_facilities = []
	main._refresh_shore()
	main.update_status_panel()


static func ended_port_base(main: Control) -> String:
	var base: String = main.port_title.text
	if base.find("・") >= 0 and base.ends_with(GameState.ended):
		base = base.trim_suffix("・" + GameState.ended)
	return main._ended_place(base)


static func epilogue_slip(main: Control) -> Control:
	var parts: Array = main._band_slip("EpilogueSlip")
	var slip: PanelContainer = parts[0]
	var col: VBoxContainer = parts[1]
	slip.custom_minimum_size = Vector2(760, 0)
	main._band_head(col, "航海札记", "终", GameState.ended_at)
	var lines_box := VBoxContainer.new()
	lines_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines_box.add_theme_constant_override("separation", 6)
	lines_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := 0
	for line in GameState.epilogue_lines():
		var l: Label = main._band_line(lines_box, str(line), UiTheme.TEXT, 16)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(724, 0)
		n += main._epilogue_rows(str(line))
	if n <= 7:
		col.add_child(lines_box)
	else:
		var scroll := ScrollContainer.new()
		scroll.name = "EpilogueScroll"
		scroll.custom_minimum_size = Vector2(724, 170)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.add_child(lines_box)
		col.add_child(UiTheme.fade_scroll(scroll, 24))
	if GameState.ended_text != "":
		var foot: Label = main._band_line(col, "结局册页在岸下，「重读结局」可再翻开。", UiTheme.TEXT_DIM, 16)
		foot.name = "EpilogueFoot"
		foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return slip


static func epilogue_rows(main: Control, text: String, width := 724.0) -> int:
	var para := TextParagraph.new()
	para.add_string(text, UiTheme.font(), 16)
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.width = width
	return maxi(1, para.get_line_count())


static func on_reread_ending(main: Control) -> void:
	if is_instance_valid(main._chapter_host) or GameState.ended_text == "":
		return
	var kicker := "重读" if GameState.ended_at == "" else "重读・%s" % GameState.ended_at
	# 初读大题里结局名后面那截（忠肃的时地与城破原因）记在 ended_head，重读照初读写，援绝 / 粮尽 / 力竭分得出来
	var title := GameState.ended if GameState.ended_head == "" else "%s　%s" % [GameState.ended, GameState.ended_head]
	main._show_chapter_dialog({"title": title, "text": GameState.ended_text, "resolved": true,
		"scene": "", "ending": "", "kicker": kicker, "ok_text": "合上册页"})


static func ended_place(main: Control, port_base: String) -> String:
	var at := GameState.ended_at
	var cut := at.rfind("・")
	var place := at.substr(cut + 1) if cut >= 0 else ""
	if place == "" or place == GameManager.get_port_name(GameState.last_port):
		return port_base
	return place


static func no_enter(main: Control, btns: Array) -> void:
	for b in btns:
		if b is Button:
			(b as Button).set_meta("no_enter", true)


static func fork_no_enter(main: Control, btn: Button, choices: Array) -> void:
	var forks := 0
	for c in choices:
		if typeof(c) == TYPE_DICTIONARY and GameState.choice_visible(c) and not main._is_page_turn(str((c as Dictionary).get("label", "继续"))):
			forks += 1
	if forks >= 2:
		btn.set_meta("no_enter", true)


static func on_rest(main: Control, days: int, port_id: String, rate: int = main.INN_RATE, place: String = "店中") -> void:
	var cost := days * rate
	if not GameState.spend_money(cost):
		main.log_msg("【钱不够】掌柜把算盘一推：「客官，先结了前账罢。」")
		return
	var before_ym := "%04d-%02d" % [Calendar.year, Calendar.month]
	GameManager.advance_days(days)
	Fleet.morale = mini(Fleet.MORALE_MAX, Fleet.morale + days * 2)
	main.log_msg("在%s歇了 %d 日，付房钱 %d。如今是 %s，%s。" % [
		place, days, cost, Calendar.get_date_string(), Calendar.get_monsoon_desc(),
	])
	var miss: String = main._hanjiang_miss(before_ym, port_id)
	if miss == "death":
		main._hanjiang_miss_death(port_id)
		main.update_status_panel()
		return
	main.load_scene(main.current_scene_id)
	if miss == "letter":
		main._hanjiang_miss_letter()


static func monsoon_forecast(main: Control) -> String:
	var cur := Calendar.get_monsoon()
	var m: int = Calendar.month
	var d: int = Calendar.day
	var days := 0
	for i in range(1, 366):
		var mm: int = m
		var dd: int = d + i
		while dd > Calendar.DAYS_PER_MONTH:
			dd -= Calendar.DAYS_PER_MONTH
			mm += 1
			if mm > Calendar.MONTHS_PER_YEAR:
				mm = 1
		var next_monsoon: int
		if mm >= 10 or mm <= 2:
			next_monsoon = Calendar.Monsoon.NORTHEAST
		elif mm >= 5 and mm <= 8:
			next_monsoon = Calendar.Monsoon.SOUTHWEST
		else:
			next_monsoon = Calendar.Monsoon.TRANSITION
		if next_monsoon != cur:
			days = i
			break
	if days == 0:
		return ""
	return "掌柜掐指算了算。约 %d 日后风信要转。北上博多、高丽须候西南风　五至八月。南下流求、南洋须候东北风　十月至次年二月。" % days


static func contract_rest_mark(main: Control, days: int) -> String:
	var cst := GameState.contract_status()
	if cst.is_empty():
		return ""
	if days > int(cst.get("days_left", 0)):
		return "・误期"
	return ""


static func collect_spreads(main: Control, port_id: String, limit: int = 3) -> Array:
	var rows: Array = []
	for p in GameManager.unlocked_ports():
		var pid: String = p.get("id", "")
		if pid == port_id or pid.ends_with("_harbor") or not Economy.is_market_open(pid) or not Economy.is_market_open(port_id):
			continue
		for gid in Economy.goods_at(port_id):
			if not Economy.is_traded(pid, gid):
				continue
			var buy_p: int = Economy.buy_price(port_id, gid)
			var sell_p: int = Economy.sell_price(pid, gid)
			var profit: int = sell_p - buy_p
			if profit > 0:
				rows.append({
					"profit": profit, "port": pid, "good": gid,
					"buy": buy_p, "sell": sell_p,
				})
	rows.sort_custom(func(a, b): return int(a["profit"]) > int(b["profit"]))
	if limit > 0 and rows.size() > limit:
		return rows.slice(0, limit)
	return rows


static func gather_price_intel(main: Control, port_id: String) -> String:
	var rows: Array = main._collect_spreads(port_id, 1)
	if rows.is_empty():
		return "【闲谈】几个老水手翻来覆去只讲当年的风暴，没打听出新行情。"
	var best: Dictionary = rows[0]
	GameState.note_rumor(str(best["port"]), str(best["good"]), Economy.get_rate(str(best["port"]), str(best["good"])))
	return "【行情】邻座的牙人压低声音：「%s　眼下缺%s，此地买了运过去，一件能多得　%d 钱。」" % [
		GameManager.get_port_name(best["port"]),
		GameManager.get_good_name(best["good"]),
		int(best["profit"]),
	]


static func chen_zan_stake_open(main: Control) -> bool:
	var war: Dictionary = GameManager.get_port_by_id("xinghua").get("war", {})
	var keys: Array = war.keys()
	keys.sort()
	for ym in keys:
		if str(war[ym]) == "besieged":
			return "%04d-%02d" % [Calendar.year, Calendar.month] < str(ym)
	return true

