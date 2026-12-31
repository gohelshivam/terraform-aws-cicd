import { createApp } from './app.js';

const port = Number(process.env.PORT ?? 3000);
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('PORT must be an integer from 1 to 65535');
}

// Containers need a listener on their network interface, not just loopback.
const server = createApp().listen(port, '0.0.0.0', () => {
  console.log(JSON.stringify({ event: 'listening', port, revision: process.env.APP_REVISION || 'local' }));
});

function shutdown(signal) {
  console.log(JSON.stringify({ event: 'stopping', signal }));
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 8000).unref();
}
process.once('SIGTERM', shutdown);
process.once('SIGINT', shutdown);
