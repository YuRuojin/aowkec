import { KeyboardGeometry, KeyboardLayout, PickerKind, px, cellWidth } from '../common/LayoutMetrics';
import {
  ICON_BACKSPACE, ICON_CAPS_LOCK, ICON_ENTER, ICON_LANGUAGE, ICON_SHIFT, ICON_SHIFT_FILL, ICON_SMILE,
  ICON_SPACE
} from '../common/Fonts';
import { KeyCell } from './KeyCell';
import {
  subscribeRefresh, isSingleQuoteOpen, isDoubleQuoteOpen, getSubSymbolDisplay,
  resolveAndInputSubSymbol, inputLetter, inputEnglishLetter, inputDirectText, inputBackspace,
  inputEnglishBackspace, inputSpaceOrCommit, inputEnglishSpace, inputReturn, inputEnglishReturn,
  inputCommitRaw, inputComma, inputEnglishComma, inputPeriod, inputEnglishPeriod,
  switchToEnglishMode, switchToChineseMode, getBuffer, inputPopupText, moveCursorBySteps,
  selectBySteps, deleteSelection, clearAllText
} from '../common/InputState';
import { getPopupPreset, transformPunctuation } from '../common/Symbols';

/** 大写状态：关闭 / 单次 / 锁定 */
enum CapsState {
  None,
  Once,
  Lock
}

/** 按键规格 */
interface KeySpec {
  /** ForEach 的键，包含会随状态变化的文字 */
  key: string;
  /** 动作：letter | caps | backspace | space | return | lang | comma | period | text | layout */
  action: string;
  /** 动作参数：字母编码、直接上屏的文本、布局名 */
  arg: string;
  kind: string;
  variant: string;
  label: string;
  hint: string;
  icon: string;
  fontPx: number;
  width: number;
  /** 左边缘在窗口内的位置（px） */
  cellX: number;
  popupItems: string[];
  menuItems: string[];
}

const ROW_Q: string[][] = [
  ['q', '1'], ['w', '2'], ['e', '3'], ['r', '4'], ['t', '5'],
  ['y', '6'], ['u', '7'], ['i', '8'], ['o', '9'], ['p', '0']
];
const ROW_A: string[][] = [
  ['a', '@'], ['s', '*'], ['d', '+'], ['f', '-'], ['g', '='],
  ['h', '/'], ['j', '#'], ['k', '('], ['l', ')']
];
const ROW_Z: string[][] = [
  ['z', '\''], ['x', ':'], ['c', '"'], ['v', '?'], ['b', '!'], ['n', '~'], ['m', '\\']
];

const NUMPAD_ROWS: string[][] = [
  ['+', '1', '2', '3', '/'],
  ['-', '4', '5', '6', '␣'],
  ['*', '7', '8', '9', '⌫']
];
const NUMPAD_BACKSPACE: string = '⌫';
const NUMPAD_SPACE: string = '␣';
/** 主键盘逗号键与回车键长按菜单 */
const COMMA_MENU: string[] = ['Emoji', '颜文字'];
const RETURN_MENU: string[] = ['Emoji'];
/** 主键盘句号键的长按候选项 */
const PERIOD_POPUP: string[] = ['.', ':', ';', '?', '!', ','];

function isDigit(item: string): boolean {
  return item.length === 1 && item.charCodeAt(0) >= 48 && item.charCodeAt(0) <= 57;
}

/**
 * 大写键。按键实例跨大写状态保持不变：键名不含大写状态，状态经 @Prop 传入，
 * 双击判定与长按定时器才能在同一次按压序列里延续。
 * 关闭时是灰色的线性上箭头；单次大写是强调色圆形配实心上箭头；锁定是强调色圆形配带锁止横条的实心上箭头。
 */
@Component
struct CapsKey {
  @Require @Prop geo: KeyboardGeometry;
  @Require @Prop caps: number;
  @Require @Prop cellX: number;
  onToggle: (lock: boolean) => void = (_lock: boolean) => {};

  /** 大写键图标：关闭是线性上箭头，单次大写是实心上箭头，锁定是带锁止横条的实心上箭头 */
  private capsLabel(): string {
    if (this.caps === CapsState.Lock) {
      return ICON_CAPS_LOCK;
    }
    return this.caps === CapsState.Once ? ICON_SHIFT_FILL : ICON_SHIFT;
  }

