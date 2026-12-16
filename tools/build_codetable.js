#!/usr/bin/env node
/**
 * Build compact HarmonyOS rawfile code tables from official Fcitx5 and Pinyin data.
 *
 * Input format:
 *   [Data]
 *   code<TAB>candidate
 *
 * Output format:
 *   code<TAB>candidate1 candidate2 ...
 */

const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const RAW_DIR = path.join(ROOT, 'entry', 'src', 'main', 'resources', 'rawfile');
const FCITX_DIR = path.join(ROOT, 'other', '虎码官方版2026_08_15', 'publish', 'fcitx5');
const RIME_DIR = path.join(ROOT, 'other', '虎码官方版2026_08_15', 'publish', 'rime');

const CODE_RE = /^[a-z]+$/;
const MAX_CODE_LEN = 4;

function readUtf8(filePath) {
  return fs.readFileSync(filePath, 'utf-8').replace(/^\uFEFF/, '');
}

function normalizeText(text) {
  return text.trim().replace(/\s+/g, '');
}

function addCandidate(map, code, text, order, weight = 0, maxCodeLength = MAX_CODE_LEN) {
  if (!CODE_RE.test(code) || code.length > maxCodeLength) return;
  const normalized = normalizeText(text);
  if (normalized.length === 0) return;
  if (normalized.includes('\uFFFD')) return;

  let bucket = map.get(code);
  if (!bucket) {
    bucket = new Map();
    map.set(code, bucket);
  }
  const old = bucket.get(normalized);
  if (!old || weight > old.weight || (weight === old.weight && order < old.order)) {
    bucket.set(normalized, { text: normalized, order, weight });
  }
}

function parseTextTable(filePath, map) {
  const lines = readUtf8(filePath).split('\n');
  let inData = false;
  let count = 0;
  let order = 0;

  for (const rawLine of lines) {
    const line = rawLine.replace(/\r$/, '');
    const trimmed = line.trim();
    if (trimmed === '' || trimmed.startsWith('#')) continue;
    if (trimmed === '[Data]') {
      inData = true;
      continue;
    }
    if (!inData) continue;

    const tabIdx = line.indexOf('\t');
    if (tabIdx < 0) continue;
    const code = line.slice(0, tabIdx).trim().toLowerCase();
    const text = line.slice(tabIdx + 1);
    addCandidate(map, code, text, order++);
    count++;
  }

  if (!inData) {
    throw new Error(`Text table ${filePath} has no [Data] section`);
  }
  if (count === 0 || map.size === 0) {
    throw new Error(`Text table ${filePath} has no valid rows`);
  }
  return count;
}

function parsePinyinDict(filePath, map) {
  const lines = readUtf8(filePath).split('\n');
  let inData = false;
  let count = 0;
  let order = 0;

  for (const rawLine of lines) {
    const line = rawLine.replace(/\r$/, '');
    const trimmed = line.trim();
    if (!inData) {
      if (trimmed === '...') inData = true;
      continue;
    }
    if (trimmed === '' || trimmed.startsWith('#')) continue;

    const parts = line.split('\t');
    if (parts.length < 2) continue;
    const text = parts[0];
    const code = parts[1].trim().toLowerCase().replace(/\s+/g, '');
    const weightRaw = parts.length > 2 ? Number(parts[2]) : 0;
    const weight = Number.isFinite(weightRaw) ? weightRaw : 0;
    addCandidate(map, code, text, order++, weight, 64);
    count++;
  }

  if (!inData) {
    throw new Error(`Pinyin dict ${filePath} has no data start marker`);
  }
  if (count === 0 || map.size === 0) {
    throw new Error(`Pinyin dict ${filePath} has no valid rows`);
  }
  return count;
}

function writeRawTable(map, outPath, sortByWeight = false) {
  const codes = Array.from(map.keys()).sort();
  const lines = [];
  let candidateCount = 0;
  let duplicateCodeCount = 0;

  for (const code of codes) {
    const bucket = map.get(code);
    const items = Array.from(bucket.values()).sort((a, b) => {
      if (sortByWeight && a.weight !== b.weight) return b.weight - a.weight;
      return a.order - b.order;
    });
    if (items.length > 1) duplicateCodeCount++;
    candidateCount += items.length;
    lines.push(`${code}\t${items.map(item => item.text).join(' ')}`);
  }

  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, `${lines.join('\n')}\n`, 'utf-8');

  return {
    codes: codes.length,
    candidates: candidateCount,
    multiCandidateCodes: duplicateCodeCount,
    sizeKB: Math.round(fs.statSync(outPath).size / 1024),
  };
}

function buildTable(sourceName, outputName) {
  const table = new Map();
  const sourcePath = path.join(FCITX_DIR, sourceName);
  const count = parseTextTable(sourcePath, table);
  console.log(`  ${sourceName}: ${count} rows`);
  return writeRawTable(table, path.join(RAW_DIR, outputName));
}

function buildTiger() {
  return buildTable('fcitx5_单字.txt', 'tiger.txt');
}

function buildTigress() {
  return buildTable('fcitx5_字词.txt', 'tigress.txt');
}

function buildPinyin() {
  const table = new Map();
  const sourcePath = path.join(RIME_DIR, 'pinyin_simp.dict.yaml');
  const count = parsePinyinDict(sourcePath, table);
  console.log(`  pinyin_simp.dict.yaml: ${count} rows`);
  return writeRawTable(table, path.join(RAW_DIR, 'pinyin.txt'), true);
}

console.log('Building tiger code tables from the official Fcitx5 text tables.\n');

console.log('Tiger single-character table:');
const tiger = buildTiger();
console.log(`  output: ${tiger.codes} codes, ${tiger.candidates} candidates, ${tiger.sizeKB} KB`);
console.log(`  multi-candidate codes: ${tiger.multiCandidateCodes}\n`);

console.log('Tigress word table:');
const tigress = buildTigress();
console.log(`  output: ${tigress.codes} codes, ${tigress.candidates} candidates, ${tigress.sizeKB} KB`);
console.log(`  multi-candidate codes: ${tigress.multiCandidateCodes}\n`);

console.log('Pinyin table:');
const pinyin = buildPinyin();
console.log(`  output: ${pinyin.codes} codes, ${pinyin.candidates} candidates, ${pinyin.sizeKB} KB`);
console.log(`  multi-candidate codes: ${pinyin.multiCandidateCodes}\n`);

console.log('Done.');
