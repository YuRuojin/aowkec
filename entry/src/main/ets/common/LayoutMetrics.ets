/**
 * 键盘几何的唯一来源：由面板像素尺寸与键盘设置解出全部整数像素坐标。
 *
 * 结构与尺寸取自 fcitx5-android 源码：
 * - 面板高度五等分，第一行是工具栏条（候选栏），其余四行是窗口区域（BaseKeyboard 的 4 行等高链）；
 *   工具栏条内底部是 40vp 高的控件行，其上是预编辑行（PreeditUi）；
 * - 文字/数字键盘为 3 行按键 + 底栏，选择器为 3 行翻页区 + 内嵌底栏（PickerLayout 的 25%）；
 * - 字号、内边距等以 vp 给出，经屏幕密度换算为整数像素。
 *
 * 水平：10 个按键格铺满面板宽度（扣除两侧留白），格宽 u 取偶数；全部键位共用一套半格点阵，
 * 任意键的左右边缘都落在 s + k × u / 2 上（s 为点阵左留白）。半格数为 h 的键宽 = h × u / 2。
 */

/** 工具栏条内控件行的高度（vp），对应 KawaiiBarComponent.HEIGHT */
export const BAR_ROW_VP: number = 40;
/** 工具栏条两侧的内缩（vp） */
export const BAR_INSET_VP: number = 12;
/** 预编辑文字字号（vp）：显示在工具栏条左上角的方案标签气泡里 */
export const PREEDIT_FONT_VP: number = 14;
/** 按下高亮相对按键格的内缩：横 3vp，竖 7vp（横屏 4vp），圆角 4vp */
const KEY_MARGIN_H_VP: number = 3;
const KEY_MARGIN_V_PORTRAIT_VP: number = 7;
const KEY_MARGIN_V_LANDSCAPE_VP: number = 4;
const KEY_RADIUS_VP: number = 4;
/** 按键文字的行高与字号之比 */
export const KEY_LINE_RATIO: number = 1.15;
/** 字母与副键的默认字号（vp） */
const LETTER_FONT_VP: number = 23;
const HINT_FONT_VP: number = 10.667;
/** 字母、副键内容区上下留白（vp） */
const CONTENT_PAD_VP: number = 2;

export const PANEL_SCALE_MIN: number = 0.8;
export const PANEL_SCALE_MAX: number = 1.25;
export const PANEL_SCALE_DEFAULT: number = 1.0;

export const BOTTOM_ADJUST_MIN: number = -12;
export const BOTTOM_ADJUST_MAX: number = 12;
export const BOTTOM_ADJUST_DEFAULT: number = 0;

export const SIDE_PADDING_MIN: number = 0;
export const SIDE_PADDING_MAX: number = 40;
export const SIDE_PADDING_DEFAULT: number = 0;

export const CANDIDATE_COUNT_MIN: number = 3;
export const CANDIDATE_COUNT_MAX: number = 8;
export const CANDIDATE_COUNT_DEFAULT: number = 5;

export const LONG_PRESS_DELAY_MIN: number = 100;
export const LONG_PRESS_DELAY_MAX: number = 700;
export const LONG_PRESS_DELAY_DEFAULT: number = 300;

/** 自定义振动时长（ms），0 表示使用系统预设效果 */
export const HAPTIC_MS_MIN: number = 0;
export const HAPTIC_MS_MAX: number = 60;
export const HAPTIC_MS_DEFAULT: number = 0;

/** 自定义振动强度（0–100），0 表示使用系统默认强度 */
export const HAPTIC_INTENSITY_MIN: number = 0;
export const HAPTIC_INTENSITY_MAX: number = 100;
export const HAPTIC_INTENSITY_DEFAULT: number = 0;

export type SwipeSymbolDirection = 'down' | 'up' | 'none';
/** 系统预设振动效果：轻柔 / 坚定 / 锐利 */
export type HapticPreset = 'soft' | 'hard' | 'sharp';
export type SchemeMode = 'tiger' | 'tigress' | 'pinyin';

