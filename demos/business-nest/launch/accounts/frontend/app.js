import { createAccountController } from "./account-controller.mjs";
import { createProfileRepository } from "./profile-repository.mjs";

const $ = id => document.getElementById(id);
const config = window.BUSINESS_NEST_CONFIG || {};
const configWarning = $("config-warning");
const authView = $("auth-view");
const accountView = $("account-view");
const globalStatus = $("global-status");

function validSetup(urlValue, anonKey) {
  if (typeof urlValue !== "string" || typeof anonKey !== "string" || !urlValue.trim() || !anonKey.trim()) return false;
  try {
    const project = new URL(urlValue);
    const local = ["localhost", "127.0.0.1"].includes(project.hostname);
    if (!(project.protocol === "https:" || (local && project.protocol === "http:"))) return false;
    const page = new URL(window.location.href);
    return ["https:", "http:"].includes(page.protocol) && page.origin !== "null";
  } catch { return false; }
}

function accountRedirect() {
  const current = new URL(window.location.href);
  if (!(["https:", "http:"].includes(current.protocol) && current.origin !== "null")) throw new Error("Secure account page required");
  // Never accept a redirect parameter from the URL: verification/reset returns only here.
  return `${current.origin}${current.pathname}`;
}

function setGlobal(text, isError = false) {
  globalStatus.textContent = text || "";
  globalStatus.classList.toggle("error", isError && Boolean(text));
  globalStatus.classList.toggle("oknote", !isError && Boolean(text));
  globalStatus.setAttribute("role", isError ? "alert" : "status");
}

function showConfiguredFailure(message) {
  configWarning.classList.remove("hidden");
  authView.classList.add("hidden");
  accountView.classList.add("hidden");
  $("config-title").textContent = "Account connection not available";
  configWarning.querySelector("p").textContent = message;
}

if (!validSetup(config.supabaseUrl, config.supabaseAnonKey)) {
  showConfiguredFailure("This account page is not connected to a live service. Add a Supabase project URL and public anon key to config.js only after staging setup. Never put a service-role key here.");
} else if (!window.supabase?.createClient) {
  showConfiguredFailure("The pinned Supabase browser SDK could not be loaded. Check the network or vendor the exact version noted in README.md, then reload. No account action was attempted.");
} else {
  configWarning.classList.add("hidden");
  let redirectTo;
  try { redirectTo = accountRedirect(); }
  catch { showConfiguredFailure("Open this account page from its secure HTTPS address. Account links are limited to this page; arbitrary redirects are not accepted."); }
  if (redirectTo) startAccountApp(config, redirectTo);
}

