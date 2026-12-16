import { KeyboardGeometry, px } from '../common/LayoutMetrics';
import { getCandidates, getCandidateDisplay, inputSelectCandidate, subscribeRefresh } from '../common/InputState';
import { FONT_TEXT } from '../common/Fonts';
import { triggerHaptic } from '../common/HapticSettings';

/**
 * 展开候选窗口（GridExpandedCandidateWindow）：全部候选按行排布，
 * 每行 candSpanCount 个候选，行高与键行相同，可上下滚动；点击上屏。
 */
@Component
export struct ExpandedCandidateWindow {
  @Require @Prop geo: KeyboardGeometry;

  @State candidates: string[] = [];
  private unsubscribe: (() => void) | null = null;

  aboutToAppear(): void {
    this.candidates = getCandidates();
    this.unsubscribe = subscribeRefresh(() => {
      this.candidates = getCandidates();
    });
  }

  aboutToDisappear(): void {
    if (this.unsubscribe) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
  }

  /** 把候选按每行个数切成行 */
  private rows(): string[][] {
    const rows: string[][] = [];
    for (let i = 0; i < this.candidates.length; i += this.geo.candSpanCount) {
      rows.push(this.candidates.slice(i, i + this.geo.candSpanCount));
    }
    return rows;
  }

  build() {
    List() {
      ForEach(this.rows(), (row: string[], rowIndex: number) => {
        ListItem() {
          Row() {
            ForEach(row, (ch: string, col: number) => {
              Text(getCandidateDisplay(ch))
                .fontSize(px(this.geo.candFont)).fontColor($r('app.color.kb_text')).fontFamily(FONT_TEXT)
                .textAlign(TextAlign.Center).maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .height('100%')
                .layoutWeight(1)
                .padding({ left: px(Math.round(4 * this.geo.density)), right: px(Math.round(4 * this.geo.density)) })
                .onClick(() => {
                  triggerHaptic('press');
                  inputSelectCandidate(ch);
                })
            }, (ch: string, col: number) => `${rowIndex}_${col}_${ch}`)
          }
          .width('100%').height(px(this.geo.rowH))
        }
      }, (row: string[], rowIndex: number) => `${rowIndex}_${row.join(',')}`)
    }
    .width('100%').height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor($r('app.color.kb_strip'))
  }
}
