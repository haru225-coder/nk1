extends RefCounted
## 从 Main.gd 原样搬出（Wave 2A 拆解控制器）。
## HudStatusBar：挽联幕 / 版面内缩、状态条提示、题名匾与港名匾、对话条适配、提示册页与无障碍挂载。
## 自 Main.gd 搬出，Main 留同名同签名的一行转发（传 self 作 main）；状态与节点仍归 Main，经 main 取；这里不存状态。


static func mount_veil(main: Control) -> void:
	var veil := ColorRect.new()
	veil.name = "Veil"
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = UiTheme.VEIL
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_child(veil)
	main.move_child(veil, main.background.get_index() + 1)
	main.background.modulate = Color(0.92, 0.86, 0.76)


static func inset_stage(main: Control) -> void:
	var box := main.get_node("HBoxContainer")
	box.offset_left = 16
	box.offset_top = 16
	box.offset_right = -16
	box.offset_bottom = -16
	box.add_theme_constant_override("separation", 14)


## 内页滚动区下面留一条，离开钉在这里，不跟工席一起滚出画面。
static func split_page_footer(main: Control) -> void:
	var margin: MarginContainer = main.investigation_mode.get_node("MarginContainer")
	var scroll: ScrollContainer = margin.get_node("Scroll")
	main._page_scroll = scroll
	margin.remove_child(scroll)
	var col := VBoxContainer.new()
	col.name = "PageColumn"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(col)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.clip_contents = true
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var inner := scroll.get_node_or_null("VBoxContainer")
	if inner is VBoxContainer:
		inner.add_theme_constant_override("separation", 6)
	col.add_theme_constant_override("separation", 8)
	# 滚动区底边 24px 渐隐：牙行货卡、酒馆第三排原先被视口底边一刀切断（第 2 轮美术 M3）
	var faded := UiTheme.fade_scroll(scroll, 24)
	faded.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(faded)
	var footer := HBoxContainer.new()
	footer.name = "PageFooter"
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 12)
	col.add_child(footer)
	main._page_footer = footer


static func clear_page_footer(main: Control) -> void:
	if main._page_footer == null:
		return
	var stale: Array = main._page_footer.get_children()
	for child in stale:
		main._page_footer.remove_child(child)
		child.queue_free()


## 离开港页（进设施、开船籍簿 / 人物志 / 航海日志）时抵港横幅快速淡去，不压在内页上（第 2 轮 UX M1）
static func dismiss_banner(main: Control) -> void:
	if main.is_inside_tree():
		main._CS_BANNER.dismiss_all(main.get_tree(), 0.15)


static func monsoon_short(main: Control) -> String:
	var desc := Calendar.get_monsoon_desc()
	if desc.begins_with("东北"):
		return "东北风"
	if desc.begins_with("西南"):
		return "西南风"
	return "转换期"


## 状态条那一格：记事最上那条；折起的一串仍取其中最上那则（与没折时同一则，LogFold.latest）
static func latest_log(main: Control) -> String:
	return LogFold.latest(main)


static func chapter_hint(main: Control) -> String:
	var prog := GameState.chapter_progress()
	if prog.get("ended", false):
		return "了结　%s" % str(prog.get("ending_title", ""))
	if prog.get("final", false) and prog.get("items", []).is_empty():
		return "终章・可了结"
	for it in prog.get("items", []):
		if it.get("done", false):
			continue
		if int(it.get("need", 1)) > 1:
			return "%s　%d / %d" % [it.get("label", ""), it.get("current", 0), it.get("need", 1)]
		return str(it.get("label", ""))
	# 章目全部走完 = 下一回入港即开章 / 了结：终章报「终章・可了结」，非终章留空。
	# 不在这里回 chapters.json 的 hint——那句是本章「要办哪几件」的总述，全办完了再上顶匾
	# 就成了催玩家去办已办完的事（泉州节拍抢在开章之前演时顶匾正是这一支），终章还会被它
	# 盖掉「终章・可了结」（lane w53-12 审计 b68de41）。hint 要给玩家看，得放在章目还没走完时
	# 看得到的地方（船籍簿章节段 / 顶匾悬停）——落点待拍板；tools/qa_w53_4_chapter_hint_probe.gd
	# 钉着这一支不回 hint。
	if prog.get("final", false):
		return "终章・可了结"
	return ""


