# Agent Note: 物理键盘、候选面板与码表来源

Status: implemented

## Problem

输入法需要同时支持软键盘、PC 和外接物理键盘，并保持中英文状态、候选选择、删除和面板位置一致。IME Kit 对面板数量、子窗口、重复事件和部分设备接口有明确限制；虎码码表还有来源优先级、排序和去重要求，分别实现容易出现平台行为分歧。

## Decision

`InputMethodAbility.on('inputStart')` 的第二个参数统一使用 `inputMethodEngine.InputClient`，插入、删除和回车逻辑共享这一类型。隐藏键盘使用 `KeyboardController.hide()`。

物理键盘通过公开 `inputDevice.getDeviceList()`、`getKeyboardType()` 和 `on('change')` 检测，类型判断使用 `inputDevice.KeyboardType.ALPHABETIC_KEYBOARD`。系统重复 `keyDown` 优先于本地定时器；本地定时器只在系统没有重复事件时使用。重复延迟和速率尝试读取 `getKeyboardRepeatDelay()` 与 `getKeyboardRepeatRate()`，普通包遇到系统接口权限错误时采用默认值。

组合输入中数字 `1-9` 选择对应候选，`;` 选择第 2 候选，`'` 选择第 3 候选。候选选择键、Shift、Ctrl、Alt、Meta、CapsLock、Enter、Esc、Tab 不参与重复。Backspace 与 Forward Delete 分别进入统一的光标前后删除流程。

`input_method_config.json` 声明中文和英文两个子类型，并使用不同 `label`。单独按下 Shift 时通过 `switchCurrentInputMethodSubtype()` 同步系统状态与内部中英文状态；中文存在编码时 Shift 只提交原码。英文标点使用半角，中文 Shift 组合标点优先采用 Rime 全角映射。

### 面板与候选窗

单个输入法只创建一个 `SOFT_KEYBOARD` 面板和一个 `STATUS_BAR` 面板。物理键盘候选窗复用软键盘面板，通过 `changeFlag(FLG_FLOATING)`、`adjustPanelRect()`、`resize()` 和 `setUiContent()` 调整。`KeyboardDelegate.on('cursorContextChange')` 提供光标坐标与高度，候选窗优先放在光标下方，越界时放在上方。输入法面板不使用子窗口、`CustomDialog` 或 `window.createWindow`。

### 码表

码表统一从官方 Fcitx5 TXT 导入，具体路径、格式和构建规则见 [TXT 码表导入与构建](2026-12-16-text-code-table-pipeline.md)。单码 `a` 精确查询 `a`，第一候选为“来”，随后插入符号候选 `!` 和 `'`，保证虎单与虎词的 `;`、`'` 选择键都能上屏符号。

软键盘和物理键盘共用的编辑时序见 [退格与清空手势](../bug-fix/2026-12-16-backspace-and-clear-gesture.md)。

## Alternatives considered

- **为物理键盘候选窗创建第二个软键盘面板或子窗口** — 候选窗可以拥有独立尺寸和位置；官方限制面板数量，输入法面板也不支持子窗口，因此复用现有软键盘面板。
- **完全由本地定时器模拟物理键盘连发** — 节奏可以统一控制；系统已经提供重复事件时会产生重复输入，因此系统事件优先，本地定时器只补充缺失事件。

## Consequences

- **收益**：两种键盘共享会话、候选和删除规则，候选窗符合面板限制，码表顺序可重复生成。
- **代价与已知上限**：物理键盘重复能力依赖系统事件，设备接口权限差异需要保留默认参数；候选窗复用软键盘面板使位置和尺寸管理更集中。若公开 IME Kit 增加独立候选面板或连发接口，可以重新评估这些适配。

## Verification

实现入口为 `entry/src/main/ets/inputmethod/InputMethodService.ets`、`common/PhysicalKeyboardState.ets` 和 `tools/build_codetable.js`。`devecocli check arkts` 与 `devecocli build` 验证公开 API 类型和码表资源可编译；外接键盘、系统重复事件与光标旁候选窗需要对应设备验证。
