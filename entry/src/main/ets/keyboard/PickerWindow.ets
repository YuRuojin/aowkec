import { KeyboardGeometry, PickerKind, px, cellWidth } from '../common/LayoutMetrics';
import { KeyCell } from './KeyCell';
import { ICON_BACKSPACE, ICON_ENTER, ICON_SMILE } from '../common/Fonts';
import {
  inputComma, inputEnglishComma, inputPeriod, inputEnglishPeriod, inputPickerText, inputBackspace,
  inputEnglishBackspace, inputSpaceOrCommit, inputEnglishSpace, inputReturn, inputEnglishReturn,
  moveCursorBySteps
} from '../common/InputState';
import {
  PickerDensity, pickerCategories, pickerDensity, getRecentSymbols,
  subscribeRecentSymbols, addRecentSymbol, isSingleDigit, getPopupPreset
} from '../common/Symbols';

/** 分页进度条的滚动位置经 AppStorage 传递，翻页过程中只刷新进度条 */
const PROGRESS_KEY: string = 'pickerScrollProgress';
/** 进度条与页码的吸附容差（页） */
const PROGRESS_SNAP = 0.002;
/** 最后一行按键靠向退格排列，退格占页面宽度的 15% */
const BACKSPACE_RATIO: number = 0.15;
/** emoji 按键字号 23.7vp、颜文字按键字号 19vp */
const EMOJI_FONT_VP: number = 23.7;
const EMOTICON_FONT_VP: number = 19;

/** 选择器的一页 */
interface PickerPage {
  /** 所属分类下标（0 为最近使用） */
  category: number;
  items: string[];
}

/**
 * 分页进度条（PickerPaginationUi）：全宽细条，轨道为半透明文字色，
 * 高亮段宽度为当前分类页数分之一，位置随滚动连续移动；分类只有一页时只显示轨道。
 */
@Component
struct PickerIndicator {
  @Require @Prop geo: KeyboardGeometry;
  /** 各页所属分类下标 */
  @Require @Prop pageCategories: number[];
  @StorageLink(PROGRESS_KEY) progress: number = 0;

  private pageCount(): number {
    return this.pageCategories.length;
  }

  private currentPage(): number {
    const page = Math.floor(this.progress + PROGRESS_SNAP);
    return Math.min(Math.max(page, 0), this.pageCount() - 1);
  }

  /** 当前分类的首页下标与页数 */
  private categoryRange(): number[] {
    const page = this.currentPage();
    const category = this.pageCategories[page];
    let first = page;
    while (first > 0 && this.pageCategories[first - 1] === category) {
      first--;
    }
    let last = page;
    while (last < this.pageCount() - 1 && this.pageCategories[last + 1] === category) {
      last++;
    }
    const range: number[] = [first, last - first + 1];
    return range;
  }

  private segmentWidth(): number {
    return this.geo.w / this.categoryRange()[1];
  }

  private segmentLeft(): number {
    const range = this.categoryRange();
    const left = (this.progress - range[0]) * this.segmentWidth();
    return Math.min(Math.max(left, 0), this.geo.w - this.segmentWidth());
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Column()
        .width(px(this.segmentWidth())).height(px(this.geo.indicatorH))
        .backgroundColor($r('app.color.kb_indicator_fill'))
        .position({ x: px(Math.round(this.segmentLeft())), y: 0 })
        .visibility(this.categoryRange()[1] > 1 ? Visibility.Visible : Visibility.Hidden)
    }
    .width('100%').height(px(this.geo.indicatorH))
    .backgroundColor($r('app.color.kb_indicator_track'))
  }
}

/**
 * 选择器的一页：columnCount × rowCount 的按键网格，最后一行按键靠向右下角的退格。
 * 按下显示预览，长按显示该符号的弹出网格；最近使用页不显示弹出。
 */
@Component
struct PickerPageView {
  @Require @Prop geo: KeyboardGeometry;
  @Require @Prop items: string[];
  @Require @Prop columnCount: number;
  @Require @Prop rowCount: number;
  @Prop withBackspace: boolean = false;
  @Prop popupEnabled: boolean = false;
  @Prop emojiFont: boolean = false;
  onCommit: (_text: string) => void = (_text: string) => {};
  onBackspace: () => void = () => {};
  onPopupShown: () => void = () => {};
  onPopupDismissed: () => void = () => {};

  private columnWidth(): number {
    return Math.floor((this.geo.w - 2 * this.geo.s) / this.columnCount);
  }

  private rowItems(row: number): string[] {
    const start = row * this.columnCount;
    return this.items.slice(start, start + this.columnCount);
  }

