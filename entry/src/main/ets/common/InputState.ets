import { CandidateEngine } from './CandidateEngine';
import { getTextInputClient, getKeyboardController } from './Session';
import { getTableMode } from './CodeTable';
import { hideCandidatePanel, showCandidatePanel } from './CandidatePanelState';
import { inputMethodEngine } from '@kit.IMEKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'InputState';

/** UTF-16 代理区：增补平面字符（生僻字、emoji）占两个码元 */
const HIGH_SURROGATE_MIN = 0xD800;
const HIGH_SURROGATE_MAX = 0xDBFF;
const LOW_SURROGATE_MIN = 0xDC00;
const LOW_SURROGATE_MAX = 0xDFFF;
/** 回车与换行：ArkUI 编辑框把 \r\n 当成一个单位删除 */
const CARRIAGE_RETURN = 0x0D;
const LINE_FEED = 0x0A;
/** emoji 序列的组成字符：零宽连接符、变体选择符、键帽 */
const EMOJI_SEQUENCE_UNITS: number[] = [0x200D, 0xFE0E, 0xFE0F, 0x20E3];
/** 等待编辑框处理一次删除的时间（ms）与最大等待次数：ArkUI 编辑框在下一帧布局时才执行提交的删除 */
const EDIT_SETTLE_MS = 40;
const EDIT_SETTLE_MAX_TRIES = 3;

const engine = new CandidateEngine();
type RefreshListener = () => void;
const refreshListeners: RefreshListener[] = [];
let onLanguageModeChange: ((english: boolean) => void) | null = null;

let englishMode = false;
/** 编辑框对删除长度的计数方式：null 尚未判定；true 按码点（ArkUI 的编辑框，emoji 序列算一个）；false 按 UTF-16 码元 */
let editorDeletesByCodePoint: boolean | null = null;
/** 输入会话序号：会话切换后，之前安排的延迟核对不再执行 */
let sessionSerial = 0;

// 智能引号状态：记录上一次输入的是左引号还是右引号
let singleQuoteOpen = false;  // true = 已输入左单引号 '，下次应输入右引号 '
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

/** 编辑框操作记录：insert 是插入的文本；delete 是删除的文本，after 为 true 时是光标后的文本 */
interface EditRecord {
  kind: 'insert' | 'delete';
  text: string;
  after: boolean;
  time: number;
}

/** 连续的同类操作合并为一条记录的时间窗口（ms） */
const EDIT_MERGE_MS: number = 1000;
/** 操作历史的最大条数 */
const EDIT_HISTORY_MAX: number = 100;
/** 读取光标前后全部文本时的最大长度 */
const TEXT_QUERY_MAX: number = 100000;

/** 本次输入会话里由输入法完成的编辑框操作，供工具栏的撤销、重做使用 */
const undoRecords: EditRecord[] = [];
const redoRecords: EditRecord[] = [];

function pushRecord(record: EditRecord): void {
  undoRecords.push(record);
  if (undoRecords.length > EDIT_HISTORY_MAX) {
    undoRecords.shift();
  }
  redoRecords.length = 0;
  notifyUI();
}

/** 记录一次操作：时间窗口内的同类操作并入上一条记录 */
function recordEdit(kind: 'insert' | 'delete', text: string, after: boolean): void {
  if (text.length === 0) return;
  const now = Date.now();
  const last = undoRecords[undoRecords.length - 1];
  if (last && last.kind === kind && last.after === after && now - last.time < EDIT_MERGE_MS) {
    // 删除光标前的文本时，越晚删除的越靠左，拼在前面；其余情形按操作顺序拼接
    last.text = kind === 'delete' && !after ? text + last.text : last.text + text;
    last.time = now;
    if (redoRecords.length > 0) {
      redoRecords.length = 0;
      notifyUI();
    }
    return;
  }
  const record: EditRecord = { kind: kind, text: text, after: after, time: now };
  pushRecord(record);
}

function isHighSurrogate(unit: number): boolean {
  return unit >= HIGH_SURROGATE_MIN && unit <= HIGH_SURROGATE_MAX;
}

