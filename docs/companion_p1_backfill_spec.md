# 伙伴系统 P1 十二人回填规范（v5）

日期 2026-12-24 · 线：`w1-companions-v5` · 数据基准：`data/companions.json` 中 12 名 `p1: true` 伙伴
关联：`scripts/core/SaveMigrationV5.gd`、`HANA_DETAILS.md` §2.1、`docs/伙伴系统拍板包_2026-10-04.md` Q11/Q12

本文是回填口径，不改 `data/companions.json` 原文件。下表的五维、`langs`、`niche`、职事、战位、`fate` 均照当前 JSON 实值抄录；港务、海战、存档三块是 v5 新增字段的目标形状。

---

## 一、统一口径

### 1.1 存档分区 `companions_v5`

`SaveMigrationV5.migrate_v4_to_v5(save_data)` 深拷贝 v4 存档，保留全部原字段，把 `version` 与 `save_schema` 升到 `5`，并写入：

```json
{
  "version": 5,
  "save_schema": 5,
  "companions_v5": {
    "active_ids": [],
    "assigned_posts": {
      "huozhang": "",
      "duogong": "",
      "zongguan": "",
      "zashi": "",
      "tongshi": "",
      "yiren": ""
    },
    "bond_flags": {},
    "unpaid_months": 0,
    "exempt_skip_years": true,
    "fate_locks": {}
  }
}
```

- `active_ids`：在船伙伴 id，去重保序；随船名额检查按职衔档位截断，迁移函数不改已有名单。
- `assigned_posts`：固定六键，对应 `data/crew.json` 的六职事；值为兼任该职事的伙伴 id，空缺写 `""`。
- `bond_flags`：伙伴 id → 情义值，复用 `GameState.flags` 的 `comp_bond_<id>`：`0` 初识、`1` 同舟、`2` 托付、`-1` 离心；不另立 0–100 忠诚条。
- `unpaid_months`：连续欠饷月数；2 月发警告，3 月离队。
- `exempt_skip_years`：固定 `true`。
- `fate_locks`：伙伴 id → `{year, month, event_id, mandatory}`。
- 幂等：对 v5 存档再次调用，六个分区字段与输入逐键一致；重复调用不叠加、不重置已有内容。

### 1.2 随船名额

| 职衔档序 `rank` | 档位 | `companion_cap_for_title_rank(rank)` |
|---|---|---|
| 0 | 白身 | 2 |
| 1 | 纲首 | 3 |
| 2 | 赐绯 / 提举 | 4 |
| 3 及以上 | 最高 | 5 |

负数按白身 `2`，大于 3 夹到 `5`。上限约束“在船伙伴总数”，不含 Crew 雇员；旧档没有 `companions_v5` 时按空名单处理，不回溯补人。

### 1.3 五维与职事

五维键沿用 JSON 的 `hang` / `shang` / `wu` / `xue` / `wang`，对应航术 / 商才 / 武勇 / 学识 / 人望。HANA 示例里的 `seamanship/trade/martial/diplomacy/lore` 只是英文别名，落盘仍写 JSON 键。

职事基础品级照 `duty.roles`；有效品级另加下述港务钩子的 `+1`，封顶三级。月俸按有效品级重算，但郑有淳的 `wage_discount` 仍按“二级医人取一级月俸 60”执行，不因 +1 改写。

### 1.4 港务钩子

回填字段：

```json
"duty_bonus": {"role": "duogong", "region_match": ["quanzhou", "minnan"], "level_add": 1},
"port_hook": {"ports": ["quanzhou"], "facility": "牙行", "effect": "bargain_10pct", "cooldown_days": 90}
```

- 兼任职事时，`langs` 匹配当前港区域，或 `niche` 匹配当前设施/航段，该职事有效品级 `+1`，封顶三级。只加不减，不重算现有 18 名 Crew 雇员。
- `port_hook` 每名伙伴只在列出的港口设施生效，冷却 90 天（1 次/季），同港同季不重复叠加。
- `effect` 取三种：`bargain_10pct`（牙行/蕃坊议价，当次牙佣或货价让 10%）、`bargain_5pct`（限定货类让 5%）、`customs_exempt`（市舶司/关津免检 1 次，禁运物照常拦）。

