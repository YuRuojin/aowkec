import { CandidateEngine } from './CandidateEngine';
import { getTextInputClient, getKeyboardController } from './Session';
import { getTableMode } from './CodeTable';
import { hideCandidatePanel, showCandidatePanel } from './CandidatePanelState';
import { inputMethodEngine } from '@kit.IMEKit';

export enum ToolbarLayer {
  COLLAPSED,
  EXPANDED,
  CANDIDATE,
  CLIPBOARD,
  SYMBOL,
  NUMPAD,
  ENGLISH,
  EMOJI
}

const engine = new CandidateEngine();
let onRefresh: (() => void) | null = null;
let onToolbarLayer: ((layer: ToolbarLayer) => void) | null = null;
let onLanguageModeChange: ((english: boolean) => void) | null = null;
const CLEAR_TEXT_BATCH_SIZE = 16;
const CLEAR_TEXT_MAX_ROUNDS = 24;
const CLEAR_TEXT_INTERVAL_MS = 16;

let englishMode = false;
let clearTextTaskId = 0;
let clearTextTimerId = -1;

// 智能引号状态：记录上一次输入的是左引号还是右引号
let singleQuoteOpen = false;  // true = 已输入左单引号 '，下次应输入右单引号 '
let doubleQuoteOpen = false;  // true = 已输入左双引号 "，下次应输入右双引号 "

// 中文模式下的副键符号映射
const CN_SUB_MAP: Record<string, string> = {
  'k': '（',   // （ 全角左括号
  'l': '）',   // ） 全角右括号
  'x': '：',   // ： 全角冒号
  'v': '？',   // ？ 全角问号
  'b': '！',   // ！ 全角感叹号
  'm': '、',   // 、 顿号
};

// 英文模式下的副键符号映射（仅覆盖与默认 sub 不同的）
const EN_SUB_MAP: Record<string, string> = {
  'm': '/',        // / 斜杠
};

function cancelPendingClearText(): void {
  clearTextTaskId++;
  if (clearTextTimerId !== -1) {
    clearTimeout(clearTextTimerId);
    clearTextTimerId = -1;
  }
}

function rawDeleteForward(length: number): void {
  const client = getTextInputClient();
  if (!client) return;
  try {
    client.deleteForward(length).catch(() => {
      // ignore
    });
  } catch (_e) {
    // ignore
  }
}

function rawDeleteBackward(length: number): void {
  const client = getTextInputClient();
  if (!client) return;
  try {
    client.deleteBackward(length).catch(() => {
      // ignore
    });
  } catch (_e) {
    // ignore
  }
}

function rawDeleteForwardAsync(length: number): Promise<boolean> {
  const client = getTextInputClient();
  if (!client) return Promise.resolve(false);
  try {
    if (length < 1) {
      return Promise.resolve(false);
    }
    return client.deleteForward(length).then((result: boolean) => {
      return result;
    }).catch(() => {
      return false;
    });
  } catch (_e) {
    return Promise.resolve(false);
  }
}

function getForwardTextAsync(length: number): Promise<string> {
  const client = getTextInputClient();
  if (!client) return Promise.resolve('');
  try {
    if (length < 1) {
      return Promise.resolve('');
    }
    return client.getForward(length).catch(() => {
      return '';
    });
  } catch (_e) {
    return Promise.resolve('');
  }
}

function scheduleClearTextRound(taskId: number, round: number): void {
  if (taskId !== clearTextTaskId || round >= CLEAR_TEXT_MAX_ROUNDS) {
    return;
  }

  getForwardTextAsync(CLEAR_TEXT_BATCH_SIZE).then((textBefore: string) => {
    if (taskId !== clearTextTaskId) {
      return;
    }
    if (textBefore.length === 0) {
      return;
    }
    rawDeleteForwardAsync(textBefore.length).then(() => {
      if (taskId !== clearTextTaskId) {
        return;
      }
      clearTextTimerId = setTimeout(() => {
        clearTextTimerId = -1;
        scheduleClearTextRound(taskId, round + 1);
      }, CLEAR_TEXT_INTERVAL_MS);
    });
  });
}

