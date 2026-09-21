# AGENTS.md

## 项目概述

HarmonyOS 输入法应用 (IME Kit)，使用 DevEco Studio 开发，ArkTS 语言。
SDK: 6.1.0 (API Version 23)。

## 本地 SDK 查询（严格执行，遇到错误必须执行）

不确定某个 API 怎么写（接口签名、参数类型、枚举取值、d.ts 声明细节）时，**先翻本地 SDK**，路径：`/mnt/d/HarmonyOS/OpenHarmony/SDK/23`。

- `ets/api/`：ArkTS 系统 API 的 `.d.ts` 声明（如 `@kit.IMEKit.d.ts`、`@ohos.inputMethodEngine.d.ts`），是接口签名、参数/返回类型、枚举常量的权威来源。
- `ets/component/`：**ArkUI 组件声明**（button.d.ts、gesture.d.ts、grid.d.ts 等），写 ArkUI 布局/手势时的权威来源——文档没写清的细节先查这里，不要凭记忆臆想。
- `js/api/`：JS API 声明；`native/`：Native 头文件；`toolchains/`：编译工具链。

用法：用 Grep/Glob 在 `ets/api` / `ets/component` 下搜接口名（如 `grep -n "interface ButtonInterface" /mnt/d/HarmonyOS/OpenHarmony/SDK/23/ets/component/button.d.ts`），直接读 `.d.ts` 里的注释和类型定义。

## 剪贴板（重要权限结论，勿再调研）

- **应用内置输入法读不了剪贴板**：`ohos.permission.READ_PASTEBOARD` 是受限权限，官方规定**仅系统级输入法可申请，应用内置输入法不能申请**（见华为受限权限清单）。
  > ⚠️ 术语辨析：华为的"**系统级输入法**"指随系统预置、平台签名的系统应用（如小艺输入法）；本项目是 `InputMethodExtensionAbility` 普通应用形态的三方输入法——虽然能在任何应用弹出、出现在输入法切换列表，权限审核里仍算"应用内置输入法"。**例外：PC/2in1 设备上所有应用均可申请 READ_PASTEBOARD**（首次默认授予），将来 PC 版可按设备类型分支实现自动读取。
  > 本项目唯一合规的读取途径是 **PasteButton 安全控件**（点击后 10s 临时授权）。
- `pasteboard.on('update')` 监听和 `getChangeCount()` **不需要权限**——可以探测"有新复制"但读不到内容。所以剪贴板历史只能在 PasteButton 读取时写入，**不可能做到"复制即自动记录"**（用户曾要求，已确认不可行并解释）。
  > 补充结论（用户曾提议"复制时自动触发粘贴动作来记录"，已否决）：不可行。① 所有读 API 都在粘贴板服务端做同一权限校验，无客户端绕路；② PasteButton 的 10s 临时授权绑定真实用户手势，无法编程触发。
- 预览条行为（用户定稿，2026-09 两次大改后最终版）：**不做内容预览**（缓存滞后、预上屏两步确认均被真机否决，"十分抽象"）——复制后顶栏出现的只有一个**文字版 PasteButton（`PasteButton({ text: PasteDescription.PASTE })`，胶囊大键）+ ×**，单击经 10s 临时授权读系统当前真实剪贴板**直接上屏**，一步到位，读完行自动消失；× 关闭本行一次性提示，下一条新复制才再出现。易按的文字键**必须是 PasteButton 安全控件**（普通组件点击拿不到读取授权），SDK 支持 icon+text 组合与 buttonType 定制（`ets/component/paste_button.d.ts`）；**安全控件没有 `layoutWeight`**，要撑满宽度需外套普通 Row 吃权重、内部 `width('100%')`。
- **预上屏（setPreviewText 两步确认）方案已被用户否决，勿再引入**：`setPreviewText`/`finishTextPreview` 在 **InputClient** 上（不在 InputMethodAbility 上，查 SDK 要确认外层 interface 归属）；技术上可行，但**预上屏文本在编辑框里的外观与已提交文本无异**，"已预上屏待确认"是用户看不见的状态，两步确认的心智模型会崩坏（真机反馈"十分抽象"）。留档的 API 知识：部分编辑框抛 12800011 需捕获回退 `insertText`；`Range{-1,-1}` 表示光标处（API 12+ 有 Sync 版）；PasteButton 读成功会清 gUnread，若行显示条件只依赖 `clipboardHasNew` 会在确认前消失（pending 保活坑）。
- **短信验证码无官方 API 对三方输入法开放**（系统不暴露短信内容）。合规做法：从剪贴板文本识别验证码（`common/VerifyCode.ets`，只认"验证码/校验码/code"上下文邻近的 4-8 位数字或纯 4-8 位数字），在粘贴板面板提供一键填入。