function isLowSurrogate(unit: number): boolean {
  return unit >= LOW_SURROGATE_MIN && unit <= LOW_SURROGATE_MAX;
}

function isSurrogate(unit: number): boolean {
  return isHighSurrogate(unit) || isLowSurrogate(unit);
}

/**
 * text 的第 index 个码元能否按长度 1 整体删除：普通 BMP 字符在按码点与按码元计数的编辑框里都是 1；
 * 代理对、emoji 序列的成分、\r\n 的一端不能。
 */
function isPlainUnit(text: string, index: number): boolean {
  const code = text.charCodeAt(index);
  if (isSurrogate(code) || EMOJI_SEQUENCE_UNITS.indexOf(code) >= 0) {
    return false;
  }
  if (code === CARRIAGE_RETURN && index + 1 < text.length && text.charCodeAt(index + 1) === LINE_FEED) {
    return false;
  }
  return !(code === LINE_FEED && index > 0 && text.charCodeAt(index - 1) === CARRIAGE_RETURN);
}

/** text 的 [from, to) 范围内是否全是普通字符 */
function isPlainRange(text: string, from: number, to: number): boolean {
  for (let i = from; i < to; i++) {
    if (!isPlainUnit(text, i)) {
      return false;
    }
  }
  return true;
}

/** text 末尾是否是一个孤立的低位代理码元（前面没有高位代理） */
function endsWithLoneLowSurrogate(text: string): boolean {
  if (text.length === 0 || !isLowSurrogate(text.charCodeAt(text.length - 1))) {
    return false;
  }
  return text.length < 2 || !isHighSurrogate(text.charCodeAt(text.length - 2));
}

/** text 从 from 起是否恰好是一个孤立的代理对：两侧没有 emoji 序列成分与其他代理对，按码点计数的编辑框一次就整体删除 */
function isIsolatedPair(text: string, from: number): boolean {
  if (from + 2 > text.length || !isHighSurrogate(text.charCodeAt(from)) || !isLowSurrogate(text.charCodeAt(from + 1))) {
    return false;
  }
  const before = from > 0 ? text.charCodeAt(from - 1) : 0;
  const after = from + 2 < text.length ? text.charCodeAt(from + 2) : 0;
  return !isSurrogate(before) && EMOJI_SEQUENCE_UNITS.indexOf(before) < 0 &&
    !isSurrogate(after) && EMOJI_SEQUENCE_UNITS.indexOf(after) < 0;
}

/** text 末尾的一个字符：增补平面字符是 2 个码元 */
function lastCodePoint(text: string): string {
  if (text.length >= 2 && isHighSurrogate(text.charCodeAt(text.length - 2)) &&
    isLowSurrogate(text.charCodeAt(text.length - 1))) {
    return text.substring(text.length - 2);
  }
  return text.substring(text.length - 1);
}

/** text 开头的一个字符：增补平面字符是 2 个码元 */
function firstCodePoint(text: string): string {
  if (text.length >= 2 && isHighSurrogate(text.charCodeAt(0)) && isLowSurrogate(text.charCodeAt(1))) {
    return text.substring(0, 2);
  }
  return text.substring(0, 1);
}

function safeInsertText(text: string): void {
  if (text.length === 0) return;
  recordEdit('insert', text, false);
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

function safeInsertTextSync(text: string): void {
  const client = getTextInputClient();
  if (!client || text.length === 0) return;
  try {
    client.insertTextSync(text);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'insertTextSync failed: %{public}s', JSON.stringify(e));
  }
}

function safeDeleteForwardSync(length: number): void {
  const client = getTextInputClient();
  if (!client || length < 1) return;
  try {
    client.deleteForwardSync(length);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'deleteForwardSync failed: %{public}s', JSON.stringify(e));
  }
}

function safeDeleteBackwardSync(length: number): void {
  const client = getTextInputClient();
  if (!client || length < 1) return;
  try {
    client.deleteBackwardSync(length);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'deleteBackwardSync failed: %{public}s', JSON.stringify(e));
  }
}

