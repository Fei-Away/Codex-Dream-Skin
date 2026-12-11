# Release 更新说明规范

每次客户端发布维护两份完整说明，与版本升级一起提交和评审：

- `docs/releases/vX.Y.Z-en.md`：完整英文版，默认作为 GitHub Release 正文，不用摘要代替。
- `docs/releases/vX.Y.Z.md`：中文全文，作为独立翻译供读者选择。

两份文件顶部互相链接。后续 GitHub Release 默认展示完整英文正文，顶部保留绑定当前版本的中文入口，再由工作流以英文追加下载表、安装说明、校验文件和源码提交链接；英文文件末尾链接回该版本 Release 下载。平台 `CHANGELOG.md` 保留各自的详细历史，不修改已公开 Release 或历史版本说明。

自动发布、手动发布和失败重试均使用英文文件作为正文来源，不因中文文件名没有语言后缀而选择中文，也不在英文文件缺失时回退中文。缺少任一语言全文仍须阻止发布。

本规范参考 [CC Switch v3.20.4](https://github.com/farion1231/cc-switch/releases/tag/v3.20.4) 的独立语言文档与内容组织方式；本仓库示例为 [v1.5.19 中文](v1.5.19.md) / [English](v1.5.19-en.md)。

## 内容顺序

1. **版本标题与语言入口**：标明当前语言，链接另一语言的完整说明。
2. **概述**：一两句话说明这次更新给用户带来的主要变化。
3. **新增功能 / New features**：说明用户现在能做什么、在哪里操作。没有新增时省略。
4. **修复与改进 / Fixes and improvements**：按用户可感知的行为归类，点明平台或触发条件。不要直接粘贴提交列表。
5. **升级与使用 / Upgrading and usage**：只写本次相关的操作变化、迁移要求、兼容限制或已知问题；没有变化时省略。影响安装、数据或使用决策的限制不得省略。
6. **贡献者 / Contributors**：按具体贡献致谢，并链接对应 PR；没有外部贡献时省略，不猜测或虚构署名。
7. **完整变更 / Full changelog**：链接上一个公开版本到本版本的 GitHub compare 页面。
8. **下载与安装 / Downloads and installation**：Release 下载表由工作流生成；英文文件提供该版本 Release 入口及安装指引，不重复维护资产表。

## 写作要求

- 中英文分别成文，功能、修复、默认值、限制与升级步骤保持一致；可自然翻译，不删减影响使用决策的信息。
- 英文正文用自然、简洁的表达，先说明用户遇到的问题和更新后的行为；不照搬中文句式，不堆砌内部实现术语、测试流水或提交记录。
- 粗体只包裹标题文字，冒号放在外面，写作 `**标题**：正文`。提交前用 GitHub Markdown 渲染检查，避免页面直接显示 `**` 标记。
- 使用短段落或平行条目，以及「新增」「修复」「改进」等具体表述，不写宣传口号、夸大承诺或无依据的性能百分比。
- 写用户遇到的现象和更新后的行为。平台独有变化必须标注 macOS 或 Windows；未经验证的兼容范围不写成全面支持。
- 功能名称、菜单入口、默认值、恢复方法以本版本代码和验收结果为准。已知问题写清影响和可行操作，不把内部验收流水放进发布文案。
- Issue / PR 使用完整链接。致谢必须可追溯到对应贡献；不自动宣称相关 Issue 全部关闭。
- 版本文件中的文档和语言切换链接使用本仓库 `blob/vX.Y.Z/...` 地址，避免 Release 中相对路径失效或后续 main 变化导致说明漂移。发布前在 PR 分支分别预览两份文件；tag 创建后再核对语言链接。
- 不复制其他项目的功能、系统要求、赞助内容或声明。短小的修复版本可以只保留概述、修复、完整变更和下载入口，但仍须提供两种语言。
- 发布说明描述实际交付内容。提交、合并、构建、公开发布是不同状态；本地测试通过不等于正式安装包已发布。

## 可复制模板

分别复制以下模板到两份文件，替换版本、上一版本和所有占位符，删除不适用的章节。

### 中文：`vX.Y.Z.md`

```markdown
# Codex Dream Skin vX.Y.Z

**中文** · [English](https://github.com/Fei-Away/Codex-Dream-Skin/blob/vX.Y.Z/docs/releases/vX.Y.Z-en.md)

<一两句话概括本次最重要的用户变化。>

## 新增功能

- **功能名称**：<用户能做什么，以及操作入口。>

## 修复与改进

- **平台或场景**：修复<具体问题>，现在<更新后的行为>。

## 升级与使用

<本次相关的操作变化、迁移步骤或影响使用的已知限制。>

## 贡献者

感谢 @<贡献者> 的<具体贡献>（[#<编号>](https://github.com/Fei-Away/Codex-Dream-Skin/pull/<编号>)）。

[完整变更：vPREVIOUS → vX.Y.Z](https://github.com/Fei-Away/Codex-Dream-Skin/compare/vPREVIOUS...vX.Y.Z)
```

### English: `vX.Y.Z-en.md`

```markdown
# Codex Dream Skin vX.Y.Z

**English** · [中文](https://github.com/Fei-Away/Codex-Dream-Skin/blob/vX.Y.Z/docs/releases/vX.Y.Z.md)

<One or two sentences describing the main user-facing changes.>

## New features

- **Feature name:** <What users can do and where to find it.>

## Fixes and improvements

- **Platform or scenario:** <The problem and the corrected behavior.>

## Upgrading and usage

<Changed controls, migration steps or known limitations that affect usage.>

## Contributors

Thanks to @<contributor> for <contribution> ([#<number>](https://github.com/Fei-Away/Codex-Dream-Skin/pull/<number>)).

[Full changelog: vPREVIOUS → vX.Y.Z](https://github.com/Fei-Away/Codex-Dream-Skin/compare/vPREVIOUS...vX.Y.Z)

## Downloads and installation

[Download vX.Y.Z](https://github.com/Fei-Away/Codex-Dream-Skin/releases/tag/vX.Y.Z) · [macOS installation](https://github.com/Fei-Away/Codex-Dream-Skin/blob/vX.Y.Z/docs/install-macos.md) · [Windows installation](https://github.com/Fei-Away/Codex-Dream-Skin/blob/vX.Y.Z/docs/install-windows.md)
```

## 发布时执行

### 修复合并与版本节奏

普通 PR 以可复现的回归用例、相关自动化测试、代码审查和适用 CI 作为合并门槛。代码测试能验证的状态机、边界、样式合同和导入规则，先在自动化中完成，不要求每个修复都安装一次完整客户端。原生文件选择器、操作系统集成与真实渲染留到最终版本统一 smoke；原生专属缺陷则补对应场景的证据。

同一版本汇总一组有意义的改动，不按每个 Issue 或 PR 发版，也不设必须凑满的数量。修复合并后进入两端 changelog 的 Unreleased；批次就绪即准备版本，安全、安装、启动或恢复等紧急故障可以直接热修复。发布负责人持续推进交付，不能将“等下一批”变成无限期搁置。

验证分三层执行：

| 阶段 | 必须完成 | 结果如何复用 |
| --- | --- | --- |
| 修复 PR | 复现回归、受影响测试、共享资产同步及适用 CI、代码审查 | 精确记录提交和覆盖范围；未受后续改动影响的结果继续有效 |
| 最终版本候选 | 六处版本一致、集成 CI、最终源码的 DMG/Setup 构建和身份校验、两端针对性 smoke；Mac 图形工具受阻时采用下述代码执行替代验收 | 同一候选的一轮验收覆盖整批改动；通用安装/导入/切换/渲染只做一次，再补本批特定场景 |
| 正式发布 | tag/提交一致、公开 Release、完整资产与摘要、下载和说明链接 | 复核实际公开资产；不再把整个逐项交互验收重复一遍 |

候选变更后先核对变化范围。新包仍须验证源码身份；安装器或运行时变化会使对应原生结论失效，说明文字变化不使未改动的运行时场景自动失效。不能把旧包验收冒称为新包已测，也不要因无关变化推倒所有证据重来。

### Mac 图形工具受阻时继续交付

当 macOS 图形工具超时、不可用或拒绝访问时，采用根目录 `AGENTS.md` 的“macOS 图形工具受阻时的代码执行验收”。直接执行本项目的导入、主题选择、偏好保存/恢复及受影响的渲染逻辑，按变化范围断言文件、状态、DOM、计算样式或布局结果；使用隔离临时数据，保留用户现有主题和草稿。仅静态检查、语法通过或 stub 结果不能单独满足此路径。

记录最终提交、安装包版本、包内受影响模块与源码的对应关系、实际执行及断言结果，并保留原生交互未覆盖范围。包身份、受影响行为和适用 CI 通过且没有已知发布阻塞后，可按代码执行替代验收发布，不因原生选择器未点击或官方应用画面未观察而反复等待，也不要求用户逐版本代测或重复批准同一替代方式。已知的原生交互缺陷仍须有对应证据；真实失败不能用环境缺口掩盖。

此规则不授予绕过工具安全拒绝、应用身份校验或系统保护的权限。官方目标被禁止访问时，测试限于本项目代码及隔离环境，不通过另一种自动化方式访问同一受限目标。版本和包身份、安全校验、CI、正式 tag/资产及下载核验继续执行。普通权限或工具缺口只影响其未覆盖的交互结论，不自动否定已通过的代码结果。

### 验证复用与执行

本地先执行针对性测试，CI 负责平台回归。普通 PR 不默认生成安装包；版本、打包路径发生变化或需要给报告者试用时生成。发布工作流仍从最终 tag 提交构建正式资产。已通过的检查只在新改动、实际失败或新证据要求时补跑，不在本地、子 Agent、主 Agent 和 CI 各执行一遍全套。

需要试用包时，在 Actions 的 CI 页面选择目标分支并手动运行，勾选 `build_installers`；通过后下载该次运行的 DMG 和 Setup，产物保留七天。手动运行不勾选时仅执行回归。版本、打包或未知路径变更自动生成两端安装包；无法确认变化范围时也保守生成，不因分类失败省略构建。

实现、集成和候选验收可以并行：等待 CI 时推进下一个独立修复；只有交付受阻的批次等待原生环境，其他开发继续。同一原生桌面由单一操作者使用。PR 检查通过或失败由通知驱动，不反复查询状态或用重复推送触发重跑。每次优化用实际 job 耗时衡量，不以减少安全断言换取速度。

- 版本 PR 同步六处版本源、当前版本断言、两个平台的 changelog，以及中英文两份版本说明。平台无行为变化时如实注明。
- 评审两份说明是否与最终合并范围一致，尤其是平台差异、贡献者和升级注意事项。不要把未合入或留待后续的功能写入本版。
- `release.yml` 在创建 tag 和构建之前检查两份版本说明文件非空；缺失任一语言会阻止发布。内容准确性及翻译一致性由版本 PR 评审负责。
- main 上的发布工作流从同一提交构建 DMG / Setup、生成 `SHA256SUMS.txt`，将完整英文版本说明置顶并保留中文入口，再追加英文下载表和安装指引。手动发布同样使用英文文件，不依赖 GitHub 自动生成的提交列表代替用户说明。不要手工上传工作目录中的安装包。
- 发布后确认 GitHub Release 已公开、语言链接可访问、说明顺序正确，两个安装包及校验文件可下载。已公开版本不由工作流覆盖；后续版本继续使用同一规范。
