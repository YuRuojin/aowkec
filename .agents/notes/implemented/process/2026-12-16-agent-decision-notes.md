# Agent Note: 使用分类笔记维护项目决策

Status: implemented

## Problem

`AGENTS.md` 同时承载项目入口、操作规则、架构决策、被否方案和构建经验。内容持续增长后，维护者难以判断事实的归属，也难以原地更新某项决定；多个主题混在一个文件中还会放大每次修改的范围。

## Decision

项目采用用户范围 `write-notes-like-deepseek` skill 维护决策。`AGENTS.md` 只保留项目入口、必须执行的操作规则和现行笔记链接。决策正文存放在 `.agents/notes/{lifecycle}/{class}/yyyy-mm-dd-topic.md`，lifecycle 使用 proposed、implemented、rejected、archived，class 使用 feature、bug-fix、simplification、architecture、process、testing。`.gitignore` 继续忽略 `.agents` 下的其他本地文件，并显式保留 `.agents/notes/`，使决策随仓库保存。故障 HTML 报告、缓存和官方发布包中的非构建文件保持忽略，官方发布包只跟踪 `fcitx5_单字.txt`、`fcitx5_字词.txt` 与 `pinyin_simp.dict.yaml` 三份构建输入。忽略规则只覆盖当前工具链与测试产物，不保留项目未使用的 C++ 和 `.bitfun` 规则。

行为、架构、跨文件接口、流程工具、测试策略以及落盘、网络或配置格式的修改必须创建或更新笔记。纯排版、无歧义重命名、局部显式修复等机械修改直接修改代码。

修改前按模块和机制检索 proposed、implemented、rejected，排除 archived。已有决定的路径、符号和默认值变化直接更新所属笔记；决定或理由翻转时新建笔记并互链。新笔记创建时，当场分类检索到的重叠内容。implemented 笔记使用现在时，包含 Problem、Decision、Alternatives considered、Consequences，验证缺口明确记录。

每篇新增或修改的笔记都执行树结构、格式和归档校验。项目未配置 npm script，使用全局 skill 的实际脚本路径：

```sh
npx tsx C:/Users/YuRuojin/.kimi-code/skills/write-notes-like-deepseek/scripts/verify-agent-note-tree.ts
npx tsx C:/Users/YuRuojin/.kimi-code/skills/write-notes-like-deepseek/scripts/verify-agent-note-format.ts
npx tsx C:/Users/YuRuojin/.kimi-code/skills/write-notes-like-deepseek/scripts/verify-archived-agent-notes.ts
```

本次迁移前 `.agents/notes` 不存在，现有主题没有活跃笔记重叠。键盘、编辑框、剪贴板、物理键盘和构建经验分别归入所属笔记，两个具有防复现价值的方案进入 rejected。

## Alternatives considered

- **继续在 AGENTS.md 追加决策** — 所有代理都会读取该文件，入口集中；主题会持续混杂，无法利用生命周期、分类和机械校验，因此缩减为入口文件。
- **只按日期创建决策日志** — 能保留历史顺序；现行事实会被分散在多篇记录中，维护者需要人工拼接，因此采用所属主题原地更新和决定翻转互链。

## Consequences

- **收益**：每项决定有唯一归属，活跃与被否方案可以分别检索，路径和格式能够机械检查，AGENTS 的读取成本降低。
- **代价与已知上限**：行为修改需要同步维护笔记并执行三个校验命令；全局 skill 路径带有本机用户名。项目级安装 skill 后，应把命令改成仓库相对路径；配置 npm script 后，可以统一为 `npm run verify-notes`。

## Verification

`verify-agent-note-tree.ts` 检查目录、分类、文件名和相对链接；`verify-agent-note-format.ts` 检查头块、状态和必备章节；`verify-archived-agent-notes.ts` 检查归档封印。三个命令从项目根目录执行。
