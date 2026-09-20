import { inputDevice } from '@kit.InputKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'PhysicalKeyboardState';

let gPhysicalKeyboardConnected: boolean = false;
let gChangeCallbacks: Array<(connected: boolean) => void> = [];
let gListenerRegistered: boolean = false;

/** 通知所有已注册的回调 */
function notifyCallbacks(): void {
  gChangeCallbacks.forEach(cb => cb(gPhysicalKeyboardConnected));
}

function refreshPhysicalKeyboardState(): Promise<void> {
  return inputDevice.getDeviceList().then((data: Array<number>) => {
    const checks: Array<Promise<boolean>> = [];
    for (let i = 0; i < data.length; ++i) {
      checks.push(
        inputDevice.getKeyboardType(data[i])
          .then((type: inputDevice.KeyboardType) => type === inputDevice.KeyboardType.ALPHABETIC_KEYBOARD)
          .catch((err: Error) => {
            hilog.warn(DOMAIN, TAG, 'Failed to get keyboard type: %{public}s', err.message);
            return false;
          })
      );
    }
    return Promise.all(checks).then((results: boolean[]) => {
      gPhysicalKeyboardConnected = false;
      for (const connected of results) {
        if (connected) {
          gPhysicalKeyboardConnected = true;
          break;
        }
      }
    });
  });
}

/**
 * 扫描所有输入设备，检测是否存在物理键盘（ALPHABETIC_KEYBOARD）。
 * 返回 Promise<boolean>，调用方可以等待检测完成后再决定面板模式。
 * 同时注册设备热插拔监听（仅注册一次）。
 */
export function detectPhysicalKeyboard(): Promise<boolean> {
  try {
    return refreshPhysicalKeyboardState().then(() => {
      hilog.info(DOMAIN, TAG, 'Physical keyboard detected: %{public}s',
        gPhysicalKeyboardConnected.toString());

      if (!gListenerRegistered) {
        gListenerRegistered = true;
        inputDevice.on('change', (data: inputDevice.DeviceListener) => {
          const was = gPhysicalKeyboardConnected;
          hilog.info(DOMAIN, TAG, 'Input device changed: %{public}s id=%{public}d',
            data.type, data.deviceId);
          refreshPhysicalKeyboardState().then(() => {
            if (was !== gPhysicalKeyboardConnected) {
              hilog.info(DOMAIN, TAG, 'Physical keyboard %{public}s -> %{public}s',
                was.toString(), gPhysicalKeyboardConnected.toString());
              notifyCallbacks();
            }
          });
        });
      }

      // 初始检测完成后也通知回调
      notifyCallbacks();
      return gPhysicalKeyboardConnected;
    }).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, 'Failed to detect physical keyboard: %{public}s', err.message);
      return gPhysicalKeyboardConnected;
    });
  } catch (err) {
    hilog.error(DOMAIN, TAG, 'Failed to init input device: %{public}s', JSON.stringify(err));
    return Promise.resolve(gPhysicalKeyboardConnected);
  }
}

/** 当前是否已连接物理键盘 */
export function isPhysicalKeyboardConnected(): boolean {
  return gPhysicalKeyboardConnected;
}

/**
 * 注册物理键盘连接状态变化回调。
 * @returns 一个取消注册的函数
 */
export function onPhysicalKeyboardChange(cb: (connected: boolean) => void): () => void {
  gChangeCallbacks.push(cb);
  return () => {
    const idx = gChangeCallbacks.indexOf(cb);
    if (idx >= 0) {
      gChangeCallbacks.splice(idx, 1);
    }
  };
}
