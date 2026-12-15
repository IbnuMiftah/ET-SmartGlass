#!/usr/bin/env node
const fs = require('node:fs');
const path = require('node:path');
const { catalog, extract, read, locate, lock } = require('./stack/library.cjs');
const { plan, brief, exportWeb } = require('./stack/routes.cjs');
const full = lock.kind !== 'references';
const enable = 'Enable the optional runner from the kit with node sync --target DIR --runner';
function runner() {
  if (!full) throw Error(enable);
  return { ...require('./stack/engine.cjs'), ...require('./stack/forge.cjs') };
}
const json = (file) => JSON.parse(fs.readFileSync(file, 'utf8'));
function available(bin) {
  const suffix = process.platform === 'win32' ? ['.exe', '.cmd', '.bat'] : [''];
  return process.env.PATH.split(path.delimiter).some((folder) =>
    suffix.some((s) => {
      try {
        fs.accessSync(path.join(folder, bin + s), fs.constants.X_OK);
        return true;
      } catch {
        return false;
      }
    }),
  );
}
async function main([action, ...args]) {
  const [a, b, c] = args;
  const host = args.includes('--claude') ? 'claude' : 'cursor';
  switch (action) {
    case 'list':
      return catalog(host);
    case 'show':
      return read(locate(a, host), host);
    case 'file':
      return read(a, host);
    case 'plan':
      return plan(a, host);
    case 'brief':
      return brief(a, host, args.includes('--web'));
    case 'export':
      return a === 'web' ? exportWeb(b) : extract(a, b);
    case 'doctor':
      return {
        version: catalog().version,
        revision: lock.revision,
        bundle: full ? 'native' : 'references',
        runner: full,
        tools: Object.fromEntries(
          [
            'git',
            'node',
            'flutter',
            'dart',
            'codex',
            'claude',
            'gemini',
            'bun',
            'gh',
            'java',
            'lean',
            'mise',
          ].map((bin) => [bin, available(bin)]),
        ),
        note: 'PATH only. No account, model or permission checks.',
      };
    case 'check':
      return runner().settings(json(a));
    case 'run': {
      const state = await runner().run(json(a));
      if (state.targetMet === false) process.exitCode = 3;
      return state;
    }
    case 'status':
      if (!full) throw Error(enable);
      return json(path.join(a, 'state.json'));
    case 'watch':
      process.exitCode = runner().watch(args);
      return;
    case 'ship':
      runner().need(args.length <= 3, 'Unexpected ship arguments');
      return runner().ship(a, b, c);
    case 'help':
    case undefined:
      return [
        'crispy v3.1 · node .crispy/stack.cjs',
        'list | show ID | file RELATIVE-PATH | plan "goal" | brief "/ID goal" [--web]   [--claude]',
        'doctor | export web NEW-DIRECTORY',
        ...(full
          ? [
              'export cursor|claude NEW-DIRECTORY',
              'check JOB.json | run JOB.json | status RUN-DIRECTORY',
              'watch --pr NUMBER --status-only | watch --pr NUMBER --timeout SECONDS',
              'ship NUMBER HEAD-SHA [--merge]   (read-only unless --merge is explicit)',
            ]
          : [enable]),
      ].join('\n');
    default:
      throw Error('Unknown command. Run help.');
  }
}
main(process.argv.slice(2))
  .then((value) => {
    if (value !== undefined)
      console.log(typeof value === 'string' ? value : JSON.stringify(value, null, 2));
  })
  .catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
  });
