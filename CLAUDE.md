# CLAUDE.md

## 项目概述

HarmonyOS 输入法应用 (IME Kit)，使用 DevEco Studio 开发，ArkTS 语言。
SDK: 6.1.0 (API Version 23)。

## 文档查询策略

本项目核心依赖是华为 HarmonyOS 官方文档。开发过程中涉及 API 用法、接口签名、参数含义、版本差异、示例代码等问题时，**必须优先调用本地离线检索工具 `hmos-docs-search`（见下）**；本地搜不到时再回退到 WebSearch 联网查询。

### 首选：本地离线检索（hmos-docs-search）

数据来源：`@deveco/deveco-cli@1.0.0` npm 包内的 `docs.zip`（2026-06 快照），覆盖 6 个 catalog 共 22534 个 .md，已解压到 `/mnt/linux_share/code/DevEcoStudioProjects/harmonyos-docs/docs/`。

**调用方式**

工具路径：`/mnt/linux_share/code/DevEcoStudioProjects/harmonyos-docs/bin/hmos-docs-search`

> ⚠️ **智能体调用必须用绝对路径**。工具已写入 `~/.bashrc`，但 Claude Code 的 Bash 工具不会 source 用户 rc 文件，相对路径或裸命令 `hmos-docs-search` 会失败。

```bash
HMOS=/mnt/linux_share/code/DevEcoStudioProjects/harmonyos-docs/bin/hmos-docs-search

# 关键词搜索（多个关键词 = OR 匹配，大小写不敏感）
$HMOS search inputMethodEngine.getKeyboardDelegate
$HMOS search "实现一个输入法" --catalog 开发指南
$HMOS search "物理键盘" --catalog FAQ -n 5

# 按文档 ID 读全文（path 是 search 输出里的 path，去掉 .md 后缀）
$HMOS read 开发指南/IME_Kit_输入法开发服务/实现一个输入法应用/inputmethod-application-guide

# JSON 输出（智能体解析更稳）
$HMOS search inputMethodEngine --catalog API参考 --format json -n 5

# 列出 6 个 catalog
$HMOS catalog

# 其它
$HMOS path    # docs 根目录
$HMOS stats   # 统计概览
```

**catalog 别名（更短更好记）**

| 别名 | 真实目录 |
|---|---|
| `guide` / `guides` / `开发指南` | 开发指南 |
| `api` / `ref` / `API参考` | API参考 |
| `best` / `最佳实践` | 最佳实践 |
| `faq` | FAQ |
| `changelog` / `变更预告` | 变更预告 |
| `release` / `版本说明` | 版本说明 |

**重要约束**

- **精确查询务必带 `--catalog`**：单 catalog < 4000 文件稳跑；全 docs 2.2 万文件首次遍历会触发 SMB fd 限制，工具自动 fallback 到逐 catalog 串行（能用但慢 5-10 倍）。
- **JSON 解析路径**：`output.results[].path` 是相对 docs 根的路径（如 `API参考/IME_Kit_.../js-apis-inputmethodengine.md`）；要读全文时去掉 `.md` 后缀喂给 `$HMOS read`。
- **版本组织**：本地文档**不按 V23 标签**，按发布日期分目录（`5_0_x`/`6_0_x`/`6_1_x`/`26_0_0`）。搜当前 API 23 对应内容时加版本关键词过滤（如 `search "输入法" 6_1`）。API 23 对应 SDK 6.1.0，主要在 `6_1_*` 和 `26_0_0` 目录里。
- **环境变量**：`HMOS_DOCS_DIR` 覆盖 docs 根目录；`RG_BIN` 指定 ripgrep 路径（脚本会自动探测 nvm 下 codex 自带的 rg）。
- **已知缺漏**：解压时 Scenario_Fusion_Kit 子目录下 65 个文件因 SMB fd 限制未解压（与本项目 IME Kit 无关）。

### 兜底：WebSearch 联网查询

