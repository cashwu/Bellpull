#!/usr/bin/env node
// Stands in for `codex app-server`: logs every request to $TC_CODEX_STUB_REPORT, one JSON object a
// line, and answers each turn with "Yes".
const fs = require('fs');
const readline = require('readline');

const send = (message) => process.stdout.write(JSON.stringify(message) + '\n');

if (process.argv.includes('mcp')) {
  process.stdout.write('[]\n');
} else {
  let threads = 0;
  readline.createInterface({ input: process.stdin }).on('line', (line) => {
    const { id, method, params } = JSON.parse(line);
    if (id === undefined || !method) return;
    fs.appendFileSync(process.env.TC_CODEX_STUB_REPORT, JSON.stringify({ method, params }) + '\n');
    if (method === 'thread/start') {
      threads += 1;
      send({ id, result: { thread: { id: `thread-${threads}` } } });
    } else if (method === 'turn/start') {
      const { threadId } = params;
      send({ id, result: { turn: { id: 'turn' } } });
      send({ method: 'item/agentMessage/delta', params: { threadId, delta: 'Yes' } });
      send({ method: 'turn/completed', params: { threadId, turn: { id: 'turn', status: 'completed' } } });
    } else {
      send({ id, result: {} });
    }
  });
}
