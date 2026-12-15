import { InputMethodListDialog, inputMethod } from '@kit.IMEKit';
import {
  DEFAULT_LAYOUT_OPTIONS, LayoutOptions, SchemeMode, SwipeSymbolDirection, HapticPreset, cloneLayoutOptions,
  PANEL_SCALE_MIN, PANEL_SCALE_MAX, BOTTOM_ADJUST_MIN, BOTTOM_ADJUST_MAX, SIDE_PADDING_MIN, SIDE_PADDING_MAX,
  CANDIDATE_COUNT_MIN, CANDIDATE_COUNT_MAX, LONG_PRESS_DELAY_MIN, LONG_PRESS_DELAY_MAX,
  HAPTIC_MS_MIN, HAPTIC_MS_MAX, HAPTIC_INTENSITY_MIN, HAPTIC_INTENSITY_MAX
} from '../common/LayoutMetrics';
import { getLayoutOptions, loadLayoutOptions, saveLayoutOptions } from '../common/LayoutSettings';

/** 互斥选项 */
interface ChoiceOption {
  key: string;
  label: string;
}

const SWIPE_SYMBOL_OPTIONS: ChoiceOption[] = [
  { key: 'down', label: '下滑' },
  { key: 'up', label: '上滑' },
  { key: 'none', label: '关闭' }
];
/** 系统预设振动效果（vibrator.HapticFeedback） */
const HAPTIC_PRESET_OPTIONS: ChoiceOption[] = [
  { key: 'soft', label: '轻柔' },
  { key: 'hard', label: '坚定' },
  { key: 'sharp', label: '锐利' }
];
const SCHEME_OPTIONS: ChoiceOption[] = [
  { key: 'tiger', label: '虎单' },
  { key: 'tigress', label: '虎词' },
  { key: 'pinyin', label: '拼音' }
];

/** 设置卡片：标题与内容 */
@Component
struct SettingCard {
  @Prop title: string = '';
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {
  }

  build() {
    Column() {
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.color_text_primary'))
        .margin({ bottom: 8 })
        .alignSelf(ItemAlign.Start)
      this.content()
    }
    .width('90%')
    .padding(16)
    .borderRadius(12)
    .backgroundColor($r('app.color.color_bg_card'))
    .margin({ top: 16 })
    .alignItems(HorizontalAlign.Start)
  }
}

