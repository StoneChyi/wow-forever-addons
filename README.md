# 魔兽世界无限服插件

记录「无限服插件」项目实际制作或修改过的插件。玩家可按需安装，维护者可在 Git 历史中追踪每次提交。

| 插件 | 用途 | 下载与记录 |
| --- | --- | --- |
| **StoneHealRange 治疗射程校正** | 按已学治疗法术修正 EllesmereUI 小队和团队框架误灰，不增加码数 | [下载独立 ZIP](https://github.com/StoneChyi/wow-forever-addons/releases/download/StoneHealRange-v1.0.0/StoneHealRange.zip) · [源码](addons/StoneHealRange) · [实测](https://github.com/StoneChyi/wow-forever-addons/issues/8) |
| **MageAoERadar 法师 AOE 雷达** | 姓名板距离、魔爆术范围、引怪警示和卷轴解读，输入 `/radar` | [独立 ZIP](https://github.com/StoneChyi/wow-forever-addons/releases/download/MageAoERadar-v1.12.3-zhCN.2/MageAoERadar.zip) · [源码](addons/MageAoERadar) · [实测](https://github.com/StoneChyi/wow-forever-addons/issues/7) |
| **MageAoE 法师 A 怪助手** | 练级点、天赋、准备、刷金和拉怪面板，输入 `/aoe show` 管理显示并保存。上游保留全部权利，仅记录本地汉化 | [修改记录](CHANGELOG.md#mageaoe) · [作者原版](https://www.curseforge.com/wow/addons/mageaoe/files/10284820) |
| **StoneMageFood 法师食水** | 露露工具箱的两个主按钮分别显示上次使用的法师食物、饮水及余量 | [下载独立 ZIP](https://github.com/StoneChyi/wow-forever-addons/releases/download/StoneMageFood-v1.2.0/StoneMageFood.zip) · [源码](addons/StoneMageFood) · [实机验证](https://github.com/StoneChyi/wow-forever-addons/issues/6) |
| **StoneFog 清雾** | 独立智能清雾、画质设置和帧时间对照测试，输入 `/sfog` | [安装说明与源码](addons/StoneFog) · [发行页](https://github.com/StoneChyi/wow-forever-addons/releases) · [实机验证](https://github.com/StoneChyi/wow-forever-addons/issues/5) |
| **ForeverChatInput** | 单独移动聊天输入框，支持 EllesmereUI 解锁模式 | [下载独立 ZIP](https://github.com/StoneChyi/wow-forever-addons/releases/download/ForeverChatInput-v1.1.3/ForeverChatInput.zip) · [源码](addons/ForeverChatInput) |
| **ForeverShamanBuffFix** | 为无限服萨满恢复 EllesmereUI 冷却管理器里的强化风暴打击和乱舞追踪 | [下载独立 ZIP](https://github.com/StoneChyi/wow-forever-addons/releases/download/ForeverShamanBuffFix-v1.0.0/ForeverShamanBuffFix.zip) · [源码](addons/ForeverShamanBuffFix) |
| **WIM_EllesmereUI** | 为 WIM 私聊窗口添加 EllesmereUI 风格皮肤 | [下载独立 ZIP](https://github.com/StoneChyi/wow-forever-addons/releases/latest/download/WIM_EllesmereUI.zip) · [源码](addons/WIM_EllesmereUI) |
| **TotemTimers 20.13** | 修复图腾图标和实际左键施法不一致等问题 | [本项目修改记录](CHANGELOG.md#totemtimers-2013) · [作者原版](https://www.curseforge.com/wow/addons/totemtimers/files/9593963) |
| **StoneTotemTimers** | 本地独立版，增加同系排序和三个召唤组合的预览 | [本项目修改记录](CHANGELOG.md#stonetotemtimers) |

TotemTimers 上游保留全部权利。两个图腾插件的自定义改动在此存档，安装包的公开发布需要上游授权。 [上游项目与许可](https://www.curseforge.com/wow/addons/totemtimers)

## 安装 StoneHealRange

将独立 ZIP 解压到 `_forever_/Interface/AddOns/`，确保只有一层 `StoneHealRange` 目录。完全退出并重新启动客户端，启用 EllesmereUI、EllesmereUI Raid & Party Frames 和「[Stone] 治疗射程校正」。

默认启用。萨满使用已学的次级治疗波和治疗波，牧师、圣骑士、德鲁伊使用各自的基准治疗法术。普通队员被距离判定调暗时，只要有一个基准法术明确在射程内，补丁就恢复框架基础亮度。没有肯定结果时使用 EUI 自身的判断。射程内仍可能被地形或视线阻挡。补丁不自动施法，也不添加距离数字。

输入 `/stoneheal` 查看状态。选中队友输入 `/stoneheal check` 核对通用检测及各治疗法术。用 `/stoneheal off` 临时回到 EUI 原判定，`/stoneheal on` 恢复校正。开关按角色保存。

## 安装 MageAoERadar

将独立 ZIP 解压到 `_forever_/Interface/AddOns/`，确认 `MageAoERadar/MageAoERadar.toc` 只嵌套一层插件目录。重启游戏，在插件列表启用「法师 AOE 雷达」。输入 `/radar` 打开“显示开关”，点击“详细设置”调整位置、缩放和提示音。中央面板默认关闭，开启后可用 `/radar test` 切换模拟敌人。

| 功能 | 开启 | 关闭 |
| --- | --- | --- |
| 中央雷达面板 | `/radar panel on` | `/radar panel off` |
| 姓名板标签 | `/radar plates on` | `/radar plates off` |
| 卷轴解读 | `/radar scroll on` | `/radar scroll off` |

关闭整组会保留各子项的设置。蓝色 C 代表施法者，橙色 M 代表近战。解读卷轴可在按键设置的插件分类中绑定快捷键，每次按键解读一张。

基于 [trimsane 的 Mage AoE Radar Forever](https://www.curseforge.com/wow/addons/mage-aoe-radar-forever) 制作，沿用 [MIT 许可](addons/MageAoERadar/LICENSE)。可独立运行。汉化版与原版共用目录和设置，更新上游版本会覆盖汉化。

## 安装 StoneMageFood

将 ZIP 解压到 `_forever_/Interface/AddOns/`，使 `StoneMageFood` 与 `RurutiaSuite` 目录并列。重启客户端，启用露露工具箱和「[Stone] 露露工具箱 · 法师食水」。已对照工具箱 5.1.6 离线验证。

在消耗品「其他组」悬停「法师食物」或「法师饮水」图标，左键使用对应物品。开启「记住上次使用」后，两个主按钮分别显示上次使用的物品图标和该等级的背包余量。左键点击主图标即可再次使用。所有职业都能用。

记录按角色和天赋保存。直接从背包使用物品会改变库存，选中的等级仍以工具箱按钮的使用记录为准。灰色 0 表示该等级已用尽，可从菜单另选。

默认只显示背包中有的类别。输入 `/rs`，在「消耗品 → 物品过滤 → 其他组」搜索“魔法”或物品 ID。低级食物和水都受「食物最低需求等级」影响。停用补丁并重载即可移除两个入口。

## 安装 ForeverChatInput

下载 ZIP 并解压到魔兽目录的 `_forever_/Interface/AddOns/`。确认结构为 `AddOns/ForeverChatInput/ForeverChatInput.toc`，并在游戏插件列表启用 **ForeverChatInput**。

使用 EllesmereUI 时，脱战后输入 `/unlock` 进入「解锁模式」，拖动「聊天输入框」，然后点击「保存并退出」。之后按回车会在新位置打开输入框，聊天窗口留在原位。

也可以输入 `/fci` 打开独立预览，按住鼠标左键拖动后点击「保存」。点击「取消」或再次输入 `/fci` 可退出预览。两个入口共用同一份按角色保存的位置，输入 `/fci reset` 可恢复原位。

启用 EllesmereUIChat 时，移出的输入框跟随聊天外观。EllesmereUI 样式采用聊天背景和边框设置，WoW Forever 样式使用铜色边框，暴雪和经典样式沿用原输入框的装饰。文字沿用原输入框的字体设置。插件也支持无限服原生聊天。临时弹出的密语窗口沿用自己的布局。

移出的输入框默认隐藏右侧的「中／英」输入法按钮。键盘切换中英文的方式照旧。输入 `/fci ime show` 可恢复按钮，`/fci ime hide` 可再次隐藏。

开启 EllesmereUI 的「输入框在顶部」时，输入框移出后会释放聊天记录上方的预留空间。输入 `/fci reset` 恢复原位后，输入框重新按 EllesmereUI 的置顶设置显示。

## ForeverChatTab 已停止维护

RurutiaSuite 4.9.1 已在无限服提供 Tab 正向、Shift+Tab 反向切换发言频道及频道筛选。使用 `/rs` 打开「聊天条」，启用「Tab切换频道」，通过旁边的齿轮选择参与轮换的频道。

2026 年 11 月 20 日停用 ForeverChatTab。本地完整插件已备份，存档保留。旧补丁的输入框短名、自定义别名、短名悬停全名以及设置内的加入频道入口随停用而失效，相关设置尚未迁移到 RurutiaSuite。加入自定义频道可用游戏的 `/join 频道名`。游戏内实际切换仍待确认。

源码保存在 [归档目录](archive/ForeverChatTab)，历史安装包可在 [1.2.2 发行页](https://github.com/StoneChyi/wow-forever-addons/releases/tag/ForeverChatTab-v1.2.2) 查阅。

## 安装 ForeverShamanBuffFix

把 ZIP 解压到 `_forever_/Interface/AddOns/`。在角色插件列表启用 **无限服萨满增益修正** 和 **EllesmereUI Cooldown Manager**。进入萨满后，补丁会在启用的「冷却管理器 → CDM 条 → 增益」补回强化风暴打击 `1238931` 和乱舞 `16257`。已放在其他启用的 CDM 增益条上的自定义追踪会保留在原处。

两项会在实际触发时显示。换包如果清空插件目录，需把补丁目录一并装回。想手动删除这两项时，先停用补丁再重载界面。

## 安装 WIM_EllesmereUI

1. 安装适用于无限服的 [WIM](https://www.curseforge.com/wow/addons/wim-3) 和 [EllesmereUI](https://www.curseforge.com/wow/addons/ellesmereui)。
2. 下载上表的 ZIP，解压到魔兽目录的 `_forever_/Interface/AddOns/`。确认结构为 `AddOns/WIM_EllesmereUI/WIM_EllesmereUI.toc`。
3. 进入游戏并启用三个插件。输入 `/wim`，在「外观 → 消息窗口 → 窗口皮肤」选择 **EllesmereUI**。恢复原皮肤时可以选回 **WIM Modern**。

离线核对环境为无限服 1.60.1（接口版本 16001）、WIM 3.19.6 和 EllesmereUI 9.8.4。游戏内验收状态见 [已知问题与后续计划](docs/maintenance.md)。

## 维护

- [修改记录](CHANGELOG.md)包含版本、行为变化和验证记录。
- [已知问题与后续计划](docs/maintenance.md)包含玩家反馈、待验证场景和拟议改动。
- [Issues](https://github.com/StoneChyi/wow-forever-addons/issues)可提交反馈。请附上插件和依赖版本、客户端版本、复现步骤和预期行为。贴截图或报错前请遮住角色名与私聊内容。
- 本地运行 `python scripts/build_release.py`，从当前 Git 提交生成 `dist/` 下的独立安装 ZIP。发布时在 [Releases](https://github.com/StoneChyi/wow-forever-addons/releases) 上传对应的 ZIP，并注明适用的游戏与插件版本。
