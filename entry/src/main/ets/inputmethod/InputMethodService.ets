import { InputMethodExtensionAbility, InputMethodSubtype, inputMethod } from '@kit.IMEKit';
import { inputMethodEngine } from '@kit.IMEKit';
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { display, window } from '@kit.ArkUI';
import { inputDevice } from '@kit.InputKit';
import { initTables } from '../common/TableLoader';
import { initIndex } from '../common/CodeTable';
import {
  inputLetter, inputBackspace, inputSpaceOrCommit, inputReturn,
  inputClear, inputSelectCandidate, inputCommitRaw, getCandidates,
  inputEnglishLetter, inputEnglishBackspace, inputEnglishSpace, inputEnglishReturn,
  inputForwardDelete,
  inputDirectText,
  inputLetterWithExtraCandidates,
  isEnglishMode, isComposing, setOnLanguageModeChange,
  switchToChineseMode, switchToEnglishMode, resetEditHistory, resetInputSession
} from '../common/InputState';
import {
  detectPhysicalKeyboard, onPhysicalKeyboardChange
} from '../common/PhysicalKeyboardState';
import { setKeyboardController, setTextInputClient, getKeyboardController } from '../common/Session';
import {
  CandidatePanelSnapshot, hideCandidatePanel, setOnCandidatePanelStateChange, updateCandidateCursor
} from '../common/CandidatePanelState';
import { getPhysicalKeyboardExtraCandidates } from '../common/Symbols';
import { triggerHaptic } from '../common/HapticSettings';
import { initClipboardHistory } from '../common/ClipboardHistory';
import { startClipboardManager, stopClipboardManager } from '../common/ClipboardManager';
import { clampPanelScale } from '../common/LayoutMetrics';
import { getLayoutOptions, loadLayoutOptions } from '../common/LayoutSettings';

const DOMAIN = 0x0001;
const TAG = 'InputMethodService';
const BUNDLE_NAME = 'com.example.aowkec';
const SUBTYPE_CHINESE = 'huma_keyboard_cn';
const SUBTYPE_ENGLISH = 'huma_keyboard_en';
const SUBTYPE_CHINESE_LABEL = '虎码';
const SUBTYPE_ENGLISH_LABEL = '英文';
const LANGUAGE_CHINESE = 'zh';
const LANGUAGE_ENGLISH = 'en';
const LOCALE_CHINESE = 'zh-CN';
const LOCALE_ENGLISH = 'en-US';
const MODE_LOWER: 'lower' = 'lower';
const FALLBACK_PHYSICAL_REPEAT_DELAY_MS = 500;
const FALLBACK_PHYSICAL_REPEAT_INTERVAL_MS = 50;

interface KeyInputEvent {
  keyCode: number;
}

class EmptySubtypeExtra {
}

class HumaInputMethodSubtype implements InputMethodSubtype {
  label: string;
  name: string;
  id: string;
  mode: 'upper' | 'lower';
  locale: string;
  language: string;
  icon: string;
  iconId: number;
  extra: object;

  constructor(id: string, label: string, locale: string, language: string) {
    this.label = label;
    this.name = BUNDLE_NAME;
    this.id = id;
    this.mode = MODE_LOWER;
    this.locale = locale;
    this.language = language;
    this.icon = '';
    this.iconId = 0;
    this.extra = new EmptySubtypeExtra();
  }
}

class PanelWindowRect implements window.Rect {
  left: number;
  top: number;
  width: number;
  height: number;

  constructor(left: number, top: number, width: number, height: number) {
    this.left = left;
    this.top = top;
    this.width = width;
    this.height = height;
  }
}

class FloatingCandidatePanelRect implements inputMethodEngine.PanelRect {
  landscapeRect: window.Rect;
  portraitRect: window.Rect;

  constructor(rect: window.Rect) {
    this.landscapeRect = rect;
    this.portraitRect = rect;
  }
}

// 上一次 keyDown 的 keyCode，用于去重
let gLastKeyDownCode: number = -1;

// ============ HarmonyOS 官方 KeyCode 常量 (oh_key_code.h) ============
// 来源: developer.huawei.com / gitee.com/openharmony/docs oh_key_code_8h.md
// ArkTS 限制: 不支持对象字面量计算属性名，使用独立 const + 函数映射

