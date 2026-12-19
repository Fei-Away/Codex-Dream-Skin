#!/usr/bin/env node
import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { once } from 'node:events';
import { scenarios, fixtureFor, renderFixture } from './visual-fixtures.mjs';

const root = fileURLToPath(new URL('../', import.meta.url));
const sha = data => createHash('sha256').update(data).digest('hex');
export const THRESHOLD = Object.freeze({ channel: 16, ratio: 0.001 });
export function comparePixels(expected, actual, threshold = THRESHOLD) {
  if (expected.length !== actual.length || expected.length % 4 || !expected.length) throw new Error('Screenshot dimensions differ');
  let changedPixels = 0;
  for (let i = 0; i < actual.length; i += 4) {
    if ([0,1,2,3].some(c => Math.abs(actual[i+c] - expected[i+c]) > threshold.channel)) changedPixels++;
  }
  const ratio = changedPixels / (actual.length / 4);
  return { changedPixels, ratio, pass: ratio <= threshold.ratio };
}

export function parseArgs(args) {
  const options = { update:false, baseline:path.join(root,'tools/visual-baselines'), out:path.join(root,'.local-evidence/visual-regression') };
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--update') options.update = true;
    else if (['--browser','--baseline','--out','--candidate','--reason'].includes(arg)) {
      if (!args[i+1] || args[i+1].startsWith('--')) throw new Error(`Missing value for ${arg}`);
      options[arg.slice(2)] = args[++i];
    } else throw new Error('Unknown visual regression argument');
  }
  if (options.update && (!options.reason || options.reason.trim().length < 8 || options.reason.length > 160)) throw new Error('Baseline update requires a review reason (8–160 characters)');
  if (options.update && !options.candidate) throw new Error('Baseline update requires a new candidate directory');
  if (!options.update && (options.reason || options.candidate)) throw new Error('candidate/reason require --update');
  return options;
}
export function validateBaseline(current, baseline) {
  if (baseline.schema !== 1 || JSON.stringify(current.environment) !== JSON.stringify(baseline.environment)) throw new Error('Baseline environment differs; review a separate candidate');
  if (JSON.stringify(current.cases) !== JSON.stringify(baseline.cases)) throw new Error('Baseline matrix or dimensions differ');
}

export async function browserPath(requested) {
  if (requested) { await fs.access(requested); return requested; }
  const candidates = process.platform === 'darwin' ? ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome']
    : process.platform === 'win32' ? [path.join(process.env.PROGRAMFILES || 'C:\\Program Files','Google/Chrome/Application/chrome.exe')]
    : ['/usr/bin/chromium','/usr/bin/chromium-browser','/usr/bin/google-chrome'];
  for (const candidate of candidates) { try { await fs.access(candidate); return candidate; } catch {} }
  throw new Error('No existing browser found; pass --browser with a Chrome/Chromium executable');
}

