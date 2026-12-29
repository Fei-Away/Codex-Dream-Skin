import test from "node:test";
import assert from "node:assert/strict";
import { routeNotifications } from "../scripts/notifications.mjs";

function fixture(t) {
  const sent = [], navigations = [], forwarded = [], actions = [];
  const original = { show: item => forwarded.push(item.id), hide() {} };
  const services = {
    notifications: original,
    windowNavigation: { navigateInOwnerWindow: target => navigations.push(target) },
  };
  const router = routeNotifications(services, request => sent.push(request));
  t.after(() => router.close());
  const show = (id, extra = {}) => services.notifications.show({
    id, kind: "question", hostId: "local", conversationId: id, navigationPath: "/" + id,
    title: "Task", body: "Waiting", ...extra,
  }, action => { actions.push(action); return { path: "/" + id, state: { tab: id } }; });
  return { services, original, router, sent, navigations, forwarded, actions, show };
}

test("opening a conversation still registers its visibility on the original RPC service", t => {
  const { original, services } = fixture(t);
  original.registerVisibleConversation = function (id) { assert.equal(this, original); return id; };
  assert.equal(services.notifications.registerVisibleConversation("chat"), "chat");
});

test("the selected toast opens its original thread once, without a Store notification", async t => {
  const { show, router, sent, navigations, forwarded } = fixture(t);
  show("first");
  show("next", { kind: "turn-complete", deduplicate: true });
  show("next", { kind: "turn-complete", deduplicate: true });
  assert.equal(sent.length, 2);
  assert.ok(!JSON.stringify(sent).includes("first"));
  await router.receive({ key: sent[0].key, kind: "open" });
  await router.receive({ key: sent[0].key, kind: "open" });
  assert.deepEqual(navigations, [{ path: "/first", state: { tab: "first" },
    notificationThread: { hostId: "local", conversationId: "first" } }]);
  assert.deepEqual(forwarded, []);
});

test("a full notification queue forwards new requests but still drops duplicates", async t => {
  const { show, router, sent, forwarded } = fixture(t);
  const options = { kind: "turn-complete", deduplicate: true };
  for (let i = 0; i < 32; i++) show(`task-${i}`, options);

  show("task-0", options);
  show("overflow", options);
  assert.equal(sent.length, 32);
  assert.deepEqual(forwarded, ["overflow"]);

  await router.receive({ key: sent[0].key, kind: "dismissed" });
  show("overflow", options);
  assert.equal(sent.length, 33);
});

test("withdrawals, preferences and provider failure have separate outcomes", async t => {
  const { show, services, original, router, sent, navigations, forwarded } = fixture(t);
  show("gone");
  services.notifications.hide({ conversationId: "gone" });
  await router.receive({ key: sent[0].key, kind: "open" });
  show("off");
  await router.receive({ key: sent.at(-1).key, kind: "disabled" });
  show("error");
  await router.receive({ key: sent.at(-1).key, kind: "failed" });
  show("already-shown");
  await router.receive({ key: sent.at(-1).key, kind: "shown" });
  await router.receive({ key: sent.at(-1).key, kind: "failed" });
  show("other", { kind: "agent-message" });
  assert.deepEqual(navigations, []);
  assert.deepEqual(forwarded, ["error", "other"]);
  router.close();
  assert.equal(services.notifications, original);
});

test("only a selected action can approve, and replies stay bound to the originating callback", async t => {
  const { show, router, sent, actions, navigations } = fixture(t);
  show("check", { kind: "permission", actions: [{ title: "Decline", id: "b", actionType: "decline" }] });
  await router.receive({ key: sent.at(-1).key, kind: "0" });
  show("answer", { kind: "turn-complete", replyPlaceholder: "Reply" });
  await router.receive({ key: sent.at(-1).key, kind: "reply", reply: "OK" });
  assert.deepEqual(actions, [{ id: "b", type: "decline", reply: null }, { id: null, type: "reply", reply: "OK" }]);
  assert.deepEqual(navigations, []);
});
