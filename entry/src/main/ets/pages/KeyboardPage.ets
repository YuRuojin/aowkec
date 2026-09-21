import {
  inputLetter, inputBackspace, inputSelectCandidate, inputSpaceOrCommit,
  inputReturn, inputClear, inputCommitRaw, hideKeyboard, inputComma, inputPeriod,
  inputEnglishLetter, inputEnglishBackspace, inputEnglishSpace, inputEnglishReturn,
  inputEnglishComma, inputEnglishPeriod, inputDirectText,
  deleteOneChar, clearAllText, clearBuffer,
  switchToEnglishMode, switchToChineseMode,
  setOnRefresh, getCandidates, getBuffer, setOnToolbarLayer, isEnglishMode, ToolbarLayer,
  resolveAndInputSubSymbol, isSingleQuoteOpen, isDoubleQuoteOpen, refreshInputState
} from '../common/InputState';
import { initHapticSettings, refreshHapticSettings, triggerConfiguredHaptic } from '../common/HapticSettings';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { getTableMode, useTigerTable, useTigressTable, usePinyinTable, TableMode } from '../common/CodeTable';
import { SYMBOL_KEYBOARD, SymbolCategory } from '../common/Symbols';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  clearClipboardHistory, getClipboardItems,
  removeClipboardItem, subscribeClipboardChange, ClipboardItem
} from '../common/ClipboardHistory';
import {
  hasUnreadClipboard, readCurrentPasteboard,
  markClipboardRead,
  subscribeUnreadClipboard
} from '../common/ClipboardManager';
import { extractVerifyCode } from '../common/VerifyCode';
import {
  computeMetricsPair, DEFAULT_KEY_HEIGHT,
  LayoutOptions, DEFAULT_LAYOUT_OPTIONS
} from '../common/LayoutMetrics';
import { KeyRow } from '../common/KeyRow';
import { getLayoutOptions, loadLayoutOptions, subscribeLayoutOptions } from '../common/LayoutSettings';

interface KeyDef {
  label: string;
  sub: string;
  code: string;
  width: number;
  isFunc: boolean;
}

interface BarKeyDef {
  label: string;   // 支持 '\n' 表示双行（如 '12\n34'）
  weight: number;
  kind: 'card' | 'bar' | 'accent';
  /** 数字大字号键（底栏 '0'） */
  digit?: boolean;
  onTap: () => void;
}

const ROW_Q: KeyDef[] = [
  { label: 'q', sub: '1', code: 'q', width: 1, isFunc: false },
  { label: 'w', sub: '2', code: 'w', width: 1, isFunc: false },
  { label: 'e', sub: '3', code: 'e', width: 1, isFunc: false },
  { label: 'r', sub: '4', code: 'r', width: 1, isFunc: false },
  { label: 't', sub: '5', code: 't', width: 1, isFunc: false },
  { label: 'y', sub: '6', code: 'y', width: 1, isFunc: false },
  { label: 'u', sub: '7', code: 'u', width: 1, isFunc: false },
  { label: 'i', sub: '8', code: 'i', width: 1, isFunc: false },
  { label: 'o', sub: '9', code: 'o', width: 1, isFunc: false },
  { label: 'p', sub: '0', code: 'p', width: 1, isFunc: false },
];

const ROW_A: KeyDef[] = [
  { label: 'a', sub: '@', code: 'a', width: 1, isFunc: false },
  { label: 's', sub: '*', code: 's', width: 1, isFunc: false },
  { label: 'd', sub: '+', code: 'd', width: 1, isFunc: false },
  { label: 'f', sub: '-', code: 'f', width: 1, isFunc: false },
  { label: 'g', sub: '=', code: 'g', width: 1, isFunc: false },
  { label: 'h', sub: '/', code: 'h', width: 1, isFunc: false },
  { label: 'j', sub: '#', code: 'j', width: 1, isFunc: false },
  { label: 'k', sub: '(', code: 'k', width: 1, isFunc: false },
  { label: 'l', sub: ')', code: 'l', width: 1, isFunc: false },
];

const ROW_Z: KeyDef[] = [
  { label: '⇧', sub: '', code: '', width: 1.5, isFunc: true },
  { label: 'z', sub: "'", code: 'z', width: 1, isFunc: false },
  { label: 'x', sub: ':', code: 'x', width: 1, isFunc: false },
  { label: 'c', sub: '"', code: 'c', width: 1, isFunc: false },
  { label: 'v', sub: '?', code: 'v', width: 1, isFunc: false },
  { label: 'b', sub: '!', code: 'b', width: 1, isFunc: false },
  { label: 'n', sub: '~', code: 'n', width: 1, isFunc: false },
  { label: 'm', sub: '`', code: 'm', width: 1, isFunc: false },
  { label: '⌫', sub: '', code: '', width: 1.5, isFunc: true },
];

const SWIPE_THRESHOLD = 18;
const LONG_PRESS_MS = 500;
const SHIFT_DOUBLE_TAP_MS = 300;

/** 大写键三态：关闭 / 单击临时大写（输一个大写后自动回退）/ 双击锁定 */
enum ShiftMode {
  OFF,
  ONCE,
  LOCKED
}

// 竖向数字键盘（底栏 12/34 进入）：5 列网格 + 底栏
const NUMPAD_GRID: string[] = ['+', '1', '2', '3', '/', '-', '4', '5', '6', '␣', '*', '7', '8', '9', '⌫'];
const NUMPAD_BOTTOM: string[] = ['ABC', ',', '!?#', '0', '=', '.', '⏎'];

const KAOMOJI_LIST: string[] = [
  '(=＾・ω・＾=)',
  '(´・ω・｀)',
  '(｀・ω・´)',
  '(✿◕‿◕)',
  '(◕ᴗ◕✿)',
  '(≧▽≦)',
  '(・∀・)',
  '(◡ ω ◡)',
  '(^_^)',
  '(^-^)',
  '(^o^)',
  '(T_T)',
  '(ToT)',
  '(>_<)',
  '(╥﹏╥)',
  '(╯°□°）╯︵ ┻━┻',
  '┬─┬ ノ( ゜-゜ノ)',
  'ʕ•ᴥ•ʔ',
  '(◍•ᴗ•◍)',
  '(´｡• ᵕ •｡`)',
  '(｡•̀ᴗ-)✧',
  '(・_・;)',
  'Σ(°△°|||)',
  '＼(^o^)／',
  '♪(´ε｀ )',
  '(￣▽￣)ノ',
  '(・へ・)',
  '(つ≧▽≦)つ',
  '(´;︵;`)',
  '¯\\_(ツ)_/¯',
  '(ᵔᴥᵔ)',
  'ฅ^•ﻌ•^ฅ',
];

const CHINESE_SPACE_LABEL = '(=^・ω・^=)';
const ENGLISH_SPACE_LABEL = '(=^-ω-^=)';

@Entry
@Component
struct KeyboardPage {
  @State candidates: string[] = [];
  @State codeBuffer: string = '';
  @State toolbarLayer: ToolbarLayer = ToolbarLayer.COLLAPSED;
  @State isArrowRotated: boolean = false;
  @State englishMode: boolean = false;
  @State singleQuoteOpen: boolean = false;
  @State doubleQuoteOpen: boolean = false;
  @State showModeMenu: boolean = false;
  @State currentMode: TableMode = 'tiger';
  @State symbolCategoryIndex: number = 0;
  @State symbolPageIndex: number = 0;
  @State shiftMode: ShiftMode = ShiftMode.OFF;

  // Bubble state
  @State bubbleVisible: boolean = false;
  @State bubblePrimary: string = '';
  @State bubbleSub: string = '';
  @State bubbleShowSub: boolean = false;
  @State bubbleTwoChar: boolean = false;
  @State bubbleHighlightPrimary: boolean = false;
  @State bubbleCenterX: number = 0;
  @State bubbleTop: number = 0;
  @State stackGlobalX: number = 0;
  @State stackGlobalY: number = 0;

  // Adaptive key dimensions（单一几何源：LayoutMetrics，初值为首帧保守值）
  @State keyHeight: number = DEFAULT_KEY_HEIGHT;
  @State gapSize: number = Math.floor(DEFAULT_KEY_HEIGHT * 0.1);
  @State radiusSize: number = Math.floor(DEFAULT_KEY_HEIGHT * 0.13);
  @State bubbleW: number = 56;
  @State bubbleH: number = 56;
  @State bubbleTwoW: number = 96;
  @State bubbleTwoH: number = 56;
  @State bubbleGapSize: number = 6;
  @State bubbleRadius: number = 10;
  @State keyFont: number = 20;
  @State subFont: number = 10;
  @State funcFont: number = 18;
  @State barFont: number = 13;
  @State toolbarBtnH: number = 36;
  @State toolbarIcon: number = 18;
  @State toolbarText: number = 15;
  // 底部总留白（safeBottom + 残留，C：可计算可调）；符号面板间隙/底部留白独立一份（键高全局统一）
  @State bottomPadding: number = 30;
  @State symGapSize: number = Math.floor(DEFAULT_KEY_HEIGHT * 0.1);
  @State symBottomPadding: number = 30;
  private layoutOptions: LayoutOptions = {
    keyScale: DEFAULT_LAYOUT_OPTIONS.keyScale,
    bottomAdjust: DEFAULT_LAYOUT_OPTIONS.bottomAdjust,
    panelScale: DEFAULT_LAYOUT_OPTIONS.panelScale
  };
  private layoutUnsubscribe: (() => void) | null = null;

  // Touch tracking (non-reactive)
  private activeKeyTag: string = '';
  private fingerStartY: number = 0;
  private fingerStartX: number = 0;
  private suppressClick: boolean = false;
  private longPressTimerId: number = -1;

