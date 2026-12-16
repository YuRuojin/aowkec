# Agent Note: DevEco 构建、模拟器与签名检查

Status: implemented

## Problem

Windows 的 agent shell 中，hvigor daemon 会持续占用输出管道，直接影响命令完成检测。设备系统版本、签名文件路径和 IDE 自动改写也会影响构建产物能否安装，需要一套可重复的检查方式，并避免把机器生成的签名变化混入代码修改。

## Decision

类型检查使用 `devecocli check arkts`，构建使用 `devecocli build`。Windows agent 通过 `Start-Process` 启动 `devecocli.cmd`，把标准输出和错误输出重定向到 `.cache` 并后台等待；构建结果以日志中的 `BUILD SUCCESSFUL` 和产物路径为准。项目级命令说明见 `.agents/skills/deveco-cli`。

本机模拟器镜像为 HarmonyOS 6.0.0(20)，不能安装 API 23 产物。`devecocli run` 在这台设备上会返回 `9568297 install failed due to older sdk version in the device`，因此运行验证需要 API 23 设备或镜像。

执行 `devecocli run` 或 `check lint` 后检查 `git status`。`build-profile.json5` 的签名块若被工具重新序列化，使用编辑工具恢复路径分隔符和密码密文，保留与任务无关的机器变化之外的源代码修改。

`SignHap` 报告 `Invalid storeFile value` 时，通过 DevEco Studio 的 Project Structure → Signing Configs → Automatically generate signature 重新生成 p12、cer、p7b。自动签名只重写 `signingConfigs` 时，在 product 中显式恢复 `"signingConfig": "default"`。签名材料应位于 `C:\Users\<用户>\.ohos\config\`，文件名与配置一致。

只验证编译时可以临时清空 `signingConfigs`，hvigor 会警告并跳过签名；这种产物不能安装真机，验证结束后恢复完整签名配置。

## Alternatives considered

- **直接在 agent shell 前台执行构建** — 命令最短；hvigor daemon 会占住输出管道，调用方难以判断完成，因此使用独立进程与日志文件。
- **把未签名产物用于安装验证** — 可以省略签名配置；系统无法安装未签名包，因此真机验证必须使用签名产物。

## Consequences

- **收益**：构建完成状态、签名状态和机器改写可以分别检查，产物路径明确。
- **代价与已知上限**：Windows 进程包装存在额外复杂度，本机模拟器无法承担 API 23 运行验证。升级本机镜像或更换设备后，应更新运行验证方式。

## Verification

2026-12-16 的修改通过 `devecocli check arkts`，构建日志包含 `BUILD SUCCESSFUL`，生成 `entry/build/default/outputs/default/entry-default-signed.hap` 与未签名产物。`git status` 只包含任务修改的源码和文档。
