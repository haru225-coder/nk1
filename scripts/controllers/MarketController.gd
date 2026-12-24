extends RefCounted
## 从 Main.gd 原样搬出（Wave 2A 拆解控制器）。


static func setup_market(main: Control, port_id: String) -> void:
	main.scene_title.text = "%s・牙行" % GameManager.get_port_name(port_id)
	var market_open := Economy.is_market_open(port_id)
	main.body_text.text = "柜上只摆三样。牙人过秤开票；要看别的，明日再来。"

	var goods_ids: Array = Economy.goods_at(port_id)
	# 多船时选船装货。从别的页进来回到旗舰；本页刷新则留下刚才那艘。
	if not main._market_hold or main._market_ship < 0 or main._market_ship >= Fleet.ships.size():
		main._market_ship = 0
	main._market_hold = false

	# 柜上三样先发，委办单上的「凑得出」按今日柜上现货算；上了门闸或无牙行则柜上空。同一日里买卖、出门再进都是这一手（_broker_today）
	main.broker_hand = PackedStringArray()
	if market_open and not goods_ids.is_empty():
		var catalog: Array = []
		for raw_gid in goods_ids:
			var gid := str(raw_gid)
			catalog.append({
				"id": gid,
				"role": str(Economy.get_role(port_id, gid)),
				"buy": Economy.buy_price(port_id, gid),
			})
		main.broker_hand = main._broker_today(port_id, BrokerSlip.deal(catalog, GameState.broker_salt, main._broker_held_id(port_id)))

	# 上了门闸：正文只一句门闸（不写「柜上只摆三样」）、不开新委办（岸上三门里牙行也不占席，见 ShoreDraft.deal）。
	# 在身委办的交货地就是本港时，那一行（交货 / 毁约）照旧补出：委办 due_day 不因围城停表，
	# 不留这条路，送兴化的委办撞上围城月就必逾期（09-29 复核 major）。「未开」一排的牙行此时点得进来，见 _make_shore_shut。
	if not market_open:
		main.body_text.text = main._market_shut_line(port_id, true)
		if main._contract_due_here(port_id):
			main.body_text.text += "\n\n" + main.MARKET_SIDE_DOOR
			main._add_contract_panel(port_id)
		main._add_leave_button(port_id)
		return

	main._add_contract_panel(port_id)

	if goods_ids.is_empty():
		main.body_text.text = "此地无正经牙行，只几个渔妇晒网。"
		main._add_leave_button(port_id)
		return

	if Fleet.ships.size() > 1:
		var sel := HFlowContainer.new()
		sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel.add_theme_constant_override("h_separation", 6)
		sel.add_theme_constant_override("v_separation", 6)
		var lbl := Label.new()
		lbl.text = "装至"
		lbl.custom_minimum_size = Vector2(44, 0)
		UiTheme.style_footnote(lbl)
		lbl.add_theme_color_override("font_color", UiTheme.TEXT)
		sel.add_child(lbl)
		for i in range(Fleet.ships.size()):
			var idx := int(i)
			var sname := Fleet.display_name(idx)
			var chip := Button.new()
			chip.text = "%s　空 %d" % [sname, int(Fleet.ship_free_capacity(idx))]
			chip.pressed.connect(main._select_market_ship.bind(idx))
			sel.add_child(chip)
			UiTheme.style_chip(chip, idx == main._market_ship)
		main._attach_quiet(main.choices_container, sel)

	var slips := HBoxContainer.new()
	slips.name = "BrokerSlips"
	slips.add_theme_constant_override("separation", 12)
	slips.alignment = BoxContainer.ALIGNMENT_CENTER
	slips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.choices_container.add_child(slips)
	for slip_id in main.broker_hand:
		main._attach_quiet(slips, main._make_market_row(port_id, slip_id))
	main._TREASURE_SHOP.setup(main, port_id)

	# 「明日再看 / 离开」钉在页脚（与 _add_leave_button 同一处），不跟柜上三样一起滚出画面：
	# 1280×720 下这一行原先挂在滚动区里，静止时只露出上半截（第 1 轮评审 M2 / M8）
	var actions: HBoxContainer = main._page_footer if main._page_footer != null else HBoxContainer.new()
	var tomorrow := Button.new()
	tomorrow.text = "明日再看"
	tomorrow.custom_minimum_size = Vector2(160, 42)
	tomorrow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tomorrow.pressed.connect(main._on_broker_wait)
	UiTheme.style_button(tomorrow, false)
	main._attach_quiet(actions, tomorrow)
	var leave := Button.new()
	leave.text = "离开"
	leave.custom_minimum_size = Vector2(120, 42)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	leave.pressed.connect(func(): main.load_scene(port_id))
	UiTheme.style_leave_button(leave)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	main._attach_quiet(actions, leave)
	if actions != main._page_footer:
		actions.add_theme_constant_override("separation", 12)
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		main._attach_quiet(main.choices_container, actions)

	var shut := HFlowContainer.new()
	shut.name = "BrokerShut"
	shut.add_theme_constant_override("h_separation", 8)
	shut.add_theme_constant_override("v_separation", 6)
	shut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for raw_shut in goods_ids:
		var shut_id := str(raw_shut)
		if shut_id in main.broker_hand:
			continue
		var shut_btn := Button.new()
		shut_btn.text = GameManager.get_good_name(shut_id)
		shut_btn.custom_minimum_size = Vector2(96, 34)
		var shut_icon: Texture2D = main._good_icon_tex(shut_id)
		if shut_icon != null:
			shut_btn.icon = shut_icon
			shut_btn.expand_icon = false
			shut_btn.add_theme_constant_override("icon_max_width", 22)
		shut_btn.set_meta("broker_shut", true)
		shut_btn.pressed.connect(main._on_broker_shut)
		UiTheme.style_button(shut_btn, false)
		var shut_box := UiTheme.shore_shut()
		shut_btn.add_theme_stylebox_override("normal", shut_box)
		shut_btn.add_theme_stylebox_override("hover", shut_box)
		shut_btn.add_theme_stylebox_override("pressed", shut_box)
		shut_btn.add_theme_stylebox_override("focus", UiTheme.theme().get_stylebox("focus", "Button"))  # lane w54-a11y：焦点框原同 shut_box（叠一层等于没画），Tab 停在这排看不出
		shut_btn.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		shut_btn.add_theme_color_override("font_hover_color", UiTheme.TEXT_DIM)
		shut.add_child(shut_btn)
	main._attach_quiet(main.choices_container, shut)

	main.choices_label.visible = true
	main.choices_label.text = "舱位 %d / %d 料" % [int(Fleet.used_capacity()), int(Fleet.total_capacity())]; main._tutorial_market()  # 新手小笺（lane w54-tutorial）


