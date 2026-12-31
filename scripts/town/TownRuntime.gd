extends RefCounted
## 城镇鸟瞰坊市 M3 运行时编排与筹码结算助手。
## 集中承接双轨开关、元数据汇总、调度上下文、轮开专市、酒馆置酒打听与 NPC 深谈/赠礼。

const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const TownFlavorScript := preload("res://scripts/town/TownFlavor.gd")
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
		"msg": "【顺济宫庙市】赴天后宫庙市添香求顺风，水手心气渐稳：泉州人情 +1，船队士气加 4。",
	},
	"fanfang_quarter": {
		"title": "蕃坊香药集",
		"credit": 1,
		"money": 60,
		"msg": "【蕃坊香药集】趁香药集与大食牙人互通货信，撮成一笔零货：海商信用加 1，得 60 钱。",
	},
	"cizao_kiln": {
		"title": "磁灶窑开窑日",
		"network": 1,
		"money": 50,
		"msg": "【磁灶窑开窑日】开窑头炉拣得几件完好青绿釉小盏转手得利：人脉加 1，得 50 钱。",
	},
	"luoyang_jiuri": {
		"title": "九日山祈风仪",
		"fame": 1,
		"morale": 6,
		"msg": "【九日山祈风仪】随市舶官绅登九日山观祈风石刻、同祭海神：名声加 1，船队士气加 6。",
	},
	"meizhou_ferry": {
		"title": "湄洲天后祭",
		"favour": 1,
		"morale": 6,
		"msg": "【湄洲天后祭】随渔舟赴湄洲添香礼拜海神，合船水手心气大振：兴化人情 +1，船队士气加 6。",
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
		"msg": "【广化法会】赴南山广化寺随喜法会、抄得碑跋数行：名声加 1，兴化人情 +1。",
	},
	"mulan_dam": {
		"title": "木兰陂水祀",
		"fame": 1,
		"morale": 4,
		"msg": "【木兰陂水祀】观兴化父老春祭木兰陂石堰，叹服前人水利之功：名声加 1，船队士气加 4。",
	},
	"lychee_grove": {
		"title": "荔枝红熟市",
		"money": 55,
		"credit": 1,
		"msg": "【荔枝红熟市】荔枝林下帮果农捎货分销，颇得赞誉：海商信用加 1，得 55 钱。",
	},
	"nanhai_temple": {
		"title": "南海波罗诞",
		"fame": 1,
		"morale": 6,
		"msg": "【南海波罗诞】随蕃汉船主同祭南海神庙，海风祈愿众心归一：名声加 1，船队士气加 6。",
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
		"msg": "【蕃坊互市】乘西南风旺季与蕃商牙人结账互通货信：海商信用加 1，得 65 钱。",
	},
	"liurong_pagoda": {
		"title": "花塔庙市",
		"favour": 1,
		"network": 1,
		"msg": "【花塔庙市】在净慧寺花塔下与文人墨客论旧闻、换消息：广州人情 +1，人脉加 1。",
	},
	"gz_shipyard_zone": {
		"title": "船坞上水日",
		"morale": 5,
		"network": 1,
		"msg": "【船坞上水日】观广船坞新舟下水鸣锣，结识老木工数位：船队士气加 5，人脉加 1。",
	},
	"jiangxin_isle": {
		"title": "江心屿佛会",
		"favour": 1,
		"fame": 1,
		"msg": "【江心屿佛会】乘篷船登瓯江心双塔佛会，施香结善缘：温州人情 +1，名声加 1。",
	},
	"huagai_hill": {
		"title": "华盖山茶会",
		"network": 1,
		"morale": 4,
		"msg": "【华盖山茶会】登华盖山亭品蒙泉新茶，俯览永嘉全城：人脉加 1，船队士气加 4。",
	},
	"wz_lacquer_shop": {
		"title": "永嘉漆器市",
		"credit": 1,
		"money": 60,
		"msg": "【永嘉漆器市】逢漆器新货出架替客商鉴成色，颇受称道：海商信用加 1，得 60 钱。",
	},
	"yongjia_academy": {
		"title": "永嘉讲学日",
		"fame": 1,
		"network": 1,
		"msg": "【永嘉讲学日】赴永嘉书院听事功之学，结交几位举子：名声加 1，人脉加 1。",
	},
	"wz_citrus_grove": {
		"title": "温柑开摘市",
		"money": 50,
		"morale": 4,
		"msg": "【温柑开摘市】采几筐新熟瓯柑分与船众，余货顺手卖给牙人：船队士气加 4，得 50 钱。",
	},
	"hakozaki_shrine": {
		"title": "箱崎放生会",
		"fame": 1,
		"morale": 6,
		"msg": "【箱崎放生会】松原白沙间随倭商汉客同赴放生祈航：名声加 1，船队士气加 6。",
	},
	"hk_hama_ichi": {
		"title": "博多晨潮市",
		"money": 55,
		"credit": 1,
		"msg": "【博多晨潮市】海雾未散即替唐房铺户收齐鱼干米包：海商信用加 1，得 55 钱。",
	},
	"joten_temple": {
		"title": "承天禅茶会",
		"favour": 1,
		"network": 1,
		"msg": "【承天禅茶会】在承天寺随留宋禅僧吃宋茶论海路旧闻：博多人情 +1，人脉加 1。",
	},
	"kushida_shrine": {
		"title": "栉田神舆祭",
		"favour": 1,
		"morale": 5,
		"msg": "【栉田神舆祭】随町众观朱漆神舆巡街，船众兴致高涨：博多人情 +1，船队士气加 5。",
	},
	"hk_kaji_smithy": {
		"title": "名刀开炉日",
		"credit": 1,
		"network": 1,
		"msg": "【名刀开炉日】观筑前锻工淬火开刃，与管事定下铁料往来：海商信用加 1，人脉加 1。",
	},
	"mz_dongjin_bridge": {
		"title": "东津早渡市",
		"money": 50,
		"favour": 1,
		"msg": "【东津早渡市】趁晓色过浮桥替江北客商转手鱼米散货：明州人情 +1，得 50 钱。",
	},
	"mz_shipyard_yard": {
		"title": "福船合龙日",
		"morale": 5,
		"network": 1,
		"msg": "【福船合龙日】观四明船坞新船合龙下水，结识老木作头领：船队士气加 5，人脉加 1。",
	},
	"mz_tiantong": {
		"title": "天童禅会",
		"fame": 1,
		"favour": 1,
		"msg": "【天童禅会】随东国僧侣登太白山赴禅会、添香抄偈：名声加 1，明州人情 +1。",
	},
	"mz_ashoka": {
		"title": "舍利瞻礼会",
		"fame": 1,
		"morale": 5,
		"msg": "【舍利瞻礼会】随香众瞻礼阿育王舍利塔祈航平安：名声加 1，船队士气加 5。",
	},
	"mz_houtao_hill": {
		"title": "海门观潮会",
		"network": 1,
		"morale": 5,
		"msg": "【海门观潮会】登候涛山亭看甬江与外海潮分两色，与舵师议定水势：人脉加 1，船队士气加 5。",
	},
	"fz_fanfang": {
		"title": "番客香漆市",
		"credit": 1,
		"money": 60,
		"msg": "【番客香漆市】在石巷中替番客与漆坊撮成一笔乳香漆盒交易：海商信用加 1，得 60 钱。",
	},
	"fz_wuta": {
		"title": "乌塔登高会",
		"fame": 1,
		"network": 1,
		"msg": "【乌塔登高会】随闽中士子登七层乌塔纵目南台帆影：名声加 1，人脉加 1。",
	},
	"fz_gushan": {
		"title": "涌泉法会",
		"favour": 1,
		"morale": 5,
		"msg": "【涌泉法会】登鼓山涌泉寺随喜法会求风顺水清：福州人情 +1，船队士气加 5。",
	},
	"fz_xichan": {
		"title": "西禅荔枝市",
		"money": 50,
		"favour": 1,
		"msg": "【西禅荔枝市】西禅寺后园采买鲜荔分送乡邻行商：福州人情 +1，得 50 钱。",
	},
	"fz_yao": {
		"title": "闽窑开炉日",
		"credit": 1,
		"money": 55,
		"msg": "【闽窑开炉日】开炉日拣选几套釉色纯正的福建瓷盏转售：海商信用加 1，得 55 钱。",
	},
	"zz_sishang": {
		"title": "龙溪私货集",
		"credit": 1,
		"money": 60,
		"msg": "【龙溪私货集】与江口牙人互通苏木瓷器零货风声：海商信用加 1，得 60 钱。",
	},
	"zz_zhuxi": {
		"title": "芝山讲学会",
		"fame": 1,
		"network": 1,
		"msg": "【芝山讲学会】赴朱熹祠旁听士人论政讲经，结识同乡举子：名声加 1，人脉加 1。",
	},
	"zz_chenghuang": {
		"title": "龙溪庙会",
		"favour": 1,
		"money": 45,
		"msg": "【龙溪庙会】随香客逛城隍庙会顺手结交当地铺户：漳州人情 +1，得 45 钱。",
	},
	"zz_yanzhan": {
		"title": "盐陂开晒日",
		"money": 50,
		"morale": 4,
		"msg": "【盐陂开晒日】在盐场陂替灶户收检新晒粗盐、分润佣钱：船队士气加 4，得 50 钱。",
	},
	"zz_yao": {
		"title": "漳窑出瓷日",
		"credit": 1,
		"network": 1,
		"msg": "【漳窑出瓷日】验看发往泉州的新窑瓷坯，结识窑头匠师：海商信用加 1，人脉加 1。",
	},
	"xhh_wine_shed": {
		"title": "酒棚听风夜",
		"network": 1,
		"morale": 5,
		"msg": "【酒棚听风夜】草帘下与过往船户共饮薄酒、交换海口潮信：人脉加 1，船队士气加 5。",
	},
	"xhh_shunji_temple": {
		"title": "白湖天后祭",
		"favour": 1,
		"morale": 6,
		"msg": "【白湖天后祭】随渡户往白湖顺济庙添香礼拜灵惠妃：兴化海口人情 +1，船队士气加 6。",
	},
	"xhh_sanjiang_tide": {
		"title": "三江大潮市",
		"money": 50,
		"credit": 1,
		"msg": "【三江大潮市】趁大潮驳船靠埠收齐鱼盐瓷件转手得利：海商信用加 1，得 50 钱。",
	},
	"xhh_salt_yard": {
		"title": "灶户晒盐集",
		"money": 45,
		"favour": 1,
		"msg": "【灶户晒盐集】替盐场灶户记数过秤，顺手收些碎盐银：兴化海口人情 +1，得 45 钱。",
	},
	"xhh_oyster_flat": {
		"title": "退潮采蚝日",
		"morale": 5,
		"money": 40,
		"msg": "【退潮采蚝日】随渔户下滩起蚝添补船上鲜食，余货变现：船队士气加 5，得 40 钱。",
	},
	"ph_shichang": {
		"title": "外屿渔汛市",
		"money": 55,
		"credit": 1,
		"msg": "【外屿渔汛市】在澳口摊集以日用米盐换得干鱼与鹿皮：海商信用加 1，得 55 钱。",
	},
	"ph_bushui": {
		"title": "甜水汲井会",
		"morale": 6,
		"favour": 1,
		"msg": "【甜水汲井会】帮岛民修葺井栏、共分甜水，合船安稳：澎湖人情 +1，船队士气加 6。",
	},
	"ph_tianhou": {
		"title": "外屿灵惠祭",
		"fame": 1,
		"morale": 5,
		"msg": "【外屿灵惠祭】在石坡灵惠妃庙敬奉船模求外海风平：名声加 1，船队士气加 5。",
	},
	"ph_yantian": {
		"title": "海屿盐集",
		"money": 50,
		"network": 1,
		"msg": "【海屿盐集】趁烈日出盐替盐工转手海盐数包：人脉加 1，得 50 钱。",
	},
	"ph_liehu": {
		"title": "鹿皮换米市",
		"credit": 1,
		"money": 50,
		"msg": "【鹿皮换米市】在猎户坡以陈米公平换下几张完整鹿皮：海商信用加 1，得 50 钱。",
	},
	"rk_market": {
		"title": "南岛互市日",
		"credit": 1,
		"money": 60,
		"msg": "【南岛互市日】于珊瑚滩集以瓷碗铜钱换取岛上贝壳土货：海商信用加 1，得 60 钱。",
	},
	"rk_temple": {
		"title": "南岛祈年祭",
		"favour": 1,
		"morale": 6,
		"msg": "【南岛祈年祭】随岛民在石坡祈年祠献贝壳祈愿顺风：南岛人情 +1，船队士气加 6。",
	},
	"rk_sulfur": {
		"title": "硫黄采挖集",
		"money": 55,
		"network": 1,
		"msg": "【硫黄采挖集】沿陡路收检硫黄包并熟识谷中脚夫：人脉加 1，得 55 钱。",
	},
	"rk_coral": {
		"title": "海贝寻珍潮",
		"fame": 1,
		"money": 45,
		"msg": "【海贝寻珍潮】退潮珊瑚浜中拣得几枚上品夜光贝转手：名声加 1，得 45 钱。",
	},
	"rk_deer": {
		"title": "南岛鹿皮市",
		"credit": 1,
		"favour": 1,
		"msg": "【南岛鹿皮市】在鹿苑山坡与猎手议定换货规矩，互信渐立：海商信用加 1，南岛人情 +1。",
	},
	"jj_ginseng": {
		"title": "高丽参拣货市",
		"credit": 1,
		"money": 65,
		"msg": "【高丽参拣货市】于人参栈帮参商分拣白须好参得佣：海商信用加 1，得 65 钱。",
	},
	"jj_paper": {
		"title": "高丽纸新晒市",
		"network": 1,
		"money": 50,
		"msg": "【高丽纸新晒市】挑拣新晒高丽厚纸与行商互通北路价目：人脉加 1，得 50 钱。",
	},
	"jj_temple": {
		"title": "法华佛事日",
		"fame": 1,
		"favour": 1,
		"msg": "【法华佛事日】赴汉拿山脚法华寺随喜布施，颇受僧众敬重：名声加 1，耽罗人情 +1。",
	},
	"jj_haenyeo": {
		"title": "海女采鲍市",
		"morale": 5,
		"money": 50,
		"msg": "【海女采鲍市】在黑石滩购得鲜鲍海菜慰劳全船水手：船队士气加 5，得 50 钱。",
	},
	"jj_horse": {
		"title": "耽罗马市",
		"fame": 1,
		"network": 1,
		"msg": "【耽罗马市】观高原马群交易结识牧场管事：名声加 1，人脉加 1。",
	},
	"kg_sulfur": {
		"title": "坊津硫黄市",
		"credit": 1,
		"money": 60,
		"msg": "【坊津硫黄市】在黑砂滩与唐倭商人议定硫黄散单：海商信用加 1，得 60 钱。",
	},
	"kg_shrine": {
		"title": "火山神舆祭",
		"favour": 1,
		"morale": 6,
		"msg": "【火山神舆祭】随萨摩町众观神舆过黑砂祈航顺遂：萨摩人情 +1，船队士气加 6。",
	},
	"kg_gold": {
		"title": "川口淘金集",
		"money": 65,
		"credit": 1,
		"msg": "【川口淘金集】在万之濑川口替收金客验秤砂金分润酬劳：海商信用加 1，得 65 钱。",
	},
	"kg_smith": {
		"title": "萨摩试刀日",
		"fame": 1,
		"network": 1,
		"msg": "【萨摩试刀日】观刀工场淬刃试锋，结交当地铁匠头目：名声加 1，人脉加 1。",
	},
	"kg_grove": {
		"title": "萨摩柑果市",
		"morale": 5,
		"money": 45,
		"msg": "【萨摩柑果市】采几筐鲜柑上船防瘴气，余货顺手卖给铺户：船队士气加 5，得 45 钱。",
	},
	"cp_market": {
		"title": "新州香料大集",
		"credit": 1,
		"money": 65,
		"msg": "【新州香料大集】于香市撮成胡椒苏木散单赚得牙佣：海商信用加 1，得 65 钱。",
	},
	"cp_tower": {
		"title": "红砖塔花祭",
		"fame": 1,
		"favour": 1,
		"msg": "【红砖塔花祭】在占婆红砖尖塔下敬献香花，结交本地巫祝：名声加 1，占城人情 +1。",
	},
	"cp_workshop": {
		"title": "象牙开雕市",
		"network": 1,
		"money": 55,
		"msg": "【象牙开雕市】在象牙工坊品评新雕器物并熟识番匠：人脉加 1，得 55 钱。",
	},
	"cp_grove": {
		"title": "沉香采香日",
		"credit": 1,
		"money": 60,
		"msg": "【沉香采香日】随林丁验看沉香结香成色，收得几块好香：海商信用加 1，得 60 钱。",
	},
	"cp_rice_barn": {
		"title": "新稻开仓市",
		"morale": 6,
		"favour": 1,
		"msg": "【新稻开仓市】采买新熟占城早稻添充船粮，众水手安心：占城人情 +1，船队士气加 6。",
	},
}


