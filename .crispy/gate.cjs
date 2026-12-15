const path = require('node:path');
const { spawnSync } = require('node:child_process');
process.chdir(path.dirname(__dirname));
const selection = require('./selection.json');

function run(command, ...args) {
  if (command === 'node') command = process.execPath;
  if (command === './gradlew' && process.platform === 'win32') command = 'gradlew.bat';
  console.log('+', command, ...args);
  const batch = process.platform === 'win32' && /^(npm|gradlew\.bat)$/.test(command);
  const result = batch
    ? spawnSync('cmd.exe', ['/d', '/c', command, ...args], { stdio: 'inherit' })
    : spawnSync(command, args, { stdio: 'inherit' });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status || 1);
}

run(process.execPath, 'scripts/verify-rails-integrity', ...process.argv.slice(2));
for (const stack of selection.stacks) {
  console.log('Checking', stack);
  const steps = require('./' + stack + '/check.cjs');
  if (stack === 'flutter' || stack === 'dart')
    require('./dart-package.cjs').run(stack, selection, steps);
  else for (const step of steps) run(...step);
}
console.log('All selected gates passed');
