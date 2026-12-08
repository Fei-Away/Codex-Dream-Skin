# 本机主题管理 / Local theme management

## 使用入口

- macOS：菜单栏 → **主题 → 外观设置…**，编辑当前主题；**删除已保存主题…**列出本机主题。
- Windows：桌面／开始菜单 → **Codex Dream Skin**，或双击托盘图标，再打开 **外观…**。已保存主题删除仍在原生管理窗口；切换、导入主题使用现有托盘。

透明度范围为 0–100%；0% 不透明，100% 全透明。可分别设置侧栏、会话卡片、输入框，以及会话卡片和输入框的悬停／焦点状态。未设置的聚焦值继承该区域普通值，再继承旧全局值；其余区域保留主题原有明暗层次。没有用户覆盖时保留作者明确的 alpha，公共背景缺省为 30%。文字和图标不随背景变淡，主题包不会被改写。

取消勾选 **启用区域透明度**可临时使用不透明背景，原有数值仍保留；**全部跟随主题**暂时忽略区域和全局透明度数值，也不清除它们。单项留空表示继承。旧的全局 60% 等设置原样保留，打开编辑器不会自动选择预设。

外观编辑器还可调整遮罩、文字、强调色、光标、边框、菜单及输入框玻璃效果。七套内置预设需要主动选择；其中 **作者自用**是预设贡献者的配色，不是当前主题的默认设置。改动会实时预览，**保存**保留设置，**取消**恢复本次预览前的设置。修改内置预设后可命名为自定义方案；**另存为…**创建独立方案，已保存方案可再次选择和编辑。方案仅保存在本机，按主题区分。

删除需确认主题名称，之后将该主题的本机保存目录移到系统废纸篓／回收站。正在使用的主题需先切换；导入或切换进行中时暂不删除。原始 ZIP、当前主题快照、恢复备份和社区发布记录保留。透明度偏好也保留，以便重新导入或恢复主题时继续使用。

## English

On macOS, open **Theme → Appearance settings…** from the menu bar.
On Windows, open **Codex Dream Skin** from the desktop or Start Menu, or
double-click the tray icon, then open **Appearance…**. Saved-theme
deletion remains in the native manager; imports and switching use the tray.

Transparency ranges from 0% (opaque) to 100% (transparent). Set the sidebar,
conversation cards and input box separately, including hover/focus values for
cards and the input box. An unset focused value inherits its normal region,
then the existing global value. Unchanged regions retain the theme's shading.
Without a local override, authored alpha is preserved; public backgrounds
otherwise default to 30%. Text, icons and source packages remain unchanged.

Turn off **Enable area transparency** for opaque backgrounds while keeping
saved values. **Follow theme for all areas** temporarily ignores global and
regional transparency values without deleting them. Leave an individual field
blank to inherit. Existing global settings such as 60% remain intact; opening
the editor does not select a preset.

The editor also controls tint, text, accent, caret, borders, and input/menu glass.
Choose any of seven built-in presets explicitly. **Author’s preset** is the
preset contributor's palette, rather than the current theme's defaults.
Changes preview live; **Save** keeps them and **Cancel** restores the settings
from before this preview. Name an edited preset to save a custom profile, or use
**Save As…** for a separate profile. Saved profiles can be selected and edited
again. Profiles are stored locally for each theme.

Deleting requires confirmation and moves only the selected saved theme directory
to Trash or Recycle Bin. Switch away from the current theme before deleting it.
Source ZIPs, active snapshots, recovery backups, community publications and
per-theme preferences are retained. Restore the directory from Trash or Recycle
Bin to undo deletion.

## Candidate acceptance / 候选版本验收

Use the candidate commit's CI Setup/DMG artifacts. Confirm the installed app and
engine come from the same candidate; a matching version number alone is not enough.

1. Launch the Windows desktop and Start Menu shortcuts, then double-click the tray.
   All must open the same native manager; repeated clicks restore its existing window.
   Confirm no PowerShell theme-selection window appears. Verify it opens without an installed
   .NET runtime. Check Chinese/English, keyboard focus and 100%/150% display scaling.
2. With Codex visible, drag transparency to 0%, a middle value, and 100%; verify
   only backgrounds change. Switch away and back, restart the manager, and verify
   the per-theme setting remains. Use Follow theme on authored-alpha and legacy
   themes; expect the authored value or 30%, respectively.
3. Import a disposable test theme. Cancel deletion: files and list entry remain.
   Confirm deletion: it disappears from saved themes and appears in the OS Trash
   or Recycle Bin. Restore it and reopen the menu/window: it is available again.
4. Try deleting the current theme, including when it becomes current while the
   confirmation is open. It must remain. Check concurrent import/switch handling
   and that a failed recycle operation does not report success.
5. Verify the original ZIP, active theme, recovery files and unrelated saved
   themes remain. On Windows, verify the installed shortcut after an upgrade and
   that normal uninstall still retains saved themes.

Windows core and native integration commands are in
[the native manager README](../windows/theme-manager/README.md). The normal macOS
Swift test target includes deletion cases; CI also builds both platform artifacts.
