import { util } from '@kit.ArkTS';
import { resourceManager } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0002;
const TAG = 'TableLoader';

let tigerTable: Map<string, string[]> = new Map();
let tigressTable: Map<string, string[]> = new Map();
let pinyinTable: Map<string, string[]> = new Map();
let pinyinReverseTable: Map<string, string[]> = new Map();
let loaded = false;

/**
 * 从 rawfile 加载码表文本并构建 Map
 * 必须在 InputMethodService.onCreate 中调用一次
 */
export async function initTables(context: Context): Promise<void> {
  if (loaded) {
    return;
  }
  try {
    const resMgr: resourceManager.ResourceManager = context.resourceManager;
    const results = await Promise.all([
      resMgr.getRawFileContent('tiger.txt'),
      resMgr.getRawFileContent('tigress.txt'),
      resMgr.getRawFileContent('pinyin.txt'),
      resMgr.getRawFileContent('pinyin_reverse.txt')
    ]);

    const textDecoder = new util.TextDecoder('utf-8');
    tigerTable = parseRaw(textDecoder.decodeToString(results[0] as Uint8Array));
    tigressTable = parseRaw(textDecoder.decodeToString(results[1] as Uint8Array));
    pinyinTable = parseRaw(textDecoder.decodeToString(results[2] as Uint8Array));
    pinyinReverseTable = parseReverse(textDecoder.decodeToString(results[3] as Uint8Array));
    loaded = true;

    hilog.info(DOMAIN, TAG,
      'Tables loaded: tiger=%{public}d, tigress=%{public}d, pinyin=%{public}d, reverse=%{public}d',
      tigerTable.size, tigressTable.size, pinyinTable.size, pinyinReverseTable.size);
  } catch (err) {
    hilog.error(DOMAIN, TAG, 'Failed to load tables: %{public}s', JSON.stringify(err));
  }
}

/**
 * 解析 rawfile 文本为 Map<编码, 字词[]>
 * 格式: 编码<TAB>词1 词2 ...
 */
function parseRaw(text: string): Map<string, string[]> {
  const map = new Map<string, string[]>();
  const lines = text.split('\n');
  for (const line of lines) {
    const cleanLine = line.trim();
    if (cleanLine.length === 0 || cleanLine.startsWith('#')) continue;
    const tabIdx = cleanLine.indexOf('\t');
    if (tabIdx === -1) continue;
    const code = cleanLine.slice(0, tabIdx).trim().toLowerCase();
    const wordsStr = cleanLine.slice(tabIdx + 1);
    const words: string[] = [];
    const seen = new Set<string>();
    const rawWords = wordsStr.split(/\s+/);
    for (const rawWord of rawWords) {
      const word = rawWord.trim();
      if (word.length === 0 || word.indexOf('\uFFFD') >= 0 || seen.has(word)) {
        continue;
      }
      seen.add(word);
      words.push(word);
    }
    if (code.length > 0 && words.length > 0) {
      map.set(code, words);
    }
  }
  return map;
}

/**
 * 解析拼音反查表: 字<TAB>拼音1 拼音2 ...
 */
function parseReverse(text: string): Map<string, string[]> {
  const map = new Map<string, string[]>();
  const lines = text.split('\n');
  for (const line of lines) {
    const cleanLine = line.trim();
    if (cleanLine.length === 0 || cleanLine.startsWith('#')) continue;
    const tabIdx = cleanLine.indexOf('\t');
    if (tabIdx === -1) continue;
    const char = cleanLine.slice(0, tabIdx).trim();
    const pinyinStr = cleanLine.slice(tabIdx + 1);
    const pinyins = pinyinStr.split(/\s+/).filter(w => w.length > 0);
    if (char.length > 0 && pinyins.length > 0) {
      map.set(char, pinyins);
    }
  }
  return map;
}

/** 获取虎单表 */
export function getTigerTable(): Map<string, string[]> {
  return tigerTable;
}

/** 获取虎词表 */
export function getTigressTable(): Map<string, string[]> {
  return tigressTable;
}

/** 获取拼音表 */
export function getPinyinTable(): Map<string, string[]> {
  return pinyinTable;
}

/** 获取拼音反查表 */
export function getPinyinReverseTable(): Map<string, string[]> {
  return pinyinReverseTable;
}

/** 是否已完成加载 */
export function isTableLoaded(): boolean {
  return loaded;
}
