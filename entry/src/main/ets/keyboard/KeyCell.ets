import { KeyboardGeometry, px, KEY_LINE_RATIO } from '../common/LayoutMetrics';
import { FONT_ICON, FONT_KEY, FONT_TEXT } from '../common/Fonts';
import { triggerHaptic } from '../common/HapticSettings';

/** 长按连发的间隔（ms） */
const REPEAT_INTERVAL_MS = 50;
/** 触摸移出按键的判定余量（vp） */
const TOUCH_SLOP_VP = 8;
/** 手指移出弹出网格/菜单超过这个行/列数时关闭弹出 */
const POPUP_DISMISS_RANGE = 2;
/** 弹出网格每行最多 5 项 */
const POPUP_MAX_COLUMNS = 5;
/** 某一轴不参与滑动判定时使用的阈值（vp） */
const DISABLED_SWIPE_THRESHOLD_VP = 800;
/** 预览气泡最短显示时长（ms） */
const PREVIEW_MIN_SHOW_MS = 100;
/** 字母行下方、副键行上方的额外留白（vp） */
const LETTER_EXTRA_PAD_VP = 2;
/** imageText 按键下方文字与上方图标之间的额外留白（vp） */
const IMAGE_TEXT_EXTRA_PAD_VP = 4;
/** imageText 按键（逗号键）上方图标的字号（vp） */
const IMAGE_TEXT_ICON_VP = 12;
/** 退格键上滑清空的触发距离（vp），与副键滑动分开判定 */
const CLEAR_SWIPE_THRESHOLD_VP = 20;
/** 退格键上滑清空时预览气泡里的文字 */
const CLEAR_PREVIEW_TEXT = '清空';

type PopupMode = 'none' | 'preview' | 'keyboard' | 'menu';

/**
 * 弹出网格/菜单的布局，坐标相对按键格子的左上角（px）。
 * 行号自下而上：第 0 行是贴近按键的底部行。
 */
class PopupLayout {
  left: number = 0;
  top: number = 0;
  keyW: number = 0;
  keyH: number = 0;
  rowCount: number = 1;
  columnCount: number = 1;
  focusColumn: number = 0;
  /** 各列位置对应的项序号，分配优先级为居中、右、左、右二、左二…… */
  columnOrder: number[] = [];
  total: number = 0;

  itemIndex(row: number, column: number): number {
    return row * this.columnCount + this.columnOrder[column];
  }
}

/**
 * 统一按键格子，手势状态机移植自 fcitx5-android 的 CustomGestureView 与 BaseKeyboard：
 * - 按下显示预览气泡；
 * - 沿设置的方向滑动越过阈值后预览切换为副键，松开时上屏副键；
 * - 长按显示弹出网格（候选项来自 PopupPreset）或圆形菜单，滑动选择，松开上屏聚焦项；
 * - 退格键长按连发、横滑选择文本并在松开时删除、上滑清空；
 * - 空格键横滑移动光标；
 * - 大写键双击。
 * 按键直接印在键盘底色上，按下时显示内缩的圆角高亮；
 * 回车以及激活状态的大写键、英文模式下的中英文切换键是强调色圆形（白色图标）。
 */
@Component
export struct KeyCell {
  @Require @Prop geo: KeyboardGeometry;
  @Require @Prop cellW: number;
  @Require @Prop cellH: number;
  /** 格子左边缘、上边缘在裁剪容器内的位置，用于弹出内容的定位 */
  @Require @Prop cellX: number;
  @Require @Prop cellY: number;
  /** 裁剪容器（键盘页或选择器页）的上边缘位置，弹出内容不能越过 */
  @Require @Prop boundTop: number;
  /** 外观：letter | image | switch | text | emoji | imageText | iconLabel | space | enter */
  @Prop kind: string = 'text';
  /** 配色：normal | alt | accent（image 按键为 accent 时绘制强调色圆形） */
  @Prop variant: string = 'normal';
  @Prop label: string = '';
  /** 副键文字（字母键） */
  @Prop hint: string = '';
  /** imageText（逗号键的笑脸）与 iconLabel 按键上方的图标码位 */
  @Prop icon: string = '';
  /** 文字类按键的字号（px） */
  @Prop fontPx: number = 0;
  /** 长按弹出网格的候选项，空数组表示没有 */
  @Prop popupItems: string[] = [];
  /** 长按弹出菜单的项，空数组表示没有 */
  @Prop menuItems: string[] = [];
  /** 按下时显示预览气泡 */
  @Prop previewEnabled: boolean = false;
  /** 滑动输入副键（字母键），方向取自设置 */
  @Prop swipeSymbolEnabled: boolean = false;
  /** 上滑清空（退格键） */
  @Prop swipeClearEnabled: boolean = false;
  /** 横滑移动光标（空格键） */
  @Prop swipeCursorEnabled: boolean = false;
  /** 横滑选择文本（退格键） */
  @Prop swipeSelectEnabled: boolean = false;
  /** 长按连发（退格键） */
  @Prop repeatEnabled: boolean = false;
  /** 长按触发 onLongPress（大写键锁定） */
  @Prop longPressEnabled: boolean = false;
  /** 双击触发 onDoubleTap（大写键锁定） */
  @Prop doubleTapEnabled: boolean = false;