/** 同步读取光标前的文本，编辑框不可用时返回空字符串 */
function getForwardTextSync(length: number): string {
  const client = getTextInputClient();
  if (!client || length < 1) return '';
  try {
    return client.getForwardSync(length);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'getForwardSync failed: %{public}s', JSON.stringify(e));
    return '';
  }
}

/** 同步读取光标后的文本，编辑框不可用时返回空字符串 */
function getBackwardTextSync(length: number): string {
  const client = getTextInputClient();
  if (!client || length < 1) return '';
  try {
    return client.getBackwardSync(length);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'getBackwardSync failed: %{public}s', JSON.stringify(e));
    return '';
  }
}

/** 光标当前的下标（UTF-16 码元），编辑框不支持时返回 -1 */
function cursorIndex(): number {
  const client = getTextInputClient();
  if (!client) return -1;
  try {
    return client.getTextIndexAtCursorSync();
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'getTextIndexAtCursorSync failed: %{public}s', JSON.stringify(e));
    return -1;
  }
}

/** text 里以 end 为结尾（不含 end）的连续特殊码元数量 */
function specialRunBefore(text: string, end: number): number {
  let run = 0;
  while (run < end && !isPlainUnit(text, end - 1 - run)) {
    run++;
  }
  return run;
}

/** text 里从 start 开始的连续特殊码元数量 */
function specialRunAfter(text: string, start: number): number {
  let run = 0;
  while (start + run < text.length && !isPlainUnit(text, start + run)) {
    run++;
  }
  return run;
}

/** 一次删除只回退 1 个码元，说明编辑框按码元计数；否则按码点计数 */
function learnDeleteCounting(consumed: number): void {
  editorDeletesByCodePoint = consumed !== 1;
}

/** 等编辑框处理完一次光标前的删除后，回调光标相对 before 回退的码元数；读不到或超时回调 -1 */
function caretBackAfterSettle(before: number, tries: number, done: (moved: number) => void): void {
  setTimeout(() => {
    const after = cursorIndex();
    if (before >= 0 && after >= 0) {
      if (after < before) {
        done(before - after);
        return;
      }
      if (tries + 1 < EDIT_SETTLE_MAX_TRIES) {
        caretBackAfterSettle(before, tries + 1, done);
        return;
      }
    }
    done(-1);
  }, EDIT_SETTLE_MS);
}

/** expected 是删除前应当留在光标后的文本片段；删除 1 之后它的开头被删掉了几个码元，核对不出返回 -1 */
function consumedPrefixUnits(expected: string, rest: string): number {
  for (let k = 1; k <= expected.length; k++) {
    if (rest.startsWith(expected.substring(k))) {
      return k;
    }
  }
  return -1;
}

/** 等编辑框处理完一次光标后的删除后，回调 expected 开头被删掉的码元数；核对不出回调 -1 */
function consumedAfterSettle(expected: string, length: number, tries: number, done: (consumed: number) => void): void {
  setTimeout(() => {
    const consumed = consumedPrefixUnits(expected, getBackwardTextSync(length));
    if (consumed < 0 && tries + 1 < EDIT_SETTLE_MAX_TRIES) {
      consumedAfterSettle(expected, length, tries + 1, done);
      return;
    }
    done(consumed);
  }, EDIT_SETTLE_MS);
}

/**
 * 删除光标前 text 末尾 count 个码元的文本（text 是光标前的文本，count 不超过它的长度）。
 * 全是普通字符，或已判定编辑框按码元计数时，一次删除 count；已判定按码点计数且目标恰好是一个孤立的代理对时
 * 删除 1；其余情况走 deleteBeforeByCodePoint。
 */
function deleteBeforeByUnits(text: string, count: number): void {
  if (editorDeletesByCodePoint === false || isPlainRange(text, text.length - count, text.length)) {
    safeDeleteForwardSync(count);
    return;
  }
  if (editorDeletesByCodePoint === true && isIsolatedPair(text, text.length - count)) {
    safeDeleteForwardSync(1);
    return;
  }
  deleteBeforeByCodePoint(text, text.length, count);
}

