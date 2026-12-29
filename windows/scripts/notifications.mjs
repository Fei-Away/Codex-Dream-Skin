import { spawn } from "node:child_process";
import { randomBytes } from "node:crypto";
import { fileURLToPath } from "node:url";
import { createInterface } from "node:readline";

// Runs only in the verified main renderer. Keep routes, request IDs and
// callbacks in their original window. The native host gets display text only.
export function routeNotifications(services, send) {
  const original = services.notifications;
  const navigation = services.windowNavigation;
  if (!original || typeof original.show !== "function" || typeof original.hide !== "function" ||
      typeof navigation?.navigateInOwnerWindow !== "function") return null;
  const pending = new Map();
  const seen = new Set();
  let sequence = 0;

  function remove(key, hide = true) {
    const entry = pending.get(key);
    if (!entry) return;
    clearTimeout(entry.timeout);
    pending.delete(key);
    if (hide) send({ key });
  }

  async function receive({ key, kind, reply }) {
    const entry = pending.get(key);
    if (!entry) return;
    const [item, callback, shown, skipped] = entry.args;
    if (kind === "shown") {
      if (entry.shown) return;
      entry.shown = true;
      clearTimeout(entry.timeout);
      entry.timeout = setTimeout(() => remove(key), 86400000);
      shown?.(document.hasFocus());
      return;
    }
    remove(key, kind === "timeout");
    if (kind === "disabled") return skipped?.("disabled");
    if (kind === "failed" || kind === "timeout") {
      // A host exit during maintenance must not replay a visible toast via the Store.
      if (!entry.shown) original.show(...entry.args)?.[Symbol.dispose]?.();
      return;
    }
    if (kind === "dismissed") return;
    const button = /^[0-3]$/.test(kind) ? item.actions?.[Number(kind)] : null;
    const isReply = kind === "reply" && item.replyPlaceholder && typeof reply === "string" && reply.trim();
    if (!button && !isReply && kind !== "open") return;
    const target = await callback({ id: button?.id ?? null, type: button?.actionType ?? kind, reply: isReply ? reply : null });
    if (kind === "open" && target?.path && target.path === item.navigationPath) {
      await navigation.navigateInOwnerWindow({
        path: target.path, state: target.state,
        notificationThread: { hostId: item.hostId, conversationId: item.conversationId },
      });
    }
  }

  // Codex also registers visible conversations and previews sounds through
  // this service. Keep its RPC methods bound to the original receiver.
  const replacement = new Proxy({
    show(...args) {
      const [item, callback] = args;
      if (!["question", "turn-complete", "permission"].includes(item?.kind) ||
          typeof callback !== "function" || !item.id || !item.hostId || !item.conversationId ||
          !item.navigationPath || typeof item.title !== "string" || typeof item.body !== "string" ||
          item.fromDot) return original.show(...args);
      if (item.deduplicate && seen.has(item.id)) return;
      if (pending.size >= 32) return original.show(...args);
      if (item.deduplicate) {
        seen.add(item.id);
        if (seen.size > 1000) seen.delete(seen.values().next().value);
      }
      for (const [key, entry] of pending) if (entry.args[0].id === item.id) remove(key);

      const key = ++sequence;
      const timeout = setTimeout(() => receive({ key, kind: "timeout" }), 8000);
      pending.set(key, { args, timeout });
      const dispatch = (silent) => {
        if (!pending.has(key)) return;
        send({ key, title: item.title.slice(0, 256), body: item.body.slice(0, 2048),
          actions: (item.actions ?? []).slice(0, 4).map(a => a.title),
          reply: item.replyPlaceholder ?? null, silent });
      };
      if (!services.settings?.read) return dispatch(true);
      Promise.resolve(services.settings.read("notifications-sound")).then(setting => {
        try { dispatch(setting.effective === "none"); }
        finally { setting[Symbol.dispose]?.(); }
      }).catch(() => dispatch(true));
    },
    hide(query) {
      for (const [key, { args: [item] }] of pending) {
        if (query.notificationId != null ? query.notificationId === item.id :
            query.conversationId === item.conversationId || query.navigationPath === item.navigationPath) remove(key);
      }
      return original.hide(query);
    },
  }, {
    get(target, property) {
      if (Object.hasOwn(target, property)) return target[property];
      const value = original[property];
      return typeof value === "function" ? value.bind(original) : value;
    },
  });
  services.notifications = replacement;
  if (services.notifications !== replacement) return null;
  return { receive, close() {
    if (services.notifications === replacement) services.notifications = original;
    for (const key of pending.keys()) remove(key);
  } };
}

