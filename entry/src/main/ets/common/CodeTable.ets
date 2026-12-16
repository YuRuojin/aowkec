import { getTigerTable, getTigressTable, getPinyinTable, getPinyinReverseTable } from './TableLoader';

export type TableMode = 'tiger' | 'tigress' | 'pinyin';

let tableMode: TableMode = 'tiger';
// 排序过的编码数组（供二分查找用）
let sortedCodes: string[] = [];
let sortedPinyinCodes: string[] = [];
const singleCharTigerCodes: Map<string, string> = new Map<string, string>();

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

/** 切换码表并重建排序数组（方案在设置页选择，键盘页在每次 inputStart 重读设置后应用） */
export function useTable(mode: TableMode): void { tableMode = mode; rebuildIndex(); }
export function getTableMode(): TableMode { return tableMode; }

function rebuildPinyinIndex(): void {
  sortedPinyinCodes = [];
  const entries = getPinyinTable().entries();
  let entry = entries.next();
  while (!entry.done) {
    sortedPinyinCodes.push(entry.value[0]);
    entry = entries.next();
  }
  sortedPinyinCodes.sort();

  singleCharTigerCodes.clear();
  getTigerTable().forEach((words: string[], code: string) => {
    for (const word of words) {
      const firstPoint = word.codePointAt(0) ?? 0;
      const single = firstPoint > 0xFFFF ? word.length === 2 : word.length === 1;
      if (single && !singleCharTigerCodes.has(word)) {
        singleCharTigerCodes.set(word, code);
      }
    }
  });
}

/** 初始化索引（在 initTables 之后调用一次） */
export function initIndex(): void {
  rebuildIndex();
  rebuildPinyinIndex();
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
function lookupPrefixInTable(t: Map<string, string[]>, codes: string[], prefix: string, limit: number): string[] {
  if (prefix.length === 0 || codes.length === 0) return [];

  const result: string[] = [];

  // 二分查找第一个 >= prefix 的编码
  let lo = 0;
  let hi = codes.length;
  while (lo < hi) {
    const mid = (lo + hi) >>> 1;
    if (codes[mid] < prefix) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }

  // 从该位置向前收集匹配前缀的条目
  for (let i = lo; i < codes.length && result.length < limit; i++) {
    const code = codes[i];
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

export function lookupByPrefix(prefix: string, limit: number = 100): string[] {
  return lookupPrefixInTable(table(), sortedCodes, prefix, limit);
}

export function lookupPinyinByCode(code: string): string[] {
  if (code.length === 0) return [];
  return getPinyinTable().get(code) ?? [];
}

export function lookupPinyinByPrefix(prefix: string, limit: number = 100): string[] {
  return lookupPrefixInTable(getPinyinTable(), sortedPinyinCodes, prefix, limit);
}

/** 单字反查候选旁显示的虎码；词组返回空字符串 */
export function lookupTigerCode(text: string): string {
  return singleCharTigerCodes.get(text) ?? '';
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
