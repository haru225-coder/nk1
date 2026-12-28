extends RefCounted
## 城镇鸟瞰坊市 M3 运行时编排与筹码结算助手。
## 集中承接双轨开关、元数据汇总、调度上下文、轮开专市、酒馆置酒打听与 NPC 深谈/赠礼。

const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const DistrictsBook := preload("res://scripts/core/Districts.gd")

const DEFAULT_SETTING_KEY := "nk1/town_map_default"
const TAVERN_TOAST_COST := 20
const NPC_GIFT_COST := 30

const GENERIC_FACILITY_META := {
	"city_shipyard": {"title": "船屋", "subtitle": "修舱・上水・雇手"},
	"city_guild": {"title": "行会", "subtitle": "议价・立籍"},
	"city_tavern": {"title": "酒馆", "subtitle": "闻讯・募人"},
	"city_market": {"title": "牙行", "subtitle": "过秤・买卖"},
	"city_inn": {"title": "旅店", "subtitle": "歇息・候风"},
	"city_exam": {"title": "贡院", "subtitle": "誊录・观礼"},
	"city_residence": {"title": "住处", "subtitle": "账本・歇息"},
	"city_temple": {"title": "寺观", "subtitle": "勘见・拓碑"},
	"city_yamen": {"title": "市舶司", "subtitle": "验引・抽解"},
}