export async function launchBrowser(executable) {
  const profile = await fs.mkdtemp(path.join(os.tmpdir(),'dream-skin-synthetic-'));
  const child = spawn(executable, ['--headless=new','--remote-debugging-pipe',`--user-data-dir=${profile}`,
    '--no-first-run','--no-default-browser-check','--disable-background-networking','--disable-component-update',
    '--disable-sync','--disable-extensions','--force-color-profile=srgb','--lang=en-US', 'about:blank'],
  { stdio:['ignore','ignore','ignore','pipe','pipe'] });
  let next = 0, buffered = '', failure;
  const pending = new Map();
  const fail = () => {
    failure = new Error('Isolated headless browser closed or could not launch');
    for (const { reject,timer } of pending.values()) { clearTimeout(timer); reject(failure); }
    pending.clear();
  };
  child.on('error',fail); child.on('exit',fail);
  child.stdio[4].on('data', bytes => {
    buffered += bytes.toString();
    let end;
    while ((end = buffered.indexOf('\0')) !== -1) {
      const raw = buffered.slice(0,end); buffered = buffered.slice(end+1);
      let message;
      try { message = JSON.parse(raw); } catch { fail(); continue; }
      const waiter = pending.get(message.id);
      if (!waiter) continue;
      pending.delete(message.id); clearTimeout(waiter.timer);
      if (message.error) waiter.reject(new Error('Synthetic browser command failed'));
      else waiter.resolve(message.result);
    }
  });
  const send = (method, params = {}, sessionId) => new Promise((resolve,reject) => {
    if (failure) { reject(failure); return; }
    const id = ++next;
    const timer = setTimeout(() => { pending.delete(id); reject(new Error(`Synthetic browser timed out: ${method}`)); },15000);
    pending.set(id,{resolve,reject,timer});
    child.stdio[3].write(JSON.stringify({id,method,params,...(sessionId ? {sessionId} : {})})+'\0');
  });
  return { send, async close() {
    const exited = child.exitCode !== null || child.signalCode !== null;
    if (!exited) { const stopped = once(child,'exit'); child.kill(); await stopped; }
    await fs.rm(profile,{recursive:true,force:true,maxRetries:3,retryDelay:100});
  } };
}