## 开发经验与陷阱（非一定是描述的问题，需勤改进）

- **ArkUI 手势枚举**：`SwipeDirection` 只有 `None/Horizontal/Vertical`，**没有 Left/Right**。滑动方向用 `SwipeGestureEvent.angle` 判定（x 轴正向为 0°，逆时针增大：右滑≈0°，左滑≈±180°）。
- **`Button()` 无参构造合法**：`ButtonInterface` 有 `(): ButtonAttribute` 重载，做空背景按键（如空格条）可以直接 `Button()` 不给文字。
- **`GridItem.columnStart/columnEnd` 是 0 基**索引，且是格子索引不是像素。
- **面板层陷阱**：`InputState` 的 `inputBackspace/inputSpaceOrCommit/inputReturn/inputSelectCandidate` 等会回调 `onToolbarLayer(COLLAPSED)`。在符号/数字等自定义面板内调用这些函数后，必须手动把 `toolbarLayer` 恢复成当前面板层（见 `KeyboardPage.keepPanelLayer`），否则用户按一下退格/空格就被踢回主键盘。
- **IME 面板高度与系统导航条**：输入法面板窗口底部会被系统导航条/输入法切换条**覆盖**。2026-09 两轮重构后定为**显式预算方程**（`common/LayoutMetrics.ets` v2）：`available = H − SAFE_BOTTOM_BASE(16) − extras(面板声明)`；`used = rows×keyH + gaps×gap`；**残留显式分配**——取整残差(≤divisor)吃进行距，键高压缩(keyScale<1)产生的大残留全部归底部，`bottomPadding = safeBottom + bottomExtra` 是"离系统条多远"的唯一可计算变量，面板最外层统一 `padding({ bottom: bottomPadding })`，**不要把避让藏进键高除数**。每个键面板用 `PanelSpec { rows, gaps, extras }` 声明预算（主/数字 = 5,4,0；符号 = 5,5,3 进度条），`computeMetricsPair` **只解一次键高**（按两个 spec 最紧约束 + keyScale × **KEY_GROWTH(1.1)**——2026-09 用户定稿：每键 +10%、总量 +0.5 键高，超预算由 maxKeyH 钳制），主/符号/数字/工具栏/底栏严格同高，符号面板只有 symGapSize/symBottomPadding 独立一份，底栏都精确落底。**行距唯一产生点是 `common/KeyRow.ets`**（@Prop gap/hPad + @BuilderParam，margin-top）——所有键行经 KeyRow 包裹，按键只留水平 margin，容器不得各自 padding({top:gap})；改垂直间距只动 KeyRow。D：键高倍率(0.85~1.2)+底部微调(±12)+**面板总高倍率(0.8~1.25，panelScale)** 经 `common/LayoutSettings.ets`（preferences 持久化）作为 `computeMetricsPair` 输入参数，设置 UI 在 Index 页"键盘外观"卡片。**设置热生效机制**：IME 进程里 KeyboardPage.aboutToAppear 只跑一次（setUiContent 仅面板创建时调用一次），设置页写完 preferences 后 IME 进程必须重读——`InputMethodService` 在每次 `inputStart` 调 `loadLayoutOptions()` → `subscribeLayoutOptions` 订阅回调热更新键盘页 metrics + 按新 panelScale `resizePanelToCurrentDisplay()`（物理键盘模式下不 resize，悬浮候选窗尺寸另有逻辑），所以"下次唤起键盘生效"。**面板总高由 `resizePanelToCurrentDisplay()` 控制**（屏幕高 × rate(0.47/0.35/0.48) × panelScale，px），不在 LayoutMetrics 里。onAreaChange 只认 >2px 显著变化且键高向下取整，同高度重复回调忽略；首帧用 `DEFAULT_KEY_HEIGHT` 保守值。面板骨架已统一：工具栏各层 + 数据驱动共享底栏 `panelBottomBar`/`BarKeyDef`，按键按压缩一 `stateStyles({ pressed })`（白键 #e3e3e3 / 底栏灰 #c8c8c8 / 功能灰 #cfcfcf / 回车 #3a73ae）。**仍须遵守**：内容从上往下普通 Row 堆叠（经 KeyRow）+ 固定键高，不要用 Grid 装键盘按键（Grid 在该面板环境下出现了无法解释的行高/留白异常），不要在容器上挂纵向 `layoutWeight(1)`（会把底栏顶进系统条区域）。SAFE_BOTTOM_BASE=16 是用户定稿的取舍值（键高优先于底部精度；底部过高/被挡先用设置项 ±12 微调），若换设备被遮挡再调这里。
- **失败教训（勿重蹈）**：① 曾用 `getWindowAvoidArea(TYPE_NAVIGATION_INDICATOR)` 查避让区做底部 padding——方向官方但**异步 Promise 返回后重算键高，导致同一面板键高在两版间跳动**（同构面板渲染出两种布局）；若再用，必须在初次布局前同步拿到值。② API 23 的 `UIContext` 没有 `getWindow()` 方法。③ ~~面板内容总高要算进进度条等额外开销~~（2026-09 已由 PanelSpec.extras 显式预算解决：符号面板声明 extras=3 + gaps=5，与 KeyRow 布局一一对应，符号面板不再下探系统条）。④ @Builder 多参数按值传递、不随 @State 刷新——**键高的派生值（字号等）必须在 Builder 内部经 `this.*` 计算，不得作为参数传入**，否则键高自适应后字号冻结在首帧值。
- **构建与签名**：WSL 里没有 hvigor 工具链（hvigor 只随 DevEco 发布，npm 装不到），构建一律在 DevEco Studio（Windows 侧）做。`SignHap` 报 `Invalid storeFile value` 说明 `build-profile.json5` 里签名文件路径失效（常见于配置从别的机器/环境带过来）；修复：DevEco → File → Project Structure → Signing Configs → 勾选 Automatically generate signature（需登录华为账号）重新生成本地 p12/cer/p7b。只想验证编译时把 `signingConfigs` 清空即可，hvigor 会 WARN 跳过签名（产物未签名，不能装真机）。⚠️ 清空后重新自动签名，IDE **只会重写 signingConfigs 块，不会恢复 product 里的 `signingConfig` 引用**——需在 build-profile.json5 的 product 中手动加回 `"signingConfig": "default"`，否则产物仍未签名。验证签名材料是否真生成：查看 `C:\Users\<用户>\.ohos\config\` 下是否有与配置同名的 .p12/.cer/.p7b。

## 键盘布局参考资料

- 参考截图：`other/参考键盘布局/`（23 张，符号/数字键盘布局的字面依据）
- **转录文件：`other/参考键盘布局/键盘布局转录.md`**——全部截图的逐键文字转录 + 存疑字符清单。复刻布局时先读它，不要重复识图；存疑字符实现前用原输入法核对。
- 符号键盘统一结构：工具栏 8 图标（🕐 1?# ( ) → ±÷ ① ◇ [全]）；符号区 10×2 + 行3 8键 + 退格占 9-10 列；底栏 `ABC | , | 12/34 | 空格 | . | 回车`；进度条分页。竖向数字键盘：5 列（左 + - *，右 / ␣ ⌫），底栏 `ABC , !?# 0 = . →`，"保存状态"直到按 ABC。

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
