# 路人不骂你，改夸你

**NPC Insults to Compliments** · GTA VI 故事模式 · [English](README.md) · [下载](https://github.com/GrandBirdWatch/npc-insults-to-compliments/releases) · [更新说明](docs/releases/v0.2.5.md)

> **“好漂亮的车！你真有品味！”**
>
> ——刚被你从驾驶座上拽下来的车主

在 GTA VI 自由活动时，原本要骂你的路人和司机可能会改口夸你、谢你，甚至跟你表白。所有台词都取自说话人自己的游戏原声。模组只改语音，照样有人会追着你打。

<img src="thankyou!.jpg" alt="玩家一脚踹上敞篷车的车头，游客却说“等等，真的吗？谢谢你！”" width="560">

## 安装

需要 Windows x64、GTA VI **1.0.2.1** 故事模式和安装在游戏目录外的 [VISE](https://github.com/letilav0/VISE/releases)。三种加载器共用一个插件。

| 加载器 | 最低 VISE 版本 | 选择同时包含以下文件的目录 |
| --- | --- | --- |
| [VODKA](https://github.com/skuza-oss/vodka) | 0.9.5 | `vodka.exe` 和 `vise_core.dll` |
| 原生 Larp More Better 0.9.1 | 1.1.0 | `larp.exe` 和 `vise_core.dll` |
| Tequila Native PC | 1.1.0 | `tequila.exe` 和 `vise_core.dll` |

1. 从 [Releases](https://github.com/GrandBirdWatch/npc-insults-to-compliments/releases) 下载 **NPC-Insults-to-Compliments-0.2.5-Windows-x64.zip**，或从 [Actions](https://github.com/GrandBirdWatch/npc-insults-to-compliments/actions/workflows/checks.yml) 最近一次成功构建的附件里取出这个 ZIP。将它完整解压到游戏和外置加载器目录以外。
2. 保持游戏运行，双击 **Install NPC Insults to Compliments.cmd**，按上表选择外置加载器根目录。不要选 Tequila 的 `native` 或 LMB 的 `bin` 子目录。升级时沿用已有插件文件名，包括旧版的 `LoveNPC.asi`。
3. 当前 VISE 会话已启用 `enable_plugin_watch = true` 时，插件会按文件变化独立热载。否则只定向重载此插件。如两种方式均不可用，保留当前版本。
4. 在外置加载器的 `vise.log` 中确认当前会话出现新的 `NPC Insults to Compliments 0.2.5 ready` 和 `scope=free-roam`。版本号相同时，还要比对已载入的副本与新成品。文件校验只确认磁盘版本。

同一目录只保留一个活动 ASI。若需回退，先把当前文件改名为不以 `.asi` 结尾的备份，再将旧备份恢复到原文件名，重新热加载并核对日志。

## 快捷键

| 快捷键 | 功能 | 默认值 |
| --- | --- | --- |
| Ctrl + F7 | 切换友好语音和原版语音 | 友好语音 |
| Ctrl + F8 | 在 `vise.log` 记录语音替换详情 | 关闭 |

## 回复怎么选

先按原声类别选择几组友好回应，再从同一声线中选取经过字幕筛选的录音。原句文字不参与触发。

| 原反应 | 优先回复 |
| --- | --- |
| 路怒与交通冲突 | 夸车、夸人、道谢 |
| 回骂与反驳 | 亲昵、夸人、道谢 |
| 拒绝与驱赶 | 亲昵、友好招呼、主动帮忙 |
| 街头抱怨 | 夸人、友好招呼、祝福鼓励 |
| 惊恐与受伤 | 道谢、安慰帮忙、祝福鼓励 |
| 挑衅与威胁 | 亲昵、夸人、赞同 |

称呼跟着你操控的角色走。切到男角色，路人可以喊你 papi。切到女角色，才会听到 mami。Sweetie 男女通用。游戏暂时认不出角色时，只用中性称呼或不带称呼的回复。

每条声线至少有 4 句不分性别、不涉及夸车的回复。选句时跳过该声线最近 3 句，并尽量避开其他路人刚用过的相同说法。刚夸过车的司机下一句改说别的。优先组没有新台词时，从同声线的其他友好回应里选。

## 替换范围

- [677 类反应](Coverage.tsv)覆盖 402 条普通声线，包括路怒、回骂、拒绝、威胁、惊恐、痛叫和求饶。语音按类别替换，偶尔也会换掉同类里语气温和的台词。
- 任务和过场期间暂停替换。插件根据人口类型和声库特征识别路人。角色共用声线时可能有误差。
- 普通问候和闲聊通常保留。未分类台词、独立音效以及游戏拒绝替换的语音仍可能照常播放。动作、表情和 AI 行为不变。

## 从源码构建

解压 **NPC-Insults-to-Compliments-0.2.5-source.zip**，使用 PowerShell 7.2+ 和带 pip 的 Python 3.11+，运行 `.\Setup.ps1 -BuildOnly`。脚本下载并校验 Zig 0.14.1，随后编译和测试插件。已有该版本的 Zig 时可加 `-Zig 'D:\Tools\zig.exe'` 离线构建。源码包内的 `docs/Development.md` 包含发布流程和日志说明。

非官方单机模组。项目代码采用 [GPL-3.0-only](LICENSE)。另见[第三方声明](THIRD_PARTY.md)。
