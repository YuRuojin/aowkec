# Agent Note: 使用 Fcitx5 TXT 统一码表导入与构建

Status: implemented

## Problem

虎单和虎词需要从同一份官方发布数据生成，候选顺序应随官方版本更新。Rime 字典、补充词库和 fcitx5 表格混合合并会带来多套格式与权重规则，也不利于未来让用户导入自定义方案。官方 `虎码官方版2026_08_15` 同时提供单字和字词的 Fcitx5 TXT，格式一致且包含完整数据。

## Decision

`tools/build_codetable.js` 为虎单和虎词读取以下两个 TXT：

- `other/虎码官方版2026_08_15/publish/fcitx5/fcitx5_单字.txt` → `entry/src/main/resources/rawfile/tiger.txt`
- `other/虎码官方版2026_08_15/publish/fcitx5/fcitx5_字词.txt` → `entry/src/main/resources/rawfile/tigress.txt`

输入文件以 `[Data]` 标记数据起点，每行包含 `code<TAB>candidate`。解析器要求 `[Data]` 和有效数据行存在，编码只接受一至四个小写字母。候选去除空白，过滤 UTF-8 替换字符；同一编码下的重复文本保留第一次出现的位置。输出按编码排序，候选保持官方文件顺序，格式为 `code<TAB>candidate1 candidate2 ...`。

拼音使用官方 `publish/rime/pinyin_simp.dict.yaml`，构建时生成连续编码，具体规则见 [面板内拼音反查与虎码提示](../feature/2026-12-16-pinyin-reverse-lookup.md)。构建只依赖本地文件，执行 `node tools/build_codetable.js` 即可重新生成。后续自定义方案使用同一输入格式和解析规则；文件选择、持久化及方案管理界面属于独立功能。

[物理键盘、候选面板与码表来源](2026-09-20-physical-keyboard-and-code-table.md) 保留物理键盘和候选选择规则，码表导入以本篇为准。

## Alternatives considered

- **Rime 优先并用 fcitx5 补缺** — Rime 权重可以参与候选排序，多来源也能补充词库；多套格式和权重合并使官方顺序难以直接追踪，自定义导入还需要额外格式，因此采用单一 TXT。
- **构建时直接读取官方紧凑产物** — 可以省略转换；官方发布文件是一行一个候选，应用运行时格式是一行一个编码及其全部候选，构建阶段仍需完成聚合、校验和去重。

## Consequences

- **收益**：虎单和虎词共享一种可导入格式，构建结果可离线重复生成，官方候选顺序直接保留，自定义方案已有解析入口。
- **代价与已知上限**：虎单和虎词的 Rime 权重及其他补充字典不参与排序，编码与候选数量随官方 TXT 确定。更新官方版本时需要同步版本目录；自定义方案的文件选择和界面尚未实现。

## Verification

`node tools/build_codetable.js` 成功读取虎单 37,561 行并生成 30,118 个编码、37,561 个候选，读取虎词 171,135 行并生成 137,894 个编码、171,135 个候选。两份产物的 `a` 首选均为“来”，没有 UTF-8 替换字符。`devecocli check arkts` 与 `devecocli build` 验证应用资源可编译和打包。
