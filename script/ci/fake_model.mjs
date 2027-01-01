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

http.createServer((request, response) => {
  let body = '';
  request.on('data', (chunk) => { body += chunk; });
  request.on('end', () => {
    const events = request.url.includes('/responses') ? responses : request.url.includes('/messages') && body.includes('"stream":true') ? messages : null;
    if (events) {
      response.writeHead(200, { 'content-type': 'text/event-stream' });
      response.end(events.map((event) => `event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`).join(''));
    } else {
      response.writeHead(200, { 'content-type': 'application/json' });
      response.end(JSON.stringify({ ...message, content: [{ type: 'text', text: 'pong' }], stop_reason: 'end_turn', input_tokens: 1, data: [], models: [] }));
    }
  });
}).listen(8123, '127.0.0.1');
