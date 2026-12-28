# docs 索引

一份文档一行。标「历史稿」的是当时的快照，路径、行号可能已经不对，以各文件头部的声明为准。新增文档请在这里补一行；`python3 tools/check_docs_index.py --check` 核「docs 下已跟踪的 .md 都在这里、这里的链接都存在、不重复」（docs/GATES.md §四 CI 步骤）。

## 门禁与工程口径
- [GATES.md](GATES.md)：门禁总表，写每道判什么、红了什么样、`--json` 怎么机读（§一由 `tools/gates_md.py --write` 生成）；§五 写门禁生命周期（入册 / 必跑 / 自证 / 跟号，附两例事故）
- [开发笔记.md](开发笔记.md)：原根 README 的工程段落——门禁命令全表、海战调试键、船图管线、进度清单与已知坑（2026-10-22 根 README 改三语时迁来）
- [UI_AGENTS.md](UI_AGENTS.md)：NK1 UI 给人和 AI 的接法——token 表、命名与控件接入约定，写 UI 前与 docs/美术规范.md 一起读
- [侧车口径.md](侧车口径.md)：哪些 `.uid` / `.import` 必须入库、哪些不许带（`check_sidecars`）；含 w42 末段升格：wt5 (a)/(b) 恒等式 44/10/3 入册
- [人物原稿与上屏契约.md](人物原稿与上屏契约.md)：人物原稿与上屏字段的契约（`verify_story_data` Astra L1 段）
- [Main拆解台账.md](Main拆解台账.md)：`scripts/Main.gd` 往 `scripts/ui/` 拆的逐刀台账，含各簇行数、调用面、直读 Main.gd 的门禁、风险，以及下一刀候选
- [Main直读集探判语.md](Main直读集探判语.md)：Main 家族 14 枚直读 Main.gd 探判语稿——钉子 14 / 接扫 0 / 未定 0、枚枚行号 + raw vs stitched 判因子 + 判选 + 钉石激理由（w52-k3 出品、wave54-k3 入仓落档）
- [combat_realism_verify.md](combat_realism_verify.md)：写实海战冒烟探针 `tools/combat_realism_probe.gd` 怎么跑、怎么读：五块判据（风流 / 弹道装填 / 损伤浸水 / 接舷白刃 / 士气溃逃）、零节自检、剧情挂钩锚点「遇盗 → 开战 → 夺船 → 回写」、已知缺陷（lane combat10）
- [性能基线.md](性能基线.md)：`tools/perf_baseline.gd` 帧时 / 峰值内存 / 启动到可玩基线与软档阈值（本仓首份性能口径，只 warn 不 fail；`tools/perf_baseline.py` 接 `REGISTRY` tier=no）
- [存档迁移矩阵.md](存档迁移矩阵.md)：`save_schema 3` 的迁移路径矩阵（起始版本 × 路径 × 结果 / 丢哪些字段），v1→v2→v3 关键字段（船 / 水粮 / 旗 / 玉湖事件 / 已识）过链断言归 `save_migrate_probe`（lane w20-c9）
- [story断言覆盖.md](story断言覆盖.md)：`tools/godot_story_check.gd` 断言覆盖普查账（结局面 × 断言 / news 26 条 / 过场 / scenes 104 幕 / round-trip 字段账）与 5 支 `_c6_*` 补白清单（lane w20-c6，wave22-h2 落地）
- [工程遗留收束_2026-10-03.md](工程遗留收束_2026-10-03.md)：三件工程遗留逐件落地——`CharacterArt.TIER_ORDER` 名册接线成真消费者、`CombatDirector.OUTCOMES/STORY_KEYS` 战果常量接独立探针、GATES §12 抄入 PortBeats 注册时序结论（lane w23-a10）
- [截图道共用自检_2026-10-03.md](截图道共用自检_2026-10-03.md)：`shot_gate.start_tree_probe` / `check_fields` 共用面（被测树 Parse Error 由 900 s 慢红改秒级 rc=1 + 中文原因行），接入首 3 支探针 + Parse Error 注入反向自证（剩 22+1 支未接照 §四表，lane w23-a9）
- [AG2-1纹理基线快照_2026-10-03.md](AG2-1纹理基线快照_2026-10-03.md)：资产总量与导入产物口径快照（377 件 / 196 MB、VRAM 压缩恰 1 张、栅格图源 254 张尺寸分布），机械前置零拍板（lane w23-a3）
- [DOC3-2合成链rehearsal_2026-10-03.md](DOC3-2合成链rehearsal_2026-10-03.md)：bg_customs_room 青花罐改龙泉粉青素面合成链（fix_bg_customs_jar.py → import → check_assets）rehearsal 记录，ls / stat 级零改动预演（lane w23-a3）
- [DOC3-3验收链预演_2026-10-03.md](DOC3-3验收链预演_2026-10-03.md)：三张必重出图（bg_zhangzhou / bg_quanzhou_ledger / cs_quanzhou_fanfang）入库路线与验收脚本链预演（本机无生图模型 / GPU，只排路线；lane w23-a3）
- [视听3D与五城鸟瞰坊市升级留痕_2026-12-28.md](视听3D与五城鸟瞰坊市升级留痕_2026-12-28.md)：2026-12-27 至 12-28 海图 S1–S4 + AB 地平线、2026 真 3D 物理海疆与亲航双轨接入、南宋五城鸟瞰坊市（泉州/兴化/广州/温州/博多）全量升级变更清册、回归台账与入库检查清单（基准 `3018ace3`，已随 `3789b6f5` 入库）