/**
 * 按码点计数的编辑框（或尚未判定计数方式时）从 text 的 end 处向前删除 remaining 个码元，其中含有特殊码元。
 * 普通字符在两种计数方式下都是 1，按连续段一次删除；代理对、emoji 序列的成分、\r\n 每次只删除 1，
 * 编辑框会把所在的整个字符或序列删掉。编辑框到下一帧才执行提交的删除，所以每一步都先等它处理完，
 * 再按光标回退的码元数核对实际删掉了多少。
 */
function deleteBeforeByCodePoint(text: string, end: number, remaining: number): void {
  const client = getTextInputClient();
  const serial = sessionSerial;
  setTimeout(() => {
    if (serial !== sessionSerial || client !== getTextInputClient()) {
      return;
    }
    let plain = 0;
    while (plain < remaining && isPlainUnit(text, end - 1 - plain)) {
      plain++;
    }
    const before = cursorIndex();
    if (plain > 0) {
      safeDeleteForwardSync(plain);
      end -= plain;
      remaining -= plain;
    }
    if (remaining <= 0) {
      return;
    }
    safeDeleteForwardSync(1);
    caretBackAfterSettle(before, 0, (moved: number) => {
      if (serial !== sessionSerial || client !== getTextInputClient()) {
        return;
      }
      let consumed = -1;
      if (moved > plain) {
        consumed = moved - plain;
        learnDeleteCounting(consumed);
      } else if (endsWithLoneLowSurrogate(getForwardTextSync(2))) {
        // 读不到光标：光标前残留低位代理，说明只删掉了一个码元
        safeDeleteForwardSync(1);
        editorDeletesByCodePoint = false;
        consumed = 2;
      } else {
        consumed = specialRunBefore(text, end);
      }
      const left = remaining - consumed;
      if (left <= 0) {
        return;
      }
      const leftEnd = end - consumed;
      if (isPlainRange(text, leftEnd - left, leftEnd)) {
        safeDeleteForwardSync(left);
      } else {
        deleteBeforeByCodePoint(text, leftEnd, left);
      }
    });
  }, EDIT_SETTLE_MS);
}

/** 删除光标后 text 开头 count 个码元的文本，计数方式的处理同 deleteBeforeByUnits */
function deleteAfterByUnits(text: string, count: number): void {
  if (editorDeletesByCodePoint === false || isPlainRange(text, 0, count)) {
    safeDeleteBackwardSync(count);
    return;
  }
  if (editorDeletesByCodePoint === true && isIsolatedPair(text, 0)) {
    safeDeleteBackwardSync(1);
    return;
  }
  deleteAfterByCodePoint(text, 0, count);
}

/**
 * 按码点计数的编辑框（或尚未判定计数方式时）从 text 的 start 处向后删除 remaining 个码元，其中含有特殊码元。
 * 光标后的文本变短时光标不动，所以等编辑框处理完后按光标后还留着哪些字符核对。
 */
function deleteAfterByCodePoint(text: string, start: number, remaining: number): void {
  const client = getTextInputClient();
  const serial = sessionSerial;
  setTimeout(() => {
    if (serial !== sessionSerial || client !== getTextInputClient()) {
      return;
    }
    let plain = 0;
    while (plain < remaining && isPlainUnit(text, start + plain)) {
      plain++;
    }
    const expected = text.substring(start + plain, start + remaining);
    if (plain > 0) {
      safeDeleteBackwardSync(plain);
      start += plain;
      remaining -= plain;
    }
    if (remaining <= 0) {
      return;
    }
    safeDeleteBackwardSync(1);
    consumedAfterSettle(expected, remaining, 0, (consumed: number) => {
      if (serial !== sessionSerial || client !== getTextInputClient()) {
        return;
      }
      const used = consumed > 0 ? consumed : specialRunAfter(text, start);
      if (consumed > 0) {
        learnDeleteCounting(consumed);
      }
      const left = remaining - used;
      if (left <= 0) {
        return;
      }
      const leftStart = start + used;
      if (isPlainRange(text, leftStart, leftStart + left)) {
        safeDeleteBackwardSync(left);
      } else {
        deleteAfterByCodePoint(text, leftStart, left);
      }
    });
  }, EDIT_SETTLE_MS);
}