  build() {
    KeyCell({
      geo: this.geo,
      cellW: cellWidth(this.geo, 3),
      cellH: this.geo.rowH,
      cellX: this.cellX,
      cellY: this.geo.stripH + 2 * this.geo.rowH,
      boundTop: 0,
      kind: 'image',
      variant: this.caps === CapsState.None ? 'alt' : 'accent',
      label: this.capsLabel(),
      fontPx: this.geo.iconFont,
      longPressEnabled: true,
      doubleTapEnabled: true,
      onPrimary: () => {
        this.onToggle(false);
      },
      onLongPress: () => {
        this.onToggle(true);
      },
      onDoubleTap: () => {
        this.onToggle(true);
      }
    })
  }
}

/**
 * 键盘窗口：文字键盘或数字键盘（KeyboardWindow + TextKeyboard + NumberKeyboard）。
 * 4 行等高：3 行按键 + 底栏，全部键位落在 LayoutMetrics 的半格点阵上。
 * 四行按键规格保存在 @State rows 里：大写、引号配对、中英文、几何变化时重算，
 * 行内按键经 ForEach 按规格键名复用或重建。
 */
@Component
export struct KeyboardWindow {
  @Require @Prop @Watch('onSpecInputChanged') geo: KeyboardGeometry;
  /** 本组件实例固定的布局：切换布局时由 KeyboardPage 重建组件 */
  @Require @Prop layout: KeyboardLayout;
  @Require @Prop @Watch('onSpecInputChanged') englishMode: boolean;
  @Require @Prop @Watch('onSpecInputChanged') spaceLabel: string;
  /** 切换布局：'' 表示上次使用的符号布局，其余为 'text' / 'number' / 'symbol' */
  onSwitchLayout: (target: string) => void = (_target: string) => {};
  onOpenPicker: (kind: PickerKind) => void = (_kind: PickerKind) => {};

  @State caps: CapsState = CapsState.None;
  @State rows: KeySpec[][] = [[], [], [], []];
  private singleQuoteOpen: boolean = false;
  private doubleQuoteOpen: boolean = false;
  private unsubscribe: (() => void) | null = null;

  aboutToAppear(): void {
    this.singleQuoteOpen = isSingleQuoteOpen();
    this.doubleQuoteOpen = isDoubleQuoteOpen();
    this.rows = this.buildRows();
    this.unsubscribe = subscribeRefresh(() => {
      // 引号配对状态变化时字母键的副键文字随之变化
      const singleOpen = isSingleQuoteOpen();
      const doubleOpen = isDoubleQuoteOpen();
      if (singleOpen !== this.singleQuoteOpen || doubleOpen !== this.doubleQuoteOpen) {
        this.singleQuoteOpen = singleOpen;
        this.doubleQuoteOpen = doubleOpen;
        this.rows = this.buildRows();
      }
    });
  }

  aboutToDisappear(): void {
    if (this.unsubscribe) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
  }

  /** 几何、中英文、空格文字变化（经 @Prop 传入）时重算按键规格 */
  private onSpecInputChanged(): void {
    this.rows = this.buildRows();
  }

  /** 大写状态只经这里修改，修改后重算按键规格 */
  private setCaps(state: CapsState): void {
    this.caps = state;
    this.rows = this.buildRows();
  }

  // ============ 动作 ============

  private capsActive(): boolean {
    return this.caps !== CapsState.None;
  }

  /** 大写键单击：关闭 ↔ 单次；长按与双击：锁定 ↔ 关闭 */
  private toggleCaps(lock: boolean): void {
    if (lock) {
      this.setCaps(this.caps === CapsState.Lock ? CapsState.None : CapsState.Lock);
      return;
    }
    this.setCaps(this.caps === CapsState.None ? CapsState.Once : CapsState.None);
  }

  /** 单次大写用掉一次后复位 */
  private consumeCapsOnce(): void {
    if (this.caps === CapsState.Once) {
      this.setCaps(CapsState.None);
    }
  }

  /** 大写激活时：中文有编码先上屏原码，然后字母直接上屏（单次大写随即复位） */
  private handleLetter(code: string): void {
    if (this.capsActive()) {
      if (!this.englishMode && getBuffer().length > 0) {
        inputCommitRaw();
      }
      inputDirectText(code.toUpperCase());
      this.consumeCapsOnce();
      return;
    }
    if (this.englishMode) {
      inputEnglishLetter(code);
    } else {
      inputLetter(code);
    }
  }

  /** 弹出项上屏：单次大写下上屏一个弹出项后复位 */
  private handlePopupText(text: string): void {
    inputPopupText(text);
    this.consumeCapsOnce();
  }

