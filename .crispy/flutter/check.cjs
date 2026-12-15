module.exports = [
  ['dart', 'pub', 'get', '--enforce-lockfile'],
  ['dart', 'format', '--output=none', '--set-exit-if-changed', '.'],
  ['flutter', 'analyze', '--no-pub', '--fatal-infos', '--fatal-warnings'],
  ['flutter', 'test', '--no-pub', '--machine'],
];
