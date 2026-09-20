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

interface Listener {
  cb: (items: string[]) => void;
}

let gPrefs: preferences.Preferences | null = null;
let gItems: string[] = [];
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
      const parsed = JSON.parse(raw) as string[];
      if (Array.isArray(parsed)) {
        gItems = parsed.filter((s) => typeof s === 'string' && s.length > 0).slice(0, MAX_ITEMS);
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

export function addClipboardItem(text: string): void {
  const trimmed = trimText(text);
  if (trimmed.length === 0) {
    return;
  }
  const existingIdx = gItems.indexOf(trimmed);
  if (existingIdx === 0) {
    return;
  }
  if (existingIdx > 0) {
    gItems.splice(existingIdx, 1);
  }
  gItems.unshift(trimmed);
  if (gItems.length > MAX_ITEMS) {
    gItems.length = MAX_ITEMS;
  }
  persist();
  notifyListeners();
}

export function removeClipboardItem(text: string): void {
  const idx = gItems.indexOf(text);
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

export function getClipboardItems(): string[] {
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

export function subscribeClipboardChange(cb: (items: string[]) => void): () => void {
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