function safeInsertText(text: string): void {
  cancelPendingClearText();
  const client = getTextInputClient();
  if (!client) return;
  try {
    client.insertText(text).catch(() => {
      // 输入端异常不应破坏输入法状态。
    });
  } catch (_e) {
    // 输入端异常不应破坏输入法状态。
  }
}

function safeDeleteForward(length: number): void {
  cancelPendingClearText();
  rawDeleteForward(length);
}

function safeDeleteBackward(length: number): void {
  cancelPendingClearText();
  rawDeleteBackward(length);
}

function safeSendKeyFunction(action: number): void {
  cancelPendingClearText();
  const client = getTextInputClient();
  if (!client) return;
  try {
    client.sendKeyFunction(action).catch(() => {
      // ignore
    });
  } catch (_e) {
    // ignore
  }
}

function safeSendEditorEnter(): void {
  cancelPendingClearText();
  const client = getTextInputClient();
  if (!client) return;
  try {
    client.getEditorAttribute().then((attr: inputMethodEngine.EditorAttribute) => {
      if (engine.getBuffer().length === 0) {
        safeSendKeyFunction(attr.enterKeyType);
      }
    }).catch(() => {
      if (engine.getBuffer().length === 0) {
        safeSendKeyFunction(0);
      }
    });
  } catch (_e) {
    safeSendKeyFunction(0);
  }
}

export function setOnRefresh(cb: () => void): void { onRefresh = cb; }
export function setOnToolbarLayer(cb: (layer: ToolbarLayer) => void): void { onToolbarLayer = cb; }
export function setOnLanguageModeChange(cb: ((english: boolean) => void) | null): void {
  onLanguageModeChange = cb;
}
export function getCandidates(): string[] { return engine.getCandidates().slice(0, 32); }
export function getBuffer(): string { return engine.getBuffer(); }
export function isEnglishMode(): boolean { return englishMode; }
export function refreshInputState(): void { notifyUI(); }

/** 当前是否有编码 buffer — 用于物理键盘模式下判断是否正在组合输入 */
export function isComposing(): boolean {
  return engine.getBuffer().length > 0;
}

export function isSingleQuoteOpen(): boolean { return singleQuoteOpen; }
export function isDoubleQuoteOpen(): boolean { return doubleQuoteOpen; }

function notifyUI(): void { if (onRefresh) onRefresh(); }

function notifyLanguageModeChange(changed: boolean): void {
  if (changed && onLanguageModeChange) {
    onLanguageModeChange(englishMode);
  }
}

function updateCandidatePanelVisibility(): void {
  if (engine.getBuffer().length > 0 && engine.getCandidates().length > 0) {
    showCandidatePanel();
  } else {
    hideCandidatePanel();
  }
}

// ============ 英文模式 ============

export function switchToEnglishMode(): void {
  const changed = !englishMode;
  engine.clear();
  englishMode = true;
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.ENGLISH);
  notifyLanguageModeChange(changed);
  notifyUI();
}

export function switchToChineseMode(): void {
  const changed = englishMode;
  englishMode = false;
  engine.clear();
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyLanguageModeChange(changed);
  notifyUI();
}

export function inputEnglishLetter(letter: string): void {
  safeInsertText(letter);
}

export function inputEnglishBackspace(): void {
  safeDeleteForward(1);
}

export function inputForwardDelete(): void {
  safeDeleteBackward(1);
}

export function inputEnglishSpace(): void {
  safeInsertText(' ');
}

/** 英文逗号 */
export function inputEnglishComma(): void {
  safeInsertText(',');
}

/** 英文句号 */
export function inputEnglishPeriod(): void {
  safeInsertText('.');
}

