import {
  getCandidates, getBuffer, isEnglishMode, inputSelectCandidate,
  refreshInputState, setOnRefresh, setOnToolbarLayer, ToolbarLayer
} from '../common/InputState';
import { triggerKeyHaptic } from '../inputmethod/InputMethodService';

@Entry
@Component
struct PhysicalKeyboardStatusBar {
  @State candidates: string[] = [];
  @State codeBuffer: string = '';
  @State toolbarLayer: ToolbarLayer = ToolbarLayer.COLLAPSED;
  @State englishMode: boolean = false;
  private fontRegistered: boolean = false;

  aboutToAppear(): void {
    this.registerFonts();
    setOnRefresh(() => {
      this.candidates = getCandidates();
      this.codeBuffer = getBuffer();
      this.englishMode = isEnglishMode();
    });
    setOnToolbarLayer((layer: ToolbarLayer) => {
      this.toolbarLayer = layer;
    });
    refreshInputState();
  }

  private registerFonts(): void {
    if (this.fontRegistered) {
      return;
    }
    this.fontRegistered = true;
    try {
      this.getUIContext().getFont().registerFont({
        familyName: 'THFeon',
        familySrc: $rawfile('fonts/TH-Feon.ttf')
      });
    } catch (_e) {
      // 字体注册失败时退回系统字体，不影响输入。
    }
  }

  build() {
    Row() {
      if (this.codeBuffer.length > 0 && this.candidates.length > 0) {
        Text(this.codeBuffer)
          .fontSize(14)
          .fontColor($r('app.color.color_accent'))
          .fontWeight(FontWeight.Medium)
          .fontFamily('THFeon')
          .decoration({ type: TextDecorationType.Underline, color: $r('app.color.color_accent') })
          .margin({ right: 6 })

        Scroll() {
          Row() {
            ForEach(this.candidates, (ch: string, idx: number) => {
              Text(this.getSelectLabel(idx))
                .fontSize(11).fontColor($r('app.color.color_text_light')).margin({ right: 1 })
              Text(ch)
                .fontSize(20).fontColor($r('app.color.color_candidate_text'))
                .fontFamily('THFeon')
                .padding({ left: 4, right: 10, top: 3, bottom: 3 })
                .onClick(() => {
                  inputSelectCandidate(ch);
                  triggerKeyHaptic();
                })
            }, (ch: string, idx: number) => `${ch}_${idx}`)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      } else {
        Text(this.englishMode ? 'EN' : '虎码')
          .fontSize(13)
          .fontColor($r('app.color.color_text_tertiary'))
          .layoutWeight(1)
      }
    }
    .width('100%').height('100%')
    .padding({ left: 8, right: 8 })
    .backgroundColor($r('app.color.color_bg_candidate'))
    .borderRadius(4)
    .shadow({ radius: 8, color: '#33000000', offsetX: 0, offsetY: 2 })
    .alignItems(VerticalAlign.Center)
  }

  private getSelectLabel(idx: number): string {
    if (idx === 1) return ';';
    if (idx === 2) return "'";
    return (idx + 1).toString();
  }
}
