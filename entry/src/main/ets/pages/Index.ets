import { InputMethodListDialog, inputMethod } from '@kit.IMEKit';

@Entry
@Component
struct Index {
  @State imeEnabled: boolean = false;
  private inputMethodListController: CustomDialogController = new CustomDialogController({
    builder: InputMethodListDialog({}),
    customStyle: true,
    maskColor: '#00000000'
  });

  aboutToAppear(): void {
    this.checkImeStatus();
  }

  private checkImeStatus(): void {
    try {
      const current = inputMethod.getCurrentInputMethod();
      this.imeEnabled = current !== undefined && current !== null;
    } catch (e) {
      this.imeEnabled = false;
    }
  }

  build() {
    Scroll() {
      Column() {
        // 标题栏
        Row() {
          Text('虎码输入法')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.color_text_primary'))
        }
        .width('100%')
        .padding(16)
        .justifyContent(FlexAlign.Center)

      // 状态卡片
      Column() {
        Text('输入法状态')
          .fontSize(14)
          .fontColor($r('app.color.color_text_tertiary'))
          .margin({ bottom: 8 })

        Text(this.imeEnabled ? '已启用' : '未启用')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.imeEnabled ? $r('app.color.color_success') : $r('app.color.color_warning'))

        Text('请在系统设置中启用虎码输入法')
          .fontSize(13)
          .fontColor($r('app.color.color_text_tertiary'))
          .margin({ top: 8 })
      }
      .width('90%')
      .padding(24)
      .borderRadius(12)
      .backgroundColor($r('app.color.color_bg_card'))
      .margin({ top: 24 })
      .alignItems(HorizontalAlign.Center)

      // 输入模式说明卡片
      Column() {
        Text('输入模式')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_primary'))
          .margin({ bottom: 12 })
          .alignSelf(ItemAlign.Start)

        Text('• 虎单：仅候选单字，更纯净（默认）\n• 虎词：候选单字 + 词组，效率更高\n• 拼音：拼音输入模式，支持反查')
          .fontSize(14)
          .fontColor($r('app.color.color_text_secondary'))
          .lineHeight(22)
          .margin({ bottom: 12 })

        Text('切换方式：打开键盘后，点击工具栏切换按钮')
          .fontSize(13)
          .fontColor($r('app.color.color_accent'))
          .fontWeight(FontWeight.Medium)
      }
      .width('90%')
      .padding(16)
      .borderRadius(12)
      .backgroundColor($r('app.color.color_bg_card'))
      .margin({ top: 16 })
      .alignItems(HorizontalAlign.Start)

      // 使用说明
      Column() {
        Text('使用说明')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_primary'))
          .margin({ bottom: 12 })
          .alignSelf(ItemAlign.Start)

        Text('1. 点击按钮进入系统输入法设置\n2. 选择启用虎码输入法\n3. 在输入框中切换至虎码\n4. 输入虎码编码即可输入汉字\n\n默认使用虎码单字模式，可在键盘工具栏切换\n至虎词或拼音模式。')
          .fontSize(14)
          .fontColor($r('app.color.color_text_secondary'))
          .lineHeight(22)
      }
      .width('90%')
      .padding(16)
      .borderRadius(12)
      .backgroundColor($r('app.color.color_bg_card'))
      .margin({ top: 16 })
      .alignItems(HorizontalAlign.Start)

      // 测试输入按钮
      Button('测试输入')
        .width('86%')
        .height(44)
        .fontSize(16)
        .fontColor($r('app.color.color_accent'))
        .backgroundColor($r('app.color.color_bg_card'))
        .border({ width: 1.5, color: $r('app.color.color_accent') })
        .borderRadius(22)
        .margin({ top: 24 })
        .onClick(() => {
          this.getUIContext().getRouter().pushUrl({ url: 'pages/TestInput' }).catch(() => {
            console.error('Failed to open test input page');
          });
        })

      // 开启按钮
      Button('去系统设置开启')
        .width('86%')
        .height(44)
        .fontSize(16)
        .fontColor($r('app.color.color_text_on_accent'))
        .backgroundColor($r('app.color.color_accent'))
        .borderRadius(22)
        .margin({ top: 32, bottom: 32 })
        .onClick(() => {
          try {
            this.inputMethodListController.open();
          } catch (e) {
            console.error('Failed to open input method settings');
          }
        })
      }
      .width('100%')
      .padding({ bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.color_bg_page'))
  }
}