仅在以下场景回退到 WebSearch：
- 本地搜不到（preview/Beta 阶段新增 API、跨版本新接口）
- 需要 device.harmonyos.com 英文原版（中文版搜不全时）
- 需要 OpenHarmony Gitee 仓库（`gitee.com/openharmony/docs`）的可运行示例代码

### 关键前提

- **WebFetch 对 developer.huawei.com 被拦截**，只能通过 WebSearch 的搜索摘要获取内容。因此需要靠多角度并行搜索来补偿，从同一页面提取尽量完整的代码和说明。
- **WebFetch 对 device.harmonyos.com 可能可用**，该域名为英文版文档，可作为备选路径获取完整页面内容。

### 文档 URL 模式

| 文档类型 | URL 模式 |
|---------|---------|
| 开发指南 | `developer.huawei.com/consumer/cn/doc/harmonyos-guides-V{version}/...` |
| API 参考 | `developer.huawei.com/consumer/cn/doc/harmonyos-references-V{version}/...` |
| 常见问题 | `developer.huawei.com/consumer/cn/doc/harmonyos-faqs-V{version}/...` |
| 架构指南 | `developer.huawei.com/consumer/cn/doc/architecture-guides/...` |
| 最佳实践 | `developer.huawei.com/consumer/cn/doc/best-practices-V{version}/...` |
| 英文版文档 | `device.harmonyos.com/en/docs/...` |

### 搜索策略（重要）

由于 WebFetch 不可用，每次查一个 API 或功能时，**并行发起多路搜索**，从不同角度提取同一个页面的完整内容：

1. **指南 + 参考双线并行**：同时搜索 `<功能名> site:developer.huawei.com harmonyos-guides` 和 `<类名/接口名> site:developer.huawei.com harmonyos-references`，一份获取用法示例，一份获取准确签名。
2. **中英文双线并行**：中文搜 `developer.huawei.com`，英文搜 `device.harmonyos.com`，两边内容可能互补。英文版 WebFetch 可直接读取完整页面。
3. **API 精确搜索**：用完整的类名.方法名 或 import 路径作为关键词（如 `inputMethodEngine.getKeyboardDelegate`、`@kit.IMEKit`），提高命中精度。
4. **OpenHarmony Gitee 官方仓库兜底**：华为开发者官网的 API Reference 页面经常搜索不到或内容不完整，此时搜 `<关键词> site:gitee.com/openharmony/docs`，OpenHarmony 官方文档仓库中有完整的 API 参考（`js-apis-inputmethodengine.md`）和带可运行示例代码的开发指南（`inputmethodextentionability.md`），里面包含准确的接口签名、参数含义和示例。
5. **版本号灵活尝试**：优先搜项目对应的 API Version (V23)，若未找到则去掉版本号搜最新版，再检查版本差异。
6. **FAQ 兜底**：遇到报错信息或边界行为，额外搜 `<关键词> site:developer.huawei.com faqs`。

### 关键经验：API 命名对齐官方示例

HarmonyOS IME Kit 的 API 命名可能与直觉不符，**涉及 API 调用时必须查官方示例代码验证**，不要凭其他平台的命名习惯推测。典型案例：

- **退格删除**：官方示例使用 `client.deleteForward(1)` 而非 `client.deleteBackward(1)`。尽管直觉上 "Backward = 向后/向左删除 = 退格"，但 HarmonyOS 实际实现中退格功能对应 `deleteForward`。参考：`gitee.com/openharmony/docs/blob/HEAD/zh-cn/application-dev/application-models/inputmethodextentionability.md`
- **回车键**：不要用 `client.insertText('\n')` 硬编码换行。正确做法是 `client.getEditorAttribute()` 获取编辑器配置的 `enterKeyType`，再调用 `client.sendKeyFunction(attr.enterKeyType)`。系统会根据编辑器类型自动适配：聊天框发送、文本框换行、搜索框搜索。`ENTER_KEY_TYPE` 常量值：UNSPECIFIED=0, GO=2, SEARCH=3, SEND=4, NEXT=5, DONE=6, PREVIOUS=7, NEWLINE=8。

### 本项目输入法实现约束

