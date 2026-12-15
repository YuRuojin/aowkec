import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { HapticPreset, LayoutOptions, HAPTIC_MS_MAX, HAPTIC_INTENSITY_MAX } from './LayoutMetrics';

const DOMAIN = 0x0001;
const TAG = 'Haptic';

/** 触感的触发时机：按下、长按、退格连发、松开 */
export type HapticKind = 'press' | 'longPress' | 'repeat' | 'keyUp';

/** 设备不支持所选预设效果时使用的短振动时长（ms） */
const UNSUPPORTED_PRESET_FALLBACK_MS: number = 10;
/** 自定义振动序列的频率（0–100） */
const PATTERN_FREQUENCY: number = 50;

/** 系统预设振动效果（vibrator.HapticFeedback） */
const PRESET_EFFECTS: Map<HapticPreset, string> = new Map();

/** 触摸场景：振动受系统“触感反馈”开关管控，系统关闭时不振动 */
const TOUCH_ATTRIBUTE: vibrator.VibrateAttribute = { usage: 'touch' };

let enabled: boolean = true;
let keyUpEnabled: boolean = false;
let repeatEnabled: boolean = false;
let preset: HapticPreset = 'hard';
let pressMs: number = 0;
let longPressMs: number = 0;
let pressIntensity: number = 0;
let longPressIntensity: number = 0;

function initPresetEffects(): void {
  PRESET_EFFECTS.set('soft', vibrator.HapticFeedback.EFFECT_SOFT);
  PRESET_EFFECTS.set('hard', vibrator.HapticFeedback.EFFECT_HARD);
  PRESET_EFFECTS.set('sharp', vibrator.HapticFeedback.EFFECT_SHARP);
}

initPresetEffects();

export function setHapticOptions(opts: LayoutOptions): void {
  enabled = opts.hapticEnabled;
  keyUpEnabled = opts.hapticOnKeyUp;
  repeatEnabled = opts.hapticOnRepeat;
  preset = opts.hapticPreset;
  pressMs = Math.min(HAPTIC_MS_MAX, Math.max(0, opts.hapticPressMs));
  longPressMs = Math.min(HAPTIC_MS_MAX, Math.max(0, opts.hapticLongPressMs));
  pressIntensity = Math.min(HAPTIC_INTENSITY_MAX, Math.max(0, opts.hapticPressIntensity));
  longPressIntensity = Math.min(HAPTIC_INTENSITY_MAX, Math.max(0, opts.hapticLongPressIntensity));
}

function start(effect: vibrator.VibrateEffect): void {
  vibrator.startVibration(effect, TOUCH_ATTRIBUTE, (err: BusinessError) => {
    if (err) {
      hilog.warn(DOMAIN, TAG, 'Vibration failed: %{public}s', err.message);
    }
  });
}

/** 系统预设效果：使用前查询设备是否支持 */
function presetEffect(): vibrator.VibrateEffect {
  const effectId = PRESET_EFFECTS.get(preset) ?? vibrator.HapticFeedback.EFFECT_HARD;
  if (vibrator.isSupportEffectSync(effectId)) {
    const effect: vibrator.VibratePreset = { type: 'preset', effectId: effectId, count: 1 };
    return effect;
  }
  const effect: vibrator.VibrateTime = { type: 'time', duration: UNSUPPORTED_PRESET_FALLBACK_MS };
  return effect;
}

/** 时长为 0 时用系统预设效果；否则按时长振动，指定了强度时用自定义振动序列 */
function vibrate(durationMs: number, intensity: number): void {
  if (durationMs <= 0) {
    start(presetEffect());
    return;
  }
  if (intensity <= 0) {
    const effect: vibrator.VibrateTime = { type: 'time', duration: durationMs };
    start(effect);
    return;
  }
  const builder: vibrator.VibratorPatternBuilder = new vibrator.VibratorPatternBuilder();
  const param: vibrator.ContinuousParam = { intensity: intensity, frequency: PATTERN_FREQUENCY };
  builder.addContinuousEvent(0, durationMs, param);
  const effect: vibrator.VibrateFromPattern = { type: 'pattern', pattern: builder.build() };
  start(effect);
}

/** 按键触感：每次按下触发一次，长按、连发、松开按设置触发 */
export function triggerHaptic(kind: HapticKind): void {
  if (!enabled) {
    return;
  }
  if (kind === 'keyUp' && !keyUpEnabled) {
    return;
  }
  if (kind === 'repeat' && !repeatEnabled) {
    return;
  }
  const long = kind === 'longPress';
  vibrate(long ? longPressMs : pressMs, long ? longPressIntensity : pressIntensity);
}
