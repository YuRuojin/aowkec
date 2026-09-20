import { getTableMode, lookupByCode, lookupByPrefix } from './CodeTable';

/**
 * 候选词引擎 - 管理编码输入buffer和候选词匹配逻辑
 */
export class CandidateEngine {
  // 当前输入编码buffer
  private codeBuffer: string = '';
  // 当前候选字列表
  private candidates: string[] = [];
  // 附加候选（物理键盘符号候选等），不参与码表查询
  private extraCandidates: string[] = [];
  // 每页候选词数量
  private readonly pageSize: number = 16;

  /**
   * 追加字母到编码buffer
   * @param letter 输入的字母(a-z)
   * @returns 更新后的候选字列表
   */
  addLetter(letter: string): string[] {
    this.codeBuffer += letter.toLowerCase();
    this.candidates = this.query();
    return this.candidates;
  }

  /**
   * 删除最后一个输入字母
   * @returns 更新后的候选字列表
   */
  backspace(): string[] {
    if (this.codeBuffer.length > 0) {
      this.codeBuffer = this.codeBuffer.slice(0, -1);
      this.candidates = this.query();
    }
    return this.candidates;
  }

  /**
   * 清空编码buffer
   */
  clear(): void {
    this.codeBuffer = '';
    this.candidates = [];
    this.extraCandidates = [];
  }

  /**
   * 设置附加候选。附加候选会插入到第一候选之后，并按候选文本去重。
   */
  setExtraCandidates(candidates: string[]): string[] {
    this.extraCandidates = candidates;
    this.candidates = this.query();
    return this.candidates;
  }

  /**
   * 根据当前buffer查询候选字
   * 短编码(<2位)用前缀匹配, 长编码(>=2位)优先精确匹配
   */
  private query(): string[] {
    const len = this.codeBuffer.length;
    if (len === 0) return [];
    if (len === 1) {
      const mode = getTableMode();
      if (mode === 'pinyin') {
        return this.mergeExtraCandidates(lookupByPrefix(this.codeBuffer));
      }
      return this.mergeExtraCandidates(lookupByCode(this.codeBuffer));
    }
    // 两者都查: 精确匹配在前, 前缀匹配在后(去重)
    const exact = lookupByCode(this.codeBuffer);
    const prefix = lookupByPrefix(this.codeBuffer);
    const seen = new Set(exact);
    const result = [...exact];
    for (const ch of prefix) {
      if (!seen.has(ch)) {
        result.push(ch);
      }
    }
    return this.mergeExtraCandidates(result);
  }

  private mergeExtraCandidates(base: string[]): string[] {
    if (this.extraCandidates.length === 0) {
      return base;
    }
    const seen = new Set<string>(base);
    const result = base.length > 0 ? [base[0]] : [];
    for (const item of this.extraCandidates) {
      if (item.length > 0 && !seen.has(item)) {
        seen.add(item);
        result.push(item);
      }
    }
    for (let i = 1; i < base.length; i++) {
      result.push(base[i]);
    }
    return result;
  }

  /**
   * 获取当前编码buffer
   */
  getBuffer(): string { return this.codeBuffer; }

  /**
   * 获取当前候选字列表
   */
  getCandidates(): string[] { return this.candidates; }

  /**
   * 获取指定页码的候选字
   * @param page 页码(从0开始)
   */
  getCandidatesByPage(page: number): string[] {
    const start = page * this.pageSize;
    return this.candidates.slice(start, start + this.pageSize);
  }

  /**
   * 获取总页数
   */
  getPageCount(): number {
    return Math.ceil(this.candidates.length / this.pageSize);
  }

  /**
   * 获取每页大小
   */
  getPageSize(): number { return this.pageSize; }
}
