import { preferences } from '@kit.ArkData';
import {
  DEFAULT_LAYOUT_OPTIONS, LayoutOptions, SchemeMode, SwipeSymbolDirection, HapticPreset, cloneLayoutOptions
} from './LayoutMetrics';
import { setHapticOptions } from './HapticSettings';

const PREF_NAME = 'keyboard_layout';

/** 字符串型设置的合法取值，取到合法值以外的内容时回到默认值 */
const SWIPE_SYMBOL_VALUES: string[] = ['down', 'up', 'none'];
const HAPTIC_PRESET_VALUES: string[] = ['soft', 'hard', 'sharp'];
const TABLE_MODE_VALUES: string[] = ['tiger', 'tigress', 'pinyin'];

let cached: LayoutOptions = cloneLayoutOptions(DEFAULT_LAYOUT_OPTIONS);

type LayoutOptionsListener = () => void;
let listeners: LayoutOptionsListener[] = [];

/**
 * 订阅键盘设置变化：loadLayoutOptions 完成后回调（IME 进程内由 InputMethodService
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
  return cloneLayoutOptions(cached);
}

function asNumber(value: preferences.ValueType, def: number): number {
  return typeof value === 'number' ? value : def;
}

function asBoolean(value: preferences.ValueType, def: boolean): boolean {
  return typeof value === 'boolean' ? value : def;
}

function asChoice(value: preferences.ValueType, def: string, allowed: string[]): string {
  return typeof value === 'string' && allowed.indexOf(value) >= 0 ? value : def;
}

/** 磁盘 → 内存，完成后更新触感设置并通知订阅方（键盘页重算几何、面板重设总高）。读取失败保留当前值。 */
export async function loadLayoutOptions(ctx: Context): Promise<void> {
  try {
    const prefs = await preferences.getPreferences(ctx, PREF_NAME);
    const def = DEFAULT_LAYOUT_OPTIONS;
    const loaded: LayoutOptions = {
      panelScale: asNumber(await prefs.get('panelScale', def.panelScale), def.panelScale),
      bottomAdjust: asNumber(await prefs.get('bottomAdjust', def.bottomAdjust), def.bottomAdjust),
      sidePadding: asNumber(await prefs.get('sidePadding', def.sidePadding), def.sidePadding),
      candidateCount: asNumber(await prefs.get('candidateCount', def.candidateCount), def.candidateCount),
      popupOnKeyPress: asBoolean(await prefs.get('popupOnKeyPress', def.popupOnKeyPress), def.popupOnKeyPress),
      keepLettersUppercase: asBoolean(await prefs.get('keepLettersUppercase', def.keepLettersUppercase),
        def.keepLettersUppercase),
      swipeSymbol: asChoice(await prefs.get('swipeSymbol', def.swipeSymbol), def.swipeSymbol, SWIPE_SYMBOL_VALUES) as SwipeSymbolDirection,
      longPressDelay: asNumber(await prefs.get('longPressDelay', def.longPressDelay), def.longPressDelay),
      spaceSwipeMoveCursor: asBoolean(await prefs.get('spaceSwipeMoveCursor', def.spaceSwipeMoveCursor),
        def.spaceSwipeMoveCursor),
      showLangSwitchKey: asBoolean(await prefs.get('showLangSwitchKey', def.showLangSwitchKey), def.showLangSwitchKey),
      expandToolbarByDefault: asBoolean(await prefs.get('expandToolbarByDefault', def.expandToolbarByDefault),
        def.expandToolbarByDefault),
      hapticEnabled: asBoolean(await prefs.get('hapticEnabled', def.hapticEnabled), def.hapticEnabled),
      hapticOnKeyUp: asBoolean(await prefs.get('hapticOnKeyUp', def.hapticOnKeyUp), def.hapticOnKeyUp),
      hapticOnRepeat: asBoolean(await prefs.get('hapticOnRepeat', def.hapticOnRepeat), def.hapticOnRepeat),
      hapticPreset: asChoice(await prefs.get('hapticPreset', def.hapticPreset), def.hapticPreset, HAPTIC_PRESET_VALUES) as HapticPreset,
      hapticPressMs: asNumber(await prefs.get('hapticPressMs', def.hapticPressMs), def.hapticPressMs),
      hapticLongPressMs: asNumber(await prefs.get('hapticLongPressMs', def.hapticLongPressMs), def.hapticLongPressMs),
      hapticPressIntensity: asNumber(await prefs.get('hapticPressIntensity', def.hapticPressIntensity),
        def.hapticPressIntensity),
      hapticLongPressIntensity: asNumber(await prefs.get('hapticLongPressIntensity', def.hapticLongPressIntensity),
        def.hapticLongPressIntensity),
      tableMode: asChoice(await prefs.get('tableMode', def.tableMode), def.tableMode, TABLE_MODE_VALUES) as SchemeMode
    };
    cached = loaded;
  } catch (_e) {
    // 读取失败保留当前值，不影响输入
  }
  setHapticOptions(cached);
  notifyListeners();
}

/** 设置页调用：内存立即生效、异步落盘 */
export async function saveLayoutOptions(ctx: Context, opts: LayoutOptions): Promise<void> {
  cached = cloneLayoutOptions(opts);
  setHapticOptions(cached);
  try {
    const prefs = await preferences.getPreferences(ctx, PREF_NAME);
    await prefs.put('panelScale', opts.panelScale);
    await prefs.put('bottomAdjust', opts.bottomAdjust);
    await prefs.put('sidePadding', opts.sidePadding);
    await prefs.put('candidateCount', opts.candidateCount);
    await prefs.put('popupOnKeyPress', opts.popupOnKeyPress);
    await prefs.put('keepLettersUppercase', opts.keepLettersUppercase);
    await prefs.put('swipeSymbol', opts.swipeSymbol);
    await prefs.put('longPressDelay', opts.longPressDelay);
    await prefs.put('spaceSwipeMoveCursor', opts.spaceSwipeMoveCursor);
    await prefs.put('showLangSwitchKey', opts.showLangSwitchKey);
    await prefs.put('expandToolbarByDefault', opts.expandToolbarByDefault);
    await prefs.put('hapticEnabled', opts.hapticEnabled);
    await prefs.put('hapticOnKeyUp', opts.hapticOnKeyUp);
    await prefs.put('hapticOnRepeat', opts.hapticOnRepeat);
    await prefs.put('hapticPreset', opts.hapticPreset);
    await prefs.put('hapticPressMs', opts.hapticPressMs);
    await prefs.put('hapticLongPressMs', opts.hapticLongPressMs);
    await prefs.put('hapticPressIntensity', opts.hapticPressIntensity);
    await prefs.put('hapticLongPressIntensity', opts.hapticLongPressIntensity);
    await prefs.put('tableMode', opts.tableMode);
    await prefs.flush();
  } catch (_e) {
    // 落盘失败下次启动回退默认值
  }
}
