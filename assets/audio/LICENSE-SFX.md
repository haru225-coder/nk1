# 音效许可 / Sound-effect licenses

`assets/audio/` 下的 `.ogg` 分两类，许可不同。源文件与生成记录不入库，只提交游戏用的 ogg。

## 1. 程序合成

- `ui_click`、`ui_hover`、`ui_cancel`（木击）、`ui_no_money`（闷铜钱）、`melee_shout`（无词呐喊）：本机程序合成，随本仓源代码同用 MIT License（见仓库根目录 `LICENSE`）。

## 2. Stable Audio Open 1.0 生成

其余 `.ogg`（界面翻纸、过场磬钟、海航与天气、港口与城区环境、交易铜钱、海战、攻城与登岸、四段循环底声）由 Stability AI 的 **Stable Audio Open 1.0** 根据英文提示词生成，再经裁切、响度归一并转成 Vorbis。

- 模型：https://huggingface.co/stabilityai/stable-audio-open-1.0
- 许可：Stability AI Community License Agreement（全文见同目录 `STABLE-AUDIO-OPEN-LICENSE.md`，提示见 `NOTICE.txt`）
- 按该许可：输出归使用者（在适用法律允许的范围内）所有。若把这些音效用于商业产品，须在 https://stability.ai/community-license 登记；若你或关联方年收入超过 100 万美元，须另行向 Stability AI 申请企业许可。
- 分发本模型或以其制作的产品时，须保留上述协议副本，并在相关页面或说明里标明 **Powered by Stability AI**。

This Stability AI Model is licensed under the Stability AI Community License, Copyright © Stability AI Ltd. All Rights Reserved.

Powered by Stability AI — https://stability.ai