### 1.5 海战钩子

回填字段：

```json
"combat_hook": {"captain_power_add": 8, "morale_steady": true, "vo_id": "lin_hua_battle"}
```

- 押阵公式：`有效武力 = 主角武力 + min(余量, max(0, 押阵武勇 − 主角武力))`；余量 `8`，有「先驱」特技为 `12`；代入 `Fleet.captain_power()`，总值仍封顶 `1.5`。`+12` 是替换 `+8`，不是相加。
- 12 人当前 `traits` 均无 `xianqu`（「先驱」），所以 `captain_power_add` 一律填 `8`；若后续回填授予「先驱」，该人改为 `12`。
- `captain_power_add` 是上限字段，实际是否并入看战位：`yazhen` 直接任押阵；`chihou` / `chuanzhang` 可在大副/护航位并入；`battle: []` 者不占战斗位，增量按 `0` 处理，只保留短句与士气稳住。
- 战中短句触发：首次白刃接舷，或士气单次下跌，每场 1 次；效果为 `morale_steady: true`，按现有 `CombatMorale` 档位稳住一次，不新增全局系数。

### 1.6 欠饷、跳年与史实 fate

- 离职三条路：连续欠饷 3 个月、史实 `fate` 到月锁死、玩家抉择。欠饷 2 个月先告警。
- `GameManager.skip_years` 每年 12% 职事流失只作用于无剧情的普通雇员；12 名 P1 伙伴全员 `exempt_skip_years = true`，不进入该掷骰。
- `fate_locks` 月份取法：JSON 或时间线有明确月份者用原月；只给年份的取该年 `12` 月作年末锁；给“上半年”“二三月”这类窗口的取窗口末月；这些都在个人条目里标明，不把推算月份写成史载确月。
- `mandatory: true` 表示史实必发（如对马二人 1274-10、林华 1277 被杀）；`false` 表示有藏身、留船或流入后日谈的支路。

---

## 二、P1 十二人逐人回填

名册索引：`lin_hua` 林华（待核）、`he_sanhao` 何三蚝、`yan_zhongan` 阎仲安、`tsushima_tajiro_yajiro` 塔二郎、弥二郎、`tsushima_kotaro` 对马小太郎、`jeong_yusun` 郑有淳、`zeng_yan` 曾延、`kata_panduranga_pilot` 迦多、`awang_foluoan` 阿旺、`pu_yingjia` 蒲应甲（待核）、`zheng_zhen` 郑震、`hasan_baghdadi` 白达哈散。

### 1. 林华 `lin_hua`

- 五维：航术 62 / 商才 18 / 武勇 66 / 学识 15 / 人望 28（`hang=62, shang=18, wu=66, xue=15, wang=28`）；无成长。
- `langs`：`minnan`。职事：`duogong` 2（月俸 120）；战位：`yazhen` 押阵，接舷领头。
- `niche`：`leg` 舵工，泉州进出航段（`quanzhou↔any`）视作高一级；`tendency` 乡土，1268 年前在船每月乡土倾向 +1（每轴上榜上限 8）；`foretell` 事件 `xinghua_falls_1276`，意气 ≥60 离队留口信。
- 港务钩子：泉州/闽南宋地语言匹配，兼任 `duogong` 在泉州航段有效品级 2→3（封顶 3）。`port_hook`：泉州·牙行，`bargain_10pct`（系缆、装卸牙佣议价），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；补先驱改 12），`vo_id: lin_hua_battle`，短句：「缆绳给我系紧，接舷时别松手。」；士气稳住一次。
- 史实 `fate`：1276 年秋辞船回兴化投军；1277 年陈瓒复兴化，在知军衙门被拖出处死。`fate_locks`：`{year:1277, month:3, event_id:"xinghua_falls_1276", mandatory:true}`；离队月另记 1276-10（二三月死讯取 3 月锁）。`exempt_skip_years = true`。

### 2. 何三蚝 `he_sanhao`

