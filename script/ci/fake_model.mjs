import http from 'node:http';

const message = { id: 'msg_1', type: 'message', role: 'assistant', model: 'fake', content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 1, output_tokens: 1 } };
const responses = [
  { type: 'response.created', response: { id: 'r1' } },
  { type: 'response.output_item.done', output_index: 0, item: { type: 'message', role: 'assistant', id: 'm1', content: [{ type: 'output_text', text: 'pong' }] } },
  { type: 'response.completed', response: { id: 'r1', usage: { input_tokens: 1, output_tokens: 1, total_tokens: 2 } } },
];
const messages = [
  { type: 'message_start', message },
  { type: 'content_block_start', index: 0, content_block: { type: 'text', text: '' } },
  { type: 'content_block_delta', index: 0, delta: { type: 'text_delta', text: 'pong' } },
  { type: 'content_block_stop', index: 0 },
  { type: 'message_delta', delta: { stop_reason: 'end_turn', stop_sequence: null }, usage: { output_tokens: 1 } },
  { type: 'message_stop' },
];

const worktrees = process.argv[2] === '--worktrees';

function toolEvents(body, codex) {
  const branch = body.match(/fixture ((?:claude|codex)-[123])\b/)?.[1];
  if (!branch) return;
  const command = `echo ${branch} >result && git add result && git commit -m ${branch}`;
  if (codex) {
    const outputs = JSON.parse(body).input.filter(entry => entry.type === 'function_call_output');
    const session = outputs.at(-1)?.output.match(/Process running with session ID (\d+)/i);
    if (outputs.length && !session) return;
    const name = session ? 'write_stdin' : 'exec_command';
    const args = session ? { session_id: Number(session[1]), chars: '', yield_time_ms: 10000 } : { cmd: command, yield_time_ms: 100 };
    const item = { type: 'function_call', name, call_id: `call_fixture_${outputs.length}`, arguments: JSON.stringify(args) };
    return [responses[0], { type: 'response.output_item.done', output_index: 0, item }, responses[2]];
  }
  if (body.includes('call_fixture')) return;
  return [
    messages[0],
    { type: 'content_block_start', index: 0, content_block: { type: 'tool_use', id: 'call_fixture', name: 'Bash', input: {} } },
    { type: 'content_block_delta', index: 0, delta: { type: 'input_json_delta', partial_json: JSON.stringify({ command, timeout: 300000 }) } },
    messages[3],
    { type: 'message_delta', delta: { stop_reason: 'tool_use', stop_sequence: null }, usage: { output_tokens: 1 } },
    messages[5],
  ];
}

const server = http.createServer((request, response) => {
  let body = '';
  request.on('data', (chunk) => { body += chunk; });
  request.on('end', () => {
    const codex = request.url.includes('/responses');
    const stream = codex || (request.url.includes('/messages') && body.includes('"stream":true'));
    const events = stream && ((worktrees && toolEvents(body, codex)) || (codex ? responses : messages));
    if (events) {
      response.writeHead(200, { 'content-type': 'text/event-stream' });
      response.end(events.map((event) => `event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`).join(''));
    } else {
      response.writeHead(200, { 'content-type': 'application/json' });
      response.end(JSON.stringify({ ...message, content: [{ type: 'text', text: 'pong' }], stop_reason: 'end_turn', input_tokens: 1, data: [], models: [] }));
    }
  });
}).listen(worktrees ? 0 : 8123, '127.0.0.1', () => {
  if (worktrees) console.log(server.address().port);
});
