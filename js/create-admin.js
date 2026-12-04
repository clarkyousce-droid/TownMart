/*
 * create-admin.html — a single-purpose page that creates Admin accounts in
 * Firebase (Authentication user + `accounts/{uid}` profile in Firestore).
 *
 * It deliberately does NOT load app.js: no local session, no inventory state,
 * no other account management. Everything it needs comes from firebase.js,
 * owner-config.js and mock-data.js (business names only).
 *
 * Security note: the owner access code is checked in this file, which the
 * browser downloads. That only keeps the page out of casual reach. The real
 * boundary has to be Firestore/Authentication rules on the server side.
 */
(function () {
  "use strict";

  const stateKey = "inventoryPrototypeData";
  const unlockKey = "inventoryAdminProvisionUnlocked";
  const unlockMinutes = Number(
    (window.INVENTORY_OWNER_CONFIG || {}).unlockMinutes
  );
  const gateMinutes = unlockMinutes > 0 ? unlockMinutes : 30;

  const config = window.INVENTORY_OWNER_CONFIG || {};

  const gate = document.getElementById("adminGate");
  const consoleSection = document.getElementById("adminConsole");
  const unlockForm = document.getElementById("adminUnlockForm");
  const codeInput = document.getElementById("adminAccessCode");
  const gateError = document.getElementById("adminGateError");
  const unlockButton = document.getElementById("adminUnlockButton");

  const createForm = document.getElementById("adminCreateForm");
  const nameInput = document.getElementById("adminNameInput");
  const usernameInput = document.getElementById("adminUsernameInput");
  const emailInput = document.getElementById("adminEmailInput");
  const passwordInput = document.getElementById("adminPasswordInput");
  const confirmInput = document.getElementById("adminConfirmPasswordInput");
  const showPassword = document.getElementById("adminShowPassword");
  const generateButton = document.getElementById("adminGeneratePassword");
  const businessOptions = document.getElementById("adminBusinessOptions");
  const formError = document.getElementById("adminFormError");
  const saveButton = document.getElementById("adminSaveButton");

  const successMessage = document.getElementById("adminSuccessMessage");
  const statusPill = document.getElementById("firebaseStatus");
  const listRoot = document.getElementById("adminList");
  const listEmpty = document.getElementById("adminListEmpty");
  const listError = document.getElementById("adminListError");
  const refreshListButton = document.getElementById("adminRefreshListButton");

  let failedAttempts = 0;
  let lockedUntil = 0;
  let firebaseReady = false;
  let businessesLoaded = false;
  let provisionableBusinesses = [];

  /* ------------------------------------------------------------------ *
   * Small helpers
   * ------------------------------------------------------------------ */

  function setMessage(element, message) {
    element.textContent = message || "";
    element.hidden = !message;
  }

  function setStatus(text, tone) {
    statusPill.textContent = text;
    statusPill.className = "account-role" + (tone ? " is-" + tone : "");
  }

  function readLocalState() {
    try {
      const raw = localStorage.getItem(stateKey);
      return raw ? JSON.parse(raw) : null;
    } catch (error) {
      return null;
    }
  }

  function localUsers() {
    const state = readLocalState();
    return state && Array.isArray(state.users) ? state.users : [];
  }

  function renderBusinessChoices(choices) {
    businessOptions.replaceChildren();
    if (!choices.length) {
      const empty = document.createElement("p");
      empty.className = "form-note";
      empty.textContent = "No businesses are available. Create a business before assigning an admin account.";
      businessOptions.appendChild(empty);
      return;
    }
    choices.forEach(function (business) {
      const label = document.createElement("label");
      label.className = "business-check-option";
      const checkbox = document.createElement("input");
      checkbox.type = "checkbox";
      checkbox.name = "adminAssignedBusiness";
      checkbox.value = business.id;
      checkbox.checked = true;
      const text = document.createElement("span");
      text.textContent = business.name || business.id;
      label.append(checkbox, text);
      businessOptions.appendChild(label);
    });
  }

  async function loadBusinessChoices() {
    if (!firebaseReady || businessesLoaded) return;
    try {
      if (typeof window.listBusinessesFromFirestore !== "function") {
        throw new Error("Business records are unavailable from Firestore.");
      }
      provisionableBusinesses = await window.listBusinessesFromFirestore();
      businessesLoaded = true;
      renderBusinessChoices(provisionableBusinesses);
      saveButton.disabled = provisionableBusinesses.length === 0;
      if (!provisionableBusinesses.length) {
        setMessage(formError, "Create a business before assigning an admin account.");
      }
    } catch (error) {
      renderBusinessChoices([]);
      saveButton.disabled = true;
      setMessage(formError, error.message || "Could not load businesses from Firestore.");
    }
  }

  function selectedBusinessIds() {
    return Array.from(
      businessOptions.querySelectorAll("input[name='adminAssignedBusiness']:checked")
    ).map(function (input) {
      return input.value;
    });
  }

  /* Firebase error -> sentence a non-developer can act on. Mirrors the map
     in app.js so both pages explain the same failures the same way. */
  function describeAuthError(error) {
    const code = (error && error.code) || "";
    switch (code) {
      case "auth/email-already-in-use":
        return "That email address is already registered with Firebase.";
      case "auth/invalid-email":
        return "Enter a valid email address.";
      case "auth/weak-password":
        return "Password must be at least 8 characters.";
      case "auth/operation-not-allowed":
        return "Enable the Email/Password provider in the Firebase console (Authentication -> Sign-in method).";
      case "auth/network-request-failed":
        return "Could not reach Firebase. Check your connection and try again.";
      case "auth/unauthorized-domain":
        return "This domain is not authorized in the Firebase console (Authentication -> Settings -> Authorized domains).";
      case "permission-denied":
        return "Firestore rejected the write. Check the security rules for the 'accounts' collection.";
      default:
        // Errors raised by this page (validation, duplicate checks) carry no
        // Firebase code and are shown as written.
        if (!code)
          return (error && error.message) || "Something went wrong. Try again.";
        console.warn("Firebase account error:", error);
        return (
          "Firebase could not create the account: " +
          ((error && error.message) || "unknown error")
        );
    }
  }

  /* ------------------------------------------------------------------ *
   * Access gate
   * ------------------------------------------------------------------ */

  function unlockedRecently() {
    try {
      const value = Number(sessionStorage.getItem(unlockKey) || 0);
      return value > 0 && Date.now() - value < gateMinutes * 60 * 1000;
    } catch (error) {
      return false;
    }
  }

  function markUnlocked() {
    try {
      sessionStorage.setItem(unlockKey, String(Date.now()));
    } catch (error) {
      /* sessionStorage blocked: the console still opens for this load */
    }
  }

  function lockConsole() {
    try {
      sessionStorage.removeItem(unlockKey);
    } catch (error) {
      /* already gone */
    }
    setMessage(successMessage, "");
    setMessage(formError, "");
    setMessage(gateError, "");
    gate.hidden = false;
    consoleSection.hidden = true;
    codeInput.value = "";
    codeInput.focus();
  }

  function setUnlocked(unlocked) {
    gate.hidden = unlocked;
    consoleSection.hidden = !unlocked;
    if (unlocked) {
      loadBusinessChoices();
      loadAdminList();
    }
  }

  if (!config.accessCode) {
    unlockButton.disabled = true;
    codeInput.disabled = true;
    setMessage(
      gateError,
      "This page is not configured. Add an accessCode to owner-config.js."
    );
  }

  unlockForm.addEventListener("submit", function (event) {
    event.preventDefault();
    if (!config.accessCode) return;
    if (Date.now() < lockedUntil) {
      const seconds = Math.ceil((lockedUntil - Date.now()) / 1000);
      setMessage(
        gateError,
        "Too many attempts. Try again in " + seconds + " second(s)."
      );
      return;
    }
    if (codeInput.value.trim() === String(config.accessCode)) {
      failedAttempts = 0;
      setMessage(gateError, "");
      markUnlocked();
      codeInput.value = "";
      setUnlocked(true);
      return;
    }
    failedAttempts++;
    codeInput.value = "";
    if (failedAttempts >= 5) {
      failedAttempts = 0;
      lockedUntil = Date.now() + 60000;
      setMessage(gateError, "Too many attempts. Locked for 60 seconds.");
    } else {
      setMessage(gateError, "Incorrect owner access code.");
    }
    codeInput.focus();
  });

  document
    .getElementById("adminLockButton")
    .addEventListener("click", lockConsole);

  /* ------------------------------------------------------------------ *
   * Firebase readiness
   *
   * firebase.js is a module, so its helpers land on window a tick after
   * this deferred script runs. Poll instead of racing it.
   * ------------------------------------------------------------------ */

  function waitForFirebase(attempt) {
    if (typeof window.createAuthAccount === "function") {
      firebaseReady = true;
      setStatus("Firebase ready", "ok");
      loadBusinessChoices();
      loadAdminList();
      return;
    }
    if (attempt >= 60) {
      setStatus("Firebase unavailable", "bad");
      setMessage(
        formError,
        "The Firebase SDK did not load. Check your connection and reload the page."
      );
      return;
    }
    setStatus("Connecting to Firebase…");
    window.setTimeout(function () {
      waitForFirebase(attempt + 1);
    }, 250);
  }

  /* ------------------------------------------------------------------ *
   * Existing administrators (read-only)
   * ------------------------------------------------------------------ */

  function renderAdminList(accounts) {
    listRoot.replaceChildren();
    setMessage(listError, "");
    listEmpty.hidden = accounts.length > 0;
    accounts.forEach(function (account) {
      const row = document.createElement("article");
      row.className = "owner-admin-row";

      const identity = document.createElement("div");
      identity.className = "owner-admin-identity";
      const name = document.createElement("strong");
      name.textContent = account.name || "(no name)";
      const username = document.createElement("small");
      username.textContent = account.username ? "@" + account.username : "";
      const email = document.createElement("small");
      email.textContent = account.email || "";
      identity.append(name, username, email);

      const state = document.createElement("span");
      state.className =
        "account-role" + (account.active === false ? " is-disabled" : "");
      state.textContent = account.active === false ? "Disabled" : "Admin";

      row.append(identity, state);
      listRoot.appendChild(row);
    });
  }

  async function loadAdminList() {
    if (!firebaseReady || typeof window.listAdminAccounts !== "function") return;
    listRoot.replaceChildren();
    setMessage(listError, "");
    listEmpty.hidden = true;
    try {
      const accounts = await window.listAdminAccounts();
      renderAdminList(accounts);
    } catch (error) {
      console.warn("Could not list admin accounts:", error);
      listRoot.replaceChildren();
      listEmpty.hidden = true;
      setMessage(
        listError,
        "Could not read the accounts collection. Check the Firestore security rules."
      );
    }
  }

  refreshListButton.addEventListener("click", loadAdminList);

  /* ------------------------------------------------------------------ *
   * Password tools
   * ------------------------------------------------------------------ */

  showPassword.addEventListener("change", function () {
    const type = this.checked ? "text" : "password";
    passwordInput.type = type;
    confirmInput.type = type;
  });

  generateButton.addEventListener("click", function () {
    const value = "Admin-" + Math.random().toString(36).slice(2, 10) + "!";
    passwordInput.value = value;
    confirmInput.value = value;
    passwordInput.type = "text";
    confirmInput.type = "text";
    showPassword.checked = true;
  });

  /* ------------------------------------------------------------------ *
   * Create the admin account
   * ------------------------------------------------------------------ */

  async function assertNotTaken(field, value, lookup, takenMessage) {
    const localMatch = localUsers().some(function (entry) {
      return String(entry[field] || "").toLowerCase() === value.toLowerCase();
    });
    if (localMatch) throw new Error(takenMessage);
    if (typeof lookup !== "function") return;
    try {
      const profile = await lookup(value);
      if (profile) throw new Error(takenMessage);
    } catch (error) {
      if (error && error.message === takenMessage) throw error;
      // A rules/read failure must not block account creation: the duplicate
      // check simply could not run. Firebase still rejects a reused email.
      console.warn("Duplicate check skipped for " + field + ":", error);
    }
  }

  createForm.addEventListener("submit", async function (event) {
    event.preventDefault();
    if (saveButton.disabled) return;

    setMessage(formError, "");
    setMessage(successMessage, "");

    const name = nameInput.value.trim();
    const username = usernameInput.value.trim();
    const email = emailInput.value.trim();
    const password = passwordInput.value;
    const businessIds = Array.from(new Set(selectedBusinessIds()));

    if (!firebaseReady || typeof window.createAuthAccount !== "function") {
      setMessage(
        formError,
        "Firebase is not ready yet. Check the console and try again."
      );
      return;
    }
    if (!/^[^\s]{3,20}$/.test(username)) {
      setMessage(formError, "Username must be 3 to 20 characters with no spaces.");
      return;
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      setMessage(formError, "Enter a valid email address.");
      return;
    }
    if (password.length < 8) {
      setMessage(formError, "Password must be at least 8 characters.");
      return;
    }
    if (password !== confirmInput.value) {
      setMessage(formError, "Passwords do not match.");
      return;
    }
    if (!name) {
      setMessage(formError, "Enter the admin's name.");
      return;
    }
    if (!businessIds.length) {
      setMessage(formError, "Assign this admin to at least one business.");
      return;
    }

    saveButton.disabled = true;
    const originalLabel = saveButton.textContent;
    saveButton.textContent = "CREATING…";

    try {
      await assertNotTaken(
        "email",
        email,
        typeof window.findAuthAccountProfile === "function"
          ? window.findAuthAccountProfile
          : null,
        "That email address is already in use."
      );
      await assertNotTaken(
        "username",
        username,
        typeof window.findAuthAccountProfileByUsername === "function"
          ? window.findAuthAccountProfileByUsername
          : null,
        "That username is already in use."
      );

      // 1. Firebase Auth user (secondary app instance, so this page never
      //    holds a session of its own that could get signed out).
      let created;
      try {
        created = await window.createAuthAccount(email, password);
      } catch (error) {
        if (
          error &&
          error.code === "auth/email-already-in-use" &&
          typeof window.signInAuthAccount === "function"
        ) {
          try {
            created = await window.signInAuthAccount(email, password);
          } catch (signInError) {
            throw new Error(
              "That email is already registered with a different password. " +
                "Use a different email, or delete the existing user in " +
                "Firebase Console → Authentication → Users."
            );
          }
        } else {
          throw error;
        }
      }

      // 2. Profile document, so a login on another device can match the
      //    Firebase user to a Town Mart account.
      try {
        await window.saveAuthAccountProfile({
          uid: created.uid,
          username: username,
          name: name,
          email: email,
          role: "Admin",
          businessIds: businessIds,
          active: true,
        });
      } catch (error) {
        console.warn(
          "Firebase Auth user created, but the profile could not be saved to Firestore:",
          error
        );
        setMessage(
          formError,
          "The Auth user was created, but the Firestore profile failed: " +
            describeAuthError(error) +
            " Fix the rules and press Create again — the email is now taken, so use a new one or repair the document manually."
        );
        loadAdminList();
        return;
      }

      createForm.reset();
      renderBusinessChoices(provisionableBusinesses);
      setMessage(
        successMessage,
        "Admin account created for " +
          email +
          ". They can now sign in on the Admin login with that email and password."
      );
      loadAdminList();
    } catch (error) {
      setMessage(formError, describeAuthError(error));
    } finally {
      saveButton.disabled = !firebaseReady;
      saveButton.textContent = originalLabel;
    }
  });

  /* ------------------------------------------------------------------ *
   * Boot
   * ------------------------------------------------------------------ */

  setUnlocked(unlockedRecently());
  setStatus("Connecting to Firebase…");
  saveButton.disabled = true;
  waitForFirebase(0);
})();