  /** 长按菜单项：Emoji 与颜文字两个选择器 */
  private handleMenuItem(spec: KeySpec, index: number): void {
    const items = spec.menuItems;
    if (index < 0 || index >= items.length) {
      return;
    }
    this.onOpenPicker(items[index] === 'Emoji' ? 'emoji' : 'emoticon');
  }

  private backspace(): void {
    if (this.englishMode) {
      inputEnglishBackspace();
    } else {
      inputBackspace();
    }
  }

  private space(): void {
    if (this.englishMode) {
      inputEnglishSpace();
    } else {
      inputSpaceOrCommit();
    }
  }

  private returnKey(): void {
    if (this.englishMode) {
      inputEnglishReturn();
    } else {
      inputReturn();
    }
  }

  private toggleLanguage(): void {
    this.setCaps(CapsState.None);
    if (this.englishMode) {
      switchToChineseMode();
    } else {
      switchToEnglishMode();
    }
  }

  private primary(spec: KeySpec): void {
    if (spec.action === 'letter') {
      this.handleLetter(spec.arg);
    } else if (spec.action === 'backspace') {
      this.backspace();
    } else if (spec.action === 'space') {
      this.space();
    } else if (spec.action === 'return') {
      this.returnKey();
    } else if (spec.action === 'lang') {
      this.toggleLanguage();
    } else if (spec.action === 'comma') {
      if (this.englishMode) {
        inputEnglishComma();
      } else {
        inputComma();
      }
    } else if (spec.action === 'period') {
      if (this.englishMode) {
        inputEnglishPeriod();
      } else {
        inputPeriod();
      }
    } else if (spec.action === 'text') {
      inputDirectText(spec.arg);
    } else if (spec.action === 'layout') {
      this.onSwitchLayout(spec.arg);
    }
  }

  /** 按下时显示预览气泡：由设置决定；字母键在滑动输入副键开启时也需要预览来显示副键 */
  private previewFor(spec: KeySpec): boolean {
    if (spec.action === 'letter') {
      return this.geo.popupEnabled || this.geo.swipeSymbolSign !== 0;
    }
    return this.geo.popupEnabled && (spec.action === 'comma' || spec.action === 'period');
  }

  // ============ 按键规格 ============

  private letterSpec(code: string, sub: string, x: number): KeySpec {
    const upper = this.geo.keepUppercase || this.capsActive();
    const hint = getSubSymbolDisplay(code, sub);
    const spec = this.baseSpec(`letter_${code}_${upper}_${this.englishMode}_${hint}`, 'letter', code, 'letter', 'normal',
      upper ? code.toUpperCase() : code, 0, this.geo.u, x);
    spec.hint = hint;
    spec.popupItems = getPopupPreset(upper ? code.toUpperCase() : code);
    return spec;
  }

  private baseSpec(key: string, action: string, arg: string, kind: string, variant: string,
    label: string, fontPx: number, width: number, cellX: number): KeySpec {
    // 键名带上几何与设置的标签：变化时全部按键重新生成
    const spec: KeySpec = {
      key: `${key}_${this.geo.keyTag}`, action: action, arg: arg, kind: kind, variant: variant,
      label: label, hint: '', icon: '', fontPx: fontPx, width: width, cellX: cellX, popupItems: [], menuItems: []
    };
    return spec;
  }

  private functionSpec(action: string, arg: string, kind: string, variant: string, label: string,
    fontPx: number, halfUnits: number, x: number): KeySpec {
    return this.baseSpec(`${action}_${arg}_${label}_${variant}`, action, arg, kind, variant, label, fontPx,
      cellWidth(this.geo, halfUnits), x);
  }

  private backspaceSpec(x: number): KeySpec {
    return this.functionSpec('backspace', '', 'image', 'alt', ICON_BACKSPACE, this.geo.iconFont, 3, x);
  }

  private returnSpec(x: number): KeySpec {
    const spec = this.functionSpec('return', '', 'enter', 'accent', ICON_ENTER, 0, 3, x);
    spec.menuItems = RETURN_MENU;
    return spec;
  }

