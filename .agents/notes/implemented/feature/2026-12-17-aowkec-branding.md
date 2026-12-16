# Agent Note: 嗷呜码键盘名称与图标

Status: implemented

## Problem

应用资源中的默认 `label`、`aowkec` 和 `Huma IME` 让应用名称不统一，设置页与系统输入法列表也缺少一致的品牌展示。用户已确定名称为“嗷呜码键盘”并提供配套图标。

## Decision

`AppScope/resources/base/element/string.json` 的应用名、entry 模块的三份语言资源、输入法扩展标签、设置页标题和测试页说明统一使用“嗷呜码键盘”。`InputMethodSubtypeTiger_label` 继续显示“虎码”，用于区分输入方案。

用户提供的 `aowkec.png` 替换 `AppScope/resources/base/media/foreground.png`、`entry/src/main/resources/base/media/foreground.png` 和 `entry/src/main/resources/base/media/startIcon.png`，现有分层图标的背景资源保持不变。包名继续使用 `com.example.aowkec`，已有安装可以按同一应用更新。

## Alternatives considered

无。名称和图标由用户直接指定，没有评估其他品牌方案。

## Consequences

- **收益**：应用列表、输入法列表和设置页具有一致名称，启动窗口与分层图标使用同一图像，包名不变可保留应用数据。
- **代价与已知上限**：各语言区域均显示中文名称；后续更换品牌时需要同步修改这些资源和图像文件。

## Verification

`devecocli check arkts` 无类型错误，`devecocli build` 验证资源可编译和打包。三处图像均为 1254×1254 PNG。