  onPrimary: () => void = () => {};
  onSwipeSymbol: () => void = () => {};
  onSwipeClear: () => void = () => {};
  onRepeat: () => void = () => {};
  onLongPress: () => void = () => {};
  onDoubleTap: () => void = () => {};
  onCursorStep: (_count: number) => void = (_count: number) => {};
  onSelectStep: (_count: number) => void = (_count: number) => {};
  onSelectRelease: (_total: number) => void = (_total: number) => {};
  onPopupCommit: (_text: string) => void = (_text: string) => {};
  onMenuItem: (_index: number) => void = (_index: number) => {};
  /** 弹出网格/菜单显示与关闭（选择器在弹出期间禁用翻页） */
  onPopupShown: () => void = () => {};
  onPopupDismissed: () => void = () => {};

  @State pressed: boolean = false;
  @State popupMode: PopupMode = 'none';
  @State previewText: string = '';
  @State focusIndex: number = -1;

  private popup: PopupLayout = new PopupLayout();
  private active: boolean = false;
  private touchMovedOutside: boolean = false;
  private longPressTriggered: boolean = false;
  private repeatStarted: boolean = false;
  private swipeRepeatTriggered: boolean = false;
  private gestureConsumed: boolean = false;
  private lastX: number = 0;
  private lastY: number = 0;
  private startY: number = 0;
  private verticalDistance: number = 0;
  private unconsumedX: number = 0;
  private unconsumedY: number = 0;
  private totalX: number = 0;
  private longPressTimer: number = -1;
  private repeatDelayTimer: number = -1;
  private repeatTimer: number = -1;
  private previewHideTimer: number = -1;
  private previewShownAt: number = 0;
  private lastClickTime: number = 0;
  private maybeDoubleTap: boolean = false;

  aboutToDisappear(): void {
    this.cancelTimers();
  }

  // ============ 派生尺寸与颜色 ============

  /** 按下高亮的宽高：按键格扣除内缩 */
  private highlightW(): number {
    return Math.max(1, this.cellW - 2 * this.geo.keyMarginX);
  }

  private highlightH(): number {
    return Math.max(1, this.cellH - 2 * this.geo.keyMarginY);
  }

  private textColor(): ResourceColor {
    if (this.variant === 'accent') {
      return $r('app.color.kb_on_accent');
    }
    return this.variant === 'alt' ? $r('app.color.kb_text_second') : $r('app.color.kb_text');
  }

  private hintColor(): ResourceColor {
    return this.variant === 'accent' ? $r('app.color.kb_on_accent') : $r('app.color.kb_text_second');
  }

  /** 是否绘制成强调色圆形 */
  private isCircle(): boolean {
    return this.kind === 'enter' || (this.kind === 'image' && this.variant === 'accent');
  }

  /** 纯 ASCII 的按键文字用 Noto Sans，含全角标点的用霞鹜文楷 */
  private textFont(): string {
    for (let i = 0; i < this.label.length; i++) {
      const code = this.label.charCodeAt(i);
      if (code !== 10 && (code < 32 || code > 126)) {
        return FONT_TEXT;
      }
    }
    return FONT_KEY;
  }

  /** 文字类按键的字体：图标用图标字体，其余按文字内容选择；emoji 按键不指定字体，由系统 emoji 字体渲染 */
  private labelFont(): string {
    if (this.kind === 'image') {
      return FONT_ICON;
    }
    return this.textFont();
  }

  /** 按键文字的行高 */
  private textLineHeight(fontPx: number): number {
    return Math.max(1, Math.round(fontPx * KEY_LINE_RATIO));
  }

  /** imageText（图标 + 标点）与 iconLabel（图标 + 文字）按键的图标字号 */
  private iconFontPx(): number {
    if (this.kind === 'imageText') {
      return Math.round(IMAGE_TEXT_ICON_VP * this.geo.density);
    }
    return this.fontPx;
  }