## 牙行上了门闸的那一句。海口不是城，不写「城中」，也不借城里的战况名（海口跟着城一起闭门）。
## page 为真是牙行页正文，否则是岸上「未开」一排的悬停 / 点按提示。
static func market_shut_line(main: Control, port_id: String, page: bool) -> String:
	if "海口" in (GameManager.get_port_by_id(port_id).get("tags", []) as Array):
		return "海口的牙行也上了门闸，无人开秤。"
	if page:
		return "牙行上了门闸。%s，城中只剩米价在动，无人开秤。" % Economy.war_label(port_id)
	return "牙行上了门闸。%s，无人开秤。" % Economy.war_label(port_id)


## 在身委办的交货地就是这里
static func contract_due_here(main: Control, port_id: String) -> bool:
	var cst := GameState.contract_status()
	return not cst.is_empty() and str(cst.get("dest", "")) == port_id


static func broker_held_id(main: Control, port_id: String) -> String:
	var best_id := ""
	var best_qty := 0
	for raw_gid in Economy.goods_at(port_id):
		var gid := str(raw_gid)
		var qty := Fleet.cargo_qty(gid)  # 全队舱里的件数：货装在哪艘船都占第一席（lane w53-3；原先只看「装至」选的那艘，进页默认旗舰）
		if qty > best_qty or (qty == best_qty and qty > 0 and (best_id == "" or gid < best_id)):
			best_qty = qty
			best_id = gid
	if best_qty <= 0:
		return ""
	return best_id


static func on_broker_wait(main: Control) -> void:
	GameState.broker_salt += 1
	GameManager.advance_days(1)
	main.log_msg("柜上换了一手，日子过了一天。")
	main._market_hold = true
	main.load_scene(main.current_scene_id)


static func on_broker_shut(main: Control) -> void:
	main.log_msg("这件今日不在柜上。")
	main.update_status_panel()