- 五维：航术 58 / 商才 10 / 武勇 45 / 学识 5 / 人望 20（`hang=58, shang=10, wu=45, xue=5, wang=20`）；成长：航术每年 +1，封顶 64。
- `langs`：`yue`。职事：`duogong` 1（月俸 60）；战位：`chihou` 斥候，潜水凿船、夜泅传信。
- `niche`：`leg` 舵工，广州进出航段（`any↔guangzhou`）视作高一级；`combat` 斥候位潜水，白刃失利折损 ×0.75；`climax` 崖山潮沟。
- 港务钩子：广州/粤宋地语言匹配，兼任 `duogong` 在广州港汊有效品级 1→2（封顶 3）。`port_hook`：广州·牙行/海口，`bargain_10pct`（引水、驳运议价），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱），`vo_id: he_sanhao_battle`，短句：「我下水。半刻不上来，你们砍缆走。」；斥候位另带白刃失利折损 ×0.75；士气稳住一次。
- 史实 `fate`：1278 年广州樵汲委托；1279 年二月崖山交粮后留外围，砍缆不及且意气 <60 时下水找哥哥，再未回来，否则战后回崖门种蚝。`fate_locks`：`{year:1279, month:2, event_id:"yashan_tide", mandatory:false}`；1278 樵汲可选事件 `he_sanhao_firewood`。`exempt_skip_years = true`。

### 3. 阎仲安 `yan_zhongan`

- 五维：航术 15 / 商才 40 / 武勇 25 / 学识 55 / 人望 30（`hang=15, shang=40, wu=25, xue=55, wang=30`）；无成长。
- `langs`：`mongol`、`han_north`。职事：`tongshi` 2、`zashi` 1（月俸 120、60）；战位：`[]`，不参战。
- `niche`：`tariff` 吏牍，已降元港口抽解战况倍率按 0.9 计，不与蒲家八折叠加。
- 港务钩子：北地/元治港口语言匹配，加吏牍设施匹配，兼任 `tongshi` 2→3、`zashi` 1→2（封顶 3）。`port_hook`：泉州（元治期）·市舶司，`customs_exempt`（吏牍递帖免检 1 次），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；不参战，不并入 `captain_power`），`vo_id: yan_zhongan_battle`，短句：「他们旗号乱了，是虚张。稳住，别先放箭。」；士气稳住一次。
- 史实 `fate`：泊庆元（明州）时北上回燕，此后无音信；数据窗口 1277-01 至 1279-12。`fate_locks`：`{year:1279, month:12, event_id:"yan_zhongan_return_yan", mandatory:false}`（史无确月，取窗口末月作离队锁，可留船）。`exempt_skip_years = true`。

### 4. 塔二郎、弥二郎 `tsushima_tajiro_yajiro`

- 五维：航术 60 / 商才 30 / 武勇 30 / 学识 25 / 人望 25（`hang=60, shang=30, wu=30, xue=25, wang=25`）；无成长。
- `langs`：`wa`、`koryo`。职事：`huozhang` 2、`tongshi` 1（月俸 120、60）；战位：`[]`，二人一格，任火长（弥二郎领航）或通事（塔二郎）二选一。
- `niche`：`leg` 火长，博多—耽罗航段（`hakata↔jeju`）视作高一级；`intel` 元使与高丽使团船期，1269–1274 年相关新闻提前一月。
- 港务钩子：日/高丽语言匹配，加对马海峡航段匹配，兼任 `huozhang` 2→3、`tongshi` 1→2（封顶 3）。`port_hook`：博多·蕃坊/牙行，`bargain_10pct`（倭语、高丽语通译议价），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；不参战，不并入 `captain_power`），`vo_id: tsushima_tajiro_yajiro_battle`，短句：弥二郎「左舷浪高，船头偏了！」塔二郎「按他说的转，别看对面。」；士气稳住一次。
- 史实 `fate`：1274 年十月回岛寻亲，此后在对马一带随海讨生活，卒年无考；三线通用高潮。`fate_locks`：`{year:1274, month:10, event_id:"tsushima_return_1274", mandatory:true}`；相关一次性事件 `tsushima_strait_night`。`exempt_skip_years = true`。

### 5. 对马小太郎 `tsushima_kotaro`