## 玩法与系统设计
- [待策划拍板清单_2026-09-28.md](待策划拍板清单_2026-09-28.md)：各 lane 散落的「待策划定」汇总成一张表（出处行号 / 选项 / 影响面 / 默认建议 / 不拍板的后果），只汇总不拍板（lane decide1）
- [待策划拍板清单_2026-10-02.md](待策划拍板清单_2026-10-02.md)：09-28 清单未决条目 + wave19 / wave20 各 lane brief「遗留 / 待议 / 待拍板」的收口（含 wave19 的题签船名 / 过场自检升 must / WorldMap 岸线 / 海图札记上限 / 史实三处等），按「卡着代码数据 / 门禁口径 / 文案美术 / 纯记录」四档，每条带出处（lane + commit + 文件:行），只汇总不拍板（lane w20-b7）
- [待策划拍板清单_2026-10-03.md](待策划拍板清单_2026-10-03.md)：wave24–26 各片「交主控 / 待拍板」新项聚合（V0928-9 海寇出画尾巴、G1014 跨港拍、旅店「候 N 日」跨窗叙事、Char* 双件、契约不可自核段、截图道确不接名单），附道数 / 支数口径对账（一键十七步、截图 25 支），只汇总不拍板（lane w26-k10）
- [待策划拍板清单_2026-10-05.md](待策划拍板清单_2026-10-05.md)：wave92-k5 裁定呈牒七案聚合——人判三项（stash 三轨 / B 类 32 支 / w53-15/17 定性含坊字笔 6b4a7f2）主表汇编＋工程四档（误植标注 / 10 钉次批 / C 格修法 / 殓白单补书）挂靠区，旧三份快照不复述，只汇总不拍板（lane w92-k5）
- [契约目的地与被围港_2026-10-03.md](契约目的地与被围港_2026-10-03.md)：V0928-1①② + V0928-5① 取证（拍板输入，不拍板）——委办开单不看战况坐实：被围 / 封港当月被开成正式委办目的地 5 单复现 + codex late_defection 11 条全表（lane w23-a8）
- [复刻设计_大航海时代标准.md](复刻设计_大航海时代标准.md)：总设计，经济、航海、舰队、剧情结构，数值依据
- [海图重制设计_2026-09-25.md](海图重制设计_2026-09-25.md)：全屏海图 / 舆图重制
- [市舶验引与牙行抽解.md](市舶验引与牙行抽解.md)：验引与牙行抽解两笔税的口径（lane ea3）
- [关注映射表_2026-10-03.md](关注映射表_2026-10-03.md)：EA9-1 机械前置——逐港逐月「无引出港线 N = 50 / 缉私倍率」映射表（14 港 × 288 月），A 案货引卡文案材料（不改代码 / data，lane w23-a6；wave24-b4 起复算 `python3 tools/ea9_attention_calc.py`）
- [关注文案候选_2026-10-03.md](关注文案候选_2026-10-03.md)：EA9-2 材料——五处关注隐性增减的候选文案五句（宋白话口径、零落地，配映射表供拍板，lane w23-a6）
- [塞钱探针骨架_2026-10-03.md](塞钱探针骨架_2026-10-03.md)：无引塞钱探针 `tools/qa_bribe_probe.gd` 骨架——港月 × 战况 × 杂事 × 职衔四维 48 格实测对照表（断言全注掉只打印，EA6-1 机械前置，拍板后开断应收编成正式门禁，lane w23-a5）
- [通市三案对照表_2026-10-03.md](通市三案对照表_2026-10-03.md)：通事议价三案（A 维持 / B 只压买价侧 / C 压月俸或压 interpreter_edge）对照材料——1 级触封顶而 2/3 级边际收益为零的修复方案各带代价，零断言改动、不推优（lane w23-a2，EA2-1 机械前置）
- [南洋预归类_2026-10-03.md](南洋预归类_2026-10-03.md)：SEQ3-1 机械前置——南洋相关条目 16 处上屏落点预归类与回退锁词条草案（全打「拟」字零落地，拍板后由文案片一刀切齐，lane w23-a4）
- [无引贿赂定额对照表.md](无引贿赂定额对照表.md)：无引出港塞钱与验引抽解的对照（lane ea6）
- [伙伴系统决策包_2026-09-27.md](伙伴系统决策包_2026-09-27.md)：伙伴系统选项，待 Snow 拍板
- [伙伴系统设计_草案_2026-09-26.md](伙伴系统设计_草案_2026-09-26.md)：伙伴系统草案原件（40 人，§7.2 六问待拍），09-28 入库；**草案，未拍板，勿照此实现**。它和决策包有三处相反：另起 autoload、意气值、五维接玩法。配套名单 [roster_draft.json](伙伴系统设计_草案_roster_draft_2026-09-26.json) 放在 docs/，不进 data/
- [伙伴系统_草案与决策包对题表_2026-09-28.md](伙伴系统_草案与决策包对题表_2026-09-28.md)：草案六问和决策包 D1–D6 逐题对照（重叠、矛盾、各自推荐、拟定）；另列 8 位日后才出名的边缘人物收不收，以及 `Crew.hired` 改成只存 id 的实测改动面（伙伴 P0 前置）
- [伙伴系统拍板包_2026-10-04.md](伙伴系统拍板包_2026-10-04.md)：开放项逐条 2–3 方案给 Snow 点选（12 条，每条带规则 / 玩家所见 / `文件:行` / 推荐与理由）；数据 `data/companions.json` + 守卫 `tools/check_companions.py` 的字段两档依据见 §〇（lane w64-k1）
- [伙伴系统人设与立绘规格_P1_2026-10-04.md](伙伴系统人设与立绘规格_P1_2026-10-04.md)：P1 十六人的人设定稿（性格 / 待人 / 口吻口癖 / 在意 / 忌讳 / 与主角张力）+ 三句口吻样本 + 立绘规格（构图 / 白描 / 环境与光 / 表情）+ 中英生图提示词；§〇 是立绘槽位总规格（512×640 · `assets/portraits/<id>.png` · `portrait_status`）
- [伙伴系统立绘生图清单_P1_2026-10-04.md](伙伴系统立绘生图清单_P1_2026-10-04.md)：上文的可复制版——16 条中英生图提示词逐条排开，供逐张生图用
- [英文批次立绘与三张背景接线_2026-10-05.md](英文批次立绘与三张背景接线_2026-10-05.md)：29 张 `<id>_en.png`（companions.json 在册伙伴的英文版立绘）+ bg_sea_cabin / bg_porcelain_kiln / bg_lacquer_workshop 的接线总账与 SoR——§三实名名册由 `check_assets.py` §6 守护；运行时接线方案（`portrait_en` 字段、背景槽位）是 Snow 待拍板项（lane portrait-wiring）
- [十三年空洞_设计方案_2026-09-04.md](十三年空洞_设计方案_2026-09-04.md)：1256–1268 中段空洞诊断与方案（纸面）
- [坐地关系_P2设计_2026-09-05.md](坐地关系_P2设计_2026-09-05.md)：坐地关系 P2（P2-0 已落地，其余纸面；行号钉旧提交）
- [终局系统化_2026-09-04.md](终局系统化_2026-09-04.md)：终局拆成系统与事件，不做线性幕串
- [port_hotspot_qz_houzhu.md](port_hotspot_qz_houzhu.md)：后渚码头场景热区试点设计——五处淡墨点 / 右侧短讯层 / 旧工席名单回退，含 8 行玩法、分层与复用规则
- [districts.md](districts.md)：城中各处数据契约（data/districts.json）、交互类型与存档、给别的港补城区时只加 JSON 和图
- [泉州鸟瞰坊市MVP设计_2026-12-27.md](泉州鸟瞰坊市MVP设计_2026-12-27.md)：南宋版图「大地图 + 整城鸟瞰坊市」重构边界与泉州垂直切片 MVP 设计（含双轨门禁兜底、BFS 路网移动、灰盒占位与 F9 坐标校准、预留 `time_slot` 的确定性 NPC 调度、M1–M5 分步实施清单）
- [scenes/INDEX.md](scenes/INDEX.md)：场景稿目录
- [scenes/_shared_notes.md](scenes/_shared_notes.md)：二十份场景稿共用约定（画风、尺寸、热区与短讯规则；写给生图和实现，不上屏）
- [scenes/NK1-场景设计稿-20份.md](scenes/NK1-场景设计稿-20份.md)：场景稿 01–20 合订（含索引与共用约定），方便一次带走或按分册粘贴提示词
- [scenes/01-qz_shibo-市舶司东廊.md](scenes/01-qz_shibo-市舶司东廊.md)：场景稿 01，市舶司东廊
- [scenes/02-qz_fanfang-蕃坊石巷.md](scenes/02-qz_fanfang-蕃坊石巷.md)：场景稿 02，蕃坊石巷
- [scenes/03-qz_kaiyuan-开元寺双塔.md](scenes/03-qz_kaiyuan-开元寺双塔.md)：场景稿 03，开元寺双塔
- [scenes/04-qz_jubao-聚宝街.md](scenes/04-qz_jubao-聚宝街.md)：场景稿 04，聚宝街
- [scenes/05-qz_tafang-塌房.md](scenes/05-qz_tafang-塌房.md)：场景稿 05，塌房
- [scenes/06-qz_citong-刺桐巷茶坊.md](scenes/06-qz_citong-刺桐巷茶坊.md)：场景稿 06，刺桐巷茶坊
- [scenes/07-xh_hanjiang-涵江渡.md](scenes/07-xh_hanjiang-涵江渡.md)：场景稿 07，涵江渡
- [scenes/08-xh_mulan-木兰陂.md](scenes/08-xh_mulan-木兰陂.md)：场景稿 08，木兰陂
- [scenes/09-xh_yamen-军衙仪门.md](scenes/09-xh_yamen-军衙仪门.md)：场景稿 09，军衙仪门
- [scenes/10-gz_fuxu-扶胥码头.md](scenes/10-gz_fuxu-扶胥码头.md)：场景稿 10，扶胥码头
- [scenes/11-gz_nanhai-南海神庙.md](scenes/11-gz_nanhai-南海神庙.md)：场景稿 11，南海神庙
- [scenes/12-gz_xiang-香药市.md](scenes/12-gz_xiang-香药市.md)：场景稿 12，香药市
- [scenes/13-gz_yard-广船坞.md](scenes/13-gz_yard-广船坞.md)：场景稿 13，广船坞
- [scenes/14-gz_fanfang-蕃坊石巷.md](scenes/14-gz_fanfang-蕃坊石巷.md)：场景稿 14，蕃坊石巷（广州）
- [scenes/15-hk_tobo-唐房街.md](scenes/15-hk_tobo-唐房街.md)：场景稿 15，唐房街
- [scenes/16-hk_oki-博多滨.md](scenes/16-hk_oki-博多滨.md)：场景稿 16，博多滨
- [scenes/17-hk_dazaifu-大宰府门.md](scenes/17-hk_dazaifu-大宰府门.md)：场景稿 17，大宰府门
- [scenes/18-wz_shuomen-朔门码头.md](scenes/18-wz_shuomen-朔门码头.md)：场景稿 18，朔门码头
- [scenes/19-wz_lacquer-漆坊.md](scenes/19-wz_lacquer-漆坊.md)：场景稿 19，漆坊
- [scenes/20-wz_jiangxin-江心屿.md](scenes/20-wz_jiangxin-江心屿.md)：场景稿 20，江心屿
- [scenes/21-qz_qingjing-清净寺门楼.md](scenes/21-qz_qingjing-清净寺门楼.md)：场景稿 21，清净寺门楼
- [scenes/22-hk_naya-纳屋.md](scenes/22-hk_naya-纳屋.md)：场景稿 22，纳屋
- [scenes/23-wz_academy-永嘉书院.md](scenes/23-wz_academy-永嘉书院.md)：场景稿 23，永嘉书院
- [scenes/24-wz_tea-茶坊.md](scenes/24-wz_tea-茶坊.md)：场景稿 24，茶坊
- [scenes/25-gz_shibo-市舶司廊.md](scenes/25-gz_shibo-市舶司廊.md)：场景稿 25，市舶司廊
- [scenes/26-qz_bang-贡院榜墙.md](scenes/26-qz_bang-贡院榜墙.md)：场景稿 26，贡院榜墙
- [scenes/27-qz_spice-香料牙巷.md](scenes/27-qz_spice-香料牙巷.md)：场景稿 27，泉州香料牙巷
- [scenes/28-xh_market-城南坊市.md](scenes/28-xh_market-城南坊市.md)：场景稿 28，兴化城南坊市
- [scenes/29-gz_haishan-海山楼.md](scenes/29-gz_haishan-海山楼.md)：场景稿 29，广州海山楼
- [scenes/30-gz_dan-珠江蛋排.md](scenes/30-gz_dan-珠江蛋排.md)：场景稿 30，广州珠江蛋排
- [scenes/31-qz_shunji-顺济宫.md](scenes/31-qz_shunji-顺济宫.md)：场景稿 31，泉州顺济宫
- [scenes/32-hk_hako-箱崎宫.md](scenes/32-hk_hako-箱崎宫.md)：场景稿 32，博多箱崎宫
- [scenes/33-wz_ferry-瓯江渡.md](scenes/33-wz_ferry-瓯江渡.md)：场景稿 33，瓯江渡
- [scenes/34-wz_shop-漆器铺.md](scenes/34-wz_shop-漆器铺.md)：场景稿 34，温州漆器铺
- [scenes/35-qz_jiuri-九日山祈风.md](scenes/35-qz_jiuri-九日山祈风.md)：场景稿 35，九日山祈风
- [scenes/36-wz_shibo-市舶务.md](scenes/36-wz_shibo-市舶务.md)：场景稿 36，市舶务
- [scenes/37-xh_meizhou-湄洲渡.md](scenes/37-xh_meizhou-湄洲渡.md)：场景稿 37，兴化湄洲渡
- [scenes/38-xh_yuhu-玉湖坊门.md](scenes/38-xh_yuhu-玉湖坊门.md)：场景稿 38，兴化玉湖坊门
- [scenes/39-qz_anping-安平桥.md](scenes/39-qz_anping-安平桥.md)：场景稿 39，安平桥
- [scenes/40-hk_joten-承天寺.md](scenes/40-hk_joten-承天寺.md)：场景稿 40，博多承天寺
- [scenes/41-qz_kiln-磁灶窑.md](scenes/41-qz_kiln-磁灶窑.md)：场景稿 41，磁灶窑
- [scenes/42-xh_academy-兴化军学.md](scenes/42-xh_academy-兴化军学.md)：场景稿 42，兴化军学
- [scenes/43-wz_market-永嘉市.md](scenes/43-wz_market-永嘉市.md)：场景稿 43，永嘉市
- [scenes/44-xh_gate-东门瓮城.md](scenes/44-xh_gate-东门瓮城.md)：场景稿 44，东门瓮城
- [scenes/45-xh_guanghua-广化寺.md](scenes/45-xh_guanghua-广化寺.md)：场景稿 45，广化寺
- [scenes/46-gz_xue-州学宫.md](scenes/46-gz_xue-州学宫.md)：场景稿 46，州学宫
- [scenes/47-gz_liurong-净慧寺花塔.md](scenes/47-gz_liurong-净慧寺花塔.md)：场景稿 47，净慧寺花塔
- [scenes/48-qz_luoyang-洛阳桥.md](scenes/48-qz_luoyang-洛阳桥.md)：场景稿 48，洛阳桥
- [scenes/49-hk_kushida-栉田社.md](scenes/49-hk_kushida-栉田社.md)：场景稿 49，栉田社
- [scenes/50-xh_lychee-荔枝林.md](scenes/50-xh_lychee-荔枝林.md)：场景稿 50，荔枝林
- [scenes/51-xh_wine-官酒库.md](scenes/51-xh_wine-官酒库.md)：场景稿 51，官酒库
- [scenes/52-xh_bang-贡院榜墙.md](scenes/52-xh_bang-贡院榜墙.md)：场景稿 52，贡院榜墙（兴化）
- [scenes/53-gz_bang-贡院榜墙.md](scenes/53-gz_bang-贡院榜墙.md)：场景稿 53，贡院榜墙（广州）
- [scenes/54-wz_bang-州学榜墙.md](scenes/54-wz_bang-州学榜墙.md)：场景稿 54，州学榜墙
- [scenes/55-gz_tea-西城茶坊.md](scenes/55-gz_tea-西城茶坊.md)：场景稿 55，西城茶坊
- [scenes/56-gz_tafang-河南塌房.md](scenes/56-gz_tafang-河南塌房.md)：场景稿 56，河南塌房
- [scenes/57-hk_ichi-滨市.md](scenes/57-hk_ichi-滨市.md)：场景稿 57，滨市
- [scenes/58-hk_cha-禅院茶室.md](scenes/58-hk_cha-禅院茶室.md)：场景稿 58，禅院茶室
- [scenes/59-wz_citrus-柑园.md](scenes/59-wz_citrus-柑园.md)：场景稿 59，柑园
- [scenes/60-gz_suxin-素馨小铺.md](scenes/60-gz_suxin-素馨小铺.md)：场景稿 60，素馨小铺
- [scenes/61-xh_paper-书坊.md](scenes/61-xh_paper-书坊.md)：场景稿 61，书坊
- [scenes/62-hk_kaji-锻冶场.md](scenes/62-hk_kaji-锻冶场.md)：场景稿 62，锻冶场
- [scenes/63-hk_shoni-少贰馆.md](scenes/63-hk_shoni-少贰馆.md)：场景稿 63，少贰馆
- [scenes/64-wz_huagai-华盖山亭.md](scenes/64-wz_huagai-华盖山亭.md)：场景稿 64，华盖山亭
- [scenes/65-hk_ogi-扇屋.md](scenes/65-hk_ogi-扇屋.md)：场景稿 65，扇屋
- [scenes/66-hk_mikasa-御笠川桥.md](scenes/66-hk_mikasa-御笠川桥.md)：场景稿 66，御笠川桥
- [scenes/67-xh_smith-铁作.md](scenes/67-xh_smith-铁作.md)：场景稿 67，兴化铁作
- [scenes/68-xh_chenghuang-城隍庙.md](scenes/68-xh_chenghuang-城隍庙.md)：场景稿 68，兴化城隍庙
- [scenes/69-wz_tafang-江边塌房.md](scenes/69-wz_tafang-江边塌房.md)：场景稿 69，温州江边塌房
- [scenes/70-wz_mochi-河边小卖.md](scenes/70-wz_mochi-河边小卖.md)：场景稿 70，温州河边小卖
- [scenes/71-qz_houzhu-后渚码头.md](scenes/71-qz_houzhu-后渚码头.md)：场景稿 71，泉州后渚码头
- [balance_w57.md](balance_w57.md)：按货市场深浅（lane bal2，goods.json depth_mul 二十九货逐条史由、改前改后 simulate_run 对照、砂金/宋钱期望）
- [npc_cast.md](npc_cast.md)：城中七条常客 NPC 链（身份、旧事、到访顺序、分支收益、flags），与 `data/npcs.json`、`data/districts.json` 对照
- [节令需求与季节行情.md](节令需求与季节行情.md)：Economy 季节需求（节令）行情层——月×货倍数表、price_at_rate 乘 seasonal_mul、Song-era 节令依据
- [牙人赊销.md](牙人赊销.md)：牙人赊销 receivable——锁价贴水、两月到期、按笔定骰倒账、与蕃商赊贷/委办/季节行情互不相扰（lane sim4）
## 剧情与史料
- [陈文龙史料调研_2026-09-04.md](陈文龙史料调研_2026-09-04.md)：主角史实底稿，年代、人名、地名以此为准
- [宋金元史实与名胜资料.md](宋金元史实与名胜资料.md)：宋金元建筑、服饰、港口名胜的视觉口径与生图提示（城区各处与后续港区底图以此为准）
- [史实核对_兴化1277与底图穿帮_2026-09-26.md](史实核对_兴化1277与底图穿帮_2026-09-26.md)：「岸上的根」年号与兴化 1277 年表的两路考证，以及底图穿帮清单（-54）
- [史实复核_人物志月份_2026-10-01.md](史实复核_人物志月份_2026-10-01.md)：人物志按纪年段落键 11 处逐条查《宋史》《元史》原典（维基文库），只改有出处支持的、查不到保留原值（lane w19-g12）
- [史实复核_人物志月份_2026-10-02.md](史实复核_人物志月份_2026-10-02.md)：g12 标「待拍板，不改」的三处遗弃 + 查不动的两条（陈瓚输财 / 侍御史起用）逐条给出处或记查不到（lane w20-b6）
- [剧情打磨_序章与终局_2026-09-04.md](剧情打磨_序章与终局_2026-09-04.md)：序章校勘、历史压力时间轴、终局设计
- [终局幕本_2026-09-04.md](终局幕本_2026-09-04.md)：终局逐幕文本（已降级为台词素材库）
- [角色设定集.md](角色设定集.md)：全部人物的身份、属性、小传、台词（权威数据在 `data/characters.json`）
- [过场分镜.md](过场分镜.md)：过场画面、字幕、节奏（`data/cutscenes.json`）
- [P7-剧情闭环-任务书.md](P7-剧情闭环-任务书.md)：P7 剧情闭环任务书（云端 21ce 线，本仓库未并入部分见头注）
- [P7-纪事与终章.md](P7-纪事与终章.md)：P7 纪事与终章
- [P7留档评估_2026-09-25.md](P7留档评估_2026-09-25.md)：云端两套 P7 留档，接哪些、留哪些
- [欠债跳年通告留档_2026-10-03.md](欠债跳年通告留档_2026-10-03.md)：欠债跳 3 年通告序列全量留档 + verify_economy 放宽草样 diff（不合入）+ 候一日压月初 / 旅店一钮跨窗两探针复现档（IZ2-3① + V0928-3① 复合取证，before 材料，lane w23-a7）
- [V0928-6涉及人物清单_2026-10-03.md](V0928-6涉及人物清单_2026-10-03.md)：V0928-6① 涉及人物清单快照——A 案要先补 `died_ym` 的人物逐条（死讯段键 → 卒年现落差 → 拟改值，机械前置不拍板，lane w23-a3）

