extends RefCounted
## 市舶司页（MaritimeOfficePage）：货引 / 抽解 / 违禁 / 蒲家留意一张工席与请领回调、未呈报发现逐件「呈报」工席与呈报回调、
## 职衔（抽解每百 / 赊贷上限 / 下一档）与修埠工席和投钱回调、蒲家留意档位短句。Lane main8 从 Main.gd 原样搬出（第八刀，_setup_yamen … _attention_desc）。
## Main 留同名同签名的一行转发（_setup_yamen / _on_apply_permit / _setup_reporting / _on_report_discovery / _setup_title_and_invest /
## _on_invest_port / _attention_desc），调用点、信号目标都不动：_setup_dynamic_scene 仍调 Main._setup_yamen；「请领」「呈报」「投钱」仍
## connect 到 Main 的同名方法；qa_discovery_probe 仍直调 Main._on_report_discovery。
## 留在 Main 的：泉州对峙征船名册 _setup_quanzhou_standoff、_duty_per_hundred（smoke 直调）、_add_npc_button、工席小件、离开钮，经 main 取；这里不存状态。
## 门禁 check_symbols 经 MAIN_SPLITS 把这里的函数体拼回 Main 再做源码断言（main. 前缀去掉即搬走前的原文）。

const BRIBE_DUTY_K := 1.0
const LAUNDER_COST := 50
const LAUNDER_RELIEF := 15