const SPECIAL_REWARDS := {
	"kaiyuan_temple": {
		"title": "开元寺庙市",
		"favour": 1,
		"money": 40,
		"msg": "【开元寺庙市】随香客逛过双塔旧书画摊，顺手结了善缘：泉州人情 +1，得 40 钱。",
	},
	"shunji_shrine": {
		"title": "顺济宫庙市",
		"favour": 1,
		"morale": 4,
		"msg": "【顺济宫庙市】赴天后宫庙市添香求顺风，水手心气渐稳：泉州人情 +1，船队士气 +4。",
	},
	"fanfang_quarter": {
		"title": "蕃坊香药集",
		"credit": 1,
		"money": 60,
		"msg": "【蕃坊香药集】趁香药集与大食牙人互通货信，撮成一笔零货：海商信用 +1，得 60 钱。",
	},
	"cizao_kiln": {
		"title": "磁灶窑开窑日",
		"network": 1,
		"money": 50,
		"msg": "【磁灶窑开窑日】开窑头炉拣得几件完好青绿釉小盏转手得利：人脉 +1，得 50 钱。",
	},
	"luoyang_jiuri": {
		"title": "九日山祈风仪",
		"fame": 1,
		"morale": 6,
		"msg": "【九日山祈风仪】随市舶官绅登九日山观祈风石刻、同祭海神：名声 +1，船队士气 +6。",
	},
	"meizhou_ferry": {
		"title": "湄洲天后祭",
		"favour": 1,
		"morale": 6,
		"msg": "【湄洲天后祭】随渔舟赴湄洲添香礼拜海神，合船水手心气大振：兴化人情 +1，船队士气 +6。",
	},
	"chenghuang_temple": {
		"title": "城隍庙会",
		"favour": 1,
		"money": 40,
		"msg": "【城隍庙会】趁初十五庙会随乡里摊集周旋，结交几位行商：兴化人情 +1，得 40 钱。",
	},
	"guanghua_temple": {
		"title": "广化法会",
		"fame": 1,
		"favour": 1,
		"msg": "【广化法会】赴南山广化寺随喜法会、抄得碑跋数行：名声 +1，兴化人情 +1。",
	},
	"mulan_dam": {
		"title": "木兰陂水祀",
		"fame": 1,
		"morale": 4,
		"msg": "【木兰陂水祀】观兴化父老春祭木兰陂石堰，叹服前人水利之功：名声 +1，船队士气 +4。",
	},
	"lychee_grove": {
		"title": "荔枝红熟市",
		"money": 55,
		"credit": 1,
		"msg": "【荔枝红熟市】荔枝林下帮果农捎货分销，颇得赞誉：海商信用 +1，得 55 钱。",
	},
	"nanhai_temple": {
		"title": "南海波罗诞",
		"fame": 1,
		"morale": 6,
		"msg": "【南海波罗诞】随蕃汉船主同祭南海神庙，海风祈愿众心归一：名声 +1，船队士气 +6。",
	},
	"xiangyao_market": {
		"title": "素馨花香市",
		"money": 50,
		"favour": 1,
		"msg": "【素馨花香市】晨间在香药市替花农撮成几笔香膏散单：广州人情 +1，得 50 钱。",
	},
	"gz_fanfang": {
		"title": "蕃坊互市",
		"credit": 1,
		"money": 65,
		"msg": "【蕃坊互市】乘西南风旺季与蕃商牙人结账互通货信：海商信用 +1，得 65 钱。",
	},
	"liurong_pagoda": {
		"title": "花塔庙市",
		"favour": 1,
		"network": 1,
		"msg": "【花塔庙市】在净慧寺花塔下与文人墨客论旧闻、换消息：广州人情 +1，人脉 +1。",
	},
	"gz_shipyard_zone": {
		"title": "船坞上水日",
		"morale": 5,
		"network": 1,
		"msg": "【船坞上水日】观广船坞新舟下水鸣锣，结识老木工数位：船队士气 +5，人脉 +1。",
	},
	"jiangxin_isle": {
		"title": "江心屿佛会",
		"favour": 1,
		"fame": 1,
		"msg": "【江心屿佛会】乘篷船登瓯江心双塔佛会，施香结善缘：温州人情 +1，名声 +1。",
	},
	"huagai_hill": {
		"title": "华盖山茶会",
		"network": 1,
		"morale": 4,
		"msg": "【华盖山茶会】登华盖山亭品蒙泉新茶，俯览永嘉全城：人脉 +1，船队士气 +4。",
	},
	"wz_lacquer_shop": {
		"title": "永嘉漆器市",
		"credit": 1,
		"money": 60,
		"msg": "【永嘉漆器市】逢漆器新货出架替客商鉴成色，颇受称道：海商信用 +1，得 60 钱。",
	},
	"yongjia_academy": {
		"title": "永嘉讲学日",
		"fame": 1,
		"network": 1,
		"msg": "【永嘉讲学日】赴永嘉书院听事功之学，结交几位举子：名声 +1，人脉 +1。",
	},
	"wz_citrus_grove": {
		"title": "温柑开摘市",
		"money": 50,
		"morale": 4,
		"msg": "【温柑开摘市】采几筐新熟瓯柑分与船众，余货顺手卖给牙人：船队士气 +4，得 50 钱。",
	},
	"hakozaki_shrine": {
		"title": "箱崎放生会",
		"fame": 1,
		"morale": 6,
		"msg": "【箱崎放生会】松原白沙间随倭商汉客同赴放生祈航：名声 +1，船队士气 +6。",
	},
	"hk_hama_ichi": {
		"title": "博多晨潮市",
		"money": 55,
		"credit": 1,
		"msg": "【博多晨潮市】海雾未散即替唐房铺户收齐鱼干米包：海商信用 +1，得 55 钱。",
	},
	"joten_temple": {
		"title": "承天禅茶会",
		"favour": 1,
		"network": 1,
		"msg": "【承天禅茶会】在承天寺随留宋禅僧吃宋茶论海路旧闻：博多人情 +1，人脉 +1。",
	},
	"kushida_shrine": {
		"title": "栉田神舆祭",
		"favour": 1,
		"morale": 5,
		"msg": "【栉田神舆祭】随町众观朱漆神舆巡街，船众兴致高涨：博多人情 +1，船队士气 +5。",
	},
	"hk_kaji_smithy": {
		"title": "名刀开炉日",
		"credit": 1,
		"network": 1,
		"msg": "【名刀开炉日】观筑前锻工淬火开刃，与管事定下铁料往来：海商信用 +1，人脉 +1。",
	},
}


static func is_default_enabled() -> bool:
	return bool(ProjectSettings.get_setting(DEFAULT_SETTING_KEY, false))


static func has_town_map(port_id: String) -> bool:
	if port_id.strip_edges().is_empty():
		return false
	return FileAccess.file_exists("res://data/town_maps/%s.json" % port_id)


static func load_map_data(port_id: String) -> Dictionary:
	var path := "res://data/town_maps/%s.json" % port_id
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func build_meta_labels(port_id: String) -> Dictionary:
	var fac_labels: Dictionary = {}
	var sc: Dictionary = GameManager.get_scene_by_id(port_id)
	for fac in sc.get("facilities", []):
		if fac is Dictionary and fac.has("id"):
			fac_labels[str(fac["id"])] = {
				"title": str(fac.get("title", fac["id"])),
				"subtitle": str(fac.get("subtitle", "")),
			}
	if fac_labels.is_empty():
		fac_labels = GENERIC_FACILITY_META.duplicate(true)

	var dist_labels: Dictionary = {}
	for d in DistrictsBook.districts_of(port_id):
		if d is Dictionary and d.has("id"):
			dist_labels[str(d["id"])] = {
				"name": str(d.get("name", d["id"])),
			}

	return {
		"facilities": fac_labels,
		"districts": dist_labels,
	}


