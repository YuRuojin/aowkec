import { inputMethodEngine } from '@kit.IMEKit';

let gKeyboardController: inputMethodEngine.KeyboardController | null = null;
let gTextInputClient: inputMethodEngine.InputClient | null = null;

export function setKeyboardController(ctrl: inputMethodEngine.KeyboardController | null): void {
  gKeyboardController = ctrl;
}

export function getKeyboardController(): inputMethodEngine.KeyboardController | null {
  return gKeyboardController;
}

export function setTextInputClient(client: inputMethodEngine.InputClient | null): void {
  gTextInputClient = client;
}

export function getTextInputClient(): inputMethodEngine.InputClient | null {
  return gTextInputClient;
}