static func add_contract_panel(main: Control, port_id: String) -> void:
	var box := VBoxContainer.new()
	box.name = "ContractPanel"
	box.add_theme_constant_override("separation", 4)
	var cst := GameState.contract_status()
	if not cst.is_empty():
		var left: int = int(cst.get("days_left", 0))
		var left_s := "限今日" if left == 0 else ("剩 %d 日" % left if left > 0 else "已逾")
		# 一行：在身委办 + 交货 / 毁约（原先文字一行、钮另起一行）
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var head := Label.new()
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.text = "在身委办：%s ×%d（共 %d）送往 %s，%s。交清尚可得 %d 钱。舱里现有 %d。" % [
			GameManager.get_good_name(str(cst.get("good_id", ""))),
			int(cst.get("remaining", 0)),
			int(cst.get("qty", 0)),
			GameManager.get_port_name(str(cst.get("dest", ""))),
			left_s,
			int(cst.get("pay_left", 0)),
			Fleet.cargo_qty(str(cst.get("good_id", ""))),
		]
		row.add_child(head)
		if str(cst.get("dest", "")) == port_id:
			var deliver := Button.new()
			deliver.text = "交货"
			deliver.disabled = Fleet.cargo_qty(str(cst.get("good_id", ""))) <= 0 or left < 0
			deliver.pressed.connect(main._on_deliver_contract.bind(port_id))
			row.add_child(deliver)
		var drop := Button.new()
		# 钮上写明按下去扣多少（与「请领　N」「投钱　N」同一写法）；数出自 GameState.contract_fine，与实扣同一处
		drop.text = "毁约　扣 %d" % GameState.contract_fine()
		drop.tooltip_text = "毁约即扣 %d 钱%s；误期作废同罚。" % [GameState.contract_fine(), "、名声减 1" if GameState.fame > 0 else ""]
		drop.pressed.connect(main._on_abandon_contract)
		row.add_child(drop)
		box.add_child(row)
	else:
		var offer := GameState.contract_offer(port_id)
		# 只在要写一句话时才建这枚 Label：委办摘要走自己的一行，旧的 head 不进树就成了孤儿节点，退出时报字体 RID 泄漏
		if GameState.contract_port_closed(port_id) or offer.is_empty():
			var head := Label.new()
			head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			head.text = "这个月已经毁约或误期，牙行不再委办。下个月再来。" if GameState.contract_port_closed(port_id) else "本月牙行没有外埠委办。"
			box.add_child(head)
		else:
			var dest := str(offer.get("dest", ""))
			var gid := str(offer.get("good_id", ""))
			var plan_r := Voyage.plan(port_id, dest, Voyage.CourseOrder.RUMB)
			var plan_o := Voyage.plan(port_id, dest, Voyage.CourseOrder.OFFSHORE)
			var plan_c := Voyage.plan(port_id, dest, Voyage.CourseOrder.COAST)
			var rumb: int = int(plan_r.get("days", 0))
			var off: int = int(plan_o.get("days", 0))
			var coast: int = int(plan_c.get("days", 0))
			var deadline: int = int(offer.get("deadline_days", 0))
			var route := "熟路" if Voyage.is_known_route(port_id, dest) else "生路"
			# 720p 下委办细则原先占去半页，把货卡的买卖钮挤出折线（第 2 轮美术 M3 / UX M2）：
			# 收成一行摘要 +「细则」钮；细则（航期、八成、保货、受潮、告警）展开才见，同文也挂在摘要的 tooltip 上。数值与回调不动。
			var summary_row := HBoxContainer.new()
			summary_row.name = "ContractSummary"
			summary_row.add_theme_constant_override("separation", 8)
			box.add_child(summary_row)
			var summary := Label.new()
			summary.name = "ContractLine"
			summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			summary.text = "委办　送 %s×%d 到%s（%s）・酬 %d・限 %d 日" % [
				GameManager.get_good_name(gid), int(offer.get("qty", 0)),
				GameManager.get_port_name(dest), route, int(offer.get("purse", 0)), deadline,
			]
			summary.mouse_filter = Control.MOUSE_FILTER_PASS
			summary_row.add_child(summary)
			var detail := VBoxContainer.new()
			detail.name = "ContractDetail"
			detail.add_theme_constant_override("separation", 2)
			detail.visible = main._contract_detail_open
			var flag := Label.new()
			flag.name = "ContractFlag"
			flag.visible = false
			flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			flag.add_theme_font_size_override("font_size", 16)
			flag.add_theme_color_override("font_color", UiTheme.HONEY)
			summary_row.add_child(flag)
			var more := Button.new()
			more.name = "ContractMore"
			more.text = "收起" if main._contract_detail_open else "细则"
			more.custom_minimum_size = Vector2(76, 32)
			more.pressed.connect(func() -> void:
				main._contract_detail_open = not detail.visible
				detail.visible = main._contract_detail_open
				more.text = "收起" if main._contract_detail_open else "细则")
			summary_row.add_child(more)
			UiTheme.style_chip(more)
			var take_btn := Button.new()
			take_btn.text = "接下委办"
			take_btn.custom_minimum_size = Vector2(120, 32)
			take_btn.pressed.connect(main._on_accept_contract.bind(offer.duplicate(true)))
			summary_row.add_child(take_btn)
			UiTheme.style_chip(take_btn, true)
			box.add_child(detail)
			var note_col := UiTheme.TEXT_DIM
			var warn_col := UiTheme.HONEY
			var lead := Label.new()
			lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lead.text = "酬 %d 钱，其中加价 %d，到港交货不压价。静风针路 %d 日 / 外洋 %d 日 / 傍岸 %d 日，期限 %d 日。" % [
				int(offer.get("purse", 0)), int(offer.get("premium", 0)),
				rumb, off, coast, deadline,
			]
			lead.add_theme_font_size_override("font_size", 16)
			lead.add_theme_color_override("font_color", UiTheme.TEXT)
			detail.add_child(lead)
			var calm_note := Label.new()
			calm_note.text = "遇事约：针路 %d 日 / 外洋 %d 日 / 傍岸 %d 日。期限按静风针路加余量。" % [
				int(plan_r.get("expected_days", 0)), int(plan_o.get("expected_days", 0)), int(plan_c.get("expected_days", 0)),
			]
			if bool(plan_r.get("wind_changes", false)) or bool(plan_o.get("wind_changes", false)) or bool(plan_c.get("wind_changes", false)) or bool(plan_r.get("departs_on_new_wind", false)):
				calm_note.text += " 启航后风向或变，日数按逐日累加。"
			calm_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			calm_note.add_theme_font_size_override("font_size", 16)
			calm_note.add_theme_color_override("font_color", note_col)
			detail.add_child(calm_note)
			var safe_note := Label.new()
			safe_note.text = "八成：针路 %d 日 / 外洋 %d 日 / 傍岸 %d 日。" % [
				int(plan_r.get("safe_days", 0)), int(plan_o.get("safe_days", 0)), int(plan_c.get("safe_days", 0)),
			]
			var rumb_thin := int(plan_r.get("expected_days", 0)) <= deadline and int(plan_r.get("safe_days", 0)) > deadline
			var off_thin := int(plan_o.get("expected_days", 0)) <= deadline and int(plan_o.get("safe_days", 0)) > deadline
			var coast_thin := int(plan_c.get("expected_days", 0)) <= deadline and int(plan_c.get("safe_days", 0)) > deadline
			if rumb_thin or off_thin or coast_thin:
				safe_note.text += " 遇事约赶得上，八成日数逾限，未稳。"
			safe_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			safe_note.add_theme_font_size_override("font_size", 16)
			safe_note.add_theme_color_override("font_color", note_col)
			detail.add_child(safe_note)
			var hold_note := Label.new()
			hold_note.text = "保货：针路 %d / 外洋 %d / 傍岸 %d。" % [
				int(plan_r.get("hold_tenths", 0)), int(plan_o.get("hold_tenths", 0)), int(plan_c.get("hold_tenths", 0)),
			]
			var cargo_bits := ""
			if int(plan_r.get("safe_days", 0)) <= deadline and int(plan_r.get("hold_tenths", 0)) < 8:
				cargo_bits += "针路"
			if int(plan_o.get("safe_days", 0)) <= deadline and int(plan_o.get("hold_tenths", 0)) < 8:
				cargo_bits += ("、" if cargo_bits != "" else "") + "外洋"
			if int(plan_c.get("safe_days", 0)) <= deadline and int(plan_c.get("hold_tenths", 0)) < 8:
				cargo_bits += ("、" if cargo_bits != "" else "") + "傍岸"
			var risks := PackedStringArray()
			if cargo_bits != "":
				hold_note.text += " %s按八成日数赶得上，保货不到八成。不含买路。" % cargo_bits
				hold_note.add_theme_color_override("font_color", warn_col)
				risks.append("保货")
			else:
				hold_note.add_theme_color_override("font_color", note_col)
			hold_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hold_note.add_theme_font_size_override("font_size", 16)
			detail.add_child(hold_note)
			var need_qty := int(offer.get("qty", 0))
			var unit_cost := Economy.buy_price(port_id, gid)
			var held_qty := Fleet.cargo_qty(gid)
			# 与牙行结算同口径：舱位逐船算（一笔货只进一艘船），钱按逐件加价的总价算
			var room := 0
			for si in Fleet.ships.size():
				room += Fleet.max_loadable(gid, si)
			# 只有今日柜上的货买得到（_on_buy 查 broker_hand）；不在柜上只算舱货
			var on_counter: bool = gid in main.broker_hand
			var can_carry: int = held_qty + (main._affordable_qty(port_id, gid, room) if on_counter else 0)
			if can_carry < need_qty:
				var purse_lbl := Label.new()
				purse_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if on_counter:
					purse_lbl.text = "此地首件 %d 钱，逐件加价。现钱与舱货凑得出 %d 件，单须 %d 件。可接；交不齐则拿不满酬，不加名声。" % [
						unit_cost, can_carry, need_qty,
					]
				else:
					purse_lbl.text = "此货今日不在柜上，现钱买不到一件。舱货凑得出 %d 件，单须 %d 件。明日再看，柜上或换上此货。可接；交不齐则拿不满酬，不加名声。" % [
						can_carry, need_qty,
					]
				purse_lbl.add_theme_font_size_override("font_size", 16)
				purse_lbl.add_theme_color_override("font_color", warn_col)
				detail.add_child(purse_lbl)
				risks.append("凑不齐")
			var spoil_rate := Voyage.good_perish_rate(gid)
			if spoil_rate > 0.0 and can_carry > 0:
				var spoil_note := Label.new()
				var sr := Voyage.cargo_hold_tenths(Voyage.spoil_hold_chance(spoil_rate, can_carry, int(plan_r.get("safe_days", 0))))
				var so := Voyage.cargo_hold_tenths(Voyage.spoil_hold_chance(spoil_rate, can_carry, int(plan_o.get("safe_days", 0))))
				var sc := Voyage.cargo_hold_tenths(Voyage.spoil_hold_chance(spoil_rate, can_carry, int(plan_c.get("safe_days", 0))))
				spoil_note.text = "受潮：针路 %d / 外洋 %d / 傍岸 %d。按八成日数计，不含海盗。" % [sr, so, sc]
				if can_carry < need_qty:
					spoil_note.text += " 按眼下凑得出的 %d 件算。" % can_carry
				var spoil_bits := ""
				if int(plan_r.get("safe_days", 0)) <= deadline and sr < 8:
					spoil_bits += "针路"
				if int(plan_o.get("safe_days", 0)) <= deadline and so < 8:
					spoil_bits += ("、" if spoil_bits != "" else "") + "外洋"
				if int(plan_c.get("safe_days", 0)) <= deadline and sc < 8:
					spoil_bits += ("、" if spoil_bits != "" else "") + "傍岸"
				if spoil_bits != "":
					spoil_note.text += " %s按八成日数赶得上，受潮不到八成。" % spoil_bits
					spoil_note.add_theme_color_override("font_color", warn_col)
					risks.append("受潮")
				else:
					spoil_note.add_theme_color_override("font_color", note_col)
				spoil_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				spoil_note.add_theme_font_size_override("font_size", 16)
				detail.add_child(spoil_note)
			if int(plan_c.get("expected_days", 0)) > deadline:
				var warn := Label.new()
				warn.text = "傍岸遇事约 %d 日，超过期限 %d 日。" % [int(plan_c.get("expected_days", 0)), deadline]
				warn.add_theme_font_size_override("font_size", 16)
				warn.add_theme_color_override("font_color", warn_col)
				detail.add_child(warn)
				risks.append("傍岸误期")
			elif coast > deadline:
				var warn_calm := Label.new()
				warn_calm.text = "傍岸静风就要 %d 日，赶不上。" % coast
				warn_calm.add_theme_font_size_override("font_size", 16)
				warn_calm.add_theme_color_override("font_color", warn_col)
				detail.add_child(warn_calm)
				risks.append("傍岸赶不上")
			# 细则收起时摘要行尾挂一句风险提要（藤黄），整段细则也挂在摘要 tooltip 上
			if not risks.is_empty():
				flag.text = "・".join(risks)
				flag.visible = true
			var tip := PackedStringArray()
			for c in detail.get_children():
				if c is Label:
					tip.append((c as Label).text)
			summary.tooltip_text = "\n".join(tip)
	main._attach_quiet(main.choices_container, box)


