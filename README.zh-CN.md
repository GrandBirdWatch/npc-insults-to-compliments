# LoveNPC

[English](README.md) · [更新说明](docs/releases/v0.2.0.md) · [语音分类表](Coverage.tsv)

爬上陌生人的车顶，司机可能开口就夸你的车帅。LoveNPC 把 GTA VI 故事模式里普通路人和司机的负面反应换成同一人说的友好台词。他们照样可能逃跑、动手或报警。

## 安装

适用于 Windows x64、GTA VI **1.0.2.1** 故事模式。需要安装在游戏目录之外的 [VODKA](https://github.com/skuza-oss/vodka) 和适配该游戏版本的 [VISE Windows Runner Bundle](https://github.com/letilav0/VISE/releases) **0.9.5 或以上版本**。

1. 在 Releases 下载 **LoveNPC-0.2.0-Windows-x64.zip**，完整解压到游戏和 VODKA 目录以外的文件夹。
2. 退出游戏和 VODKA，双击 **Install LoveNPC.cmd**，输入包含 `vodka.exe` 的文件夹路径。更新时按提示确认，安装器会先备份旧版。
3. 启动故事模式，进入自由活动。在 VODKA 目录的 `vise.log` 中确认出现 `LoveNPC 0.2.0 ready` 和 `LoveNPC scope=free-roam`。

手动安装只需将包里的 `plugins/LoveNPC.asi` 复制到 VODKA 的 `plugins` 目录。已有同名文件时先备份。卸载时退出游戏和 VODKA，移除该 ASI。要恢复旧版，再把安装器保存的 `LoveNPC.asi.*.bak` 改名为 `LoveNPC.asi`。

## 快捷键

| 快捷键 | 功能 | 默认值 |
| --- | --- | --- |
| Ctrl + F7 | 开关语音替换 | 开 |
| Ctrl + F8 | 开关调试日志 | 关 |

需要热加载时，按 **F4 → 扩展与自定义菜单 → 重新加载可用插件**（Reload Eligible Plugins）。这会重载所有符合条件的插件，并重置开关。请在其他插件空闲时使用。

## 哪些声音会变

覆盖 **402 条普通声线、677 类反应**，包括路怒、回骂、拒绝、威胁、惊恐、痛叫和求饶。交通反应优先使用夸车台词。所有录音来自游戏本身。

任务和过场中暂停替换。插件结合人口类型和声库特征识别路人，角色共用声线时可能有误差。替换按整类触发，同类里语气温和的变体也可能改变。普通问候和日常聊天通常保留。未分类台词、直接播放的音效和游戏拒绝替换的请求仍可能保留原声。表情、动作和 AI 行为保持原样。

## 从源码构建

解压 **LoveNPC-0.2.0-source.zip**。在 Windows x64 上使用 PowerShell 7.2 以上版本以及带 pip 的 Python 3.11 以上版本，进入解压目录运行 `.\Setup.ps1 -BuildOnly`。脚本会下载并校验 Zig 0.14.1，安装到仓库内的 `build/`，随后编译并测试插件。已有相同版本的 Zig 时可加 `-Zig 'D:\Tools\zig.exe'` 离线构建。仓库已包含编译所需的语音索引。发布流程和日志排查见源码包中的 `docs/Development.md`。

非官方单机模组。项目代码采用 [GPL-3.0-only](LICENSE)。另见[第三方声明](THIRD_PARTY.md)。