## 美术与资产
- [美术规范.md](美术规范.md)：UI 层「绢本墨笔」规范，主题、控件、贴图
- [资产生成提示词_2026-09-14.md](资产生成提示词_2026-09-14.md)：背景 / 结局图的生图提示词与风格基座（部分句子会带出后代物，见下条 §五）
- [资产史实待修_2026-09-27.md](资产史实待修_2026-09-27.md)：69 张图的时代错误盘点；§八为逐条台账（证据、严重度、自动修 / 必须重出、重出提示词）；§九为算盘口径决策包（待策划定）
- [资产重出工单.md](资产重出工单.md)：必须重出的 3 张图的待办单（文件 / 问题 / 提示词 / 依赖）
- [VisionStage待补工单.md](VisionStage待补工单.md)：市舶纪事展示台待补三项的判定（泥金角花已程序落地）和两条必须出图项（手绘炮焰 / 水花序列帧、绢本海图底）的规格 / 提示词 / 用处 / 依赖（lane vs1）
- [立绘生成提示词_2026-09-25.md](立绘生成提示词_2026-09-25.md)：人物立绘提示词（历史台账）
- [V0928-8哨船首轮200局细分布_2026-10-03.md](V0928-8哨船首轮200局细分布_2026-10-03.md)：V0928-8① 三艘哨船首轮齐射 200 局细分布（照 `_v0928_crew_difficulty` 原样放大、同种子段可对账；机械前置，lane w23-a3）
- [配音许可_VoxCPM2.md](配音许可_VoxCPM2.md)：`assets/audio/vo/` 台词音频由 VoxCPM2（OpenBMB，Apache-2.0）合成，非真人录音；`catalog.json` 是上屏原文对照表