static func _monsoon_code() -> String:
	match Calendar.get_monsoon():
		Calendar.Monsoon.NORTHEAST:
			return "ne"
		Calendar.Monsoon.SOUTHWEST:
			return "sw"
		_:
			return "calm"


static func _war_code(port_id: String) -> String:
	var raw := str(Economy.war_status(port_id))
	return "peace" if raw == "loyal" else raw


static func _collect_active_companions() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for raw_cid in Crew.hired.values():
		var cid := str(raw_cid).strip_edges()
		if not cid.is_empty() and not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	if GameState.has_meta("companions_v5"):
		var raw_block: Variant = GameState.get_meta("companions_v5")
		if raw_block is Dictionary:
			var act: Variant = (raw_block as Dictionary).get("active_ids", [])
			if act is Array:
				for raw_cid in act:
					var cid := str(raw_cid).strip_edges()
					if not cid.is_empty() and not seen.has(cid):
						seen[cid] = true
						out.append(cid)
	return out


static func build_ctx(port_id: String, focus_lm: String = "", notice: String = "", show_shore_back: bool = true) -> Dictionary:
	var pins: Array = []
	if GameState.has_meta("town_story_pins"):
		var raw_pins: Variant = GameState.get_meta("town_story_pins")
		if raw_pins is Array:
			pins = raw_pins
	var ap_left := GameState.town_get_ap()
	var ctx := {
		"year": Calendar.year,
		"month": Calendar.month,
		"day": Calendar.day,
		"monsoon": _monsoon_code(),
		"war_status": _war_code(port_id),
		"time_slot": "any",
		"flags": GameState.flags.duplicate(),
		"active_companion_ids": _collect_active_companions(),
		"story_pins": pins,
		"tokens": ap_left,
		"tokens_max": GameState.TOWN_AP_MAX,
		"daily_done": GameState.town_daily_done.duplicate(),
		"show_shore_back": show_shore_back,
		"notice": notice,
	}
	if not focus_lm.is_empty():
		ctx["current_landmark"] = focus_lm
	elif not GameState.town_landmark.is_empty():
		ctx["current_landmark"] = GameState.town_landmark
	return ctx


static func resolve_schedule(port_id: String, ctx: Dictionary) -> Dictionary:
	return TownNpcSchedulerScript.resolve_all(port_id, ctx)


static func is_npc_pinned_in_schedule(resolved: Dictionary, npc_id: String) -> bool:
	if npc_id.is_empty():
		return false
	for lm_id in resolved.keys():
		var arr: Variant = resolved[lm_id]
		if not (arr is Array):
			continue
		for rec in arr:
			if rec is Dictionary and str(rec.get("npc_id", "")) == npc_id and bool(rec.get("pinned", false)):
				return true
	return false


static func apply_special_event(port_id: String, lm_id: String, map_data: Dictionary, ctx: Dictionary) -> Dictionary:
	var lm_found: Dictionary = {}
	for lm in map_data.get("landmarks", []):
		if lm is Dictionary and str(lm.get("id", "")) == lm_id:
			lm_found = lm
			break
	if lm_found.is_empty():
		return {"ok": false, "msg": "未找到该处坊市。"}

	var sp: Dictionary = TownNpcSchedulerScript.eval_special_open(lm_found, ctx)
	if bool(sp.get("siege_closed", false)):
		return {"ok": false, "msg": "战时戒严，此处市集暂闭。"}
	if not bool(sp.get("has_special", false)) or not bool(sp.get("open", false)):
		return {"ok": false, "msg": "%s，今日无专市可赴。" % str(sp.get("stamp", "未逢市期"))}

	var done_key := "special_open:" + lm_id
	if GameState.town_is_done(done_key):
		return {"ok": false, "msg": "今日已赴此市，明日再来。"}
	if not GameState.town_spend_ap(1):
		return {"ok": false, "msg": "日暮筹尽，再候一日。"}

	GameState.town_mark_done(done_key)
	var reward: Dictionary = SPECIAL_REWARDS.get(lm_id, {})
	if int(reward.get("money", 0)) > 0:
		GameState.add_money(int(reward["money"]))
	if int(reward.get("fame", 0)) > 0:
		GameState.add_fame(int(reward["fame"]))
	if int(reward.get("credit", 0)) > 0:
		GameState.merchant_credit += int(reward["credit"])
	if int(reward.get("network", 0)) > 0:
		GameState.network += int(reward["network"])
	if int(reward.get("favour", 0)) > 0:
		var d: Dictionary = DistrictsBook.ensure()
		d.favour[port_id] = int(d.favour.get(port_id, 0)) + int(reward["favour"])
	if int(reward.get("morale", 0)) > 0:
		Fleet.morale = mini(100, int(Fleet.morale) + int(reward["morale"]))

	var msg := str(reward.get("msg", "【%s】赴市走了一遭。" % str(sp.get("label", lm_id))))
	return {"ok": true, "msg": msg}


