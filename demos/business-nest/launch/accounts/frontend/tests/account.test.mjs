import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { createAccountController, profilePayload } from "../account-controller.mjs";
import { createProfileRepository, PROFILE_SELECT } from "../profile-repository.mjs";

const here = fileURLToPath(new URL("../", import.meta.url));
const confirmed = { id: "user-a", email: "owner@example.test", email_confirmed_at: "2026-01-01T00:00:00Z" };
const blankProfile = {
  id: "profile-a", owner_id: "user-a", business_name: "Kasi Cakes", about: "Fresh bakes",
  whatsapp_number: "+27123456789", publicly_visible: false, written_reviews_enabled: true,
  created_at: "2026-01-02T00:00:00Z"
};

function mockAuth(overrides = {}) {
  const calls = [];
  const auth = {
    getSession: async () => ({ data: { session: null }, error: null }),
    signUp: async params => { calls.push(["signUp", params]); return { data: { user: { id: "user-new", email: params.email }, session: null }, error: null }; },
    signInWithPassword: async params => { calls.push(["signInWithPassword", params]); return { data: { user: confirmed, session: { user: confirmed } }, error: null }; },
    resetPasswordForEmail: async (...args) => { calls.push(["resetPasswordForEmail", ...args]); return { error: null }; },
    updateUser: async input => { calls.push(["updateUser", input]); return { data: { user: confirmed }, error: null }; },
    signOut: async () => { calls.push(["signOut"]); return { error: null }; },
    ...overrides
  };
  return { auth, calls };
}

function profileMock(overrides = {}) {
  const calls = [];
  return {
    calls,
    repo: {
      findOwned: async ownerId => { calls.push(["findOwned", ownerId]); return null; },
      createOwned: async (ownerId, payload) => { calls.push(["createOwned", ownerId, payload]); return { ...blankProfile, ...payload, owner_id: ownerId }; },
      updateOwned: async (ownerId, profileId, payload) => { calls.push(["updateOwned", ownerId, profileId, payload]); return { ...blankProfile, ...payload, owner_id: ownerId }; },
      ...overrides
    }
  };
}

const profileInput = {
  business_name: "  Kasi Cakes ", about: " Fresh bakes ", whatsapp_number: "+27123456789",
  publicly_visible: true, written_reviews_enabled: false
};

test("profile payload matches SQL bounds and strips extras", () => {
  const result = profilePayload({ ...profileInput, owner_id: "attacker", id: "spoof" });
  assert.deepEqual(result.issues, []);
  assert.deepEqual(result.payload, {
    business_name: "Kasi Cakes", about: "Fresh bakes", whatsapp_number: "+27123456789",
    publicly_visible: true, written_reviews_enabled: false
  });
  assert.equal(profilePayload({ ...profileInput, business_name: " " }).issues.length, 1);
  assert.equal(profilePayload({ ...profileInput, about: "a".repeat(1001) }).issues.length, 1);
  assert.equal(profilePayload({ ...profileInput, whatsapp_number: "" }).issues.length, 1);
});

test("signed-out initialization makes no profile/database request", async () => {
  const { auth } = mockAuth();
  const profiles = profileMock();
  const controller = createAccountController({ auth, profiles: profiles.repo });
  await controller.initialize();
  assert.equal(controller.state().mode, "signed-out");
  assert.equal(profiles.calls.length, 0);
});

test("unconfirmed session is signed out and cannot read owner profile", async () => {
  const { auth, calls } = mockAuth({ getSession: async () => ({ data: { session: { user: { id: "user-a", email: "owner@example.test" } } }, error: null }) });
  const profiles = profileMock();
  const controller = createAccountController({ auth, profiles: profiles.repo });
  await controller.initialize();
  assert.equal(controller.state().mode, "confirmation-required");
  assert.equal(controller.state().user, null);
  assert.deepEqual(calls.map(call => call[0]), ["signOut"]);
  assert.equal(profiles.calls.length, 0);
});

test("signup uses only same-page redirect passed by UI and requires verification", async () => {
  const { auth, calls } = mockAuth();
  const profiles = profileMock();
  const controller = createAccountController({ auth, profiles: profiles.repo });
  await controller.signUp("new@example.test", "secure-password", "https://nest.example/account/index.html");
  assert.equal(calls[0][0], "signUp");
  assert.equal(calls[0][1].options.emailRedirectTo, "https://nest.example/account/index.html");
  assert.equal(controller.state().mode, "confirmation-required");
  assert.match(controller.state().notice, /verification link/i);
  assert.equal(profiles.calls.length, 0);
});

test("login reports unconfirmed email without opening an owner workspace", async () => {
  const { auth } = mockAuth({ signInWithPassword: async () => ({ data: { user: null }, error: { code: "email_not_confirmed", message: "Email not confirmed" } }) });
  const profiles = profileMock();
  const controller = createAccountController({ auth, profiles: profiles.repo });
  await controller.signIn("new@example.test", "password123");
  assert.equal(controller.state().mode, "confirmation-required");
  assert.match(controller.state().notice, /not verified yet/i);
  assert.equal(profiles.calls.length, 0);
});