/** 删除光标前的一个字符（增补平面字符整体删除），记入操作历史 */
function safeDeleteOneBeforeCursor(): void {
  const deleted = lastCodePoint(getForwardTextSync(2));
  recordEdit('delete', deleted, false);
  deleteBeforeByUnits(deleted, deleted.length);
}

/** 删除光标后的一个字符（增补平面字符整体删除），记入操作历史 */
function safeDeleteOneAfterCursor(): void {
  const deleted = firstCodePoint(getBackwardTextSync(2));
  recordEdit('delete', deleted, true);
  deleteAfterByUnits(deleted, deleted.length);
}

function safeSendKeyFunction(action: number): void {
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

/** 订阅输入状态变化（候选、编码、中英文、引号配对），返回取消订阅函数 */
export function subscribeRefresh(cb: RefreshListener): () => void {
  refreshListeners.push(cb);
  return () => {
    const idx = refreshListeners.indexOf(cb);
    if (idx >= 0) {
      refreshListeners.splice(idx, 1);
    }
  };
}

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

function notifyUI(): void {
  const snapshot = refreshListeners.slice();
  for (const cb of snapshot) {
    try {
      cb();
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'Refresh listener threw: %{public}s', JSON.stringify(e));
    }
  }
}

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
  notifyLanguageModeChange(changed);
  notifyUI();
}

export function switchToChineseMode(): void {
  const changed = englishMode;
  englishMode = false;
  engine.clear();
  hideCandidatePanel();
  notifyLanguageModeChange(changed);
  notifyUI();
}

export function inputEnglishLetter(letter: string): void {
  safeInsertText(letter);
}

export function inputEnglishBackspace(): void {
  safeDeleteOneBeforeCursor();
}

export function inputForwardDelete(): void {
  safeDeleteOneAfterCursor();
}

/** 横滑选择删除的长度上限（防误触造成大段删除） */
const SELECTION_DELETE_MAX_STEPS = 200;

/** 空格键横滑移动光标：count 为正向右、负向左，每步一个字符 */
export function moveCursorBySteps(count: number): void {
  const client = getTextInputClient();
  if (!client || count === 0) return;
  const direction = count > 0 ? inputMethodEngine.Direction.CURSOR_RIGHT : inputMethodEngine.Direction.CURSOR_LEFT;
  const steps = Math.min(Math.abs(count), SELECTION_DELETE_MAX_STEPS);
  try {
    for (let i = 0; i < steps; i++) {
      client.moveCursorSync(direction);
    }
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'moveCursor failed: %{public}s', JSON.stringify(e));
  }
}

/** 退格键横滑选择：count 为正向右、负向左扩展选区，每步一个字符 */
export function selectBySteps(count: number): void {
  const client = getTextInputClient();
  if (!client || count === 0) return;
  const direction = count > 0 ? inputMethodEngine.Direction.CURSOR_RIGHT : inputMethodEngine.Direction.CURSOR_LEFT;
  const movement: inputMethodEngine.Movement = { direction: direction };
  const steps = Math.min(Math.abs(count), SELECTION_DELETE_MAX_STEPS);
  try {
    for (let i = 0; i < steps; i++) {
      client.selectByMovementSync(movement);
    }
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'selectByMovement failed: %{public}s', JSON.stringify(e));
  }
}

/**
 * 退格键横滑松开：横滑已经让编辑框把选区向右（total 为正）或向左扩展了 |total| 个字符，
 * 按同样的长度删除；有选区的编辑框只删除选区本身。组合输入中向左滑动则清除编码。
 * 公开 IME Kit 没有读取选区的接口，删除选区的操作不记入撤销历史。
 */
export function deleteSelection(total: number): void {
  if (total === 0) return;
  if (engine.getBuffer().length > 0 && total < 0) {
    inputClear();
    return;
  }
  const length = Math.min(Math.abs(total), SELECTION_DELETE_MAX_STEPS);
  if (total > 0) {
    safeDeleteBackwardSync(length);
  } else {
    safeDeleteForwardSync(length);
  }
}

