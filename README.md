<p align="center">
  <img src="AppScope/resources/base/media/foreground.png" alt="嗷呜码键盘图标" width="128" />
</p>

<h1 align="center">嗷呜码键盘</h1>

<p align="center">
  <img src="assets/readme-badges.png" alt="平台与协议" />
</p>

一个鸿蒙原生输入法，照着 fcitx5-android（通常说的“小企鹅”）的输入体验、键盘手势和布局做的，主要用来打虎码，也带了拼音输入和拼音反查。

现在是自己手机在用，属于救急版本。日常打字能用，但离成熟输入法还有不少距离，最终目标是适配多端与能加载第三方码表，这意味着后续可能需要重构。

总之可能会随着鸿蒙继续开放第三方输入法能力，一点点补下去。

## 目前的状态

- 只做了手机端的适配。
- 平板、PC、二合一还没有专门适配。虽然工程里声明了这些设备类型，但布局、面板尺寸和交互都没按它们调过。
- 第三方输入法在手机和平板上受的限制很多，剪贴板读取、短信验证码这类能力要看系统给不给开口。系统后续开放什么，这边就继续补什么。
- 卓易通这类兼容环境里的输入框行为差异比较大，退格、清空、连续输入还可能遇到兼容问题，目前按实际碰到的场景逐个处理。

## 已经有的功能

- 虎单、虎词、拼音三种输入方案，码表来自虎码官方 2026-08-15 发布包。
- 长按 `s` 选择 `*` 进入拼音反查，单字候选旁边会带上虎码，比如 `你 ~ jxyx`。
- 按小企鹅的手势逻辑做了按键：上下滑动输入副键或清空，空格横滑移动光标，退格横滑选择文字，长按弹出符号、Emoji 和颜文字。
- 工具栏支持撤销、重做、文本编辑、剪贴板、设置，默认收起，遇到未读的复制内容时优先显示粘贴按钮。
- 剪贴板历史、最近使用符号和键盘设置会保存在本地。
- 接了物理键盘按键和候选选择，支持下划线预编辑相关的输入习惯。
- 应用名和图标是“嗷呜码键盘”，包名是 `com.example.aowkec`。

## 构建环境

- HarmonyOS SDK：6.1.0，API 23
- DevEco Studio
- ArkTS

常用命令：

```sh
devecocli check arkts
devecocli build
```

Windows 下如果 `devecocli build` 卡住输出，可以用 `Start-Process` 启动 `devecocli.cmd`，把输出写到 `.cache` 里再看日志。

## 码表

码表由 `tools/build_codetable.js` 从官方文本生成：

```sh
node tools/build_codetable.js
```

官方发布包里只留了三份构建需要的文件，其余内容不进仓库：

- `other/虎码官方版2026_08_15/publish/fcitx5/fcitx5_单字.txt`
- `other/虎码官方版2026_08_15/publish/fcitx5/fcitx5_字词.txt`
- `other/虎码官方版2026_08_15/publish/rime/pinyin_simp.dict.yaml`

生成结果放在 `entry/src/main/resources/rawfile/` 下的 `tiger.txt`、`tigress.txt`、`pinyin.txt`。更新官方版本时替换这三份输入再运行脚本即可。

## 项目结构

```text
AppScope/                     应用级名称、图标和配置
entry/src/main/ets/
  common/                     输入状态、码表、剪贴板、布局设置和几何计算
  inputmethod/                输入法扩展服务、物理键盘事件
  keyboard/                   按键、工具栏、键盘窗口、选择器、剪贴板窗口
  pages/                      设置页、输入测试页、物理键盘候选条
entry/src/main/resources/
  base/                       字体、图标、码表等资源
  rawfile/                    生成的紧凑码表
other/                        官方码表和参考布局资料
tools/build_codetable.js      码表生成脚本
.agents/notes/                项目决策和踩坑记录
```

## 协议

MIT，见 [LICENSE](LICENSE)。
