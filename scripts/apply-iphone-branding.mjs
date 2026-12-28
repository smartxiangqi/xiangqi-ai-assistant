import { readFileSync, writeFileSync } from 'node:fs';

const patches = [
  {
    path: 'upstream/src/core/i18n/index.ts',
    replacements: [
      ["    return 'en';\n  }\n  return 'en';", "    return 'zh-CN';\n  }\n  return 'zh-CN';"],
      ["  fallbackLng: 'en',", "  fallbackLng: 'zh-CN',"],
    ],
  },
  {
    path: 'upstream/src/core/i18n/locales/zh-CN.json',
    replacements: [
      ['"title": "engineXQ",\n    "subtitle": "中国象棋"', '"title": "象棋学习助手",\n    "subtitle": "AI 练习与棋局复盘"'],
    ],
  },
  {
    path: 'upstream/index.html',
    replacements: [
      ['content="engineXQ — Play and analyze Chinese Chess (Xiangqi) offline in your browser or as a mobile app shortcut."', 'content="象棋学习助手：iPhone 中国象棋 AI 练习、棋谱分析与赛后复盘。"'],
      ['content="engineXQ"', 'content="象棋学习助手"'],
      ['<title>engineXQ — Chinese Chess</title>', '<title>象棋学习助手</title>'],
    ],
  },
  {
    path: 'upstream/vite.config.ts',
    replacements: [
      ["name: 'engineXQ — Chinese Chess',", "name: '象棋学习助手 — Chinese Chess',"],
      ["short_name: 'engineXQ',", "short_name: '象棋助手',"],
      ["'Play and analyze Chinese Chess (Xiangqi) offline in your browser or as a mobile app shortcut.'", "'iPhone 中国象棋 AI 练习、棋谱分析与赛后复盘。'"],
    ],
  },
];

for (const patch of patches) {
  let source = readFileSync(patch.path, 'utf8');
  for (const [before, after] of patch.replacements) {
    if (!source.includes(before)) {
      throw new Error(`Expected text not found in ${patch.path}: ${before}`);
    }
    source = source.replace(before, after);
  }
  writeFileSync(patch.path, source);
  process.stdout.write(`Patched ${patch.path}\n`);
}
