import { pasteboard } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { addClipboardItem, getStoredChangeCount, setStoredChangeCount } from './ClipboardHistory';

const DOMAIN = 0x0001;
const TAG = 'ClipboardManager';
/** 读取剪贴板被拒绝的错误码：临时授权已回收 */
const ERR_PERMISSION_DENIED = 201;

interface UnreadListener {
  cb: (hasNew: boolean) => void;
}

let gSystemPasteboard: pasteboard.SystemPasteboard | null = null;
let gUpdateListener: (() => void) | null = null;
let gUnread: boolean = false;
let gStarted: boolean = false;
let gLastSeenChangeCount: number = 0;
const gUnreadListeners: UnreadListener[] = [];
// 粘贴控件点击后的临时授权标记：授权持续到灭屏、应用切后台或退出，期间读取次数不限
let gAuthorized: boolean = false;
/** 用户关闭提示后，使已经开始的读取不再触发上屏或重新显示建议 */
let gPromptGeneration: number = 0;

/** 取出剪贴板数据里的纯文本：首选主文本，主条目不是纯文本时找第一个带纯文本的条目 */
function plainTextOf(data: pasteboard.PasteData): string {
  const primary = data.getPrimaryText();
  if (primary.length > 0) {
    return primary;
  }
  const count = data.getRecordCount();
  for (let i = 0; i < count; i++) {
    const text = data.getRecord(i).plainText;
    if (text.length > 0) {
      return text;
    }
  }
  return '';
}

function notifyUnread(): void {
  for (const l of gUnreadListeners) {
    try {
      l.cb(gUnread);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'Unread listener threw: %{public}s', JSON.stringify(e));
    }
  }
}

/** 剪贴板当前是否含纯文本；查询失败按没有处理 */
function hasPlainText(): boolean {
  if (!gSystemPasteboard) {
    return false;
  }
  try {
    return gSystemPasteboard.hasDataType(pasteboard.MIMETYPE_TEXT_PLAIN);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'hasDataType failed: %{public}s', JSON.stringify(e));
    return false;
  }
}

/** 对照系统剪贴板的变化次数与上次读取时记录的次数，更新“有未读的复制内容”状态 */
function checkPasteboardState(): void {
  if (!gSystemPasteboard) {
    return;
  }
  try {
    gLastSeenChangeCount = gSystemPasteboard.getChangeCount();
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'getChangeCount failed: %{public}s', JSON.stringify(e));
    return;
  }
  const hasNew = gLastSeenChangeCount !== getStoredChangeCount() && hasPlainText();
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
    if (!gAuthorized) {
      // 未授权：只凭变化次数探测有新的复制，由粘贴控件去读取
      checkPasteboardState();
      return;
    }
    // 粘贴控件授权期间：复制了纯文本就直接读取并写入历史
    if (hasPlainText()) {
      readCurrentPasteboard();
    }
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
      hilog.warn(DOMAIN, TAG, 'off(update) failed: %{public}s', JSON.stringify(e));
    }
  }
  gUpdateListener = null;
  gSystemPasteboard = null;
  gStarted = false;
}

export function subscribeUnreadClipboard(cb: (hasNew: boolean) => void): () => void {
  const listener: UnreadListener = { cb };
  gUnreadListeners.push(listener);
  try {
    cb(gUnread);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'Unread listener threw: %{public}s', JSON.stringify(e));
  }
  return () => {
    const idx = gUnreadListeners.indexOf(listener);
    if (idx >= 0) {
      gUnreadListeners.splice(idx, 1);
    }
  };
}

/**
 * 读取系统剪贴板的当前文本。读取成功后把变化次数记为已读，并把文本加入历史、显示为剪贴板建议。
 * 调用前应用必须已持有剪贴板读取授权（粘贴控件点击后的临时授权）。
 */