  /** imageText 与 iconLabel 按键的文字字号 */
  private labelFontPx(): number {
    return this.kind === 'imageText' ? this.geo.symbolFont : this.geo.hintFont;
  }

  private vp(valuePx: number): number {
    return valuePx / this.geo.density;
  }

  // ============ 触摸状态 ============

  private swipeEnabled(): boolean {
    return this.swipeSymbolEnabled || this.swipeClearEnabled || this.swipeCursorEnabled || this.swipeSelectEnabled ||
      this.popupItems.length > 0 || this.menuItems.length > 0;
  }

  private swipeRepeatEnabled(): boolean {
    return this.swipeCursorEnabled || this.swipeSelectEnabled;
  }

  /** 横向滑动阈值（px）：步进滑动为 10vp，其余不判定 */
  private thresholdX(): number {
    if (this.swipeRepeatEnabled()) {
      return this.geo.swipeStepThreshold;
    }
    return DISABLED_SWIPE_THRESHOLD_VP * this.geo.density;
  }

  /** 纵向滑动阈值（px）：清空为 20vp，副键为 36vp，其余不判定 */
  private thresholdY(): number {
    if (this.swipeClearEnabled) {
      return CLEAR_SWIPE_THRESHOLD_VP * this.geo.density;
    }
    if (this.swipeSymbolEnabled) {
      return this.geo.swipeSymbolThreshold;
    }
    return DISABLED_SWIPE_THRESHOLD_VP * this.geo.density;
  }

  /** 副键滑动已触发：直接使用按下位置到当前位置的距离，方向取自设置 */
  private symbolSwipeActive(): boolean {
    return this.swipeSymbolEnabled && this.hint.length > 0 &&
      this.verticalDistance * this.geo.swipeSymbolSign >= this.geo.swipeSymbolThreshold;
  }

  /** 上滑清空独立判定，与副键方向和累计次数无关 */
  private clearSwipeActive(): boolean {
    return this.swipeClearEnabled && this.verticalDistance <= -CLEAR_SWIPE_THRESHOLD_VP * this.geo.density;
  }

  /** 任意方向的纵向滑动都阻止松开时再次触发主键点击 */
  private verticalSwipeTriggered(): boolean {
    return (this.swipeSymbolEnabled || this.swipeClearEnabled) && Math.abs(this.verticalDistance) >= this.thresholdY();
  }

  /** 滑动过程中预览气泡显示的内容：副键、清空或空字符串 */
  private swipePreviewText(): string {
    if (this.symbolSwipeActive()) {
      return this.hint;
    }
    return this.clearSwipeActive() ? CLEAR_PREVIEW_TEXT : '';
  }

  private cancelLongPress(): void {
    if (this.longPressTimer !== -1) {
      clearTimeout(this.longPressTimer);
      this.longPressTimer = -1;
    }
  }

  private cancelRepeatTimers(): void {
    if (this.repeatDelayTimer !== -1) {
      clearTimeout(this.repeatDelayTimer);
      this.repeatDelayTimer = -1;
    }
    if (this.repeatTimer !== -1) {
      clearInterval(this.repeatTimer);
      this.repeatTimer = -1;
    }
  }

  private cancelRepeat(): void {
    this.cancelRepeatTimers();
    this.repeatStarted = false;
  }

  private cancelPreviewHide(): void {
    if (this.previewHideTimer !== -1) {
      clearTimeout(this.previewHideTimer);
      this.previewHideTimer = -1;
    }
  }

  private cancelTimers(): void {
    this.cancelLongPress();
    this.cancelRepeat();
    this.cancelPreviewHide();
  }

  private pointInView(xVp: number, yVp: number): boolean {
    return -TOUCH_SLOP_VP <= xVp && -TOUCH_SLOP_VP <= yVp &&
      xVp < this.vp(this.cellW) + TOUCH_SLOP_VP && yVp < this.vp(this.cellH) + TOUCH_SLOP_VP;
  }

  /** 按阈值消费一段位移，返回跨过的阈值个数 */
  private consumeSwipe(deltaPx: number, xAxis: boolean): number {
    const threshold = xAxis ? this.thresholdX() : this.thresholdY();
    const unconsumed = deltaPx + (xAxis ? this.unconsumedX : this.unconsumedY);
    const remains = unconsumed % threshold;
    const count = Math.trunc(unconsumed / threshold);
    if (count !== 0) {
      if (this.swipeRepeatEnabled() && !this.swipeRepeatTriggered) {
        this.swipeRepeatTriggered = true;
      }
      this.cancelLongPress();
      this.cancelRepeatTimers();
    }
    if (xAxis) {
      this.unconsumedX = remains;
      this.totalX += count;
    } else {
      this.unconsumedY = remains;
    }
    return count;
  }