- 五维：航术 64 / 商才 10 / 武勇 48 / 学识 5 / 人望 18（`hang=64, shang=10, wu=48, xue=5, wang=18`）；成长：武勇每年 +1，封顶 60。
- `langs`：`wa`。职事：`duogong` 2（月俸 120）；战位：`chihou` 斥候，快船斥候、传令、夜航。
- `niche`：`combat` 斥候，弃战掷骰 +0.05（封顶 0.9）；`leg` 舵工，博多—耽罗航段（`hakata↔jeju`）视作高一级。
- 港务钩子：日地语言匹配，加对马海峡航段匹配，兼任 `duogong` 在博多—耽罗有效品级 2→3（封顶 3）。`port_hook`：博多·牙行，`bargain_10pct`（宗氏郎等本地门路），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱），`vo_id: tsushima_kotaro_battle`，短句：「敌船要逃，快船贴上去，别让它抢上风。」；斥候位带弃战掷骰 +0.05；士气稳住一次。
- 史实 `fate`：托博多船回对马寻亲，或留在船上；此后仍在对马郎等之列，生卒失载。`fate_locks`：`{year:1279, month:12, event_id:"tsushima_kotaro_home", mandatory:false}`（史无确年确月，取窗口末 1279-12 作选择锁，可留船）。`exempt_skip_years = true`。

### 6. 郑有淳 `jeong_yusun`

- 五维：航术 10 / 商才 25 / 武勇 10 / 学识 62 / 人望 30（`hang=10, shang=25, wu=10, xue=62, wang=30`）；成长：学识每年 +1，封顶 70。
- `langs`：`koryo`、`han_classical`。职事：`yiren` 2（折俸后月俸 60）；战位：`[]`，不参战。
- `niche`：`wage_discount` 二级医人月俸按一级 60；`goods` 耽罗买高丽参（`korean_ginseng`）减价 5%。
- 港务钩子：高丽语言匹配，加耽罗药市匹配，兼任 `yiren` 有效品级 2→3（封顶 3，月俸仍按 `wage_discount` 折一档）。`port_hook`：耽罗·药市/牙行，`bargain_5pct`（仅 `korean_ginseng`），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；不参战，不并入 `captain_power`），`vo_id: jeong_yusun_battle`，短句：「伤的先抬舱里，我带着药。别乱，乱了好得更慢。」；士气稳住一次。
- 史实 `fate`：1274 年上半年被签入东征军，或藏身留船；东征之后生死不明。`fate_locks`：`{year:1274, month:6, event_id:"jeong_levy", mandatory:false}`（上半年窗口取 6 月，可藏他）。`exempt_skip_years = true`。

### 7. 曾延 `zeng_yan`

- 五维：航术 25 / 商才 68 / 武勇 20 / 学识 46 / 人望 45（`hang=25, shang=68, wu=20, xue=46, wang=45`）；无成长。
- `langs`：`minnan`、`cham`。职事：`tongshi` 2、`zashi` 2（月俸 120、120）；战位：`[]`，不参战。
- `niche`：`lang` 占语，任通事在占城视作高一级（封顶三级）；`intel` 风闻巴鲁、甘娘、阿旺几时随番舶到占城。
- 港务钩子：占语/南洋语言匹配，加占城设施匹配，兼任 `tongshi` 在占城有效品级 2→3（封顶 3）。`port_hook`：占城·牙行，`bargain_10pct`（唐人中间人议价），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；不参战，不并入 `captain_power`），`vo_id: zeng_yan_battle`，短句：「占城潮退得快，敌船吃水深，等半刻再靠。」；士气稳住一次。
- 史实 `fate`：占城唐人中间人；1283 年领一批唐人逃出占城报信，后回泉州或再投占城。`fate_locks`：`{year:1283, month:12, event_id:"zeng_yan_champa_1283", mandatory:false}`（仅年份，取年末锁；在船窗口末为 1279-12）。`exempt_skip_years = true`。

### 8. 迦多 `kata_panduranga_pilot`