static func apply_tavern_toast_intel(main: Control, port_id: String) -> Dictionary:
	var spreads: Array = main._collect_spreads(port_id, 1)
	if spreads.is_empty():
		return {"ok": false, "reason": "no_rumor", "msg": "今日港中无新风闻，不必破费。"}
	var done_key := "tavern_intel:" + port_id
	if GameState.town_is_done(done_key):
		return {"ok": false, "reason": "done", "msg": "今日此港风闻已探，明日再来。"}
	if not GameState.town_can_spend_ap(1):
		return {"ok": false, "reason": "no_ap", "msg": "日暮筹尽，明日再探风闻。"}
	if GameState.money < TAVERN_TOAST_COST:
		return {"ok": false, "reason": "no_money", "msg": "囊中不足 20 钱，难以置酒。"}

	if not GameState.spend_money(TAVERN_TOAST_COST):
		return {"ok": false, "reason": "no_money", "msg": "囊中不足 20 钱，难以置酒。"}
	GameState.town_spend_ap(1)
	GameState.town_mark_done(done_key)
	var heard: String = main._gather_price_intel(port_id)
	main.log_msg("【置酒打听】温了一壶老酒（费 %d 钱・耗 1 筹）。%s" % [TAVERN_TOAST_COST, heard])
	return {"ok": true, "msg": heard}


static func npc_can_deep(npc_id: String, is_pinned: bool) -> bool:
	if is_pinned:
		return true
	if GameState.town_is_done("npc_deep:" + npc_id):
		return false
	return GameState.town_can_spend_ap(1)


static func npc_block_reason(npc_id: String, is_pinned: bool) -> String:
	if is_pinned:
		return ""
	if GameState.town_is_done("npc_deep:" + npc_id):
		return "今日已深谈，明日再叙。"
	if not GameState.town_can_spend_ap(1):
		return "日暮筹尽，再候一日。"
	return ""


static func npc_consume_deep(npc_id: String, is_pinned: bool) -> void:
	if is_pinned:
		return
	GameState.town_spend_ap(1)
	GameState.town_mark_done("npc_deep:" + npc_id)


static func apply_npc_deep_talk(npc_id: String, n_name: String, is_pinned: bool) -> Dictionary:
	if not npc_can_deep(npc_id, is_pinned):
		return {"ok": false, "speech": npc_block_reason(npc_id, is_pinned)}
	npc_consume_deep(npc_id, is_pinned)
	GameState.network += 1
	var tail := "（要事不耗筹，人脉 +1）" if is_pinned else "（耗 1 筹，人脉 +1）"
	return {
		"ok": true,
		"speech": "你与%s坐下来细谈近来港中人事与风声，记下了几句旁人听不见的关窍。%s" % [n_name, tail],
	}


static func apply_npc_gift(npc_id: String, n_name: String, port_id: String, is_pinned: bool) -> Dictionary:
	if not npc_can_deep(npc_id, is_pinned):
		return {"ok": false, "speech": npc_block_reason(npc_id, is_pinned)}
	if not GameState.spend_money(NPC_GIFT_COST):
		return {"ok": false, "speech": "囊中不足 %d 钱，不便置办茶礼。" % NPC_GIFT_COST}
	npc_consume_deep(npc_id, is_pinned)
	var d: Dictionary = DistrictsBook.ensure()
	d.favour[port_id] = int(d.favour.get(port_id, 0)) + 1
	var tail := "（要事不耗筹，本港人情 +1）" if is_pinned else "（费 %d 钱・耗 1 筹，本港人情 +1）" % NPC_GIFT_COST
	return {
		"ok": true,
		"speech": "%s收下你递去的建瓯茗茶，神色和缓了几分：「你有这份心，日后好说话。」%s" % [n_name, tail],
	}