  private backspaceWidth(): number {
    return Math.round(this.geo.w * BACKSPACE_RATIO);
  }

  /** 第 row 行全部按键与退格的总宽度 */
  private rowWidth(row: number): number {
    const width = this.rowItems(row).length * this.columnWidth();
    return row === this.rowCount - 1 && this.withBackspace ? width + this.backspaceWidth() : width;
  }

  /** 第 row 行第一个按键的左边缘：带退格的最后一行靠向退格排列，其余行靠左 */
  private rowLeft(row: number): number {
    const packed = row === this.rowCount - 1 && this.withBackspace;
    return packed ? this.geo.w - this.geo.s - this.rowWidth(row) : this.geo.s;
  }

  /** 颜文字按键的字号：文字越长越小，保证单行放得下 */
  private fitFont(text: string): number {
    const base = this.geo.symbolFont;
    if (this.emojiFont || text.length <= 1) {
      return base;
    }
    const limit = Math.round(0.92 * this.columnWidth() / (0.62 * text.length));
    return Math.max(Math.round(8 * this.geo.density), Math.min(base, limit));
  }

  build() {
    Column() {
      ForEach([0, 1, 2], (row: number) => {
        Row() {
          ForEach(this.rowItems(row), (item: string, col: number) => {
            KeyCell({
              geo: this.geo,
              cellW: this.columnWidth(),
              cellH: this.geo.rowH,
              cellX: this.rowLeft(row) + col * this.columnWidth(),
              cellY: this.geo.stripH + row * this.geo.rowH,
              boundTop: this.geo.stripH,
              kind: this.emojiFont ? 'emoji' : 'text',
              variant: 'normal',
              label: item,
              fontPx: this.fitFont(item),
              popupItems: this.popupEnabled ? getPopupPreset(item) : [],
              previewEnabled: this.popupEnabled && this.geo.popupEnabled,
              onPrimary: () => {
                this.onCommit(item);
              },
              onPopupCommit: (text: string) => {
                this.onCommit(text);
              },
              onPopupShown: () => {
                this.onPopupShown();
              },
              onPopupDismissed: () => {
                this.onPopupDismissed();
              }
            })
          }, (item: string, col: number) => `${row}_${col}_${item}_${this.geo.keyTag}`)
          if (row === this.rowCount - 1 && this.withBackspace) {
            KeyCell({
              geo: this.geo,
              cellW: this.backspaceWidth(),
              cellH: this.geo.rowH,
              cellX: this.geo.w - this.geo.s - this.backspaceWidth(),
              cellY: this.geo.stripH + row * this.geo.rowH,
              boundTop: this.geo.stripH,
              kind: 'image',
              variant: 'alt',
              label: ICON_BACKSPACE,
              fontPx: this.geo.iconFont,
              repeatEnabled: true,
              onPrimary: () => {
                this.onBackspace();
              },
              onRepeat: () => {
                this.onBackspace();
              }
            })
          }
        }
        .width('100%').height(px(this.geo.rowH))
        .padding({ left: px(this.rowLeft(row)), right: px(this.geo.w - this.rowLeft(row) - this.rowWidth(row)) })
        .alignItems(VerticalAlign.Center)
      }, (row: number) => `row${row}`)
    }
    .width('100%').height('100%')
  }
}

/**
 * 选择器窗口（PickerWindow）：符号 / emoji / 颜文字。
 * 上部 3 行是跟手翻页的页面（ViewPager2），下部 1 行是内嵌底栏，翻页区下边缘骑着分页进度条。
 * 分类标签显示在工具栏条上；点击分类标签直接跳到该分类首页（不带动画）。
 */
@Component
export struct PickerWindow {
  @Require @Prop geo: KeyboardGeometry;
  @Prop @Watch('onKindChange') kind: PickerKind = 'symbol';
  @Require @Prop englishMode: boolean;
  /** 当前页（由本组件经 onPageChange 维护，父组件保存各选择器的页码） */
  @Prop pageIndex: number = 0;
  /** 父组件发出的跳页请求：token 变化时跳到 jumpTarget */
  @Prop @Watch('onJump') jumpToken: number = 0;
  @Prop jumpTarget: number = 0;
  onPageChange: (index: number, category: number) => void = (_index: number, _category: number) => {};
  onSwitchLayout: (target: string) => void = (_target: string) => {};
  onSwitchPicker: (kind: PickerKind) => void = (_kind: PickerKind) => {};