- 五维：航术 76 / 商才 15 / 武勇 50 / 学识 10 / 人望 20（`hang=76, shang=15, wu=50, xue=10, wang=20`）；无成长。
- `langs`：`cham`、`malay`。职事：`huozhang` 2（月俸 120）；战位：`chihou` 斥候，小艇夜袭、引水。
- `niche`：`leg` 火长，进出占城航段（`any↔champa`）视作高一级；`combat` 斥候，弃战掷骰 +0.05（封顶 0.9）。
- 港务钩子：占城/南洋语言匹配，加占城南海南段设施匹配，兼任 `huozhang` 在占城有效品级 2→3（封顶 3）。`port_hook`：占城·港口关津/引水，`customs_exempt`（熟潮路与关吏，免检 1 次），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱），`vo_id: kata_panduranga_pilot_battle`，短句：「这潮头我认得，跟着我的桨音走，别抢。」；斥候位带弃战掷骰 +0.05；士气稳住一次。
- 史实 `fate`：占城乱后回宾瞳龙，此后仍在南海做火长（后日谈 1283 年，窗口 1270-01 至 1279-12）。`fate_locks`：`{year:1283, month:12, event_id:"kata_panduranga_return", mandatory:false}`（仅年份，取年末锁）。`exempt_skip_years = true`。

### 9. 阿旺 `awang_foluoan`

- 五维：航术 32 / 商才 10 / 武勇 20 / 学识 8 / 人望 12（`hang=32, shang=10, wu=20, xue=8, wang=12`）；成长：航术每年 +6，封顶 76；武勇每年 +1，封顶 45。
- `langs`：`malay`。职事：`huozhang` 上限 3，入伙时 1 级、1279 年 2 级（月俸 60）；战位：`[]`，成长型火长。
- `niche`：`growth` 航术每年 +6，约 1277 年升火长二级、1281 年升三级，月俸随品级重算；巴鲁在船时另教射箭，武勇每年 +1。
- 港务钩子：马来语/南洋语言匹配，加占城到访设施匹配，兼任 `huozhang` 在占城/南洋有效品级 +1（封顶 3；按成长后品级取 min）。`port_hook`：占城·牙行，`bargain_10pct`（马来语、番舶引水出身；只在 7–9 月到访窗口可用），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；不参战，不并入 `captain_power`），`vo_id: awang_foluoan_battle`，短句：「别怕，这条水路我走过。听我报水深。」；士气稳住一次。
- 史实 `fate`：约 1277 年升火长二级，1281 年升三级；后回佛罗安，成一方火长。`fate_locks`：`{year:1281, month:12, event_id:"awang_growth_1281", mandatory:false}`（成长节点 1277、1281 仅年份，取年末；无强制离队锁，到访窗口为每年 7–9 月）。`exempt_skip_years = true`。

### 10. 蒲应甲 `pu_yingjia`

- 五维：航术 20 / 商才 60 / 武勇 15 / 学识 48 / 人望 30（`hang=20, shang=60, wu=15, xue=48, wang=30`）；无成长。
- `langs`：`minnan`、`malay`。职事：`tongshi` 2、`zongguan` 1（月俸 120、60）；战位：`[]`，负责议价，不擅海战。
- `niche`：`lang` 南海通语，任通事在占城视作高一级；`event_flag` 托番舶往渤泥一季，回来时带回麻漾，她也会早些露面。
- 港务钩子：马来语/南洋语言匹配，加占城设施匹配，兼任 `tongshi` 在占城有效品级 2→3（封顶 3）；在泉州蕃坊兼任 `zongguan` 1→2。`port_hook`：泉州蕃坊/占城·市舶司，`customs_exempt`（判院之子门路、南海通语，免检 1 次），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；数据标不擅海战，不并入 `captain_power`），`vo_id: pu_yingjia_battle`，短句：「船上账我算清了，这一仗打赢有赏，别先怯。」；士气稳住一次。
- 史实 `fate`：托番舶往渤泥讨回父亲货账，此后经营泉渤之间，年寿失载；数据窗口 1264-01 至 1268-12。`fate_locks`：`{year:1268, month:12, event_id:"pu_yingjia_boni", mandatory:false}`（窗口末月锁，可外出或留船）。`exempt_skip_years = true`。

