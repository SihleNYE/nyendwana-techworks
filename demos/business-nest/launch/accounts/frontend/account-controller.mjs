export const PROFILE_FIELDS = Object.freeze([
  "business_name",
  "about",
  "whatsapp_number",
  "publicly_visible",
  "written_reviews_enabled"
]);

export function profilePayload(input) {
  const payload = {
    business_name: String(input.business_name ?? "").trim(),
    about: String(input.about ?? "").trim(),
    whatsapp_number: String(input.whatsapp_number ?? "").trim(),
    publicly_visible: Boolean(input.publicly_visible),
    written_reviews_enabled: Boolean(input.written_reviews_enabled)
  };
  const issues = [];
  if (!payload.business_name || payload.business_name.length > 100) issues.push("Enter a business name up to 100 characters.");
  if (payload.about.length > 1000) issues.push("The description must be 1,000 characters or fewer.");
  if (!payload.whatsapp_number || payload.whatsapp_number.length > 32) issues.push("Enter a business WhatsApp number up to 32 characters.");
  return { payload, issues };
}

function errorText(error) {
  return String(error?.message || error?.code || "").toLowerCase();
}

function isUnconfirmed(error) {
  const text = `${error?.code || ""} ${error?.message || ""}`.toLowerCase();
  return text.includes("email_not_confirmed") || text.includes("email not confirmed");
}

function safeAccountError(error, fallback) {
  if (isUnconfirmed(error)) return "Your email address is not verified yet. Open the verification link we emailed you, then log in.";
  const code = error?.code;
  if (code === "23505") return "This account already has a business profile. Refresh the page to load it.";
  if (code === "42501" || code === "PGRST301") return "This account is not allowed to change that profile. Please log in again or contact support.";
  if (errorText(error).includes("network") || errorText(error).includes("fetch")) return "Could not reach the account service. Check your connection and try again.";
  return fallback;
}

