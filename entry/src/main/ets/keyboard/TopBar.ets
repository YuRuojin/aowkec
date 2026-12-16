import { KeyboardGeometry, WindowId, PickerKind, px } from '../common/LayoutMetrics';
import {
  FONT_ICON, FONT_KEY, FONT_TEXT, ICON_ARROW_LEFT, ICON_CHEVRON_DOWN, ICON_CHEVRON_UP, ICON_CLIPBOARD,
  ICON_CLOCK, ICON_CLOSE, ICON_HIDE_KEYBOARD, ICON_REDO, ICON_SETTINGS, ICON_TEXT_EDIT, ICON_UNDO
} from '../common/Fonts';
import {
  subscribeRefresh, getCandidates, getBuffer, hideKeyboard, inputSelectCandidate,
  inputDirectText, canUndo, canRedo, undoLastEdit, redoLastEdit, getCandidateDisplay, isPinyinReverse
} from '../common/InputState';
import { pickerCategories, RECENT_CATEGORY_LABEL } from '../common/Symbols';
import {
  subscribeUnreadClipboard, markPasteAuthorized, readCurrentPasteboard,
  subscribeClipboardSuggestion, dismissClipboardSuggestion, dismissClipboardPrompt, CLIPBOARD_SUGGESTION_TIMEOUT_MS
} from '../common/ClipboardManager';
import { clearClipboardHistory } from '../common/ClipboardHistory';
import { triggerHaptic } from '../common/HapticSettings';
import { InputMethodExtensionContext } from '@kit.IMEKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'TopBar';
const BUNDLE_NAME = 'com.example.aowkec';
const SETTINGS_ABILITY = 'EntryAbility';
/** 空闲界面切换动画时长（ms） */
const IDLE_ANIMATION_MS = 200;
/** 收起键下滑收起键盘的阈值：一个控件行的高度 */
const HIDE_SWIPE_RATIO = 1;
/** 清空剪贴板的待确认时长（ms） */
const CLEAR_CONFIRM_MS = 3000;
/** 候选项文字的左右内边距（vp） */
const CANDIDATE_PADDING_VP = 10;
/** 单个候选的最大宽度占候选区宽度的比例 */
const CANDIDATE_MAX_WIDTH_RATIO = 0.4;
/** 左上角方案标签气泡的最小高度、左右内边距（vp）；文字字号取几何的预编辑字号 */
const PILL_MIN_VP = 20;
const PILL_PADDING_VP = 8;

type BarState = 'idle' | 'candidate' | 'title';

interface ToolItem {
  key: string;
  icon: string;
}

/** 工具栏按钮：图标按钮默认是占满控件行高的正方形，文字按钮高度占满控件行 */
@Component
struct ToolButton {
  @Require @Prop geo: KeyboardGeometry;
  /** 图标码位或文字 */
  @Prop label: string = '';
  @Prop isIcon: boolean = true;
  /** 宽度（px），0 表示占满控件行高的正方形 */
  @Prop buttonWidth: number = 0;
  @Prop angle: number = 0;
  /** 不可用时降低文字颜色，点击无效 */
  @Prop disabled: boolean = false;
  /** 下滑超过一个控件行高度时触发 onSwipeDown */
  @Prop swipeDownEnabled: boolean = false;
  onTap: () => void = () => {};
  onSwipeDown: () => void = () => {};

  @State pressed: boolean = false;
  private startY: number = 0;

  private textPaddingX(): number {
    return this.isIcon ? 0 : Math.round(10 * this.geo.density);
  }

  private color(): ResourceColor {
    if (this.disabled) {
      return $r('app.color.kb_text_half');
    }
    return this.isIcon ? $r('app.color.kb_text') : $r('app.color.kb_text_second');
  }

  private widthPx(): number {
    return this.buttonWidth > 0 ? this.buttonWidth : this.geo.btnSize;
  }

