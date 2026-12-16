import {
  getCandidates, getCandidateDisplay, getBuffer, isEnglishMode, inputSelectCandidate,
  refreshInputState, subscribeRefresh
} from '../common/InputState';
import { triggerKeyHaptic } from '../inputmethod/InputMethodService';
import { FONT_TEXT } from '../common/Fonts';

/** 物理键盘模式：软键盘面板复用为光标旁的悬浮候选窗 */
@Entry
@Component
struct PhysicalKeyboardStatusBar {
  @State candidates: string[] = [];
  @State codeBuffer: string = '';
  @State englishMode: boolean = false;
  private fontRegistered: boolean = false;
  private unsubscribe: (() => void) | null = null;

  aboutToAppear(): void {
    this.registerFonts();
    this.unsubscribe = subscribeRefresh(() => {
      this.candidates = getCandidates();
      this.codeBuffer = getBuffer();
      this.englishMode = isEnglishMode();
    });
    refreshInputState();
  }

  aboutToDisappear(): void {
    if (this.unsubscribe) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
  }

  private registerFonts(): void {
    if (this.fontRegistered) {
      return;
    }
    this.fontRegistered = true;
    this.getUIContext().getFont().registerFont({
      familyName: FONT_TEXT,
      familySrc: $rawfile('fonts/LXGWWenKaiGBScreen.ttf')
    });
  }

  private getSelectLabel(idx: number): string {
    if (idx === 1) return ';';
    if (idx === 2) return "'";
    return (idx + 1).toString();
  }

  build() {
    Row() {
      if (this.codeBuffer.length > 0 && this.candidates.length > 0) {
        Text(this.codeBuffer)
          .fontSize(14)
          .fontColor($r('app.color.color_accent'))
          .fontWeight(FontWeight.Medium)
          .fontFamily(FONT_TEXT)
          .decoration({ type: TextDecorationType.Underline, color: $r('app.color.color_accent') })
          .margin({ right: 6 })

        Scroll() {
          Row() {
            ForEach(this.candidates, (ch: string, idx: number) => {
              Text(this.getSelectLabel(idx))
                .fontSize(11).fontColor($r('app.color.color_text_light')).margin({ right: 1 })
              Text(getCandidateDisplay(ch))
                .fontSize(20).fontColor($r('app.color.color_candidate_text'))
                .fontFamily(FONT_TEXT)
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
}