static func on_accept_contract(main: Control, offer: Dictionary) -> void:
	if GameState.accept_contract(offer):
		var cst := GameState.contract_status()
		main.log_msg("接下委办：%s ×%d，%d 日内送到%s。酬 %d 钱，误期要赔。" % [
			GameManager.get_good_name(str(cst.get("good_id", ""))),
			int(cst.get("qty", 0)),
			int(GameState.contract.get("deadline_days", 0)),
			GameManager.get_port_name(str(cst.get("dest", ""))),
			int(GameState.contract.get("purse", 0)),
		])
	elif not GameState.contract_status().is_empty():
		main.log_msg("牙行摇头：你身上已经有一笔没了结的。")
	else:
		main.log_msg("牙行把单子收了回去。这月的委办对不上。")
	main._market_hold = true; main.load_scene(main.current_scene_id)  # 同页重排，「装至」选的那艘留着（同买卖；lane w54-port）


static func on_deliver_contract(main: Control, port_id: String) -> void:
	var res := GameState.deliver_contract(port_id)
	main.log_msg(str(res.get("msg", "")))
	main._market_hold = true; main.load_scene(main.current_scene_id)  # 同页重排，「装至」选的那艘留着（同买卖；lane w54-port）


static func on_abandon_contract(main: Control) -> void:
	var msg := GameState.abandon_contract()
	if msg != "":
		main.log_msg(msg)
	main._market_hold = true; main.load_scene(main.current_scene_id)  # 同页重排，「装至」选的那艘留着（同买卖；lane w54-port）


