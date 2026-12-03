# 本机主题管理 / Local theme management

## 使用入口

- macOS 从菜单栏打开 **外观设置…**。**主题 → 删除已保存主题…**列出本机主题。
- Windows 从桌面、开始菜单或托盘双击打开 **Codex Dream Skin**，再点 **外观…**。切换和导入主题继续使用托盘。

外观窗口分为预设、壁纸、颜色、玻璃与透明度。选择作者自用、黑客绿、重磨砂、暗夜釉色、可读优先、原色直出或紫色心情，会把模板的值填入表单并在运行中的 Codex 里预览。所有填入的值都可继续编辑。保存保留更改，取消恢复打开窗口前的设置。模板保留 DSH 的玻璃色、强调色、遮罩浓度、边框比例和模糊半径。玻璃透明度映射到 Dream Skin 的输入框和菜单，侧栏沿用源模板的设置，会话和其他背景让出壁纸。 [DSH 预设源码](https://github.com/elysia395/dsh-wallpaper-engine/tree/260dd0b8975b968dc51f6163f2141a14af3863fd/lib/glass-presets)

修改内置预设后点 **保存**，会弹出命名窗口，将整套外观和透明度另存到当前主题的「自定义方案」。同名的默认建议会递增为「原色直出方案 2」「原色直出方案 3」。在「内置预设」中重新选择原色直出会载入模板值，在「自定义方案」中选择你保存的名字会载入自己的值。修改已有方案时直接保存。

**恢复原版（仅透明度）** 清除壁纸遮罩、颜色、深浅外观和模糊的自定义值，保留当前各处透明度以及已保存的方案。按钮旁的 **?** 提供说明。设置按主题保存在本机。

「颜色」里可以单独设置输入光标颜色。黑客绿和紫色心情包含 DSH 的光标色，已应用过的预设可重新选择以载入新值。边框使用中性灰，强调色保留在操作控件上。

区域透明度为 0–100%，0% 不透明，100% 全透明。侧栏、会话卡片、输入框、其他背景和菜单可调。会话卡片悬停或内部获得焦点时使用选中值，输入框也有独立的聚焦值。区域透明度可以关闭或全部跟随主题，之前的手动值会保留。单项可恢复继承。没有用户值时采用 `theme.json.surfaceTransparency`，一般默认 37%，聚焦值可继承主题的未聚焦值。输入框和菜单的模糊可填 0–60 px，0 px 关闭模糊。

会话页启用全窗壁纸遮罩和输入框模糊时，输入框显示同一张壁纸的模糊区域，滚到输入框后面的对话文字会被盖住。此时，输入框透明度调节的是壁纸上底色的浓淡。

删除需确认主题名称，之后将该主题的本机保存目录移到系统废纸篓／回收站。正在使用的主题需先切换；导入或切换进行中时暂不删除。原始 ZIP、当前主题快照、恢复备份和社区发布记录保留。本机主题偏好也保留，以便重新导入或恢复主题时继续使用。

## English

Open **Appearance settings…** from the macOS menu bar or **Appearance…** in the Windows Theme Manager. On Windows, open the manager from the desktop, Start Menu, or by double-clicking the tray icon. Import and theme switching are available from the tray.

The editor groups presets, wallpaper, colors, and glass and transparency. Selecting one of the seven built-in presets fills the editable fields and previews the result in Codex. Save keeps the changes. Cancel restores the settings from before you opened the editor. Each template retains the source glass tint, accent, scrim strength, border opacity and blur. [DSH Wallpaper Engine presets](https://github.com/elysia395/dsh-wallpaper-engine/tree/260dd0b8975b968dc51f6163f2141a14af3863fd/lib/glass-presets)

Saving an edited built-in preset asks for a name and stores its appearance and transparency values under **Custom profiles** for the current theme. When **True color Profile** is taken, the next suggestions are **True color Profile 2** and **True color Profile 3**. Select the source template under **Built-in presets** or your saved version under **Custom profiles**. Edits to a saved profile update it directly.

**Original (transparency only)** restores the theme’s appearance and keeps the current transparency values and saved profiles. The adjacent **?** explains the action. Settings are stored locally per theme.

The color group includes a separate input caret color. Hacker Green and Purple Mood carry the DSH caret colors. Reselect one of these presets to load the caret color into an existing configuration. Borders use neutral gray, while controls retain their accent color.

Transparency ranges from 0% (opaque) to 100% (transparent). Message cards have a separate value for hover or focus, and the input box has a separate focus value. The area controls can use the theme’s values or temporarily disable transparency while keeping saved adjustments. The theme may specify `surfaceTransparency`, with a 37% default when a value is missing. Input box and menu blur range from 0 to 60 px, and 0 disables blur.

When wallpaper tint and input blur are active in a conversation, the input box displays a blurred portion of the same wallpaper and covers conversation text that scrolls behind it. Input transparency sets how much of the tint shows over that blurred wallpaper.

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
2. With Codex visible, choose Hacker Green and Purple Mood and verify that
   each changes the wallpaper tint and foreground without closing the editor.
   Adjust a color, blur, and an area slider. Verify the input box at rest and
   when focused. Cancel and check that the previous values return. Change True
   color's input blur to 6 px and save it as a custom profile. Save Purple Mood,
   restart the manager, and select the custom profile to verify 6 px returns.
   Select the built-in True color to verify its template value, then edit the
   custom profile and verify Save updates it without asking for a name. Test
   Original and verify that it keeps the transparency values and saved profiles.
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
