function containsScopePseudo(selector) {
  let quote = null;
  let comment = false;
  for (let i = 0; i < selector.length; i += 1) {
    const ch = selector[i];
    if (comment) {
      if (selector.startsWith("*/", i)) { comment = false; i += 1; }
      continue;
    }
    if (ch === "\\") { i += 1; continue; }
    if (quote) { if (ch === quote) quote = null; continue; }
    if (selector.startsWith("/*", i)) { comment = true; i += 1; continue; }
    if (ch === '"' || ch === "'") { quote = ch; continue; }
    if (ch === ":" && selector[i - 1] !== ":" && /^:scope(?![\w-])/i.test(selector.slice(i))) {
      return true;
    }
  }
  return false;
}

// Build-time extraction only. Runtime replaces these exact selector fragments;
// it does not parse CSS, and the published CSS remains the canonical source.
export function cssPredicateManifest(css) {
  const predicates = new Map();
  let quote = null;
  let comment = false;
  for (let i = 0; i < css.length; i += 1) {
    const char = css[i];
    if (comment) {
      if (css.startsWith("*/", i)) { comment = false; i += 1; }
      continue;
    }
    if (char === "\\") { i += 1; continue; }
    if (quote) { if (char === quote) quote = null; continue; }
    if (css.startsWith("/*", i)) { comment = true; i += 1; continue; }
    if (char === '"' || char === "'") { quote = char; continue; }
    if (!css.startsWith(":has(", i)) continue;

    const start = i;
    let branchStart = i + 5;
    const stack = [")"];
    const branches = [];
    let innerQuote = null;
    let innerComment = false;
    let closed = false;
    const addBranch = (end) => {
      const branch = css.slice(branchStart, end).trim();
      if (!branch || /^[>+~]\s*$/.test(branch) || /[>+~]\s*$/.test(branch)) {
        throw new Error("Malformed :has() relative selector branch");
      }
      branches.push(branch);
    };
    for (i += 5; i < css.length; i += 1) {
      const current = css[i];
      if (innerComment) {
        if (css.startsWith("*/", i)) { innerComment = false; i += 1; }
        continue;
      }
      if (current === "\\") { i += 1; continue; }
      if (innerQuote) { if (current === innerQuote) innerQuote = null; continue; }
      if (css.startsWith("/*", i)) { innerComment = true; i += 1; continue; }
      if (current === '"' || current === "'") { innerQuote = current; continue; }
      if (css.startsWith(":has(", i)) throw new Error("Nested :has() is unsupported");
      if (current === "(" || current === "[") stack.push(current === "(" ? ")" : "]");
      else if (current === ")" || current === "]") {
        if (stack.pop() !== current) throw new Error("Unbalanced :has() selector");
        if (!stack.length) { addBranch(i); closed = true; break; }
      } else if (current === "," && stack.length === 1) {
        addBranch(i);
        branchStart = i + 1;
      } else if (current === "{" || current === "}" || current === ";") {
        throw new Error("Malformed :has() selector boundary");
      }
    }
    if (!closed) throw new Error("Unclosed :has() selector");
    const selector = css.slice(start, i + 1);
    if (containsScopePseudo(selector)) {
      throw new Error(":scope inside :has() is unsupported");
    }
    if (!predicates.has(selector)) {
      const attribute = `data-dream-has-${predicates.size}`;
      // :where(marker) adds no specificity. The impossible second branch
      // carries exactly :has()'s max argument specificity. Prefixing every
      // relative branch with * makes >, + and ~ valid complex selectors.
      const specificityBranch = branches.map((branch) => `* ${branch}`).join(", ");
      predicates.set(selector, {
        selector,
        attribute,
        branches: branches.map((branch) => {
          // Leading comments do not affect the relative combinator. Preserve
          // the remaining selector verbatim for the runtime leaf query.
          const relative = branch.replace(/^(?:\s|\/\*[\s\S]*?\*\/)+/, "");
          const combinator = /^[>+~]/.exec(relative)?.[0];
          return {
            selector: combinator ? relative.slice(1).trim() : relative,
            relation: ({ ">": "child", "+": "adjacent", "~": "sibling" })[combinator] ?? "descendant",
          };
        }),
        replacement: `:is(:where([${attribute}]), :is(${specificityBranch}):not(*))`,
      });
    }
  }
  if (quote || comment) throw new Error("Unclosed CSS string or comment");
  return [...predicates.values()];
}

function normalizeHasArgument(argument) {
  let out = "";
  let quote = null;
  let comment = false;
  for (let i = 0; i < argument.length; i += 1) {
    const ch = argument[i];
    if (comment) {
      if (argument.startsWith("*/", i)) { comment = false; i += 1; }
      continue;
    }
    if (ch === "\\") { out += argument.slice(i, i + 2); i += 1; continue; }
    if (quote) {
      out += ch;
      if (ch === quote) quote = null;
      continue;
    }
    if (argument.startsWith("/*", i)) { comment = true; i += 1; continue; }
    if (ch === '"' || ch === "'") { quote = ch; out += ch; continue; }
    out += ch;
  }
  return out.replace(/[\s\f]+/g, " ").trim();
}