  build() {
    Text(this.label)
      .fontSize(px(this.isIcon ? this.geo.iconFont : this.geo.barTextFont))
      .fontWeight(this.isIcon ? FontWeight.Regular : FontWeight.Medium)
      .fontFamily(this.isIcon ? FONT_ICON : FONT_KEY)
      .fontColor(this.color())
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .width(px(this.widthPx())).height(px(this.geo.btnSize))
      .padding({ left: px(this.textPaddingX()), right: px(this.textPaddingX()) })
      .borderRadius(px(this.geo.btnSize / 2))
      .backgroundColor(this.pressed ? $r('app.color.kb_press') : Color.Transparent)
      .rotate({ angle: this.angle })
      .onClick(() => {
        if (this.disabled) {
          return;
        }
        triggerHaptic('press');
        this.onTap();
      })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressed = true;
          this.startY = event.changedTouches[0].y;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressed = false;
          if (event.type === TouchType.Up && this.swipeDownEnabled &&
            event.changedTouches[0].y - this.startY > HIDE_SWIPE_RATIO * this.geo.barRowH / this.geo.density) {
            this.onSwipeDown();
          }
        }
      })
  }
}

/** 选择器的分类标签：选中项文字全不透明，其余半透明 */
@Component
struct CategoryTab {
  @Require @Prop geo: KeyboardGeometry;
  @Require @Prop tabW: number;
  @Prop label: string = '';
  @Prop isIcon: boolean = false;
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.label)
      .fontSize(px(this.isIcon ? this.geo.iconFont : this.geo.barTextFont))
      .fontWeight(FontWeight.Medium)
      .fontFamily(this.isIcon ? FONT_ICON : FONT_KEY)
      .fontColor(this.active ? $r('app.color.kb_text') : $r('app.color.kb_text_half'))
      .textAlign(TextAlign.Center)
      .width(px(this.tabW)).height('100%')
      .onClick(() => {
        if (!this.active) {
          triggerHaptic('press');
          this.onTap();
        }
      })
  }
}

/**
 * 工具栏条（KawaiiBar），高度与键行相同，状态机移植自 fcitx5-android 的 KawaiiBarStateMachine：
 * - title：选择器窗口显示分类标签；剪贴板与文本编辑窗口显示返回键与标题；
 * - candidate：下部是候选行（候选靠左排列、自然宽度）与展开候选键，上部预编辑行的高度留给左上角的气泡；
 * - idle：收起时左侧是展开工具栏键，右侧是收起键盘键，中间为剪贴板建议或未读剪贴板的粘贴控件；
 *   展开后七个按钮均分宽度：展开/收起、撤销、重做、文本编辑、剪贴板、设置、收起键盘。
 * 键盘窗口的左上角有一个方案标签气泡（modeLabel）：组合输入中显示编码，其余显示当前方案或 English；
 * 它骑在条顶部的预编辑行上，不占按键与控件行的高度。
 */
@Component
export struct TopBar {
  @Require @Prop @Watch('onGeoChange') geo: KeyboardGeometry;
  /** 方案标签气泡的默认文字：虎码 / 虎词 / 拼音 / English */
  @Require @Prop modeLabel: string;
  @Prop window: WindowId = 'keyboard';
  @Prop pickerKind: PickerKind = 'symbol';
  @Prop activeCategory: number = 1;
  onSelectCategory: (index: number) => void = (_index: number) => {};
  onOpenWindow: (window: WindowId) => void = (_window: WindowId) => {};
  onCollapseCandidates: () => void = () => {};
  onClearClipboard: () => void = () => {};

