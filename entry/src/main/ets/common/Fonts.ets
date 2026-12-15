/**
 * 随包字体，由 KeyboardPage.registerFonts 注册。
 * 文本（候选、气泡、剪贴板、选择器）用霞鹜文楷屏幕版：常用字、生僻字、符号、标点、拉丁字母在同一套字形里，
 * 字重一致；键盘字母与按键文字用 Noto Sans。
 * emoji 不指定随包字体，由系统彩色 emoji 字体渲染。
 * ArkUI 对字体里没有的字符按系统字体回退。
 */
export const FONT_TEXT: string = 'WenKai';
export const FONT_KEY: string = 'NotoSans';
/** 图标字体：Material Symbols Rounded，weight 500 的线性图标（Apache License 2.0，https://github.com/google/material-design-icons） */
export const FONT_ICON: string = 'MaterialSymbolsRounded';

/**
 * 图标码位，与 MaterialSymbolsRounded.ttf 一致。
 * 括号里是 Material Symbols 的图标名，线性图标取 rounded/<名>.svg，实心图标取 rounded/<名>-fill.svg。
 */
export const ICON_BACKSPACE: string = String.fromCharCode(0xE001);      // backspace
export const ICON_SHIFT: string = String.fromCharCode(0xE002);           // shift
export const ICON_SHIFT_FILL: string = String.fromCharCode(0xE003);      // shift-fill
export const ICON_CAPS_LOCK: string = String.fromCharCode(0xE004);       // shift_lock-fill
export const ICON_CHEVRON_DOWN: string = String.fromCharCode(0xE005);    // keyboard_arrow_down
export const ICON_CHEVRON_UP: string = String.fromCharCode(0xE006);      // keyboard_arrow_up
export const ICON_HIDE_KEYBOARD: string = String.fromCharCode(0xE007);   // arrow_drop_down
export const ICON_UNDO: string = String.fromCharCode(0xE008);            // undo
export const ICON_REDO: string = String.fromCharCode(0xE009);            // redo
export const ICON_TEXT_EDIT: string = String.fromCharCode(0xE00A);       // edit_note
export const ICON_CLIPBOARD: string = String.fromCharCode(0xE00B);       // content_paste
export const ICON_SETTINGS: string = String.fromCharCode(0xE00C);        // settings
export const ICON_LANGUAGE: string = String.fromCharCode(0xE00D);        // language
export const ICON_ENTER: string = String.fromCharCode(0xE00E);           // keyboard_return
export const ICON_SMILE: string = String.fromCharCode(0xE00F);           // mood
export const ICON_CLOCK: string = String.fromCharCode(0xE010);           // schedule
export const ICON_ARROW_LEFT: string = String.fromCharCode(0xE011);      // arrow_back
export const ICON_ARROW_RIGHT: string = String.fromCharCode(0xE012);     // arrow_forward
export const ICON_ARROW_UP: string = String.fromCharCode(0xE013);        // arrow_upward
export const ICON_ARROW_DOWN: string = String.fromCharCode(0xE014);      // arrow_downward
export const ICON_SPACE: string = String.fromCharCode(0xE015);           // space_bar
export const ICON_DELETE: string = String.fromCharCode(0xE016);          // delete
export const ICON_SELECT_LEFT: string = String.fromCharCode(0xE017);     // keyboard_tab_rtl
export const ICON_SELECT_RIGHT: string = String.fromCharCode(0xE018);    // keyboard_tab
export const ICON_SELECT_ALL: string = String.fromCharCode(0xE019);      // select_all
export const ICON_CLOSE: string = String.fromCharCode(0xE01A);           // close