  @State recent: string[] = [];
  @State swipeDisabled: boolean = false;
  private swiper: SwiperController = new SwiperController();
  private unsubscribeRecent: (() => void) | null = null;
  private popupDepth: number = 0;

  aboutToAppear(): void {
    this.recent = getRecentSymbols(this.kind);
    this.unsubscribeRecent = subscribeRecentSymbols((kind: PickerKind, items: string[]) => {
      if (kind === this.kind) {
        this.recent = items.slice();
      }
    });
    AppStorage.setOrCreate(PROGRESS_KEY, this.pageIndex);
  }

  aboutToDisappear(): void {
    if (this.unsubscribeRecent) {
      this.unsubscribeRecent();
      this.unsubscribeRecent = null;
    }
  }

  private onKindChange(): void {
    this.recent = getRecentSymbols(this.kind);
    this.swipeDisabled = false;
    this.popupDepth = 0;
    // 父组件在同一轮更新里传入该选择器保存的页码，下一轮事件循环再读取
    setTimeout(() => {
      AppStorage.setOrCreate(PROGRESS_KEY, this.pageIndex);
    }, 0);
  }

  private onJump(): void {
    if (this.jumpTarget >= 0 && this.jumpTarget < this.pages().length) {
      this.swiper.changeIndex(this.jumpTarget, false);
    }
  }

  private density(): PickerDensity {
    return pickerDensity(this.kind);
  }

  /** 全部页面：第 0 页是最近使用，其后按分类顺序分页 */
  private pages(): PickerPage[] {
    const density = this.density();
    const pages: PickerPage[] = [];
    const recentPage: PickerPage = { category: 0, items: this.recent.slice(0, density.pageSize) };
    pages.push(recentPage);
    const categories = pickerCategories(this.kind);
    for (let c = 0; c < categories.length; c++) {
      const items = categories[c].items;
      for (let i = 0; i < items.length; i += density.pageSize) {
        const page: PickerPage = { category: c + 1, items: items.slice(i, i + density.pageSize) };
        pages.push(page);
      }
    }
    return pages;
  }

  private pageCategories(): number[] {
    const result: number[] = [];
    for (const page of this.pages()) {
      result.push(page.category);
    }
    return result;
  }

  private emojiFont(): boolean {
    return this.kind === 'emoji';
  }