  private textRows(): KeySpec[][] {
    const g = this.geo;
    const u = g.u;
    const rows: KeySpec[][] = [];
    // 第 1 行：10 个字母
    const rowQ: KeySpec[] = [];
    for (let i = 0; i < ROW_Q.length; i++) {
      rowQ.push(this.letterSpec(ROW_Q[i][0], ROW_Q[i][1], g.s + i * u));
    }
    rows.push(rowQ);
    // 第 2 行：9 个字母，两侧各留半格
    const rowA: KeySpec[] = [];
    for (let i = 0; i < ROW_A.length; i++) {
      rowA.push(this.letterSpec(ROW_A[i][0], ROW_A[i][1], g.s + u / 2 + i * u));
    }
    rows.push(rowA);
    // 第 3 行：大写（1.5 格）+ 7 个字母 + 退格（1.5 格）
    const rowZ: KeySpec[] = [];
    rowZ.push(this.baseSpec('caps', 'caps', '', 'image', '', '', 0, cellWidth(g, 3), g.s));
    for (let i = 0; i < ROW_Z.length; i++) {
      rowZ.push(this.letterSpec(ROW_Z[i][0], ROW_Z[i][1], g.s + cellWidth(g, 3) + i * u));
    }
    rowZ.push(this.backspaceSpec(g.s + cellWidth(g, 3) + ROW_Z.length * u));
    rows.push(rowZ);
    // 底栏：?123（与大写键同列）| 逗号 | 中英文切换 | 空格 | 句号 | 回车（与退格同列）
    const bar: KeySpec[] = [];
    bar.push(this.functionSpec('layout', '', 'switch', 'alt', '?123', g.switchFont, 3, g.s));
    const comma = this.functionSpec('comma', '', 'imageText', 'alt', this.englishMode ? ',' : '，', g.symbolFont, 2,
      g.s + cellWidth(g, 3));
    comma.icon = ICON_SMILE;
    comma.menuItems = COMMA_MENU;
    bar.push(comma);
    // 切换键占 1 格，隐藏时它的 2 个半格并入空格
    const langHalfUnits = g.showLangKey ? 2 : 0;
    if (g.showLangKey) {
      // 英文模式下切换键显示为强调色圆形
      bar.push(this.functionSpec('lang', '', 'image', this.englishMode ? 'accent' : 'normal', ICON_LANGUAGE,
        g.iconFont, 2, g.s + cellWidth(g, 3) + u));
    }
    const spaceX = g.s + cellWidth(g, 3) + u + langHalfUnits * u / 2;
    const space = this.functionSpec('space', '', 'space', 'normal', this.spaceLabel, g.spaceFont, 10 - langHalfUnits,
      spaceX);
    bar.push(space);
    const periodLabel = this.englishMode ? '.' : '。';
    const period = this.functionSpec('period', '', 'text', 'alt', periodLabel, g.symbolFont, 2,
      g.s + cellWidth(g, 3) + 6 * u);
    period.popupItems = transformPunctuation(PERIOD_POPUP, !this.englishMode);
    bar.push(period);
    bar.push(this.returnSpec(g.s + cellWidth(g, 3) + 7 * u));
    rows.push(bar);
    return rows;
  }

  /** 数字键盘中间三列的宽度（合计 7 格） */
  private numMids(): number[] {
    const total = this.geo.w - 2 * this.geo.s - 2 * cellWidth(this.geo, 3);
    const base = Math.floor(total / 3);
    const remainder = total - 3 * base;
    const mids: number[] = [base, base, base];
    for (let i = 0; i < remainder; i++) {
      mids[i]++;
    }
    return mids;
  }

  private numSide(): number {
    return cellWidth(this.geo, 3);
  }