// ============ 撤销、重做与文本编辑 ============

/** 开始一次新的输入会话：清空操作历史 */
export function resetEditHistory(): void {
  undoRecords.length = 0;
  redoRecords.length = 0;
}

/** 开始或结束一次输入会话：丢弃未上屏的编码、候选与引号配对状态，作废等待中的删除核对 */
export function resetInputSession(): void {
  sessionSerial++;
  editorDeletesByCodePoint = null;
  engine.clear();
  singleQuoteOpen = false;
  doubleQuoteOpen = false;
  hideCandidatePanel();
  notifyUI();
}

export function canUndo(): boolean { return undoRecords.length > 0; }
export function canRedo(): boolean { return redoRecords.length > 0; }

/** 撤销上一次操作：撤销插入之前确认光标前仍是这次插入的文本，否则放弃这条记录 */
export function undoLastEdit(): void {
  const record = undoRecords.pop();
  if (!record) return;
  if (record.kind === 'insert') {
    if (getForwardTextSync(record.text.length) === record.text) {
      deleteBeforeByUnits(record.text, record.text.length);
    }
  } else {
    safeInsertTextSync(record.text);
  }
  redoRecords.push(record);
  notifyUI();
}

/** 重做上一次撤销的操作：重做删除之前确认对应位置的文本仍然一致 */
export function redoLastEdit(): void {
  const record = redoRecords.pop();
  if (!record) return;
  if (record.kind === 'insert') {
    safeInsertTextSync(record.text);
  } else if (record.after) {
    if (getBackwardTextSync(record.text.length) === record.text) {
      deleteAfterByUnits(record.text, record.text.length);
    }
  } else if (getForwardTextSync(record.text.length) === record.text) {
    deleteBeforeByUnits(record.text, record.text.length);
  }
  undoRecords.push(record);
  notifyUI();
}

/** 文本编辑：光标向 direction 方向移动一步 */
export function moveCursorDirection(direction: number): void {
  const client = getTextInputClient();
  if (!client) return;
  try {
    client.moveCursorSync(direction);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'moveCursorSync failed: %{public}s', JSON.stringify(e));
  }
}

/** 文本编辑：选区向 direction 方向扩展一步 */
export function selectByDirection(direction: number): void {
  const client = getTextInputClient();
  if (!client) return;
  const movement: inputMethodEngine.Movement = { direction: direction };
  try {
    client.selectByMovementSync(movement);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'selectByMovementSync failed: %{public}s', JSON.stringify(e));
  }
}

/** 文本编辑：全选，范围从 0 到光标前后文本的总长度 */
export function selectAllText(): void {
  const client = getTextInputClient();
  if (!client) return;
  try {
    const before = client.getForwardSync(TEXT_QUERY_MAX);
    const after = client.getBackwardSync(TEXT_QUERY_MAX);
    const range: inputMethodEngine.Range = { start: 0, end: before.length + after.length };
    client.selectByRangeSync(range);
  } catch (e) {
    hilog.warn(DOMAIN, TAG, 'selectByRangeSync failed: %{public}s', JSON.stringify(e));
  }
}

/** 文本编辑：删除光标前的一个字符 */
export function deleteBeforeCursor(): void {
  safeDeleteOneBeforeCursor();
}

/** 编辑框的输入类型（inputPattern），取不到时返回 -1 */
export function getEditorInputPattern(): Promise<number> {
  const client = getTextInputClient();
  if (!client) return Promise.resolve(-1);
  try {
    return client.getEditorAttribute().then((attr: inputMethodEngine.EditorAttribute) => {
      return attr.inputPattern;
    }).catch(() => {
      return -1;
    });
  } catch (_e) {
    return Promise.resolve(-1);
  }
}

/** 主键盘弹出项上屏：组合中的数字与 ; ' 选候选，其余先上屏原码再插入 */
export function inputPopupText(text: string): void {
  if (text.length === 0) return;
  if (engine.getBuffer().length > 0) {
    const idx = selectionIndexFor(text);
    const candidates = engine.getCandidates();
    if (idx >= 0 && idx < candidates.length) {
      inputSelectCandidate(candidates[idx]);
      return;
    }
    inputCommitRaw();
  }
  safeInsertText(text);
}

