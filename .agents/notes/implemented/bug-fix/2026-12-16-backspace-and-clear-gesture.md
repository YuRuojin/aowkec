# Agent Note: 退格删除与上滑清空手势

Status: implemented

## Problem

光标位于编辑框时，退格偶尔持续无效。编辑框会延迟执行插入和删除，长按连发又会并发启动特殊字符删除；多个任务读取同一段文本后，后续输入可能越过尚未提交的退格。上滑清空还与副键滑动共用 36vp 距离，连发开始后会阻断手势，“清空”两字在 38vp 气泡内换成竖向两行。

## Decision

退格独立调用 `deleteForward(1)`，特殊字符核对使用 `EDIT_SETTLE_MS`。新输入会话、上滑清空、上屏和每次退格都会作废旧补删，任务必须同时匹配会话序号、退格序号与 `InputClient`。普通上屏和退格调度由 [非阻塞退格与异步补删](2026-12-16-nonblocking-backspace.md) 维护，三方编辑框读取失败时的删除入口由 [三方编辑框兼容性](2026-12-16-third-party-editor-compatibility.md) 补充。

退格使用官方 IME Kit 的 `deleteForward` 删除光标前文本。普通 BMP 字符一次删除一个码元；代理对、emoji 序列成分和 `\r\n` 先删除 1，再按光标回退的码元数核对。`editorDeletesByCodePoint` 在每个输入会话重新判定：按 UTF-16 码元计数的编辑框删除完整码元数；按码点计数的 ArkUI 编辑框删除 1。增补平面字符、emoji 序列、撤销与重做统一使用这套计数规则，调用方通过 `safeDeleteOneBeforeCursor`、`safeDeleteOneAfterCursor` 和 `clearAllText` 操作文本。

清空通过异步 `getForward`、`getBackward` 读取文本，再调用异步 `deleteForward` 和 `deleteBackward`，具体规则见 [异步清空与独立代理对补删](2026-12-16-async-clear-and-surrogate-repair.md)。回车通过 `getEditorAttribute().enterKeyType` 与 `sendKeyFunction` 交给编辑框处理。

### 清空手势

退格上滑清空使用独立的 20vp 阈值。`KeyCell` 直接记录按下位置到当前位置的纵向位移，松开时补齐最后一段位移；清空只检查退格键的向上距离，与副键方向和阈值累计次数无关。连发期间仍处理上滑，跨过阈值后停止连发并允许松开时清空。清空预览气泡使用两倍标准预览宽度，文字限制为单行。

字母副键滑动仍使用 36vp，反向滑动只保留原按键气泡，并显式阻止松开时触发主键点击。横向步进仍为 10vp。

键盘总体交互见 [fcitx 键盘交互](../feature/2026-09-21-fcitx-keyboard-interactions.md)，物理键盘事件入口见 [物理键盘与码表](../architecture/2026-09-20-physical-keyboard-and-code-table.md)。

## Alternatives considered

- **保留并发延迟核对** — 普通字符路径较短，特殊字符可以独立核对；长按连发会读取过期文本并交错提交，后续上屏还可能改变删除目标，因此退格使用独立异步操作。
- **全部使用同步接口** — 代码顺序直观；官方文档说明同步接口阻塞主线程并建议优先使用异步接口，因此主要上屏和退格使用 Promise，保留必要的同步读取与清空操作。

## Consequences

- **收益**：按键顺序与编辑框操作顺序一致；会话切换和清空能够取消待执行任务，清空手势在短距离和连发状态下都可触发。
- **代价与已知上限**：特殊字符核对保留定时等待，不同编辑框的删除计数仍需运行时判定。若平台提供统一字符计数接口，应重新评估这部分适配。

## Verification

`devecocli check arkts` 无类型错误，`devecocli build` 成功生成 `entry-default-signed.hap`。验证时检查了 OpenHarmony `TextFieldPattern::DeleteBackward`、`GetLeftTextOfCursor` 与 `BeforeCreateLayoutWrapper`，确认删除在后续布局帧执行。当前没有连接设备，连续退格、emoji、长按后上滑和清空后立即输入仍缺真机结果。