/** 键盘设置（设置页持久化，见 LayoutSettings.ets） */
export interface LayoutOptions {
  // ---- 外观 ----
  panelScale: number;
  bottomAdjust: number;
  /** 键盘两侧留白（vp） */
  sidePadding: number;
  /** 候选栏单行显示的候选数 */
  candidateCount: number;
  // ---- 按键 ----
  /** 按下时弹出预览气泡 */
  popupOnKeyPress: boolean;
  /** 字母始终显示为大写 */
  keepLettersUppercase: boolean;
  /** 滑动输入副键的方向 */
  swipeSymbol: SwipeSymbolDirection;
  /** 长按延时（ms），同时是双击的判定窗口 */
  longPressDelay: number;
  /** 空格键横滑移动光标 */
  spaceSwipeMoveCursor: boolean;
  /** 显示中英文切换键 */
  showLangSwitchKey: boolean;
  /** 默认展开工具栏 */
  expandToolbarByDefault: boolean;
  // ---- 触感 ----
  hapticEnabled: boolean;
  /** 松开按键时振动 */
  hapticOnKeyUp: boolean;
  /** 退格连发时振动 */
  hapticOnRepeat: boolean;
  hapticPreset: HapticPreset;
  /** 按下、长按的振动时长（ms）与强度，0 表示系统默认 */
  hapticPressMs: number;
  hapticLongPressMs: number;
  hapticPressIntensity: number;
  hapticLongPressIntensity: number;
  // ---- 输入方案 ----
  tableMode: SchemeMode;
}

export const DEFAULT_LAYOUT_OPTIONS: LayoutOptions = {
  panelScale: PANEL_SCALE_DEFAULT,
  bottomAdjust: BOTTOM_ADJUST_DEFAULT,
  sidePadding: SIDE_PADDING_DEFAULT,
  candidateCount: CANDIDATE_COUNT_DEFAULT,
  popupOnKeyPress: true,
  keepLettersUppercase: false,
  swipeSymbol: 'down',
  longPressDelay: LONG_PRESS_DELAY_DEFAULT,
  spaceSwipeMoveCursor: true,
  showLangSwitchKey: true,
  expandToolbarByDefault: false,
  hapticEnabled: true,
  hapticOnKeyUp: false,
  hapticOnRepeat: false,
  hapticPreset: 'hard',
  hapticPressMs: HAPTIC_MS_DEFAULT,
  hapticLongPressMs: HAPTIC_MS_DEFAULT,
  hapticPressIntensity: HAPTIC_INTENSITY_DEFAULT,
  hapticLongPressIntensity: HAPTIC_INTENSITY_DEFAULT,
  tableMode: 'tiger'
};

export function clampPanelScale(v: number): number {
  return Math.min(PANEL_SCALE_MAX, Math.max(PANEL_SCALE_MIN, v));
}

export function cloneLayoutOptions(o: LayoutOptions): LayoutOptions {
  const copy: LayoutOptions = {
    panelScale: o.panelScale,
    bottomAdjust: o.bottomAdjust,
    sidePadding: o.sidePadding,
    candidateCount: o.candidateCount,
    popupOnKeyPress: o.popupOnKeyPress,
    keepLettersUppercase: o.keepLettersUppercase,
    swipeSymbol: o.swipeSymbol,
    longPressDelay: o.longPressDelay,
    spaceSwipeMoveCursor: o.spaceSwipeMoveCursor,
    showLangSwitchKey: o.showLangSwitchKey,
    expandToolbarByDefault: o.expandToolbarByDefault,
    hapticEnabled: o.hapticEnabled,
    hapticOnKeyUp: o.hapticOnKeyUp,
    hapticOnRepeat: o.hapticOnRepeat,
    hapticPreset: o.hapticPreset,
    hapticPressMs: o.hapticPressMs,
    hapticLongPressMs: o.hapticLongPressMs,
    hapticPressIntensity: o.hapticPressIntensity,
    hapticLongPressIntensity: o.hapticLongPressIntensity,
    tableMode: o.tableMode
  };
  return copy;
}

/** 输入窗口：文字/数字键盘、三种选择器、剪贴板、文本编辑、展开候选 */
export type WindowId = 'keyboard' | 'symbol' | 'emoji' | 'emoticon' | 'clipboard' | 'edit' | 'expanded';

/** 键盘窗口内的布局 */
export type KeyboardLayout = 'text' | 'number';

export type PickerKind = 'symbol' | 'emoji' | 'emoticon';