export function readCurrentPasteboard(): Promise<string> {
  return new Promise((resolve) => {
    if (!gSystemPasteboard) {
      resolve('');
      return;
    }
    const systemPasteboard = gSystemPasteboard;
    const promptGeneration = gPromptGeneration;
    systemPasteboard.getData().then((pasteData: pasteboard.PasteData) => {
      const text: string = plainTextOf(pasteData);
      try {
        gLastSeenChangeCount = systemPasteboard.getChangeCount();
        setStoredChangeCount(gLastSeenChangeCount);
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'getChangeCount failed: %{public}s', JSON.stringify(e));
      }
      if (gUnread) {
        gUnread = false;
        notifyUnread();
      }
      if (text.length > 0) {
        addClipboardItem(text, gLastSeenChangeCount);
      }
      if (promptGeneration !== gPromptGeneration) {
        resolve('');
        return;
      }
      if (text.length > 0) {
        showSuggestion(text);
      }
      resolve(text);
    }).catch((err: BusinessError) => {
      if (err.code === ERR_PERMISSION_DENIED) {
        // 临时授权已回收（灭屏、切后台、退出后），停止自动记录，等待下一次粘贴控件点击
        hilog.info(DOMAIN, TAG, 'Pasteboard authorization revoked');
        gAuthorized = false;
      } else {
        hilog.warn(DOMAIN, TAG, 'getData failed: %{public}d %{public}s', err.code, err.message);
      }
      resolve('');
    });
  });
}

/** 粘贴控件点击授权成功后调用：开启本次前台会话内的剪贴板自动记录 */
export function markPasteAuthorized(): void {
  gAuthorized = true;
}

/** 剪贴板建议的显示时长（ms），对应 fcitx5-android 的 clipboardItemTimeout 默认值 30 秒 */
export const CLIPBOARD_SUGGESTION_TIMEOUT_MS: number = 30000;

type SuggestionListener = (text: string) => void;
const gSuggestionListeners: SuggestionListener[] = [];
let gSuggestion: string = '';
let gSuggestionShownAt: number = 0;

/** 当前仍在显示时长内的剪贴板建议文本，超时返回空字符串 */
function currentSuggestion(): string {
  if (gSuggestion.length === 0 || Date.now() - gSuggestionShownAt >= CLIPBOARD_SUGGESTION_TIMEOUT_MS) {
    return '';
  }
  return gSuggestion;
}

function notifySuggestion(): void {
  const text = currentSuggestion();
  const snapshot = gSuggestionListeners.slice();
  for (const cb of snapshot) {
    try {
      cb(text);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'Suggestion listener threw: %{public}s', JSON.stringify(e));
    }
  }
}

function showSuggestion(text: string): void {
  gSuggestion = text;
  gSuggestionShownAt = Date.now();
  notifySuggestion();
}

/** 用户已使用或关闭了这条建议：立即停止显示 */
export function dismissClipboardSuggestion(): void {
  if (gSuggestion.length === 0) {
    return;
  }
  gSuggestion = '';
  gSuggestionShownAt = 0;
  notifySuggestion();
}

/** 关闭当前复制内容的粘贴提示；当前变化次数记为已处理，下一次复制时重新提示 */
export function dismissClipboardPrompt(): void {
  gPromptGeneration++;
  if (gSystemPasteboard) {
    try {
      gLastSeenChangeCount = gSystemPasteboard.getChangeCount();
      setStoredChangeCount(gLastSeenChangeCount);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'Dismiss prompt failed: %{public}s', JSON.stringify(e));
    }
  }
  if (gUnread) {
    gUnread = false;
    notifyUnread();
  }
  dismissClipboardSuggestion();
}

/** 订阅剪贴板建议（工具栏条空闲时显示最近一次读取到的文本），订阅时立即回调当前值 */
export function subscribeClipboardSuggestion(cb: (text: string) => void): () => void {
  gSuggestionListeners.push(cb);
  cb(currentSuggestion());
  return () => {
    const idx = gSuggestionListeners.indexOf(cb);
    if (idx >= 0) {
      gSuggestionListeners.splice(idx, 1);
    }
  };
}