/** 设置行：标题、说明与右侧开关 */
@Component
struct SwitchRow {
  @Prop title: string = '';
  @Prop detail: string = '';
  @Prop isOn: boolean = false;
  onChange: (value: boolean) => void = (_value: boolean) => {};

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(15)
          .fontColor($r('app.color.color_text_primary'))
        if (this.detail.length > 0) {
          Text(this.detail)
            .fontSize(12)
            .fontColor($r('app.color.color_text_tertiary'))
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor($r('app.color.color_accent'))
        .onChange((value: boolean) => {
          this.onChange(value);
        })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 设置行：标题、滑杆与当前值；数值等于 defaultValue 时显示 defaultLabel */
@Component
struct SliderRow {
  @Prop title: string = '';
  @Prop current: number = 0;
  @Prop minValue: number = 0;
  @Prop maxValue: number = 1;
  @Prop stepValue: number = 1;
  /** 单位：'%' 按比例显示，其余直接拼接 */
  @Prop unit: string = '';
  @Prop defaultValue: number = 0;
  @Prop defaultLabel: string = '';
  onChange: (value: number) => void = (_value: number) => {};

  private valueText(): string {
    if (this.defaultLabel.length > 0 && Math.abs(this.current - this.defaultValue) < 0.000001) {
      return this.defaultLabel;
    }
    if (this.unit === '%') {
      return `${(this.current * 100).toFixed(0)}%`;
    }
    return `${this.stepValue < 1 ? this.current.toFixed(2) : this.current.toFixed(0)}${this.unit}`;
  }

  build() {
    Row() {
      Text(this.title)
        .fontSize(15)
        .fontColor($r('app.color.color_text_primary'))
        .width(76)
      Slider({ value: this.current, min: this.minValue, max: this.maxValue, step: this.stepValue })
        .layoutWeight(1)
        .onChange((value: number, _mode: SliderChangeMode) => {
          this.onChange(value);
        })
      Text(this.valueText())
        .fontSize(13)
        .fontColor($r('app.color.color_text_secondary'))
        .width(64)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 设置行：若干互斥选项 */
@Component
struct ChoiceRow {
  @Prop title: string = '';
  @Prop options: ChoiceOption[] = [];
  @Prop selected: string = '';
  onSelect: (key: string) => void = (_key: string) => {};

  build() {
    Column() {
      Text(this.title)
        .fontSize(15)
        .fontColor($r('app.color.color_text_primary'))
        .alignSelf(ItemAlign.Start)
      Row() {
        ForEach(this.options, (option: ChoiceOption) => {
          Text(option.label)
            .fontSize(13)
            .fontColor(this.selected === option.key
              ? $r('app.color.color_text_on_accent') : $r('app.color.color_text_secondary'))
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .margin({ right: 8 })
            .borderRadius(14)
            .backgroundColor(this.selected === option.key
              ? $r('app.color.color_accent') : $r('app.color.color_bg_card_active'))
            .onClick(() => {
              this.onSelect(option.key);
            })
        }, (option: ChoiceOption) => option.key)
      }
      .width('100%')
      .margin({ top: 8 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 8, bottom: 8 })
  }
}

@Entry
@Component
struct Index {
  @State imeEnabled: boolean = false;
  @State opts: LayoutOptions = DEFAULT_LAYOUT_OPTIONS;
  private inputMethodListController: CustomDialogController = new CustomDialogController({
    builder: InputMethodListDialog({}),
    customStyle: true,
    maskColor: '#00000000'
  });

  aboutToAppear(): void {
    this.checkImeStatus();
    const ctx = this.getUIContext().getHostContext();
    if (ctx) {
      loadLayoutOptions(ctx).then(() => {
        this.opts = getLayoutOptions();
      });
    }
  }

  /** 设置立即写入内存并异步落盘，键盘在下次唤起时读取 */
  private persist(): void {
    const ctx = this.getUIContext().getHostContext();
    if (ctx) {
      saveLayoutOptions(ctx, this.opts);
    }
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

        // 输入方案
        SettingCard({ title: '输入方案' }) {
          ChoiceRow({
            title: '候选方案',
            options: SCHEME_OPTIONS,
            selected: this.opts.tableMode,
            onSelect: (key: string) => {
              this.opts.tableMode = key as SchemeMode;
              this.persist();
            }
          })
          Text('虎单：仅候选单字。虎词：候选单字与词组。拼音：拼音输入，支持反查。')
            .fontSize(13)
            .fontColor($r('app.color.color_text_secondary'))
            .margin({ top: 4 })
          Text('调整后重新打开键盘生效')
            .fontSize(12)
            .fontColor($r('app.color.color_text_tertiary'))
            .margin({ top: 6 })
        }

        // 键盘外观
        SettingCard({ title: '键盘外观' }) {
          SliderRow({
            title: '键盘高度', current: this.opts.panelScale, minValue: PANEL_SCALE_MIN, maxValue: PANEL_SCALE_MAX,
            stepValue: 0.01, unit: '%', defaultValue: DEFAULT_LAYOUT_OPTIONS.panelScale, defaultLabel: '',
            onChange: (value: number) => {
              this.opts.panelScale = value;
              this.persist();
            }
          })
          SliderRow({
            title: '底部留白', current: this.opts.bottomAdjust, minValue: BOTTOM_ADJUST_MIN, maxValue: BOTTOM_ADJUST_MAX,
            stepValue: 1, unit: 'vp',
            onChange: (value: number) => {
              this.opts.bottomAdjust = value;
              this.persist();
            }
          })
          SliderRow({
            title: '两侧留白', current: this.opts.sidePadding, minValue: SIDE_PADDING_MIN, maxValue: SIDE_PADDING_MAX,
            stepValue: 1, unit: 'vp',
            onChange: (value: number) => {
              this.opts.sidePadding = value;
              this.persist();
            }
          })
          SliderRow({
            title: '候选个数', current: this.opts.candidateCount, minValue: CANDIDATE_COUNT_MIN,
            maxValue: CANDIDATE_COUNT_MAX, stepValue: 1, unit: '个',
            onChange: (value: number) => {
              this.opts.candidateCount = value;
              this.persist();
            }
          })
          Text('调整后重新打开键盘生效')
            .fontSize(12)
            .fontColor($r('app.color.color_text_tertiary'))
            .margin({ top: 8 })
        }

        // 按键
        SettingCard({ title: '按键' }) {
          SwitchRow({
            title: '按下时弹出预览', isOn: this.opts.popupOnKeyPress,
            onChange: (value: boolean) => {
              this.opts.popupOnKeyPress = value;
              this.persist();
            }
          })
          SwitchRow({
            title: '字母保持大写', isOn: this.opts.keepLettersUppercase,
            onChange: (value: boolean) => {
              this.opts.keepLettersUppercase = value;
              this.persist();
            }
          })
          ChoiceRow({
            title: '滑动输入副键',
            options: SWIPE_SYMBOL_OPTIONS,
            selected: this.opts.swipeSymbol,
            onSelect: (key: string) => {
              this.opts.swipeSymbol = key as SwipeSymbolDirection;
              this.persist();
            }
          })
          SliderRow({
            title: '长按延时', current: this.opts.longPressDelay, minValue: LONG_PRESS_DELAY_MIN,
            maxValue: LONG_PRESS_DELAY_MAX, stepValue: 10, unit: 'ms',
            onChange: (value: number) => {
              this.opts.longPressDelay = value;
              this.persist();
            }
          })
          SwitchRow({
            title: '空格键横滑移动光标', isOn: this.opts.spaceSwipeMoveCursor,
            onChange: (value: boolean) => {
              this.opts.spaceSwipeMoveCursor = value;
              this.persist();
            }
          })
          SwitchRow({
            title: '显示中英文切换键', isOn: this.opts.showLangSwitchKey,
            onChange: (value: boolean) => {
              this.opts.showLangSwitchKey = value;
              this.persist();
            }
          })
          SwitchRow({
            title: '默认展开工具栏', isOn: this.opts.expandToolbarByDefault,
            onChange: (value: boolean) => {
              this.opts.expandToolbarByDefault = value;
              this.persist();
            }
          })
          Text('退格键上滑清空；逗号键、回车键长按打开 Emoji 与颜文字。')
            .fontSize(12)
            .fontColor($r('app.color.color_text_tertiary'))
            .margin({ top: 8 })
        }

        // 按键触感
        SettingCard({ title: '按键触感' }) {
          SwitchRow({
            title: '按键振动', detail: '受系统“触感反馈”开关管控', isOn: this.opts.hapticEnabled,
            onChange: (value: boolean) => {
              this.opts.hapticEnabled = value;
              this.persist();
            }
          })
          ChoiceRow({
            title: '振动预设',
            options: HAPTIC_PRESET_OPTIONS,
            selected: this.opts.hapticPreset,
            onSelect: (key: string) => {
              this.opts.hapticPreset = key as HapticPreset;
              this.persist();
            }
          })
          SliderRow({
            title: '按下时长', current: this.opts.hapticPressMs, minValue: HAPTIC_MS_MIN, maxValue: HAPTIC_MS_MAX,
            stepValue: 1, unit: 'ms', defaultValue: HAPTIC_MS_MIN, defaultLabel: '预设',
            onChange: (value: number) => {
              this.opts.hapticPressMs = value;
              this.persist();
            }
          })
          SliderRow({
            title: '长按时长', current: this.opts.hapticLongPressMs, minValue: HAPTIC_MS_MIN, maxValue: HAPTIC_MS_MAX,
            stepValue: 1, unit: 'ms', defaultValue: HAPTIC_MS_MIN, defaultLabel: '预设',
            onChange: (value: number) => {
              this.opts.hapticLongPressMs = value;
              this.persist();
            }
          })
          SliderRow({
            title: '按下强度', current: this.opts.hapticPressIntensity, minValue: HAPTIC_INTENSITY_MIN,
            maxValue: HAPTIC_INTENSITY_MAX, stepValue: 1, unit: '', defaultValue: HAPTIC_INTENSITY_MIN,
            defaultLabel: '默认',
            onChange: (value: number) => {
              this.opts.hapticPressIntensity = value;
              this.persist();
            }
          })
          SliderRow({
            title: '长按强度', current: this.opts.hapticLongPressIntensity, minValue: HAPTIC_INTENSITY_MIN,
            maxValue: HAPTIC_INTENSITY_MAX, stepValue: 1, unit: '', defaultValue: HAPTIC_INTENSITY_MIN,
            defaultLabel: '默认',
            onChange: (value: number) => {
              this.opts.hapticLongPressIntensity = value;
              this.persist();
            }
          })
          SwitchRow({
            title: '松开按键时振动', isOn: this.opts.hapticOnKeyUp,
            onChange: (value: boolean) => {
              this.opts.hapticOnKeyUp = value;
              this.persist();
            }
          })
          SwitchRow({
            title: '退格连发时振动', isOn: this.opts.hapticOnRepeat,
            onChange: (value: boolean) => {
              this.opts.hapticOnRepeat = value;
              this.persist();
            }
          })
          Text('时长为“预设”时使用系统预设振动效果；强度在指定了时长之后生效。')
            .fontSize(12)
            .fontColor($r('app.color.color_text_tertiary'))
            .margin({ top: 8 })
        }

        Button('恢复默认')
          .fontSize(13)
          .fontColor($r('app.color.color_accent'))
          .backgroundColor(Color.Transparent)
          .alignSelf(ItemAlign.Start)
          .margin({ left: 16, top: 8 })
          .onClick(() => {
            this.opts = cloneLayoutOptions(DEFAULT_LAYOUT_OPTIONS);
            this.persist();
          })

        // 使用说明
        SettingCard({ title: '使用说明' }) {
          Text('1. 点击按钮进入系统输入法设置\n2. 选择启用虎码输入法\n3. 在输入框中切换至虎码\n4. 输入虎码编码即可输入汉字\n\n输入方案在本页的“输入方案”里切换。\n点击工具栏条左侧的 ∨ 展开工具栏：撤销、重做、文本编辑、剪贴板、设置。')
            .fontSize(14)
            .fontColor($r('app.color.color_text_secondary'))
            .lineHeight(22)
        }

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
          .margin({ top: 24, bottom: 32 })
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
