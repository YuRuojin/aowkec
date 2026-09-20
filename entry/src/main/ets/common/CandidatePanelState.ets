export interface CandidatePanelSnapshot {
  x: number;
  y: number;
  cursorHeight: number;
  visible: boolean;
}

let panelX: number = 0;
let panelY: number = 0;
let panelCursorHeight: number = 0;
let panelVisible: boolean = false;
let onPanelStateChange: ((state: CandidatePanelSnapshot) => void) | null = null;

function snapshot(): CandidatePanelSnapshot {
  return {
    x: panelX,
    y: panelY,
    cursorHeight: panelCursorHeight,
    visible: panelVisible
  };
}

function notify(): void {
  if (onPanelStateChange) {
    onPanelStateChange(snapshot());
  }
}

export function setOnCandidatePanelStateChange(cb: (state: CandidatePanelSnapshot) => void): void {
  onPanelStateChange = cb;
  cb(snapshot());
}

export function updateCandidateCursor(x: number, y: number, height: number): void {
  panelX = x;
  panelY = y;
  panelCursorHeight = height;
  notify();
}

export function showCandidatePanel(): void {
  if (!panelVisible) {
    panelVisible = true;
    notify();
  }
}

export function hideCandidatePanel(): void {
  if (panelVisible) {
    panelVisible = false;
    notify();
  }
}