static func dress_title(main: Control) -> void:
	main.main_title.add_theme_font_override("font", UiTheme.title_font())
	main.main_title.add_theme_font_size_override("font_size", 52)
	main.main_title.add_theme_color_override("font_color", UiTheme.GOLD)
	UiTheme.style_overlay(main.main_title)
	main.sub_title.add_theme_font_override("font", UiTheme.font())
	main.sub_title.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
	main.sub_title.add_theme_color_override("font_color", UiTheme.TEXT)
	main.sub_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.style_overlay(main.sub_title)
	# 绢本：题名是「东亚海域立志传」时换成书法（_setup_title_mode 里 sync_title_logo 切换；夜潮 title_logo() 为 null）
	var logo := UiTheme.title_logo()
	if logo != null and main.main_title.get_parent().get_node_or_null("TitleLogo") == null:
		main.main_title.get_parent().add_child(logo)
		main.main_title.get_parent().move_child(logo, main.main_title.get_index())
		logo.visible = false
	# 起始标题页的「重看开场」：墨钮，排在开卷钮下面；只在起始标题页显示（_setup_title_mode 切换）
	if main._rewatch_button == null:
		main._rewatch_button = Button.new()
		main._rewatch_button.name = "RewatchButton"
		main._rewatch_button.text = "重看开场"
		main._rewatch_button.custom_minimum_size = Vector2(150, 38)
		main._rewatch_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		main._rewatch_button.visible = false
		UiTheme.style_button(main._rewatch_button)
		main._rewatch_button.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
		main._rewatch_button.pressed.connect(main._on_rewatch_opening)
		# 「重看开场」与「人物志」并排一行，排在开卷钮下面（characters 线加人物志）
		var aux := HBoxContainer.new()
		aux.name = "TitleAux"
		aux.alignment = BoxContainer.ALIGNMENT_CENTER
		aux.add_theme_constant_override("separation", 16)
		aux.mouse_filter = Control.MOUSE_FILTER_IGNORE
		main.start_button.get_parent().add_child(aux)
		# 「续卷」：本机航海日志里记过卷才出，点开航海日志（只能翻阅，不能记录）——回头玩家不必再走一遍序章
		main._resume_button = Button.new()
		main._resume_button.name = "ResumeButton"
		main._resume_button.text = "续卷"
		main._resume_button.custom_minimum_size = Vector2(150, 38)
		main._resume_button.visible = false
		UiTheme.style_button(main._resume_button)
		main._resume_button.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
		main._resume_button.pressed.connect(main._show_save_dialog.bind(true))
		aux.add_child(main._resume_button)
		aux.add_child(main._rewatch_button)
		main._codex_title_button = Button.new()
		main._codex_title_button.name = "CodexTitleButton"
		main._codex_title_button.text = "人物志"
		main._codex_title_button.custom_minimum_size = Vector2(150, 38)
		main._codex_title_button.visible = false
		UiTheme.style_button(main._codex_title_button)
		main._codex_title_button.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
		main._codex_title_button.pressed.connect(main._open_codex.bind(""))
		aux.add_child(main._codex_title_button)
	if main.title_mode.get_node_or_null("TitlePlaque") != null:
		return
	var plaque := Panel.new()
	plaque.name = "TitlePlaque"
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.set_anchors_preset(Control.PRESET_CENTER)
	plaque.offset_left = -360
	plaque.offset_top = -210
	plaque.offset_right = 360
	plaque.offset_bottom = 190
	plaque.add_theme_stylebox_override("panel", UiTheme.title_plaque())
	main.title_mode.add_child(plaque)
	main.title_mode.move_child(plaque, 0)


