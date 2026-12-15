const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

// Use the same portable, repository-relative directory for installation, CI and local runs.
function directory(root, value, checkFiles = false) {
  if (
    typeof value !== 'string' ||
    !value ||
    value.includes(':') ||
    [...value].some((c) => c.charCodeAt(0) < 32)
  )
    throw Error('Expected a relative package directory');
  const name =
    value
      .replaceAll('\\', '/')
      .replace(/^(?:\.\/)+/, '')
      .replace(/\/$/, '') || (value.startsWith('.') ? '.' : '');
  const parts = name === '.' ? [] : name.split('/');
  let current = root;
  for (const part of parts) {
    if (!part || part.trim() !== part || part === '.' || part.endsWith('.'))
      throw Error('Use a relative package directory inside the project');
    current = path.join(current, part);
    const info = fs.lstatSync(current, { throwIfNoEntry: false });
    if (info && !info.isDirectory()) throw Error('Expected a real package directory at ' + current);
  }
  if (checkFiles) {
    for (const file of ['pubspec.yaml', 'pubspec.lock']) {
      const full = path.join(current, file);
      if (!fs.lstatSync(full, { throwIfNoEntry: false })?.isFile())
        throw Error(
          'Missing regular file ' + full + '. Resolve and review dependencies before running the gate.',
        );
    }
  }
  return name;
}

// The Dart JSON test protocol reports skipped cases even when the process exits zero.
function verifyTests(output) {
  let passed = 0,
    skipped = 0,
    done = false;
  for (const line of output.split(/\r?\n/)) {
    if (!line.trim()) continue;
    if (line.startsWith('[{"event":"test.startedProcess"')) continue;
    if (!line.trimStart().startsWith('{')) {
      console.log(line);
      continue;
    }
    const event = JSON.parse(line);
    if (event.type === 'done') done = event.success === true;
    if (event.type === 'error') throw Error(event.error || 'Test error');
    if (event.type !== 'testDone') continue;
    if (event.skipped) skipped++;
    else if (event.result !== 'success') throw Error('Failing test ' + event.testID);
    else if (!event.hidden) passed++;
  }
  if (!done || !passed || skipped)
    throw Error('Incomplete or skipped tests. Passed ' + passed + ', skipped ' + skipped);
  console.log('Tests passed ' + passed + ', skipped 0');
}

function run(stack, selection, steps) {
  const cwd = directory(process.cwd(), selection[stack + 'Dir'], true);
  for (const [command, ...args] of steps) {
    const test = args[0] === 'test';
    console.log('+ [' + cwd + ']', command, ...args);
    const options = {
      cwd,
      encoding: 'utf8',
      maxBuffer: 32 * 1024 * 1024,
      stdio: test ? ['ignore', 'pipe', 'inherit'] : 'inherit',
    };
    const result =
      process.platform === 'win32'
        ? spawnSync('cmd.exe', ['/d', '/c', command, ...args], options)
        : spawnSync(command, args, options);
    if (result.error) throw result.error;
    if (result.status !== 0) {
      if (test) console.error(result.stdout);
      throw Error(command + ' ' + args[0] + ' failed');
    }
    if (test) verifyTests(result.stdout);
  }
}
module.exports = { directory, run, verifyTests };