  private resetState(): void {
    this.touchMovedOutside = false;
    this.cancelLongPress();
    this.cancelRepeat();
    this.swipeRepeatTriggered = false;
    this.unconsumedX = 0;
    this.unconsumedY = 0;
    this.totalX = 0;
    this.startY = 0;
    this.verticalDistance = 0;
    this.gestureConsumed = false;
  }

  private hasPopup(): boolean {
    return this.popupMode === 'keyboard' || this.popupMode === 'menu';
  }

  // ============ 弹出内容 ============

  private showPreview(text: string): void {
    this.cancelPreviewHide();
    this.buildLayout('preview');
    this.previewText = text;
    this.previewShownAt = Date.now();
    this.popupMode = 'preview';
  }

  /** 关闭弹出内容；预览气泡至少显示 100ms */
  private dismissPopup(): void {
    if (this.popupMode === 'none' || this.previewHideTimer !== -1) {
      return;
    }
    const timeLeft = this.popupMode === 'preview' ? PREVIEW_MIN_SHOW_MS - (Date.now() - this.previewShownAt) : 0;
    if (timeLeft <= 0) {
      this.hidePopupNow();
      return;
    }
    this.previewHideTimer = setTimeout(() => {
      this.previewHideTimer = -1;
      this.hidePopupNow();
    }, timeLeft);
  }

  private hidePopupNow(): void {
    if (this.hasPopup()) {
      this.onPopupDismissed();
    }
    this.popupMode = 'none';
    this.focusIndex = -1;
  }

  private clampIndex(i: number, limit: number): number {
    return i < 0 ? 0 : (i >= limit ? limit - 1 : i);
  }

  /**
   * 计算弹出内容的布局。
   * 预览槽是按键底边上方 popupH 高的区域，其顶部 popupKeyH 放预览文字；
   * 弹出网格的底部行落在预览槽上，其余行向上堆叠；菜单位于按键上方 menuOffsetY。
   * 初始聚焦列居中于按键，某一侧空间不足时向内移动；整体超出面板上下左右边界时移回面板内。
   */
  private buildLayout(mode: PopupMode): void {
    const g = this.geo;
    const isMenu = mode === 'menu';
    const items = isMenu ? this.menuItems : this.popupItems;
    const keyW = isMenu ? g.menuKeySize : (mode === 'preview' && this.clearSwipeActive() ? 2 * g.popupW : g.popupW);
    const keyH = isMenu ? g.menuKeySize : g.popupKeyH;
    let rowCount = 1;
    // 预览气泡只有一个单元；菜单一行放完全部项；弹出网格每行最多 5 项
    let columnCount = mode === 'preview' ? 1 : items.length;
    if (mode === 'keyboard') {
      rowCount = Math.ceil(items.length / POPUP_MAX_COLUMNS);
      columnCount = Math.round(items.length / rowCount);
    }
    // 初始聚焦列：默认居中，某一侧空间不足时向内移动
    const leftSpace = this.cellX;
    const rightSpace = g.w - this.cellX - this.cellW;
    let focusColumn = Math.floor((columnCount - 1) / 2);
    while (keyW * focusColumn > leftSpace) {
      focusColumn--;
    }
    while (keyW * (columnCount - focusColumn - 1) > rightSpace) {
      focusColumn++;
    }
    focusColumn = this.clampIndex(focusColumn, columnCount);
    const columnOrder: number[] = [];
    for (let i = 0; i < columnCount; i++) {
      columnOrder.push(0);
    }
    let order = 0;
    columnOrder[focusColumn] = order;
    order++;
    for (let i = 1; i < columnCount * 2; i++) {
      const sign = i % 2 === 0 ? -1 : 1;
      const delta = Math.round(i / 2);
      const next = focusColumn + sign * delta;
      if (next < 0 || next >= columnCount) {
        continue;
      }
      columnOrder[next] = order;
      order++;
    }
    const slotBottom = this.cellH - g.keyMarginY - (g.popupH - g.popupKeyH);
    let top = 0;
    let left = 0;
    if (mode === 'preview') {
      top = slotBottom - g.popupKeyH;
      left = Math.round((this.cellW - g.popupW) / 2);
    } else if (mode === 'keyboard') {
      top = slotBottom - rowCount * keyH;
      left = Math.round((this.cellW - keyW) / 2) - keyW * focusColumn;
    } else {
      top = -g.menuOffsetY;
      left = Math.round((this.cellW - keyW) / 2) - keyW * focusColumn;
    }
    top = Math.max(top, this.boundTop - this.cellY);
    left = Math.min(Math.max(left, -this.cellX), g.w - this.cellX - columnCount * keyW);

    this.popup.left = left;
    this.popup.top = top;
    this.popup.keyW = keyW;
    this.popup.keyH = keyH;
    this.popup.rowCount = rowCount;
    this.popup.columnCount = columnCount;
    this.popup.focusColumn = focusColumn;
    this.popup.columnOrder = columnOrder;
    this.popup.total = items.length;
    if (mode === 'preview') {
      this.focusIndex = -1;
    } else {
      this.focusIndex = this.clampIndex(mode === 'keyboard' ? this.popup.itemIndex(0, focusColumn) : columnOrder[focusColumn],
        items.length);
    }
  }