static func make_market_row(main: Control, port_id: String, good_id: String) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(200, 208)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.paper_card(card)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 4)
	margin.add_child(body)
	# 货物图槽：名称到舱位五行的右边挂一枚约 96px 的货图（1280×720 下这块空着约 250×130，卡不加高）；
	# 图在 assets/goods/good_<id>.png 才挂，缺图不加节点，五行照旧直接进 body，卡面与原先一样
	var info: VBoxContainer = body
	var good_icon: TextureRect = main._market_good_icon(good_id)
	if good_icon != null:
		var top := HBoxContainer.new()
		top.name = "GoodTop"
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_theme_constant_override("separation", 8)
		body.add_child(top)
		info = VBoxContainer.new()
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_theme_constant_override("separation", 4)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(info)
		top.add_child(good_icon)

	var g := GameManager.get_good_by_id(good_id)
	var buy_p := Economy.buy_price(port_id, good_id)
	var sell_p := Economy.sell_price(port_id, good_id)
	var held := Fleet.cargo_qty(good_id)  # 全队件数：卖出不分船，「装至」只管买进装哪艘（lane w53-3）
	var role := Economy.get_role(port_id, good_id)

	var name_lbl := Label.new()
	name_lbl.text = str(g.get("name", good_id))
	name_lbl.add_theme_font_override("font", UiTheme.font())
	name_lbl.add_theme_font_size_override("font_size", UiTheme.SIZE_CARD)
	name_lbl.add_theme_color_override("font_color", UiTheme.TIDE)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if g.get("contraband", false):
		name_lbl.add_theme_color_override("font_color", UiTheme.CINNABAR)
		name_lbl.tooltip_text = "违禁　国法不许出海，验引护不住"
	info.add_child(name_lbl)

	var hint_lbl := Label.new()
	var hint := Economy.price_hint(port_id, good_id)
	# 行情传闻（云端 bed9；lane w53-3）：行上写别港的传闻，买进之前就看得到哪港卖得起价；原提示与本港那条（实价已在卡上）进悬停
	var rumor := GameState.rumor_elsewhere(port_id, good_id)
	hint_lbl.text = rumor if rumor != "" else (hint if hint != "" else "寻常")
	hint_lbl.tooltip_text = GameState.rumor_tip(port_id, good_id, hint)
	# 港名长（南岛海道北口）又挂了货图时这一行挤不下：截成「…」、全文在悬停里，不把卡撑宽；有悬停这一行才收鼠标（原先一律 IGNORE，悬停从来弹不出）
	hint_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTheme.style_footnote(hint_lbl)
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_PASS if hint_lbl.tooltip_text != "" else Control.MOUSE_FILTER_IGNORE
	if role == "origin":
		hint_lbl.add_theme_color_override("font_color", UiTheme.MOSS)
	elif role == "consumer":
		hint_lbl.add_theme_color_override("font_color", UiTheme.HONEY)
	info.add_child(hint_lbl)

	var price_lbl := Label.new()
	price_lbl.text = "买 %d　卖 %d" % [buy_p, sell_p]
	price_lbl.add_theme_font_override("font", UiTheme.font())
	price_lbl.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
	price_lbl.add_theme_color_override("font_color", UiTheme.TEXT)
	price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main._mount_price_row(info, price_lbl, port_id, good_id)
	# 手续脚注：买价已含市舶抽解，卖价已扣牙人佣金；只点事实，不印费率
	var fee_lbl := Label.new()
	fee_lbl.name = "PriceFee"
	fee_lbl.text = "含抽解・扣佣"
	UiTheme.style_footnote(fee_lbl)
	fee_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(fee_lbl)

	var held_lbl := Label.new()
	held_lbl.text = main._market_held_text(good_id, held)
	UiTheme.style_footnote(held_lbl)
	held_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(held_lbl)

	var buy_row := HBoxContainer.new()
	buy_row.add_theme_constant_override("separation", 6)
	buy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(buy_row)
	for n in [1, 10]:
		var b := Button.new()
		b.text = "买 %d" % n
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 28)
		b.pressed.connect(main._on_buy.bind(port_id, good_id, n, main._market_ship))
		b.tooltip_text = main._market_buy_tip(port_id, good_id, n, main._market_ship)
		buy_row.add_child(b)
		UiTheme.style_chip(b)
	var bmax := Button.new()
	bmax.text = "买满"
	bmax.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bmax.custom_minimum_size = Vector2(0, 28)
	bmax.pressed.connect(main._on_buy_max.bind(port_id, good_id, main._market_ship))
	bmax.tooltip_text = main._market_buy_tip(port_id, good_id, -1, main._market_ship)
	buy_row.add_child(bmax)
	UiTheme.style_chip(bmax, true)

	var sell_row := HBoxContainer.new()
	sell_row.add_theme_constant_override("separation", 6)
	sell_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(sell_row)
	for n2 in [1, 10]:
		var s := Button.new()
		s.text = "卖 %d" % n2
		s.disabled = held - GameState.contract_kept(good_id) < n2  # 在身委办要的那几件不上秤（lane w53-3）
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size = Vector2(0, 28)
		s.pressed.connect(main._on_sell.bind(port_id, good_id, n2, -1))
		s.tooltip_text = main._market_sell_tip(port_id, good_id, n2, held)
		sell_row.add_child(s)
		UiTheme.style_chip(s)
	var sall := Button.new()
	sall.text = "全卖"
	sall.disabled = held - GameState.contract_kept(good_id) <= 0
	sall.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sall.custom_minimum_size = Vector2(0, 28)
	sall.pressed.connect(main._on_sell.bind(port_id, good_id, held, -1))
	sall.tooltip_text = main._market_sell_tip(port_id, good_id, -1, held)
	sell_row.add_child(sall)
	UiTheme.style_chip(sall); main._mount_credit_chip(sell_row, port_id, good_id, held)  # 「赊 10」见文末

	return card