## 历史稿与审计
- [云端优先合并台账_2026-09-25.md](云端优先合并台账_2026-09-25.md)：2026-09-25 云端 / 本地合并台账（历史稿，路径与环境备忘指 09-25 的 Mac 旧机，见头注）
- [nk-1双线融合方案_2026-09-03.md](nk-1双线融合方案_2026-09-03.md)：双线融合分析（历史稿，指 09-03 两棵旧树）
- [审计-2026-09-23-全量.md](审计-2026-09-23-全量.md)：2026-09-23 全量审计（基线 993edc1）
- [审计-全量-2026-09-23.md](审计-全量-2026-09-23.md)：2026-09-23 全量审计另一份（基线 993edc1）
- [审计-wave19-2026-10-02.md](审计-wave19-2026-10-02.md)：2026-10-02 wave19 独立复核（区间 `8c794e6..4bafe23` 20 笔；lane w20-b8）
- [截图门禁稳定性.md](截图门禁稳定性.md)：截图门禁 25 支连跑两遍的普查；两轮主跑 + 两轮复跑，逐支比 rc / error / SCRIPT ERROR / checks / 分支（lane w20-c7）
- [警告与静默失败普查.md](警告与静默失败普查.md)：`scripts/**` + `tools/**` 已跟踪 `.gd`（83 个文件，不含 addons）的警告与静默失败普查，按风险分档记可改项（lane w20-c5）
- [文档口径漂移.md](文档口径漂移.md)：`docs/*.md` 里出现的数字 / 口径（门禁条数、探针支数、表长、版本号、schema 版本、路径、常量）与代码 / 数据逐份对账（lane w20-c8）
- [死代码普查.md](死代码普查.md)：`tools/` 与 `scripts/` 死代码普查（零引用函数 / 常量三档：已删 7 处、疑似待拍板 20 组、门禁与运行时入口勿动；lane w20-c4，疑似 20 组逐组取证与可删清单 §四 lane w21-d12）
- [仓务清册_2026-10-03.md](仓务清册_2026-10-03.md)：未跟踪件逐件判归 + 分支 / worktree 清册 + wave23 各片新档索引指派 + 建议动作清单（只报不删，lane w23-a11）
- [wave23重落审计_2026-10-03.md](wave23重落审计_2026-10-03.md)：wave23 十二笔落地对抗审计——blob 逐字节等价、干净树复跑、三对抗点变钉，主台 30 笔与 COORDINATION 台账对账（Ops 片只报不改，lane w23-a0ops + wave22 三笔重落在 h 面里收账；wave24-b4 补挂索引并扫本机路径）
- [wave24审计_2026-10-03.md](wave24审计_2026-10-03.md)：wave23 十二片 + wave22 h1/h8 落地对抗审计——六片归属路径 blob 哈希等价 / 干净树 19 道门禁两红皆历史已知 / 三笔断言类实跑变异判红（lane w24-b7）

