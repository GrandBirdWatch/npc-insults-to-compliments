# 路人不骂你，改夸你

**NPC Insults to Compliments** · GTA VI 故事模式 · [English](README.md) · [更新说明](docs/releases/v0.2.1.md)

> **罪城市政府花了 3,800 万美元治理路怒症。**<br>
> 市长的小舅子拿走了 3,799 万。<br>
> 剩下的钱只够改语音。

你踩着一辆敞篷跑车的引擎盖，走上挡风玻璃。司机摘下墨镜，抬头看着你，深吸一口气。

按你在罪城混了这么多年的经验，接下来他该问候你全家了。

结果他夸你有型。

**然后他左转了。你直行。**

---

在 GTA VI 自由活动时，这个模组会把普通路人和司机的骂声、威胁和惊叫换成夸奖、道谢，偶尔还有一句表白。用的都是这个 NPC 自己的游戏原声。司机闹路怒时，优先让他夸车。

市政府只管文明用语。该动手的照样动手，该报警的照样报警。

## 安装

需要 Windows x64、GTA VI **1.0.2.1** 故事模式、安装在游戏目录外的 [VODKA](https://github.com/skuza-oss/vodka)，以及适配该版本的 [VISE Windows Runner Bundle](https://github.com/letilav0/VISE/releases) **0.9.5 或更高版本**。

1. 在 Releases 下载 **NPC-Insults-to-Compliments-0.2.1-Windows-x64.zip**，完整解压到游戏和 VODKA 目录以外。
2. 退出游戏和 VODKA，双击 **Install NPC Insults to Compliments.cmd**，输入包含 `vodka.exe` 的文件夹路径。
3. 启动故事模式，进入自由活动。打开 VODKA 目录下的 `vise.log`，搜索 `NPC Insults to Compliments 0.2.1 ready` 和 `scope=free-roam`。

**从 LoveNPC 升级**时，按提示确认，安装器会备份旧插件并停用旧文件。新旧两个 ASI 同时存在时安装器会停止，请先把 `LoveNPC.asi` 移出 `plugins`。

手动安装时，先移出旧版，再把包里的 `plugins/NPCInsultsToCompliments.asi` 复制到 VODKA 的 `plugins` 目录。卸载时退出游戏和 VODKA，移除这个 ASI。要回退，把对应备份文件的 `.asi` 之后的部分去掉。

## 恢复罪城原有的待客之道

| 快捷键 | 功能 | 默认值 |
| --- | --- | --- |
| Ctrl + F7 | 切换友好语音和原版语音 | 友好语音 |
| Ctrl + F8 | 在 `vise.log` 记录语音替换详情 | 关闭 |

同名插件更新后可按 **F4 → 扩展与自定义菜单 → 重新加载可用插件**（Reload Eligible Plugins）。这会重载所有符合条件的插件并重置开关，请等其他插件空闲再用。

## 小字条款

- [677 类反应](Coverage.tsv)覆盖 402 条普通声线，包括路怒、回骂、拒绝、威胁、惊恐、痛叫和求饶。按整类替换，同类里比较客气的那几句也会跟着变。
- 任务和过场期间暂停替换。插件根据人口类型和声库特征识别路人。角色共用声线时可能有误差。
- 普通问候和闲聊通常保留。未分类台词、独立音效以及游戏拒绝替换的语音仍可能照常播放。动作、表情和 AI 行为不变。

## 从源码构建

解压 **NPC-Insults-to-Compliments-0.2.1-source.zip**，使用 PowerShell 7.2+ 和带 pip 的 Python 3.11+，运行 `.\Setup.ps1 -BuildOnly`。脚本下载并校验 Zig 0.14.1，随后编译和测试插件。已有该版本的 Zig 时可加 `-Zig 'D:\Tools\zig.exe'` 离线构建。源码包内的 `docs/Development.md` 包含发布流程和日志说明。

非官方单机模组。项目代码采用 [GPL-3.0-only](LICENSE)。另见[第三方声明](THIRD_PARTY.md)。