// 数字主键盘
const KC_DIGIT_0 = 2000; const KC_DIGIT_1 = 2001; const KC_DIGIT_2 = 2002;
const KC_DIGIT_3 = 2003; const KC_DIGIT_4 = 2004; const KC_DIGIT_5 = 2005;
const KC_DIGIT_6 = 2006; const KC_DIGIT_7 = 2007; const KC_DIGIT_8 = 2008;
const KC_DIGIT_9 = 2009;
// 字母范围
const KC_A = 2017; const KC_Z = 2042;
// 标点符号
const KC_COMMA = 2043; const KC_PERIOD = 2044;
const KC_GRAVE = 2056; const KC_MINUS = 2057; const KC_EQUALS = 2058;
const KC_LEFT_BRACKET = 2059; const KC_RIGHT_BRACKET = 2060;
const KC_BACKSLASH = 2061; const KC_SEMICOLON = 2062; const KC_APOSTROPHE = 2063;
const KC_SLASH = 2064; const KC_AT = 2065; const KC_PLUS = 2066;
// 功能键
const KC_SHIFT_LEFT = 2047; const KC_SHIFT_RIGHT = 2048;
const KC_TAB = 2049;
const KC_SPACE = 2050;
const KC_ENTER = 2054;
const KC_DEL = 2055;         // Backspace 退格键
const KC_ESCAPE = 2070;
const KC_FORWARD_DEL = 2071; // Delete 删除键
// 修饰键
const KC_CTRL_LEFT = 2072; const KC_CTRL_RIGHT = 2073;
const KC_ALT_LEFT = 2045; const KC_ALT_RIGHT = 2046;
const KC_META_LEFT = 2076; const KC_META_RIGHT = 2077;
const KC_CAPS_LOCK = 2074;
// 小键盘
const KC_NUMPAD_0 = 2103; const KC_NUMPAD_1 = 2104; const KC_NUMPAD_2 = 2105;
const KC_NUMPAD_3 = 2106; const KC_NUMPAD_4 = 2107; const KC_NUMPAD_5 = 2108;
const KC_NUMPAD_6 = 2109; const KC_NUMPAD_7 = 2110; const KC_NUMPAD_8 = 2111;
const KC_NUMPAD_9 = 2112;
const KC_NUMPAD_DIVIDE = 2113; const KC_NUMPAD_MULTIPLY = 2114;
const KC_NUMPAD_SUBTRACT = 2115; const KC_NUMPAD_ADD = 2116;
const KC_NUMPAD_DOT = 2117; const KC_NUMPAD_ENTER = 2119;
// 导航键
const KC_PAGE_UP = 2068; const KC_PAGE_DOWN = 2069;
const KC_HOME = 2081; const KC_END = 2082; const KC_INSERT = 2083;
const KC_DPAD_UP = 2012; const KC_DPAD_DOWN = 2013;
const KC_DPAD_LEFT = 2014; const KC_DPAD_RIGHT = 2015;
// F1-F12
const KC_F1 = 2090; const KC_F12 = 2101;

/** 物理键盘标点直通：根据 Shift/CapsLock/中英文模式返回对应字符 */
function getKeyCharWithModifiers(code: number, shift: boolean, caps: boolean, chineseMode: boolean): string {
  // === 数字键 ===
  if (code === KC_DIGIT_0) { return shift ? (chineseMode ? '）' : ')') : '0'; }
  if (code === KC_DIGIT_1) { return shift ? (chineseMode ? '！' : '!') : '1'; }
  if (code === KC_DIGIT_2) { return shift ? (chineseMode ? '＠' : '@') : '2'; }
  if (code === KC_DIGIT_3) { return shift ? (chineseMode ? '＃' : '#') : '3'; }
  if (code === KC_DIGIT_4) { return shift ? (chineseMode ? '￥' : '$') : '4'; }
  if (code === KC_DIGIT_5) { return shift ? (chineseMode ? '％' : '%') : '5'; }
  if (code === KC_DIGIT_6) { return shift ? (chineseMode ? '……' : '^') : '6'; }
  if (code === KC_DIGIT_7) { return shift ? (chineseMode ? '＆' : '&') : '7'; }
  if (code === KC_DIGIT_8) { return shift ? (chineseMode ? '＊' : '*') : '8'; }
  if (code === KC_DIGIT_9) { return shift ? (chineseMode ? '（' : '(') : '9'; }

  // === 标点符号 ===
  if (code === KC_COMMA) {
    if (chineseMode) { return shift ? '《' : '，'; }
    return shift ? '<' : ',';
  }
  if (code === KC_PERIOD) {
    if (chineseMode) { return shift ? '》' : '。'; }
    return shift ? '>' : '.';
  }
  if (code === KC_GRAVE) {
    if (chineseMode) { return shift ? '～' : '｀'; }
    return shift ? '~' : '`';
  }
  if (code === KC_MINUS) {
    if (chineseMode) { return shift ? '——' : '－'; }
    return shift ? '_' : '-';
  }
  if (code === KC_EQUALS) {
    if (chineseMode) { return shift ? '＋' : '＝'; }
    return shift ? '+' : '=';
  }
  if (code === KC_LEFT_BRACKET) {
    if (chineseMode) { return shift ? '『' : '「'; }
    return shift ? '{' : '[';
  }
  if (code === KC_RIGHT_BRACKET) {
    if (chineseMode) { return shift ? '』' : '」'; }
    return shift ? '}' : ']';
  }
  if (code === KC_BACKSLASH) {
    if (chineseMode) { return shift ? '｜' : '、'; }
    return shift ? '|' : '\\';
  }
  if (code === KC_SEMICOLON) {
    if (chineseMode) { return shift ? '：' : '；'; }
    return shift ? ':' : ';';
  }
  if (code === KC_APOSTROPHE) {
    if (chineseMode) { return shift ? '“' : '‘'; }
    return shift ? '"' : '\'';
  }
  if (code === KC_SLASH) {
    if (chineseMode) { return shift ? '？' : '、'; }
    return shift ? '?' : '/';
  }
  if (code === KC_AT) { return chineseMode ? '＠' : '@'; }
  if (code === KC_PLUS) { return chineseMode ? '＋' : '+'; }

  // === 小键盘 ===
  if (code === KC_NUMPAD_0) { return '0'; }
  if (code === KC_NUMPAD_1) { return '1'; }
  if (code === KC_NUMPAD_2) { return '2'; }
  if (code === KC_NUMPAD_3) { return '3'; }
  if (code === KC_NUMPAD_4) { return '4'; }
  if (code === KC_NUMPAD_5) { return '5'; }
  if (code === KC_NUMPAD_6) { return '6'; }
  if (code === KC_NUMPAD_7) { return '7'; }
  if (code === KC_NUMPAD_8) { return '8'; }
  if (code === KC_NUMPAD_9) { return '9'; }
  if (code === KC_NUMPAD_DIVIDE) { return '/'; }
  if (code === KC_NUMPAD_MULTIPLY) { return '*'; }
  if (code === KC_NUMPAD_SUBTRACT) { return '-'; }
  if (code === KC_NUMPAD_ADD) { return '+'; }
  if (code === KC_NUMPAD_DOT) { return '.'; }
  return '';
}

