import { preferences } from '@kit.ArkData';
import { DEFAULT_LAYOUT_OPTIONS, LayoutOptions } from './LayoutMetrics';

const PREF_NAME = 'keyboard_layout';
const KEY_SCALE = 'keyScale';
const KEY_BOTTOM_ADJUST = 'bottomAdjust';
const KEY_PANEL_SCALE = 'panelScale';

function copyOptions(o: LayoutOptions): LayoutOptions {
  return { keyScale: o.keyScale, bottomAdjust: o.bottomAdjust, panelScale: o.panelScale };
}

let cached: LayoutOptions = copyOptions(DEFAULT_LAYOUT_OPTIONS);

type LayoutOptionsListener = () => void;
let listeners: LayoutOptionsListener[] = [];

/**
 * 订阅选项变化：loadLayoutOptions 完成后回调（IME 进程内由 InputMethodService
 * 在每次 inputStart 触发重读，设置页的修改因此能在下次唤起键盘时生效）。
 */
export function subscribeLayoutOptions(listener: LayoutOptionsListener): () => void {
  listeners.push(listener);
  return () => {
    const idx = listeners.indexOf(listener);
    if (idx >= 0) {
      listeners.splice(idx, 1);
    }
  };
}

function notifyListeners(): void {
  const snapshot = listeners.slice();
  for (const l of snapshot) {
    l();
  }
}

export function getLayoutOptions(): LayoutOptions {
  return copyOptions(cached);
}

/** 磁盘 → 内存，完成后通知订阅方（键盘页重算 metrics、面板重设总高）。失败保留默认值。 */
export async function loadLayoutOptions(ctx: Context): Promise<void> {
  try {
    const prefs = await preferences.getPreferences(ctx, PREF_NAME);
    const scale = await prefs.get(KEY_SCALE, DEFAULT_LAYOUT_OPTIONS.keyScale) as number;
    const adjust = await prefs.get(KEY_BOTTOM_ADJUST, DEFAULT_LAYOUT_OPTIONS.bottomAdjust) as number;
    const panel = await prefs.get(KEY_PANEL_SCALE, DEFAULT_LAYOUT_OPTIONS.panelScale) as number;
    cached = { keyScale: scale, bottomAdjust: adjust, panelScale: panel };
  } catch (_e) {
    // 读取失败用默认值，不影响输入
  }
  notifyListeners();
}

/** 设置页调用：内存立即生效 + 异步落盘 */
export async function saveLayoutOptions(ctx: Context, opts: LayoutOptions): Promise<void> {
  cached = copyOptions(opts);
  try {
    const prefs = await preferences.getPreferences(ctx, PREF_NAME);
    await prefs.put(KEY_SCALE, opts.keyScale);
    await prefs.put(KEY_BOTTOM_ADJUST, opts.bottomAdjust);
    await prefs.put(KEY_PANEL_SCALE, opts.panelScale);
    await prefs.flush();
  } catch (_e) {
    // 落盘失败下次启动回退默认值
  }
}
