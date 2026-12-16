# Agent Note: 键盘状态、几何与组件职责

Status: implemented

## Problem

输入法面板同时处理编码、候选、窗口切换、按键手势和设置热更新。键位各自计算位置会产生半像素错位与行高差异；输入状态持有窗口状态会把一个编辑框的编码带到另一个编辑框；组件更新范围过大会让每次按键重绘整页。ArkUI 的状态刷新和布局约束还会使看似等价的写法停留在首帧。

## Decision

`InputState` 负责编码引擎、中英文、引号配对、拼音反查和编辑历史，通过 `subscribeRefresh` 广播输入状态。拼音反查的组合规则见 [面板内拼音反查与虎码提示](../feature/2026-12-16-pinyin-reverse-lookup.md)。`KeyboardPage.window` 负责 `keyboard`、`symbol`、`emoji`、`emoticon`、`clipboard`、`edit`、`expanded` 七种窗口。`inputStart` 与 `inputStop` 调用 `resetInputSession()`；`inputStart` 同时调用 `resetEditHistory()`，并按 `inputPattern` 选择文字或数字键盘。数字类型只比较 `inputMethodEngine.PATTERN_NUMBER` 与 `PATTERN_NUMBER_DECIMAL`，URI 等其他类型进入文字键盘。邮箱与 URI 自动使用英文，返回其他输入类型时恢复之前的语言；`editorAttributeChanged` 使用同一套输入类型处理。物理键盘开始组合输入时回到键盘窗口。

`common/LayoutMetrics.ets` 的 `computeGeometry()` 是全部键位坐标与尺寸的来源。面板高度五等分，第一行是工具栏条，其余四行是窗口区域；条内底部为 40vp 控件行，上部为预编辑行。水平方向使用十格半格点阵，`cellWidth(geo, h) = h × u / 2`，格宽 `u` 取偶数，所有尺寸经 `px()` 以像素字符串下发。文字键盘和数字键盘共用这套点阵，选择器分别使用 10、7、4 列，文本编辑窗口使用 4 列 × 3 行。

面板总高由 `resizePanelToCurrentDisplay()` 根据屏幕高度、方向倍率和 `panelScale` 计算。`onAreaChange` 的内容区单位经 `UIContext.vp2px` 换算后传入几何计算，首帧使用 `DEFAULT_GEO`。底部避让包含用户留白与取整余数。`LayoutOptions` 由 `LayoutSettings` 持久化到 preferences `keyboard_layout`；每次 `inputStart` 重读设置，订阅回调重算几何、输入方案和面板高度。影响按键渲染或手势的设置写入 `geo.keyTag`。

### 组件与刷新

- `KeyCell` 统一绘制按键、预览、弹出网格、菜单并管理手势状态；弹出位置夹在面板边界内。
- `TopBar` 管理 title、candidate、idle 三种状态与方案标签气泡。
- `KeyboardWindow` 分别创建文字和数字键盘实例；`PickerWindow`、`ClipboardWindow`、`TextEditWindow`、`ExpandedCandidateWindow` 管理各自窗口。
- 窗口、布局和页码等低频状态保留在 `KeyboardPage`，候选和按键细节由子组件订阅刷新。
- 四行 `KeySpec` 保存在 `KeyboardWindow` 的 `@State rows`，在 `aboutToAppear`、`@Watch`、`setCaps` 和输入状态回调中重算。属性闭包与 `ForEach` 数据参数读取 `this.rows`。
- `KeySpec.key` 编入文字、大写、引号、中英文和 `geo.keyTag`。大写键由 `CapsKey` 保持固定键名，双击判定与长按定时器得以保留。
- 几何派生值在组件内部经 `this.*` 计算。`build()` 中按值求值后传给 `@Builder` 的多参数不会随状态刷新。

### 视觉、字体与触感

按键文字直接绘制在 `kb_bg` 上，按下高亮使用 `kb_press`；空格使用 `kb_space`，回车和激活状态按键使用 `kb_accent`。工具栏及其他窗口使用 `kb_strip`。深色模式使用同名资源。

图标统一来自随包 `MaterialSymbolsRounded.ttf`，码位定义在 `common/Fonts.ets`。字体 em 必须至少为 1000，避免 TrueType 坐标取整破坏细描边。增减图标时修改 `.hvigor/icons-build/build-material-icons.js` 的码位表，并用同目录脚本生成和检查字体。文本字体使用 `LXGWWenKaiGBScreen.ttf`，ASCII 按键与编码使用 `NotoSans-Regular.ttf`，emoji 交给系统彩色字体。字体通过当前 UIContext 的 `getFont().registerFont()` 与 `$rawfile()` 注册。

`triggerHaptic(kind)` 支持 press、longPress、repeat、keyUp。按键触感只在 `KeyCell` 触摸事件中触发，工具栏按钮在点击时触发 press。零时长使用系统预设反馈，设备不支持时使用 10ms 短振动；自定义时长与强度使用相应振动参数。

### ArkUI 实施约束

- 键盘按键使用 `Row`，滚动列表使用显式高度。
- `Column` 包裹按键内容时显式设置 `.justifyContent(FlexAlign.Center)`。
- 选择器分页进度条设置 `hitTestBehavior(HitTestMode.None)`。
- 非对称过渡使用 `TransitionEffect.asymmetric(出现效果, 消失效果)`。
- 成员名避开 `gesture`、`width`、`height`、`padding` 等基类方法名。
- `Button()` 支持无参构造；`GridItem.columnStart/columnEnd` 使用 0 基格子索引。
- `SwipeDirection` 使用 `None/Horizontal/Vertical`，左右方向通过 `SwipeGestureEvent.angle` 判定。
- 初次布局需要同步确定避让尺寸；异步查询后重算键高会使同一面板出现两种布局。
- API 23 的 `UIContext` 不提供 `getWindow()`。

交互行为由 [fcitx 键盘交互](../feature/2026-09-21-fcitx-keyboard-interactions.md) 记录，编辑框时序由 [退格与清空手势](../bug-fix/2026-12-16-backspace-and-clear-gesture.md) 记录。

## Alternatives considered

- **各键位自行计算尺寸** — 可以按布局局部调整，实现表面直接；不同组件会产生取整与留白差异，几何设置也无法统一热更新，因此采用单一几何来源。
- **使用 Grid 装键盘按键** — Grid 能表达列宽和跨列；该面板环境出现过无法解释的行高与留白异常，因此键盘按键使用显式坐标和 `Row`。
- **让输入状态持有全部窗口状态** — 单一对象便于读取全部状态；输入会话与窗口生命周期会互相污染，并扩大每次按键的刷新范围，因此拆分输入状态与窗口状态。

## Consequences

- **收益**：键位、字号、设置热更新和组件刷新具有统一来源；编辑框切换时输入状态可以整体作废，按键更新范围保持局部。
- **代价与已知上限**：新增按键必须同时维护几何、规格键名和组件职责，ArkUI 写法受到较多约束。若官方布局组件修复面板行高问题，可以重新评估 Grid；若状态管理版本变化，必须重新验证 `@State` 与 `@Builder` 刷新行为。

## Verification

`devecocli check arkts` 检查组件属性、状态类型与 API 签名；`devecocli build` 编译全部键盘组件。布局核对以 `entry/src/main/ets/common/LayoutMetrics.ets`、`KeyboardWindow.ets` 和 `KeyCell.ets` 的实际几何与键名为入口。