/** 物理键盘候选点击的按键触感 */
export function triggerKeyHaptic(): void {
  triggerHaptic('press');
}

export default class InputMethodService extends InputMethodExtensionAbility {
  private softPanel: inputMethodEngine.Panel | null = null;
  private kbDelegate: inputMethodEngine.KeyboardDelegate | null = null;
  private displayChangeCallback: (() => void) | null = null;
  private physicalKeyboardUnsubscribe: (() => void) | null = null;
  private physicalKeyboardActive: boolean = false;
  private shiftPressed: boolean = false;
  private shiftTogglePending: boolean = false;
  private ctrlPressed: boolean = false;
  private altPressed: boolean = false;
  private metaPressed: boolean = false;
  private capsLockActive: boolean = false;
  private physicalRepeatKeyCode: number = -1;
  private physicalRepeatDelayTimer: number = -1;
  private physicalRepeatTimer: number = -1;
  private physicalRepeatDelayMs: number = FALLBACK_PHYSICAL_REPEAT_DELAY_MS;
  private physicalRepeatIntervalMs: number = FALLBACK_PHYSICAL_REPEAT_INTERVAL_MS;
  private lastKeyRepeatable: boolean = false;
  private lastCandidatePanelState: CandidatePanelSnapshot = { x: 0, y: 0, cursorHeight: 0, visible: false };
  private handlingSystemSubtype: boolean = false;