export interface KeyboardGeometry {
  /** 面板宽高与屏幕密度 */
  w: number;
  h: number;
  density: number;
  /** 字母格宽（偶数） */
  u: number;
  /** 点阵左留白 */
  s: number;
  /** 键行高度 */
  rowH: number;
  /** 工具栏条高度（与键行相同）、条内控件行高、预编辑行高、条两侧内缩 */
  stripH: number;
  barRowH: number;
  preeditH: number;
  barInset: number;
  /** 底部避让高度（用户微调 + 取整余数） */
  bottomH: number;
  /** 横屏 */
  landscape: boolean;
  /** 工具栏按钮边长、工具栏图标字号、工具栏文字字号 */
  btnSize: number;
  iconFont: number;
  barTextFont: number;
  /** 按下高亮的内缩与圆角 */
  keyMarginX: number;
  keyMarginY: number;
  keyRadius: number;
  /** 字号：字母 23vp、副键 10.667vp、布局切换文字 16vp、空格 13vp、符号 23vp、数字 30vp */
  letterFont: number;
  hintFont: number;
  switchFont: number;
  spaceFont: number;
  symbolFont: number;
  numFont: number;
  /** 字母行、副键行的行高 */
  letterLine: number;
  hintLine: number;
  /** 候选 20vp、预编辑 14vp、剪贴板条目 14vp、弹出网格 23vp */
  candFont: number;
  preeditFont: number;
  clipboardFont: number;
  popupFont: number;
  /** 强调色圆形（回车、激活的大写键与英文模式下的切换键）的直径：min(键宽, 键高, 35vp) */
  circleD: number;
  /** 空格条：高度、左右内缩（10vp）、圆角（3vp） */
  spaceH: number;
  spaceInsetX: number;
  spaceRadius: number;
  /** 按键弹出：网格单元 38×48vp、预览槽总高 116vp、圆角 4vp */
  popupW: number;
  popupKeyH: number;
  popupH: number;
  popupRadius: number;
  /** 长按菜单：单元 48vp、圆形 33vp、位于按键上方 52vp */
  menuKeySize: number;
  menuOffsetY: number;
  menuCircle: number;
  /** 手势阈值：滑动输入副键 36vp，滑动步进 10vp */
  swipeSymbolThreshold: number;
  swipeStepThreshold: number;
  /** 候选分隔线宽度、分页进度条高度（2vp）、剪贴板间距与圆角 */
  dividerW: number;
  indicatorH: number;
  clipboardGap: number;
  clipboardRadius: number;
  /** 候选栏单行显示数 */
  candSpanCount: number;
  /** 滑动输入副键的方向：1 下滑、-1 上滑、0 关闭 */
  swipeSymbolSign: number;
  /** 按下时弹出预览气泡 */
  popupEnabled: boolean;
  /** 字母始终显示为大写 */
  keepUppercase: boolean;
  /** 长按延时（ms） */
  longPressDelay: number;
  /** 空格键横滑移动光标 */
  cursorSwipe: boolean;
  /** 显示中英文切换键 */
  showLangKey: boolean;
  /** 默认展开工具栏 */
  toolbarExpanded: boolean;
  /** 随设置变化的标签：变化时全部按键重新生成 */
  keyTag: string;
}

function clamp(v: number, lo: number, hi: number): number {
  return Math.min(hi, Math.max(lo, v));
}

/** 数值转带单位的像素长度，供 ArkUI 的 Length 属性使用 */
export function px(value: number): string {
  return `${value}px`;
}

/** 半格数为 halfUnits 的键宽 */
export function cellWidth(geo: KeyboardGeometry, halfUnits: number): number {
  return halfUnits * geo.u / 2;
}

/**
 * 由面板像素宽高、屏幕密度与键盘设置解出完整几何。
 * @param widthPx 面板宽（px）
 * @param heightPx 面板高（px）
 * @param density 屏幕密度（1vp 对应的 px 数）
 * @param opts 键盘设置
 */
