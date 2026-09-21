/**
 * 统一键行：全键盘垂直行距的唯一产生点（B）。
 * 规则：所有键行必须经 KeyRow 包裹；按键只留水平 margin，不得带垂直 margin；
 * 容器不得再各自 padding({ top: gap })。
 */
@Component
export struct KeyRow {
  @Prop gap: number;
  @Prop hPad: number;
  @BuilderParam content: () => void;

  build() {
    Row() {
      this.content()
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: this.hPad, right: this.hPad })
    .margin({ top: this.gap })
  }
}