## 船舱条目前的货图：写进正文的 [img]，不进职事头像记号。
## 记号会把 status_label.text 清空再 add_image，船舱探针读的是 .text，品名就丢了。
## [img] 跟正文一起赋值；无职事时整页仍是 .text，有职事时 append_text 一样能画出图。
## 缺图不加标签，品名与「×数量」仍紧挨着，和没图时同一句。标签写在 nobreak 外面。
static func with_good_icon(main: Control, gid: String, label: String) -> String:
	var path: String = main.GOOD_ICON_PATH % gid
	if not FileAccess.file_exists(path):
		return label
	var px := int(main.ROSTER_HEAD)
	return "[img=%dx%d]%s[/img] %s" % [px, px, path, label]


static func good_icon_tex(main: Control, good_id: String) -> Texture2D:
	var cached: Texture2D = main._good_icon_cache.get(good_id)
	if cached != null:
		return cached
	var path: String = main.GOOD_ICON_PATH % good_id
	if not FileAccess.file_exists(path):
		return null
	var tex := GameManager.load_texture(path)
	if tex == null:
		return null
	var img := tex.get_image()
	if img != null and not img.is_compressed() and maxi(img.get_width(), img.get_height()) > main.GOOD_ICON_SRC:
		img.fix_alpha_edges()  # 抠底后透明像素还带着品红 / 绿底色，缩图会把它混进描边
		var k := float(main.GOOD_ICON_SRC) / float(maxi(img.get_width(), img.get_height()))
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		tex = ImageTexture.create_from_image(img)
	main._good_icon_cache[good_id] = tex
	return tex