static func mount_port_plaque(main: Control) -> void:
	var holder := CenterContainer.new()
	holder.name = "PortPlaqueHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_CENTER_TOP)
	holder.offset_left = -260
	holder.offset_top = 18
	holder.offset_right = 260
	holder.offset_bottom = 78
	main.port_mode.add_child(holder)
	main.port_mode.move_child(holder, 0)
	var plaque := PanelContainer.new()
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_theme_stylebox_override("panel", UiTheme.port_plaque())
	holder.add_child(plaque)
	main.port_title.get_parent().remove_child(main.port_title)
	plaque.add_child(main.port_title)
	main.port_title.layout_mode = 2
	main.port_title.offset_left = 0
	main.port_title.offset_top = 0
	main.port_title.offset_right = 0
	main.port_title.offset_bottom = 0
	main.port_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main.port_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## 调查页平时铺满中栏；卷首 cg_ 收成居中的册页，顶栏让开。
## dialogue=true：收成画面底下一条。正文限高，多出来的在条里滚；决断钉在条底，不跟正文滚走。画留在上头。
static func frame_sheet(main: Control, floating: bool, dialogue := false) -> void:
	main._show_strip(not floating)
	var sheet_margin: MarginContainer = main.investigation_mode.get_node("MarginContainer")
	main._cg_dialogue = floating and dialogue
	if main._page_scroll != null:
		# 对白条先按不滚排，_fit_dialogue 再按正文是否超出四行决定开不开滚
		main._page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if main._cg_dialogue else ScrollContainer.SCROLL_MODE_AUTO
	main.body_text.add_theme_font_size_override("normal_font_size", 20 if main._cg_dialogue else UiTheme.SIZE_BODY)
	if main._cg_dialogue:
		main._close_ledger()
		sheet_margin.add_theme_constant_override("margin_top", 20)
		sheet_margin.add_theme_constant_override("margin_bottom", 16)
		main.investigation_mode.anchor_left = 0.0
		main.investigation_mode.anchor_top = 1.0
		main.investigation_mode.anchor_right = 1.0
		main.investigation_mode.anchor_bottom = 1.0
		main.investigation_mode.offset_left = 72
		main.investigation_mode.offset_top = -196
		main.investigation_mode.offset_right = -72
		main.investigation_mode.offset_bottom = -12
		main.investigation_mode.grow_vertical = Control.GROW_DIRECTION_BEGIN
		main.scene_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		main._fit_dialogue.call_deferred()
		return
	main.investigation_mode.grow_vertical = Control.GROW_DIRECTION_BOTH
	if floating:
		main._close_ledger()
		sheet_margin.add_theme_constant_override("margin_top", 22)
		sheet_margin.add_theme_constant_override("margin_bottom", 18)
		main.investigation_mode.anchor_left = 0.5
		main.investigation_mode.anchor_top = 0.5
		main.investigation_mode.anchor_right = 0.5
		main.investigation_mode.anchor_bottom = 0.5
		main.investigation_mode.offset_left = -430
		main.investigation_mode.offset_top = -268
		main.investigation_mode.offset_right = 430
		main.investigation_mode.offset_bottom = 268
	else:
		# 上边留 18（lane fx4，原 8）：面板泥金内线在上沿下约 12px，28px 题头字顶原先压在线上，现离线约 7px；多出的 10px 由题头金线收窄抵回（Main.tscn 该 HSeparator separation 6）：滚动区少 10px、内页同少 10px，各页溢出量与原先相同。
		# 底边留 22：面板泥金内线在内容区里约 10px 处，页脚的离开 / 明日再看要离开它与框饰 ≥12（第 1 轮评审 M3），滚动区少 14px。
		sheet_margin.add_theme_constant_override("margin_top", 18)
		sheet_margin.add_theme_constant_override("margin_bottom", 22)
		main.investigation_mode.anchor_left = 0.0
		main.investigation_mode.anchor_top = 0.0
		main.investigation_mode.anchor_right = 1.0
		main.investigation_mode.anchor_bottom = 1.0
		main.investigation_mode.offset_left = 0
		main.investigation_mode.offset_top = 0
		main.investigation_mode.offset_right = 0
		main.investigation_mode.offset_bottom = 0
	main.scene_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if floating else HORIZONTAL_ALIGNMENT_LEFT