static func is_default_enabled() -> bool:
	return bool(ProjectSettings.get_setting(DEFAULT_SETTING_KEY, true))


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


static func build_meta_labels(port_id: String, map_data: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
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

	var errands_map: Dictionary = {}
	if not map_data.is_empty() and dist_labels.is_empty():
		errands_map = build_landmark_errands_meta(port_id, map_data, ctx)

	return {
		"facilities": fac_labels,
		"districts": dist_labels,
		"errands": errands_map,
	}


static func _merge_errand_opt(parent: Dictionary, opt: Dictionary) -> Dictionary:
	var out: Dictionary = parent.duplicate(true)
	for k in ["cost", "text", "effects", "rumor", "attention"]:
		if opt.has(k):
			out[k] = opt[k]
	return out


static func _find_errand_lm_and_ix(port_id: String, lm_id: String, ix_id: String, map_data: Dictionary) -> Array:
	var lm_found: Dictionary = {}
	for lm in map_data.get("landmarks", []):
		if lm is Dictionary and str(lm.get("id", "")) == lm_id:
			lm_found = lm
			break
	if lm_found.is_empty():
		return [{}, {}]
	for ix in TownFlavorScript.landmark_errands(port_id, lm_found):
		if ix is Dictionary and str(ix.get("id", "")) == ix_id:
			return [lm_found, ix]
	return [lm_found, {}]


static func build_landmark_errands_meta(port_id: String, map_data: Dictionary, ctx: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var has_ap := (not ctx.has("tokens")) or (int(ctx.get("tokens", GameState.town_get_ap())) > 0)
	for raw_lm in map_data.get("landmarks", []):
		if not (raw_lm is Dictionary):
			continue
		var lm: Dictionary = raw_lm
		var lm_id := str(lm.get("id", ""))
		if lm_id.is_empty():
			continue
		var sp: Dictionary = TownNpcSchedulerScript.eval_special_open(lm, ctx)
		var siege_closed := bool(sp.get("siege_closed", false))
		var list: Array = []
		for raw_ix in TownFlavorScript.landmark_errands(port_id, lm):
			if not (raw_ix is Dictionary):
				continue
			var ix: Dictionary = raw_ix
			if DistrictsBook.hidden(ix):
				continue
			var iid := str(ix.get("id", ""))
			var typ := str(ix.get("type", ""))
			var view: Dictionary = DistrictsBook.view(port_id, ix)
			var done_today := GameState.town_is_done("errand:" + iid)
			var block_why := ""
			if siege_closed:
				block_why = "战时戒严"
			elif done_today:
				block_why = "今日已办"
			elif not has_ap:
				block_why = "日暮筹尽"
			var is_open := bool(view.get("open", false)) and block_why.is_empty()
			var is_aff := bool(view.get("affordable", false))
			var reason := block_why if not block_why.is_empty() else str(view.get("reason", ""))
			if reason.is_empty() and not is_aff:
				reason = str(view.get("note", "囊中不足"))
			var item := {
				"id": iid,
				"type": typ,
				"label": str(view.get("label", ix.get("label", "办理"))),
				"text": str(ix.get("text", "")),
				"open": is_open,
				"affordable": is_aff,
				"reason": reason,
				"aside": str(view.get("aside", "")),
				"options": [],
			}
			if typ == "choice":
				var opts_out: Array = []
				var raw_opts: Variant = ix.get("options", [])
				if raw_opts is Array:
					for raw_opt in raw_opts:
						if not (raw_opt is Dictionary):
							continue
						var opt: Dictionary = raw_opt
						var ov: Dictionary = DistrictsBook.view_option(port_id, ix, opt)
						var o_open := bool(ov.get("open", false)) and block_why.is_empty()
						var o_why := block_why if not block_why.is_empty() else str(ov.get("reason", ""))
						opts_out.append({
							"id": str(opt.get("id", "")),
							"label": str(ov.get("label", opt.get("label", "就这样"))),
							"open": o_open,
							"reason": o_why,
						})
				item["options"] = opts_out
			list.append(item)
		out[lm_id] = list
	return out


static func _errand_refund(money0: int, taken: Dictionary) -> void:
	GameState.money = money0
	for gid in taken.keys():
		Fleet.add_cargo(str(gid), int(taken[gid]), 0.0)


static func _errand_apply_effects(eff: Dictionary, port_id: String, bits: Array) -> void:
	if eff.is_empty():
		return
	var fame_n := int(eff.get("fame", 0))
	if fame_n != 0:
		var res := GameState.add_fame(fame_n)
		bits.append("名声加 %d" % fame_n if fame_n > 0 else "名声减 %d" % -fame_n)
		var ret := str(GameState.retitle_note(res))
		if not ret.is_empty():
			bits.append(ret)
	for pair in [
		["merchant_credit", "海商信用"],
		["network", "人脉"],
		["scholar_tendency", "学者"],
		["sea_tendency", "海路"],
		["hometown_tendency", "乡土"],
	]:
		var k := str(pair[0])
		var n := int(eff.get(k, 0))
		if n != 0:
			GameState.set(k, int(GameState.get(k)) + n)
			bits.append("%s加 %d" % [pair[1], n] if n > 0 else "%s减 %d" % [pair[1], -n])
	var pu := int(eff.get("pu_attention", 0))
	if pu != 0:
		GameState.pu_attention = maxi(0, int(GameState.pu_attention) + pu)
		bits.append("蒲家留意加 %d" % pu if pu > 0 else "蒲家留意减 %d" % -pu)
	var martial_n := int(eff.get("martial", 0))
	if martial_n != 0:
		GameState.martial = clampi(int(GameState.martial) + martial_n, 0, 100)
	var flag := str(eff.get("flag", ""))
	if not flag.is_empty():
		GameState.set_flag(flag)
	var note := str(eff.get("note", ""))
	if not note.is_empty():
		GameState.add_ledger_note(note)
	var fav := int(eff.get("favour", 0))
	if fav != 0 and not port_id.is_empty():
		var st: Dictionary = DistrictsBook.ensure()
		st.favour[port_id] = int(st.favour.get(port_id, 0)) + fav
		bits.append("本港人情加 %d" % fav if fav > 0 else "本港人情减 %d" % -fav)


static func _errand_mark_bucket(ix_id: String, ix: Dictionary) -> void:
	var st: Dictionary = DistrictsBook.ensure()
	var day := Calendar.absolute_day()
	if bool(ix.get("once", false)):
		st.once[ix_id] = day
	var per := str(ix.get("once_per", ""))
	if per == "year":
		st.year[ix_id] = Calendar.year
	elif per == "month":
		st.month[ix_id] = Calendar.year * 12 + Calendar.month
	var cd := int(ix.get("cooldown_days", 0))
	if cd > 0:
		st.cool[ix_id] = day + cd


static func apply_landmark_errand(port_id: String, lm_id: String, ix_id: String, opt_id: String, map_data: Dictionary, ctx: Dictionary) -> Dictionary:
	var pair: Array = _find_errand_lm_and_ix(port_id, lm_id, ix_id, map_data)
	var lm: Dictionary = pair[0]
	var ix: Dictionary = pair[1]
	if lm.is_empty() or ix.is_empty():
		return {"ok": false, "msg": "未找到该桩坊间事务。"}

	var sp: Dictionary = TownNpcSchedulerScript.eval_special_open(lm, ctx)
	if bool(sp.get("siege_closed", false)):
		return {"ok": false, "msg": "战时戒严，此处事务暂闭。"}
	var done_key := "errand:" + ix_id
	if GameState.town_is_done(done_key):
		return {"ok": false, "msg": "今日已办此桩，明日再来。"}
	if not GameState.town_can_spend_ap(1):
		return {"ok": false, "msg": "日暮筹尽，再候一日。"}

	var typ := str(ix.get("type", ""))
	var spec: Dictionary = ix
	if typ == "choice":
		var chosen: Dictionary = {}
		var raw_opts: Variant = ix.get("options", [])
		if raw_opts is Array:
			for raw_opt in raw_opts:
				if raw_opt is Dictionary and str(raw_opt.get("id", "")) == opt_id:
					chosen = raw_opt
					break
		if chosen.is_empty():
			return {"ok": false, "msg": "未见此项抉择。"}
		var ov: Dictionary = DistrictsBook.view_option(port_id, ix, chosen)
		if not bool(ov.get("open", false)):
			var owhy := str(ov.get("reason", "眼下办不成"))
			return {"ok": false, "msg": owhy if not owhy.is_empty() else "眼下办不成。"}
		spec = _merge_errand_opt(ix, chosen)
	else:
		var view: Dictionary = DistrictsBook.view(port_id, ix)
		if not bool(view.get("open", false)):
			var vwhy := str(view.get("reason", "眼下办不成"))
			return {"ok": false, "msg": vwhy if not vwhy.is_empty() else "眼下办不成。"}
		if not bool(view.get("affordable", false)):
			return {"ok": false, "msg": "囊中不足。"}

	var money0 := int(GameState.money)
	var taken: Dictionary = {}
	var good := str(spec.get("good", ""))
	var qty := maxi(0, int(spec.get("qty", 0)))
	var spent := 0
	var gain := 0

	if typ == "buy":
		var unit := int(DistrictsBook.unit_price(port_id, spec))
		spent = unit * maxi(1, qty) + maxi(0, int(spec.get("cost", 0)))
		if qty > 0 and Fleet.max_loadable(good) < qty:
			return {"ok": false, "msg": "舱里装不下。"}
		if spent > 0 and not GameState.spend_money(spent):
			return {"ok": false, "msg": "囊中不足。"}
		if qty > 0 and not Fleet.add_cargo(good, qty, float(unit)):
			_errand_refund(money0, taken)
			return {"ok": false, "msg": "舱里装不下。"}
		if bool(spec.get("impact", true)) and Economy.is_traded(port_id, good) and Economy.rates.get(port_id, {}).has(good):
			Economy.apply_buy_impact(port_id, good, qty)
	elif typ == "sell":
		spent = maxi(0, int(spec.get("cost", 0)))
		if qty > 0 and (Fleet.cargo_qty(good) - GameState.contract_kept(good)) < qty:
			return {"ok": false, "msg": "委办货不上秤。" if GameState.contract_kept(good) > 0 else "舱里没有这么多。"}
		if spent > 0 and not GameState.spend_money(spent):
			return {"ok": false, "msg": "囊中不足。"}
		if qty > 0:
			if not Fleet.remove_cargo(good, qty):
				_errand_refund(money0, taken)
				return {"ok": false, "msg": "舱里没有这么多。"}
			taken[good] = qty
		gain = int(DistrictsBook.unit_price(port_id, spec)) * maxi(1, qty)
		if bool(spec.get("impact", true)) and Economy.is_traded(port_id, good) and Economy.rates.get(port_id, {}).has(good):
			Economy.apply_sell_impact(port_id, good, qty)
	else:
		spent = maxi(0, int(spec.get("cost", 0)))
		if spent > 0 and not GameState.spend_money(spent):
			return {"ok": false, "msg": "囊中不足。"}
		var rumor_spec: Variant = spec if typ == "rumor" else spec.get("rumor", null)
		if rumor_spec is Dictionary and not (rumor_spec as Dictionary).is_empty():
			var r_port := str((rumor_spec as Dictionary).get("port", ""))
			var r_good := str((rumor_spec as Dictionary).get("good", ""))
			var r_mul := float((rumor_spec as Dictionary).get("mul", 1.0))
			if r_port.is_empty() or r_good.is_empty() or r_mul <= 0.0 or is_equal_approx(r_mul, 1.0) or not Economy.is_traded(r_port, r_good) or not Economy.rates.get(r_port, {}).has(r_good):
				_errand_refund(money0, taken)
				return {"ok": false, "msg": "那处牙行不做这门货。"}
			var hit: Array = Economy.apply_news_market({"good_id": r_good, "mul": r_mul, "ports": [r_port]})
			if hit.is_empty():
				_errand_refund(money0, taken)
				return {"ok": false, "msg": "那处牙行不做这门货。"}
			GameState.note_rumor(r_port, r_good, float(Economy.rates[r_port][r_good]))

	if gain > 0:
		GameState.add_money(gain)

	var bits: Array = []
	var eff: Variant = spec.get("effects", {})
	if eff is Dictionary:
		_errand_apply_effects(eff as Dictionary, port_id, bits)
	if typ == "buy" or typ == "sell":
		var att := 0
		if spec.has("attention"):
			att = int(spec.get("attention", 0))
		elif typ == "buy" and bool(GameManager.get_good_by_id(good).get("contraband", false)):
			att = 2
		if att != 0:
			GameState.pu_attention = maxi(0, int(GameState.pu_attention) + att)
			bits.append("蒲家留意加 %d" % att if att > 0 else "蒲家留意减 %d" % -att)

	_errand_mark_bucket(ix_id, ix)
	GameState.town_spend_ap(1)
	GameState.town_mark_done(done_key)

	var where := str(ix.get("_source_dist_name", lm.get("name", "城中")))
	var msg := ""
	if typ == "buy":
		msg = "【%s】收下%s %d 件，付了 %d 钱。" % [where, GameManager.get_good_name(good), qty, spent]
	elif typ == "sell":
		msg = "【%s】卖出%s %d 件，收了 %d 钱。" % [where, GameManager.get_good_name(good), qty, gain]
	else:
		msg = "【%s】%s" % [where, str(spec.get("text", ix.get("text", "")))]
		if not msg.ends_with("。"):
			msg += "。"
	if not bits.is_empty():
		msg += "（%s）" % "，".join(bits)
	return {"ok": true, "msg": msg}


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


static func build_ctx(port_id: String, focus_lm: String = "", notice: String = "", show_shore_back: bool = true, show_global_nav: bool = false) -> Dictionary:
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
		"show_global_nav": show_global_nav,
		"has_districts": not DistrictsBook.districts_of(port_id).is_empty(),
		"money": GameState.money,
		"supply_days": Fleet.supply_days(),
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