  onCreate(want: Want): void {
    hilog.info(DOMAIN, TAG, 'InputMethodService onCreate');
    loadLayoutOptions(this.context);
    initClipboardHistory(this.context).then(() => {
      startClipboardManager(this.context);
    }).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, 'Clipboard history init failed: %{public}s', err.message);
      startClipboardManager(this.context);
    });
    initTables(this.context).then(() => {
      initIndex();
    });
    // Panel 内部会异步检测物理键盘并决定模式，无需在外部同步等待
    this.initPanels();
    this.initDisplayListener();
    this.initInputStartListener();
    this.initInputStopListener();
    this.initSubtypeListener();
    this.initKeyboardDelegate();
    this.initPhysicalKeyboardListener();
    this.refreshKeyboardRepeatSettings();
    setOnLanguageModeChange((english: boolean) => {
      if (!this.handlingSystemSubtype && this.physicalKeyboardActive) {
        this.switchSystemSubtype(english);
      }
    });
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'InputMethodService onDestroy');
    stopClipboardManager();
    if (this.physicalKeyboardUnsubscribe) {
      this.physicalKeyboardUnsubscribe();
      this.physicalKeyboardUnsubscribe = null;
    }
    this.stopPhysicalKeyRepeat();
    if (this.displayChangeCallback) {
      try {
        display.off('change', this.displayChangeCallback);
      } catch (e) {
        // ignore
      }
      this.displayChangeCallback = null;
    }
    if (this.kbDelegate) {
      try {
        this.kbDelegate.off('keyDown');
        this.kbDelegate.off('keyUp');
      } catch (e) {
        // ignore
      }
    }
    setKeyboardController(null);
    setTextInputClient(null);
    setOnLanguageModeChange(null);
    hideCandidatePanel();
    this.softPanel = null;
  }

  /** 根据当前屏幕方向重新计算面板尺寸并 resize */
  private resizePanelToCurrentDisplay(): Promise<void> {
    const panel = this.softPanel;
    if (!panel) {
      return Promise.resolve();
    }
    try {
      const dis = display.getDefaultDisplaySync();
      const dWidth = dis.width;
      const dHeight = dis.height;
      const isLandscape = dWidth > dHeight;
      // 横屏: 屏幕高度较小，使用较高比例保持键盘可用；竖屏: 沿用原有逻辑
      const rate = isLandscape ? 0.48 : ((dWidth < 800) ? 0.47 : 0.35);
      // D：面板总高用户倍率（设置页"键盘高度"滑杆，0.8~1.25）
      const panelScale = clampPanelScale(getLayoutOptions().panelScale);
      const keyHeight = Math.floor(dHeight * rate * panelScale);

      return panel.resize(dWidth, keyHeight).then(() => {
        hilog.info(DOMAIN, TAG,
          'Panel resized: %{public}d x %{public}d landscape=%{public}s rate=%{public}f scale=%{public}f',
          dWidth, keyHeight, isLandscape.toString(), rate, panelScale);
      }).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'Failed to resize panel: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to resize panel: %{public}s', JSON.stringify(err));
      return Promise.resolve();
    }
  }

  /** 监听屏幕方向/分辨率变化，动态调整面板尺寸 */
  private initDisplayListener(): void {
    this.displayChangeCallback = () => {
      this.resizePanelToCurrentDisplay();
    };
    try {
      display.on('change', this.displayChangeCallback);
      hilog.info(DOMAIN, TAG, 'Display change listener registered');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to register display change listener: %{public}s', JSON.stringify(err));
    }
  }

  /** 创建软键盘面板。物理键盘模式下同一面板切换为光标旁候选浮窗。 */
  private initPanels(): void {
    detectPhysicalKeyboard().then((hasPhysicalKb: boolean) => {
      this.physicalKeyboardActive = hasPhysicalKb;

      try {
        const ability = inputMethodEngine.getInputMethodAbility();
        this.createSoftKeyboardPanel(ability);
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'Failed to init panels: %{public}s', JSON.stringify(err));
      }
    });
  }

  private createSoftKeyboardPanel(ability: inputMethodEngine.InputMethodAbility): void {
    const panelInfo: inputMethodEngine.PanelInfo = {
      type: inputMethodEngine.PanelType.SOFT_KEYBOARD,
      flag: inputMethodEngine.PanelFlag.FLG_FIXED
    };
    ability.createPanel(this.context, panelInfo).then((panel: inputMethodEngine.Panel) => {
      this.softPanel = panel;
      if (this.physicalKeyboardActive) {
        this.safePanelChangeFlag(panel, inputMethodEngine.PanelFlag.FLG_FLOATING);
        this.safePanelResize(panel, 320, 48, () => {
          this.safePanelSetUiContent(panel, 'pages/PhysicalKeyboardStatusBar', () => {
            this.safePanelHide(panel);
            this.bindCandidatePanelState();
          });
        });
        hilog.info(DOMAIN, TAG, 'Soft keyboard panel created as floating candidate panel');
        return;
      }
      this.resizePanelToCurrentDisplay().then(() => {
        this.safePanelSetUiContent(panel, 'pages/KeyboardPage');
      });
      hilog.info(DOMAIN, TAG, 'Soft keyboard panel created');
    }).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, 'Failed to create soft panel: %{public}s', JSON.stringify(err));
    });
  }

  private safePanelResize(panel: inputMethodEngine.Panel, width: number, height: number,
    onSuccess?: () => void): void {
    try {
      panel.resize(width, height).then(() => {
        if (onSuccess) {
          onSuccess();
        }
      }).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'Failed to resize panel: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to resize panel: %{public}s', JSON.stringify(err));
    }
  }

  private safePanelSetUiContent(panel: inputMethodEngine.Panel, path: string, onSuccess?: () => void): void {
    try {
      panel.setUiContent(path).then(() => {
        if (onSuccess) {
          onSuccess();
        }
      }).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'Failed to set panel content: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to set panel content: %{public}s', JSON.stringify(err));
    }
  }

  private safePanelShow(panel: inputMethodEngine.Panel): void {
    try {
      panel.show().catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'Failed to show panel: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to show panel: %{public}s', JSON.stringify(err));
    }
  }

  private safePanelHide(panel: inputMethodEngine.Panel): void {
    try {
      panel.hide().catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'Failed to hide panel: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to hide panel: %{public}s', JSON.stringify(err));
    }
  }

  private safePanelChangeFlag(panel: inputMethodEngine.Panel, flag: inputMethodEngine.PanelFlag): void {
    try {
      panel.changeFlag(flag);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to change panel flag: %{public}s', JSON.stringify(err));
    }
  }

  private safePanelAdjustRect(panel: inputMethodEngine.Panel, flag: inputMethodEngine.PanelFlag,
    rect: inputMethodEngine.PanelRect): void {
    try {
      panel.adjustPanelRect(flag, rect);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to adjust panel rect: %{public}s', JSON.stringify(err));
    }
  }

  private safeKeyboardControllerHide(controller: inputMethodEngine.KeyboardController): void {
    try {
      controller.hide().catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'Failed to hide keyboard: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to hide keyboard: %{public}s', JSON.stringify(err));
    }
  }

  private switchSystemSubtype(english: boolean): void {
    const subtype = english
      ? new HumaInputMethodSubtype(SUBTYPE_ENGLISH, SUBTYPE_ENGLISH_LABEL, LOCALE_ENGLISH, LANGUAGE_ENGLISH)
      : new HumaInputMethodSubtype(SUBTYPE_CHINESE, SUBTYPE_CHINESE_LABEL, LOCALE_CHINESE, LANGUAGE_CHINESE);
    try {
      inputMethod.switchCurrentInputMethodSubtype(subtype).then((result: boolean) => {
        if (!result) {
          hilog.warn(DOMAIN, TAG, 'System subtype switch returned false');
        }
      }).catch((err: Error) => {
        hilog.warn(DOMAIN, TAG, 'Failed to switch system subtype: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to switch system subtype: %{public}s', JSON.stringify(err));
    }
  }

  private toggleLanguageMode(): void {
    if (isEnglishMode()) {
      switchToChineseMode();
    } else {
      switchToEnglishMode();
    }
  }

  private dispatchBackspaceKey(code: number): void {
    if (code === KC_FORWARD_DEL) {
      inputForwardDelete();
      return;
    }
    if (isEnglishMode()) {
      inputEnglishBackspace();
      return;
    }
    inputBackspace();
  }

  private dispatchKeyboardInput(code: number): boolean {
    if (this.physicalKeyboardActive) {
      return this.routePhysicalKey(code);
    }
    return this.routeAuxiliaryPhysicalKey(code);
  }

  private refreshKeyboardRepeatSettings(): void {
    this.physicalRepeatDelayMs = FALLBACK_PHYSICAL_REPEAT_DELAY_MS;
    this.physicalRepeatIntervalMs = FALLBACK_PHYSICAL_REPEAT_INTERVAL_MS;
  }

  private startPhysicalKeyRepeat(code: number): void {
    this.stopPhysicalKeyRepeat();
    this.physicalRepeatKeyCode = code;
    this.physicalRepeatDelayTimer = setTimeout(() => {
      if (this.physicalRepeatKeyCode !== code) {
        return;
      }
      this.physicalRepeatTimer = setInterval(() => {
        if (this.physicalRepeatKeyCode !== code) {
          this.stopPhysicalKeyRepeat();
          return;
        }
        if (!this.dispatchKeyboardInput(code)) {
          this.stopPhysicalKeyRepeat(code);
        }
      }, this.physicalRepeatIntervalMs);
    }, this.physicalRepeatDelayMs + this.physicalRepeatIntervalMs);
  }

  private stopPhysicalKeyRepeat(code?: number): void {
    if (code !== undefined && this.physicalRepeatKeyCode !== code) {
      return;
    }
    if (this.physicalRepeatDelayTimer !== -1) {
      clearTimeout(this.physicalRepeatDelayTimer);
      this.physicalRepeatDelayTimer = -1;
    }
    if (this.physicalRepeatTimer !== -1) {
      clearInterval(this.physicalRepeatTimer);
      this.physicalRepeatTimer = -1;
    }
    this.physicalRepeatKeyCode = -1;
  }

  private shouldStartPhysicalKeyRepeat(code: number): boolean {
    if (code === KC_SHIFT_LEFT || code === KC_SHIFT_RIGHT
      || code === KC_CTRL_LEFT || code === KC_CTRL_RIGHT
      || code === KC_ALT_LEFT || code === KC_ALT_RIGHT
      || code === KC_META_LEFT || code === KC_META_RIGHT
      || code === KC_CAPS_LOCK
      || code === KC_ESCAPE
      || code === KC_ENTER || code === KC_NUMPAD_ENTER
      || code === KC_TAB) {
      return false;
    }
    if (this.hasSystemModifierPressed()) {
      return false;
    }
    if (isComposing()) {
      if ((code >= KC_DIGIT_1 && code <= KC_DIGIT_9)
        || code === KC_SEMICOLON || code === KC_APOSTROPHE) {
        return false;
      }
    }
    if (code >= KC_A && code <= KC_Z) {
      return true;
    }
    if (code === KC_SPACE || code === KC_DEL || code === KC_FORWARD_DEL) {
      return true;
    }
    return getKeyCharWithModifiers(code, false, false, !isEnglishMode()) !== '';
  }

  private hasSystemModifierPressed(): boolean {
    return this.ctrlPressed || this.altPressed || this.metaPressed;
  }

  private bindCandidatePanelState(): void {
    setOnCandidatePanelStateChange((state: CandidatePanelSnapshot) => {
      this.lastCandidatePanelState = state;
      this.applyCandidatePanelState();
    });
  }

  private applyCandidatePanelState(): void {
    const panel = this.softPanel;
    if (!panel || !this.physicalKeyboardActive) {
      return;
    }
    const state = this.lastCandidatePanelState;
    if (!state.visible) {
      this.safePanelHide(panel);
      return;
    }
    try {
      const dis = display.getDefaultDisplaySync();
      const width = Math.min(Math.max(320, Math.floor(dis.width * 0.34)), Math.max(320, dis.width - 24));
      const height = 48;
      const x = Math.max(8, Math.min(Math.floor(state.x), dis.width - width - 8));
      let y = Math.floor(state.y + Math.max(state.cursorHeight, 20) + 6);
      if (y + height > dis.height - 8) {
        y = Math.max(8, Math.floor(state.y - height - 6));
      }
      const rect = new FloatingCandidatePanelRect(new PanelWindowRect(x, y, width, height));
      this.safePanelAdjustRect(panel, inputMethodEngine.PanelFlag.FLG_FLOATING, rect);
      this.safePanelChangeFlag(panel, inputMethodEngine.PanelFlag.FLG_FLOATING);
      this.safePanelResize(panel, width, height, () => {
        if (this.lastCandidatePanelState.visible) {
          this.safePanelShow(panel);
        }
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to position candidate panel: %{public}s', JSON.stringify(err));
    }
  }

  private initInputStartListener(): void {
    try {
      const ability = inputMethodEngine.getInputMethodAbility();
      ability.on('inputStart', (kbController: inputMethodEngine.KeyboardController,
        textInputClient: inputMethodEngine.InputClient) => {
        hilog.info(DOMAIN, TAG, 'Input started, physicalKb=%{public}s',
          this.physicalKeyboardActive.toString());
        // 重读键盘设置（键盘高度、底部留白等）：几何经 LayoutSettings 订阅热更新到键盘页，
        // 总高在此处按新倍率 resize；物理键盘模式下软键盘面板是悬浮候选窗，不 resize。
        loadLayoutOptions(this.context).then(() => {
          if (!this.physicalKeyboardActive) {
            this.resizePanelToCurrentDisplay();
          }
        });
        setKeyboardController(kbController);
        setTextInputClient(textInputClient);
        // 新的输入会话：丢弃上一个编辑框里未上屏的编码，撤销、重做只针对本次会话里的操作
        resetInputSession();
        resetEditHistory();
        hideCandidatePanel();
        if (this.physicalKeyboardActive) {
          // 物理键盘模式：自动收起软键盘面板，仅通过 KeyboardDelegate 处理输入
          this.safeKeyboardControllerHide(kbController);
          hilog.info(DOMAIN, TAG, 'Keyboard hidden (physical keyboard mode)');
        }
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to init inputStart listener: %{public}s', JSON.stringify(err));
    }
  }

  /** 编辑框停止绑定：丢弃未上屏的编码与候选，下一个编辑框不带着上一次的输入 */
  private initInputStopListener(): void {
    try {
      const ability = inputMethodEngine.getInputMethodAbility();
      ability.on('inputStop', () => {
        hilog.info(DOMAIN, TAG, 'Input stopped');
        resetInputSession();
        setTextInputClient(null);
        setKeyboardController(null);
        hideCandidatePanel();
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to init inputStop listener: %{public}s', JSON.stringify(err));
    }
  }

  private initSubtypeListener(): void {
    try {
      const ability = inputMethodEngine.getInputMethodAbility();
      ability.on('setSubtype', (subtype: InputMethodSubtype) => {
        hilog.info(DOMAIN, TAG, 'Subtype changed to: %{public}s', subtype.id);
        this.handlingSystemSubtype = true;
        try {
          if (subtype.id === SUBTYPE_ENGLISH) {
            switchToEnglishMode();
          } else if (subtype.id === SUBTYPE_CHINESE) {
            switchToChineseMode();
          }
        } finally {
          this.handlingSystemSubtype = false;
        }
        if ((subtype.id === SUBTYPE_CHINESE || subtype.id === SUBTYPE_ENGLISH) && this.softPanel) {
          const panel = this.softPanel;
          if (this.physicalKeyboardActive) {
            this.safePanelChangeFlag(panel, inputMethodEngine.PanelFlag.FLG_FLOATING);
            this.safePanelSetUiContent(panel, 'pages/PhysicalKeyboardStatusBar');
            this.bindCandidatePanelState();
            this.safePanelHide(panel);
          }
        }
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to init subtype listener: %{public}s', JSON.stringify(err));
    }
  }

  /**
   * 初始化物理键盘事件监听
   */
  private initKeyboardDelegate(): void {
    try {
      this.kbDelegate = inputMethodEngine.getKeyboardDelegate();
      if (!this.kbDelegate) {
        hilog.warn(DOMAIN, TAG, 'KeyboardDelegate not available');
        return;
      }

      this.kbDelegate.on('keyDown', (event: KeyInputEvent): boolean => {
        const code = event.keyCode;
        hilog.info(DOMAIN, TAG, 'keyDown: keyCode=%{public}d', code);
        if (code === gLastKeyDownCode) {
          if (this.isModifierKey(code) || this.hasSystemModifierPressed()) {
            return false;
          }
          if (!this.lastKeyRepeatable) {
            return true;
          }
          this.stopPhysicalKeyRepeat(code);
          const handledRepeat = this.dispatchKeyboardInput(code);
          if (handledRepeat) {
            this.startPhysicalKeyRepeat(code);
          }
          return handledRepeat;
        }
        gLastKeyDownCode = code;

        // 追踪修饰键状态（先于路由，确保后续按键能感知修饰键）
        if (code === KC_SHIFT_LEFT || code === KC_SHIFT_RIGHT) {
          this.shiftPressed = true;
          this.shiftTogglePending = true;
        }
        if (code === KC_CTRL_LEFT || code === KC_CTRL_RIGHT) {
          this.ctrlPressed = true;
        }
        if (code === KC_ALT_LEFT || code === KC_ALT_RIGHT) {
          this.altPressed = true;
        }
        if (code === KC_META_LEFT || code === KC_META_RIGHT) {
          this.metaPressed = true;
        }
        if (code === KC_CAPS_LOCK) {
          this.capsLockActive = !this.capsLockActive;
        }

        const repeatable = this.shouldStartPhysicalKeyRepeat(code);
        this.lastKeyRepeatable = repeatable;
        const handled = this.dispatchKeyboardInput(code);
        if (handled && repeatable) {
          this.startPhysicalKeyRepeat(code);
        }
        return handled;
      });

      this.kbDelegate.on('keyUp', (event: KeyInputEvent): boolean => {
        const code = event.keyCode;
        if (code === gLastKeyDownCode) {
          gLastKeyDownCode = -1;
          this.lastKeyRepeatable = false;
        }
        this.stopPhysicalKeyRepeat(code);
        if (code === KC_SHIFT_LEFT || code === KC_SHIFT_RIGHT) {
          if (this.shiftTogglePending) {
            this.toggleLanguageMode();
          }
          this.shiftPressed = false;
          this.shiftTogglePending = false;
          this.lastKeyRepeatable = false;
        }
        if (code === KC_CTRL_LEFT || code === KC_CTRL_RIGHT) {
          this.ctrlPressed = false;
        }
        if (code === KC_ALT_LEFT || code === KC_ALT_RIGHT) {
          this.altPressed = false;
        }
        if (code === KC_META_LEFT || code === KC_META_RIGHT) {
          this.metaPressed = false;
        }
        return false;
      });

      this.kbDelegate.on('cursorContextChange', (x: number, y: number, height: number): void => {
        updateCandidateCursor(x, y, height);
      });

      hilog.info(DOMAIN, TAG, 'KeyboardDelegate initialized');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to init keyboard delegate: %{public}s', JSON.stringify(err));
    }
  }

  /**
   * 物理键盘模式下的按键统一路由。
   *
   * 英文模式：字母/标点/数字直接插入编辑框。
   * 中文模式：字母走候选引擎，标点/符号直通编辑框。
   * 修饰键和系统键返回 false 让系统处理（Ctrl+C/V 等快捷键）。
   */
  private routePhysicalKey(code: number): boolean {
    const composing = isComposing();
    const eng = isEnglishMode();

    // Shift: 中文有编码时提交原码；单独按下时在 keyUp 中切换系统子类型。
    if (code === KC_SHIFT_LEFT || code === KC_SHIFT_RIGHT) {
      if (!eng && composing) {
        inputCommitRaw();
        this.shiftTogglePending = false;
      }
      return true;
    }

    // --- 修饰键/系统键：放行给系统 (Ctrl/Alt/Meta/CapsLock/Fn 等) ---
    if (this.isModifierKey(code)) {
      return false;
    }
    if (this.hasSystemModifierPressed()) {
      this.shiftTogglePending = false;
      return false;
    }

    // --- 英文模式：字母/标点/数字直接插入编辑框 ---
    if (eng) {
      return this.routeEnglishKey(code);
    }

    // --- 中文模式 ---
    // 字母键：走候选引擎
    if (code >= KC_A && code <= KC_Z) {
      const letter = String.fromCharCode(97 + (code - KC_A));
      this.shiftTogglePending = false;
      inputLetterWithExtraCandidates(letter, getPhysicalKeyboardExtraCandidates(letter));
      triggerKeyHaptic();
      return true;
    }

    // 空格
    if (code === KC_SPACE) {
      this.shiftTogglePending = false;
      if (composing) {
        inputSpaceOrCommit();
      } else {
        inputEnglishSpace();
      }
      triggerKeyHaptic();
      return true;
    }

    // Enter / NumpadEnter
    if (code === KC_ENTER || code === KC_NUMPAD_ENTER) {
      this.shiftTogglePending = false;
      if (composing) {
        inputReturn(); // 有编码时上屏编码（不发送 Enter）
      } else {
        inputEnglishReturn(); // 无编码时发送 Enter 事件
      }
      triggerKeyHaptic();
      return true;
    }

    // Backspace / Forward Delete
    if (code === KC_DEL || code === KC_FORWARD_DEL) {
      this.dispatchBackspaceKey(code);
      this.shiftTogglePending = false;
      triggerKeyHaptic();
      return true;
    }

    // Escape：清空编码
    if (code === KC_ESCAPE) {
      this.shiftTogglePending = false;
      inputClear();
      return true;
    }

    // ; / '：与 Rime 习惯对齐，选择第 2 / 第 3 候选。
    if (composing && (code === KC_SEMICOLON || code === KC_APOSTROPHE)) {
      this.shiftTogglePending = false;
      const idx = code === KC_SEMICOLON ? 1 : 2;
      const candidates = getCandidates();
      if (idx < candidates.length) {
        inputSelectCandidate(candidates[idx]);
        triggerKeyHaptic();
        return true;
      }
    }

    // 数字键 1-9：有编码时选候选，无编码时直通
    if (code >= KC_DIGIT_1 && code <= KC_DIGIT_9) {
      this.shiftTogglePending = false;
      if (composing) {
        const idx = code - KC_DIGIT_1;
        const candidates = getCandidates();
        if (idx < candidates.length) {
          inputSelectCandidate(candidates[idx]);
          triggerKeyHaptic();
          return true;
        }
      }
      // 无编码或有编码但无对应候选：直通数字/符号（支持Shift中文标点）
      const ch = getKeyCharWithModifiers(code, this.shiftPressed, this.capsLockActive, true);
      if (ch) { inputDirectText(ch); triggerKeyHaptic(); }
      return true;
    }

    // 标点/符号/数字 直通（统一使用 modifier-aware 映射）
    const punctChar = getKeyCharWithModifiers(code, this.shiftPressed, this.capsLockActive, true);
    if (punctChar !== '') {
      this.shiftTogglePending = false;
      inputDirectText(punctChar);
      triggerKeyHaptic();
      return true;
    }

    // Tab: 插入制表符
    if (code === KC_TAB) {
      this.shiftTogglePending = false;
      inputDirectText('\t');
      triggerKeyHaptic();
      return true;
    }

    // 其他键：吞掉不处理 (功能键、导航键等)
    return true;
  }

  /** 英文模式物理键盘路由 */
  private routeEnglishKey(code: number): boolean {
    // 字母：应用 Shift/CapsLock 状态
    if (code >= KC_A && code <= KC_Z) {
      const upper = this.shiftPressed !== this.capsLockActive;
      const base = upper ? 65 : 97;
      this.shiftTogglePending = false;
      inputEnglishLetter(String.fromCharCode(base + (code - KC_A)));
      triggerKeyHaptic();
      return true;
    }
    // 空格
    if (code === KC_SPACE) {
      this.shiftTogglePending = false;
      inputEnglishSpace();
      triggerKeyHaptic();
      return true;
    }
    // 退格
    if (code === KC_DEL || code === KC_FORWARD_DEL) {
      this.dispatchBackspaceKey(code);
      this.shiftTogglePending = false;
      triggerKeyHaptic();
      return true;
    }
    // Enter
    if (code === KC_ENTER || code === KC_NUMPAD_ENTER) {
      this.shiftTogglePending = false;
      inputEnglishReturn(); triggerKeyHaptic(); return true;
    }
    // Escape
    if (code === KC_ESCAPE) {
      this.shiftTogglePending = false;
      inputClear();
      return true;
    }
    // Tab
    if (code === KC_TAB) {
      this.shiftTogglePending = false;
      inputDirectText('\t');
      triggerKeyHaptic();
      return true;
    }

    // 标点/符号/数字 直通（Shift 感知）
    const ch = getKeyCharWithModifiers(code, this.shiftPressed, this.capsLockActive, false);
    if (ch !== '') {
      this.shiftTogglePending = false;
      inputDirectText(ch);
      triggerKeyHaptic();
      return true;
    }

    return true; // 其他不认识的事件也吞掉
  }

  /** 软键盘显示时，物理键作为辅助输入使用，与物理键盘模式共用重复输入逻辑。 */
  private routeAuxiliaryPhysicalKey(code: number): boolean {
    const eng = isEnglishMode();

    if (code === KC_SHIFT_LEFT || code === KC_SHIFT_RIGHT) {
      if (!eng && isComposing()) {
        inputCommitRaw();
        this.shiftTogglePending = false;
      }
      return true;
    }

    if (this.isModifierKey(code)) {
      return false;
    }
    if (this.hasSystemModifierPressed()) {
      this.shiftTogglePending = false;
      return false;
    }

    if (code >= KC_A && code <= KC_Z) {
      const letter = String.fromCharCode(97 + (code - KC_A));
      this.shiftTogglePending = false;
      if (eng) {
        const upper = this.shiftPressed !== this.capsLockActive;
        inputEnglishLetter(String.fromCharCode((upper ? 65 : 97) + (code - KC_A)));
      } else {
        inputLetter(letter);
      }
      triggerKeyHaptic();
      return true;
    }
    if (code === KC_SPACE) {
      this.shiftTogglePending = false;
      if (eng) { inputEnglishSpace(); }
      else { inputSpaceOrCommit(); }
      triggerKeyHaptic();
      return true;
    }
    if (code === KC_DEL || code === KC_FORWARD_DEL) {
      this.dispatchBackspaceKey(code);
      this.shiftTogglePending = false;
      triggerKeyHaptic();
      return true;
    }
    if (code === KC_ENTER || code === KC_NUMPAD_ENTER) {
      this.shiftTogglePending = false;
      if (eng) { inputEnglishReturn(); }
      else { inputReturn(); }
      triggerKeyHaptic();
      return true;
    }
    if (code === KC_ESCAPE) {
      this.shiftTogglePending = false;
      inputClear();
      return true;
    }
    if (!eng && (code >= KC_DIGIT_1 && code <= KC_DIGIT_9)) {
      this.shiftTogglePending = false;
      const idx = code - KC_DIGIT_1;
      const candidates = getCandidates();
      if (idx < candidates.length) {
        inputSelectCandidate(candidates[idx]);
        triggerKeyHaptic();
        return true;
      }
    }
    if (!eng && (code === KC_SEMICOLON || code === KC_APOSTROPHE) && isComposing()) {
      this.shiftTogglePending = false;
      const idx = code === KC_SEMICOLON ? 1 : 2;
      const candidates = getCandidates();
      if (idx < candidates.length) {
        inputSelectCandidate(candidates[idx]);
        triggerKeyHaptic();
        return true;
      }
    }

    const ch = getKeyCharWithModifiers(code, this.shiftPressed, this.capsLockActive, !eng);
    if (ch !== '') {
      this.shiftTogglePending = false;
      inputDirectText(ch);
      triggerKeyHaptic();
      return true;
    }
    return false;
  }

  /** 判断是否为修饰键/系统键（应放行给系统处理） */
  private isModifierKey(code: number): boolean {
    return code === KC_CTRL_LEFT || code === KC_CTRL_RIGHT
      || code === KC_ALT_LEFT || code === KC_ALT_RIGHT
      || code === KC_META_LEFT || code === KC_META_RIGHT
      || code === KC_CAPS_LOCK
      // 系统/功能键
      || code === KC_HOME || code === KC_END
      || code === KC_PAGE_UP || code === KC_PAGE_DOWN
      || code === KC_INSERT
      || code === KC_DPAD_UP || code === KC_DPAD_DOWN
      || code === KC_DPAD_LEFT || code === KC_DPAD_RIGHT
      // F1-F12
      || (code >= KC_F1 && code <= KC_F12);
  }

  /**
   * 监听物理键盘热插拔，切换面板 UI 和尺寸。
   * 外接键盘连接时复用软键盘面板作为悬浮候选窗，断开后恢复固定软键盘。
   */
  private initPhysicalKeyboardListener(): void {
    this.physicalKeyboardUnsubscribe = onPhysicalKeyboardChange(
      (connected: boolean) => {
        if (!this.softPanel) return;
        const panel = this.softPanel;
        if (connected && !this.physicalKeyboardActive) {
          this.physicalKeyboardActive = true;
          this.refreshKeyboardRepeatSettings();
          this.safePanelChangeFlag(panel, inputMethodEngine.PanelFlag.FLG_FLOATING);
          this.safePanelSetUiContent(panel, 'pages/PhysicalKeyboardStatusBar');
          this.bindCandidatePanelState();
          this.safePanelHide(panel);
          // 如果当前正在输入会话中，立即隐藏软键盘
          const ctrl = getKeyboardController();
          if (ctrl) { this.safeKeyboardControllerHide(ctrl); }
          hilog.info(DOMAIN, TAG, 'Physical keyboard connected, hiding soft keyboard panel');
        } else if (!connected && this.physicalKeyboardActive) {
          this.physicalKeyboardActive = false;
          this.shiftPressed = false;
          this.shiftTogglePending = false;
          this.ctrlPressed = false;
          this.altPressed = false;
          this.metaPressed = false;
          this.capsLockActive = false;
          this.lastKeyRepeatable = false;
          this.stopPhysicalKeyRepeat();
          hideCandidatePanel();
          this.resizePanelToCurrentDisplay().then(() => {
            this.safePanelChangeFlag(panel, inputMethodEngine.PanelFlag.FLG_FIXED);
            this.safePanelSetUiContent(panel, 'pages/KeyboardPage');
            this.safePanelShow(panel);
          });
          hilog.info(DOMAIN, TAG, 'Physical keyboard disconnected, switching to full keyboard');
        }
      }
    );
  }
}
