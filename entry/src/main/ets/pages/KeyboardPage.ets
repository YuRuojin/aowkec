import {
  KeyboardGeometry, LayoutOptions, DEFAULT_LAYOUT_OPTIONS, DEFAULT_GEO, computeGeometry, px,
  WindowId, KeyboardLayout, PickerKind
} from '../common/LayoutMetrics';
import { getLayoutOptions, loadLayoutOptions, subscribeLayoutOptions } from '../common/LayoutSettings';
import {
  subscribeRefresh, refreshInputState, isEnglishMode, getBuffer, getEditorInputPattern, applyEditorInputPattern
} from '../common/InputState';
import { getTableMode, useTable } from '../common/CodeTable';
import { clearClipboardHistory } from '../common/ClipboardHistory';
import { pickerCategories, pickerDensity, initRecentSymbols } from '../common/Symbols';
import { FONT_ICON, FONT_KEY, FONT_TEXT } from '../common/Fonts';
import { TopBar } from '../keyboard/TopBar';
import { KeyboardWindow } from '../keyboard/KeyboardWindow';
import { PickerWindow } from '../keyboard/PickerWindow';
import { ClipboardWindow } from '../keyboard/ClipboardWindow';
import { TextEditWindow } from '../keyboard/TextEditWindow';
import { ExpandedCandidateWindow } from '../keyboard/ExpandedCandidateWindow';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { inputMethodEngine } from '@kit.IMEKit';

/** 窗口切换动画时长（ms），对应 InputWindowManager 的 TransitionSet 时长 */
const WINDOW_ANIMATION_MS = 100;
/** 最近使用页的分类下标（第 0 个分类） */
const RECENT_CATEGORY = 0;
/** 符号选择器默认打开最近使用之后的第 1 个分类 */
const SYMBOL_DEFAULT_CATEGORY = 1;

/** 上次使用的符号布局：?123 键回到这个布局 */
type SymbolLayout = 'symbol' | 'number';

/**
 * 输入法面板页面：工具栏条 + 窗口区域。
 * 窗口管理移植自 fcitx5-android 的 InputWindowManager 与 KeyboardWindow：
 * 每次开始输入回到键盘窗口（数字类编辑框进入数字键盘）；?123 切到上次使用的符号布局；
 * 选择器与其他窗口之间按规则播放切换动画。
 */
@Entry
@Component
struct KeyboardPage {
  @State geo: KeyboardGeometry = DEFAULT_GEO;
  @State window: WindowId = 'keyboard';
  @State keyboardLayout: KeyboardLayout = 'text';
  @State englishMode: boolean = false;
  @State tableMode: string = 'tiger';
  // 三种选择器各自保存的页码、分类与跳页请求；emoji 与颜文字默认打开最近使用（第 0 页）
  @State symbolPage: number = SYMBOL_DEFAULT_CATEGORY;
  @State symbolCategory: number = SYMBOL_DEFAULT_CATEGORY;
  @State symbolJump: number = 0;
  @State emojiPage: number = RECENT_CATEGORY;
  @State emojiCategory: number = RECENT_CATEGORY;
  @State emojiJump: number = 0;
  @State emoticonPage: number = RECENT_CATEGORY;
  @State emoticonCategory: number = RECENT_CATEGORY;
  @State emoticonJump: number = 0;
  private layoutOptions: LayoutOptions = DEFAULT_LAYOUT_OPTIONS;
  private lastSymbolLayout: SymbolLayout = 'symbol';
  private layoutUnsubscribe: (() => void) | null = null;
  private refreshUnsubscribe: (() => void) | null = null;
  private areaW: number = 0;
  private areaH: number = 0;
  private density: number = 0;
  private fontRegistered: boolean = false;
  private editorAttributeCallback: ((attr: inputMethodEngine.EditorAttribute) => void) | null = null;

