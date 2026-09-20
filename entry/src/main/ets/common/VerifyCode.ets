/**
 * 从剪贴板文本中提取短信验证码。
 * 只处理显式上下文（"验证码/校验码/动态密码/code" 字样邻近 4-8 位数字）
 * 或整体就是 4-8 位数字的剪贴板内容，避免误提取普通数字串。
 */
export function extractVerifyCode(text: string): string {
  const trimmed = text.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const ctx = new RegExp('(?:验证码|校验码|校验代码|动态码|动态密码|确认码|验证代码|CODE|Code|code)[^0-9]{0,12}([0-9]{4,8})').exec(trimmed);
  if (ctx) {
    return ctx[1];
  }
  if (new RegExp('^[0-9]{4,8}$').test(trimmed)) {
    return trimmed;
  }
  return '';
}