  /** 符号上屏并记入最近使用（单个数字不记录） */
  private commitSymbol(text: string): void {
    inputPickerText(text);
    if (!isSingleDigit(text)) {
      addRecentSymbol(this.kind, text);
    }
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

  /** 切换键显示要切换到的目标：符号选择器切到数字键盘，emoji 与颜文字互切 */
  private switchKeyKind(): string {
    return this.kind === 'emoticon' ? 'image' : 'switch';
  }

  private switchKeyLabel(): string {
    if (this.kind === 'symbol') {
      return '12\n34';
    }
    return this.kind === 'emoji' ? ':-)' : ICON_SMILE;
  }

  private onSwitchKey(): void {
    if (this.kind === 'symbol') {
      this.onSwitchLayout('number');
    } else {
      this.onSwitchPicker(this.kind === 'emoji' ? 'emoticon' : 'emoji');
    }
  }

  private onPopupShown(): void {
    this.popupDepth++;
    this.swipeDisabled = true;
  }

  private onPopupDismissed(): void {
    if (this.popupDepth > 0) {
      this.popupDepth--;
    }
    this.swipeDisabled = this.popupDepth > 0;
  }

  /** 滚动位置（页）：position 是页面相对翻页区起点的横向坐标，向左为负 */
  private updateProgress(index: number, position: number, mainAxisLength: number): void {
    if (mainAxisLength <= 0) {
      return;
    }
    let o = index - position / mainAxisLength;
    const near = Math.round(o);
    if (Math.abs(o - near) < PROGRESS_SNAP) {
      o = near;
    }
    AppStorage.setOrCreate(PROGRESS_KEY, o);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        // 翻页区：3 行
        Swiper(this.swiper) {
          ForEach(this.pages(), (page: PickerPage, index: number) => {
            PickerPageView({
              geo: this.geo,
              items: page.items,
              columnCount: this.density().columnCount,
              rowCount: this.density().rowCount,
              withBackspace: this.density().backspace,
              popupEnabled: page.category !== 0 && this.kind === 'symbol',
              emojiFont: this.emojiFont(),
              onCommit: (text: string) => {
                this.commitSymbol(text);
              },
              onBackspace: () => {
                this.backspace();
              },
              onPopupShown: () => {
                this.onPopupShown();
              },
              onPopupDismissed: () => {
                this.onPopupDismissed();
              }
            })
          }, (page: PickerPage, index: number) => index === 0
            ? `recent_${page.items.join(',')}` : `${this.kind}_${index}_${this.geo.keyTag}`)
        }
        .width('100%').height(px(3 * this.geo.rowH))
        .index(this.pageIndex)
        .loop(false)
        .indicator(false)
        .cachedCount(1)
        .effectMode(EdgeEffect.None)
        .disableSwipe(this.swipeDisabled)
        .onContentDidScroll((_selectedIndex: number, index: number, position: number, mainAxisLength: number) => {
          this.updateProgress(index, position, mainAxisLength);
        })
        .onChange((index: number) => {
          const categories = this.pageCategories();
          this.onPageChange(index, index < categories.length ? categories[index] : 0);
        })

        // 内嵌底栏：ABC | , | 切换键 | 空格 | . | 回车
        Row() {
          KeyCell({
            geo: this.geo, cellW: cellWidth(this.geo, 3), cellH: this.geo.rowH, cellX: this.geo.s,
            cellY: this.geo.stripH + 3 * this.geo.rowH, boundTop: this.geo.stripH,
            kind: 'switch', variant: 'alt', label: 'ABC', fontPx: this.geo.switchFont,
            onPrimary: () => {
              this.onSwitchLayout('text');
            }
          })
          KeyCell({
            geo: this.geo, cellW: this.geo.u, cellH: this.geo.rowH, cellX: this.geo.s + cellWidth(this.geo, 3),
            cellY: this.geo.stripH + 3 * this.geo.rowH, boundTop: this.geo.stripH,
            kind: 'text', variant: 'alt', label: this.englishMode ? ',' : '，', fontPx: this.geo.symbolFont,
            onPrimary: () => {
              if (this.englishMode) {
                inputEnglishComma();
              } else {
                inputComma();
              }
            }
          })
          KeyCell({
            geo: this.geo, cellW: this.geo.u, cellH: this.geo.rowH, cellX: this.geo.s + cellWidth(this.geo, 3) + this.geo.u,
            cellY: this.geo.stripH + 3 * this.geo.rowH, boundTop: this.geo.stripH,
            kind: this.switchKeyKind(), variant: 'normal', label: this.switchKeyLabel(),
            fontPx: this.kind === 'emoticon' ? this.geo.iconFont : this.geo.switchFont,
            onPrimary: () => {
              this.onSwitchKey();
            }
          })
          KeyCell({
            geo: this.geo, cellW: cellWidth(this.geo, 8), cellH: this.geo.rowH,
            cellX: this.geo.s + cellWidth(this.geo, 3) + 2 * this.geo.u,
            cellY: this.geo.stripH + 3 * this.geo.rowH, boundTop: this.geo.stripH,
            kind: 'space', variant: 'normal', label: '',
            swipeCursorEnabled: this.geo.cursorSwipe,
            onPrimary: () => {
              this.space();
            },
            onCursorStep: (count: number) => {
              moveCursorBySteps(count);
            }
          })
          KeyCell({
            geo: this.geo, cellW: this.geo.u, cellH: this.geo.rowH, cellX: this.geo.s + cellWidth(this.geo, 3) + 6 * this.geo.u,
            cellY: this.geo.stripH + 3 * this.geo.rowH, boundTop: this.geo.stripH,
            kind: 'text', variant: 'alt', label: this.englishMode ? '.' : '。', fontPx: this.geo.symbolFont,
            onPrimary: () => {
              if (this.englishMode) {
                inputEnglishPeriod();
              } else {
                inputPeriod();
              }
            }
          })
          KeyCell({
            geo: this.geo, cellW: cellWidth(this.geo, 3), cellH: this.geo.rowH,
            cellX: this.geo.s + cellWidth(this.geo, 3) + 7 * this.geo.u,
            cellY: this.geo.stripH + 3 * this.geo.rowH, boundTop: this.geo.stripH,
            kind: 'enter', variant: 'accent', label: ICON_ENTER, fontPx: 0,
            onPrimary: () => {
              this.returnKey();
            }
          })
        }
        .width('100%').height(px(this.geo.rowH))
        .padding({ left: px(this.geo.s), right: px(this.geo.s) })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')

      // 分页进度条：骑在翻页区下边缘，不响应触摸
      PickerIndicator({ geo: this.geo, pageCategories: this.pageCategories() })
        .width('100%')
        .position({ x: 0, y: px(3 * this.geo.rowH - Math.round(this.geo.indicatorH / 2)) })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .backgroundColor($r('app.color.kb_strip'))
  }
}
