/**
 * 面板几何的唯一来源（单一几何源）。
 *
 * 预算方程（显式，两头对齐）：
 *   available = H − safeBottom − extras(面板声明)
 *   used      = rows×keyH + gaps×gap
 *   residual  = available − used  → 显式分配：取整残差(≤divisor)吃进行距，其余归底部
 *   底部总留白 bottomPadding = safeBottom + bottomExtra —— "离系统条多远"是可计算、可调的单点变量。
 *
 * 结构约束（与 KeyRow 组件配套）：
 * - 全键盘垂直行距的唯一产生点是 KeyRow 的 margin-top；按键不得带垂直 margin。
 * - 每个键面板用 PanelSpec 声明 rows/gaps/extras，布局消费必须与本方程一致（骨架校验）。
 * - 键高只在 here 算一次；主键盘/数字键盘共用 MAIN spec，符号面板用 SYMBOL spec
 *   （多 1 条间隙 + 进度条 3px），各面板底栏都精确落在自己的 bottomPadding 上。
 * - 只用面板净高做输入，绝不碰异步 avoidArea（历史教训：初次布局前拿不到值会导致
 *   同一面板渲染出两种键高）。
 */

/** 系统输入法切换条/导航条避让基准（C：校准常量）。2026-09 用户定稿：键高优先于底部精度，取 16px。 */
export const SAFE_BOTTOM_BASE: number = 16;

/** 行间隙系数：gap ≈ GAP_RATIO × 键高（取整残差会再补 0~1px）。 */
const GAP_RATIO: number = 0.1;

/**
 * 键高增幅（用户定稿 2026-09）：每个键拉高 10%，5 行合计总高 +0.5 个键高。
 * 主键盘与符号键盘走同一 computeMetrics，自动统一到新的高度。
 */
const KEY_GROWTH: number = 1.1;

/** 键高的用户倍率范围（D：键高自定义旋钮，受预算钳制）。 */
export const KEY_SCALE_MIN: number = 0.85;
export const KEY_SCALE_MAX: number = 1.2;
export const KEY_SCALE_DEFAULT: number = 1.0;

/** 面板总高的用户倍率范围（D：作用于 InputMethodService.resizePanelToCurrentDisplay 的基础比例）。 */
export const PANEL_SCALE_MIN: number = 0.8;
export const PANEL_SCALE_MAX: number = 1.25;
export const PANEL_SCALE_DEFAULT: number = 1.0;

export function clampPanelScale(v: number): number {
  return clamp(v, PANEL_SCALE_MIN, PANEL_SCALE_MAX);
}

/** 底部避让的用户微调范围（D：直接加在 SAFE_BOTTOM_BASE 上）。 */
export const BOTTOM_ADJUST_MIN: number = -12;
export const BOTTOM_ADJUST_MAX: number = 12;
export const BOTTOM_ADJUST_DEFAULT: number = 0;

/** 首帧保守默认键高（首次 onAreaChange 修正一次即定型，避免零高度闪烁）。 */
export const DEFAULT_KEY_HEIGHT: number = 52;

/** D：键高/底部避让/面板总高的用户自定义输入（设置页持久化，见 LayoutSettings.ets）。 */
export interface LayoutOptions {
  keyScale: number;
  bottomAdjust: number;
  panelScale: number;
}

export const DEFAULT_LAYOUT_OPTIONS: LayoutOptions = {
  keyScale: KEY_SCALE_DEFAULT,
  bottomAdjust: BOTTOM_ADJUST_DEFAULT,
  panelScale: PANEL_SCALE_DEFAULT
};

/** 面板预算声明：rows 键行数（工具栏+内容行+底栏）、gaps 间隙数、extras 非键行开销(px)。 */
export interface PanelSpec {
  rows: number;
  gaps: number;
  extras: number;
}

/** 主键盘 / 数字键盘 / 剪贴板 / 颜文字：工具栏 + 3 行 + 底栏，4 条间隙。 */
export const PANEL_SPEC_MAIN: PanelSpec = { rows: 5, gaps: 4, extras: 0 };

/** 符号键盘：工具栏 + 3 行 + 进度条(3px) + 底栏，5 条间隙（进度条前后各一条）。 */
export const PANEL_SPEC_SYMBOL: PanelSpec = { rows: 5, gaps: 5, extras: 3 };

export interface KeyboardMetrics {
  keyHeight: number;
  gapSize: number;
  radiusSize: number;
  /** 底部总留白 = safeBottom + bottomExtra（面板最外层唯一底部 padding 来源） */
  bottomPadding: number;
  /** 字母键主字号 */
  keyFont: number;
  /** 副键字号 */
  subFont: number;
  /** 功能键字号 */
  funcFont: number;
  /** 底栏小字号（?123 / ABC / En 等） */
  barFont: number;
  /** 工具栏内按钮高度（撤/重/介/粘/余、↓ 等） */
  toolbarBtnH: number;
  /** 工具栏图标字号 */
  toolbarIcon: number;
  /** 工具栏文字字号（撤/重/介/English/颜文字 等） */
  toolbarText: number;
  bubbleW: number;
  bubbleH: number;
  bubbleTwoW: number;
  bubbleTwoH: number;
  bubbleGapSize: number;
  bubbleRadius: number;
}

function clamp(v: number, lo: number, hi: number): number {
  return Math.min(hi, Math.max(lo, v));
}