  private numberRows(): KeySpec[][] {
    const g = this.geo;
    const rows: KeySpec[][] = [];
    const side = this.numSide();
    const mids = this.numMids();
    for (let r = 0; r < NUMPAD_ROWS.length; r++) {
      const row: KeySpec[] = [];
      let x = g.s;
      const items = NUMPAD_ROWS[r];
      for (let c = 0; c < items.length; c++) {
        const item = items[c];
        const width = c === 0 || c === items.length - 1 ? side : mids[c - 1];
        let spec: KeySpec;
        if (item === NUMPAD_BACKSPACE) {
          spec = this.backspaceSpec(x);
        } else if (item === NUMPAD_SPACE) {
          spec = this.functionSpec('space', 'mini', 'image', 'alt', ICON_SPACE, g.iconFont, 2, x);
        } else {
          const digit = isDigit(item);
          spec = this.baseSpec(`num_${r}_${c}`, 'text', item, 'text', digit ? 'normal' : 'alt', item,
            digit ? g.numFont : g.symbolFont, width, x);
        }
        spec.width = width;
        row.push(spec);
      }
      rows.push(row);
    }
    // 底栏：ABC | , | !?# | 0 | = | . | 回车
    const bar: KeySpec[] = [];
    let x = g.s;
    bar.push(this.functionSpec('layout', 'text', 'switch', 'alt', 'ABC', g.switchFont, 3, x));
    bar[bar.length - 1].width = side;
    x += side;
    bar.push(this.baseSpec('bar_comma', 'text', ',', 'text', 'alt', ',', g.symbolFont, g.u, x));
    x += g.u;
    const symbolSwitch = this.functionSpec('layout', 'symbol', 'switch', 'normal', '!?#', g.switchFont, 2, x);
    symbolSwitch.width = mids[0] - g.u;
    bar.push(symbolSwitch);
    x += symbolSwitch.width;
    bar.push(this.baseSpec('bar_zero', 'text', '0', 'text', 'normal', '0', g.numFont, mids[1], x));
    x += mids[1];
    bar.push(this.baseSpec('bar_equal', 'text', '=', 'text', 'normal', '=', g.symbolFont, mids[2] - g.u, x));
    x += mids[2] - g.u;
    bar.push(this.baseSpec('bar_dot', 'text', '.', 'text', 'alt', '.', g.symbolFont, g.u, x));
    x += g.u;
    bar.push(this.returnSpec(x));
    rows.push(bar);
    return rows;
  }

  // ============ 渲染 ============

  /** 第 rowIndex 行第一个按键的左边缘 */
  private rowLeft(rowIndex: number): number {
    const specs = this.rows[rowIndex];
    return specs.length > 0 ? specs[0].cellX : 0;
  }

  /** 第 rowIndex 行最后一个按键的右边缘到面板右边界的距离 */
  private rowRight(rowIndex: number): number {
    const specs = this.rows[rowIndex];
    const last = specs[specs.length - 1];
    return specs.length > 0 ? this.geo.w - last.cellX - last.width : 0;
  }

  @Builder
  keyRow(rowIndex: number) {
    Row() {
      ForEach(this.rows[rowIndex], (spec: KeySpec) => {
        if (spec.action === 'caps') {
          CapsKey({
            geo: this.geo,
            caps: this.caps,
            cellX: spec.cellX,
            onToggle: (lock: boolean) => {
              this.toggleCaps(lock);
            }
          })
        } else {
          KeyCell({
            geo: this.geo,
            cellW: spec.width,
            cellH: this.geo.rowH,
            cellX: spec.cellX,
            cellY: this.geo.stripH + rowIndex * this.geo.rowH,
            boundTop: 0,
            kind: spec.kind,
            variant: spec.variant,
            label: spec.label,
            hint: spec.hint,
            icon: spec.icon,
            fontPx: spec.fontPx,
            popupItems: spec.popupItems,
            menuItems: spec.menuItems,
            previewEnabled: this.previewFor(spec),
            swipeSymbolEnabled: spec.action === 'letter' && this.geo.swipeSymbolSign !== 0,
            swipeClearEnabled: spec.action === 'backspace',
            swipeCursorEnabled: spec.action === 'space' && this.geo.cursorSwipe,
            swipeSelectEnabled: spec.action === 'backspace',
            repeatEnabled: spec.action === 'backspace',
            onPrimary: () => {
              this.primary(spec);
            },
            onSwipeSymbol: () => {
              resolveAndInputSubSymbol(spec.arg, spec.hint);
            },
            onSwipeClear: () => {
              clearAllText();
            },
            onRepeat: () => {
              this.backspace();
            },
            onCursorStep: (count: number) => {
              moveCursorBySteps(count);
            },
            onSelectStep: (count: number) => {
              selectBySteps(count);
            },
            onSelectRelease: (total: number) => {
              deleteSelection(total);
            },
            onPopupCommit: (text: string) => {
              this.handlePopupText(text);
            },
            onMenuItem: (index: number) => {
              this.handleMenuItem(spec, index);
            }
          })
        }
      }, (spec: KeySpec) => spec.key)
    }
    .width('100%').height(px(this.geo.rowH))
    .padding({
      left: px(this.rowLeft(rowIndex)),
      right: px(this.rowRight(rowIndex))
    })
    .alignItems(VerticalAlign.Center)
  }

  private buildRows(): KeySpec[][] {
    return this.layout === 'number' ? this.numberRows() : this.textRows();
  }

  build() {
    Column() {
      this.keyRow(0)
      this.keyRow(1)
      this.keyRow(2)
      this.keyRow(3)
    }
    .width('100%')
  }
}
