# AGENTS.md

## 项目概述

HarmonyOS 输入法应用，使用 IME Kit、ArkTS 和 DevEco Studio。
SDK：6.1.0（API Version 23）。

## 决策记录

使用 `write-notes-like-deepseek` skill 维护 `.agents/notes/`，决策正文写在所属笔记中。

- 修改行为、架构、跨文件接口、流程工具、测试策略或持久化格式时，必须创建或更新笔记。
- 修改前按模块和机制检索 proposed、implemented、rejected，排除 archived。
- 路径、符号和默认值变化直接更新所属笔记；决定或理由翻转时新建笔记并互链。
- 新增或修改笔记后，必须运行树结构、格式和归档校验。
- 具体规则见 [决策笔记工作流](.agents/notes/implemented/process/2026-12-16-agent-decision-notes.md)。

## 开发前必须加载技能

- 编写或修改 `.ets` 前加载 `hmos-arkui-develop-skill`。
- 使用 HarmonyOS SDK Kit API 前加载 `hmos-one-sdk-skill`。
- 构建、运行、设备和文档查询使用 `deveco-cli` skill。
- 工作前阅读相关现行笔记，保持代码与笔记中的现行事实一致。

## 本地 SDK 查询

不确定接口签名、参数类型、枚举取值或组件属性时，先查询本地 SDK：

- 主路径：`C:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\`。
- 备用声明：`D:\HarmonyOS\OpenHarmony\SDK\26.0.0\`。
- 本机声明为 API 26，项目使用 API 23，必须确认接口的 `@since` 不超过 23。
- `ets/api/`：ArkTS 系统 API 声明。
- `ets/kits/`：确认符号能否从 `@kit.*` 导入。
- `ets/component/`：ArkUI 组件、手势、单位和属性声明。
- 本地文档：`devecocli docs search <关键词>`、`devecocli docs read <文档ID>`。

编辑框行为以 OpenHarmony 源码为准。按单个文件获取，目标放在已忽略的 `.cache`：

```sh
curl -L -o .cache/text_field_pattern.cpp https://gitee.com/openharmony/arkui_ace_engine/raw/master/frameworks/core/components_ng/pattern/text_field/text_field_pattern.cpp
```

相关文件包括 `text_field_pattern.cpp`、`rich_editor_pattern.cpp`、`content_controller.cpp` 和 `text_emoji_processor.cpp`。重点核对 `DeleteBackward`、`GetLeftTextOfCursor` 和 `BeforeCreateLayoutWrapper`。

## 构建与验证

```sh
devecocli check arkts
devecocli build
```

Windows agent 使用 `Start-Process` 启动 `devecocli.cmd`，输出重定向到 `.cache` 并后台执行。构建、模拟器限制和签名处理见 [DevEco 构建、模拟器与签名检查](.agents/notes/implemented/process/2026-09-20-deveco-build-and-signing.md)。

构建或运行后检查 `git status`，删除任务不需要的生成文件，保留用户已有修改。

## 现行决策笔记

- [键盘状态、几何与组件职责](.agents/notes/implemented/architecture/2026-09-22-keyboard-state-and-layout.md)
- [fcitx5-android 键盘交互](.agents/notes/implemented/feature/2026-09-21-fcitx-keyboard-interactions.md)
- [退格删除与上滑清空手势](.agents/notes/implemented/bug-fix/2026-12-16-backspace-and-clear-gesture.md)
- [三方编辑框的输入类型与退格兼容性](.agents/notes/implemented/bug-fix/2026-12-16-third-party-editor-compatibility.md)
- [非阻塞上屏、独立退格与输入类型适配](.agents/notes/implemented/bug-fix/2026-12-16-responsive-editor-pipeline.md)
- [非阻塞退格与异步补删](.agents/notes/implemented/bug-fix/2026-12-16-nonblocking-backspace.md)
- [异步清空与独立代理对补删](.agents/notes/implemented/bug-fix/2026-12-16-async-clear-and-surrogate-repair.md)
- [安全剪贴板读取、历史与可取消提示](.agents/notes/implemented/feature/2026-09-21-secure-clipboard-prompts.md)
- [物理键盘、候选面板与码表来源](.agents/notes/implemented/architecture/2026-09-20-physical-keyboard-and-code-table.md)
- [Fcitx5 TXT 码表导入与构建](.agents/notes/implemented/architecture/2026-12-16-text-code-table-pipeline.md)
- [面板内拼音反查与虎码提示](.agents/notes/implemented/feature/2026-12-16-pinyin-reverse-lookup.md)
- [嗷呜码键盘名称与图标](.agents/notes/implemented/feature/2026-12-17-aowkec-branding.md)
- [DevEco 构建、模拟器与签名检查](.agents/notes/implemented/process/2026-09-20-deveco-build-and-signing.md)
- [决策笔记工作流](.agents/notes/implemented/process/2026-12-16-agent-decision-notes.md)

否决记录位于 `.agents/notes/rejected/`，提出相似方案前必须检索。