  @State codeBuffer: string = '';
  @State candidates: string[] = [];
  @State toolbarShown: boolean = false;
  @State menuAngle: number = -90;
  @State unread: boolean = false;
  @State suggestion: string = '';
  @State undoable: boolean = false;
  @State redoable: boolean = false;
  @State reverseMode: boolean = false;
  /** 清空剪贴板需要连续点击两次：第一次进入待确认状态 */
  @State clearArmed: boolean = false;
  private toolbarDefault: boolean = false;
  private pasteToolbarState: boolean | null = null;
  private suggestionTimer: number = -1;
  private clearTimer: number = -1;
  private unsubscribeRefresh: (() => void) | null = null;
  private unsubscribeUnread: (() => void) | null = null;
  private unsubscribeSuggestion: (() => void) | null = null;

  aboutToAppear(): void {
    this.toolbarDefault = this.geo.toolbarExpanded;
    this.toolbarShown = this.toolbarDefault;
    this.menuAngle = this.toolbarShown ? 90 : -90;
    this.reverseMode = isPinyinReverse();
    this.unsubscribeRefresh = subscribeRefresh(() => {
      this.codeBuffer = getBuffer();
      this.candidates = getCandidates();
      this.undoable = canUndo();
      this.redoable = canRedo();
      this.reverseMode = isPinyinReverse();
      this.applyUnread(this.unread);
    });
    this.unsubscribeUnread = subscribeUnreadClipboard((hasNew: boolean) => {
      this.applyUnread(hasNew);
    });
    this.unsubscribeSuggestion = subscribeClipboardSuggestion((text: string) => {
      this.applySuggestion(text);
    });
  }

  aboutToDisappear(): void {
    if (this.unsubscribeRefresh) {
      this.unsubscribeRefresh();
      this.unsubscribeRefresh = null;
    }
    if (this.unsubscribeUnread) {
      this.unsubscribeUnread();
      this.unsubscribeUnread = null;
    }
    if (this.unsubscribeSuggestion) {
      this.unsubscribeSuggestion();
      this.unsubscribeSuggestion = null;
    }
    this.cancelSuggestionTimer();
    if (this.clearTimer !== -1) {
      clearTimeout(this.clearTimer);
      this.clearTimer = -1;
    }
  }

  private setToolbarState(shown: boolean): void {
    this.toolbarShown = shown;
    this.menuAngle = shown ? 90 : -90;
  }

  /** 未读粘贴按钮强制收起工具栏，处理完成后恢复用户之前的状态 */
  private applyUnread(hasNew: boolean): void {
    if (hasNew) {
      if (this.pasteToolbarState === null) {
        this.pasteToolbarState = this.toolbarShown;
      }
      this.setToolbarState(false);
    } else if (this.pasteToolbarState !== null) {
      const restore = this.pasteToolbarState;
      this.pasteToolbarState = null;
      this.setToolbarState(restore);
    }
    this.unread = hasNew;
  }

  /** 设置里的“默认展开工具栏”变化时同步到当前状态 */
  private onGeoChange(): void {
    if (this.geo.toolbarExpanded !== this.toolbarDefault) {
      this.toolbarDefault = this.geo.toolbarExpanded;
      if (this.unread) {
        this.pasteToolbarState = this.toolbarDefault;
        this.setToolbarState(false);
      } else {
        this.pasteToolbarState = null;
        this.setToolbarState(this.toolbarDefault);
      }
    }
  }

  /** 清空剪贴板：第一次点击变为待确认，3 秒内再次点击才执行 */
  private clearButtonWidth(): number {
    return Math.round((this.clearArmed ? 88 : 56) * this.geo.density);
  }

  private tapClear(): void {
    if (this.clearArmed) {
      clearTimeout(this.clearTimer);
      this.clearTimer = -1;
      this.clearArmed = false;
      this.onClearClipboard();
      return;
    }
    this.clearArmed = true;
    this.clearTimer = setTimeout(() => {
      this.clearTimer = -1;
      this.clearArmed = false;
    }, CLEAR_CONFIRM_MS);
  }

  private cancelSuggestionTimer(): void {
    if (this.suggestionTimer !== -1) {
      clearTimeout(this.suggestionTimer);
      this.suggestionTimer = -1;
    }
  }