/** 行间隙下限（px）：键高倍率拉满时先压行距兜底。 */
const MIN_GAP: number = 2;

/**
 * 用同一键高推导单个面板的派生尺寸（行距/底部留白按该面板自己的 spec 预算求解）。
 * @returns 预算不足时返回 null
 */
function derivePanelMetrics(panelHeight: number, spec: PanelSpec, keyHeight: number, safeBottom: number): KeyboardMetrics | null {
  const available = panelHeight - safeBottom - spec.extras;
  let gapSize = Math.max(MIN_GAP, Math.floor(keyHeight * GAP_RATIO));
  let used = spec.rows * keyHeight + spec.gaps * gapSize;
  if (used > available) {
    // 键高全局统一不回退，先压行距兜底
    gapSize = Math.max(MIN_GAP, Math.floor((available - spec.rows * keyHeight) / spec.gaps));
    used = spec.rows * keyHeight + spec.gaps * gapSize;
    if (used > available) {
      return null;
    }
  }

  // 残留显式分配：取整残差(小)吃进行距；键高压缩(keyScale<1)产生的大残留全部归底部
  let bottomExtra = available - used;
  const roundingBudget = Math.ceil(spec.rows + spec.gaps * GAP_RATIO) + spec.gaps;
  if (bottomExtra > 0 && bottomExtra <= roundingBudget) {
    const gapAdd = Math.floor(bottomExtra / spec.gaps);
    gapSize += gapAdd;
    bottomExtra -= gapAdd * spec.gaps;
  }

  return {
    keyHeight,
    gapSize,
    radiusSize: Math.max(3, Math.floor(keyHeight * 0.13)),
    bottomPadding: safeBottom + bottomExtra,
    keyFont: Math.floor(keyHeight * 0.385),
    subFont: Math.max(8, Math.floor(keyHeight * 0.2)),
    funcFont: Math.floor(keyHeight * 0.35),
    barFont: Math.max(10, Math.floor(keyHeight * 0.25)),
    toolbarBtnH: Math.floor(keyHeight * 0.7),
    toolbarIcon: Math.floor(keyHeight * 0.35),
    toolbarText: Math.floor(keyHeight * 0.29),
    bubbleW: keyHeight,
    bubbleH: keyHeight,
    bubbleTwoW: Math.floor(keyHeight * 96 / 52),
    bubbleTwoH: keyHeight,
    bubbleGapSize: Math.max(3, Math.floor(keyHeight * 6 / 52)),
    bubbleRadius: Math.floor(keyHeight * 10 / 52)
  };
}

export interface MetricsPair {
  main: KeyboardMetrics;
  symbol: KeyboardMetrics;
}

/**
 * 由面板净高 + 用户选项计算主/符号两份派生尺寸。
 * 键高只解一次（按两个 spec 的最紧约束 + keyScale），主/符号严格同高——
 * 各面板底栏精确落在自己的 bottomPadding 上，工具栏/键行/底栏跨面板对齐。
 * @param panelHeight 面板净高（onAreaChange 回调值，已向下取整像素）
 * @param opts 用户自定义（keyScale / bottomAdjust / panelScale）
 * @returns 预算不足时返回 null（调用方忽略本次回调，保留当前尺寸）
 */
export function computeMetricsPair(panelHeight: number, opts: LayoutOptions): MetricsPair | null {
  const safeBottom = SAFE_BOTTOM_BASE + clamp(opts.bottomAdjust, BOTTOM_ADJUST_MIN, BOTTOM_ADJUST_MAX);
  const availMain = panelHeight - safeBottom - PANEL_SPEC_MAIN.extras;
  const availSymbol = panelHeight - safeBottom - PANEL_SPEC_SYMBOL.extras;
  if (availMain < 100 || availSymbol < 100) {
    return null;
  }

  // 键高上限按最紧 spec 求解：符号面板多 1 条间隙 + 3px 进度条，是约束方
  const maxKeyH = Math.min(
    Math.floor((availMain - PANEL_SPEC_MAIN.gaps * MIN_GAP) / PANEL_SPEC_MAIN.rows),
    Math.floor((availSymbol - PANEL_SPEC_SYMBOL.gaps * MIN_GAP) / PANEL_SPEC_SYMBOL.rows));
  if (maxKeyH < 20) {
    return null;
  }

  const divisor = PANEL_SPEC_MAIN.rows + PANEL_SPEC_MAIN.gaps * GAP_RATIO;
  const fullKeyH = Math.floor(availMain / divisor);
  // KEY_GROWTH：每个键拉高 10%（总量 +0.5 键高，用户定稿 2026-09），超预算由下方 maxKeyH 钳制
  let keyHeight = Math.floor(fullKeyH * clamp(opts.keyScale, KEY_SCALE_MIN, KEY_SCALE_MAX) * KEY_GROWTH);
  if (keyHeight > maxKeyH) {
    keyHeight = maxKeyH;
  }
  if (keyHeight < 20) {
    return null;
  }

  const main = derivePanelMetrics(panelHeight, PANEL_SPEC_MAIN, keyHeight, safeBottom);
  const symbol = derivePanelMetrics(panelHeight, PANEL_SPEC_SYMBOL, keyHeight, safeBottom);
  if (!main || !symbol) {
    return null;
  }
  return { main, symbol };
}