- **API 23 类型优先用新接口**：`InputMethodAbility.on('inputStart')` 回调的第二个参数是 `inputMethodEngine.InputClient`，不是已废弃的 `TextInputClient`。共享会话类型、插入/删除/回车逻辑都要跟 `InputClient` 对齐。
- **隐藏键盘使用 `KeyboardController.hide()`**：`hideKeyboard()` 是废弃接口；新代码必须调用 `hide()`。
- **物理键盘检测**：使用公开 `@kit.InputKit` 的 `inputDevice.getDeviceList()`、`inputDevice.getKeyboardType()`、`inputDevice.on('change')`，判断 `inputDevice.KeyboardType.ALPHABETIC_KEYBOARD`。不要硬编码枚举值，否则 PC/2in1/外接键盘场景容易误判。
- **面板数量限制**：官方文档说明单个输入法只允许创建一个 `SOFT_KEYBOARD` 面板和一个 `STATUS_BAR` 面板。不要为了候选窗再创建第二个软键盘面板；PC/外接键盘候选窗应复用软键盘面板，按需 `changeFlag(FLG_FLOATING)`、`adjustPanelRect()`、`resize()`、`setUiContent()`。
- **候选窗定位**：光标旁候选窗使用 `KeyboardDelegate.on('cursorContextChange')` 获取 `x/y/height`，再将软键盘面板切到 `FLG_FLOATING` 并放置在光标下方，越界时放到光标上方。不要使用子窗口、`CustomDialog` 或 `window.createWindow`；官方明确输入法面板不支持子窗口。
- **候选选择键**：物理键盘中文组合态下，数字 `1-9` 选对应候选，`;` 选第 2 候选，`'` 选第 3 候选。单码 `a` 必须精确查 `a`，候选顺序为码表第一候选“来”，再在第一候选之后插入符号候选 `!`、`'`，确保虎单/虎词模式下 `;` 和 `'` 都能上屏符号。
- **中英文状态同步**：`input_method_config.json` 需要声明中文/英文两个子类型，且两个子类型必须使用不同 `label`（中文显示“虎码”“英文”），否则系统状态栏菜单可能合并成一个方案。物理键盘单独按下 Shift 时使用 `inputMethod.switchCurrentInputMethodSubtype()` 同步系统状态栏图标与内部 `englishMode`；中文有编码时 Shift 只提交原码，不切换英文。英文模式物理键盘标点为半角，中文模式物理键盘 Shift 组合标点优先按 Rime 全角标点输出。
- **物理键盘长按重复**：公开 IME Kit 只暴露 `KeyboardDelegate.on('keyDown'|'keyUp')` 与 `InputClient.insertText/deleteForward/deleteBackward` 等能力，没有输入法侧“按住自动重复输入”专用 API。系统重复 `keyDown` 到来时必须优先按系统事件处理；本地定时器只作为系统不下发重复事件时的兜底。重复延迟/速率优先读取 `inputDevice.getKeyboardRepeatDelay()`、`inputDevice.getKeyboardRepeatRate()`，但这两个在官方文档中属于 `inputDevice-sys.md` 系统接口，普通包可能抛 `202 SystemAPI permission error`，必须捕获并回退默认值。候选选择键（组合态下 `1-9`、`;`、`'`）、Shift/Ctrl/Alt/Meta/CapsLock、Enter、Esc、Tab 不应重复。Backspace 使用 `deleteForward(1)`，Forward Delete 使用 `deleteBackward(1)`，不要混用。
- **Rime/fcitx5 码表来源**：码表构建以 `other/rime` 为第一来源，`other/fcitx5` 只补缺。生成脚本必须解析 Rime `columns`，按权重与出现顺序稳定排序，同一编码内必须去重并过滤 UTF-8 替换字符。
- **字体一致性**：候选区、按键气泡和符号键盘应优先使用随包字体 `TH-Feon.ttf`；emoji/颜文字使用 `NotoColorEmoji-Regular.ttf` 兜底。注册字体要通过当前 UIContext 的 `getFont().registerFont()` 和 `$rawfile()`，不要使用已废弃的全局 `font.registerFont()`。