export function computeGeometry(widthPx: number, heightPx: number, density: number, opts: LayoutOptions): KeyboardGeometry {
  const w = Math.max(10, Math.floor(widthPx));
  const h = Math.max(10, Math.floor(heightPx));
  const den = Math.max(0.1, density);
  const landscape = w > h;
  const dp = (vp: number): number => Math.max(1, Math.round(vp * den));
  const raw = (vp: number): number => Math.max(0, Math.round(vp * den));
  const adj = clamp(opts.bottomAdjust, BOTTOM_ADJUST_MIN, BOTTOM_ADJUST_MAX);
  const side = Math.min(raw(clamp(opts.sidePadding, SIDE_PADDING_MIN, SIDE_PADDING_MAX)), Math.floor(w / 5));

  // ---- 水平 ----
  let u = Math.floor((w - 2 * side) / 10);
  if (u % 2 === 1) {
    u -= 1;
  }
  u = Math.max(2, u);
  const s = side + Math.floor((w - 2 * side - 10 * u) / 2);

  // ---- 垂直：五等分，第一行是工具栏条 ----
  const usable = h - raw(Math.max(0, adj));
  const rowH = Math.max(1, Math.floor(usable / 5));
  const stripH = rowH;
  const bottomH = h - 5 * rowH;
  const barRowH = Math.min(stripH, dp(BAR_ROW_VP));
  const circleD = Math.min(Math.round(1.5 * u), rowH, dp(35));
  const spaceMinH = dp(26);
  const spaceInsetY = rowH < spaceMinH ? 0 : Math.min(Math.floor((rowH - spaceMinH) / 2), dp(16));

  // ---- 按键内容 ----
  // 字母行 + 副键行（行高为字号的 KEY_LINE_RATIO 倍）加上下留白放不下时，等比缩小字号
  const marginYVp = landscape ? KEY_MARGIN_V_LANDSCAPE_VP : KEY_MARGIN_V_PORTRAIT_VP;
  const contentNeed = KEY_LINE_RATIO * (dp(LETTER_FONT_VP) + dp(HINT_FONT_VP)) + 2 * dp(CONTENT_PAD_VP);
  const fit = Math.min(1, (rowH - 2 * raw(marginYVp)) / contentNeed);
  const content = (vp: number): number => Math.max(1, Math.round(vp * den * fit));
  const letterFont = content(LETTER_FONT_VP);
  const hintFont = content(HINT_FONT_VP);
  const swipeSymbolSign = opts.swipeSymbol === 'down' ? 1 : (opts.swipeSymbol === 'up' ? -1 : 0);
  const longPressDelay = Math.round(clamp(opts.longPressDelay, LONG_PRESS_DELAY_MIN, LONG_PRESS_DELAY_MAX) / 10) * 10;
  const letterLine = Math.round(letterFont * KEY_LINE_RATIO);
  const hintLine = Math.round(hintFont * KEY_LINE_RATIO);

  return {
    w,
    h,
    density: den,
    u,
    s,
    rowH,
    stripH,
    barRowH,
    preeditH: stripH - barRowH,
    barInset: dp(BAR_INSET_VP),
    bottomH,
    landscape,
    btnSize: barRowH,
    iconFont: dp(24),
    barTextFont: dp(16),
    keyMarginX: dp(KEY_MARGIN_H_VP),
    keyMarginY: content(marginYVp),
    keyRadius: dp(KEY_RADIUS_VP),
    letterFont,
    letterLine,
    hintFont,
    hintLine,
    switchFont: dp(16),
    spaceFont: dp(13),
    symbolFont: dp(23),
    numFont: dp(30),
    candFont: dp(20),
    preeditFont: dp(PREEDIT_FONT_VP),
    clipboardFont: dp(14),
    popupFont: dp(23),
    circleD,
    spaceH: rowH - 2 * spaceInsetY,
    spaceInsetX: dp(10),
    spaceRadius: dp(3),
    popupW: dp(38),
    popupKeyH: dp(48),
    popupH: dp(116),
    popupRadius: dp(4),
    menuKeySize: dp(48),
    menuOffsetY: dp(52),
    menuCircle: dp(33),
    swipeSymbolThreshold: dp(36),
    swipeStepThreshold: dp(10),
    dividerW: dp(1),
    indicatorH: dp(2),
    clipboardGap: dp(4),
    clipboardRadius: dp(2),
    candSpanCount: Math.round(clamp(opts.candidateCount, CANDIDATE_COUNT_MIN, CANDIDATE_COUNT_MAX)),
    swipeSymbolSign,
    popupEnabled: opts.popupOnKeyPress,
    keepUppercase: opts.keepLettersUppercase,
    longPressDelay,
    cursorSwipe: opts.spaceSwipeMoveCursor,
    showLangKey: opts.showLangSwitchKey,
    toolbarExpanded: opts.expandToolbarByDefault,
    keyTag: `${u}x${rowH}_${letterLine}x${hintLine}_${swipeSymbolSign}_${opts.popupOnKeyPress ? 1 : 0}_` +
      `${longPressDelay}_${opts.spaceSwipeMoveCursor ? 1 : 0}_${opts.keepLettersUppercase ? 1 : 0}_` +
      `${opts.showLangSwitchKey ? 1 : 0}`
  };
}

/** 首帧几何：onAreaChange 给出真实尺寸前的保守值（典型手机竖屏） */
export const DEFAULT_GEO: KeyboardGeometry = computeGeometry(1264, 994, 3.25, DEFAULT_LAYOUT_OPTIONS);
