@Entry
@Component
struct TestInput {
  @State inputText: string = '';
  @State charCount: number = 0;

  build() {
    Column() {
      // 顶部导航栏
      Row() {
        Button('← 返回')
          .fontSize(15)
          .fontColor($r('app.color.color_accent'))
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.getUIContext().getRouter().back();
          })

        Text('输入测试')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        // 清空按钮
        Button('清空')
          .fontSize(14)
          .fontColor($r('app.color.color_text_tertiary'))
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.inputText = '';
            this.charCount = 0;
          })
      }
      .width('100%')
      .height(48)
      .padding({ left: 12, right: 12 })
      .backgroundColor($r('app.color.color_bg_card'))
      .border({ width: { bottom: 0.5 }, color: $r('app.color.color_border') })

      // 输入区域
      Column() {
        Text('点击下方输入框，切换至虎码输入法开始测试')
          .fontSize(13)
          .fontColor($r('app.color.color_text_tertiary'))
          .margin({ bottom: 16 })

        TextInput({ text: this.inputText, placeholder: '在这里输入文字测试虎码...' })
          .width('100%')
          .height(48)
          .fontSize(16)
          .backgroundColor($r('app.color.color_bg_input'))
          .borderRadius(8)
          .border({ width: 1, color: $r('app.color.color_border_input') })
          .padding({ left: 12, right: 12 })
          .onChange((value: string) => {
            this.inputText = value;
            this.charCount = value.length;
          })
      }
      .width('86%')
      .margin({ top: 32 })

      // 输入结果展示
      Column() {
        Row() {
          Text('输入结果')
            .fontSize(14)
            .fontColor($r('app.color.color_text_tertiary'))
          Text('字数: ' + this.charCount)
            .fontSize(13)
            .fontColor($r('app.color.color_text_light'))
            .margin({ left: 12 })
        }
        .width('100%')
        .margin({ bottom: 12 })

        Scroll() {
          Text(this.inputText || '尚未输入')
            .fontSize(16)
            .fontColor(this.inputText ? $r('app.color.color_text_primary') : $r('app.color.color_text_light'))
            .lineHeight(26)
            .width('100%')
        }
        .height(160)
        .width('100%')
        .backgroundColor($r('app.color.color_bg_input'))
        .borderRadius(8)
        .padding(12)
        .border({ width: 1, color: $r('app.color.color_border') })
      }
      .width('86%')
      .margin({ top: 24 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.color_bg_page'))
  }
}
