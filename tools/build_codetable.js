#!/usr/bin/env node
/**
 * Build compact HarmonyOS rawfile code tables from the bundled Rime/fcitx5 data.
 *
 * Source priority:
 *   1. Rime tiger/tigress dictionaries and imported tigress_ci tables.
 *   2. fcitx5 tables fill codes that are missing from Rime.
 *
 * Output format:
 *   code<TAB>candidate1 candidate2 ...
 */

const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const RAW_DIR = path.join(ROOT, 'entry', 'src', 'main', 'resources', 'rawfile');
const RIME_DIR = path.join(ROOT, 'other', 'rime');
const FCITX_DIR = path.join(ROOT, 'other', 'fcitx5');

const CODE_RE = /^[a-z]{1,4}$/;
const MAX_CODE_LEN = 4;

function readUtf8(filePath) {
  return fs.readFileSync(filePath, 'utf-8').replace(/^\uFEFF/, '');
}

function extractRimeColumns(lines) {
  const columns = [];
  let inColumns = false;

  for (const rawLine of lines) {
    const line = rawLine.replace(/\r$/, '');
    const trimmed = line.trim();
    if (trimmed === 'columns:') {
      inColumns = true;
      continue;
    }
    if (!inColumns) continue;

    const match = trimmed.match(/^-\s+([A-Za-z_][\w-]*)$/);
    if (match) {
      columns.push(match[1]);
      continue;
    }
    if (trimmed === '' || trimmed.startsWith('#')) continue;
    break;
  }

  return columns;
}

function normalizeText(text) {
  return text.trim().replace(/\s+/g, '');
}

function addCandidate(map, code, text, weight, sourceRank, order) {
  if (!CODE_RE.test(code) || code.length > MAX_CODE_LEN) return;
  const normalized = normalizeText(text);
  if (normalized.length === 0) return;
  if (normalized.includes('\uFFFD')) return;

  let bucket = map.get(code);
  if (!bucket) {
    bucket = new Map();
    map.set(code, bucket);
  }

  const old = bucket.get(normalized);
  const item = {
    text: normalized,
    weight,
    sourceRank,
    order,
  };

  if (!old
    || sourceRank < old.sourceRank
    || (sourceRank === old.sourceRank && weight > old.weight)
    || (sourceRank === old.sourceRank && weight === old.weight && order < old.order)) {
    bucket.set(normalized, item);
  }
}

function parseRimeDict(filePath, map, sourceRank) {
  const lines = readUtf8(filePath).split('\n');
  const columns = extractRimeColumns(lines);
  const textIndex = columns.indexOf('text');
  const codeIndex = columns.indexOf('code');
  const weightIndex = columns.indexOf('weight');
  if (textIndex < 0 || codeIndex < 0) {
    throw new Error(`Rime dict ${filePath} has no text/code columns`);
  }

  let inData = false;
  let count = 0;
  let order = sourceRank * 100000000;

  for (const rawLine of lines) {
    const line = rawLine.replace(/\r$/, '');
    const trimmed = line.trim();
    if (!inData) {
      if (trimmed === '...') inData = true;
      continue;
    }
    if (trimmed === '' || trimmed.startsWith('#')) continue;

    const parts = line.split('\t');
    if (parts.length <= Math.max(textIndex, codeIndex)) continue;

    const text = parts[textIndex] || '';
    const code = (parts[codeIndex] || '').trim().toLowerCase();
    const weightRaw = weightIndex >= 0 ? Number(parts[weightIndex]) : 0;
    const weight = Number.isFinite(weightRaw) ? weightRaw : 0;
    addCandidate(map, code, text, weight, sourceRank, order++);
    count++;
  }

  return count;
}

function parseFcitxTable(filePath, map, sourceRank) {
  const lines = readUtf8(filePath).split('\n');
  let inData = false;
  let count = 0;
  let order = sourceRank * 100000000;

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
    addCandidate(map, code, text, 0, sourceRank, order++);
    count++;
  }

  return count;
}

function writeRawTable(map, outPath) {
  const codes = Array.from(map.keys()).sort();
  const lines = [];
  let candidateCount = 0;
  let duplicateCodeCount = 0;

  for (const code of codes) {
    const bucket = map.get(code);
    const items = Array.from(bucket.values()).sort((a, b) => {
      if (a.sourceRank !== b.sourceRank) return a.sourceRank - b.sourceRank;
      if (b.weight !== a.weight) return b.weight - a.weight;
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

function buildTiger() {
  const table = new Map();
  const sources = [
    ['rime/tiger.dict.yaml', () => parseRimeDict(path.join(RIME_DIR, 'tiger.dict.yaml'), table, 0)],
    ['fcitx5/fcitx5_单字.txt', () => parseFcitxTable(path.join(FCITX_DIR, 'fcitx5_单字.txt'), table, 10)],
  ];

  for (const [name, build] of sources) {
    const count = build();
    console.log(`  ${name}: ${count} rows`);
  }

  return writeRawTable(table, path.join(RAW_DIR, 'tiger.txt'));
}

function buildTigress() {
  const table = new Map();
  const sources = [
    ['rime/tigress.dict.yaml', () => parseRimeDict(path.join(RIME_DIR, 'tigress.dict.yaml'), table, 0)],
    ['rime/tigress_ci.dict.yaml', () => parseRimeDict(path.join(RIME_DIR, 'tigress_ci.dict.yaml'), table, 1)],
    ['rime/tigress_simp_ci.dict.yaml', () => parseRimeDict(path.join(RIME_DIR, 'tigress_simp_ci.dict.yaml'), table, 2)],
    ['fcitx5/fcitx5_字词.txt', () => parseFcitxTable(path.join(FCITX_DIR, 'fcitx5_字词.txt'), table, 10)],
  ];

  for (const [name, build] of sources) {
    const count = build();
    console.log(`  ${name}: ${count} rows`);
  }

  return writeRawTable(table, path.join(RAW_DIR, 'tigress.txt'));
}

console.log('Building tiger code tables from Rime first, fcitx5 as fallback.\n');

console.log('Tiger single-character table:');
const tiger = buildTiger();
console.log(`  output: ${tiger.codes} codes, ${tiger.candidates} candidates, ${tiger.sizeKB} KB`);
console.log(`  multi-candidate codes: ${tiger.multiCandidateCodes}\n`);

console.log('Tigress word table:');
const tigress = buildTigress();
console.log(`  output: ${tigress.codes} codes, ${tigress.candidates} candidates, ${tigress.sizeKB} KB`);
console.log(`  multi-candidate codes: ${tigress.multiCandidateCodes}\n`);

console.log('Done.');
