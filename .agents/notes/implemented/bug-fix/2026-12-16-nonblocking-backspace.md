# Agent Note: 非阻塞退格与异步补删

Status: implemented

## Problem

卓易通退格会出现真实卡顿。每次删除前的 `getForwardTextSync(2)` 是同步 IPC，官方明确说明它会阻塞主线程；`deleteQueue` 又要求下一次退格等待前一个 `deleteForward` Promise。同步读取迟迟不返回会直接冻结键盘，删除回调慢于 50ms 连发间隔时则会持续积累任务。

## Decision

每次退格独立调用 `deleteForward(1)`，删除前不读取文本，也不等待前一次退格。`getForward(2)` 与删除同时发起，读取 Promise 只用于补充撤销记录和特殊字符判断，删除不依赖读取结果。读取失败时本次删除仍然执行，撤销记录跳过。

普通字符在删除成功后结束。已知按 UTF-16 码元计数且目标为代理对时立即补删一个码元；其他特殊字符等待 `EDIT_SETTLE_MS` 后异步读取剩余文本，发现孤立低位代理时补删，否则记录编辑框按码点计数。每次退格、上屏和会话切换都会增加 `backspaceSerial`，较早的特殊字符补删自动失效，避免多个补删任务交错。

[非阻塞上屏与输入类型适配](2026-12-16-responsive-editor-pipeline.md) 保留普通上屏、邮箱和会话清理规则，退格调度以本篇为准。[退格删除与上滑清空手势](2026-12-16-backspace-and-clear-gesture.md) 保留特殊字符与手势规则。

## Alternatives considered

- **保留 deleteQueue 并仅移除同步读取** — 调用顺序容易推理；删除 Promise 缓慢时仍会积压连发任务，因此每次退格独立提交。
- **恢复同步读取以保留完整撤销信息** — 能直接知道删除文本；同步 IPC 会阻塞键盘主线程，因此历史记录改为异步补充，读取失败时允许缺失。

## Consequences

- **收益**：普通退格没有同步 IPC、Promise 排队和固定等待，慢速编辑框不会阻塞后续按键，特殊字符补删只跟踪最近一次操作。
- **代价与已知上限**：读取失败或快速连续操作时部分撤销文本会缺失；不支持任何光标文本读取的编辑框无法判断孤立代理，只能执行一次删除。删除后检查由 [异步清空与独立代理对补删](2026-12-16-async-clear-and-surrogate-repair.md) 继续覆盖首次读取失败的情况。

## Verification

`devecocli check arkts` 无类型错误，`devecocli build` 成功生成签名包。退格主路径没有 `getForwardTextSync` 或 `deleteQueue`，固定等待仅用于特殊字符补删。卓易通单击退格、长按连发、代理对字符和补删期间输入新字符仍缺真机结果。
