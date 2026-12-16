# Agent Note: 异步清空与独立代理对补删

Status: implemented

## Problem

上滑清空触发 `THREAD_BLOCK_6S`。设备 faultlog 的两次主线程抓栈分别停在 `getBackwardSync` 和 `getForwardSync`，调用链均为 `clearAllText` ← `onSwipeClear`，EventHandler 的指针任务持续超过 3 秒。另一个问题是生僻字退格产生替换字符：补删此前依赖删除前读取成功，读取失败或返回时序变化会跳过孤立代理检查。

## Decision

`clearAllText` 使用异步 `getForward` 和 `getBackward` 并行读取，随后调用异步 `deleteForward` 和 `deleteBackward`。读取和删除期间校验会话、退格序号与 `InputClient`，新上屏或新会话使等待中的清空失效。删除返回 `false` 或抛出异常时记录日志。清空路径不执行同步 IPC。

普通退格仍直接调用 `deleteForward(1)`。删除后的孤立低位代理检查独立于删除前读取：读取失败也继续等待并检查剩余文本；已知按码元计数时直接补删，其他情况通过剩余文本确认计数方式。每次退格、上屏和会话切换仍使旧补删失效。

[非阻塞退格与异步补删](2026-12-16-nonblocking-backspace.md) 保留普通退格的独立提交规则，本篇补充清空与读取失败时的代理对处理。

## Alternatives considered

- **保留同步清空但缩短读取长度** — 代码改动较少；任意长度的同步 IPC 都能阻塞主线程，因此读取和删除全部改为异步。
- **只在删除前成功读到代理对时补删** — 可以减少异步读取；读取失败会遗留孤立代理并显示替换字符，因此删除后检查独立于首次读取。

## Consequences

- **收益**：清空不再阻塞主线程，生僻字在首次读取失败时仍能执行补删，响应速度与字符安全可以同时保留。
- **代价与已知上限**：清空需要等待两次异步读取，期间新输入会取消本次清空；不支持任何光标文本读取的编辑框仍无法判断孤立代理，只能执行一次删除。

## Verification

设备日志 `app_freeze / THREAD_BLOCK_6S` 明确显示 `getBackwardTextSync` 和 `getForwardTextSync` 位于清空调用链，故障进程为 `com.example.aowkec:inputMethod`。修改后 `devecocli check arkts` 无类型错误，`devecocli build` 成功，签名包已安装到 HUAWEI Mate 70 Pro+。设备锁屏返回 10106102，清空和生僻字的真机交互验证尚未完成。
