# Agent Note: 三方编辑框的输入类型与退格兼容性

Status: implemented

## Problem

闲鱼对话输入框每次唤起都显示数字小键盘，手动切换后再次唤起仍然如此，并且主键盘、数字键盘和符号键盘的退格都失效。官方常量表确认 `PATTERN_URI` 为 6、`PATTERN_NUMBER` 为 2、`PATTERN_NUMBER_DECIMAL` 为 12；页面此前把 1 和 6 当作数字类型，URI 输入框因此稳定进入数字布局。退格又把 `getForward` 成功返回文本作为调用删除的前置条件，三方编辑框不支持该读取或返回空值时不会发出删除操作。

## Decision

`KeyboardPage` 直接使用 `inputMethodEngine.PATTERN_NUMBER` 和 `inputMethodEngine.PATTERN_NUMBER_DECIMAL` 判断数字布局，其他类型进入文字布局，不再维护输入类型的数值副本。

退格先调用 `deleteForward(1)`，不等待文本读取或前一次退格。`getForwardTextSync(2)` 只负责提供撤销文本与特殊字符核对信息，返回空字符串时仍执行一次删除。已经判定按 UTF-16 码元计数且成功读到代理对时，仍一次删除完整码元数；其他特殊字符沿用光标回退与剩余文本核对。读取到文本时，删除成功后记录撤销历史；读取不到文本时跳过这条历史记录。

[退格删除与上滑清空手势](2026-12-16-backspace-and-clear-gesture.md) 继续持有操作队列、特殊字符计数和清空手势规则；本篇接管读取失败时的删除入口和三方输入类型识别。[键盘状态、几何与组件职责](../architecture/2026-09-22-keyboard-state-and-layout.md) 同步使用 SDK 常量这一事实。

## Alternatives considered

- **继续修正硬编码数值** — 把 1 和 6 改成 2 和 12 可以覆盖当前类型；后续新增类型仍需人工查表并容易产生同类错误，因此直接引用 SDK 常量。
- **保留读取成功后再删除** — 能准确记录每次删除的文本并核对特殊字符；不支持读取的三方编辑框会完全失去退格能力，因此删除不再依赖读取结果。

## Consequences

- **收益**：URI 对话输入框进入文字主键盘，所有键盘布局共享的退格在读取能力缺失时仍会发出删除操作。
- **代价与已知上限**：读取失败的编辑框无法记录这次删除的撤销文本；若该编辑框同时按 UTF-16 码元计数且目标为代理对，单次删除只能处理一个码元。只有实际读取与光标信息可用时才能补齐这两个能力。

## Verification

本地 SDK 常量表确认 NUMBER=2、URI=6、NUMBER_DECIMAL=12。`devecocli check arkts` 无类型错误，`devecocli build` 成功生成 `entry-default-signed.hap`。闲鱼对话输入框的布局与退格需要在该应用内验证，当前没有连接设备。
