import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const localAsset = /(?:\b(?:src|href)\s*=\s*["'](\.{0,2}\/[^"']+)["'])|(?:(?:\bfrom\s*|\bimport\(\s*|new URL\(\s*)["'](\.{1,2}\/[^"']+)["'])/g;

function walk(folder) {
  return readdirSync(folder, { withFileTypes: true }).flatMap(entry => {
    if (['tests', 'node_modules', '.git'].includes(entry.name)) return [];
    const path = join(folder, entry.name);
    return entry.isDirectory() ? walk(path) : [path];
  });
}

test('all runtime modules and their literal relative assets exist in the static bundle', () => {
  const files = walk(root);
  for (const name of ['index.html', 'app.js', 'tuner.js', 'chords.js', 'practice.js', 'setup.js']) {
    assert.ok(files.includes(join(root, name)), `missing ${name}`);
  }
  for (const path of files.filter(path => ['.html', '.js'].includes(extname(path)))) {
    const body = readFileSync(path, 'utf8');
    for (const match of body.matchAll(localAsset)) {
      const href = (match[1] ?? match[2]).split(/[?#]/)[0];
      if (href.startsWith('//')) continue;
      const asset = href.startsWith('/') ? join(root, href.slice(1)) : resolve(dirname(path), href);
      assert.ok(asset.startsWith(root), `${path}: ${href} escapes the static folder`);
      assert.ok(existsSync(asset) && statSync(asset).isFile(), `${path}: missing ${href}`);
    }
  }
});

test('index does not import scripts, styles or images from third parties', () => {
  const html = readFileSync(join(root, 'index.html'), 'utf8');
  assert.doesNotMatch(html, /<(?:script|link|img)[^>]*\b(?:src|href)\s*=\s*["'](?:https?:)?\/\//i);
});
