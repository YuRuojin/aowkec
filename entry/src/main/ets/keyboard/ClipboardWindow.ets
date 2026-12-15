import { KeyboardGeometry, px } from '../common/LayoutMetrics';
import { FONT_KEY, FONT_TEXT } from '../common/Fonts';
import {
  ClipboardItem, getClipboardItems, removeClipboardItem, addClipboardItem, subscribeClipboardChange
} from '../common/ClipboardHistory';
import { inputDirectText } from '../common/InputState';
import { extractVerifyCode } from '../common/VerifyCode';
import { triggerHaptic } from '../common/HapticSettings';

/** 撤销提示条的显示时长（ms） */
const UNDO_SHOW_MS = 3000;
/** 卡片横向拖动超过这个比例时删除 */
const SWIPE_DELETE_RATIO = 0.4;

/**
 * 剪贴板条目卡片（ClipboardEntryUi）：键帽底色卡片，最多显示 4 行；
 * 点击上屏；左右拖动超过阈值后删除并显示撤销提示。
 */
@Component
struct ClipCard {
  @Require @Prop geo: KeyboardGeometry;
  @Require @Prop item: ClipboardItem;
  @Prop swipeEnabled: boolean = true;
  onPaste: (text: string) => void = (_text: string) => {};
  onDelete: (item: ClipboardItem) => void = (_item: ClipboardItem) => {};

  @State offsetX: number = 0;
  @State dragging: boolean = false;

  private maxOffset(): number {
    return SWIPE_DELETE_RATIO * this.geo.w;
  }

  build() {
    Text(this.item.text)
      .fontSize(px(this.geo.clipboardFont)).fontColor($r('app.color.kb_text')).fontFamily(FONT_TEXT)
      .maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
      .constraintSize({ minHeight: px(Math.round(30 * this.geo.density)) })
      .padding({
        left: px(Math.round(8 * this.geo.density)), right: px(Math.round(8 * this.geo.density)),
        top: px(Math.round(4 * this.geo.density)), bottom: px(Math.round(4 * this.geo.density))
      })
      .borderRadius(px(this.geo.clipboardRadius))
      .backgroundColor($r('app.color.kb_bg'))
      .opacity(this.dragging ? 0.6 : 1)
      .translate({ x: px(this.offsetX) })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal, distance: 8 })
          .onActionStart(() => {
            this.dragging = true;
          })
          .onActionUpdate((event: GestureEvent) => {
            this.offsetX = event.offsetX * this.geo.density;
          })
          .onActionEnd(() => {
            this.dragging = false;
            if (Math.abs(this.offsetX) > this.maxOffset()) {
              this.onDelete(this.item);
            }
            this.getUIContext().animateTo({ duration: 150 }, () => {
              this.offsetX = 0;
            });
          })
          .onActionCancel(() => {
            this.dragging = false;
            this.offsetX = 0;
          })
      )
      .onClick(() => {
        triggerHaptic('press');
        this.onPaste(this.item.text);
      })
  }
}

/**
 * 剪贴板窗口（ClipboardWindow）：最新一条含验证码时顶部显示一键填入行；
 * 其下是两列瀑布流卡片，间距 4vp；删除后底部显示撤销提示。
 * 标题栏（返回、标题、清空）由工具栏条提供。
 */
@Component
export struct ClipboardWindow {
  @Require @Prop geo: KeyboardGeometry;

  @State items: ClipboardItem[] = [];
  @State undoItem: ClipboardItem | null = null;
  private undoTimer: number = -1;
  private unsubscribe: (() => void) | null = null;

  aboutToAppear(): void {
    this.items = getClipboardItems();
    this.unsubscribe = subscribeClipboardChange((items: ClipboardItem[]) => {
      this.items = items;
    });
  }

  aboutToDisappear(): void {
    if (this.unsubscribe) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
    this.cancelUndoTimer();
  }

  private cancelUndoTimer(): void {
    if (this.undoTimer !== -1) {
      clearTimeout(this.undoTimer);
      this.undoTimer = -1;
    }
  }

  private deleteItem(item: ClipboardItem): void {
    removeClipboardItem(item);
    this.undoItem = item;
    this.cancelUndoTimer();
    this.undoTimer = setTimeout(() => {
      this.undoTimer = -1;
      this.undoItem = null;
    }, UNDO_SHOW_MS);
  }

