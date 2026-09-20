import { getTigerTable, getTigressTable, getPinyinTable, getPinyinReverseTable } from './TableLoader';

export type TableMode = 'tiger' | 'tigress' | 'pinyin';

let tableMode: TableMode = 'tiger';
// 排序过的编码数组（供二分查找用）
let sortedCodes: string[] = [];

function table(): Map<string, string[]> {
  switch (tableMode) {
    case 'tiger': return getTigerTable();
    case 'tigress': return getTigressTable();
    case 'pinyin': return getPinyinTable();
  }
}

/** 表切换时重建排序数组 */
function rebuildIndex(): void {
  const t = table();
  sortedCodes = [];
  const entries = t.entries();
  let entry = entries.next();
  while (!entry.done) {
    sortedCodes.push(entry.value[0]);
    entry = entries.next();
  }
  sortedCodes.sort();
}

export function useTigerTable(): void { tableMode = 'tiger'; rebuildIndex(); }
export function useTigressTable(): void { tableMode = 'tigress'; rebuildIndex(); }
export function usePinyinTable(): void { tableMode = 'pinyin'; rebuildIndex(); }
export function getTableMode(): TableMode { return tableMode; }

/** 初始化索引（在 initTables 之后调用一次） */
export function initIndex(): void {
  rebuildIndex();
}

/** 精确匹配：O(1) */
export function lookupByCode(code: string): string[] {
  if (code.length === 0) return [];
  return table().get(code) ?? [];
}

/**
 * 前缀查询：二分查找定位 + 顺序收集（O(log n + k)）
 * @param prefix 编码前缀
 * @param limit  最多返回条数
 */
export function lookupByPrefix(prefix: string, limit: number = 100): string[] {
  if (prefix.length === 0 || sortedCodes.length === 0) return [];

  const t = table();
  const result: string[] = [];

  // 二分查找第一个 >= prefix 的编码
  let lo = 0;
  let hi = sortedCodes.length;
  while (lo < hi) {
    const mid = (lo + hi) >>> 1;
    if (sortedCodes[mid] < prefix) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }

  // 从该位置向前收集匹配前缀的条目
  for (let i = lo; i < sortedCodes.length && result.length < limit; i++) {
    const code = sortedCodes[i];
    if (!code.startsWith(prefix)) break;
    const words = t.get(code);
    if (words) {
      for (let j = 0; j < words.length && result.length < limit; j++) {
        result.push(words[j]);
      }
    }
  }

  return result;
}

/**
 * 反查拼音：根据汉字查询拼音
 * @param char 单个汉字
 * @returns 拼音列表，未找到返回空数组
 */
export function lookupPinyin(char: string): string[] {
  return getPinyinReverseTable().get(char) ?? [];
}

/** 当前表条数 */
export function getCodeTableSize(): number {
  return table().size;
}