/** 直接插入文本（用于数字、符号等副键，不受中英文模式影响） */
export function inputDirectText(text: string): void {
  safeInsertText(text);
}

/**
 * 副键符号上屏：根据中英文模式解析正确的符号并插入。
 * 中文模式下使用全角标点；英文模式下使用半角标点。
 * z/c 键实现智能引号配对：第一次输入上引号，第二次输入下引号。
 */
export function resolveAndInputSubSymbol(keyLabel: string, defaultSub: string): void {
  if (englishMode) {
    // 英文模式：使用默认半角符号（m 键例外，英文用 /）
    if (keyLabel === 'm') {
      safeInsertText('/');
    } else if (keyLabel === 'z') {
      safeInsertText("'");
    } else if (keyLabel === 'c') {
      safeInsertText('"');
    } else {
      safeInsertText(defaultSub);
    }
    return;
  }

  // 中文模式：使用全角标点
  if (keyLabel === 'z') {
    // 智能单引号配对
    const ch = singleQuoteOpen ? '’' : '‘';  // ' → '
    safeInsertText(ch);
    singleQuoteOpen = !singleQuoteOpen;
    notifyUI();
    return;
  }
  if (keyLabel === 'c') {
    // 智能双引号配对
    const ch = doubleQuoteOpen ? '”' : '“';  // " → "
    safeInsertText(ch);
    doubleQuoteOpen = !doubleQuoteOpen;
    notifyUI();
    return;
  }

  const cnChar = CN_SUB_MAP[keyLabel];
  if (cnChar) {
    safeInsertText(cnChar);
  } else {
    safeInsertText(defaultSub);
  }
}

/**
 * 副键符号显示文本（仅用于 UI 渲染，不触发状态变更）。
 * 中文模式显示全角标点；英文模式显示半角标点。
 * z/c 键根据当前引号配对状态显示即将输入的引号方向。
 */
export function getSubSymbolDisplay(keyLabel: string, defaultSub: string): string {
  if (englishMode) {
    if (keyLabel === 'm') return '/';
    if (keyLabel === 'z') return "'";
    if (keyLabel === 'c') return '"';
    return EN_SUB_MAP[keyLabel] || defaultSub;
  }
  // 中文模式
  if (keyLabel === 'z') return singleQuoteOpen ? '’' : '‘';  // ' 或 '
  if (keyLabel === 'c') return doubleQuoteOpen ? '”' : '“';  // " 或 "
  return CN_SUB_MAP[keyLabel] || defaultSub;
}

/** 直接删除一个字（绕过编码缓冲区，用于快速删除） */
export function deleteOneChar(): void {
  safeDeleteForward(1);
}

/** 安全清除光标前文本；常规光标在末尾时等价于清空当前输入框 */
export function clearAllText(): void {
  clearBuffer();
  cancelPendingClearText();
  const taskId = clearTextTaskId;
  scheduleClearTextRound(taskId, 0);
}

