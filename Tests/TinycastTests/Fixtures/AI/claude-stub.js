#!/usr/bin/env node
// Stands in for `claude -p`: replays $TC_CLAUDE_STUB_REPLY and records what it saw for the test.
const fs = require('fs');
const readline = require('readline');

// An armed turn keeps stdin open, so only the first line is waited for.
readline.createInterface({ input: process.stdin }).once('line', (line) => {
  const report = { arguments: process.argv.slice(2), prompt: JSON.parse(line).message.content };
  fs.writeFileSync(process.env.TC_CLAUDE_STUB_REPORT, JSON.stringify(report));
  process.stdout.write(process.env.TC_CLAUDE_STUB_REPLY, () => process.exit(0));
});