  private showPopupKeyboard(): void {
    this.buildLayout('keyboard');
    this.popupMode = 'keyboard';
    this.onPopupShown();
  }

  private showPopupMenu(): void {
    this.buildLayout('menu');
    this.popupMode = 'menu';
    this.onPopupShown();
  }

  /** 手指位置（相对本格，px）落在弹出网格/菜单的哪一项上；移出过远时关闭弹出并返回 true */
  private changeFocus(xPx: number, yPx: number): boolean {
    const p = this.popup;
    const lx = xPx - p.left;
    const ly = yPx - p.top;
    let index = -1;
    if (this.popupMode === 'keyboard') {
      const row = p.rowCount - Math.round(ly / p.keyH - 0.2);
      const column = Math.floor(lx / p.keyW);
      if (row < -POPUP_DISMISS_RANGE || row > p.rowCount + POPUP_DISMISS_RANGE ||
        column < -POPUP_DISMISS_RANGE || column > p.columnCount + POPUP_DISMISS_RANGE) {
        this.dismissPopup();
        return true;
      }
      index = p.itemIndex(this.clampIndex(row, p.rowCount), this.clampIndex(column, p.columnCount));
    } else if (this.popupMode === 'menu') {
      let column = Math.floor(lx / p.keyW);
      if (column < -POPUP_DISMISS_RANGE || column > p.columnCount + POPUP_DISMISS_RANGE) {
        this.dismissPopup();
        return true;
      }
      column = this.clampIndex(column, p.columnCount);
      index = p.columnOrder[column];
    }
    if (index >= 0 && index < p.total) {
      this.focusIndex = index;
    }
    return false;
  }

  /** 网格自上而下的行号（行号自下而上计数） */
  private gridRows(): number[] {
    const rows: number[] = [];
    for (let row = this.popup.rowCount - 1; row >= 0; row--) {
      rows.push(row);
    }
    return rows;
  }

  private gridColumns(): number[] {
    const columns: number[] = [];
    for (let col = 0; col < this.popup.columnCount; col++) {
      columns.push(col);
    }
    return columns;
  }

  private menuCellText(column: number): string {
    const index = this.popup.columnOrder[column];
    return index < this.menuItems.length ? this.menuItems[index] : '';
  }

  private isMenuFocused(column: number): boolean {
    return this.popup.columnOrder[column] === this.focusIndex;
  }

  private popupCellText(index: number): string {
    return index < this.popupItems.length ? this.popupItems[index] : '';
  }

  // ============ 手势 ============

  private onLongPressFired(): void {
    this.longPressTimer = -1;
    triggerHaptic('longPress');
    if (this.popupItems.length > 0) {
      // 弹出后手势继续交给按键处理（滑动选择），所以不算作已消费的长按
      this.showPopupKeyboard();
      return;
    }
    if (this.menuItems.length > 0) {
      this.showPopupMenu();
      return;
    }
    this.onLongPress();
    this.longPressTriggered = true;
  }

  private fireRepeat(): void {
    triggerHaptic('repeat');
    this.onRepeat();
  }

  private performClick(): void {
    if (this.doubleTapEnabled) {
      const now = Date.now();
      if (this.maybeDoubleTap && now - this.lastClickTime <= this.geo.longPressDelay) {
        this.maybeDoubleTap = false;
        this.onDoubleTap();
      } else {
        this.maybeDoubleTap = true;
        this.onPrimary();
      }
      this.lastClickTime = now;
      return;
    }
    this.onPrimary();
  }

