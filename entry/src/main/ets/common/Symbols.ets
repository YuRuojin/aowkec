export interface SymbolCategory {
  name: string;
  pages: string[][];
}

/** 把符号列表按每页 10+10+8（行1、行2 各 10 键，行3 8 键 + 退格）分页 */
function chunkSymbols(symbols: string[]): string[][] {
  const pages: string[][] = [];
  for (let i = 0; i < symbols.length; i += 28) {
    pages.push(symbols.slice(i, i + 28));
  }
  if (pages.length === 0) {
    pages.push([]);
  }
  return pages;
}

// 数字与常用符号：3 页，键位按 other/参考键盘布局 截图逐页转录
const NUMBER_COMMON_PAGES: string[][] = [
  [
    '1', '2', '3', '4', '5', '6', '7', '8', '9', '0',
    '!', '@', '#', '$', '%', '^', '&', '*', '(', ')',
    '\'', '"', '=', '_', '`', ':', ';', '?',
  ],
  [
    '~', '|', '+', '-', '\\', '/', '[', ']', '{', '}',
    '<', '>', '\u201E', '\u201D', '.', '\u2018', '\u2019', '\u00A1', '\u00BF', '\u00A5',
    '\u20AC', '\u00A3', '\u00A2', '\u00A9', '\u00AE', '\u2117', '\u2122', '\u2120',
  ],
  [
    '\u00B0', '\u00A7', '\u2116', '\u2020', '\u2021', '\u2025', '\u2026', '\u2030', '\u203B', '\u203E',
    '/', '\u203C', '\u2048', '\u2049', '!?', '\u221A', '\u03C0', '\u00B1', '\u00D7', '\u00F7',
    '\u00B6', '\u25B3', '\u00A4', '\u03BC', '\u2039', '\u203A', '\u00AB', '\u00BB',
  ],
];

export const SYMBOL_KEYBOARD: SymbolCategory[] = [
  {
    name: '\u{1F550}',
    pages: chunkSymbols(['，', '。', '？', '！', '、', '；', '：', '“', '”', '‘', '’', '（', '）', '《', '》',
      '@', '#', '%', '&', '*', '+', '-', '=', '_', '/', '\\', '|', '~', '`'])
  },
  {
    name: '1?#',
    pages: NUMBER_COMMON_PAGES,
  },
  {
    name: '( )',
    pages: chunkSymbols(['(', ')', '[', ']', '{', '}', '（', '）', '【', '】', '〔', '〕', '「', '」', '『', '』',
      '《', '》', '〈', '〉', '‹', '›', '«', '»', '〖', '〗'])
  },
  {
    name: '\u2192',
    pages: chunkSymbols(['\u2190', '\u2191', '\u2192', '\u2193', '\u2194', '\u2195', '\u2196', '\u2197', '\u2198', '\u2199',
      '\u21D0', '\u21D1', '\u21D2', '\u21D3', '\u21D4', '\u21B5', '\u21A9', '\u21AA', '\u21E6', '\u21E7',
      '\u21E8', '\u21E9', '\u21B0', '\u21B1', '\u21B2', '\u21B3', '\u21C4', '\u21C5'])
  },
  {
    name: '\u00B1\u00F7',
    pages: chunkSymbols(['+', '-', '\u00D7', '\u00F7', '=', '\u2260', '\u2248', '\u2261', '\u00B1', '\u2213', '<', '>',
      '\u2264', '\u2265', '\u221E', '\u221A', '\u221B', '\u221C', '\u2211', '\u220F', '\u222B', '\u222E',
      '\u2202', '\u2206', '\u2207', '\u2208', '\u2209', '\u2229', '\u222A', '\u2282', '\u2283', '\u2286',
      '\u2287', '\u2205', '\u2227', '\u2228', '\u00AC', '\u21D2', '\u21D4', '\u2200', '\u2203'])
  },
  {
    name: '\u2460',
    pages: chunkSymbols(['\u2460', '\u2461', '\u2462', '\u2463', '\u2464', '\u2465', '\u2466', '\u2467', '\u2468', '\u2469',
      '\u2474', '\u2475', '\u2476', '\u2477', '\u2478', '\u2479', '\u247A', '\u247B', '\u247C', '\u247D',
      '\u2160', '\u2161', '\u2162', '\u2163', '\u2164', '\u2165', '\u2166', '\u2167', '\u2168', '\u2169',
      '\u4E00', '\u4E8C', '\u4E09', '\u56DB', '\u4E94', '\u516D', '\u4E03', '\u516B', '\u4E5D', '\u5341'])
  },
  {
    name: '\u25C7',
    pages: chunkSymbols(['\u25CB', '\u25CF', '\u25CE', '\u25C7', '\u25C6', '\u25A1', '\u25A0', '\u25B3', '\u25B2', '\u25BD',
      '\u25BC', '\u2606', '\u2605', '\u203B', '\uFF0A', '\u266A', '\u266C', '\u266D', '\u266F', '\u2611',
      '\u2713', '\u2714', '\u2715', '\u2716', '\u2192', '\u2190', '\u2191', '\u2193', '\u2194', '\u2195',
      '\u21D2', '\u21D0'])
  },
  {
    name: '[\u5168]',
    pages: chunkSymbols(['\uFF01', '\uFF02', '\uFF03', '\uFF04', '\uFF05', '\uFF06', '\uFF07', '\uFF08', '\uFF09', '\uFF0A',
      '\uFF0B', '\uFF0C', '\uFF0D', '\uFF0E', '\uFF0F', '\uFF1A', '\uFF1B', '\uFF1C', '\uFF1D', '\uFF1E',
      '\uFF1F', '\uFF20', '\uFF3B', '\uFF3C', '\uFF3D', '\uFF3E', '\uFF3F', '\uFF40', '\uFF5B', '\uFF5C',
      '\uFF5D', '\uFF5E'])
  }
];

export function getPhysicalKeyboardExtraCandidates(letter: string): string[] {
  switch (letter) {
    case 'a':
      return ['!', "'"];
    case 'q':
      return ['1', '!'];
    case 'w':
      return ['2', '@'];
    case 'e':
      return ['3', '#'];
    case 'r':
      return ['4', '$'];
    case 't':
      return ['5', '%'];
    case 'y':
      return ['6', '^'];
    case 'u':
      return ['7', '&'];
    case 'i':
      return ['8', '*'];
    case 'o':
      return ['9', '('];
    case 'p':
      return ['0', ')'];
    default:
      return [];
  }
}