  aboutToAppear(): void {
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext) {
      initRecentSymbols(hostContext).catch((err: Error) => {
        hilog.warn(0x0001, 'KeyboardPage', 'Recent symbols init failed: %{public}s', err.message);
      });
    }
    // 键盘设置热更新：InputMethodService 每次 inputStart 重读 preferences 后经此回调重算几何、应用输入方案
    this.layoutUnsubscribe = subscribeLayoutOptions(() => {
      this.layoutOptions = getLayoutOptions();
      this.recomputeGeometry();
      this.applyTableMode();
      this.resetForInputStart();
    });
    if (hostContext) {
      loadLayoutOptions(hostContext);
    }
    this.registerFonts();
    this.refreshUnsubscribe = subscribeRefresh(() => {
      const english = isEnglishMode();
      if (english !== this.englishMode) {
        this.englishMode = english;
      }
      const mode = getTableMode();
      if (mode !== this.tableMode) {
        this.tableMode = mode;
      }
      // 展开候选后组合结束：回到键盘窗口
      if (this.window === 'expanded' && getBuffer().length === 0) {
        this.attachWindow('keyboard');
      }
      // 物理键盘开始组合输入时回到键盘窗口，保证候选可见
      if (getBuffer().length > 0 && this.isPickerWindow(this.window)) {
        this.attachWindow('keyboard');
      }
    });
    this.initEditorAttributeListener();
    refreshInputState();
  }

  aboutToDisappear(): void {
    if (this.layoutUnsubscribe) {
      this.layoutUnsubscribe();
      this.layoutUnsubscribe = null;
    }
    if (this.refreshUnsubscribe) {
      this.refreshUnsubscribe();
      this.refreshUnsubscribe = null;
    }
    if (this.editorAttributeCallback) {
      inputMethodEngine.getKeyboardDelegate().off('editorAttributeChanged', this.editorAttributeCallback);
      this.editorAttributeCallback = null;
    }
  }

  private registerFonts(): void {
    if (this.fontRegistered) {
      return;
    }
    this.fontRegistered = true;
    const uiFont = this.getUIContext().getFont();
    uiFont.registerFont({ familyName: FONT_TEXT, familySrc: $rawfile('fonts/LXGWWenKaiGBScreen.ttf') });
    uiFont.registerFont({ familyName: FONT_KEY, familySrc: $rawfile('fonts/NotoSans-Regular.ttf') });
    uiFont.registerFont({ familyName: FONT_ICON, familySrc: $rawfile('fonts/MaterialSymbolsRounded.ttf') });
  }

  private recomputeGeometry(): void {
    if (this.areaW <= 0 || this.areaH <= 0 || this.density <= 0) {
      return;
    }
    const geo = computeGeometry(this.areaW, this.areaH, this.density, this.layoutOptions);
    if (geo.w !== this.geo.w || geo.h !== this.geo.h || geo.rowH !== this.geo.rowH ||
      geo.bottomH !== this.geo.bottomH || geo.keyTag !== this.geo.keyTag) {
      this.geo = geo;
    }
  }

  /** 设置页选择的方案在下次唤起键盘时生效 */
  private applyTableMode(): void {
    const mode = this.layoutOptions.tableMode;
    if (mode !== getTableMode()) {
      useTable(mode);
    }
  }

  private applyInputPattern(pattern: number): void {
    hilog.info(0x0001, 'KeyboardPage', 'Input pattern: %{public}d', pattern);
    applyEditorInputPattern(pattern);
    this.keyboardLayout = pattern === inputMethodEngine.PATTERN_NUMBER ||
      pattern === inputMethodEngine.PATTERN_NUMBER_DECIMAL ? 'number' : 'text';
    this.attachWindow('keyboard');
  }

  /** 开始输入：按编辑框类型选择布局并回到键盘窗口 */
  private resetForInputStart(): void {
    getEditorInputPattern().then((pattern: number) => {
      this.applyInputPattern(pattern);
    });
  }

  private initEditorAttributeListener(): void {
    try {
      this.editorAttributeCallback = (attr: inputMethodEngine.EditorAttribute): void => {
        this.applyInputPattern(attr.inputPattern);
      };
      inputMethodEngine.getKeyboardDelegate().on('editorAttributeChanged', this.editorAttributeCallback);
    } catch (e) {
      hilog.warn(0x0001, 'KeyboardPage', 'editorAttributeChanged subscription failed: %{public}s', JSON.stringify(e));
    }
  }

  /** 当前窗口若是选择器，返回其类型 */
  private pickerKind(): PickerKind {
    if (this.window === 'emoji') {
      return 'emoji';
    }
    return this.window === 'emoticon' ? 'emoticon' : 'symbol';
  }

  private isPickerWindow(window: WindowId): boolean {
    return window === 'symbol' || window === 'emoji' || window === 'emoticon';
  }

  /**
   * 切换窗口。动画规则来自 InputWindowManager：选择器不参与动画，
   * 键盘窗口与选择器之间互切也没有动画；其余切换为 100ms（键盘自下而下滑入，其他窗口自上而下滑入，旧窗口淡出）。
   */
  private attachWindow(next: WindowId): void {
    if (next === this.window) {
      return;
    }
    const bothPicker = this.isPickerWindow(this.window) && this.isPickerWindow(next);
    const keyboardAndPicker = (this.window === 'keyboard' && this.isPickerWindow(next)) ||
      (this.isPickerWindow(this.window) && next === 'keyboard');
    if (bothPicker || keyboardAndPicker) {
      this.window = next;
      return;
    }
    this.getUIContext().animateTo({ duration: WINDOW_ANIMATION_MS }, () => {
      this.window = next;
    });
  }

  /** LayoutSwitchAction：'' 表示上次使用的符号布局 */
  private switchLayout(to: string): void {
    if (to === 'text') {
      this.keyboardLayout = 'text';
      this.attachWindow('keyboard');
      return;
    }
    if (to === 'number') {
      this.lastSymbolLayout = 'number';
      this.keyboardLayout = 'number';
      this.attachWindow('keyboard');
      return;
    }
    if (to === 'symbol') {
      this.lastSymbolLayout = 'symbol';
    }
    if (this.lastSymbolLayout === 'number') {
      this.keyboardLayout = 'number';
      this.attachWindow('keyboard');
      return;
    }
    this.attachWindow('symbol');
  }

  /** PickerSwitchAction */
  private switchPicker(kind: PickerKind): void {
    this.attachWindow(kind);
  }

  private pickerPage(kind: PickerKind): number {
    if (kind === 'emoji') {
      return this.emojiPage;
    }
    return kind === 'emoticon' ? this.emoticonPage : this.symbolPage;
  }

  private pickerCategory(kind: PickerKind): number {
    if (kind === 'emoji') {
      return this.emojiCategory;
    }
    return kind === 'emoticon' ? this.emoticonCategory : this.symbolCategory;
  }

  private pickerJump(kind: PickerKind): number {
    if (kind === 'emoji') {
      return this.emojiJump;
    }
    return kind === 'emoticon' ? this.emoticonJump : this.symbolJump;
  }

  private savePickerPosition(kind: PickerKind, page: number, category: number): void {
    if (kind === 'emoji') {
      this.emojiPage = page;
      this.emojiCategory = category;
    } else if (kind === 'emoticon') {
      this.emoticonPage = page;
      this.emoticonCategory = category;
    } else {
      this.symbolPage = page;
      this.symbolCategory = category;
    }
  }

  /** 分类下标为 index 的分类在全部页面中的首页（第 0 个分类是最近使用） */
  private firstPageOfCategory(kind: PickerKind, index: number): number {
    const pageSize = pickerDensity(kind).pageSize;
    const categories = pickerCategories(kind);
    let page = 1;
    for (let c = 0; c < index - 1 && c < categories.length; c++) {
      page += Math.ceil(categories[c].items.length / pageSize);
    }
    return index === 0 ? 0 : page;
  }

  /** 点击分类标签：直接跳到该分类首页，不带动画 */
  private jumpToCategory(kind: PickerKind, index: number): void {
    const target = this.firstPageOfCategory(kind, index);
    this.savePickerPosition(kind, target, index);
    if (kind === 'emoji') {
      this.emojiJump = this.emojiJump + 1;
    } else if (kind === 'emoticon') {
      this.emoticonJump = this.emoticonJump + 1;
    } else {
      this.symbolJump = this.symbolJump + 1;
    }
  }

  private schemeName(): string {
    if (this.tableMode === 'tigress') {
      return '虎词';
    }
    if (this.tableMode === 'pinyin') {
      return '拼音';
    }
    return '虎码';
  }

  /** 方案标签气泡的默认文字：当前方案名，英文模式下是 English */
  private modeLabel(): string {
    return this.englishMode ? 'English' : this.schemeName();
  }

  private spaceLabel(): string {
    return this.englishMode ? 'English 空格' : `${this.schemeName()} 空格`;
  }

  private windowHeight(): number {
    return 4 * this.geo.rowH;
  }

  /** 自上而下滑入、淡出 */
  private dropTransition(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ y: px(-this.windowHeight()) })
        .combine(TransitionEffect.opacity(0))
        .animation({ duration: WINDOW_ANIMATION_MS }),
      TransitionEffect.opacity(0).animation({ duration: WINDOW_ANIMATION_MS }));
  }

  /** 自下而下滑入、淡出 */
  private riseTransition(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ y: px(this.windowHeight()) })
        .combine(TransitionEffect.opacity(0))
        .animation({ duration: WINDOW_ANIMATION_MS }),
      TransitionEffect.opacity(0).animation({ duration: WINDOW_ANIMATION_MS }));
  }

  /** 键盘窗口：文字键盘与数字键盘各是一个固定布局的组件实例，切换布局时直接更换实例；自下而下滑入、淡出 */
  @Builder
  keyboardWindow(layout: KeyboardLayout) {
    KeyboardWindow({
      geo: this.geo,
      layout: layout,
      englishMode: this.englishMode,
      spaceLabel: this.spaceLabel(),
      onSwitchLayout: (target: string) => {
        this.switchLayout(target);
      },
      onOpenPicker: (kind: PickerKind) => {
        this.switchPicker(kind);
      }
    })
      .width('100%')
      .transition(this.riseTransition())
  }

  build() {
    Column() {
      TopBar({
        geo: this.geo,
        modeLabel: this.modeLabel(),
        window: this.window,
        pickerKind: this.pickerKind(),
        activeCategory: this.pickerCategory(this.pickerKind()),
        onSelectCategory: (index: number) => {
          this.jumpToCategory(this.pickerKind(), index);
        },
        onOpenWindow: (window: WindowId) => {
          this.attachWindow(window);
        },
        onCollapseCandidates: () => {
          this.attachWindow('keyboard');
        },
        onClearClipboard: () => {
          clearClipboardHistory();
        }
      })

      Stack({ alignContent: Alignment.TopStart }) {
        if (this.window === 'keyboard') {
          if (this.keyboardLayout === 'number') {
            this.keyboardWindow('number')
          } else {
            this.keyboardWindow('text')
          }
        } else if (this.isPickerWindow(this.window)) {
          // 选择器不参与切换动画
          PickerWindow({
            geo: this.geo,
            kind: this.pickerKind(),
            englishMode: this.englishMode,
            pageIndex: this.pickerPage(this.pickerKind()),
            jumpTarget: this.pickerPage(this.pickerKind()),
            jumpToken: this.pickerJump(this.pickerKind()),
            onPageChange: (index: number, category: number) => {
              this.savePickerPosition(this.pickerKind(), index, category);
            },
            onSwitchLayout: (target: string) => {
              this.switchLayout(target);
            },
            onSwitchPicker: (kind: PickerKind) => {
              this.switchPicker(kind);
            }
          })
            .width('100%')
        } else if (this.window === 'clipboard') {
          ClipboardWindow({ geo: this.geo })
            .width('100%')
            .transition(this.dropTransition())
        } else if (this.window === 'edit') {
          TextEditWindow({
            geo: this.geo,
            onClose: () => {
              this.attachWindow('keyboard');
            }
          })
            .width('100%')
            .transition(this.dropTransition())
        } else {
          ExpandedCandidateWindow({ geo: this.geo })
            .width('100%')
            .transition(this.dropTransition())
        }
      }
      .width('100%').height(px(this.windowHeight()))
    }
    .width('100%').height('100%')
    .padding({ bottom: px(this.geo.bottomH) })
    .backgroundColor($r('app.color.kb_bg'))
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const ui = this.getUIContext();
      this.areaW = Math.round(ui.vp2px(newArea.width as number));
      this.areaH = Math.round(ui.vp2px(newArea.height as number));
      this.density = ui.vp2px(1);
      this.recomputeGeometry();
    })
  }
}