function startAccountApp(settings, redirectTo) {
  const client = window.supabase.createClient(settings.supabaseUrl, settings.supabaseAnonKey, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true, flowType: "pkce" }
  });
  const profiles = createProfileRepository(client);
  const controller = createAccountController({ auth: client.auth, profiles, onChange: render });
  const tabs = [
    ["tab-login", "login-panel"], ["tab-signup", "signup-panel"], ["tab-recovery", "recovery-panel"]
  ];
  let hydratedProfile = "";

  function activateTab(tabId) {
    for (const [buttonId, panelId] of tabs) {
      const active = buttonId === tabId;
      $(buttonId).classList.toggle("active", active);
      $(buttonId).setAttribute("aria-selected", String(active));
      $(panelId).classList.toggle("hidden", !active);
    }
    $("reset-panel").classList.add("hidden");
    $("auth-error").classList.add("hidden");
    $("auth-note").classList.add("hidden");
  }

  function setProfileForm(profile) {
    const identity = profile ? `${profile.id}:${JSON.stringify(profile)}` : "new";
    if (identity === hydratedProfile) return;
    hydratedProfile = identity;
    if (!profile) {
      $("profile-form").reset();
      $("reviews-enabled").checked = true;
      $("publicly-visible").checked = false;
    } else {
      $("business-name").value = profile.business_name || "";
      $("about").value = profile.about || "";
      $("whatsapp").value = profile.whatsapp_number || "";
      $("publicly-visible").checked = Boolean(profile.publicly_visible);
      $("reviews-enabled").checked = Boolean(profile.written_reviews_enabled);
    }
    $("publish-confirm").checked = false;
    $("save-profile").textContent = profile ? "Save changes" : "Create profile";
    $("about-count").textContent = `${$("about").value.length} / 1000`;
    updatePublishNotice();
  }

  function updatePublishNotice() {
    const enabled = $("publicly-visible").checked;
    $("publish-confirm-wrap").classList.toggle("hidden", !enabled);
    if (!enabled) $("publish-confirm").checked = false;
  }

  function render(state) {
    const showAccount = ["loading-profile", "signed-in"].includes(state.mode) && Boolean(state.user?.id);
    authView.classList.toggle("hidden", showAccount || ["checking", "recovery"].includes(state.mode));
    accountView.classList.toggle("hidden", !showAccount);
    if (state.mode === "recovery") {
      authView.classList.remove("hidden");
      for (const [, panelId] of tabs) $(panelId).classList.add("hidden");
      $("reset-panel").classList.remove("hidden");
    }
    if (state.mode === "checking") {
      setGlobal(state.notice || "Checking your account…");
      authView.classList.add("hidden"); accountView.classList.add("hidden");
    } else {
      setGlobal("");
    }
    if (showAccount) {
      $("private-email").textContent = state.user.email ? `Signed in as ${state.user.email} · private to this account` : "Verified account";
      $("profile-state").textContent = state.notice || (state.profile ? "Your profile is ready to edit." : "Create your profile below.");
      $("profile-state").classList.toggle("error", Boolean(state.error));
      $("profile-state").classList.toggle("warning", !state.error && !state.profile);
      $("profile-state").classList.toggle("oknote", !state.error && Boolean(state.profile));
      $("profile-state").setAttribute("role", state.error ? "alert" : "status");
      setProfileForm(state.profile);
      $("save-profile").disabled = state.busy;
      $("save-profile").textContent = state.busy ? "Saving…" : state.profile ? "Save changes" : "Create profile";
      $("logout-button").disabled = state.busy;
      if (state.error) $("profile-state").textContent = state.error;
    } else {
      $("auth-error").textContent = state.error || "";
      $("auth-error").classList.toggle("hidden", !state.error);
      $("auth-note").textContent = state.notice || "";
      $("auth-note").classList.toggle("hidden", !state.notice || state.mode === "checking");
      const formButtons = authView.querySelectorAll("button[type=submit]");
      formButtons.forEach(button => { button.disabled = state.busy; });
      if (["signed-out", "confirmation-required"].includes(state.mode) && !tabs.some(([id]) => $(id).classList.contains("active"))) activateTab("tab-login");
    }
    if (!showAccount && state.error) setGlobal(state.error, true);
  }

  for (const [buttonId] of tabs) $(buttonId).addEventListener("click", () => activateTab(buttonId));

  $("login-form").addEventListener("submit", async event => {
    event.preventDefault();
    if (!event.currentTarget.reportValidity()) return;
    await controller.signIn($("login-email").value, $("login-password").value);
  });
  $("signup-form").addEventListener("submit", async event => {
    event.preventDefault();
    if (!event.currentTarget.reportValidity()) return;
    await controller.signUp($("signup-email").value, $("signup-password").value, redirectTo);
  });
  $("recovery-form").addEventListener("submit", async event => {
    event.preventDefault();
    if (!event.currentTarget.reportValidity()) return;
    await controller.requestPasswordReset($("recovery-email").value, redirectTo);
  });
  $("reset-form").addEventListener("submit", async event => {
    event.preventDefault();
    if (!event.currentTarget.reportValidity()) return;
    if ($("reset-password").value !== $("reset-confirm").value) {
      $("auth-error").textContent = "The passwords do not match.";
      $("auth-error").classList.remove("hidden");
      return;
    }
    await controller.updatePassword($("reset-password").value);
  });
  $("profile-form").addEventListener("submit", async event => {
    event.preventDefault();
    if (!event.currentTarget.reportValidity()) return;
    if ($("publicly-visible").checked && !$("publish-confirm").checked) {
      $("profile-state").textContent = "Confirm that your business WhatsApp number may be visible before publishing.";
      $("profile-state").classList.add("warning");
      $("profile-state").setAttribute("role", "alert");
      $("publish-confirm").focus();
      return;
    }
    await controller.saveProfile({
      business_name: $("business-name").value,
      about: $("about").value,
      whatsapp_number: $("whatsapp").value,
      publicly_visible: $("publicly-visible").checked,
      written_reviews_enabled: $("reviews-enabled").checked
    });
  });
  $("logout-button").addEventListener("click", () => controller.signOut());
  $("about").addEventListener("input", () => { $("about-count").textContent = `${$("about").value.length} / 1000`; });
  $("publicly-visible").addEventListener("change", updatePublishNotice);

  client.auth.onAuthStateChange((event, session) => {
    // Supabase advises against awaiting another auth call inside this callback.
    queueMicrotask(() => controller.handleAuthEvent(event, session));
  });
  controller.initialize();
}
