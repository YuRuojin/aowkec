import { pasteboard } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { addClipboardItem, getStoredChangeCount, setStoredChangeCount } from './ClipboardHistory';

const DOMAIN = 0x0001;
const TAG = 'ClipboardManager';

interface UnreadListener {
  cb: (hasNew: boolean) => void;
}

let gSystemPasteboard: pasteboard.SystemPasteboard | null = null;
let gUpdateListener: (() => void) | null = null;
let gUnread: boolean = false;
let gStarted: boolean = false;
let gLastSeenChangeCount: number = 0;
let gAppContext: common.Context | null = null;
const gUnreadListeners: UnreadListener[] = [];

function notifyUnread(): void {
  for (const l of gUnreadListeners) {
    try {
      l.cb(gUnread);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'Unread listener threw: %{public}s', JSON.stringify(e));
    }
  }
}

function checkPasteboardState(): void {
  if (!gSystemPasteboard) {
    return;
  }
  try {
    gLastSeenChangeCount = gSystemPasteboard.getChangeCount();
  } catch (e) {
    gLastSeenChangeCount = 0;
  }
  const stored = getStoredChangeCount();
  const hasNew = gLastSeenChangeCount !== stored;
  if (hasNew !== gUnread) {
    gUnread = hasNew;
    notifyUnread();
  }
}

export function startClipboardManager(context: common.Context): void {
  if (gStarted) {
    return;
  }
  gStarted = true;
  gAppContext = context;
  gLastSeenChangeCount = getStoredChangeCount();

  try {
    gSystemPasteboard = pasteboard.getSystemPasteboard();
  } catch (e) {
    hilog.error(DOMAIN, TAG, 'getSystemPasteboard failed: %{public}s', JSON.stringify(e));
    gSystemPasteboard = null;
    gStarted = false;
    return;
  }

  gUpdateListener = (): void => {
    hilog.info(DOMAIN, TAG, 'Pasteboard update event');
    checkPasteboardState();
  };
  try {
    gSystemPasteboard.on('update', gUpdateListener);
  } catch (e) {
    hilog.error(DOMAIN, TAG, 'on(update) failed: %{public}s', JSON.stringify(e));
  }

  checkPasteboardState();
}

export function stopClipboardManager(): void {
  if (!gStarted) {
    return;
  }
  if (gSystemPasteboard && gUpdateListener) {
    try {
      gSystemPasteboard.off('update', gUpdateListener);
    } catch (e) {
      // ignore
    }
  }
  gUpdateListener = null;
  gSystemPasteboard = null;
  gStarted = false;
  gAppContext = null;
}

export function hasUnreadClipboard(): boolean {
  return gUnread;
}

export function subscribeUnreadClipboard(cb: (hasNew: boolean) => void): () => void {
  const listener: UnreadListener = { cb };
  gUnreadListeners.push(listener);
  try {
    cb(gUnread);
  } catch (e) {
    // ignore
  }
  return () => {
    const idx = gUnreadListeners.indexOf(listener);
    if (idx >= 0) {
      gUnreadListeners.splice(idx, 1);
    }
  };
}

/**
 * 从系统剪贴板读取当前文本内容。
 * 读取成功后将 changeCount 同步到 stored，并把内容加入历史缓存。
 * 返回读取到的文本（可能为空字符串）。
 *
 * 注意：调用方需保证系统已授予本应用读取剪贴板权限（应用内置 IME 推荐使用 PasteButton 安全控件走 10s 临时授权）。
 */
export function readCurrentPasteboard(): Promise<string> {
  return new Promise((resolve) => {
    if (!gSystemPasteboard) {
      resolve('');
      return;
    }
    gSystemPasteboard.getData().then((pasteData: pasteboard.PasteData) => {
      const text: string = pasteData.getPrimaryText() ?? '';
      try {
        gLastSeenChangeCount = gSystemPasteboard?.getChangeCount() ?? gLastSeenChangeCount;
        setStoredChangeCount(gLastSeenChangeCount);
      } catch (e) {
        // ignore
      }
      if (gUnread) {
        gUnread = false;
        notifyUnread();
      }
      if (text.length > 0) {
        addClipboardItem(text, gLastSeenChangeCount);
      }
      resolve(text);
    }).catch((err: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'getData failed: %{public}s', err.message ?? JSON.stringify(err));
      resolve('');
    });
  });
}

export function refreshClipboardState(): void {
  checkPasteboardState();
}

/** 当前系统剪贴板的 changeCount（update 事件或读取时刷新），供 UI 判断缓存内容是否仍然最新 */
export function getCurrentChangeCount(): number {
  return gLastSeenChangeCount;
}

/**
 * 把当前系统剪贴板的 changeCount 同步到 stored，等价于"已读"。
 * 不会触发 getData()，不会读剪贴板内容。
 * 用于：preview × 取消时、preview 点击文字上屏缓存里内容时等场景。
 */
export function markClipboardRead(): void {
  if (!gSystemPasteboard) {
    return;
  }
  try {
    gLastSeenChangeCount = gSystemPasteboard.getChangeCount();
    setStoredChangeCount(gLastSeenChangeCount);
  } catch (e) {
    // ignore
  }
  if (gUnread) {
    gUnread = false;
    notifyUnread();
  }
}