async function evaluate(send, expression) {
  const result = await send('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});
  if (result.exceptionDetails) throw new Error('Synthetic page evaluation failed');
  return result.result.value;
}
export async function page(browser) {
  const { targetId } = await browser.send('Target.createTarget',{url:'about:blank'});
  const { sessionId } = await browser.send('Target.attachToTarget',{targetId,flatten:true});
  const send = (method,params) => browser.send(method,params,sessionId);
  await send('Page.enable');
  await send('Network.enable');
  await send('Network.setBlockedURLs',{urls:['http://*','https://*','file://*','ftp://*']});
  return { send, close: () => browser.send('Target.closeTarget',{targetId}) };
}

export async function diffImages(send, expected, actual) {
  return evaluate(send, `(async () => {
    const decode = async text => {
      const bytes = Uint8Array.from(atob(text), c => c.charCodeAt(0));
      const bitmap = await createImageBitmap(new Blob([bytes], {type:'image/png'}));
      const canvas = new OffscreenCanvas(bitmap.width, bitmap.height), ctx = canvas.getContext('2d');
      ctx.drawImage(bitmap,0,0); bitmap.close();
      return {canvas,ctx,pixels:ctx.getImageData(0,0,canvas.width,canvas.height)};
    };
    const a = await decode(${JSON.stringify(expected.toString('base64'))});
    const b = await decode(${JSON.stringify(actual.toString('base64'))});
    if (a.canvas.width !== b.canvas.width || a.canvas.height !== b.canvas.height) throw new Error('dimensions');
    const result = (${comparePixels.toString()})(a.pixels.data,b.pixels.data,${JSON.stringify(THRESHOLD)});
    if (!result.pass) {
      for (let i=0; i<b.pixels.data.length; i+=4) {
        const changed = [0,1,2,3].some(c => Math.abs(a.pixels.data[i+c]-b.pixels.data[i+c])>${THRESHOLD.channel});
        b.pixels.data.set(changed ? [255,0,80,255] : [a.pixels.data[i]/3,a.pixels.data[i+1]/3,a.pixels.data[i+2]/3,255],i);
      }
      b.ctx.putImageData(b.pixels,0,0);
      const bytes = new Uint8Array(await (await b.canvas.convertToBlob({type:'image/png'})).arrayBuffer());
      let binary=''; for (const byte of bytes) binary += String.fromCharCode(byte);
      result.diff = btoa(binary);
    }
    return result;
  })()`);
}

const art = 'data:image/svg+xml;base64,' + Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="900"><defs><linearGradient id="a"><stop stop-color="#345869"/><stop offset="1" stop-color="#ad744d"/></linearGradient></defs><path fill="url(#a)" d="M0 0h1600v900H0z"/><circle fill="#97b8ad" cx="1100" cy="300" r="180"/></svg>').toString('base64');
export async function payloadFor(platform,scenario) {
  const [css,template,presets] = await Promise.all(['dream-skin.css','renderer-inject.js','appearance-presets.json'].map(file => fs.readFile(path.join(root,platform,'assets',file),'utf8')));
  const theme = { id:'synthetic-visual', appearance:scenario.shell, artKey:'synthetic-visual',
    art:{safeArea:scenario.safeArea,taskMode:scenario.taskMode},
    artMetadata:{width:1600,height:900} };
  const tokens = {CSS:css,ART:art,THEME:theme,VERSION:'synthetic',STYLE_REVISION:sha(css),PAYLOAD_REVISION:'synthetic',APPEARANCE_PRESETS:JSON.parse(presets)};
  let payload = template;
  for (const [key,value] of Object.entries(tokens)) payload = payload.replace(`__DREAM_SKIN_${key}_JSON__`,()=>JSON.stringify(value));
  if (/__DREAM_SKIN_\w+_JSON__/.test(payload)) throw new Error('Unexpanded renderer payload');
  return { payload, cssHash:sha(css), templateHash:sha(template) };
}

export async function screenshot(send,platform,scenario,html,payload) {
  await send('Emulation.setDeviceMetricsOverride',{width:scenario.width,height:scenario.height,deviceScaleFactor:1,mobile:false});
  await send('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'reduce'},{name:'prefers-color-scheme',value:scenario.shell}]});
  await send('Page.setDocumentContent',{frameId:(await send('Page.getFrameTree')).frameTree.frame.id,html});
  await evaluate(send, `(() => { document.documentElement.className='electron-${scenario.shell}'; document.documentElement.setAttribute('data-codex-os','${platform === 'windows' ? 'win32' : 'darwin'}'); document.documentElement.setAttribute('data-codex-window-chrome','${platform === 'windows' ? 'application-menu' : 'native'}'); })()`);
  await evaluate(send,payload);
  const metrics = await evaluate(send, `(async () => {
    await document.fonts.ready;
    const state=window.__CODEX_DREAM_SKIN_STATE__;
    for (let i=0;i<120 && !state?.analysis;i++) await new Promise(requestAnimationFrame);
    for (let i=0;i<2;i++) await new Promise(requestAnimationFrame);
    const visible = selector => { const el=document.querySelector(selector); if (!el) return false; const r=el.getBoundingClientRect(),s=getComputedStyle(el); return r.width>0 && r.height>0 && r.left<innerWidth && r.top<innerHeight && r.right>0 && r.bottom>0 && s.display!=='none' && s.visibility!=='hidden' && Number(s.opacity)>0; };
    return { artReady:Boolean(state?.analysis), active:document.documentElement.getAttribute('data-dream-skin')==='active',
      scope:state?.scope?.baseState, level:state?.scope?.level, shell:document.documentElement.getAttribute('data-dream-shell'),
      overflow:Math.max(document.documentElement.scrollWidth,document.body.scrollWidth)>innerWidth+1,
      sidebar:visible('aside'), main:visible('main'),
      content:visible('${scenario.route === 'home' ? 'h1' : scenario.route === 'thread' ? '[data-message-author-role]' : '[data-settings-panel-slug]'}'),
      composer:${scenario.route !== 'settings' ? "visible('[data-ds-part=\"composer\"]')" : 'true'} };
  })()`);
  if (!metrics.artReady || !metrics.active || metrics.scope !== scenario.route || metrics.level !== scenario.scopeLevel || metrics.shell !== scenario.shell || metrics.overflow || !metrics.sidebar || !metrics.main || !metrics.content || !metrics.composer) throw new Error(`Synthetic render invariant failed: ${JSON.stringify(metrics)}`);
  const { data } = await send('Page.captureScreenshot',{format:'png',captureBeyondViewport:false,fromSurface:true});
  return { bytes:Buffer.from(data,'base64'), metrics };
}

export async function run(options) {
  const fixtures = scenarios.map(scenario => ({scenario,html:renderFixture(fixtureFor(scenario))}));
  const output = path.resolve(options.update ? options.candidate : options.out);
  const baselineDir = path.resolve(options.baseline);
  if (output === baselineDir || output.startsWith(baselineDir+path.sep)) throw new Error('Output must be separate from reviewed baselines');
  if (options.update) { await fs.mkdir(path.dirname(output),{recursive:true}); await fs.mkdir(output,{recursive:false}); }
  else await fs.mkdir(output,{recursive:true});
  const browser = await launchBrowser(await browserPath(options.browser));
  const report = {schema:1,environment:null,cases:{},sources:{},results:[],threshold:THRESHOLD};
  try {
    const version = await browser.send('Browser.getVersion');
    const probe = await page(browser);
    let font;
    try { font = await evaluate(probe.send, `(() => {const c=new OffscreenCanvas(600,80),x=c.getContext('2d');x.font='16px Arial,sans-serif';x.fillText('Synthetic 合成 🧪🌙✨',0,40);return Array.from(x.getImageData(0,0,600,80).data).join(',')})()`); }
    finally { await probe.close(); }
    report.environment = {browser:version.product,platform:os.platform(),arch:os.arch(),osRelease:os.release(),fontHash:sha(font),deviceScaleFactor:1};
    for (const platform of ['macos','windows']) for (const {scenario} of fixtures) report.cases[`${platform}-${scenario.id}`] = {width:scenario.width,height:scenario.height,route:scenario.route,shell:scenario.shell,safeArea:scenario.safeArea,taskMode:scenario.taskMode,readinessCase:scenario.readinessCase,scopeLevel:scenario.scopeLevel};
    let baseline;
    if (!options.update) {
      baseline = JSON.parse(await fs.readFile(path.join(baselineDir,'manifest.json'),'utf8'));
      validateBaseline(report,baseline);
    }
    for (const platform of ['macos','windows']) {
      for (const {scenario,html} of fixtures) {
        const id = `${platform}-${scenario.id}`;
        const {payload,...source} = await payloadFor(platform,scenario);
        report.sources[platform] = source;
        const target = await page(browser);
        try {
          const {bytes,metrics} = await screenshot(target.send,platform,scenario,html,payload);
          await fs.writeFile(path.join(output,`${id}.png`),bytes);
          let comparison = {pass:true};
          if (!options.update) {
            const expected = await fs.readFile(path.join(baselineDir,`${id}.png`));
            if (sha(expected) !== baseline.images?.[id]) throw new Error('Baseline image hash differs from its reviewed manifest');
            comparison = await diffImages(target.send,expected,bytes);
            if (comparison.diff) {
              await fs.writeFile(path.join(output,`${id}.diff.png`),Buffer.from(comparison.diff,'base64'));
              delete comparison.diff;
            }
          }
          if (comparison.pass) await fs.rm(path.join(output,`${id}.diff.png`),{force:true});
          report.images ??= {}; report.images[id] = sha(bytes);
          report.results.push({id,metrics,...comparison});
          console.log(`${comparison.pass ? 'PASS' : 'FAIL'} ${id}${comparison.ratio === undefined ? '' : ` changed=${comparison.ratio}`}`);
        } finally { await target.close(); }
      }
    }
    report.pass = report.results.every(result => result.pass);
    if (options.update) {
      report.reason = options.reason;
      await fs.writeFile(path.join(output,'manifest.json'),JSON.stringify(report,null,2)+'\n');
    }
    return report;
  } finally {
    await browser.close();
    await fs.writeFile(path.join(output,'report.json'),JSON.stringify(report,null,2)+'\n');
  }
}
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { const result = await run(parseArgs(process.argv.slice(2))); if (!result.pass) process.exitCode=1; }
  catch (error) { console.error(error.message); process.exitCode=1; }
}
