# 无影云 Windows 验证流程

适用于修复回归、客户端升级和安装包验收。先在本地准备候选与测试，再集中使用云电脑；测试结束或遇到必须等待的外部阻塞时立即关机。

## 准备与登录

1. 阅读根目录 `AGENTS.md`、最新交接、`TASK_PROGRESS.md`、`windows/SKILL.md` 和本次目标。核对分支、提交、候选版本与待验证改动，区分源码候选和已发布安装包。
2. 优先完成可在本机执行的 Node 和隔离 PowerShell 回归，准备仅含当前范围的候选包、基线与测试脚本。记录文件名、提交、SHA-256；不要上传个人配置、认证文件或密钥。
3. 用项目当前可用的共享浏览器打开无影官网，先检查既有登录会话和 Windows 资源卡。网页会话可在关闭标签后保留；原生无影客户端的登录不代表网页已登录。确需认证时使用安全凭据输入工具。
4. 记录资源卡初始状态；候选准备完毕后才唤醒或启动。等待资源就绪，再点击连接。连接可能打开新标签，先查标签列表，避免重复连接同一桌面。

## 浏览器操作与文件传输

- 首选浏览器快照中的可访问性定位。无影主页可能仅暴露 `Enable accessibility`；远程 Windows 桌面是画布，必要时按新截图坐标操作。坐标依赖浏览器尺寸，休眠唤醒、窗口调整后要重新截图。
- 可固定浏览器视口（例如 1280×800）减少缩放误差；截图像素与 CSS 坐标可能因设备比例不同，必须先核对。
- 连接页面顶部的延迟圆球打开菜单，选择 **File Transfer → Upload**，上传候选包和测试入口，确认列表为 **100% / Completed**。在 Windows 中核对实际接收路径与摘要，不能只依据“上传完成”认定内容正确。
- 上传按钮可能没有被工具识别为已打开的文件选择器。此时只使用页面中实际存在的 `input[type=file][multiple]`，通过其 iframe 定位上传，勿调用未公开的无影接口。
- 远程画布不属于网页文本框，普通 `type` 可能报“requires an editable target”；可对已聚焦的远程窗口逐键发送 `press`，含空格时使用 `Space`。长脚本通过文件传输运行，减少粘贴与转义错误。浏览器剪贴板若拒绝写入，不反复重试或改变安全设置。
- 先通过任务栏输入法切换到英文，再输入路径或命令，输入后截图确认再执行。上传列表的文件夹动作会直接打开 Windows 接收目录并选中文件，适合双击测试入口；重复上传可能生成带数字后缀的新文件，须核对实际运行的版本。
- 不为测试关闭 Defender、SmartScreen，或使用 `ExecutionPolicy Bypass`。遵循平台现有的 `RemoteSigned` 流程；测试脚本只使用自己创建的临时状态与进程。

## 执行与证据

先独立重现当前版本，再验证候选。日志必须分别记录操作系统、PowerShell 版本、Node 版本、候选来源、实际命令、退出码和观察结果。不要把模拟进程测试写成实机清理成功。

在候选 Windows 目录中，按改动执行适用检查：

```powershell
powershell.exe -NoLogo -NoProfile -File tests\state-timestamp.tests.ps1
pwsh.exe -NoLogo -NoProfile -File tests\state-timestamp.tests.ps1
powershell.exe -NoLogo -NoProfile -File tests\run-tests.ps1
pwsh.exe -NoLogo -NoProfile -File tests\run-tests.ps1
node --test
```

`pwsh.exe` 可用时必须记录其实际版本；缺失时不能把 Windows PowerShell 5.1 的结果当作 PowerShell 7 验证。便携运行时仅从官方发行来源取得并核验摘要，不更改系统默认 shell。

源码完整套件前需按 CI 先配置 .NET 8 并运行 `node ..\tools\build-theme-manager.mjs`，生成原生主题管理器；缺少 `assets\theme-manager\DreamSkin.ThemeManager.exe` 是准备不完整，不能删除相关断言。已安装客户端的 bundled Node 可能不在 PATH；使用 `Get-DreamSkinValidatedNodeRuntime` 校验其实际路径后再运行，测试进程的 PATH 调整仅作用于本次会话。

进程身份相关修复应使用测试自己启动的 Node fixture，走真实状态写入、读取、CIM 检查和停止；同时验证不匹配身份仍被拒绝且进程保留。不要修改正在运行的用户状态来制造 PID 复用，也不要停止系统进程。

安装包或渲染改动还需按 [QA 清单](qa-inventory.md) 操作实际客户端：安装/升级、启动、原生文件选择器、ZIP 导入仅保存、明确选择主题、透明度、真实对话、完整恢复、重新应用。逐项留证据，脚本校验通过不能替代原生交互验收。只改状态读取时，优先执行对应的真实文件与进程回归，不扩大到无关 UI。

将日志和必要截图带回本地 `.local-evidence/`；截图可能含聊天或账号信息，勿提交。结果写入 `TASK_PROGRESS.md`，精确区分通过、失败和未执行；失败保留根因与复现条件，不绕过断言。

## 结束与费用控制

1. 保存测试日志，结束本次 fixture，退出测试窗口。若外部下载、CI 或人工确认阻塞工作，先记录阻塞再关机，准备好后另开短会话。
2. 返回无影资源列表，选择目标卡片的 **Power → Shut Down**，完成确认。远程菜单的 **Disconnect**、关闭浏览器和本地无影应用都不能当作关机。
3. 等待卡片从 **Shutting down** 变为 **Stopped**，确认连接按钮已变成启动按钮。只看见休眠或断开，不应宣称已经关机；不得凭状态猜测具体账单变化。
4. 在本地进度中记录关机操作与最终状态核对时间，再结束任务。用户要求保留的管理标签可保留，保留标签不要求保持实例运行。
