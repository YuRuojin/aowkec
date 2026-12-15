import { KeyboardGeometry, px } from '../common/LayoutMetrics';
import { KeyCell } from './KeyCell';
import {
  ICON_ARROW_DOWN, ICON_ARROW_LEFT, ICON_ARROW_RIGHT, ICON_ARROW_UP, ICON_CLOSE, ICON_DELETE,
  ICON_REDO, ICON_SELECT_ALL, ICON_SELECT_LEFT, ICON_SELECT_RIGHT, ICON_UNDO
} from '../common/Fonts';
import {
  undoLastEdit, redoLastEdit, moveCursorDirection, selectByDirection, selectAllText,
  deleteBeforeCursor, inputDirectText
} from '../common/InputState';
import { dismissClipboardSuggestion, markPasteAuthorized, readCurrentPasteboard } from '../common/ClipboardManager';
import { triggerHaptic } from '../common/HapticSettings';
import { inputMethodEngine } from '@kit.IMEKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'TextEditWindow';

/** 每行的按键数与行数 */
const COLUMNS: number = 4;
const ROWS: number = 3;
/** 按键间距与窗口四周留白（vp） */
const GAP_VP: number = 6;
const PADDING_VP: number = 8;
/** 图标字号相对工具栏图标字号的比例 */
const ICON_SIZE_RATIO = 0.9;

/** 文本编辑动作 */
interface EditAction {
  key: string;
  icon: string;
  label: string;
  run: () => void;
}

/**
 * 文本编辑窗口（TextEditingFragment）：4 列按键。
 * 撤销与重做针对本次输入会话里由输入法完成的插入、删除；光标移动与选区扩展通过 InputClient 的
 * moveCursor / selectByMovement / selectByRange 完成；粘贴走 PasteButton 安全控件。
 * 标题行（返回键、标题）由工具栏条提供。
 */
@Component
export struct TextEditWindow {
  @Require @Prop geo: KeyboardGeometry;
  onClose: () => void = () => {};

  private actions(): EditAction[][] {
    const rows: EditAction[][] = [
      [
        { key: 'undo', icon: ICON_UNDO, label: '撤销', run: () => {
          undoLastEdit();
        } },
        { key: 'redo', icon: ICON_REDO, label: '重做', run: () => {
          redoLastEdit();
        } },
        { key: 'selectAll', icon: ICON_SELECT_ALL, label: '全选', run: () => {
          selectAllText();
        } }
      ],
      [
        { key: 'selectLeft', icon: ICON_SELECT_LEFT, label: '向左选', run: () => {
          selectByDirection(inputMethodEngine.Direction.CURSOR_LEFT);
        } },
        { key: 'selectRight', icon: ICON_SELECT_RIGHT, label: '向右选', run: () => {
          selectByDirection(inputMethodEngine.Direction.CURSOR_RIGHT);
        } },
        { key: 'moveLeft', icon: ICON_ARROW_LEFT, label: '左移', run: () => {
          moveCursorDirection(inputMethodEngine.Direction.CURSOR_LEFT);
        } },
        { key: 'moveRight', icon: ICON_ARROW_RIGHT, label: '右移', run: () => {
          moveCursorDirection(inputMethodEngine.Direction.CURSOR_RIGHT);
        } }
      ],
      [
        { key: 'moveUp', icon: ICON_ARROW_UP, label: '上移', run: () => {
          moveCursorDirection(inputMethodEngine.Direction.CURSOR_UP);
        } },
        { key: 'moveDown', icon: ICON_ARROW_DOWN, label: '下移', run: () => {
          moveCursorDirection(inputMethodEngine.Direction.CURSOR_DOWN);
        } },
        { key: 'delete', icon: ICON_DELETE, label: '删除', run: () => {
          deleteBeforeCursor();
        } },
        { key: 'close', icon: ICON_CLOSE, label: '关闭', run: () => {
          this.onClose();
        } }
      ]
    ];
    return rows;
  }

  private gap(): number {
    return Math.round(GAP_VP * this.geo.density);
  }

  private windowPadding(): number {
    return Math.round(PADDING_VP * this.geo.density);
  }

  private cellW(): number {
    return Math.floor((this.geo.w - 2 * this.windowPadding() - (COLUMNS - 1) * this.gap()) / COLUMNS);
  }

  private cellH(): number {
    return Math.floor((4 * this.geo.rowH - 2 * this.windowPadding() - (ROWS - 1) * this.gap()) / ROWS);
  }

  /** 按键左边缘：第 0 行末格留给粘贴控件 */
  private cellX(col: number): number {
    return this.windowPadding() + col * (this.cellW() + this.gap());
  }

  private cellY(row: number): number {
    return this.geo.stripH + this.windowPadding() + row * (this.cellH() + this.gap());
  }

  private iconSize(): number {
    return Math.round(this.geo.iconFont * ICON_SIZE_RATIO);
  }

  /** 粘贴控件点击：授权成功后读取系统剪贴板并上屏 */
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
        dismissClipboardSuggestion();
      }
    });
  }

  @Builder
  editRow(row: number) {
    Row() {
      ForEach(this.actions()[row], (action: EditAction, col: number) => {
        KeyCell({
          geo: this.geo,
          cellW: this.cellW(),
          cellH: this.cellH(),
          cellX: this.cellX(col),
          cellY: this.cellY(row),
          boundTop: this.geo.stripH,
          kind: 'iconLabel',
          variant: row === 0 ? 'alt' : 'normal',
          label: action.label,
          icon: action.icon,
          fontPx: this.iconSize(),
          onPrimary: () => {
            action.run();
          }
        })
      }, (action: EditAction) => action.key)
      if (row === 0) {
        // 高度与字号保持控件按内容自适应的默认值：文字显示不完整时系统不授权
        PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
          .width(this.getUIContext().px2vp(this.cellW()))
          .fontColor($r('app.color.kb_on_accent'))
          .iconColor($r('app.color.kb_on_accent'))
          .backgroundColor($r('app.color.kb_accent'))
          .onClick((_event: ClickEvent, result: PasteButtonOnClickResult, error?: BusinessError<void>) => {
            this.handlePaste(result, error);
          })
      }
    }
    .width('100%').height(px(this.cellH()))
    .padding({ left: px(this.windowPadding()), right: px(this.windowPadding()) })
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      this.editRow(0)
      Row().width('100%').height(px(this.gap()))
      this.editRow(1)
      Row().width('100%').height(px(this.gap()))
      this.editRow(2)
    }
    .width('100%').height(px(4 * this.geo.rowH))
    .padding({ top: px(this.windowPadding()) })
    .backgroundColor($r('app.color.kb_strip'))
  }
}