  /** 滑动过程中预览气泡跟随显示副键或“清空”，滑动退回后恢复 */
  private updateSwipePreview(): void {
    const text = this.swipePreviewText();
    if (text.length > 0) {
      if (this.popupMode === 'preview') {
        this.previewText = text;
      } else {
        this.showPreview(text);
      }
      return;
    }
    if (this.popupMode !== 'preview') {
      return;
    }
    if (this.previewEnabled) {
      this.previewText = this.label;
    } else {
      this.hidePopupNow();
    }
  }

  private handleGestureMove(xPx: number, yPx: number, countX: number): void {
    if (this.hasPopup()) {
      if (this.changeFocus(xPx, yPx)) {
        this.gestureConsumed = true;
      }
    }
    if (this.swipeSymbolEnabled || this.swipeClearEnabled) {
      this.updateSwipePreview();
    }
    if (this.swipeCursorEnabled && countX !== 0) {
      this.onCursorStep(countX);
    }
    if (this.swipeSelectEnabled && countX !== 0) {
      this.onSelectStep(countX);
    }
  }

  private handleGestureUp(): void {
    if (this.popupMode === 'keyboard') {
      if (this.focusIndex >= 0 && this.focusIndex < this.popupItems.length) {
        this.onPopupCommit(this.popupItems[this.focusIndex]);
        this.gestureConsumed = true;
      }
    } else if (this.popupMode === 'menu') {
      if (this.focusIndex >= 0 && this.focusIndex < this.menuItems.length) {
        this.onMenuItem(this.focusIndex);
        this.gestureConsumed = true;
      }
    }
    if (!this.gestureConsumed && this.symbolSwipeActive()) {
      this.onSwipeSymbol();
      this.gestureConsumed = true;
    }
    if (!this.gestureConsumed && this.clearSwipeActive()) {
      this.onSwipeClear();
      this.gestureConsumed = true;
    }
    if (this.swipeSelectEnabled) {
      this.onSelectRelease(this.totalX);
    }
  }

  private handleTouch(event: TouchEvent): void {
    const touch = event.changedTouches[0];
    if (event.type === TouchType.Down) {
      this.active = true;
      this.resetState();
      this.longPressTriggered = false;
      this.pressed = true;
      this.lastX = touch.x;
      this.lastY = touch.y;
      this.startY = touch.y;
      triggerHaptic('press');
      if (this.previewEnabled) {
        this.showPreview(this.label);
      }
      if (this.popupItems.length > 0 || this.menuItems.length > 0 || this.longPressEnabled) {
        this.longPressTimer = setTimeout(() => {
          this.onLongPressFired();
        }, this.geo.longPressDelay);
      }
      if (this.repeatEnabled) {
        this.repeatDelayTimer = setTimeout(() => {
          this.repeatDelayTimer = -1;
          this.repeatStarted = true;
          this.fireRepeat();
          this.repeatTimer = setInterval(() => {
            this.fireRepeat();
          }, REPEAT_INTERVAL_MS);
        }, this.geo.longPressDelay);
      }
    } else if (event.type === TouchType.Move) {
      if (!this.active) {
        return;
      }
      if (!this.touchMovedOutside && !this.pointInView(touch.x, touch.y)) {
        this.touchMovedOutside = true;
        this.cancelLongPress();
        this.cancelRepeatTimers();
        if (this.repeatStarted || !this.swipeEnabled()) {
          this.pressed = false;
        }
      }
      if (!this.swipeEnabled() || this.longPressTriggered || (this.repeatStarted && !this.swipeClearEnabled)) {
        return;
      }
      this.verticalDistance = (touch.y - this.startY) * this.geo.density;
      const countX = this.consumeSwipe((touch.x - this.lastX) * this.geo.density, true);
      this.consumeSwipe((touch.y - this.lastY) * this.geo.density, false);
      this.handleGestureMove(touch.x * this.geo.density, touch.y * this.geo.density, countX);
      this.lastX = touch.x;
      this.lastY = touch.y;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (!this.active) {
        return;
      }
      this.active = false;
      this.pressed = false;
      if (event.type === TouchType.Up) {
        triggerHaptic('keyUp');
        this.verticalDistance = (touch.y - this.startY) * this.geo.density;
      }
      this.handleGestureUp();
      const shouldClick = event.type === TouchType.Up && !(this.touchMovedOutside || this.longPressTriggered ||
        this.repeatStarted || this.swipeRepeatTriggered || this.verticalSwipeTriggered() || this.gestureConsumed);
      this.resetState();
      this.dismissPopup();
      if (shouldClick) {
        this.performClick();
      }
    }
  }