/** 选择器按键上屏：先上屏原码，再插入文本 */
export function inputPickerText(text: string): void {
  if (text.length === 0) return;
  inputCommitRaw();
  safeInsertText(text);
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
    const ch = singleQuoteOpen ? '’' : '‘';
    safeInsertText(ch);
    singleQuoteOpen = !singleQuoteOpen;
    notifyUI();
    return;
  }
  if (keyLabel === 'c') {
    // 智能双引号配对
    const ch = doubleQuoteOpen ? '”' : '“';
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
  if (keyLabel === 'z') return singleQuoteOpen ? '’' : '‘';
  if (keyLabel === 'c') return doubleQuoteOpen ? '”' : '“';
  return CN_SUB_MAP[keyLabel] || defaultSub;
}

/**
 * 清空编辑框：读出光标前后的全部文本，各按 UTF-16 长度删除一次。
 * 按码点计数的编辑框删除到文本开头、末尾为止，不会越过边界。
 * 撤销时按后进先出的顺序把光标后的文本、光标前的文本依次插回，所以光标后的删除记录先入历史。
 */
export function clearAllText(): void {
  clearBuffer();
  const before = getForwardTextSync(TEXT_QUERY_MAX);
  const after = getBackwardTextSync(TEXT_QUERY_MAX);
  recordEdit('delete', after, true);
  recordEdit('delete', before, false);
  safeDeleteForwardSync(before.length);
  safeDeleteBackwardSync(after.length);
}

/** 仅清空编码缓冲区 */
export function clearBuffer(): void {
  engine.clear();
  hideCandidatePanel();
  notifyUI();
}

/** 英文模式回车：发送 Enter 事件，由编辑器 enterKeyType 决定行为（发送/换行/搜索等） */
export function inputEnglishReturn(): void {
  safeSendEditorEnter();
}

// ============ 中文模式 ============

/** 弹出网格项作为候选选择键时的候选下标：1-9 选对应候选，; 选第 2 候选，' 选第 3 候选 */
function selectionIndexFor(text: string): number {
  if (text.length !== 1) {
    return -1;
  }
  const code = text.charCodeAt(0);
  if (code >= 49 && code <= 57) {
    return code - 49;
  }
  if (text === ';') {
    return 1;
  }
  if (text === '\'') {
    return 2;
  }
  return -1;
}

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

  updateCandidatePanelVisibility();
  notifyUI();
}

/** 退格：缓冲区有内容→缩短编码，为空→删除已上屏的一个字符（增补平面字符整体删除） */
export function inputBackspace(): void {
  if (engine.getBuffer().length > 0) {
    engine.backspace();
  } else {
    safeDeleteOneBeforeCursor();
  }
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
  notifyUI();
}

/** 点击候选：上屏选中字词 */
export function inputSelectCandidate(ch: string): void {
  safeInsertText(ch);
  engine.clear();
  hideCandidatePanel();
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
  notifyUI();
}

/** 清空编码缓冲区 */
export function inputClear(): void {
  engine.clear();
  hideCandidatePanel();
  notifyUI();
}

/** 中文模式回车：有编码→只上屏不发送 Enter；无编码→发送 Enter 事件 */
export function inputReturn(): void {
  const buf = engine.getBuffer();
  if (buf.length > 0) {
    safeInsertText(buf);
    engine.clear();
    hideCandidatePanel();
    notifyUI();
    return;
  }
  // 无编码时发送 Enter，但加异步守卫：回调中再次确认 buffer 仍然为空，
  // 防止此前调度的 getEditorAttribute 在用户快速输入后仍触发 sendKeyFunction。
  engine.clear();
  hideCandidatePanel();
  safeSendEditorEnter();
  notifyUI();
}

/** 收起键盘并清除未上屏状态 */
export function hideKeyboard(): void {
  engine.clear();
  hideCandidatePanel();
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