- [combat_realism_design.md](combat_realism_design.md) / [combat_phases_schema.md](combat_phases_schema.md)：海战写实设计与三份数据契约（阶段 / 兵器 / 海况；lane combat01）
- [ship_seagoing_vfx.md](ship_seagoing_vfx.md)：出海福船观感与命中手感——船身着装 shader、航迹、炮口焰 / 甲板颤，截图探针 `tools/ship_vfx_probe.gd`（lane combat-ship-vfx）

## Wave 1 大升级设计稿
- [companion_p1_backfill_spec.md](companion_p1_backfill_spec.md)：伙伴双层结构 P1 12 人五维、港务/海战钩子与史实命运回填规范
- [wave1_narrative_rewrite_draft.md](wave1_narrative_rewrite_draft.md)：序章 31 幕精炼重写与第 3、4 章扩写草稿及待补录配音清单

## 协调台账（repo 外，不在 git 里）
下面两份在简报目录 `/workspace/nk1-agent-briefs/`，不随仓库分发，只写路径、不写链接，`check_docs_index` 不核它们。
- `/workspace/nk1-agent-briefs/COORDINATION.md`：lane 协调台账正本（规矩、简报头部模板、各 lane SETTLED 行；只追加，过时的事实标注更正时间）
- `/workspace/nk1-agent-briefs/COORDINATION_INDEX.md`：上面台账的结构化索引（按 lane 一行：commit / 结果 / 待议闭并开 / 门禁；未闭合待议总表；协调者结论），lane cr2 起建