function selectorSegmentAt(css, hasIndex) {
  let start = 0;
  let quote = null;
  let comment = false;
  let depth = 0;
  for (let i = 0; i < hasIndex; i += 1) {
    const ch = css[i];
    if (comment) {
      if (css.startsWith("*/", i)) { comment = false; i += 1; }
      continue;
    }
    if (ch === "\\") { i += 1; continue; }
    if (quote) { if (ch === quote) quote = null; continue; }
    if (css.startsWith("/*", i)) { comment = true; i += 1; continue; }
    if (ch === '"' || ch === "'") { quote = ch; continue; }
    if (ch === "(" || ch === "[") { depth += 1; continue; }
    if (ch === ")" || ch === "]") { depth = Math.max(0, depth - 1); continue; }
    if (depth === 0 && (ch === "," || ch === "{" || ch === "}" || ch === ";")) {
      start = i + 1;
    }
  }
  return normalizeHasArgument(css.slice(start, hasIndex));
}

// Runtime host-scoping in renderer-inject.js evaluates :has(*) only on
// [data-app-shell-main-content-top-fade], bare :has(table) only on
// [role="dialog"] [data-testid="image-preview-dismiss-area"] > *,
// :has(> .workspace > main.thread-pane) only on .messaging-root.messaging-embedded,
// and :has(.message-bubble) only on .message-bubble. Fail closed at sync/test
// time if any CSS rule uses these predicates on another host.
export function validateScopedPredicateHosts(css) {
  let quote = null;
  let comment = false;
  let starCount = 0;
  let tableCount = 0;
  let dotRootCount = 0;
  let dotNestedBubbleCount = 0;
  for (let i = 0; i < css.length; i += 1) {
    const ch = css[i];
    if (comment) {
      if (css.startsWith("*/", i)) { comment = false; i += 1; }
      continue;
    }
    if (ch === "\\") { i += 1; continue; }
    if (quote) { if (ch === quote) quote = null; continue; }
    if (css.startsWith("/*", i)) { comment = true; i += 1; continue; }
    if (ch === '"' || ch === "'") { quote = ch; continue; }
    if (!css.startsWith(":has(", i)) continue;
    const start = i;
    const stack = [")"];
    let innerQuote = null;
    let innerComment = false;
    for (i += 5; i < css.length; i += 1) {
      const current = css[i];
      if (innerComment) {
        if (css.startsWith("*/", i)) { innerComment = false; i += 1; }
        continue;
      }
      if (current === "\\") { i += 1; continue; }
      if (innerQuote) { if (current === innerQuote) innerQuote = null; continue; }
      if (css.startsWith("/*", i)) { innerComment = true; i += 1; continue; }
      if (current === '"' || current === "'") { innerQuote = current; continue; }
      if (current === "(" || current === "[") stack.push(current === "(" ? ")" : "]");
      else if (current === ")" || current === "]") {
        stack.pop();
        if (!stack.length) break;
      }
    }
    const rawArg = css.slice(start + 5, i);
    const normalizedArg = normalizeHasArgument(rawArg);
    if (normalizedArg === "*") {
      starCount += 1;
      const before = selectorSegmentAt(css, start);
      if (rawArg !== "*" || !before.endsWith("[data-app-shell-main-content-top-fade]:not(")) {
        throw new Error(`Unsupported :has(*) host or spacing: ${before}:has(${rawArg})`);
      }
    } else if (normalizedArg === "table") {
      tableCount += 1;
      const before = selectorSegmentAt(css, start);
      if (rawArg !== "table"
        || before !== 'html[data-dream-skin="active"] [role="dialog"] [data-testid="image-preview-dismiss-area"] >') {
        throw new Error(`Unsupported :has(table) host or spacing: ${before}:has(${rawArg})`);
      }
    } else if (normalizedArg === "> .workspace > main.thread-pane") {
      dotRootCount += 1;
      const before = selectorSegmentAt(css, start);
      if (rawArg !== "> .workspace > main.thread-pane"
        || !before.endsWith(".messaging-root.messaging-embedded")) {
        throw new Error(`Unsupported Dot root :has() host or spacing: ${before}:has(${rawArg})`);
      }
    } else if (normalizedArg === ".message-bubble") {
      dotNestedBubbleCount += 1;
      const before = selectorSegmentAt(css, start);
      if (rawArg !== ".message-bubble" || !before.endsWith(".message-bubble")) {
        throw new Error(`Unsupported :has(.message-bubble) host or spacing: ${before}:has(${rawArg})`);
      }
    }
  }
  return { starCount, tableCount, dotRootCount, dotNestedBubbleCount };
}
