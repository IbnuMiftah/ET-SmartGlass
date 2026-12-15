const fs = require('node:fs');
const path = require('node:path');
const { gunzipSync } = require('node:zlib');
const { createHash } = require('node:crypto');
const lock = require('./upstream.json');
const sha = (alg, b) => createHash(alg).update(b).digest('hex');
let cache;
function library() {
  if (cache) return cache;
  const bytes = Buffer.from(fs.readFileSync(path.join(__dirname, 'library.gz64'), 'ascii'), 'base64');
  if (sha('sha256', bytes) !== lock.sha256) throw Error('pstack bundle checksum mismatch');
  const { entries, blobs } = JSON.parse(gunzipSync(bytes));
  if (Object.keys(entries).length !== lock.files) throw Error('Incomplete pstack bundle');
  const files = new Map();
  for (const [file, [oid, exec]] of Object.entries(entries)) {
    if (
      !/^(cursor|claude)\//.test(file) ||
      file.split('/').some((p) => !p || p === '..' || p === '.' || /[\\:]/.test(p))
    )
      throw Error('Unsafe path ' + file);
    const data = Buffer.from(blobs[oid], 'base64');
    if (sha('sha1', Buffer.concat([Buffer.from('blob ' + data.length + '\0'), data])) !== oid)
      throw Error('Blob mismatch ' + file);
    files.set(file, { data, exec });
  }
  cache = files;
  return cache;
}
function read(file, host = 'cursor') {
  const item = library().get(host + '/' + file);
  if (!item && lock.kind === 'references')
    throw Error(
      'File absent from offline references. Use node core/stack.cjs file PATH from the full kit.',
    );
  if (!item) throw Error('Unknown pstack file ' + file);
  return item.data.toString('utf8');
}
function catalog(host = 'cursor') {
  const names = [...library().keys()]
    .filter((f) => f.startsWith(host + '/'))
    .map((f) => f.slice(host.length + 1));
  const ids = (re) => names.flatMap((f) => re.exec(f)?.slice(1) ?? []).sort();
  const skills = ids(/^skills\/([^/]+)\/SKILL\.md$/);
  const playbooks = ids(/^skills\/poteto-mode\/playbooks\/([^/]+)\.md$/);
  const agents = ids(/^agents\/([^/]+)\.md$/);
  if (skills.length !== 60 || playbooks.length !== 22 || agents.length !== 2)
    throw Error('Unexpected inventory ' + host);
  return { version: lock.version, host, skills, playbooks, agents };
}
function locate(id, host = 'cursor') {
  const key = id.replace(/^\/(pstack:)?/, '');
  const { skills, playbooks, agents } = catalog(host);
  if (skills.includes(key)) return 'skills/' + key + '/SKILL.md';
  if (playbooks.includes(key)) return 'skills/poteto-mode/playbooks/' + key + '.md';
  if (agents.includes(key)) return 'agents/' + key + '.md';
  throw Error('Unknown pstack item ' + id + '. Run list.');
}
function extract(host, dir) {
  if (lock.kind === 'references')
    throw Error(
      'For a full native plugin, run node core/stack.cjs export cursor|claude NEW-DIRECTORY from the kit.',
    );
  const index = catalog(host);
  const root = path.resolve(dir);
  fs.mkdirSync(root, { recursive: false });
  for (const [file, { data, exec }] of library()) {
    if (!file.startsWith(host + '/')) continue;
    const dest = path.join(root, file.slice(host.length + 1));
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.writeFileSync(dest, data, { flag: 'wx', mode: exec ? 0o755 : 0o644 });
  }
  return { root, version: index.version, host };
}
module.exports = { lock, read, catalog, locate, extract, library };