  /** 剪贴板建议显示 30 秒后自动消失 */
  private applySuggestion(text: string): void {
    this.cancelSuggestionTimer();
    this.suggestion = text;
    if (text.length === 0) {
      return;
    }
    this.suggestionTimer = setTimeout(() => {
      this.suggestionTimer = -1;
      this.suggestion = '';
    }, CLIPBOARD_SUGGESTION_TIMEOUT_MS);
  }

  private barState(): BarState {
    if (this.window === 'symbol' || this.window === 'emoji' || this.window === 'emoticon' ||
      this.window === 'clipboard' || this.window === 'edit') {
      return 'title';
    }
    if (this.codeBuffer.length > 0 && this.candidates.length > 0) {
      return 'candidate';
    }
    return 'idle';
  }

  /** 收起状态下中间区域的显示内容 */
  private idleBody(): string {
    if (this.unread) {
      return 'paste';
    }
    return this.suggestion.length > 0 ? 'suggestion' : 'empty';
  }

  private toggleToolbar(): void {
    this.pasteToolbarState = null;
    this.getUIContext().animateTo({ duration: IDLE_ANIMATION_MS, curve: Curve.EaseInOut }, () => {
      this.setToolbarState(!this.toolbarShown);
    });
  }

  /** 粘贴控件点击：授权成功后读取系统剪贴板直接上屏，并开启本次会话的自动记录 */
  private handlePaste(result: PasteButtonOnClickResult, error?: BusinessError<void>): void {
    if (result !== PasteButtonOnClickResult.SUCCESS) {
      hilog.warn(DOMAIN, TAG, 'PasteButton authorization failed: result=%{public}d code=%{public}d message=%{public}s',
        result, error ? error.code : 0, error ? error.message : '');
      return;
    }
    triggerHaptic('press');
    markPasteAuthorized();
    readCurrentPasteboard().then((text: string) => {
      if (text.length > 0) {
        inputDirectText(text);
        // 刚粘贴过的内容不再作为建议显示
        dismissClipboardSuggestion();
      }
    });
  }

  /** 点击剪贴板建议：上屏该文本并结束建议 */
  private pasteSuggestion(): void {
    triggerHaptic('press');
    const text = this.suggestion;
    dismissClipboardSuggestion();
    if (text.length > 0) {
      inputDirectText(text);
    }
  }