  // ============ 渲染 ============

  /** 盖在强调色圆形、空格条上的半透明按下高亮 */
  @Builder
  pressOverlay(size: number, radius: number) {
    if (this.pressed) {
      Column()
        .width(px(size)).height(px(size))
        .borderRadius(px(radius))
        .backgroundColor($r('app.color.kb_press_overlay'))
    }
  }

  @Builder
  keyContent() {
    if (this.kind === 'letter') {
      Column() {
        Text(this.label)
          .fontSize(px(this.geo.letterFont)).fontColor(this.textColor()).fontFamily(FONT_KEY)
          .lineHeight(px(this.geo.letterLine)).height(px(this.geo.letterLine))
        if (this.hint.length > 0) {
          Text(this.hint)
            .fontSize(px(this.geo.hintFont)).fontWeight(FontWeight.Bold).fontFamily(FONT_KEY)
            .fontColor(this.hintColor())
            .lineHeight(px(this.geo.hintLine)).height(px(this.geo.hintLine))
        }
      }
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.SpaceBetween)
      .width('100%').height('100%')
      .padding({
        top: px(this.geo.keyMarginY),
        bottom: px(this.geo.keyMarginY + Math.round(LETTER_EXTRA_PAD_VP * this.geo.density))
      })
    } else if (this.kind === 'imageText' || this.kind === 'iconLabel') {
      Column() {
        Text(this.icon)
          .fontSize(px(this.iconFontPx()))
          .lineHeight(px(this.textLineHeight(this.iconFontPx()))).height(px(this.textLineHeight(this.iconFontPx())))
          .fontColor(this.textColor())
          .fontFamily(FONT_ICON)
        Text(this.label)
          .fontSize(px(this.labelFontPx()))
          .lineHeight(px(this.textLineHeight(this.labelFontPx()))).height(px(this.textLineHeight(this.labelFontPx())))
          .fontWeight(this.kind === 'iconLabel' ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.textColor()).fontFamily(this.textFont())
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.SpaceBetween)
      .width('100%').height('100%')
      .padding({
        top: px(this.geo.keyMarginY),
        bottom: px(this.geo.keyMarginY + Math.round(IMAGE_TEXT_EXTRA_PAD_VP * this.geo.density))
      })
    } else if (this.kind === 'emoji') {
      Text(this.label)
        .fontSize(px(this.fontPx)).fontColor(this.textColor())
        .textAlign(TextAlign.Center).maxLines(2)
        .lineHeight(px(this.textLineHeight(this.fontPx)))
    } else {
      Text(this.label)
        .fontSize(px(this.fontPx)).fontColor(this.textColor())
        .fontFamily(this.labelFont())
        .fontWeight(this.kind === 'switch' ? FontWeight.Medium : FontWeight.Regular)
        .textAlign(TextAlign.Center).maxLines(2)
        .lineHeight(px(this.textLineHeight(this.fontPx)))
    }
  }

  /** 平面按键：文字直接印在底色上，按下时显示内缩的圆角高亮 */
  @Builder
  flatKey() {
    if (this.pressed) {
      Column()
        .width(px(this.highlightW())).height(px(this.highlightH()))
        .borderRadius(px(this.geo.keyRadius))
        .backgroundColor($r('app.color.kb_press'))
    }
    Column() {
      this.keyContent()
    }
    .width(px(this.cellW)).height(px(this.cellH))
    .justifyContent(FlexAlign.Center)
  }

  /** 空格条：灰色圆角条 */
  @Builder
  spaceKey() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(px(this.cellW - 2 * this.geo.spaceInsetX)).height(px(this.geo.spaceH))
        .borderRadius(px(this.geo.spaceRadius))
        .backgroundColor($r('app.color.kb_space'))
      if (this.pressed) {
        Column()
          .width(px(this.cellW - 2 * this.geo.spaceInsetX)).height(px(this.geo.spaceH))
          .borderRadius(px(this.geo.spaceRadius))
          .backgroundColor($r('app.color.kb_press_overlay'))
      }
      Text(this.label)
        .fontSize(px(this.geo.spaceFont)).fontColor($r('app.color.kb_text_second'))
        .fontFamily(FONT_KEY)
        .textAlign(TextAlign.Center).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width(px(this.cellW - 2 * this.geo.spaceInsetX))
    }
    .width(px(this.cellW - 2 * this.geo.spaceInsetX)).height(px(this.geo.spaceH))
  }

  /** 强调色圆形：回车、激活的大写键、英文模式下的中英文切换键 */
  @Builder
  circleKey() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(px(this.geo.circleD)).height(px(this.geo.circleD))
        .borderRadius(px(this.geo.circleD / 2))
        .backgroundColor($r('app.color.kb_accent'))
      this.pressOverlay(this.geo.circleD, this.geo.circleD / 2)
      Text(this.label)
        .fontSize(px(this.kind === 'enter' ? Math.round(this.geo.circleD * 0.5) : this.fontPx))
        .fontColor($r('app.color.kb_on_accent')).fontFamily(FONT_ICON)
        .textAlign(TextAlign.Center)
    }
    .width(px(this.geo.circleD)).height(px(this.geo.circleD))
  }

  @Builder
  popupEntry() {
    Text(this.previewText)
      .fontSize(px(this.geo.popupFont)).fontColor($r('app.color.kb_text')).fontFamily(FONT_TEXT)
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .width(px(this.popup.keyW)).height(px(this.geo.popupKeyH))
      .borderRadius(px(this.geo.popupRadius))
      .backgroundColor($r('app.color.kb_popup'))
      .shadow({ radius: 4, color: '#40000000', offsetX: 0, offsetY: 2 })
      .position({ x: px(this.popup.left), y: px(this.popup.top) })
  }

  @Builder
  popupKey(index: number) {
    Text(this.popupCellText(index))
      .fontSize(px(this.geo.popupFont)).fontFamily(FONT_TEXT).textAlign(TextAlign.Center)
      .fontWeight(this.focusIndex === index ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.focusIndex === index ? $r('app.color.kb_on_accent') : $r('app.color.kb_text'))
      .width(px(this.popup.keyW)).height(px(this.popup.keyH))
      .borderRadius(px(this.geo.popupRadius))
      .backgroundColor(this.focusIndex === index ? $r('app.color.kb_accent') : Color.Transparent)
  }

  @Builder
  popupKeyboard() {
    Column() {
      ForEach(this.gridRows(), (row: number) => {
        Row() {
          ForEach(this.gridColumns(), (column: number) => {
            if (this.popup.itemIndex(row, column) < this.popupItems.length) {
              this.popupKey(this.popup.itemIndex(row, column))
            } else {
              Column().width(px(this.popup.keyW)).height(px(this.popup.keyH))
            }
          }, (column: number) => `c${column}`)
        }
      }, (row: number) => `r${row}`)
    }
    .width(px(this.popup.columnCount * this.popup.keyW))
    .borderRadius(px(this.geo.popupRadius))
    .backgroundColor($r('app.color.kb_popup'))
    .shadow({ radius: 4, color: '#40000000', offsetX: 0, offsetY: 2 })
    .position({ x: px(this.popup.left), y: px(this.popup.top) })
  }

  @Builder
  popupMenu() {
    Row() {
      ForEach(this.gridColumns(), (column: number) => {
        Text(this.menuCellText(column))
          .fontSize(px(Math.round(this.geo.menuCircle * 0.36))).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.kb_on_accent')).textAlign(TextAlign.Center)
          .maxLines(1)
          .width(px(this.isMenuFocused(column) ? this.geo.menuCircle - this.geo.dividerW : this.geo.menuCircle))
          .height(px(this.isMenuFocused(column) ? this.geo.menuCircle - this.geo.dividerW : this.geo.menuCircle))
          .borderRadius(px(this.geo.menuCircle / 2))
          .backgroundColor(this.isMenuFocused(column) ? $r('app.color.kb_accent_press') : $r('app.color.kb_accent'))
      }, (column: number) => `c${column}`)
    }
    .alignItems(VerticalAlign.Center)
    .position({ x: px(this.popup.left), y: px(this.popup.top) })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.kind === 'space') {
        this.spaceKey()
      } else if (this.isCircle()) {
        this.circleKey()
      } else {
        this.flatKey()
      }

      if (this.popupMode === 'preview') {
        this.popupEntry()
      } else if (this.popupMode === 'keyboard') {
        this.popupKeyboard()
      } else if (this.popupMode === 'menu') {
        this.popupMenu()
      }
    }
    .width(px(this.cellW)).height(px(this.cellH))
    .zIndex(this.popupMode === 'none' ? 0 : 1)
    .onTouch((event: TouchEvent) => {
      this.handleTouch(event);
    })
  }
}