  // Backspace long-press / swipe state
  private backspaceTimer: number = -1;
  private rapidDeleteInterval: number = -1;
  private backspaceStartY: number = 0;
  private backspaceSwiped: boolean = false;
  private rapidDeleteActive: boolean = false;
  private fontRegistered: boolean = false;
  private shiftWindowTimer: number = -1;
  private stackAreaHeight: number = 0;

  // Clipboard panel state
  @State clipboardItems: ClipboardItem[] = [];
  @State clipboardHasNew: boolean = false;
  private clipboardUnsubscribe: (() => void) | null = null;
  private unreadUnsubscribe: (() => void) | null = null;

  aboutToAppear(): void {
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext) {
      initHapticSettings(hostContext);
    }
    // 设置热更新：InputMethodService 每次 inputStart 触发 loadLayoutOptions → 回调 → 重算。
    // 必须先订阅再加载，首次加载（含 onAreaChange 先到的竞态）也经此路径收敛。
    this.layoutUnsubscribe = subscribeLayoutOptions(() => {
      this.layoutOptions = getLayoutOptions();
      // 强制重算：清掉 lastAppliedHeight 对同高度的短路
      this.lastAppliedHeight = 0;
      if (this.stackAreaHeight > 0) {
        this.computeKeyDimensions(this.stackAreaHeight);
      }
    });
    if (hostContext) {
      loadLayoutOptions(hostContext);
    }
    this.registerFonts();
    this.currentMode = getTableMode();
    setOnRefresh(() => {
      this.candidates = getCandidates();
      this.codeBuffer = getBuffer();
      this.englishMode = isEnglishMode();
      this.singleQuoteOpen = isSingleQuoteOpen();
      this.doubleQuoteOpen = isDoubleQuoteOpen();
    });
    setOnToolbarLayer((layer: ToolbarLayer) => {
      this.toolbarLayer = layer;
    });
    this.clipboardItems = getClipboardItems();
    this.clipboardHasNew = hasUnreadClipboard();
    this.clipboardUnsubscribe = subscribeClipboardChange((items: ClipboardItem[]) => {
      this.clipboardItems = items;
    });
    this.unreadUnsubscribe = subscribeUnreadClipboard((hasNew: boolean) => {
      this.clipboardHasNew = hasNew;
    });
    refreshInputState();
  }

  aboutToDisappear(): void {
    if (this.layoutUnsubscribe) {
      this.layoutUnsubscribe();
      this.layoutUnsubscribe = null;
    }
    if (this.clipboardUnsubscribe) {
      this.clipboardUnsubscribe();
      this.clipboardUnsubscribe = null;
    }
    if (this.unreadUnsubscribe) {
      this.unreadUnsubscribe();
      this.unreadUnsubscribe = null;
    }
    if (this.shiftWindowTimer !== -1) {
      clearTimeout(this.shiftWindowTimer);
      this.shiftWindowTimer = -1;
    }
  }

  /**
   * 是否顶替工具栏/输入栏那一行显示粘贴板预览。
   * 仅在默认/英文/展开层显示，不抢候选/粘贴板/符号/emoji 面板的位置。
   */
  private shouldShowClipboardPreviewInline(): boolean {
    if (this.showModeMenu) {
      return false;
    }
    if (!this.clipboardHasNew) {
      return false;
    }
    return this.toolbarLayer === ToolbarLayer.COLLAPSED ||
      this.toolbarLayer === ToolbarLayer.ENGLISH ||
      this.toolbarLayer === ToolbarLayer.EXPANDED;
  }

  /**
   * 点击"粘贴"键（PasteButton 回调）：用户主动点击触发 10s 临时授权，
   * 读到系统当前真实内容后直接上屏并关闭本行，一步到位。
   * readCurrentPasteboard 内部已把 changeCount 同步到 stored 并清 gUnread（行随之消失）。
   */
  private handlePreviewPasteButtonResult(result: PasteButtonOnClickResult): void {
    if (result !== PasteButtonOnClickResult.SUCCESS) {
      hilog.warn(0x0001, 'KeyboardPage', 'Preview PasteButton result: %{public}d', result);
      return;
    }
    this.playHaptic();
    readCurrentPasteboard().then((text: string) => {
      if (text.length > 0) {
        inputDirectText(text);
      }
      this.dismissClipboardPreview();
      this.getUIContext().animateTo({ duration: 200 }, () => {
        this.toolbarLayer = this.englishMode ? ToolbarLayer.ENGLISH : ToolbarLayer.COLLAPSED;
      });
    }).catch((err: BusinessError) => {
      hilog.warn(0x0001, 'KeyboardPage', 'Preview readCurrentPasteboard failed: %{public}s', err.message ?? '');
      this.dismissClipboardPreview();
    });
  }

  /**
   * 取消预览：把系统 changeCount 同步到 stored，清 gUnread，触发订阅回调让 keyboardHasNew=false。
   * 不读剪贴板内容（比 markClipboardRead 读 getChangeCount 更轻）。
   * 工具栏的展开/收起等 toolbarLayer 不动，只把这一行"一次性"的提示抹掉。
   */
  private dismissClipboardPreview(): void {
    markClipboardRead();
  }

  private registerFonts(): void {
    if (this.fontRegistered) {
      return;
    }
    this.fontRegistered = true;
    try {
      const uiFont = this.getUIContext().getFont();
      uiFont.registerFont({ familyName: 'THFeon', familySrc: $rawfile('fonts/TH-Feon.ttf') });
      uiFont.registerFont({ familyName: 'TigerEmoji', familySrc: $rawfile('fonts/NotoColorEmoji-Regular.ttf') });
    } catch (_e) {
      // 字体注册失败时退回系统字体，不影响输入。
    }
  }

  private playHaptic(): void {
    refreshHapticSettings();
    triggerConfiguredHaptic();
  }

  private lastAppliedHeight: number = 0;

  /** 根据可用面板高度动态计算按键尺寸（单一几何源：LayoutMetrics，主/符号共用同一键高） */
  private computeKeyDimensions(areaHeight: number): void {
    // 同高度重复回调 / 亚像素抖动直接忽略，根治"同一面板两种键高"
    if (Math.abs(areaHeight - this.lastAppliedHeight) <= 2) {
      return;
    }
    const h = Math.floor(areaHeight);
    const pair = computeMetricsPair(h, this.layoutOptions);
    if (!pair) {
      return;
    }
    this.lastAppliedHeight = areaHeight;
    const main = pair.main;
    const symbol = pair.symbol;
    if (main.keyHeight === this.keyHeight && main.gapSize === this.gapSize &&
        main.bottomPadding === this.bottomPadding && symbol.gapSize === this.symGapSize &&
        symbol.bottomPadding === this.symBottomPadding) {
      return; // 尺寸未变，避免无谓的 @State 写入触发重渲染
    }
    // 键高全局唯一：主/数字/符号/工具栏/底栏共用
    this.keyHeight = main.keyHeight;
    this.gapSize = main.gapSize;
    this.radiusSize = main.radiusSize;
    this.bottomPadding = main.bottomPadding;
    // 符号键盘间隙/底部留白按自己的 spec 预算独立求解（键高与主键盘严格一致）
    this.symGapSize = symbol.gapSize;
    this.symBottomPadding = symbol.bottomPadding;
    // 字号/气泡（随主键高；符号与主键高差 ≤1px，共用无感）
    this.keyFont = main.keyFont;
    this.subFont = main.subFont;
    this.funcFont = main.funcFont;
    this.barFont = main.barFont;
    this.toolbarBtnH = main.toolbarBtnH;
    this.toolbarIcon = main.toolbarIcon;
    this.toolbarText = main.toolbarText;
    this.bubbleW = main.bubbleW;
    this.bubbleH = main.bubbleH;
    this.bubbleTwoW = main.bubbleTwoW;
    this.bubbleTwoH = main.bubbleTwoH;
    this.bubbleGapSize = main.bubbleGapSize;
    this.bubbleRadius = main.bubbleRadius;
  }

  build() {
    Stack() {
      Column() {
        // ========== 顶部: 工具栏 / 输入栏 / 粘贴板预览 共用同一行 ==========
        if (this.shouldShowClipboardPreviewInline()) {
          this.buildClipboardPreviewInline()
        } else if (this.showModeMenu) {
          this.buildModeMenuLayer()
        } else if (this.toolbarLayer === ToolbarLayer.ENGLISH) {
          this.buildEnglishLayer()
        } else if (this.toolbarLayer === ToolbarLayer.EMOJI) {
          this.buildEmojiLayer()
        } else if (this.toolbarLayer === ToolbarLayer.CANDIDATE) {
          this.buildCandidateLayer()
        } else if (this.toolbarLayer === ToolbarLayer.CLIPBOARD) {
          this.buildClipboardLayer()
        } else if (this.toolbarLayer === ToolbarLayer.SYMBOL) {
          this.buildSymbolLayer()
        } else if (this.toolbarLayer === ToolbarLayer.NUMPAD) {
          // 竖向数字键盘的工具栏与主键盘收起态一致：❯ 展开 + ▼ 收起
          this.buildCollapsedLayer()
        } else if (this.toolbarLayer === ToolbarLayer.EXPANDED) {
          this.buildExpandedLayer()
        } else {
          this.buildCollapsedLayer()
        }

      // ========== 主键区 ==========
      if (this.toolbarLayer === ToolbarLayer.CLIPBOARD) {
        this.buildClipboardPanel()
      } else if (this.toolbarLayer === ToolbarLayer.EMOJI) {
        this.buildEmojiPanel()
      } else if (this.toolbarLayer === ToolbarLayer.SYMBOL) {
        this.buildSymbolPanel()
      } else if (this.toolbarLayer === ToolbarLayer.NUMPAD) {
        this.buildNumpadPanel()
      } else {
      Column() {
        // Row Q
        KeyRow({ gap: this.gapSize, hPad: this.gapSize }) {
          ForEach(ROW_Q, (key: KeyDef) => {
            Button() {
              Column() {
                Text(this.getKeyLabel(key)).fontSize(this.keyFont).fontColor($r('app.color.color_key_text')).fontWeight(FontWeight.Medium).fontFamily('THFeon')
                Text(this.getSubDisplay(key)).fontSize(this.subFont).fontColor($r('app.color.color_key_text_sub')).margin({ top: 1 }).fontFamily('THFeon')
              }
              .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
            }
            .layoutWeight(key.width).height(this.keyHeight)
            .backgroundColor($r('app.color.color_bg_card')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
            .stateStyles({ pressed: { backgroundColor: '#e3e3e3' } })
            .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
            .onTouch((event: TouchEvent) => {
              this.handleLetterTouch(key, event);
            })
            .onClick(() => {
              if (this.suppressClick) {
                this.suppressClick = false;
                return;
              }
              this.dispatchPrimary(key);
            })
          })
        }

        // Row A (indented 0.5 unit each side for alignment)
        KeyRow({ gap: this.gapSize, hPad: this.gapSize }) {
          Blank().layoutWeight(0.5)
          ForEach(ROW_A, (key: KeyDef) => {
            Button() {
              Column() {
                Text(this.getKeyLabel(key)).fontSize(this.keyFont).fontColor($r('app.color.color_key_text')).fontWeight(FontWeight.Medium).fontFamily('THFeon')
                Text(this.getSubDisplay(key)).fontSize(this.subFont).fontColor($r('app.color.color_key_text_sub')).margin({ top: 1 }).fontFamily('THFeon')
              }
              .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
            }
            .layoutWeight(key.width).height(this.keyHeight)
            .backgroundColor($r('app.color.color_bg_card')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
            .stateStyles({ pressed: { backgroundColor: '#e3e3e3' } })
            .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
            .onTouch((event: TouchEvent) => {
              this.handleLetterTouch(key, event);
            })
            .onClick(() => {
              if (this.suppressClick) {
                this.suppressClick = false;
                return;
              }
              this.dispatchPrimary(key);
            })
          })
          Blank().layoutWeight(0.5)
        }

        // Row Z: Shift + letters + Backspace
        KeyRow({ gap: this.gapSize, hPad: this.gapSize }) {
          ForEach(ROW_Z, (key: KeyDef) => {
            Button() {
              if (key.isFunc) {
                Text(this.getFuncKeyLabel(key)).fontSize(this.funcFont).fontColor(this.getFuncKeyColor(key)).fontFamily('THFeon')
              } else {
                Column() {
                  Text(this.getKeyLabel(key)).fontSize(this.keyFont).fontColor($r('app.color.color_key_text')).fontWeight(FontWeight.Medium).fontFamily('THFeon')
                  Text(this.getSubDisplay(key)).fontSize(this.subFont).fontColor($r('app.color.color_key_text_sub')).margin({ top: 1 }).fontFamily('THFeon')
                }
                .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
              }
            }
            .layoutWeight(key.width).height(this.keyHeight)
            .backgroundColor(this.getFuncKeyBg(key))
            .stateStyles({ pressed: { backgroundColor: '#cfcfcf' } })
            .borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
            .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
            .onTouch((event: TouchEvent) => {
              if (key.label === '⌫') {
                this.handleBackspaceTouch(event);
              } else if (key.isFunc) {
                if (event.type === TouchType.Down && key.label !== '⇧') {
                  this.playHaptic();
                }
              } else {
                this.handleLetterTouch(key, event);
              }
            })
            .onClick(() => {
              if (key.label === '⌫') {
                if (this.suppressClick) {
                  this.suppressClick = false;
                  return;
                }
                if (this.englishMode) inputEnglishBackspace();
                else inputBackspace();
              } else if (key.label === '⇧') {
                this.cycleShift();
              } else {
                if (this.suppressClick) {
                  this.suppressClick = false;
                  return;
                }
                this.dispatchPrimary(key);
              }
            })
          })
        }

        // Bottom function bar (10-unit grid aligned with letter rows)
        KeyRow({ gap: this.gapSize, hPad: this.gapSize }) {
          Button('?123')
            .layoutWeight(1.5).height(this.keyHeight).fontSize(this.barFont).padding(0)
            .fontColor($r('app.color.color_key_text_func')).backgroundColor($r('app.color.color_bg_key_bar')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
            .stateStyles({ pressed: { backgroundColor: '#c8c8c8' } })
            .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
            .onClick(() => {
              this.playHaptic();
              this.resetShift();
              this.toolbarLayer = ToolbarLayer.SYMBOL;
            })

          Button() {
            Column() {
              Text('颜').fontSize(this.subFont).fontColor($r('app.color.color_key_text_sub'))
              Text(this.getCommaDisplay()).fontSize(this.funcFont).fontColor($r('app.color.color_key_text_func'))
            }
            .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
          }
          .layoutWeight(1).height(this.keyHeight).padding(0)
          .backgroundColor($r('app.color.color_bg_key_bar')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
          .stateStyles({ pressed: { backgroundColor: '#c8c8c8' } })
          .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
          .onTouch((event: TouchEvent) => {
            this.handlePunctTouch(this.getCommaDisplay(), event, () => {
              if (this.englishMode) inputEnglishComma();
              else inputComma();
            });
          })
          .onClick(() => {
            if (this.suppressClick) {
              this.suppressClick = false;
              return;
            }
            if (this.englishMode) inputEnglishComma();
            else inputComma();
          })
          .gesture(
            LongPressGesture({ repeat: false, duration: 400 })
              .onAction(() => {
                this.playHaptic();
                this.toolbarLayer = ToolbarLayer.EMOJI;
              })
          )

          Button() {
            Text(this.englishMode ? '中' : 'En')
              .fontSize(this.barFont).fontColor($r('app.color.color_key_text_func'))
          }
          .layoutWeight(1).height(this.keyHeight).padding(0)
          .backgroundColor($r('app.color.color_bg_key_bar')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
          .stateStyles({ pressed: { backgroundColor: '#c8c8c8' } })
          .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
          .onClick(() => {
            this.playHaptic();
            this.resetShift();
            this.isArrowRotated = false;
            if (this.englishMode) {
              switchToChineseMode();
              this.toolbarLayer = ToolbarLayer.COLLAPSED;
            } else {
              switchToEnglishMode();
              this.toolbarLayer = ToolbarLayer.ENGLISH;
            }
            this.englishMode = isEnglishMode();
          })

          // Space aligned with cvbn (4 units, offset 3.5-7.5)
          Button(this.getSpaceDisplay())
            .layoutWeight(4).height(this.keyHeight).fontSize(this.barFont).fontWeight(FontWeight.Medium).padding(0)
            .fontColor($r('app.color.color_text_primary'))
            .backgroundColor($r('app.color.color_bg_card')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
            .stateStyles({ pressed: { backgroundColor: '#e3e3e3' } })
            .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.playHaptic(); }
            })
            .onClick(() => {
              if (this.englishMode) inputEnglishSpace();
              else inputSpaceOrCommit();
            })

          Button() {
            Text(this.getPeriodDisplay()).fontSize(this.keyFont).fontColor($r('app.color.color_key_text_func'))
          }
          .layoutWeight(1).height(this.keyHeight).padding(0)
          .backgroundColor($r('app.color.color_bg_key_bar')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
          .stateStyles({ pressed: { backgroundColor: '#c8c8c8' } })
          .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
          .onTouch((event: TouchEvent) => {
            this.handlePunctTouch(this.getPeriodDisplay(), event, () => {
              if (this.englishMode) inputEnglishPeriod();
              else inputPeriod();
            });
          })
          .onClick(() => {
            if (this.suppressClick) {
              this.suppressClick = false;
              return;
            }
            if (this.englishMode) inputEnglishPeriod();
            else inputPeriod();
          })

          Button('⏎')
            .layoutWeight(1.5).height(this.keyHeight).fontSize(this.funcFont).padding(0)
            .fontColor($r('app.color.color_text_on_accent')).backgroundColor($r('app.color.color_accent')).borderRadius(this.radiusSize).margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
            .stateStyles({ pressed: { backgroundColor: '#3a73ae' } })
            .responseRegion({ x: '-5%', y: '-5%', width: '110%', height: '110%' })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.playHaptic(); }
            })
            .onClick(() => {
              if (this.englishMode) inputEnglishReturn();
              else inputReturn();
            })
        }
      }
      .width('100%')
      .padding({ left: 2, right: 2, bottom: this.bottomPadding })
      }
    }
      .width('100%').height('100%')
      .justifyContent(FlexAlign.Start)
      .backgroundColor($r('app.color.color_bg_keyboard'))

      // ========== 按键气泡浮层 ==========
      if (this.bubbleVisible) {
        if (this.bubbleTwoChar) {
          // 双字模式 (Phase C): 副键在左，主键在右
          Row() {
            Text(this.bubbleSub)
              .fontSize(24).fontWeight(FontWeight.Bold)
              .fontFamily('THFeon')
              .fontColor(this.bubbleHighlightPrimary ?
                $r('app.color.color_key_text') : $r('app.color.color_text_on_accent'))
              .width(this.bubbleTwoW / 2).height(this.bubbleTwoH)
              .backgroundColor(this.bubbleHighlightPrimary ?
                Color.Transparent : $r('app.color.color_accent'))
              .borderRadius({ topLeft: this.bubbleRadius, bottomLeft: this.bubbleRadius })
              .textAlign(TextAlign.Center)

            Text(this.bubblePrimary)
              .fontSize(24).fontWeight(FontWeight.Bold)
              .fontFamily('THFeon')
              .fontColor(this.bubbleHighlightPrimary ?
                $r('app.color.color_text_on_accent') : $r('app.color.color_key_text'))
              .width(this.bubbleTwoW / 2).height(this.bubbleTwoH)
              .backgroundColor(this.bubbleHighlightPrimary ?
                $r('app.color.color_accent') : Color.Transparent)
              .borderRadius({ topRight: this.bubbleRadius, bottomRight: this.bubbleRadius })
              .textAlign(TextAlign.Center)
          }
          .width(this.bubbleTwoW).height(this.bubbleTwoH)
          .borderRadius(this.bubbleRadius)
          .backgroundColor($r('app.color.color_bg_card'))
          .shadow({ radius: 12, color: '#40000000', offsetX: 0, offsetY: 3 })
          .position({ x: this.bubbleCenterX - this.bubbleTwoW / 2, y: this.bubbleTop })
        } else {
          // 单字模式 (Phase A/B)
          Text(this.bubbleShowSub && this.bubbleSub.length > 0 ?
            this.bubbleSub : this.bubblePrimary)
            .fontSize(28).fontWeight(FontWeight.Bold)
            .fontFamily('THFeon')
            .fontColor($r('app.color.color_key_text'))
            .width(this.bubbleW).height(this.bubbleH)
            .textAlign(TextAlign.Center)
            .borderRadius(this.bubbleRadius)
            .backgroundColor($r('app.color.color_bg_card'))
            .shadow({ radius: 12, color: '#40000000', offsetX: 0, offsetY: 3 })
            .position({ x: this.bubbleCenterX - this.bubbleW / 2, y: this.bubbleTop })
        }
      }
    }
    .width('100%').height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.stackGlobalX = newArea.globalPosition.x as number;
      this.stackGlobalY = newArea.globalPosition.y as number;
      if (newArea.height) {
        this.stackAreaHeight = newArea.height as number;
        this.computeKeyDimensions(newArea.height as number);
      }
    })
  }

  // ========== 工具栏层: 收起状态 — < + ↓ ==========
  @Builder
  buildCollapsedLayer() {
    Row() {
      Button() {
        Text('<')
          .fontSize(22).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .width(this.keyHeight).height(this.keyHeight).padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        this.getUIContext().animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
          this.isArrowRotated = true;
          this.toolbarLayer = ToolbarLayer.EXPANDED;
        });
      })
      .gesture(
        LongPressGesture({ repeat: false, duration: 500 })
          .onAction(() => {
            this.playHaptic();
            this.showModeMenu = true;
          })
      )

      Blank()

      Button('↓')
        .width(this.toolbarBtnH + 8).height(this.toolbarBtnH).fontSize(this.toolbarIcon).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => { hideKeyboard(); })
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 工具栏层: 展开状态 — > + 撤 重 介 粘 颜 + ↓ ==========
  @Builder
  buildExpandedLayer() {
    Row() {
      Button() {
        Text('<')
          .fontSize(22).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_secondary'))
          .rotate({ angle: this.isArrowRotated ? 180 : 0, centerX: '50%', centerY: '50%' })
      }
      .width(this.keyHeight).height(this.keyHeight)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        this.getUIContext().animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
          this.isArrowRotated = false;
          this.toolbarLayer = ToolbarLayer.COLLAPSED;
        });
      })
      .gesture(
        LongPressGesture({ repeat: false, duration: 500 })
          .onAction(() => {
            this.playHaptic();
            this.showModeMenu = true;
          })
      )
      .padding(0)

      Row() {
        Button('撤').fontSize(this.toolbarText).fontColor($r('app.color.color_text_secondary'))
          .layoutWeight(1).height(this.toolbarBtnH).backgroundColor(Color.Transparent)
          .borderRadius(4).padding(0)
          .onClick(() => { this.playHaptic(); })

        Button('重').fontSize(this.toolbarText).fontColor($r('app.color.color_text_secondary'))
          .layoutWeight(1).height(this.toolbarBtnH).backgroundColor(Color.Transparent)
          .borderRadius(4).padding(0)
          .onClick(() => { this.playHaptic(); })

        Button('介').fontSize(this.toolbarText).fontColor($r('app.color.color_text_secondary'))
          .layoutWeight(1).height(this.toolbarBtnH).backgroundColor(Color.Transparent)
          .borderRadius(4).padding(0)
          .onClick(() => { this.playHaptic(); })

        Button('粘').fontSize(this.toolbarText).fontColor($r('app.color.color_text_secondary'))
          .layoutWeight(1).height(this.toolbarBtnH).backgroundColor(Color.Transparent)
          .borderRadius(4).padding(0)
          .onClick(() => {
            this.playHaptic();
            this.getUIContext().animateTo({ duration: 200 }, () => {
              this.toolbarLayer = ToolbarLayer.CLIPBOARD;
            });
          })

        Button('余').fontSize(this.toolbarText).fontColor($r('app.color.color_text_secondary'))
          .layoutWeight(1).height(this.toolbarBtnH).backgroundColor(Color.Transparent)
          .borderRadius(4).padding(0)
          .onClick(() => {
            this.playHaptic();
            this.showModeMenu = true;
          })
      }
      .layoutWeight(1).height('100%')
      .animation({ duration: 250, curve: Curve.EaseOut })
      .transition({
        type: TransitionType.Insert,
        translate: { x: -60 },
        opacity: 0
      })

      Button('↓')
        .width(this.toolbarBtnH + 8).height(this.toolbarBtnH).fontSize(this.toolbarIcon).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => {
          this.getUIContext().animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
            this.isArrowRotated = false;
            this.toolbarLayer = ToolbarLayer.COLLAPSED;
          });
          hideKeyboard();
        })
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 工具栏层: 中文输入候选 — 编码 + 候选字 + ↓ ==========
  @Builder
  buildCandidateLayer() {
    Row() {
      if (this.codeBuffer.length > 0) {
        Text(this.codeBuffer)
          .fontSize(this.toolbarText + 1).fontColor($r('app.color.color_accent')).fontWeight(FontWeight.Medium)
          .decoration({ type: TextDecorationType.Underline, color: $r('app.color.color_accent') })
          .width(90).padding({ left: 6, right: 2 })
        Text('│')
          .fontSize(14).fontColor($r('app.color.color_separator')).padding({ right: 4 })
      } else {
        Text('  ').width(90).padding({ left: 6, right: 2 })
      }

      Scroll() {
        Row() {
          ForEach(this.candidates, (ch: string, idx: number) => {
            Text(this.getCandidateSelectLabel(idx))
              .fontSize(this.subFont).fontColor($r('app.color.color_text_light')).margin({ right: 1 })
            Text(ch)
              .fontSize(this.keyFont).fontColor($r('app.color.color_candidate_text'))
              .fontFamily('THFeon')
              .padding({ left: 4, right: 10, top: 3, bottom: 3 })
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) { this.playHaptic(); }
              })
              .onClick(() => { inputSelectCandidate(ch); })
          }, (ch: string, idx: number) => `${ch}_${idx}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Button('↓')
        .width(this.toolbarBtnH + 8).height(this.toolbarBtnH).fontSize(this.toolbarIcon).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => { hideKeyboard(); })
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_candidate'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 工具栏层: 粘贴板 — ← + 清空 + ↓ ==========
  @Builder
  buildClipboardLayer() {
    Row() {
      Button('←')
        .width(this.toolbarBtnH + 12).height(this.toolbarBtnH).fontSize(this.toolbarIcon + 2).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => {
          this.getUIContext().animateTo({ duration: 200 }, () => {
            this.toolbarLayer = ToolbarLayer.COLLAPSED;
          });
        })

      Button('清空')
        .layoutWeight(1).height(this.toolbarBtnH - 4).fontSize(13)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .borderRadius(5)
        .onClick(() => {
          this.playHaptic();
          clearClipboardHistory();
        })

      Button('↓')
        .width(this.toolbarBtnH + 8).height(this.toolbarBtnH).fontSize(this.toolbarIcon).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => { hideKeyboard(); })
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 输入框默认收起位置: 粘贴板新内容一键粘贴行 (顶替工具栏那一行) ==========
  // 不要内容预览（缓存滞后、预上屏两步确认均被真机否决）：就是一个好按的"粘贴"键，
  // 单击经 10s 临时授权读系统当前真实剪贴板直接上屏，一步到位；× 关闭本行一次性提示。
  // 必须是 PasteButton 安全控件：普通组件的点击拿不到剪贴板读取授权。
  @Builder
  buildClipboardPreviewInline() {
    Row() {
      // 安全控件不支持 layoutWeight，用外层普通 Row 吃权重、PasteButton 内填 100%
      Row() {
        PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
          .width('100%')
          .height(this.toolbarBtnH)
          .fontSize(this.toolbarText)
          .fontColor($r('app.color.color_text_on_accent'))
          .backgroundColor($r('app.color.color_accent'))
          .borderRadius(this.toolbarBtnH / 2)
          .padding(0)
          .onClick((event: ClickEvent, result: PasteButtonOnClickResult) => {
            this.handlePreviewPasteButtonResult(result);
          })
      }
      .layoutWeight(1)
      .padding({ right: 6 })

      Text('×')
        .fontSize(22)
        .fontColor($r('app.color.color_text_tertiary'))
        .width(this.toolbarBtnH + 4)
        .height('100%')
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.playHaptic();
          this.dismissClipboardPreview();
        })
    }
    .width('100%').height(this.keyHeight)
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
    .padding({ left: 12, right: 6 })
  }

  // ========== 工具栏层: 符号面板 — 8 个分类图标（与参考布局一致，无返回/收起键） ==========
  @Builder
  buildSymbolLayer() {
    Row() {
      ForEach(SYMBOL_KEYBOARD, (category: SymbolCategory, idx: number) => {
        Button(category.name)
          .layoutWeight(1)
          .height(this.toolbarBtnH)
          .fontSize(idx === 0 ? this.keyFont : this.toolbarText)
          .fontWeight(this.symbolCategoryIndex === idx ? FontWeight.Bold : FontWeight.Regular)
          .padding(0)
          .fontColor(this.symbolCategoryIndex === idx ?
            $r('app.color.color_text_primary') : $r('app.color.color_text_tertiary'))
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.selectSymbolCategory(idx);
            this.playHaptic();
          })
      }, (category: SymbolCategory, idx: number) => `${idx}_${category.name}`)
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 工具栏层: 英文模式 — EN + English + ↓ ==========
  @Builder
  buildEnglishLayer() {
    Row() {
      Text('EN')
        .fontSize(this.subFont).fontColor($r('app.color.color_text_on_accent'))
        .backgroundColor($r('app.color.color_accent')).borderRadius(3)
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })

      Text('English')
        .fontSize(this.toolbarText).fontColor($r('app.color.color_text_tertiary'))
        .padding({ left: 6 })

      Blank()

      Button('↓')
        .width(this.toolbarBtnH + 8).height(this.toolbarBtnH).fontSize(this.toolbarIcon).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => { hideKeyboard(); })
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 工具栏层: 模式切换菜单 — ← + 虎单/虎词/拼音 + ↓ ==========
  @Builder
  buildModeMenuLayer() {
    Row() {
      Button('←')
        .width(this.toolbarBtnH + 12).height(this.toolbarBtnH).fontSize(this.toolbarIcon + 2).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => { this.showModeMenu = false; })

      Button('虎单')
        .fontSize(this.barFont)
        .fontColor(this.currentMode === 'tiger' ? $r('app.color.color_text_on_accent') : $r('app.color.color_text_secondary'))
        .backgroundColor(this.currentMode === 'tiger' ? $r('app.color.color_accent') : Color.Transparent)
        .borderRadius(6).height(this.toolbarBtnH).layoutWeight(1)
        .onClick(() => { useTigerTable(); this.currentMode = 'tiger'; inputClear(); this.showModeMenu = false; })

      Button('虎词')
        .fontSize(this.barFont)
        .fontColor(this.currentMode === 'tigress' ? $r('app.color.color_text_on_accent') : $r('app.color.color_text_secondary'))
        .backgroundColor(this.currentMode === 'tigress' ? $r('app.color.color_accent') : Color.Transparent)
        .borderRadius(6).height(this.toolbarBtnH).layoutWeight(1)
        .onClick(() => { useTigressTable(); this.currentMode = 'tigress'; inputClear(); this.showModeMenu = false; })

      Button('拼音')
        .fontSize(this.barFont)
        .fontColor(this.currentMode === 'pinyin' ? $r('app.color.color_text_on_accent') : $r('app.color.color_text_secondary'))
        .backgroundColor(this.currentMode === 'pinyin' ? $r('app.color.color_accent') : Color.Transparent)
        .borderRadius(6).height(this.toolbarBtnH).layoutWeight(1)
        .onClick(() => { usePinyinTable(); this.currentMode = 'pinyin'; inputClear(); this.showModeMenu = false; })

      Button('↓')
        .width(this.toolbarBtnH + 8).height(this.toolbarBtnH).fontSize(this.toolbarIcon).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => { hideKeyboard(); })
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 键盘面板: 粘贴板历史列表 ==========
  @Builder
  buildClipboardPanel() {
    Column() {
      // 最新一条包含短信验证码时提供一键填入（应用内置 IME 无短信读取权限，走剪贴板识别）
      if (this.getLatestVerifyCode().length > 0) {
        Button(`验证码 ${this.getLatestVerifyCode()} · 点击填入`)
          .width('100%').height(this.toolbarBtnH + 4)
          .fontSize(14)
          .fontColor($r('app.color.color_text_on_accent'))
          .backgroundColor($r('app.color.color_accent'))
          .borderRadius(this.radiusSize)
          .margin({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick(() => {
            inputDirectText(this.getLatestVerifyCode());
            this.playHaptic();
            this.getUIContext().animateTo({ duration: 200 }, () => {
              this.toolbarLayer = this.englishMode ? ToolbarLayer.ENGLISH : ToolbarLayer.COLLAPSED;
            });
          })
      }

      if (this.clipboardItems.length === 0) {
        Column({ space: 16 }) {
          Text('暂无粘贴记录')
            .fontSize(14).fontColor($r('app.color.color_text_tertiary'))
          Text('复制内容后，点击键盘上的 📋 提示条粘贴，内容会自动记录到这里')
            .fontSize(12).fontColor($r('app.color.color_text_tertiary'))
            .padding({ left: 24, right: 24 })
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      } else {
        List() {
          ForEach(this.clipboardItems, (item: ClipboardItem, idx: number) => {
            ListItem() {
              Row() {
                Text(this.previewText(item.text))
                  .fontSize(15)
                  .fontColor($r('app.color.color_key_text'))
                  .fontFamily('THFeon')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .lineHeight(20)
                  .layoutWeight(1)
                  .padding({ right: 8 })

                Button('×')
                  .width(this.toolbarBtnH - 8).height(this.toolbarBtnH - 8).padding(0)
                  .fontSize(18).fontColor($r('app.color.color_text_tertiary'))
                  .backgroundColor(Color.Transparent)
                  .onClick(() => {
                    removeClipboardItem(item);
                    this.playHaptic();
                  })
              }
              .width('100%')
              .padding({ left: 14, right: 10, top: 10, bottom: 10 })
              .alignItems(VerticalAlign.Top)
              .backgroundColor($r('app.color.color_bg_card'))
              .borderRadius(this.radiusSize)
              .margin({ left: 6, right: 6, top: 3, bottom: 3 })
              .onClick(() => {
                inputDirectText(item.text);
                this.playHaptic();
                this.getUIContext().animateTo({ duration: 200 }, () => {
                  this.toolbarLayer = this.englishMode ? ToolbarLayer.ENGLISH : ToolbarLayer.COLLAPSED;
                });
              })
            }
          }, (item: ClipboardItem, idx: number) => `${idx}_${item.text.length}_${item.text.substring(0, 16)}`)
        }
        .width('100%')
        .constraintSize({ maxHeight: this.getClipboardMaxHeight() })
        .listDirection(Axis.Vertical)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .padding({ top: 4, bottom: 4 })
      }
    }
    .width('100%')
    .padding({ left: 2, right: 2, bottom: this.bottomPadding })
  }

  /** 最新一条粘贴记录中识别出的短信验证码（无则返回空串） */
  private getLatestVerifyCode(): string {
    if (this.clipboardItems.length === 0) {
      return '';
    }
    return extractVerifyCode(this.clipboardItems[0].text);
  }

  /** 取粘贴记录的预览文本（去除换行便于两行省略号显示） */
  private previewText(text: string): string {
    return text.replace(/\r\n|\r|\n/g, ' ');
  }

  // ========== 面板底栏（符号/数字共用）：数据驱动，键高与主键盘严格一致 ==========
  /** 符号面板底栏键位（ABC | , | 12/34 | 空格 | . | 回车） */
  private symbolBarKeys(): BarKeyDef[] {
    return [
      {
        label: 'ABC', weight: 1.5, kind: 'bar',
        onTap: () => {
          this.playHaptic();
          this.toolbarLayer = this.englishMode ? ToolbarLayer.ENGLISH : ToolbarLayer.COLLAPSED;
        }
      },
      {
        label: ',', weight: 1, kind: 'bar',
        onTap: () => {
          inputDirectText(',');
          this.playHaptic();
        }
      },
      {
        label: '12\n34', weight: 1, kind: 'bar',
        onTap: () => {
          this.playHaptic();
          this.toolbarLayer = ToolbarLayer.NUMPAD;
        }
      },
      {
        label: '', weight: 4, kind: 'card',
        onTap: () => {
          this.keepPanelLayer(() => {
            if (this.englishMode) inputEnglishSpace();
            else inputSpaceOrCommit();
          }, ToolbarLayer.SYMBOL);
          this.playHaptic();
        }
      },
      {
        label: '.', weight: 1, kind: 'bar',
        onTap: () => {
          inputDirectText('.');
          this.playHaptic();
        }
      },
      {
        label: '⏎', weight: 1.5, kind: 'accent',
        onTap: () => {
          this.playHaptic();
          this.keepPanelLayer(() => {
            if (this.englishMode) inputEnglishReturn();
            else inputReturn();
          }, ToolbarLayer.SYMBOL);
        }
      }
    ];
  }

  /** 数字面板底栏键位（ABC | , | !?# | 0 | = | . | 回车） */
  private numpadBarKeys(): BarKeyDef[] {
    return [
      {
        label: 'ABC', weight: 1.5, kind: 'bar',
        onTap: () => {
          this.playHaptic();
          this.toolbarLayer = this.englishMode ? ToolbarLayer.ENGLISH : ToolbarLayer.COLLAPSED;
        }
      },
      {
        label: ',', weight: 1, kind: 'bar',
        onTap: () => {
          inputDirectText(',');
          this.playHaptic();
        }
      },
      {
        label: '!?#', weight: 1, kind: 'bar',
        onTap: () => {
          this.playHaptic();
          this.toolbarLayer = ToolbarLayer.SYMBOL;
        }
      },
      {
        label: '0', weight: 1.3, kind: 'card', digit: true,
        onTap: () => {
          inputDirectText('0');
          this.playHaptic();
        }
      },
      {
        label: '=', weight: 1, kind: 'bar',
        onTap: () => {
          inputDirectText('=');
          this.playHaptic();
        }
      },
      {
        label: '.', weight: 1, kind: 'bar',
        onTap: () => {
          inputDirectText('.');
          this.playHaptic();
        }
      },
      {
        label: '⏎', weight: 1.5, kind: 'accent',
        onTap: () => {
          this.playHaptic();
          this.keepPanelLayer(() => {
            if (this.englishMode) inputEnglishReturn();
            else inputReturn();
          }, ToolbarLayer.NUMPAD);
        }
      }
    ];
  }

  /** 符号面板底栏间隙用符号预算的行距，其余面板（数字/主键盘）用主预算（Builder 内经 this 读 @State，可追踪） */
  private bottomBarGap(): number {
    return this.toolbarLayer === ToolbarLayer.SYMBOL ? this.symGapSize : this.gapSize;
  }

  /** 面板底栏（符号/数字共用）：数据驱动，键高与主键盘严格一致 */
  @Builder
  panelBottomBar(keys: BarKeyDef[]) {
    KeyRow({ gap: this.bottomBarGap(), hPad: 6 }) {
      ForEach(keys, (k: BarKeyDef) => {
        this.barKeyButton(k)
      }, (k: BarKeyDef, idx: number) => `${idx}_${k.label}_${k.kind}`)
    }
  }

  @Builder
  barKeyButton(k: BarKeyDef) {
    Button() {
      if (k.label.indexOf('\n') >= 0) {
        Column() {
          ForEach(k.label.split('\n'), (line: string) => {
            Text(line).fontSize(this.barFont).fontColor(
              k.kind === 'accent' ? $r('app.color.color_text_on_accent') : $r('app.color.color_key_text_func'))
          }, (line: string, i: number) => `${i}`)
        }
        .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      } else {
        Text(k.label).fontSize(k.digit ? Math.floor(this.keyHeight * 0.5) : this.funcFont).fontColor(
          k.kind === 'card' ? $r('app.color.color_key_text') :
          k.kind === 'accent' ? $r('app.color.color_text_on_accent') : $r('app.color.color_key_text_func'))
      }
    }
    .layoutWeight(k.weight).height(this.keyHeight).padding(0)
    .backgroundColor(k.kind === 'card' ? $r('app.color.color_bg_card') :
      k.kind === 'accent' ? $r('app.color.color_accent') : $r('app.color.color_bg_key_bar'))
    .borderRadius(this.radiusSize).margin({ left: this.bottomBarGap() / 2, right: this.bottomBarGap() / 2 })
    .stateStyles({ pressed: { backgroundColor: k.kind === 'card' ? '#e3e3e3' : k.kind === 'accent' ? '#3a73ae' : '#c8c8c8' } })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.playHaptic(); }
    })
    .onClick(() => { k.onTap(); })
  }

  // ========== 键盘面板: 符号选择（10 列网格 + 分页进度条 + 底栏，布局对齐参考截图） ==========
  @Builder
  buildSymbolPanel() {
    Column() {
      // 符号键区: 3 行经 KeyRow（行距唯一产生点），整区左右滑动翻页
      Column() {
        KeyRow({ gap: this.symGapSize, hPad: 0 }) {
          ForEach(this.getSymbolRow(0), (item: string, idx: number) => {
            this.panelKeyButton(item, 1, false, false, () => {
              inputDirectText(item);
              this.playHaptic();
            })
          }, (item: string, idx: number) => `${item}_${idx}`)
        }

        KeyRow({ gap: this.symGapSize, hPad: 0 }) {
          ForEach(this.getSymbolRow(1), (item: string, idx: number) => {
            this.panelKeyButton(item, 1, false, false, () => {
              inputDirectText(item);
              this.playHaptic();
            })
          }, (item: string, idx: number) => `${item}_${idx}`)
        }

        // 行3: 8 个符号键 + 占 2 份宽度的退格键
        KeyRow({ gap: this.symGapSize, hPad: 0 }) {
          ForEach(this.getSymbolRow(2), (item: string, idx: number) => {
            this.panelKeyButton(item, 1, false, false, () => {
              inputDirectText(item);
              this.playHaptic();
            })
          }, (item: string, idx: number) => `${item}_${idx}`)
          Button('⌫')
            .layoutWeight(2).height(this.keyHeight)
            .fontSize(18)
            .fontColor($r('app.color.color_key_text_func'))
            .backgroundColor($r('app.color.color_bg_key_func'))
            .stateStyles({ pressed: { backgroundColor: '#cfcfcf' } })
            .borderRadius(this.radiusSize)
            .margin({ left: this.symGapSize / 2, right: this.symGapSize / 2 })
            .onClick(() => {
              this.playHaptic();
              this.keepPanelLayer(() => {
                if (this.englishMode) inputEnglishBackspace();
                else inputBackspace();
              }, ToolbarLayer.SYMBOL);
            })
        }
      }
      .width('100%')
      .padding({ left: this.symGapSize, right: this.symGapSize })
      .gesture(
        SwipeGesture({ direction: SwipeDirection.Horizontal })
          .onAction((event: GestureEvent) => {
            // angle: x 轴正向(右滑)为 0°，逆时针增大；左滑 ≈ ±180°
            if (Math.abs(event.angle) > 135) {
              this.flipSymbolPage(true);
            } else if (Math.abs(event.angle) < 45) {
              this.flipSymbolPage(false);
            }
          })
      )

      // 分页进度条（深色段 = 当前页，点按跳转；extras=3 就是这条的净高，不加垂直 padding）
      KeyRow({ gap: this.symGapSize, hPad: 8 }) {
        Row({ space: 4 }) {
          ForEach(this.getPageIndicatorArray(), (i: number) => {
            Row()
              .layoutWeight(1)
              .height(3)
              .borderRadius(2)
              .backgroundColor(i === this.symbolPageIndex ?
                $r('app.color.color_text_primary') : $r('app.color.color_separator'))
              .onClick(() => {
                this.symbolPageIndex = i;
                this.playHaptic();
              })
          }, (i: number) => `${i}`)
        }
        .width('100%')
      }

      // 底栏: ABC | , | 12/34 | 空格 | . | 回车
      this.panelBottomBar(this.symbolBarKeys())
    }
    .width('100%')
    .padding({ left: 2, right: 2, bottom: this.symBottomPadding })
  }

  // ========== 键盘面板: 竖向数字键盘（底栏 12/34 进入，保持状态直到按 ABC） ==========
  @Builder
  buildNumpadPanel() {
    Column() {
      // 数字键区: 3 行 × 5 列，经 KeyRow（行距唯一产生点）
      Column() {
        KeyRow({ gap: this.gapSize, hPad: 0 }) {
          ForEach(this.getNumpadRow(0), (item: string, idx: number) => {
            this.numpadKeyButton(item)
          }, (item: string, idx: number) => `${item}_${idx}`)
        }

        KeyRow({ gap: this.gapSize, hPad: 0 }) {
          ForEach(this.getNumpadRow(1), (item: string, idx: number) => {
            this.numpadKeyButton(item)
          }, (item: string, idx: number) => `${item}_${idx}`)
        }

        KeyRow({ gap: this.gapSize, hPad: 0 }) {
          ForEach(this.getNumpadRow(2), (item: string, idx: number) => {
            this.numpadKeyButton(item)
          }, (item: string, idx: number) => `${item}_${idx}`)
        }
      }
      .width('100%')
      .padding({ left: this.gapSize, right: this.gapSize })

      // 底栏: ABC | , | !?# | 0 | = | . | 回车
      this.panelBottomBar(this.numpadBarKeys())
    }
    .width('100%')
    .padding({ left: 2, right: 2, bottom: this.bottomPadding })
  }

  private isNumpadDigit(item: string): boolean {
    return item.length === 1 && item.charCodeAt(0) >= 48 && item.charCodeAt(0) <= 57;
  }

  private handleNumpadKey(item: string): void {
    this.playHaptic();
    if (item === '⌫') {
      this.keepPanelLayer(() => {
        if (this.englishMode) inputEnglishBackspace();
        else inputBackspace();
      }, ToolbarLayer.NUMPAD);
      return;
    }
    if (item === '␣') {
      inputDirectText(' ');
      return;
    }
    inputDirectText(item);
  }

  /**
   * 数字键盘按键: 数字大字号（0.5×键高）、运算/空格键白底灰字、⌫ func 灰底——与合并前视觉完全一致。
   * 字号在内部经 this 读取 @State 计算（@Builder 多参数按值传递，参数里不得塞 keyHeight 的派生值）。
   */
  @Builder
  numpadKeyButton(item: string) {
    Button(item)
      .layoutWeight(1).height(this.keyHeight)
      .fontSize(this.isNumpadDigit(item) ? Math.floor(this.keyHeight * 0.5) : this.funcFont)
      .fontColor(this.isNumpadDigit(item) ?
        $r('app.color.color_key_text') : $r('app.color.color_key_text_func'))
      .fontWeight(this.isNumpadDigit(item) ? FontWeight.Medium : FontWeight.Regular)
      .backgroundColor(item === '⌫' ?
        $r('app.color.color_bg_key_func') : $r('app.color.color_bg_card'))
      .borderRadius(this.radiusSize)
      .margin({ left: this.gapSize / 2, right: this.gapSize / 2 })
      .stateStyles({ pressed: { backgroundColor: item === '⌫' ? '#cfcfcf' : '#e3e3e3' } })
      .onClick(() => {
        this.handleNumpadKey(item);
      })
  }

  /**
   * 符号面板按键: 白底黑字，与主键盘字母键同写法（普通 Button + 固定键高）。
   * 字号在内部经 this 读取 @State 计算——@Builder 多参数按值传递不会随状态刷新，参数里不得塞 keyHeight 的派生值。
   */
  @Builder
  panelKeyButton(label: string, weight: number, isFunc: boolean, digitLarge: boolean, onTap: () => void) {
    Button() {
      Text(label)
        .fontSize(isFunc ? this.funcFont : digitLarge ? Math.floor(this.keyHeight * 0.5) : this.getSymbolFontSize(label))
        .fontFamily('THFeon')
        .fontColor(isFunc ? $r('app.color.color_key_text_func') : $r('app.color.color_key_text'))
        .textAlign(TextAlign.Center)
        .maxLines(1)
    }
    .layoutWeight(weight).height(this.keyHeight)
    .backgroundColor(isFunc ? $r('app.color.color_bg_key_func') : $r('app.color.color_bg_card'))
    .borderRadius(this.radiusSize)
    .margin({ left: this.symGapSize / 2, right: this.symGapSize / 2 })
    .stateStyles({ pressed: { backgroundColor: isFunc ? '#cfcfcf' : '#e3e3e3' } })
    .onClick(() => { onTap(); })
  }

  /** 取当前符号页的第 rowIdx 行（行1/行2 各 10 键，行3 最多 8 键） */
  private getSymbolRow(rowIdx: number): string[] {
    const page = this.getCurrentSymbolPage();
    const start = rowIdx * 10;
    const end = rowIdx === 2 ? Math.min(start + 8, page.length) : Math.min(start + 10, page.length);
    if (start >= page.length) {
      return [];
    }
    return page.slice(start, end);
  }

  /** 取数字键盘网格的第 rowIdx 行（每行 5 键） */
  private getNumpadRow(rowIdx: number): string[] {
    const start = rowIdx * 5;
    return NUMPAD_GRID.slice(start, start + 5);
  }

  private getPageIndicatorArray(): number[] {
    const count = this.getCurrentSymbolPageCount();
    const arr: number[] = [];
    for (let i = 0; i < count; i++) {
      arr.push(i);
    }
    return arr;
  }

  /** 粘贴板列表最大高度：面板总高 - 工具栏 - 底部留白，防止列表底端伸进系统条区域 */
  private getClipboardMaxHeight(): number {
    const reserved = this.keyHeight + this.bottomPadding;
    if (this.stackAreaHeight <= reserved) {
      return 300;
    }
    return this.stackAreaHeight - reserved;
  }

  // ========== 工具栏层: 颜文字 — ← + 标题 + ↓ ==========
  @Builder
  buildEmojiLayer() {
    Row() {
      Button('←')
        .width(this.toolbarBtnH + 12).height(this.toolbarBtnH).fontSize(this.toolbarIcon + 2).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => {
          this.getUIContext().animateTo({ duration: 200 }, () => {
            this.toolbarLayer = ToolbarLayer.COLLAPSED;
          });
        })

      Text('颜文字')
        .fontSize(this.toolbarText).fontColor($r('app.color.color_text_secondary'))
        .layoutWeight(1).textAlign(TextAlign.Center)

      Button('↓')
        .width(this.toolbarBtnH + 8).height(this.toolbarBtnH).fontSize(this.toolbarIcon).padding(0)
        .fontColor($r('app.color.color_text_secondary')).backgroundColor(Color.Transparent)
        .onClick(() => { hideKeyboard(); })
    }
    .width('100%').height(this.keyHeight).padding({ left: 6, right: 6 })
    .backgroundColor($r('app.color.color_bg_toolbar'))
    .alignItems(VerticalAlign.Center)
  }

  // ========== 键盘面板: 颜文字选择 ==========
  @Builder
  buildEmojiPanel() {
    Column() {
      Grid() {
        ForEach(KAOMOJI_LIST, (item: string) => {
          GridItem() {
            Button() {
              Text(item)
                .fontSize(this.getKaomojiFontSize(item))
                .fontColor($r('app.color.color_key_text'))
                .fontFamily('TigerEmoji')
                .textAlign(TextAlign.Center)
                .maxLines(1)
            }
              .width('100%').height(Math.floor(this.keyHeight * 0.85))
              .backgroundColor($r('app.color.color_bg_card'))
              .borderRadius(this.radiusSize)
              .padding(0)
              .onClick(() => {
                inputDirectText(item);
                this.playHaptic();
              })
          }
        }, (item: string) => item)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .rowsGap(this.gapSize).columnsGap(this.gapSize)
      .width('100%')
      .padding({ left: 6, right: 6 })
    }
    .width('100%')
    .padding({ left: 2, right: 2, bottom: this.bottomPadding })
  }

  // ========== 气泡位置计算 ==========
  private calculateBubblePosition(event: TouchEvent): void {
    const area = event.target.area;
    const keyCenterGlobalX = (area.globalPosition.x as number) + (area.width as number) / 2;
    const keyTopGlobalY = area.globalPosition.y as number;
    this.bubbleCenterX = keyCenterGlobalX - this.stackGlobalX;
    const bubbleHeight = this.bubbleTwoChar ? this.bubbleTwoH : this.bubbleH;
    let top = keyTopGlobalY - this.stackGlobalY - bubbleHeight - this.bubbleGapSize;
    if (top < 2) {
      top = 2;
    }
    this.bubbleTop = top;
  }

  // ========== 长按定时器 ==========
  private startLongPressTimer(): void {
    this.clearLongPressTimer();
    if (this.bubbleSub.length === 0) {
      return;
    }
    this.longPressTimerId = setTimeout(() => {
      if (this.bubbleVisible && this.bubbleSub.length > 0) {
        this.bubbleTwoChar = true;
        this.bubbleHighlightPrimary = false;
        this.suppressClick = true;
        this.bubbleTop = this.bubbleTop - (this.bubbleTwoH - this.bubbleH);
      }
    }, LONG_PRESS_MS);
  }

  private clearLongPressTimer(): void {
    if (this.longPressTimerId !== -1) {
      clearTimeout(this.longPressTimerId);
      this.longPressTimerId = -1;
    }
  }

  // ========== 气泡显隐 ==========
  private hideBubble(): void {
    this.bubbleVisible = false;
    this.bubbleShowSub = false;
    this.bubbleTwoChar = false;
    this.bubbleHighlightPrimary = false;
  }

  // ========== 大写键三态 ==========
  // OFF → 单击 ONCE（输一个大写自动回退）；ONCE 且 300ms 内再点 → LOCKED；
  // LOCKED（或 ONCE 窗口已过）再点 → OFF。中英文一致。
  private cycleShift(): void {
    if (this.shiftWindowTimer !== -1) {
      clearTimeout(this.shiftWindowTimer);
      this.shiftWindowTimer = -1;
    }
    if (this.shiftMode === ShiftMode.OFF) {
      // 中文态保留旧行为：shift 先把编码原样上屏，再进入临时大写
      if (!this.englishMode) {
        inputCommitRaw();
      }
      this.shiftMode = ShiftMode.ONCE;
      this.shiftWindowTimer = setTimeout(() => {
        this.shiftWindowTimer = -1;
      }, SHIFT_DOUBLE_TAP_MS);
    } else if (this.shiftMode === ShiftMode.ONCE && this.shiftWindowTimer !== -1) {
      this.shiftMode = ShiftMode.LOCKED;
    } else if (this.shiftMode === ShiftMode.ONCE) {
      // 双击窗口已过：视为一次新的单击
      this.shiftMode = ShiftMode.ONCE;
      this.shiftWindowTimer = setTimeout(() => {
        this.shiftWindowTimer = -1;
      }, SHIFT_DOUBLE_TAP_MS);
    } else {
      this.shiftMode = ShiftMode.OFF;
    }
  }

  private resetShift(): void {
    if (this.shiftWindowTimer !== -1) {
      clearTimeout(this.shiftWindowTimer);
      this.shiftWindowTimer = -1;
    }
    this.shiftMode = ShiftMode.OFF;
  }

  /** 大写激活时：中文有编码先上屏原码，然后大写字母直接上屏（不走码表） */
  private inputShiftedLetter(code: string): void {
    if (!this.englishMode && this.codeBuffer.length > 0) {
      inputCommitRaw();
    }
    inputDirectText(code.toUpperCase());
    if (this.shiftMode === ShiftMode.ONCE) {
      this.resetShift();
    }
  }

  private isShiftActive(): boolean {
    return this.shiftMode !== ShiftMode.OFF;
  }

  // ========== 字符上屏 ==========
  private dispatchPrimary(key: KeyDef): void {
    if (this.isShiftActive()) {
      this.inputShiftedLetter(key.code);
      return;
    }
    if (this.englishMode) {
      inputEnglishLetter(key.code);
    } else {
      inputLetter(key.code);
    }
  }

  private dispatchSub(key: KeyDef): void {
    resolveAndInputSubSymbol(key.label, key.sub);
  }

  /** 字母键显示：大写激活时显示大写 */
  private getKeyLabel(key: KeyDef): string {
    if (key.isFunc || this.shiftMode === ShiftMode.OFF) {
      return key.label;
    }
    return key.label.toUpperCase();
  }

  /** 功能键显示：锁定大写时 shift 显示 ⇪ */
  private getFuncKeyLabel(key: KeyDef): string {
    if (key.label === '⇧' && this.shiftMode === ShiftMode.LOCKED) {
      return '⇪';
    }
    return key.label;
  }

  private getFuncKeyColor(key: KeyDef): ResourceColor {
    if (key.label === '⇧' && this.isShiftActive()) {
      return $r('app.color.color_text_on_accent');
    }
    return $r('app.color.color_key_text_func');
  }

  private getFuncKeyBg(key: KeyDef): ResourceColor {
    if (key.label === '⇧' && this.isShiftActive()) {
      return $r('app.color.color_accent');
    }
    return key.isFunc ? $r('app.color.color_bg_key_func') : $r('app.color.color_bg_card');
  }

  /** 返回当前模式下的副键显示文本（读取 @State，ArkTS 可追踪依赖） */
  private getSubDisplay(key: KeyDef): string {
    if (this.englishMode) {
      if (key.label === 'm') return '/';
      if (key.label === 'z') return "'";
      if (key.label === 'c') return '"';
      return key.sub;
    }
    // 中文模式
    if (key.label === 'z') return this.singleQuoteOpen ? '’' : '‘';
    if (key.label === 'c') return this.doubleQuoteOpen ? '”' : '“';
    if (key.label === 'k') return '（';
    if (key.label === 'l') return '）';
    if (key.label === 'x') return '：';
    if (key.label === 'v') return '？';
    if (key.label === 'b') return '！';
    if (key.label === 'm') return '、';
    return key.sub;
  }

  private getCommaDisplay(): string {
    return this.englishMode ? ',' : '，';
  }

  private getPeriodDisplay(): string {
    return this.englishMode ? '.' : '。';
  }

  private getSpaceDisplay(): string {
    return this.englishMode ? ENGLISH_SPACE_LABEL : CHINESE_SPACE_LABEL;
  }

  private getSymbolFontSize(item: string): number {
    if (item.length > 1) {
      return Math.floor(this.keyHeight * 0.31);
    }
    return Math.floor(this.keyHeight * 0.42);
  }

  private getCurrentSymbolPages(): string[][] {
    if (this.symbolCategoryIndex < 0 || this.symbolCategoryIndex >= SYMBOL_KEYBOARD.length) {
      return SYMBOL_KEYBOARD[0].pages;
    }
    return SYMBOL_KEYBOARD[this.symbolCategoryIndex].pages;
  }

  private getCurrentSymbolPage(): string[] {
    const pages = this.getCurrentSymbolPages();
    if (this.symbolPageIndex < 0 || this.symbolPageIndex >= pages.length) {
      return pages[0];
    }
    return pages[this.symbolPageIndex];
  }

  private getCurrentSymbolPageCount(): number {
    return this.getCurrentSymbolPages().length;
  }

  private selectSymbolCategory(idx: number): void {
    if (idx === this.symbolCategoryIndex) {
      return;
    }
    this.symbolCategoryIndex = idx;
    this.symbolPageIndex = 0;
  }

  private flipSymbolPage(next: boolean): void {
    const count = this.getCurrentSymbolPageCount();
    if (count <= 1) {
      return;
    }
    if (next) {
      this.symbolPageIndex = (this.symbolPageIndex + 1) % count;
    } else {
      this.symbolPageIndex = (this.symbolPageIndex + count - 1) % count;
    }
    this.playHaptic();
  }

  /** 符号/数字面板内的退格、空格、回车会把工具栏层打回 COLLAPSED，这里调用后恢复当前面板层 */
  private keepPanelLayer(action: () => void, layer: ToolbarLayer): void {
    action();
    this.toolbarLayer = layer;
  }

  private getKaomojiFontSize(item: string): number {
    if (item.length > 14) return 9;
    if (item.length > 10) return 10;
    if (item.length > 6) return 12;
    return 14;
  }

  private getCandidateSelectLabel(idx: number): string {
    if (idx === 1) return ';';
    if (idx === 2) return "'";
    return (idx + 1).toString();
  }

  // ========== 字母键触摸处理 (Phase A/B/C) ==========
  private handleLetterTouch(key: KeyDef, event: TouchEvent): void {
    const keyTag = key.label + '_' + key.sub;

    if (event.type === TouchType.Down) {
      if (this.activeKeyTag !== '') {
        return;
      }
      this.playHaptic();
      this.activeKeyTag = keyTag;
      this.suppressClick = false;

      // 设置气泡内容
      this.bubblePrimary = this.getKeyLabel(key);
      this.bubbleSub = this.getSubDisplay(key);
      this.bubbleShowSub = false;
      this.bubbleTwoChar = false;
      this.bubbleHighlightPrimary = false;

      // 记录触摸起始位置
      const touch = event.touches[0];
      this.fingerStartY = touch.y;
      this.fingerStartX = touch.x;

      // 定位气泡
      if (event.target.area && event.target.area.globalPosition) {
        this.calculateBubblePosition(event);
      }
      this.bubbleVisible = true;
      this.startLongPressTimer();

    } else if (event.type === TouchType.Move) {
      if (this.activeKeyTag !== keyTag || !this.bubbleVisible) {
        return;
      }
      const touch = event.touches[0];
      const dy = touch.y - this.fingerStartY;

      if (this.bubbleTwoChar) {
        // Phase C: 左右滑动切换高亮（副键在左，主键在右）
        const dx = touch.x - this.fingerStartX;
        if (dx > 10) {
          this.bubbleHighlightPrimary = true;
        } else if (dx < -10) {
          this.bubbleHighlightPrimary = false;
        }
      } else if (this.bubbleSub.length > 0) {
        // Phase A/B: 下滑显示副键
        if (dy > SWIPE_THRESHOLD) {
          this.bubbleShowSub = true;
          this.suppressClick = true;
        } else if (dy < -SWIPE_THRESHOLD) {
          this.bubbleShowSub = false;
          this.suppressClick = false;
        }
      }

    } else if (event.type === TouchType.Up) {
      if (this.activeKeyTag !== keyTag) {
        return;
      }
      this.clearLongPressTimer();

      if (this.suppressClick && this.bubbleVisible) {
        if (this.bubbleTwoChar) {
          if (this.bubbleHighlightPrimary) {
            this.dispatchPrimary(key);
          } else {
            this.dispatchSub(key);
          }
        } else if (this.bubbleShowSub) {
          this.dispatchSub(key);
        }
      } else {
        this.dispatchPrimary(key);
        this.suppressClick = true;
      }

      this.hideBubble();
      this.activeKeyTag = '';

    } else if (event.type === TouchType.Cancel) {
      if (this.activeKeyTag === keyTag) {
        this.clearLongPressTimer();
        if (!this.suppressClick) {
          this.dispatchPrimary(key);
          this.suppressClick = true;
        }
        this.hideBubble();
        this.activeKeyTag = '';
      }
    }
  }

  // ========== 标点键触摸处理 (仅 Phase A) ==========
  private handlePunctTouch(char: string, event: TouchEvent, onCommit: () => void): void {
    const keyTag = 'punct_' + char;

    if (event.type === TouchType.Down) {
      if (this.activeKeyTag !== '') {
        return;
      }
      this.playHaptic();
      this.activeKeyTag = keyTag;
      this.suppressClick = false;

      this.bubblePrimary = char;
      this.bubbleSub = '';
      this.bubbleShowSub = false;
      this.bubbleTwoChar = false;
      this.bubbleHighlightPrimary = false;

      if (event.target.area && event.target.area.globalPosition) {
        this.calculateBubblePosition(event);
      }
      this.bubbleVisible = true;

    } else if (event.type === TouchType.Move) {
      // 标点无副键，不处理移动

    } else if (event.type === TouchType.Up) {
      if (this.activeKeyTag !== keyTag) {
        return;
      }
      if (!this.suppressClick) {
        onCommit();
        this.suppressClick = true;
      }
      this.hideBubble();
      this.activeKeyTag = '';

    } else if (event.type === TouchType.Cancel) {
      if (this.activeKeyTag === keyTag) {
        if (!this.suppressClick) {
          onCommit();
          this.suppressClick = true;
        }
        this.hideBubble();
        this.activeKeyTag = '';
      }
    }
  }

  // ========== 撤消键长按/滑动处理 ==========
  private handleBackspaceTouch(event: TouchEvent): void {
    const BS_TAG = 'key_backspace';
    const BS_LONG_PRESS_MS = 1000;
    const BS_SWIPE_THRESHOLD = 18;

    if (event.type === TouchType.Down) {
      if (this.activeKeyTag !== '') {
        return;
      }
      this.playHaptic();
      this.activeKeyTag = BS_TAG;
      this.suppressClick = false;
      this.backspaceSwiped = false;
      this.rapidDeleteActive = false;
      const touch = event.touches[0];
      this.backspaceStartY = touch.y;

      // 启动 1 秒长按定时器
      this.backspaceTimer = setTimeout(() => {
        if (this.activeKeyTag !== BS_TAG || this.backspaceSwiped) {
          return;
        }
        this.suppressClick = true;
        // 先清空编码缓冲区
        clearBuffer();
        // 开始快速删除
        this.rapidDeleteActive = true;
        this.rapidDeleteInterval = setInterval(() => {
          if (this.activeKeyTag !== BS_TAG) {
            this.stopRapidDelete();
            return;
          }
          deleteOneChar();
          this.playHaptic();
        }, 100);
      }, BS_LONG_PRESS_MS);

    } else if (event.type === TouchType.Move) {
      if (this.activeKeyTag !== BS_TAG) {
        return;
      }
      const dy = event.touches[0].y - this.backspaceStartY;
      if (dy < -BS_SWIPE_THRESHOLD) {
        if (!this.backspaceSwiped) {
          this.backspaceSwiped = true;
          // 取消长按和快速删除
          this.stopRapidDelete();
          if (this.backspaceTimer !== -1) {
            clearTimeout(this.backspaceTimer);
            this.backspaceTimer = -1;
          }
          // 直接清屏
          clearAllText();
          this.playHaptic();
          this.suppressClick = true;
        }
      }

    } else if (event.type === TouchType.Up) {
      if (this.activeKeyTag !== BS_TAG) {
        return;
      }
      if (this.backspaceTimer !== -1) {
        clearTimeout(this.backspaceTimer);
        this.backspaceTimer = -1;
      }
      this.stopRapidDelete();
      if (!this.suppressClick && !this.backspaceSwiped) {
        if (this.englishMode) inputEnglishBackspace();
        else inputBackspace();
        this.suppressClick = true;
      }
      this.activeKeyTag = '';

    } else if (event.type === TouchType.Cancel) {
      if (this.activeKeyTag === BS_TAG) {
        if (this.backspaceTimer !== -1) {
          clearTimeout(this.backspaceTimer);
          this.backspaceTimer = -1;
        }
        this.stopRapidDelete();
        if (!this.suppressClick && !this.backspaceSwiped) {
          if (this.englishMode) inputEnglishBackspace();
          else inputBackspace();
          this.suppressClick = true;
        }
        this.activeKeyTag = '';
      }
    }
  }

  private stopRapidDelete(): void {
    if (this.rapidDeleteInterval !== -1) {
      clearInterval(this.rapidDeleteInterval);
      this.rapidDeleteInterval = -1;
    }
    this.rapidDeleteActive = false;
  }
}