static func setup_yamen(main: Control, port_id: String) -> void:
	main.scene_title.text = "%s・市舶司" % GameManager.get_port_name(port_id)
	main.body_text.text = "案上压着未批的货单。验引、呈报、修埠都在这里。"
	main._begin_benches()

	if port_id == "quanzhou": main._add_npc_button("customs_official", "市舶司小吏")  # 他是泉州市舶司的人（title 泉州市舶司小吏）：别港不见（待拍板 24）
	var owed := GameState.permit_topup(port_id)  # 货引在手、请领之后又装了货：出港要补的抽解（depart_inspection 照收，lane w54-econ）；占原空行，下面行号不挪
	var permit: VBoxContainer = main._slip_body()
	var duty := GameState.customs_duty()
	var contraband := GameState.contraband_units()
	if GameState.has_customs_permit:
		main._slip_title(permit, "货引", "已在手")
		main._slip_note(permit, "本次出港可合法验放。" if owed <= 0 else "请领之后舱里又添了货，出港时补抽解 %d。" % owed, UiTheme.MOSS if owed <= 0 else UiTheme.HONEY)
	else:
		main._slip_title(permit, "货引", "按舱货抽解")
		main._slip_chip(main._slip_row(permit), "请领　%d" % duty, main._on_apply_permit, true)
	if contraband > 0:
		main._slip_note(permit, "舱底尚有违禁 %d 件。报不进明账，验引也遮不住。" % contraband, UiTheme.CINNABAR)
	main._slip_note(permit, "蒲家留意 %d　%s" % [GameState.pu_attention, main._attention_desc()])
	if Economy.pu_discount_note(port_id) != "":  # 站了蒲家、泉州被围或封港：八折暂停（lane oc-pusiege）
		main._slip_note(permit, Economy.pu_discount_note(port_id), UiTheme.HONEY)

	var departure: VBoxContainer = main._slip_body()
	var bribe := maxi(50, int(round(duty * BRIBE_DUTY_K))) + maxi(0, contraband) * 40
	if GameState.has_method("bribe_cost"):
		var bv = GameState.call("bribe_cost")
		if (bv is int or bv is float) and not is_nan(float(bv)) and not is_inf(float(bv)):
			bribe = maxi(0, int(round(float(bv))))
	var att := maxi(0, int(GameState.pu_attention))
	var c := maxi(0, contraband)
	var inspect_port := port_id.strip_edges()
	if inspect_port == "":
		inspect_port = str(GameState.last_port)
	var ix := 1.0
	if Economy.has_method("inspection_factor"):
		var iv = Economy.call("inspection_factor", inspect_port)
		if (iv is int or iv is float) and not is_nan(float(iv)) and not is_inf(float(iv)):
			ix = maxf(0.0, float(iv))
	var over := float(att) * ix > 50.0
	var rise := 20 + c * 2
	main._slip_title(departure, "出港账", "无引对照")
	main._slip_note(departure, "无引塞钱 %d　查验后留意 +%d" % [bribe, rise], UiTheme.HONEY)
	if over:
		main._slip_note(departure, "留意 %d × 缉私 %.1f，已过五十。" % [att, ix], UiTheme.CINNABAR)
		var money := maxi(0, int(GameState.money))
		var fine := mini(mini(500, maxi(50, int(money * 0.4))), money)
		main._slip_note(departure, "无引出港：全舱充公，罚钱 %d；过线时塞钱不收。" % fine, UiTheme.CINNABAR)
	else:
		main._slip_note(departure, "留意 %d × 缉私 %.1f，未过五十。" % [att, ix], UiTheme.TEXT_DIM)
		main._slip_note(departure, "查验时塞钱 %d，拿不出便不放行。" % bribe, UiTheme.TEXT_DIM)
	if c <= 0:
		main._slip_note(departure, "无违禁：请引 %d，不贵过塞钱 %d，且免查扣。" % [maxi(0, duty), bribe], UiTheme.MOSS)
	else:
		main._slip_note(departure, "违禁 %d 件：货引只护正货，舱底查出照扣；无引更有全舱之险。" % c, UiTheme.CINNABAR)
		main._slip_note(departure, "请引 %d；违禁另算，请引不抵舱底。" % maxi(0, duty), UiTheme.TEXT_DIM)
	var departure_row: HFlowContainer = main._slip_row(departure)
	if att > 0 and int(GameState.money) >= LAUNDER_COST:
		var launder_cb := func() -> void:
			main._on_npc_bribe("市舶司小吏")
			main.load_scene(main.current_scene_id)
		var launder: Button = main._slip_chip(departure_row, "疏通　%d" % LAUNDER_COST, launder_cb, true)
		launder.tooltip_text = "花钱疏通：付 %d，蒲家留意减 %d。" % [LAUNDER_COST, LAUNDER_RELIEF]
	else:
		var launder_stamp: Button = main._slip_stamp(departure_row, "疏通　%d" % LAUNDER_COST)
		launder_stamp.tooltip_text = "付 %d，蒲家留意减 %d；留意已空或现钱不足。" % [LAUNDER_COST, LAUNDER_RELIEF]
	var bribe_stamp: Button = main._slip_stamp(departure_row, "塞钱　%d" % bribe)
	if over:
		bribe_stamp.tooltip_text = "留意乘缉私已过五十，出港直接查扣，此数不收。"
	else:
		bribe_stamp.tooltip_text = "无引出港查验时小吏索要此数；请领货引则按舱抽解。"

	var fleet_slip: VBoxContainer = main._slip_body()
	var used := int(Fleet.used_capacity())
	var cap := int(Fleet.total_capacity())
	var free_cap := maxi(0, cap - used)
	var crew := maxi(0, int(Fleet.total_crew()))
	var per_day := maxi(0, int(Fleet.daily_supply_use()))
	var days := maxi(0, int(Fleet.supply_days()))
	var water := maxi(0, int(Fleet.water))
	var food := maxi(0, int(Fleet.food))
	var need := per_day * 7
	main._slip_title(fleet_slip, "船队", "载重水粮")
	main._slip_note(fleet_slip, "舱位 %d / %d 料　空 %d 料" % [used, cap, free_cap], UiTheme.TEXT_DIM)
	main._slip_note(fleet_slip, "水手 %d　日耗水粮各 %d" % [crew, per_day], UiTheme.TEXT_DIM)
	main._slip_note(fleet_slip, "今水 %d　粮 %d　足 %d 日" % [water, food, days], UiTheme.TEXT_DIM)
	var week_ok := water >= need and food >= need
	main._slip_note(fleet_slip, "七日需水 %d　粮 %d　%s" % [need, need, "已足" if week_ok else "未足"], UiTheme.MOSS if week_ok else UiTheme.HONEY)
	main._slip_note(fleet_slip, "七日水粮只计自家水手；族船与搭客各自带粮。", UiTheme.TEXT_DIM)

	main._setup_reporting()
	# 本地 main：泉州对峙期（1276-77）征船名册三选一，非对峙期内部自行返回
	main._setup_quanzhou_standoff(port_id)
	main._setup_title_and_invest(port_id)

	main._end_benches()
	main._add_leave_button(port_id)
	main.choices_label.visible = false


static func on_apply_permit(main: Control) -> void:
	var res: Dictionary = GameState.apply_for_permit()
	main.log_msg(str(res.get("msg", "")))
	main.load_scene(main.current_scene_id)