static func fit_dialogue(main: Control) -> void:
	if not main._cg_dialogue or main._page_scroll == null:
		return
	var inner := main._page_scroll.get_node_or_null("VBoxContainer") as Control
	if inner == null:
		return
	if not inner.minimum_size_changed.is_connected(main._fit_dialogue):
		inner.minimum_size_changed.connect(main._fit_dialogue)
	var footer_h := 0.0
	if main._page_footer != null:
		if not main._page_footer.minimum_size_changed.is_connected(main._fit_dialogue):
			main._page_footer.minimum_size_changed.connect(main._fit_dialogue)
		footer_h = main._page_footer.get_combined_minimum_size().y
	var inner_h := inner.get_combined_minimum_size().y
	var scroll_h := minf(inner_h, main.DIALOGUE_BODY_CAP)
	main._page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if inner_h > scroll_h + 4.0 else ScrollContainer.SCROLL_MODE_DISABLED
	var h := scroll_h + footer_h + 20.0 + 16.0 + 8.0 + 6.0
	var cap := main.get_viewport_rect().size.y * 0.42 if main.is_inside_tree() else 300.0
	h = clampf(h, 132.0, cap)
	main.investigation_mode.offset_top = -12.0 - h


## 船体改装是一等、二等、三等。职事品级另用初习 / 谙熟 / 老练，两套词不混。
static func fit_rank(main: Control, n: int) -> String:
	if n >= 3:
		return "三等"
	if n == 2:
		return "二等"
	if n <= 0:
		return "未装"
	return "一等"


## 船屋悬停用的成数。12 是一成二，90 是九成。只换说法，不改加成。
static func cheng_phrase(main: Control, percent: int) -> String:
	if percent <= 0:
		return ""
	var digits := PackedStringArray(["", "一", "二", "三", "四", "五", "六", "七", "八", "九"])
	var cheng := int(percent / 10)
	var rest := int(percent % 10)
	var s := ""
	if cheng >= 10:
		s = "十成"
	elif cheng > 0:
		s = ("两" if cheng == 2 else digits[cheng]) + "成"
	if rest > 0:
		s += digits[rest]
	return s


static func sail_fit_phrase(main: Control, level: int) -> String:
	var extra := int(round(12.0 * float(level)))
	if extra <= 0:
		return "此帆比光船并不更快"
	return "此帆比光船快%s" % main._cheng_phrase(extra)


static func armor_fit_phrase(main: Control, level: int) -> String:
	var left := int(round((1.0 - 0.10 * float(level)) * 100.0))
	if left >= 100:
		return "船体伤并不减轻"
	return "船体伤剩%s" % main._cheng_phrase(left)


## 职衔抽解写成每百剩多少。1 是 100，0.94 是 94。只换说法。
static func duty_per_hundred(main: Control, factor: float) -> int:
	return int(round(factor * 100.0))


## scenes.json 里四张兴化序章内页标题写成「内景」。画面上改成港名・去处，正文不动。
static func interior_title(main: Control, scene_id: String) -> String:
	var names := {
		"city_guild": "行会",
		"city_residence": "住处",
		"city_exam": "贡院",
		"city_tavern": "酒馆",
		"city_shipyard": "船屋",
	}
	var place := str(names.get(scene_id, ""))
	if place == "":
		return "内室"
	var port_id := str(GameState.last_port)
	var port_name := ""
	if port_id != "":
		port_name = GameManager.get_port_name(port_id)
	if port_name == "" or port_name == port_id:
		port_name = "兴化"
	return "%s・%s" % [port_name, place]


## 内景页的 JSON 正文是空的。进门补一句屋子说明，点调查项才展开原文。
static func interior_lead(main: Control, scene_id: String) -> String:
	match scene_id:
		"city_guild":
			return "行首正与几名蕃商核对舱位。墙上钉着一张抄来的远港价目。"
		"city_residence":
			return "一间租来的下处，屋角堆着几卷未拆的旧账。"
		"city_exam":
			return "贡院朱门紧闭。今科未开，阶下只有几个背着书箧的士子在张望。"
		"city_tavern":
			return "劣酒与喧哗。邻桌有人压低了声音。"
		"city_shipyard":
			return "桐油和潮气。坞里还停着没漆完的船板。"
		_:
			return ""