  private openSettings(): void {
    const host = this.getUIContext().getHostContext();
    if (!host) {
      hilog.error(DOMAIN, TAG, 'Host context unavailable, cannot open settings');
      return;
    }
    const want: Want = { bundleName: BUNDLE_NAME, abilityName: SETTINGS_ABILITY };
    (host as InputMethodExtensionContext).startAbility(want).catch((err: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'Open settings failed: %{public}s', err.message);
    });
  }

  private toolItems(): ToolItem[] {
    const items: ToolItem[] = [
      { key: 'expand', icon: ICON_CHEVRON_DOWN },
      { key: 'undo', icon: ICON_UNDO },
      { key: 'redo', icon: ICON_REDO },
      { key: 'edit', icon: ICON_TEXT_EDIT },
      { key: 'clipboard', icon: ICON_CLIPBOARD },
      { key: 'settings', icon: ICON_SETTINGS },
      { key: 'hide', icon: ICON_HIDE_KEYBOARD }
    ];
    return items;
  }

  private onToolTap(key: string): void {
    if (key === 'expand') {
      this.toggleToolbar();
    } else if (key === 'undo') {
      undoLastEdit();
    } else if (key === 'redo') {
      redoLastEdit();
    } else if (key === 'edit') {
      this.onOpenWindow('edit');
    } else if (key === 'clipboard') {
      this.onOpenWindow('clipboard');
    } else if (key === 'settings') {
      this.openSettings();
    } else if (key === 'hide') {
      hideKeyboard();
    }
  }

  /** 工具栏按钮均分条内宽度 */
  private toolWidth(): number {
    return Math.floor((this.geo.w - 2 * this.geo.barInset) / this.toolItems().length);
  }

  /** 选择器分类标签：第 0 项是最近使用，其后是各分类 */
  private tabLabels(): string[] {
    const labels: string[] = [RECENT_CATEGORY_LABEL];
    for (const category of pickerCategories(this.pickerKind)) {
      labels.push(category.label);
    }
    return labels;
  }

  private tabWidth(): number {
    return Math.floor((this.geo.w - 2 * this.geo.barInset) / this.tabLabels().length);
  }

  /** 候选行显示的候选；展开候选窗口接管全部候选后候选行留空 */
  private displayedCandidates(): string[] {
    return this.window === 'expanded' ? [] : this.candidates.slice(0, this.geo.candSpanCount);
  }

  private hasMoreCandidates(): boolean {
    return this.candidates.length > this.geo.candSpanCount;
  }

  /** 单个候选的最大宽度（px） */
  private candidateMaxWidth(): number {
    const available = this.geo.w - 2 * this.geo.barInset - this.geo.btnSize;
    return Math.round(CANDIDATE_MAX_WIDTH_RATIO * available);
  }

  /** 方案标签气泡的文字：组合输入中显示编码，其余显示当前方案或 English */
  private pillText(): string {
    return this.codeBuffer.length > 0 ? this.codeBuffer : this.modeLabel;
  }

  /** 气泡高度占满预编辑行，预编辑行不足 20vp 时取 20vp */
  private pillHeight(): number {
    return Math.max(this.geo.preeditH, Math.round(PILL_MIN_VP * this.geo.density));
  }

  /** 气泡文字字号：与预编辑文字相同 */
  private pillFont(): number {
    return this.geo.preeditFont;
  }

  private pillPadding(): number {
    return Math.round(PILL_PADDING_VP * this.geo.density);
  }

  /** 纯 ASCII 的气泡文字（编码、English）用 Noto Sans，方案名用霞鹜文楷 */
  private pillFontFamily(): string {
    for (let i = 0; i < this.pillText().length; i++) {
      const code = this.pillText().charCodeAt(i);
      if (code < 32 || code > 126) {
        return FONT_TEXT;
      }
    }
    return FONT_KEY;
  }

  /** 左上角的方案标签气泡：骑在条顶部的预编辑行上，不响应触摸 */
  @Builder
  modePill() {
    Row() {
      Text(this.pillText())
        .fontSize(px(this.pillFont())).fontColor($r('app.color.kb_text_second'))
        .fontFamily(this.pillFontFamily())
        .decoration({
          type: this.reverseMode ? TextDecorationType.Underline : TextDecorationType.None,
          color: $r('app.color.kb_text_second')
        })
        .maxLines(1)
    }
    .height(px(this.pillHeight()))
    .padding({ left: px(this.pillPadding()), right: px(this.pillPadding()) })
    .borderRadius(px(this.pillHeight() / 2))
    .backgroundColor($r('app.color.kb_bg'))
    .margin({ left: px(this.geo.barInset) })
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  candidateCell(ch: string) {
    Row() {
      Column()
        .width(px(this.geo.dividerW)).height('60%')
        .backgroundColor($r('app.color.kb_divider'))
      Text(getCandidateDisplay(ch))
        .fontSize(px(this.geo.candFont)).fontColor($r('app.color.kb_text')).fontFamily(FONT_TEXT)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: px(this.candidateMaxWidth()) })
        .padding({
          left: px(Math.round(CANDIDATE_PADDING_VP * this.geo.density)),
          right: px(Math.round(CANDIDATE_PADDING_VP * this.geo.density))
        })
    }
    .height('100%')
    .onClick(() => {
      triggerHaptic('press');
      inputSelectCandidate(ch);
    })
  }

  @Builder
  candidateRow() {
    Column() {
      // 预编辑行：编码显示在左上角的方案标签气泡里，这里只留出同一高度的空白带
      Row()
        .width('100%').height(px(this.geo.preeditH))

      // 候选行：候选靠左、自然宽度，超出时可横向滚动；右侧是展开候选键
      Row() {
        Scroll() {
          Row() {
            ForEach(this.displayedCandidates(), (ch: string, index: number) => {
              this.candidateCell(ch)
            }, (ch: string, index: number) => `${index}_${ch}`)
          }
          .height('100%')
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.Start)
        .layoutWeight(1)
        .height(px(this.geo.barRowH))

        // 展开候选键：没有更多候选时不可见但占位
        Row() {
          ToolButton({
            geo: this.geo,
            label: this.window === 'expanded' ? ICON_CHEVRON_UP : ICON_CHEVRON_DOWN,
            swipeDownEnabled: true,
            onSwipeDown: () => {
              hideKeyboard();
            },
            onTap: () => {
              if (this.window === 'expanded') {
                this.onCollapseCandidates();
              } else {
                this.onOpenWindow('expanded');
              }
            }
          })
        }
        .visibility(this.hasMoreCandidates() || this.window === 'expanded' ? Visibility.Visible : Visibility.Hidden)
      }
      .width('100%').height(px(this.geo.barRowH))
      .padding({ left: px(this.geo.barInset), right: px(this.geo.barInset) })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%').height(px(this.geo.stripH))
    .backgroundColor($r('app.color.kb_strip'))
  }

  @Builder
  pickerTitleRow() {
    Row() {
      ForEach(this.tabLabels(), (label: string, index: number) => {
        CategoryTab({
          geo: this.geo,
          tabW: this.tabWidth(),
          label: index === 0 ? ICON_CLOCK : label,
          isIcon: index === 0,
          active: this.activeCategory === index,
          onTap: () => {
            this.onSelectCategory(index);
          }
        })
      }, (label: string, index: number) => `${index}_${label}`)
    }
    .width('100%').height(px(this.geo.stripH))
    .padding({ left: px(this.geo.barInset), right: px(this.geo.barInset) })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.kb_strip'))
  }

  /** 剪贴板与文本编辑窗口的标题行：返回键、标题，剪贴板窗口带清空键 */
  @Builder
  windowTitleRow(title: string, clearable: boolean) {
    Row() {
      ToolButton({
        geo: this.geo,
        label: ICON_ARROW_LEFT,
        onTap: () => {
          this.onOpenWindow('keyboard');
        }
      })
      Text(title)
        .fontSize(px(this.geo.barTextFont)).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.kb_text')).fontFamily(FONT_KEY)
        .height(px(this.geo.btnSize))
        .padding({ left: px(Math.round(8 * this.geo.density)) })
        .layoutWeight(1)
      if (clearable) {
        ToolButton({
          geo: this.geo,
          label: this.clearArmed ? '确定清空' : '清空',
          isIcon: false,
          buttonWidth: this.clearButtonWidth(),
          onTap: () => {
            this.tapClear();
          }
        })
      }
    }
    .width('100%').height(px(this.geo.stripH))
    .padding({ left: px(this.geo.barInset), right: px(this.geo.barInset) })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.kb_strip'))
  }

  /** 展开后的工具栏：七个按钮均分宽度 */
  @Builder
  toolbarRow() {
    Row() {
      ForEach(this.toolItems(), (item: ToolItem) => {
        ToolButton({
          geo: this.geo,
          label: item.icon,
          buttonWidth: this.toolWidth(),
          angle: item.key === 'expand' ? this.menuAngle : 0,
          disabled: (item.key === 'undo' && !this.undoable) || (item.key === 'redo' && !this.redoable),
          swipeDownEnabled: item.key === 'hide',
          onSwipeDown: () => {
            hideKeyboard();
          },
          onTap: () => {
            this.onToolTap(item.key);
          }
        })
      }, (item: ToolItem) => item.key)
    }
    .width('100%').height(px(this.geo.stripH))
    .padding({ left: px(this.geo.barInset), right: px(this.geo.barInset) })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.kb_strip'))
    .transition(TransitionEffect.opacity(0).animation({ duration: IDLE_ANIMATION_MS }))
  }

  /** 收起时的空闲界面 */
  @Builder
  idleRow() {
    Row() {
      ToolButton({
        geo: this.geo,
        label: ICON_CHEVRON_DOWN,
        angle: this.menuAngle,
        onTap: () => {
          this.toggleToolbar();
        }
      })
      Stack({ alignContent: Alignment.Center }) {
        if (this.idleBody() === 'suggestion') {
          Row() {
            Row() {
              Text(ICON_CLIPBOARD)
                .fontSize(px(Math.round(this.geo.iconFont * 0.8))).fontFamily(FONT_ICON)
                .fontColor($r('app.color.kb_text_second'))
              Text(this.suggestion)
                .fontSize(px(this.geo.barTextFont)).fontColor($r('app.color.kb_text_second')).fontFamily(FONT_TEXT)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: px(Math.round(120 * this.geo.density)) })
                .margin({ left: px(Math.round(4 * this.geo.density)) })
            }
            .height(px(this.geo.btnSize))
            .padding({ left: px(Math.round(4 * this.geo.density)), right: px(Math.round(4 * this.geo.density)) })
            .onClick(() => {
              this.pasteSuggestion();
            })
            ToolButton({
              geo: this.geo,
              label: ICON_CLOSE,
              onTap: () => {
                dismissClipboardPrompt();
              }
            })
          }
          .height(px(this.geo.btnSize))
          .borderRadius(px(this.geo.btnSize / 2))
          .backgroundColor($r('app.color.kb_bg'))
        } else if (this.idleBody() === 'paste') {
          // 有新的复制内容但尚未读取：粘贴控件读取并上屏。
          // 高度、宽度、字号保持控件按内容自适应的默认值：文字显示不完整时系统不授权
          Row() {
            PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
              .fontColor($r('app.color.kb_text'))
              .iconColor($r('app.color.kb_text'))
              .backgroundColor($r('app.color.kb_bg'))
              .onClick((_event: ClickEvent, result: PasteButtonOnClickResult, error?: BusinessError<void>) => {
                this.handlePaste(result, error);
              })
            ToolButton({
              geo: this.geo,
              label: ICON_CLOSE,
              onTap: () => {
                dismissClipboardPrompt();
              }
            })
          }
          .height(px(this.geo.btnSize))
        }
      }
      .layoutWeight(1)
      .height(px(this.geo.stripH))
      ToolButton({
        geo: this.geo,
        label: ICON_HIDE_KEYBOARD,
        swipeDownEnabled: true,
        onSwipeDown: () => {
          hideKeyboard();
        },
        onTap: () => {
          hideKeyboard();
        }
      })
    }
    .width('100%').height(px(this.geo.stripH))
    .padding({ left: px(this.geo.barInset), right: px(this.geo.barInset) })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.kb_strip'))
    .transition(TransitionEffect.opacity(0).animation({ duration: IDLE_ANIMATION_MS }))
  }

  build() {
    if (this.barState() === 'title') {
      if (this.window === 'clipboard') {
        this.windowTitleRow('剪贴板', true)
      } else if (this.window === 'edit') {
        this.windowTitleRow('文本编辑', false)
      } else {
        this.pickerTitleRow()
      }
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.barState() === 'candidate') {
          this.candidateRow()
        } else {
          Stack({ alignContent: Alignment.Center }) {
            if (this.toolbarShown) {
              this.toolbarRow()
            } else {
              this.idleRow()
            }
          }
          .width('100%').height(px(this.geo.stripH))
        }
        this.modePill()
      }
      .width('100%').height(px(this.geo.stripH))
    }
  }
}