## 上报发现：航中或寺观记下的东西要回市舶司呈报才换得赏格与名声
static func setup_reporting(main: Control) -> void:
	for did in GameState.unreported_discoveries():
		var d := GameManager.get_discovery_by_id(did)
		if d.is_empty():
			continue
		var value: int = int(d.get("value", 50))
		var slip: VBoxContainer = main._slip_body()
		main._slip_title(slip, str(d.get("name", did)), "赏钱 %d　名声 %d" % [value, maxi(1, value / 10)])
		var chip: Button = main._slip_chip(main._slip_row(slip), "呈报", main._on_report_discovery.bind(str(did)), true)
		var tip_parts: Array = []
		var tip_loc := str(d.get("location", "")).strip_edges()
		var tip_hook := str(d.get("historical_hook", "")).strip_edges()
		if tip_loc != "":
			tip_parts.append(tip_loc)
		if tip_hook != "":
			tip_parts.append(tip_hook)
		tip_parts.append("呈报入案，赏钱名声同领。")
		chip.tooltip_text = "\n".join(PackedStringArray(tip_parts))

	var codex: VBoxContainer = main._slip_body()
	main._slip_title(codex, "宝物图鉴", "藏 %d / 共 %d" % [GameState.treasure_collected_count(), GameManager.treasures_total()])
	main._slip_note(codex, "唐物铺收单件；名声宝物可献入市舶司，每件一次。")
	for raw in GameState.treasure_leads:
		var lead_id := str(raw)
		if GameState.has_treasure(lead_id):
			continue
		var lead := GameManager.get_treasure_by_id(lead_id)
		var lead_src := GameManager.treasure_rumor_source(lead_id)
		if lead.is_empty() or lead_src.is_empty():
			continue
		main._slip_note(codex, "线索：%s" % str(lead_src.get("hint", "")))

	for tid in GameState.treasures_owned:
		var t := GameManager.get_treasure_by_id(str(tid))
		var eff: Dictionary = t.get("effect", {})
		if t.is_empty() or str(eff.get("kind", "")) != "fame" or not GameState.treasure_ready(str(tid)):
			continue
		var amount: int = maxi(1, int(eff.get("amount", 0)))
		var body: VBoxContainer = main._slip_body()
		main._slip_title(body, str(t.get("name", tid)), "献纳　名声 %d" % amount)
		main._slip_note(body, "献入市舶司，名声加 %d，只此一次。" % amount)
		main._slip_chip(main._slip_row(body), "献纳", main._on_donate_treasure.bind(str(tid)), true)


static func on_report_discovery(main: Control, did: String) -> void:
	var res: Dictionary = GameState.report_discovery(did)
	if not res.is_empty():
		var extra := ""
		if res.get("promoted", false):
			extra = "案册改题「%s」。" % str(res.get("title", {}).get("name", ""))
		var treasure := str(res.get("treasure", ""))
		if treasure != "":
			extra += "又得「%s」。" % treasure
		main.log_msg("【呈报】「%s」入案。赏钱 %d，名声加 %d。%s" % [
			res["name"], res["gold"], res["fame"], extra,
		])
	main.load_scene(main.current_scene_id)


static func setup_title_and_invest(main: Control, port_id: String) -> void:
	var rank: Dictionary = GameState.title_rank()
	var nxt: Dictionary = GameState.next_title()
	var rank_slip: VBoxContainer = main._slip_body()
	main._slip_title(rank_slip, "职衔", str(rank.get("name", "")))
	var duty_line := "抽解每百 %d　赊贷上限 %d" % [
		main._duty_per_hundred(float(rank.get("duty_factor", 1.0))),
		GameState.DEBT_CEILING + GameState.title_loan_bonus(),
	]
	if nxt.is_empty():
		main._slip_note(rank_slip, duty_line + "。")
	else:
		var need: int = maxi(0, int(nxt.get("min_fame", 0)) - GameState.fame)
		main._slip_note(rank_slip, "再记 %d 名声可题「%s」。%s。" % [
			need, str(nxt.get("name", "")), duty_line,
		])

	var lv: int = Economy.investment_level(port_id)
	var cost: int = Economy.invest_cost(port_id)
	var inv: VBoxContainer = main._slip_body()
	var inv_aside := "尚未修埠"
	if lv > 0:
		inv_aside = "已修至 %d 等" % lv
	main._slip_title(inv, "修埠", inv_aside)
	if cost <= 0:
		main._slip_note(inv, "本港埠头已修至 %d 等。土产出得贱，缺货也走得快，市面更宽。" % lv)
	elif lv <= 0:
		main._slip_note(inv, "修埠则埠头加深。土产出港便宜，缺货进港好卖。")
	else:
		main._slip_note(inv, "再修一等。埠头加深，土产贱了，缺货好卖，市面自然宽。")
	if cost > 0:
		var chip: Button = main._slip_chip(main._slip_row(inv), "投钱　%d" % cost, main._on_invest_port.bind(port_id), true)
		chip.tooltip_text = "向本港投钱修埠"


static func on_invest_port(main: Control, port_id: String) -> void:
	var res: Dictionary = Economy.invest(port_id)
	main.log_msg(str(res.get("msg", "")))
	main.load_scene(main.current_scene_id)


static func attention_desc() -> String:
	var a := GameState.pu_attention
	if a >= 70:
		return "暗桩已盯死，出港必查"
	elif a >= 50:
		return "起了疑心"
	elif a >= 25:
		return "偶有闲话传出"
	return "尚无人留意"