## 职事品级。数据里只有 1–3，不再用星号。
static func skill_rank(main: Control, n: int) -> String:
	return Crew.rank_word(n)


## 一枚朱砂小印（方 26，马善政印面字）：代替告警前的「⚠」
static func seal_mark(main: Control, ch: String) -> Control:
	var seal := PanelContainer.new()
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.custom_minimum_size = Vector2(26, 26)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.SEAL if UiTheme.IS_JUANBEN else UiTheme.CINNABAR
	box.corner_radius_top_left = 2
	box.corner_radius_top_right = 3
	box.corner_radius_bottom_left = 3
	box.corner_radius_bottom_right = 2
	seal.add_theme_stylebox_override("panel", box)
	var l := Label.new()
	l.text = ch
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UiTheme.title_font())
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", UiTheme.SEAL_TEXT)
	seal.add_child(l)
	return seal


## 小数目写中文（零 至 九十九）：册页、城防账等上屏文字用，钱数这类账目仍写阿拉伯数字
static func cn_num(main: Control, n: int, liang := false) -> String:
	return GameManager.cn_num(n, liang)


static func show_notice_dialog(main: Control, title: String, head: String, text: String, ending: String = "", aside: String = "") -> void:
	if ending != "":
		GameState.finish(ending, text)
	# 云端 7f92 起主场景不再弹系统对话框；本地 main 的终局通知改走同一张居中册页（ChapterSheet），「记下这一纲」后回到当前场景（终局后港口页由 _setup_ended_port 接管）。
	# ending 随 res 交给册页：有结局过场先演过场，册页弹出时再换结算底图（ENDING_BG）。不落结局的（辞呈三条路的去向）不是了结：
	# 眉题写时地、大题写事由、钮「合上册页」，不印「了结 / 记下这一纲」（同战报册页另传眉题钮字）
	var shown_head := head if title == "" else "%s　%s" % [title, head]
	var sheet := {"title": shown_head, "text": text, "resolved": true, "scene": "", "ending": ending} if ending != "" else {"title": title, "text": text, "resolved": true, "scene": "", "kicker": head, "ok_text": "合上册页"}
	if aside != "":
		sheet["aside"] = aside
	main._show_chapter_dialog(sheet)


## 把建好的一块挂进树：块里 Label / Button 的字先摘下，挂上之后再填回（lane w53-3）。
## 带汉字的 Label / Button 带着字进树，Godot 4.6 下一枚要多耗 5～15 毫秒；空着进树、挂上再填字只要几十微秒，
## 挂好之后的字、尺寸、悬停句都与带字进树时一样（实测）。牙行页一按买卖就整页重排——柜上三张卡、委办栏、
## 闭柜货钮、页脚两钮约六十枚——原先一按卡 0.8 秒。tools/qa_w53_3_market_rerender_probe.gd 守。
static func attach_quiet(main: Control, parent: Node, block: Node) -> void:
	var stash: Array = []
	main._lift_texts(block, stash)
	parent.add_child(block)
	for pair in stash:
		(pair[0] as Node).set("text", pair[1])


static func lift_texts(main: Control, n: Node, stash: Array) -> void:
	if (n is Label or n is Button) and str(n.get("text")) != "":
		stash.append([n, n.get("text")])
		n.set("text", "")
	for c in n.get_children():
		main._lift_texts(c, stash)


static func a11y_mount(main: Control) -> void:
	var nav: Variant = main._KEY_NAV.new()
	nav.name = "KeyNav"
	nav.main = main
	main.add_child(nav)
	main._key_nav = nav


## 捻缝等级说法（lane ship2）：放在 Main 末尾，不挪 main_splits 记的转发快照行号。
static func seam_fit_phrase(main: Control, level: int) -> String:
	var left := int(round((1.0 - 0.10 * float(level)) * 100.0))
	if left >= 100:
		return "缝未捻紧，风涛触浅照旧伤船湿货"
	return "捻紧后，风涛触浅之伤与湿货剩%s" % main._cheng_phrase(left)