export function createAccountController({ auth, profiles, onChange = () => {} }) {
  const state = {
    mode: "checking",
    user: null,
    profile: null,
    error: "",
    notice: "Checking your account…",
    busy: false
  };
  const emit = () => onChange({ ...state });
  const setMessage = (error = "", notice = "") => { state.error = error; state.notice = notice; };
  const confirmedUser = user => Boolean(user?.id && user?.email_confirmed_at);

  async function loadProfile() {
    if (!state.user?.id) return;
    state.profile = null;
    state.mode = "loading-profile";
    setMessage("", "Loading your private business profile…");
    emit();
    try {
      const profile = await profiles.findOwned(state.user.id);
      state.profile = profile || null;
      state.mode = "signed-in";
      setMessage("", profile ? "Your profile is ready to edit." : "No business profile yet. Create one below.");
    } catch (error) {
      state.mode = "signed-in";
      setMessage(safeAccountError(error, "We could not load your profile. Try again in a moment."), "");
    }
    emit();
  }

  async function establishUser(user) {
    if (!confirmedUser(user)) {
      try { await auth.signOut(); } catch { /* fail closed in this page regardless */ }
      state.user = null;
      state.profile = null;
      state.mode = "confirmation-required";
      setMessage("", "Verify your email before managing a business profile. Use the link sent to your inbox, then log in.");
      emit();
      return false;
    }
    state.user = { id: user.id, email: user.email, email_confirmed_at: user.email_confirmed_at };
    await loadProfile();
    return true;
  }

  async function initialize() {
    state.mode = "checking";
    setMessage("", "Checking your account…");
    emit();
    try {
      const { data, error } = await auth.getSession();
      if (error) throw error;
      if (data?.session?.user) await establishUser(data.session.user);
      else {
        state.user = null;
        state.profile = null;
        state.mode = "signed-out";
        setMessage("", "Log in or create an account to manage a real business profile.");
        emit();
      }
    } catch {
      state.mode = "signed-out";
      state.user = null;
      state.profile = null;
      setMessage("The account service could not be reached. Please try again.", "");
      emit();
    }
  }

  async function signUp(email, password, emailRedirectTo) {
    state.busy = true; setMessage("", "Creating your account…"); emit();
    try {
      const { data, error } = await auth.signUp({ email: email.trim(), password, options: { emailRedirectTo } });
      if (error) throw error;
      state.user = null; state.profile = null;
      if (data?.session?.user && confirmedUser(data.session.user)) {
        state.busy = false;
        await establishUser(data.session.user);
        return;
      }
      if (data?.session?.user) {
        try { await auth.signOut(); } catch { /* do not grant an unverified session */ }
      }
      state.mode = "confirmation-required";
      setMessage("", "If that address can receive account mail, a verification link is on its way. Verify it before logging in.");
    } catch (error) {
      state.mode = "signed-out";
      setMessage(safeAccountError(error, "We could not create the account. Check the details and try again."), "");
    }
    state.busy = false; emit();
  }

  async function signIn(email, password) {
    state.busy = true; setMessage("", "Logging in…"); emit();
    try {
      const { data, error } = await auth.signInWithPassword({ email: email.trim(), password });
      if (error) throw error;
      if (!data?.user) throw new Error("No account returned");
      state.busy = false;
      await establishUser(data.user);
      return;
    } catch (error) {
      state.user = null; state.profile = null;
      if (isUnconfirmed(error)) {
        state.mode = "confirmation-required";
        setMessage("", "Your email address is not verified yet. Open the verification link we emailed you, then log in.");
      } else {
        state.mode = "signed-out";
        setMessage(safeAccountError(error, "Login failed. Check your email and password, or reset your password."), "");
      }
    }
    state.busy = false; emit();
  }

  async function requestPasswordReset(email, redirectTo) {
    state.busy = true; setMessage("", "Requesting a reset link…"); emit();
    try {
      const { error } = await auth.resetPasswordForEmail(email.trim(), { redirectTo });
      if (error) throw error;
      state.mode = "signed-out";
      setMessage("", "If that address matches an account, a password reset link is on its way.");
    } catch {
      setMessage("The reset request could not be sent. Check your connection and try again.", "");
    }
    state.busy = false; emit();
  }

  async function beginRecovery(session) {
    if (!session?.user?.id) {
      state.mode = "signed-out"; state.user = null;
      setMessage("That reset link is missing a valid recovery session. Request a fresh link and try again.", "");
      emit(); return;
    }
    state.user = { id: session.user.id, email: session.user.email, email_confirmed_at: session.user.email_confirmed_at };
    state.profile = null; state.mode = "recovery";
    setMessage("", "Choose a new password to finish account recovery.");
    emit();
  }

  async function updatePassword(password) {
    state.busy = true; setMessage("", "Saving your new password…"); emit();
    try {
      const { data, error } = await auth.updateUser({ password });
      if (error) throw error;
      if (!data?.user || !confirmedUser(data.user)) throw new Error("Recovery session is not verified");
      state.user = { id: data.user.id, email: data.user.email, email_confirmed_at: data.user.email_confirmed_at };
      await loadProfile();
      setMessage("", "Password updated. You are now logged in.");
    } catch {
      state.mode = "recovery";
      setMessage("Password update failed. The reset link may have expired; request a new one and try again.", "");
    }
    state.busy = false; emit();
  }

  async function saveProfile(input) {
    if (!state.user?.id || state.mode !== "signed-in") {
      setMessage("Log in with a verified account before saving a profile.", ""); emit(); return;
    }
    const { payload, issues } = profilePayload(input);
    if (issues.length) { setMessage(issues.join(" "), ""); emit(); return; }
    state.busy = true; setMessage("", "Saving your profile securely…"); emit();
    try {
      state.profile = state.profile
        ? await profiles.updateOwned(state.user.id, state.profile.id, payload)
        : await profiles.createOwned(state.user.id, payload);
      setMessage("", "Profile saved. Your sign-in email remains private.");
    } catch (error) {
      setMessage(safeAccountError(error, "We could not save the profile. Check the connection and try again."), "");
    }
    state.busy = false; emit();
  }

  async function signOut() {
    state.busy = true; setMessage("", "Logging out…"); emit();
    try {
      const { error } = await auth.signOut();
      if (error) throw error;
      state.user = null; state.profile = null; state.mode = "signed-out";
      setMessage("", "You are logged out.");
    } catch {
      state.mode = "signed-in";
      setMessage("Could not log out. Check your connection and try again.", "");
    }
    state.busy = false; emit();
  }

  async function handleAuthEvent(event, session) {
    if (event === "PASSWORD_RECOVERY") return beginRecovery(session);
    if (event === "SIGNED_OUT") {
      state.user = null; state.profile = null; state.mode = "signed-out";
      setMessage("", "You are logged out."); emit(); return;
    }
    if (event === "SIGNED_IN" && session?.user && state.mode !== "checking") {
      if (!confirmedUser(session.user)) return establishUser(session.user);
      if (state.user?.id !== session.user.id) return establishUser(session.user);
    }
  }

  return {
    state: () => ({ ...state }), initialize, signUp, signIn, requestPasswordReset,
    beginRecovery, updatePassword, saveProfile, signOut, handleAuthEvent
  };
}
