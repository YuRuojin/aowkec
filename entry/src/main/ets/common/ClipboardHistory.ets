import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'ClipboardHistory';
const STORE_NAME = 'aowkec_clipboard_history';
const ITEMS_KEY = 'items';
const CHANGE_COUNT_KEY = 'change_count';
const MAX_ITEMS = 30;
const MAX_ITEM_LENGTH = 4096;

/** 粘贴记录项：text 为内容，changeCount 为读取时系统剪贴板的 changeCount（-1 表示未知/旧数据） */
export interface ClipboardItem {
  text: string;
  changeCount: number;
}

interface Listener {
  cb: (items: ClipboardItem[]) => void;
}

let gPrefs: preferences.Preferences | null = null;
let gItems: ClipboardItem[] = [];
let gLoaded: boolean = false;
let gInitPromise: Promise<void> | null = null;
const gListeners: Listener[] = [];

function notifyListeners(): void {
  for (const l of gListeners) {
    try {
      l.cb(gItems.slice());
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'Listener threw: %{public}s', JSON.stringify(e));
    }
  }
}

function trimText(text: string): string {
  if (text.length <= MAX_ITEM_LENGTH) {
    return text;
  }
  return text.substring(0, MAX_ITEM_LENGTH);
}

/** 兼容旧版纯字符串存储 */
function toItem(raw: object): ClipboardItem | null {
  if (typeof raw === 'string') {
    const s = raw as string;
    return s.length > 0 ? { text: s, changeCount: -1 } : null;
  }
  const item = raw as ClipboardItem;
  if (item && typeof item.text === 'string' && item.text.length > 0) {
    return { text: item.text, changeCount: typeof item.changeCount === 'number' ? item.changeCount : -1 };
  }
  return null;
}

async function ensureLoaded(context: common.Context): Promise<void> {
  if (gLoaded) {
    return;
  }
  if (gInitPromise) {
    return gInitPromise;
  }
  gInitPromise = (async () => {
    try {
      gPrefs = await preferences.getPreferences(context, STORE_NAME);
      const raw = gPrefs.getSync(ITEMS_KEY, '[]') as string;
      const parsed = JSON.parse(raw) as object[];
      if (Array.isArray(parsed)) {
        gItems = [];
        for (const r of parsed) {
          const item = toItem(r);
          if (item) {
            gItems.push(item);
          }
        }
        gItems = gItems.slice(0, MAX_ITEMS);
      } else {
        gItems = [];
      }
      gLoaded = true;
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(DOMAIN, TAG, 'Init preferences failed: %{public}s', err.message ?? JSON.stringify(e));
      gItems = [];
      gLoaded = true;
    }
  })();
  return gInitPromise;
}

function persist(): void {
  if (!gPrefs) {
    return;
  }
  try {
    gPrefs.putSync(ITEMS_KEY, JSON.stringify(gItems));
    gPrefs.flush((err: BusinessError) => {
      if (err) {
        hilog.warn(DOMAIN, TAG, 'Flush failed: %{public}s', err.message);
      }
    });
  } catch (e) {
    hilog.error(DOMAIN, TAG, 'Persist failed: %{public}s', JSON.stringify(e));
  }
}

export async function initClipboardHistory(context: common.Context): Promise<void> {
  await ensureLoaded(context);
}

export function addClipboardItem(text: string, changeCount: number): void {
  const trimmed = trimText(text);
  if (trimmed.length === 0) {
    return;
  }
  const existingIdx = gItems.findIndex((item: ClipboardItem) => item.text === trimmed);
  if (existingIdx === 0) {
    gItems[0].changeCount = changeCount;
    persist();
    return;
  }
  if (existingIdx > 0) {
    gItems.splice(existingIdx, 1);
  }
  gItems.unshift({ text: trimmed, changeCount: changeCount });
  if (gItems.length > MAX_ITEMS) {
    gItems.length = MAX_ITEMS;
  }
  persist();
  notifyListeners();
}

export function removeClipboardItem(item: ClipboardItem): void {
  const idx = gItems.findIndex((it: ClipboardItem) => it.text === item.text);
  if (idx < 0) {
    return;
  }
  gItems.splice(idx, 1);
  persist();
  notifyListeners();
}

export function clearClipboardHistory(): void {
  if (gItems.length === 0) {
    return;
  }
  gItems = [];
  persist();
  notifyListeners();
}

export function getClipboardItems(): ClipboardItem[] {
  return gItems.slice();
}

export function getStoredChangeCount(): number {
  if (!gPrefs) {
    return 0;
  }
  try {
    return gPrefs.getSync(CHANGE_COUNT_KEY, 0) as number;
  } catch (e) {
    return 0;
  }
}

export function setStoredChangeCount(count: number): void {
  if (!gPrefs) {
    return;
  }
  try {
    gPrefs.putSync(CHANGE_COUNT_KEY, count);
    gPrefs.flush((err: BusinessError) => {
      if (err) {
        hilog.warn(DOMAIN, TAG, 'Flush changeCount failed: %{public}s', err.message);
      }
    });
  } catch (e) {
    hilog.error(DOMAIN, TAG, 'Persist changeCount failed: %{public}s', JSON.stringify(e));
  }
}

export function subscribeClipboardChange(cb: (items: ClipboardItem[]) => void): () => void {
  const listener: Listener = { cb };
  gListeners.push(listener);
  if (gLoaded) {
    try {
      cb(gItems.slice());
    } catch (e) {
      // ignore
    }
  }
  return () => {
    const idx = gListeners.indexOf(listener);
    if (idx >= 0) {
      gListeners.splice(idx, 1);
    }
  };
}