static func market_good_icon(main: Control, good_id: String) -> TextureRect:
	var tex: Texture2D = main._good_icon_tex(good_id)
	if tex == null:
		return null
	var icon := TextureRect.new()
	icon.name = "GoodIcon"
	icon.texture = tex
	icon.custom_minimum_size = Vector2(main.GOOD_ICON_SIZE, main.GOOD_ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## 现银按逐件加价最多买得起几件（不超过 cap）。与 estimate_buy_cost 同一条逐件序列，一趟走完（Economy.affordable_qty）；
## 买满 / 买十钱不够时都经这里减件，不再逐件往下减、每减一件重推一遍总价（lane w53-3：大舱轻货一按卡几十秒）。
static func affordable_qty(main: Control, port_id: String, good_id: String, cap: int) -> int:
	return Economy.affordable_qty(port_id, good_id, GameState.money, cap)


## 牙行买钮悬停：与 _on_buy / _on_buy_max 同一口径（舱位按本船，钱不够按逐件总价减件）。amount < 0 为买满。
static func market_buy_tip(main: Control, port_id: String, good_id: String, amount: int, ship_index: int) -> String:
	var room := Fleet.max_loadable(good_id, ship_index)
	if room <= 0:
		return "舱满，这艘船装不下。"
	var want := room if amount < 0 else mini(amount, room)
	var n: int = main._affordable_qty(port_id, good_id, want)
	if n <= 0:
		return "现钱不够一件。"
	var cost := Economy.estimate_buy_cost(port_id, good_id, n)
	if n == 1:
		return "付 %d 钱。" % cost
	var head := ""
	if amount < 0:
		head = "买满 %d 件" % n
	elif n < amount and n == room:
		head = "舱只容 %d 件" % n
	elif n < amount:
		head = "现钱只够 %d 件" % n
	else:
		head = "%d 件" % n
	return "%s，共付 %d 钱，均价 %d。逐件加价，首件 %d。" % [
		head, cost, int(round(float(cost) / float(n))), Economy.buy_price(port_id, good_id),
	]


## 牙行卖钮悬停：与 _on_sell 同一口径（逐件压价的实得；在身委办要的那几件不卖，见 GameState.contract_kept）。amount < 0 为全卖。
static func market_sell_tip(main: Control, port_id: String, good_id: String, amount: int, held: int) -> String:
	var n := held - GameState.contract_kept(good_id) if amount < 0 else mini(amount, held - GameState.contract_kept(good_id))
	if n <= 0 or (amount > 0 and n < amount):
		return main._market_sell_short(good_id, amount, held, n)  # 按不下的钮写为什么（原先不足 10 件的「卖 10」也写「5 件共得…」）
	var revenue := Economy.estimate_sell_revenue(port_id, good_id, n)
	if n == 1:
		return "得 %d 钱。" % revenue + main._market_kept_note(good_id, "\n")
	return "%d 件共得 %d 钱，均价 %d。逐件压价，首件 %d。" % [
		n, revenue, int(round(float(revenue) / float(n))), Economy.sell_price(port_id, good_id),
	] + main._market_kept_note(good_id, "\n")


static func on_buy(main: Control, port_id: String, good_id: String, amount: int, ship_index: int) -> void:
	if good_id not in main.broker_hand:
		main.log_msg("这件今日不在柜上。")
		return
	if amount <= 0:
		return
	var loadable := Fleet.max_loadable(good_id, ship_index)
	if loadable <= 0:
		main.log_msg("【舱满】这艘船塞不下了。换一艘船，或先卖掉些货。")
		return
	var actual := mini(amount, loadable)
	var cost := Economy.estimate_buy_cost(port_id, good_id, actual)
	if GameState.money < cost:
		# 按现有钱数尽量买
		var affordable: int = main._affordable_qty(port_id, good_id, actual)
		if affordable <= 0:
			main.log_msg("【钱不够】牙人翻了翻眼皮，货单收回。")
			return
		actual = affordable
		cost = Economy.estimate_buy_cost(port_id, good_id, actual)

	if not GameState.spend_money(cost):
		return
	Fleet.add_cargo(good_id, actual, float(cost) / float(actual), ship_index)
	Economy.apply_buy_impact(port_id, good_id, actual); main._offer_season_note(good_id); main._SFX.play(main, &"trade_buy")  # 节令旁注挂在成交后（lane tut2；同一行，不挪 main_splits 行号）

	var note := ""
	if actual < amount:
		note = "只购得 %d。" % actual
	main.log_msg("过秤买入 %s ×%d，付 %d 钱，抽解在内。%s" % [GameManager.get_good_name(good_id), actual, cost, note])
	main._market_hold = true
	main.load_scene(main.current_scene_id)


static func on_buy_max(main: Control, port_id: String, good_id: String, ship_index: int) -> void:
	var by_hold := Fleet.max_loadable(good_id, ship_index)
	if by_hold <= 0:
		main.log_msg("【舱满】这艘船塞不下了。换一艘船，或先卖掉些货。")
		return
	var n: int = main._affordable_qty(port_id, good_id, by_hold)
	if n <= 0:
		main.log_msg("【钱不够】连一件也买不起。")
		return
	main._on_buy(port_id, good_id, n, ship_index)


static func on_sell(main: Control, port_id: String, good_id: String, amount: int, ship_index: int) -> void:
	if good_id not in main.broker_hand:
		main.log_msg("这件今日不在柜上。")
		return
	var held := Fleet.cargo_qty(good_id, ship_index)
	var actual := mini(amount, mini(held, Fleet.cargo_qty(good_id) - GameState.contract_kept(good_id)))  # 在身委办要的那几件不上秤（lane w53-3）
	if actual <= 0:
		return
	var revenue := Economy.estimate_sell_revenue(port_id, good_id, actual)
	var cost_basis := Fleet.cargo_cost_of(good_id, actual) if ship_index < 0 else Fleet.cargo_cost(good_id, ship_index) * actual

	if not Fleet.remove_cargo(good_id, actual, ship_index):
		return
	GameState.add_money(revenue)
	Economy.apply_sell_impact(port_id, good_id, actual); main._offer_season_note(good_id); main._SFX.play(main, &"trade_sell")  # 节令旁注挂在成交后（lane tut2；同一行，不挪 main_splits 行号）

	var profit := revenue - int(round(cost_basis))
	var profit_str := "赚 %d" % profit if profit >= 0 else "亏 %d" % (-profit)
	main.log_msg("过秤卖出 %s ×%d，得 %d 钱，佣已扣，%s。%s" % [GameManager.get_good_name(good_id), actual, revenue, profit_str, main._market_kept_note(good_id, "") if actual < amount else ""])
	main._market_hold = true
	main.load_scene(main.current_scene_id)


static func select_market_ship(main: Control, idx: int) -> void:
	if idx == main._market_ship:
		return
	main._market_ship = idx
	main._market_hold = true
	main.load_scene(main.current_scene_id)


## 牙行货卡「舱 N」：在身委办要的就是这货时，括注委办还欠几件——「舱 40（委办 16）」（lane w53-3）。
## 卖钮只卖这几件以外的（GameState.contract_kept）：原先卡上只写「舱 40」，交货地按「全卖」连委办货一起卖掉，交货钮随即发灰。
static func market_held_text(main: Control, good_id: String, held: int) -> String:
	var cst := GameState.contract_status()
	if cst.is_empty() or str(cst.get("good_id", "")) != good_id:
		return "舱 %d" % held
	return "舱 %d（委办 %d）" % [held, int(cst.get("remaining", 0))]


## 卖钮按不下时的悬停：舱里没有 / 不足 / 委办要的那几件不上秤。amount < 0 为全卖，n 是可卖件数（_market_sell_tip 算好传来）。
static func market_sell_short(main: Control, good_id: String, amount: int, held: int, n: int) -> String:
	var kept := GameState.contract_kept(good_id)
	if held <= 0:
		return "舱里没有这件。"
	if kept <= 0:
		return "舱里不足 %d 件。" % amount
	if n <= 0:
		return "舱里这 %d 件都要交委办，不上秤。要卖先毁约。" % held
	return "可卖的只有 %d 件，委办要的 %d 件不上秤。" % [n, kept]


## 委办要的几件留在舱里没卖：卖钮悬停（head 为换行）与全卖后的记事（head 为空）补这一句；没有就是空串。
static func market_kept_note(main: Control, good_id: String, head: String) -> String:
	var kept := GameState.contract_kept(good_id)
	return "" if kept <= 0 else head + "委办要的 %d 件留在舱里，不上秤。" % kept


## 牙行货卡的价格行（_make_market_row 调，lane w53-p5-econ 战时物价）：战况抬了 / 压了这货的价，价格右边挂一枚短注
## 「已降元・贵二成」，悬停写哪港什么战况、哪类货比平年贵贱几成；平时与开关 war_prices 关时不挂，价格行照原样直接进卡的五行列。
## 短注挤不下截成「…」，不把卡撑宽。放在 Main 末尾：前面多一行，tools/main_splits.txt 记的转发快照行号就对不上。
static func mount_price_row(main: Control, info: VBoxContainer, price_lbl: Label, port_id: String, good_id: String) -> void:
	var war_note := Economy.war_price_note(port_id, good_id)
	if war_note == "":
		info.add_child(price_lbl)
		return
	var price_row := HBoxContainer.new()
	price_row.name = "PriceRow"
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_row.add_theme_constant_override("separation", 8)
	info.add_child(price_row)
	price_row.add_child(price_lbl)
	main._COMBAT_NOTES.offer(main, "war_prices")  # lane w54-polish：牙行头一回挂战时短注，出一张「战时物价」旁注
	var war_lbl := Label.new()
	war_lbl.name = "WarPrice"
	war_lbl.text = war_note
	war_lbl.tooltip_text = Economy.war_price_tip(port_id, good_id)
	UiTheme.style_footnote(war_lbl)
	war_lbl.add_theme_color_override("font_color", UiTheme.CINNABAR if Economy.war_price_factor(port_id, good_id) > 1.0 else UiTheme.MOSS)
	war_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	war_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	war_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	war_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	price_row.add_child(war_lbl)


static func broker_today(main: Control, port_id: String, fresh: PackedStringArray) -> PackedStringArray:
	var key := "%s|%d|%d" % [port_id, Calendar.absolute_day(), GameState.broker_salt]
	if key == main._broker_hand_key and is_same(main._broker_hand_fleet, Fleet.ships):
		return main._broker_hand_kept.duplicate()
	main._broker_hand_key = key
	main._broker_hand_kept = fresh.duplicate()
	main._broker_hand_fleet = Fleet.ships
	return fresh


## lane tut2：头一回在牙行买卖一样随节令涨落的货（SEASONAL_MUL 本月不为 1），出一张「节令行情」旁注。
## 挂在成交之后而不在柜面排货时：进牙行那一刻让给新手小笺「牙行」，老档进门也不平白多排一张。
static func offer_season_note(main: Control, good_id: String) -> void:
	if not is_equal_approx(Economy.seasonal_mul(good_id), 1.0):
		main._COMBAT_NOTES.offer(main, "seasonal_price")


## 牙人赊销（lane sim4）：货卡卖钮一行末尾「赊 10」。放在 Main 末尾，不挪 main_splits 记的转发快照行号。
static func mount_credit_chip(main: Control, sell_row: HBoxContainer, port_id: String, good_id: String, held: int) -> void:
	var n := mini(10, held - GameState.contract_kept(good_id))
	var c := Button.new()
	c.text = "赊 %d" % maxi(n, 0) if n > 0 and n < 10 else "赊 10"
	c.disabled = n <= 0
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size = Vector2(0, 28)
	c.pressed.connect(main._on_credit_sell.bind(port_id, good_id, n))
	if n > 0:
		var unit := Economy.credit_sale_price(port_id, good_id, n)
		var risk := int(round(GameState.broker_credit_default_chance(port_id) * 100.0))
		c.tooltip_text = "交与牙人赊卖，言明每件 %d 钱，%s个月后结。\n牙行倒账则货钱两空，眼下约百中%s。" % [
			unit, GameManager.cn_num(Economy.CREDIT_TERM_MONTHS, true), GameManager.cn_num(maxi(risk, 1)),
		]
	sell_row.add_child(c)
	UiTheme.style_chip(c)


static func on_credit_sell(main: Control, port_id: String, good_id: String, amount: int) -> void:
	if good_id not in main.broker_hand:
		main.log_msg("这件今日不在柜上。")
		return
	var n := mini(amount, Fleet.cargo_qty(good_id) - GameState.contract_kept(good_id))
	if n <= 0:
		return
	var res: Dictionary = GameState.sell_on_credit(port_id, good_id, n)
	main.log_msg(str(res.get("msg", "")))
	if bool(res.get("ok", false)):
		main._offer_season_note(good_id)
	main._market_hold = true
	main.load_scene(main.current_scene_id)


## 牙行开着、柜上三样排好（上了门闸、无牙行的页走不到这里）：出「牙行」；离了这一页还没轮到的撤下
static func tutorial_market(main: Control) -> void:
	var page: String = main.current_scene_id
	main._TUTORIAL.offer(main, "market", func() -> bool: return main.current_scene_id == page and main.investigation_mode.visible)
