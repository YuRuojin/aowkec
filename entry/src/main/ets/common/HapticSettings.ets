import { vibrator } from '@kit.SensorServiceKit';

const FIXED_HAPTIC_EFFECT_ID = 'haptic.effect.hard';
const FIXED_HAPTIC_INTENSITY = 100;
const FIXED_HAPTIC_FREQUENCY = 50;
const FIXED_FALLBACK_DURATION = 40;

function triggerPresetHaptic(): void {
  const effect: vibrator.VibratePreset = {
    type: 'preset',
    effectId: FIXED_HAPTIC_EFFECT_ID,
    count: 1,
    intensity: FIXED_HAPTIC_INTENSITY
  };
  const attribute: vibrator.VibrateAttribute = {
    usage: 'physicalFeedback'
  };
  vibrator.startVibration(effect, attribute, (_err: Error) => {
    // 震动失败不影响输入。
  });
}

function triggerTimeHaptic(): void {
  const effect: vibrator.VibrateTime = {
    type: 'time',
    duration: FIXED_FALLBACK_DURATION
  };
  const attribute: vibrator.VibrateAttribute = {
    usage: 'physicalFeedback'
  };
  vibrator.startVibration(effect, attribute, (_err: Error) => {
    // 震动失败不影响输入。
  });
}

function triggerPatternHaptic(): void {
  const builder: vibrator.VibratorPatternBuilder = new vibrator.VibratorPatternBuilder();
  const param: vibrator.TransientParam = {
    intensity: FIXED_HAPTIC_INTENSITY,
    frequency: FIXED_HAPTIC_FREQUENCY,
    index: 0
  };
  builder.addTransientEvent(0, param);
  const effect: vibrator.VibrateFromPattern = {
    type: 'pattern',
    pattern: builder.build()
  };
  const attribute: vibrator.VibrateAttribute = {
    usage: 'physicalFeedback'
  };
  vibrator.startVibration(effect, attribute, (err: Error) => {
    if (err) {
      try {
        triggerTimeHaptic();
      } catch (_e) {
        try {
          triggerPresetHaptic();
        } catch (_err) {
          // 震动失败不影响输入。
        }
      }
    }
  });
}

export function initHapticSettings(_context: Context): void {
  // 自定义震动设置已暂时停用。
}

export function refreshHapticSettings(): void {
  // 自定义震动设置已暂时停用。
}

export function triggerConfiguredHaptic(): void {
  try {
    triggerPatternHaptic();
  } catch (_e) {
    try {
      triggerTimeHaptic();
    } catch (_err) {
      try {
        triggerPresetHaptic();
      } catch (_lastErr) {
        // 震动失败不影响输入。
      }
    }
  }
}
