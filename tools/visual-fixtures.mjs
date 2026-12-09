import { readFile } from 'node:fs/promises';

const readiness = JSON.parse(await readFile(new URL('./fixtures/renderer-readiness.json', import.meta.url), 'utf8'));
const COPY = Object.freeze({
  title: 'Synthetic renderer fixture', sidebar: 'Fixture navigation', project: 'Demo project',
  home: 'What shall we build?', thread: 'Synthetic task', settings: 'General settings',
  card: 'Build a small example', prompt: 'Describe a synthetic task', send: 'Send',
  user: '请检查这个虚构示例的布局，保留侧栏和输入框。🧪',
  assistant: '合成内容用于检查换行与可读性。没有真实会话、账户或工作区。🌙✨'.repeat(3),
  general: 'General', appearance: 'Appearance', option: 'Use system appearance',
});
const CLASSES = new Set(['fixture-shell', 'app-shell-left-panel', 'app-header-tint', 'main-surface',
  'fixture-content', 'fixture-hero', 'group/home-suggestions', 'group/project-selector',
  'thread-scroll-container', 'composer-surface-chrome', '_footer_fixture', 'fixture-setting']);
const ATTRS = {
  role: ['main'], 'data-testid': ['home-icon'], name: ['prompt'],
  'data-settings-panel-slug': ['general-settings'],
  'data-message-author-role': ['user', 'assistant'],
  'data-markdown-text-style': ['assistant-message'],
  'data-app-shell-titlebar': ['true'], 'data-app-shell-main-surface': ['true'],
};
const TAGS = new Set(['div', 'aside', 'header', 'main', 'section', 'h1', 'h2', 'p', 'button', 'textarea', 'span']);
const node = (tag, attrs = {}, children = [], text) => ({ tag, attrs, children, ...(text === undefined ? {} : { text }) });
const label = (tag, key, attrs = {}) => node(tag, attrs, [], COPY[key]);
const composer = () => node('div', { class: 'composer-surface-chrome' }, [
  label('textarea', 'prompt', { name: 'prompt' }),
  node('div', { class: '_footer_fixture' }, [label('button', 'send')]),
]);
export const scenarios = Object.freeze([
  ['home',320,'left','ambient'], ['home',1280,'center','banner'],
  ['thread',768,'right','full'], ['thread',1920,'none','ambient'],
  ['settings',320,'center','ambient'], ['settings',1280,'left','banner'],
].flatMap(([route,width,safeArea,taskMode]) => ['light','dark'].map(shell =>
  Object.freeze({ id: `${route}-${shell}-${width}`, route, shell, width, height: 800, safeArea, taskMode,
    readinessCase: readiness.cases.find(entry => (entry.route ?? 'thread') === route && entry.pass === true)?.name,
    scopeLevel: (readiness.routes[route]?.scope ?? readiness.renderer.scope).level }))));

export function fixtureFor(scenario) {
  if (!scenarios.includes(scenario)) throw new Error('Unknown synthetic scenario');
  let content;
  if (scenario.route === 'home') content = node('section', { role: 'main', class: 'fixture-content' }, [
    node('div', { class: 'fixture-hero' }, [node('span', { 'data-testid': 'home-icon' }), label('h1','home')]),
    node('div', { class: 'group/home-suggestions' }, [label('button','card')]),
    label('button','project', { class: 'group/project-selector' }), composer(),
  ]);
  if (scenario.route === 'thread') content = node('section', { class: 'fixture-content' }, [
    node('div', { class: 'thread-scroll-container' }, [
      label('p','user', { 'data-message-author-role': 'user' }),
      node('div', { 'data-message-author-role': 'assistant' }, [label('p','assistant', { 'data-markdown-text-style': 'assistant-message' })]),
    ]), composer(),
  ]);
  if (scenario.route === 'settings') content = node('section', {
    class: 'fixture-content', 'data-settings-panel-slug': 'general-settings',
  }, [label('h1','settings'), node('div', { class: 'fixture-setting' }, [
    label('h2','appearance'), label('button','option'),
  ])]);
  return { schema: 1, tree: node('div', { class: 'fixture-shell' }, [
    node('aside', { class: 'app-shell-left-panel' }, [label('h2','sidebar'), label('button','project'), label('button','general')]),
    node('main', { class: 'main-surface', 'data-app-shell-main-surface': 'true' }, [
      label('header', scenario.route, { class: 'app-header-tint', 'data-app-shell-titlebar': 'true' }), content,
    ]),
  ]) };
}