test("verified login reads own profile and create/update are owner-bound", async () => {
  const { auth } = mockAuth();
  const profiles = profileMock();
  const controller = createAccountController({ auth, profiles: profiles.repo });
  await controller.signIn("owner@example.test", "password123");
  assert.equal(controller.state().mode, "signed-in");
  assert.deepEqual(profiles.calls[0], ["findOwned", "user-a"]);
  await controller.saveProfile(profileInput);
  assert.equal(profiles.calls[1][0], "createOwned");
  assert.equal(profiles.calls[1][1], "user-a");
  assert.equal(profiles.calls[1][2].business_name, "Kasi Cakes");
  assert.equal("owner_id" in profiles.calls[1][2], false);
  await controller.saveProfile({ ...profileInput, about: "Changed" });
  assert.equal(profiles.calls[2][0], "updateOwned");
  assert.equal(profiles.calls[2][1], "user-a");
  assert.equal(profiles.calls[2][2], "profile-a");
  assert.equal(profiles.calls[2][3].about, "Changed");
});

test("recovery link session gates password update; reset URL stays caller supplied", async () => {
  const { auth, calls } = mockAuth();
  const profiles = profileMock();
  const controller = createAccountController({ auth, profiles: profiles.repo });
  await controller.requestPasswordReset("owner@example.test", "https://nest.example/account/index.html");
  assert.equal(calls[0][0], "resetPasswordForEmail");
  assert.equal(calls[0][2].redirectTo, "https://nest.example/account/index.html");
  await controller.beginRecovery(null);
  assert.equal(controller.state().mode, "signed-out");
  assert.equal(profiles.calls.length, 0);
  await controller.beginRecovery({ user: confirmed });
  assert.equal(controller.state().mode, "recovery");
  await controller.updatePassword("new-password-123");
  assert.equal(calls.some(call => call[0] === "updateUser"), true);
  assert.equal(controller.state().mode, "signed-in");
  assert.deepEqual(profiles.calls[0], ["findOwned", "user-a"]);
});

test("logout clears private account state", async () => {
  const { auth } = mockAuth({ getSession: async () => ({ data: { session: { user: confirmed } }, error: null }) });
  const profiles = profileMock();
  const controller = createAccountController({ auth, profiles: profiles.repo });
  await controller.initialize();
  await controller.signOut();
  assert.equal(controller.state().mode, "signed-out");
  assert.equal(controller.state().user, null);
  assert.equal(controller.state().profile, null);
});

test("Supabase adapter uses owner-bound RPCs and never sends identity fields", async () => {
  const log = [];
  const client = {
    from(table) {
      log.push(["from", table]);
      return {
        select(value) { log.push(["select", value]); return this; },
        eq(key, value) { log.push(["eq", key, value]); return this; },
        maybeSingle: async () => ({ data: { ...blankProfile }, error: null })
      };
    },
    async rpc(name, parameters) { log.push(["rpc", name, parameters]); return { data: "profile-a", error: null }; }
  };
  const repo = createProfileRepository(client);
  await repo.findOwned("user-a");
  assert.deepEqual(log.slice(0, 3), [["from", "business_profiles"], ["select", PROFILE_SELECT], ["eq", "owner_id", "user-a"]]);
  log.length = 0;
  const input = { ...profilePayload(profileInput).payload, id: "spoof", owner_id: "attacker" };
  await repo.createOwned("user-a", input);
  assert.deepEqual(log[0], ["rpc", "create_business_profile", {
    p_business_name: "Kasi Cakes", p_whatsapp_number: "+27123456789", p_about: "Fresh bakes",
    p_publicly_visible: true, p_written_reviews_enabled: false
  }]);
  assert.equal(log[3][0], "eq");
  log.length = 0;
  await repo.updateOwned("user-a", "profile-a", input);
  assert.equal(log[0][1], "update_business_profile");
  assert.equal("owner_id" in log[0][2], false);
  assert.equal("id" in log[0][2], false);
  client.rpc = async () => ({ data: null, error: new Error("permission denied") });
  await assert.rejects(() => repo.createOwned("user-a", input), /permission denied/);
});

test("account UI uses safe text sinks and restrictive same-page CSP", async () => {
  const html = await readFile(new URL("index.html", `file://${here}`), "utf8");
  const app = await readFile(new URL("app.js", `file://${here}`), "utf8");
  assert.match(html, /Content-Security-Policy/);
  assert.match(html, /base-uri 'none'/);
  assert.match(html, /form-action 'self'/);
  assert.match(html, /@supabase\/supabase-js@2\.57\.0/);
  assert.match(app, /current\.origin\}\$\{current\.pathname\}/);
  assert.doesNotMatch(app, /innerHTML|outerHTML/);
});