async function attach(binding, route) {
  const send = window[binding];
  if (typeof send !== "function" || location.origin !== "app://-" || window !== window.top ||
      !document.querySelector("main")) return null;
  // Resolve only an already loaded app entry and its initialized service
  // export. Module IDs and asset hashes change between Store versions.
  for (const script of Array.from(document.scripts).reverse()) {
    if (script.type !== "module" || !/^app:\/\/-\/assets\/[\w.-]+\.js$/.test(script.src)) continue;
    const cache = (await import(script.src)).__webpack_require__?.c;
    if (!cache) continue;
    const live = Object.values(cache).find(m => Object.hasOwn(m?.exports ?? {}, "setAppServices") &&
      Object.hasOwn(m.exports, "appServices"))?.exports;
    if (!live?.appServices) continue;
    delete window[binding];
    const previous = Symbol.for("codex-dream-skin.notification-cleanup");
    window[previous]?.();
    const owner = route(live.appServices, request => send(JSON.stringify(request)));
    if (!owner) return null;
    window[previous] = () => {
      owner.close();
      delete window[previous];
    };
    return owner;
  }
  return null;
}

// Each verified window owns its callbacks and an on-demand native host.
// Releasing the pipe withdraws its remaining toasts, including on watcher exit.
export function watchNotifications(session) {
  const name = "__dsNotify_" + randomBytes(12).toString("hex");
  const keys = new Map();
  let child, owner, closed = false;
  function release(key) {
    keys.delete(key);
    if (!keys.size) {
      child?.stdin.end();
      child = null;
    }
  }
  function deliver(key, kind, reply) {
    if (!owner || closed) return;
    if (kind !== "shown") release(key);
    session.send("Runtime.callFunctionOn", {
      objectId: owner, functionDeclaration: "function(event) { return this.receive(event); }",
      arguments: [{ value: { key, kind, reply } }], awaitPromise: true, returnByValue: true,
    }).then(result => {
      if (result.exceptionDetails) console.error("[dream-skin] notification action unavailable");
    }).catch(() => {});
  }
  function startHost() {
    const host = spawn(fileURLToPath(new URL("../assets/theme-manager/DreamSkin.ThemeManager.exe", import.meta.url)),
      ["--notification-host"], { windowsHide: true, stdio: ["pipe", "pipe", "ignore"] });
    const failed = () => {
      if (child !== host) return;
      child = null;
      host.stdin.destroy();
      for (const key of keys.keys()) deliver(key, "failed");
    };
    host.on("error", failed).on("close", failed);
    host.stdin.on("error", failed);
    createInterface({ input: host.stdout }).on("line", line => {
      if (child !== host) return;
      let message;
      try { message = JSON.parse(line); } catch { return; }
      for (const [key, token] of keys) {
        if (token === message?.key) {
          deliver(key, message.kind, message.reply);
          break;
        }
      }
    });
    return host;
  }
  session.on("Runtime.bindingCalled", event => {
    if (closed || !owner || event.name !== name || typeof event.payload !== "string" || event.payload.length > 32768) return;
    let request;
    try { request = JSON.parse(event.payload); } catch { return; }
    const key = request?.key;
    if (!Number.isSafeInteger(key) || key < 1) return;
    if (request.title === undefined) {
      if (keys.has(key)) child?.stdin.write(JSON.stringify({ Key: keys.get(key) }) + "\n");
      release(key);
      return;
    }
    if (keys.has(key) || keys.size >= 32 || typeof request.title !== "string" ||
        typeof request.body !== "string" || !Array.isArray(request.actions)) return;
    const token = randomBytes(8).toString("hex");
    keys.set(key, token);
    child ??= startHost();
    child.stdin.write(JSON.stringify({ Key: token, Title: request.title, Body: request.body,
      Actions: request.actions, Reply: request.reply, Silent: request.silent }) + "\n");
  });
  function reset() {
    owner = null;
    keys.clear();
    child?.stdin.end();
    child = null;
  }
  async function install() {
    if (closed || owner) return;
    const result = await session.send("Runtime.evaluate", {
      expression: "(" + attach + ")(" + JSON.stringify(name) + ", " + routeNotifications + ")",
      awaitPromise: true,
    });
    owner = !result.exceptionDetails && result.result?.objectId;
    if (!closed && owner) console.log("[dream-skin] notification routing active");
    else console.error("[dream-skin] using default notifications");
  }
  session.on("Runtime.executionContextsCleared", reset);
  session.ws.addEventListener("close", () => { closed = true; reset(); }, { once: true });
  session.send("Runtime.addBinding", { name }).then(install).catch(() => {
    console.error("[dream-skin] notification routing unavailable");
  });
}