export function validateFixture(fixture) {
  const reject = () => { throw new Error('Synthetic fixture rejected by privacy/structure gate'); };
  const keys = (value, allowed) => {
    if (!value || typeof value !== 'object' || Array.isArray(value) ||
      Object.keys(value).some(key => !allowed.includes(key))) reject();
  };
  keys(fixture, ['schema','tree']);
  if (fixture.schema !== 1) reject();
  let count = 0;
  const visit = (entry, depth) => {
    if (++count > 100 || depth > 12) reject();
    keys(entry, ['tag','attrs','children','text']);
    if (!TAGS.has(entry.tag)) reject();
    keys(entry.attrs, ['class', ...Object.keys(ATTRS)]);
    for (const [key,value] of Object.entries(entry.attrs)) {
      if (key === 'class' ? !CLASSES.has(value) : !ATTRS[key].includes(value)) reject();
    }
    if (entry.text !== undefined && (typeof entry.text !== 'string' || entry.text.length > 128 || !Object.values(COPY).includes(entry.text))) reject();
    if (!Array.isArray(entry.children) || (entry.text !== undefined && entry.children.length)) reject();
    for (const child of entry.children) visit(child, depth + 1);
  };
  visit(fixture.tree,0);
  if (fixture.tree.tag !== 'div' || fixture.tree.attrs.class !== 'fixture-shell') reject();
}
const escape = text => String(text).replace(/[&<>"']/g, ch => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' }[ch]));

export function renderFixture(fixture) {
  validateFixture(fixture);
  const render = entry => `<${entry.tag}${Object.entries(entry.attrs).map(([key,value]) => ` ${key}="${escape(value)}"`).join('')}>${entry.text === undefined ? entry.children.map(render).join('') : escape(entry.text)}</${entry.tag}>`;
  return `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data: blob:; font-src 'none'">
<title>${COPY.title}</title><style>
* { box-sizing:border-box; } html,body { margin:0; width:100%; height:100%; }
body { font:16px/1.5 Arial,sans-serif; color:#24272b; background:#f6f7f8; }
.fixture-shell { display:flex; height:100vh; } aside { flex:0 0 220px; padding:20px; background:#e9ecef; }
main { flex:1; min-width:0; background:#fff; container-type:inline-size; }
header { height:52px; padding:14px 20px; background:#eceef0; }
.fixture-content { padding:28px; max-width:940px; margin:auto; }
h1 { font-size:28px; } h2 { font-size:18px; } p,button { overflow-wrap:anywhere; }
html.electron-dark button { background:#252b32; color:#edf0f1; }
button,textarea { font:inherit; color:inherit; border:1px solid #89949c; border-radius:10px; background:#fafbfc; padding:10px; max-width:100%; }
aside button { display:block; margin:16px 0; } .group\\/home-suggestions { margin:20px 0; }
.composer-surface-chrome { margin-top:24px; padding:16px; border:1px solid #89949c; border-radius:16px; background:#f6f7f8; }
textarea { display:block; width:100%; height:76px; resize:none; background:transparent; }
._footer_fixture { display:flex; justify-content:flex-end; margin-top:8px; }
.thread-scroll-container { max-height:440px; overflow:auto; } [data-message-author-role] { padding:16px; border-radius:12px; margin:12px 0; }
.fixture-setting { padding:20px; border:1px solid #89949c; border-radius:12px; }
@media(max-width:600px) { aside { flex-basis:88px; padding:8px; } aside h2 { font-size:12px; } .fixture-content { padding:12px; } }
*,*::before,*::after { animation:none !important; transition:none !important; caret-color:transparent !important; scroll-behavior:auto !important; }
</style></head><body>${render(fixture.tree)}</body></html>`;
}