  private undoDelete(): void {
    const item = this.undoItem;
    this.cancelUndoTimer();
    this.undoItem = null;
    if (item) {
      addClipboardItem(item.text, item.changeCount);
    }
  }

  /** 最新一条记录里的验证码（没有时为空字符串） */
  private verifyCode(): string {
    return this.items.length > 0 ? extractVerifyCode(this.items[0].text) : '';
  }

  /** 列表区高度：窗口高度减去验证码提示行 */
  private listHeight(): number {
    return this.verifyCode().length > 0
      ? 4 * this.geo.rowH - this.geo.btnSize - this.geo.clipboardGap : 4 * this.geo.rowH;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        if (this.verifyCode().length > 0) {
          // 最新一条含验证码：一键填入
          Row() {
            Text(`验证码 ${this.verifyCode()}`)
              .fontSize(px(this.geo.candFont)).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.kb_on_accent')).fontFamily(FONT_KEY)
            Blank()
            Text('点击填入')
              .fontSize(px(this.geo.barTextFont)).fontColor($r('app.color.kb_on_accent')).fontFamily(FONT_KEY)
          }
          .width('100%').height(px(this.geo.btnSize))
          .padding({ left: px(this.geo.clipboardGap), right: px(this.geo.clipboardGap) })
          .alignItems(VerticalAlign.Center)
          .backgroundColor($r('app.color.kb_accent'))
          .onClick(() => {
            triggerHaptic('press');
            inputDirectText(this.verifyCode());
          })
        }

        if (this.items.length === 0) {
          Column() {
            Text('暂无粘贴记录')
              .fontSize(px(this.geo.candFont)).fontColor($r('app.color.kb_text')).fontFamily(FONT_KEY)
            Text('点击工具栏的粘贴按钮后，粘贴过的内容会记录在这里')
              .fontSize(px(this.geo.hintFont)).fontColor($r('app.color.kb_text_second')).fontFamily(FONT_KEY)
              .margin({ top: px(this.geo.clipboardGap) })
              .padding({ left: px(Math.round(24 * this.geo.density)), right: px(Math.round(24 * this.geo.density)) })
              .textAlign(TextAlign.Center)
          }
          .width('100%').height(px(this.listHeight()))
          .justifyContent(FlexAlign.Center)
        } else {
          WaterFlow() {
            ForEach(this.items, (item: ClipboardItem) => {
              FlowItem() {
                ClipCard({
                  geo: this.geo,
                  item: item,
                  onPaste: (text: string) => {
                    inputDirectText(text);
                  },
                  onDelete: (target: ClipboardItem) => {
                    this.deleteItem(target);
                  }
                })
              }
            }, (item: ClipboardItem, index: number) => `${index}_${item.text.length}_${item.text.substring(0, 16)}`)
          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(this.getUIContext().px2vp(this.geo.clipboardGap))
          .rowsGap(this.getUIContext().px2vp(this.geo.clipboardGap))
          .width('100%').height(px(this.listHeight()))
          .padding(this.getUIContext().px2vp(this.geo.clipboardGap))
          .scrollBar(BarState.Off)
        }
      }
      .width('100%').height('100%')

      if (this.undoItem !== null) {
        Row() {
          Text('已删除 1 项')
            .fontSize(px(this.geo.barTextFont)).fontColor($r('app.color.kb_text')).fontFamily(FONT_KEY)
            .layoutWeight(1)
          Text('撤销')
            .fontSize(px(this.geo.barTextFont)).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.kb_accent')).fontFamily(FONT_KEY)
            .padding({ left: px(Math.round(16 * this.geo.density)), right: px(Math.round(16 * this.geo.density)) })
            .height('100%')
            .onClick(() => {
              this.undoDelete();
            })
        }
        .height(px(this.geo.btnSize))
        .padding({ left: px(Math.round(16 * this.geo.density)) })
        .borderRadius(px(this.geo.keyRadius))
        .backgroundColor($r('app.color.kb_popup'))
        .margin({ left: px(Math.round(24 * this.geo.density)), right: px(Math.round(24 * this.geo.density)),
          bottom: px(Math.round(16 * this.geo.density)) })
      }
    }
    .width('100%').height(px(4 * this.geo.rowH))
    .backgroundColor($r('app.color.kb_strip'))
  }
}
