import { compileSafeCss } from '../assets/safe-css-validator.mjs';
// stdin keeps drafts in memory. Never persist a preview or accept a path from CSS.
let size = 0;
const chunks = [];
try {
  for await (const chunk of process.stdin) {
    size += chunk.length;
    if (size > 256 * 1024) throw new Error('Safe CSS exceeds 256 KiB.');
    chunks.push(chunk);
  }
  const source = new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(chunks));
  if (!source.trim()) throw new Error('Safe CSS must not be empty.');
  compileSafeCss(source);
  process.stdout.write('{"valid":true}\n');
} catch (error) {
  process.stderr.write(String(error?.message || 'Invalid Safe CSS').replace(/[\p{Cc}\p{Cf}]/gu, ' ').slice(0, 240));
  process.exitCode = 1;
}
