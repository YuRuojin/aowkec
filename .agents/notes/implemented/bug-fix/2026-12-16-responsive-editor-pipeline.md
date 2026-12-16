# Agent Note: 非阻塞上屏、独立退格与输入类型适配

Status: implemented

## Problem

卓易通 Discord 邮箱输入出现首字符成功、后续按键无效并伴随卡顿。普通上屏和退格共用 Promise 队列时，一个未完成的编辑框请求会阻塞所有后续操作；固定等待也让普通输入承受额外延迟。官方接口还定义了 `insertText` 的布尔结果、`inputStop` 资源释放和编辑框属性变化事件，现有实现需要完整使用这些能力。

## Decision

普通上屏按按键顺序直接调用 `insertText`，不再进入 Promise 队列，也不等待固定时长。返回 `false` 时记录失败，抛出异常时记录错误；只有成功且会话仍匹配时才记录撤销历史。普通上屏不会受到退格 Promise 是否完成的影响。

退格直接调用 `deleteForward(1)`，每次操作独立，没有 Promise 排队和固定等待。每次上屏、清空、新会话和新退格增加 `backspaceSerial`，较早的特殊字符补删失效，避免补删落到新输入的字符上。撤销记录和特殊字符判断在删除后异步补充，具体规则见 [非阻塞退格与异步补删](2026-12-16-nonblocking-backspace.md)。

`inputStop` 重置会话后调用 `setTextInputClient(null)` 和 `setKeyboardController(null)`。下一次 `inputStart` 建立新的会话。

`PATTERN_EMAIL` 与 `PATTERN_URI` 自动切换英文，其他输入类型恢复进入自动英文前的语言。`editorAttributeChanged` 与每次 `inputStart` 共用 `applyInputPattern()`，输入类型变化时同步选择文字或数字布局。日志只记录输入类型和结果，不记录邮箱或其他文本。

[退格删除与上滑清空手势](2026-12-16-backspace-and-clear-gesture.md) 保留特殊字符计数和手势规则，普通上屏与退格的队列关系以本篇为准。[三方编辑框兼容性](2026-12-16-third-party-editor-compatibility.md) 保留读取失败时仍执行删除的规则。

## Alternatives considered

- **继续串行等待上屏与删除** — 按键顺序最容易推理；单个未完成的 Promise 会冻结全部键盘操作，因此普通上屏直接提交，退格单独排队。
- **普通上屏也恢复即时调用但不检查结果** — 调用路径最短；官方明确返回布尔结果，忽略后无法区分编辑框拒绝和客户端失效，撤销历史也会记录失败操作，因此检查并记录结果。
- **所有输入类型永久切换英文** — 邮箱输入直接；返回中文编辑框后仍需手动切回，因此保存自动切换前的语言并在其他输入类型恢复。

## Consequences

- **收益**：普通上屏没有人为等待和队首阻塞，退格连发不会删除新输入，失效客户端及时释放，邮箱与 URI 可以直接连续输入。
- **代价与已知上限**：上屏完成回调异步记录撤销历史，极端时序下历史顺序依赖编辑框回调顺序；连发期间插入新字符会取消尚未执行的退格。卓易通具体 Promise 行为仍需设备日志确认。

## Verification

`devecocli check arkts` 无类型错误，`devecocli build` 成功生成签名包。验证依据为本地 SDK 的 `insertText: Promise<boolean>`、`inputStop` 资源释放说明、`textChange` 与 `editorAttributeChanged` 声明。历史对比确认 `906ac7d` 的普通上屏和退格都是直接异步调用，`c914cc4` 给退格增加文本读取与定时核对，统一 `editQueue` 又把等待扩展到普通上屏；当前普通上屏和退格都恢复直接调用，特殊字符补删在删除后异步执行。卓易通 Discord 邮箱连续输入、输入类型中途变化、退格连发中插入字符和解绑重绑仍缺真机结果。
