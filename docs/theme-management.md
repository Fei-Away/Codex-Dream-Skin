# 本机主题管理 / Local theme management

## 使用入口

- macOS：打开 **Codex Dream Skin** 进入主题库；也可从菜单栏选择 **打开主题库…**。在画廊中浏览主题，右侧查看壁纸和详情，点击 **应用主题**才切换。导入 ZIP 或通过导入菜单**从图片新建…**，都只保存并选中新主题，不自动应用。关闭主窗口后菜单栏继续运行。
- Windows：桌面／开始菜单 → **Codex Dream Skin**，或双击托盘图标，再打开 **外观…**。已保存主题删除仍在原生管理窗口；切换、导入主题使用现有托盘。

主题库的缩略图是主题壁纸预览，并非 Codex 截图。浏览选中、本机配置和已验证生效分别显示；暂停或连接失效时不会把已配置主题标为正在使用。当前主题可打开完整 **外观设置…**并管理命名方案。

主窗口上方显示所选主题的壁纸和详情，下方为已保存主题画廊。主要操作位于详情区；已应用主题可直接打开**外观与方案…**，暂停后顶部按钮变为**恢复**。删除收在主题详情的更多菜单，主题文件夹、主题广场和在线 Studio 收在工具栏的更多菜单。方向键仅浏览主题，`⌘O` 导入 ZIP，`⌘Return` 应用所选主题，`⌘,` 打开已配置主题的外观。

macOS 工具栏的 **更多 → 设置…**可打开客户端设置窗口：**通用**包含语言、登录时启动、主题／图片文件夹和网站；**更新与维护**包含当前版本、更新检查、引擎安装／修复、旧 SwiftBar 菜单清理（存在时显示）及恢复卸载。这些入口复用菜单栏已有操作和确认流程，不另建安装或恢复逻辑。`⌘W` 关闭当前窗口，`⌘H` 隐藏应用，`⌘M` 最小化；退出仍在应用菜单。

开发时可运行 `bash macos/scripts/preview-library-app.sh` 打开独立原生预览。它编译实际主题库、设置和外观控件，使用临时示例主题和内存状态。预览中的应用／暂停状态是模拟值；文件选择器不会导入，维护操作不会执行，外观不会写入本机偏好，也不连接 Codex。关闭预览会清理临时示例。此入口用于查看布局和交互，不等于产品安装或真实渲染验收。

透明度范围为 0–100%；0% 不透明，100% 全透明。可分别设置侧栏、会话卡片、输入框，以及会话卡片和输入框的悬停／焦点状态。未设置的聚焦值继承该区域普通值，再继承旧全局值；其余区域保留主题原有明暗层次。没有用户覆盖时保留作者明确的 alpha，公共背景缺省为 30%。文字和图标不随背景变淡，主题包不会被改写。

取消勾选 **启用区域透明度**可临时使用不透明背景，原有数值仍保留；**全部跟随主题**暂时忽略区域和全局透明度数值，也不清除它们。单项留空表示继承。旧的全局 60% 等设置原样保留，打开编辑器不会自动选择预设。

外观编辑器还可调整遮罩、文字、强调色、光标、边框、菜单及输入框玻璃效果。七套内置预设需要主动选择；其中 **作者自用**是预设贡献者的配色，不是当前主题的默认设置。改动会实时预览，**保存**保留设置，**取消**恢复本次预览前的设置。修改内置预设后可命名为自定义方案；**另存为…**创建独立方案，已保存方案可再次选择和编辑。方案仅保存在本机，按主题区分。

删除需确认主题名称，之后将该主题的本机保存目录移到系统废纸篓／回收站。正在使用的主题需先切换；导入或切换进行中时暂不删除。原始 ZIP、当前主题快照、恢复备份和社区发布记录保留。透明度偏好也保留，以便重新导入或恢复主题时继续使用。

## English

On macOS, open **Codex Dream Skin** for the Theme Library, or choose
**Open Theme Library…** from the menu bar. Browse wallpaper thumbnails and
details, then explicitly apply a theme. Importing a ZIP selects its library
entry without applying it. **New from image…** in the import menu also saves without
changing Codex. Closing the window keeps the menu-bar service running.
On Windows, open **Codex Dream Skin** from the desktop or Start Menu, or
double-click the tray icon, then open **Appearance…**. Saved-theme
deletion remains in the native manager; imports and switching use the tray.

Thumbnails show wallpaper, not captured Codex UI. Browsing, configuration and
verified application are separate states. Native **Appearance settings…** keeps
the complete editor and named profiles available.

On macOS, the selected theme's wallpaper, details and actions sit above the saved-theme gallery. The applied theme makes
**Appearance…** the primary action. **Resume** replaces Pause while paused.
The theme's More menu contains deletion; the toolbar's More menu contains the
themes folder, Gallery and Online Studio. Arrow keys only browse. Use `⌘O` to
import, `⌘Return` to apply the selection, and `⌘,` for the configured theme's appearance.

On macOS, **More → Settings…** opens General and Updates & Maintenance.
It exposes language, launch at login, both local folders, the website, app version,
update checks, engine repair, optional legacy SwiftBar cleanup, and restore/uninstall.
These controls reuse the existing menu-bar operations and confirmation flows.
Use `⌘W` to close, `⌘H` to hide, and `⌘M` to minimize.

For an isolated native UI preview, run `bash macos/scripts/preview-library-app.sh`.
It uses the production window controls with disposable themes and memory-only
settings. Application status is simulated; import, maintenance and external
app operations do not run. It neither connects to Codex nor changes your library.
This is a layout/interaction preview, not installed-client acceptance.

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