### 11. 郑震 `zheng_zhen`

- 五维：航术 84 / 商才 25 / 武勇 35 / 学识 25 / 人望 35（`hang=84, shang=25, wu=35, xue=25, wang=35`）；无成长。
- `langs`：`minnan`、`tamil`。职事：`huozhang` 3、`duogong` 2（月俸 200、120）；战位：`chuanzhang` 护航船船长（P3 起）。
- `niche`：`tendency` 海路倾向；`teach` 意气 80 传授，离队后泉州—占城航段火长视作高一级；`intel` 替智力干挑番舶、蓝里针路。
- 港务钩子：泰米尔语/蕃商语言匹配，加泉州—占城航段匹配，兼任 `duogong` 在蕃商航段/泉州—占城有效品级 2→3（封顶 3）；`huozhang` 已是 3 级，`+1` 封顶后无增量。`port_hook`：泉州/占城·蕃坊牙行，`bargain_10pct`（泰米尔语、蓝里针路、挑番舶经验），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱），`vo_id: zheng_zhen_battle`，短句：「蓝里针路我跑过。敌船要往东，截它外舷。」；护航船长位另带水手白刃 ×1.10、风涛船体伤 ×0.95；士气稳住一次。
- 史实 `fate`：1280 年底下船；1281 年随杨庭璧出使马八儿，在锡兰劝元使改道，后事见《元史》，卒年失载。`fate_locks`：`{year:1280, month:12, event_id:"zheng_zhen_leave_1280", mandatory:false}`（1280 年底，取年末 12 月）。`exempt_skip_years = true`。

### 12. 白达哈散 `hasan_baghdadi`

- 五维：航术 10 / 商才 30 / 武勇 15 / 学识 68 / 人望 28（`hang=10, shang=30, wu=15, xue=68, wang=28`）；成长：学识每年 +1，封顶 75。
- `langs`：`arabic`、`persian`。职事：`yiren` 上限 3，入伙时 2 级、七年内到 3 级（月俸 120 → 200）；战位：`[]`，成长型医人。
- `niche`：`growth` 学识每年 +1，1268 年到 75 升医人三级，月俸 120 → 200；`event_flag` 会大食语，卡富尔放良时可代清净寺作证，省 200 打点。
- 港务钩子：阿拉伯语/波斯语/蕃商语言匹配，加泉州蕃坊设施匹配，兼任 `yiren` 在泉州蕃坊有效品级 2→3（封顶 3；1268 年学识 75 后本已 3 级，`+1` 封顶无增量）。`port_hook`：泉州蕃坊·药行，`bargain_10pct`（大食语、蕃坊医家议价），冷却 90 天。
- 海战钩子：`captain_power_add: 8`（无先驱；不参战，不并入 `captain_power`），`vo_id: hasan_baghdadi_battle`，短句：「伤药备好了，血止住就还能撑。别停手。」；士气稳住一次。
- 史实 `fate`：后元官征回回医去大都，或留船；若去大都，入广惠司。`fate_locks`：`{year:1278, month:12, event_id:"hasan_summon", mandatory:false}`（1278 年征召，仅年份，取年末锁，可留船）。`exempt_skip_years = true`。

---

## 三、回填验收清单

1. 12 名 `p1: true` 条目齐全，id 与人名和 `data/companions.json` 一致，五维五项无缺、`langs`/`niche` 逐条可追。
2. 每人至少一条 `duty_bonus`（有效品级 +1，封顶 3）与一条 `port_hook`（含 ports、facility、effect、cooldown_days=90）。
3. 每人一条 `combat_hook`（`captain_power_add` 为 8，补「先驱」后改 12；`morale_steady: true`；`vo_id` 唯一）。
4. 每人一条 `fate_locks`，`year`/`month`/`event_id`/`mandatory` 四键齐全；仅年份的 12 月锁已注明。
5. 12 人 `exempt_skip_years` 均为 `true`；`skip_years` 12% 年流失不作用于伙伴。
6. `SaveMigrationV5` 的 v4→v5 输出保留全部 v4 原键，`version=5`、`save_schema=5`，`companions_v5` 六键齐全；两次调用结果逐键相等。