/** 仅清空编码缓冲区 */
export function clearBuffer(): void {
  engine.clear();
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** 英文模式回车：发送 Enter 事件，由编辑器 enterKeyType 决定行为（发送/换行/搜索等） */
export function inputEnglishReturn(): void {
  safeSendEditorEnter();
}

// ============ 中文模式 ============

/** 输入字母：只更新引擎，不插入输入框 */
export function inputLetter(letter: string): void {
  inputLetterWithExtraCandidates(letter, []);
}

export function inputLetterWithExtraCandidates(letter: string, extraCandidates: string[]): void {
  const mode = getTableMode();
  const isShapeMode = (mode === 'tiger' || mode === 'tigress');

  // 四码上屏规则二：虎单/虎词模式下，已有4码且存在候选，输入第5码时自动上屏第1候选
  if (engine.getBuffer().length === 4 && isShapeMode) {
    const prevCandidates = engine.getCandidates();
    if (prevCandidates.length > 0) {
      safeInsertText(prevCandidates[0]);
    }
    engine.clear();
    hideCandidatePanel();
  }

  engine.addLetter(letter);
  const effectiveExtraCandidates = engine.getBuffer().length === 1 ? extraCandidates : [];
  engine.setExtraCandidates(effectiveExtraCandidates);

  // 四码上屏规则一：虎单/虎词模式下，输入第4码后候选唯一，直接上屏
  if (engine.getBuffer().length === 4 && isShapeMode) {
    const curCandidates = engine.getCandidates();
    if (curCandidates.length === 1) {
      safeInsertText(curCandidates[0]);
      engine.clear();
      hideCandidatePanel();
    }
  }

  if (onToolbarLayer) {
    if (engine.getBuffer().length > 0) {
      onToolbarLayer(ToolbarLayer.CANDIDATE);
    } else {
      onToolbarLayer(ToolbarLayer.COLLAPSED);
    }
  }
  updateCandidatePanelVisibility();
  notifyUI();
}

/** 退格：缓冲区有内容→缩短编码，为空→删除已上屏字符 */
export function inputBackspace(): void {
  if (engine.getBuffer().length > 0) {
    engine.backspace();
  } else {
    safeDeleteForward(1);
  }
  if (engine.getBuffer().length === 0 && onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  updateCandidatePanelVisibility();
  notifyUI();
}

/** 空格/虎码：有候选→上屏第一候选，无候选→插入空格 */
export function inputSpaceOrCommit(): void {
  const candidates = engine.getCandidates();
  const codeLen = engine.getBuffer().length;

  if (candidates.length > 0 && codeLen > 0) {
    safeInsertText(candidates[0]);
  } else {
    safeInsertText(' ');
  }

  engine.clear();
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** 点击候选：上屏选中字词 */
export function inputSelectCandidate(ch: string): void {
  safeInsertText(ch);
  engine.clear();
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** Shift/回车：编码字母作为普通文本上屏 */
export function inputCommitRaw(): void {
  const buf = engine.getBuffer();
  if (buf.length > 0) {
    safeInsertText(buf);
  }
  engine.clear();
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** 中文逗号：有编码→先上屏再插入逗号 */
export function inputComma(): void {
  const buf = engine.getBuffer();
  if (buf.length > 0) {
    safeInsertText(buf);
  }
  engine.clear();
  hideCandidatePanel();
  safeInsertText('，');
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** 中文句号：有编码→先上屏再插入句号 */
export function inputPeriod(): void {
  const buf = engine.getBuffer();
  if (buf.length > 0) {
    safeInsertText(buf);
  }
  engine.clear();
  hideCandidatePanel();
  safeInsertText('。');
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** 清空编码缓冲区 */
export function inputClear(): void {
  engine.clear();
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** 中文模式回车：有编码→只上屏不发送 Enter；无编码→发送 Enter 事件 */
export function inputReturn(): void {
  const buf = engine.getBuffer();
  if (buf.length > 0) {
    safeInsertText(buf);
    engine.clear();
    if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
    hideCandidatePanel();
    notifyUI();
    return;
  }
  // 无编码时发送 Enter，但加异步守卫：回调中再次确认 buffer 仍然为空，
  // 防止此前调度的 getEditorAttribute 在用户快速输入后仍触发 sendKeyFunction。
  engine.clear();
  hideCandidatePanel();
  safeSendEditorEnter();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
}

/** 收起键盘并清除未上屏状态 */
export function hideKeyboard(): void {
  engine.clear();
  hideCandidatePanel();
  if (onToolbarLayer) onToolbarLayer(ToolbarLayer.COLLAPSED);
  notifyUI();
  const controller = getKeyboardController();
  if (controller) {
    try {
      controller.hide().catch(() => {
        // ignore
      });
    } catch (_e) {
      // ignore
    }
  }
}
