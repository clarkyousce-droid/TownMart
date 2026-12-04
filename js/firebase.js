/* Firebase Web SDK setup for the Town Mart web app.
   Values copied from the Firebase console (Project overview -> your web app -> SDK snippet). */
const firebaseConfig = {
  apiKey: "AIzaSyCH_td1QO-snh3FJScoxdfEKoEK6d4iAGg",
  authDomain: "townmart-ade34.firebaseapp.com",
  projectId: "townmart-ade34",
  storageBucket: "townmart-ade34.firebasestorage.app",
  messagingSenderId: "447968709550",
  appId: "1:447968709550:web:9720fbf77fd852d537163f",
  measurementId: "G-7CN7PN6DMF",
};

import { initializeApp } from "https://cdn.jsdelivr.net/npm/firebase@13.4.0/app/+esm";
import {
  getFirestore,
  collection,
  addDoc,
  getDocs,
  getDoc,
  setDoc,
  doc,
  deleteDoc,
  query,
  where,
  onSnapshot,
  runTransaction,
  writeBatch,
  serverTimestamp,
} from "https://cdn.jsdelivr.net/npm/firebase@13.4.0/firestore/+esm";
import {
  getAuth,
  signInWithEmailAndPassword,
  createUserWithEmailAndPassword,
  onAuthStateChanged,
  sendPasswordResetEmail,
  signOut,
} from "https://cdn.jsdelivr.net/npm/firebase@13.4.0/auth/+esm";
import { getAnalytics } from "https://cdn.jsdelivr.net/npm/firebase@13.4.0/analytics/+esm";

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
let db = null;
try {
  db = getFirestore(app);
} catch (err) {
  // Firestore is not provisioned for this project yet. Auth still works,
  // but account profiles can't be synced across devices until the
  // Firestore database is created in the Firebase console.
  console.warn("Firebase Firestore unavailable:", err);
}
let analytics = null;
try {
  analytics = getAnalytics(app);
} catch (err) {
  // Analytics is optional (blocked by ad-blockers or unsupported contexts).
  // Never let it prevent db/auth from being exposed to the app.
  console.warn("Firebase Analytics unavailable:", err);
}

window.db = db;
window.auth = auth;
window.analytics = analytics;

// Demo/local logins do not authenticate with Firebase. Keep those sessions
// local instead of making every inventory action fail against Firestore rules.
function hasSharedFirebaseSession() {
  return Boolean(auth.currentUser);
}

window.signInWithEmailAndPassword = signInWithEmailAndPassword;
window.createUserWithEmailAndPassword = createUserWithEmailAndPassword;
window.onAuthStateChanged = onAuthStateChanged;

/* -------------------------------------------------------------------------
 * Account provisioning
 *
 * Accounts are created on a *secondary* Firebase app instance. The primary
 * `auth` instance belongs to whoever is signed in, so using it here would
 * sign the owner/admin out the moment they created somebody else's account.
 * The secondary instance is never used for signing in, only for creating.
 *
 * The profile (username, role, businesses) is stored in Firestore because
 * localStorage only exists on the device that created the account. Login on
 * another device reads it back so the account can be matched to a session.
 * ------------------------------------------------------------------------- */
const ACCOUNTS_COLLECTION = "accounts";
let opsApp = null;

function getOpsAuth() {
  if (!opsApp) opsApp = initializeApp(firebaseConfig, "account-ops");
  return getAuth(opsApp);
}

async function createAuthAccount(email, password) {
  const credential = await createUserWithEmailAndPassword(
    getOpsAuth(),
    email,
    password
  );
  // Leave the secondary instance signed out; the primary session is untouched.
  try {
    await signOut(getOpsAuth());
  } catch (err) {
    console.warn("Could not release the account-creation session:", err);
  }
  return { uid: credential.user.uid, email: credential.user.email };
}

/* Signs in on the secondary app instance to recover the UID of an Auth user
   that already exists (e.g. created before Firestore was provisioned). */
async function signInAuthAccount(email, password) {
  const credential = await signInWithEmailAndPassword(
    getOpsAuth(),
    email,
    password
  );
  try {
    await signOut(getOpsAuth());
  } catch (err) {
    console.warn("Could not release the account-creation session:", err);
  }
  return { uid: credential.user.uid, email: credential.user.email };
}

async function saveAuthAccountProfile(profile) {
  if (!db) {
    throw new Error("Firestore is not available. Create the Firestore database in the Firebase console first.");
  }
  await setDoc(doc(db, ACCOUNTS_COLLECTION, profile.uid), {
    uid: profile.uid,
    username: profile.username || "",
    name: profile.name || "",
    email: (profile.email || "").toLowerCase(),
    role: profile.role || "Staff",
    businessIds: profile.businessIds || [],
    ownerUids: profile.ownerUids || [],
    active: profile.active !== false,
    updatedAt: serverTimestamp(),
    createdAt: serverTimestamp(),
  });
}

async function updateAuthAccountProfile(uid, updates) {
  if (!db) throw new Error("Firestore is not available. Create the Firestore database in the Firebase console first.");
  await setDoc(doc(db, ACCOUNTS_COLLECTION, uid), {
    ...updates,
    uid,
    updatedAt: serverTimestamp(),
  }, { merge: true });
  return true;
}

async function recordAuthAccountActivity(uid) {
  if (!auth.currentUser || auth.currentUser.uid !== String(uid || "")) return false;
  await updateAuthAccountProfile(uid, { lastActiveAt: serverTimestamp() });
  return true;
}

async function sendAccountPasswordReset(email) {
  if (!auth.currentUser) throw new Error("Sign in with a Team Admin account first.");
  await sendPasswordResetEmail(auth, String(email || "").trim());
  return true;
}

async function signOutCurrentAccount() {
  if (auth.currentUser) await signOut(auth);
  return true;
}

async function findAuthAccountProfileByQuery(accountQuery) {
  if (!db) return null;
  const snapshot = await getDocs(accountQuery);
  if (snapshot.empty) return null;
  const data = snapshot.docs[0].data();
  return {
    uid: data.uid,
    username: data.username || "",
    name: data.name || "",
    email: data.email || "",
    photo: data.photo || "",
    role: data.role || "Staff",
    businessIds: Array.isArray(data.businessIds) ? data.businessIds : [],
    active: data.active !== false,
    lastActiveAt: data.lastActiveAt || null,
    createdAt: data.createdAt || null,
  };
}

async function findAuthAccountProfile(email) {
  if (!db) return null;
  return findAuthAccountProfileByQuery(
    query(
      collection(db, ACCOUNTS_COLLECTION),
      where("email", "==", String(email || "").toLowerCase())
    )
  );
}

async function getAuthAccountProfile(uid) {
  if (!db) return null;
  const snapshot = await getDoc(doc(db, ACCOUNTS_COLLECTION, String(uid || "")));
  if (!snapshot.exists()) return null;
  const data = snapshot.data() || {};
  return {
    uid: data.uid || snapshot.id,
    username: data.username || "",
    name: data.name || "",
    email: data.email || "",
    photo: data.photo || "",
    role: data.role || "Staff",
    businessIds: Array.isArray(data.businessIds) ? data.businessIds : [],
    active: data.active !== false,
    lastActiveAt: data.lastActiveAt || null,
    createdAt: data.createdAt || null,
  };
}

/* Usernames are stored with their original casing, so a duplicate check has
   to ask for the value as typed and for its lowercased form. */
async function findAuthAccountProfileByUsername(username) {
  if (!db) return null;
  const value = String(username || "").trim();
  const candidates = [value, value.toLowerCase()].filter(function (entry, index, all) {
    return entry && all.indexOf(entry) === index;
  });
  for (const candidate of candidates) {
    const profile = await findAuthAccountProfileByQuery(
      query(
        collection(db, ACCOUNTS_COLLECTION),
        where("username", "==", candidate)
      )
    );
    if (profile) return profile;
  }
  return null;
}

/* Read-only list of the Admin profiles stored in Firestore. Used by the
   admin-creation page to show what already exists. */
async function listAdminAccounts() {
  if (!db) return [];
  const snapshot = await getDocs(
    query(collection(db, ACCOUNTS_COLLECTION), where("role", "==", "Admin"))
  );
  const list = [];
  snapshot.forEach((doc) => {
    const data = doc.data() || {};
    list.push({
      uid: data.uid || doc.id,
      username: data.username || "",
      name: data.name || "",
      email: data.email || "",
      active: data.active !== false,
      lastActiveAt: data.lastActiveAt || null,
      createdAt: data.createdAt || null,
    });
  });
  return list.sort(function (a, b) {
    return String(a.name).localeCompare(String(b.name));
  });
}

async function listManagedAccounts() {
  if (!db) return [];
  if (!hasSharedFirebaseSession()) throw new Error("Sign in with a Firebase Team Admin account to load shared accounts.");
  const snapshot = await getDocs(collection(db, ACCOUNTS_COLLECTION));
  return snapshot.docs.map((entry) => {
    const data = entry.data() || {};
    return {
      uid: data.uid || entry.id,
      username: data.username || "",
      name: data.name || "",
      email: data.email || "",
      role: data.role || "Staff",
      businessIds: Array.isArray(data.businessIds) ? data.businessIds : [],
      active: data.active !== false,
      lastActiveAt: data.lastActiveAt || null,
      createdAt: data.createdAt || null,
    };
  }).sort((a, b) => String(a.name || a.username).localeCompare(String(b.name || b.username)));
}

async function listBusinessStaffAccounts(businessIds) {
  if (!db || !hasSharedFirebaseSession()) throw new Error("Sign in with your Town Mart account to load staff accounts.");
  const profile = await getAuthAccountProfile(auth.currentUser.uid);
  if (!profile || !["Admin", "Owner"].includes(profile.role)) throw new Error("An Admin or Business Owner account is required.");
  const allowedIds = profile.role === "Admin"
    ? Array.from(new Set((businessIds || []).filter(Boolean)))
    : Array.from(new Set((businessIds || []).filter((id) => (profile.businessIds || []).includes(id))));
  if (profile.role === "Owner" && allowedIds.length !== new Set((businessIds || []).filter(Boolean)).size) {
    throw new Error("You can only load staff assigned to your own businesses.");
  }
  if (profile.role === "Admin") return listManagedAccounts();
  const snapshots = (await Promise.all([getDocs(
    query(collection(db, ACCOUNTS_COLLECTION), where("ownerUids", "array-contains", auth.currentUser.uid))
  ), ...allowedIds.map((businessId) => getDocs(
    query(collection(db, ACCOUNTS_COLLECTION), where("businessIds", "array-contains", businessId))
  ).catch(() => null))])).filter(Boolean);
  const unique = new Map();
  snapshots.forEach((snapshot) => snapshot.docs.forEach((entry) => {
    const data = entry.data() || {};
    if (!["Staff", "Manager"].includes(data.role)) return;
    const uid = data.uid || entry.id;
    const accountBusinessIds = Array.isArray(data.businessIds) ? data.businessIds : [];
    const scopedBusinessIds = accountBusinessIds.filter((id) => (profile.businessIds || []).includes(id));
    if (!scopedBusinessIds.length || scopedBusinessIds.length !== accountBusinessIds.length) return;
    unique.set(uid, {
      uid,
      username: data.username || "",
      name: data.name || "",
      email: data.email || "",
      photo: data.photo || "",
      role: data.role,
      businessIds: scopedBusinessIds,
      active: data.active !== false,
      lastActiveAt: data.lastActiveAt || null,
      createdAt: data.createdAt || null,
    });
  }));
  return Array.from(unique.values()).sort((a, b) => String(a.name || a.username).localeCompare(String(b.name || b.username)));
}

async function saveBusinessToFirestore(business) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const businessRef = doc(db, "businesses", business.id);
  await setDoc(businessRef, {
    id: business.id,
    name: business.name,
    accent: business.accent || "",
    ...(business.ownerUid !== undefined ? { ownerUid: business.ownerUid } : {}),
    createdAt: business.createdAt || new Date().toISOString(),
    updatedAt: serverTimestamp(),
  }, { merge: true });
  return { id: business.id };
}

async function loadBusinessesFromFirestore(businessIds) {
  if (!db) return [];
  const ids = Array.from(new Set((businessIds || []).filter(Boolean)));
  const snapshots = await Promise.all(ids.map((id) => getDoc(doc(db, "businesses", id))));
  return snapshots.filter((snapshot) => snapshot.exists()).map((snapshot) => ({
    id: snapshot.id,
    ...snapshot.data(),
  }));
}

async function listBusinessesFromFirestore() {
  if (!db) throw new Error('Firestore is not available.');
  if (!hasSharedFirebaseSession()) throw new Error('Sign in with a Firebase account to load shared businesses.');
  const snapshot = await getDocs(collection(db, 'businesses'));
  return snapshot.docs.map((entry) => ({ id: entry.id, ...entry.data() }));
}

async function clearBusinessDataFromFirestore(businessId, kind) {
  if (!db) throw new Error("Firestore is not available.");
  if (!hasSharedFirebaseSession()) throw new Error("Sign in with a Firebase account to clear shared business data.");
  const collections = {
    products: ["products", "stockMovements"],
    history: ["history"],
    reports: ["sales"],
    requests: ["requests"],
    all: ["products", "stockMovements", "history", "sales", "requests"],
  }[kind];
  if (!collections) throw new Error("Choose a valid data section to clear.");
  for (const name of collections) {
    const snapshot = await getDocs(collection(db, "businesses", businessId, name));
    for (let offset = 0; offset < snapshot.docs.length; offset += 450) {
      const batch = writeBatch(db);
      snapshot.docs.slice(offset, offset + 450).forEach((entry) => batch.delete(entry.ref));
      await batch.commit();
    }
  }
  if (kind === "requests" || kind === "all") {
    await deleteDoc(doc(db, "businesses", businessId, "requestQueue", "state"));
  }
  return true;
}

/* Firestore helpers for the inventory app */
async function addProduct(businessId, data) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const ref = await addDoc(
    collection(db, "businesses/" + businessId + "/products"),
    {
      createdAt: serverTimestamp(),
      ...data,
    }
  );
  return ref;
}

async function getProducts(businessId) {
  if (!db || !hasSharedFirebaseSession()) return [];
  const snap = await getDocs(
    collection(db, "businesses/" + businessId + "/products")
  );
  const list = [];
  snap.forEach((doc) => list.push({ id: doc.id, ...doc.data() }));
  return list;
}

function getProductsLive(businessId, onUpdate) {
  if (!db || !hasSharedFirebaseSession()) return function () {};
  return onSnapshot(
    collection(db, "businesses/" + businessId + "/products"),
    (snap) => {
      const list = [];
      snap.forEach((doc) => list.push({ id: doc.id, ...doc.data() }));
      onUpdate(list);
    }
  );
}

async function seedDemoProducts() {
  const demo = [
    { name: "Iced Latte", category: "Drinks", quantity: 15, unitPrice: 12 },
    { name: "Coffee Beans", category: "Food", quantity: 8, unitPrice: 39 },
    { name: "Milk Tea", category: "Drinks", quantity: 20, unitPrice: 9.5 },
  ];
  const ids = [];
  for (const product of demo) {
    const ref = await addProduct("townmart", product);
    ids.push(ref.id);
  }
  return ids;
}

/* Product sync helpers (Firestore) */
async function saveProductToFirestore(businessId, product) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const productRef = doc(db, "businesses", businessId, "products", product.id);
  await setDoc(productRef, {
    ...product,
    updatedAt: serverTimestamp(),
  });
  return product.id;
}

async function updateProductMetadataInFirestore(businessId, product) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const productRef = doc(db, "businesses", businessId, "products", product.id);
  return runTransaction(db, async (transaction) => {
    const snapshot = await transaction.get(productRef);
    if (!snapshot.exists()) throw new Error("Product no longer exists in shared inventory.");
    const current = snapshot.data();
    const next = {
      ...product,
      quantity: Number(current.quantity || 0),
      updatedAt: serverTimestamp(),
    };
    transaction.set(productRef, next);
    return { ...next, updatedAt: current.updatedAt };
  });
}

async function deleteProductFromFirestore(businessId, productId) {
  if (!db || !hasSharedFirebaseSession()) return;
  const productRef = doc(db, "businesses", businessId, "products", productId);
  await deleteDoc(productRef);
}

async function loadProductsFromFirestore(businessId) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const snapshot = await getDocs(
    collection(db, "businesses", businessId, "products")
  );
  const products = [];
  snapshot.forEach((doc) => {
    const data = doc.data();
    delete data.updatedAt;
    products.push(data);
  });
  return products;
}

function subscribeProductsFromFirestore(businessId, onUpdate, onError) {
  if (!db || !hasSharedFirebaseSession()) return function () {};
  return onSnapshot(
    collection(db, "businesses", businessId, "products"),
    (snapshot) => onUpdate(snapshot.docs.map((entry) => ({ id: entry.id, ...entry.data() }))),
    onError,
  );
}

function subscribeSalesFromFirestore(businessId, onUpdate, onError) {
  if (!db || !hasSharedFirebaseSession()) return function () {};
  return onSnapshot(
    collection(db, "businesses", businessId, "sales"),
    (snapshot) => onUpdate(snapshot.docs.map((entry) => ({ id: entry.id, ...entry.data() }))),
    onError,
  );
}

async function saveHistoryToFirestore(businessId, entry) {
  if (!db || !hasSharedFirebaseSession()) return null;
  await setDoc(
    doc(db, "businesses", businessId, "history", entry.id),
    { ...entry, updatedAt: serverTimestamp() },
    { merge: true },
  );
  return entry.id;
}

function subscribeHistoryFromFirestore(businessId, onUpdate, onError) {
  if (!db || !hasSharedFirebaseSession()) return function () {};
  return onSnapshot(
    collection(db, "businesses", businessId, "history"),
    (snapshot) => onUpdate(snapshot.docs.map((entry) => ({ id: entry.id, ...entry.data() }))),
    onError,
  );
}

async function changeProductStockInFirestore(businessId, productId, delta, stockUpdate = {}) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const productRef = doc(db, "businesses", businessId, "products", productId);
  return runTransaction(db, async (transaction) => {
    const snapshot = await transaction.get(productRef);
    if (!snapshot.exists()) throw new Error("Product no longer exists in shared inventory.");
    const product = { id: snapshot.id, ...snapshot.data() };
    const currentQuantity = Number(product.quantity || 0);
    const quantity = currentQuantity + Number(delta);
    if (!Number.isInteger(quantity) || quantity < 0) {
      throw new Error("There is not enough stock for that update. Refresh inventory and try again.");
    }
    if (quantity > 100000) throw new Error("Stock cannot exceed 100,000 units.");
    const currentCheckoutQuantity = product.checkoutQuantity != null && Number.isInteger(Number(product.checkoutQuantity))
      ? Math.min(currentQuantity, Math.max(0, Number(product.checkoutQuantity)))
      : product.catalogListed === false ? 0 : currentQuantity;
    const checkoutQuantity = Math.min(quantity, currentCheckoutQuantity);
    const catalogListed = product.catalogListed !== false && checkoutQuantity > 0;
    let batches = Array.isArray(product.batches) ? product.batches.map((batch) => ({ ...batch })) : [];
    if (!batches.length && currentQuantity > 0) batches = [{ id: "legacy-" + product.id, quantity: currentQuantity, expiryDate: "", receivedAt: product.createdAt || "" }];
    const now = new Date().toISOString();
    if (Number(delta) > 0) {
      batches.push({ id: stockUpdate.batchId || "batch-" + Date.now(), quantity: Number(delta), expiryDate: stockUpdate.expiryDate || "", receivedAt: now });
    } else if (Number(delta) < 0) {
      let remaining = Math.abs(Number(delta));
      batches.sort((a, b) => !a.expiryDate ? (b.expiryDate ? 1 : 0) : !b.expiryDate ? -1 : a.expiryDate.localeCompare(b.expiryDate));
      for (const batch of batches) {
        const used = Math.min(Number(batch.quantity || 0), remaining);
        batch.quantity = Number(batch.quantity || 0) - used;
        remaining -= used;
      }
      batches = batches.filter((batch) => Number(batch.quantity || 0) > 0);
    }
    transaction.update(productRef, {
      quantity,
      checkoutQuantity,
      catalogListed,
      batches,
      lastStockUpdateAt: now,
      updatedAt: serverTimestamp(),
    });
    return { ...product, quantity, checkoutQuantity, catalogListed, batches, lastStockUpdateAt: now };
  });
}

async function moveCatalogStockToInventoryInFirestore(businessId, productId, quantity) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const productRef = doc(db, "businesses", businessId, "products", productId);
  return runTransaction(db, async (transaction) => {
    const snapshot = await transaction.get(productRef);
    if (!snapshot.exists()) throw new Error("Product no longer exists in shared inventory.");
    const product = { id: snapshot.id, ...snapshot.data() };
    const total = Number(product.quantity || 0);
    const available = product.checkoutQuantity != null && Number.isInteger(Number(product.checkoutQuantity))
      ? Math.min(total, Math.max(0, Number(product.checkoutQuantity)))
      : product.catalogListed === false ? 0 : total;
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > available) {
      throw new Error("Only " + available + " units are available in Products. Refresh and try again.");
    }
    const checkoutQuantity = available - quantity;
    const catalogListed = checkoutQuantity > 0;
    transaction.update(productRef, {
      checkoutQuantity,
      catalogListed,
      updatedAt: serverTimestamp(),
    });
    return { ...product, checkoutQuantity, catalogListed };
  });
}

async function moveInventoryStockToProductsInFirestore(businessId, productId, quantity) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const productRef = doc(db, "businesses", businessId, "products", productId);
  return runTransaction(db, async (transaction) => {
    const snapshot = await transaction.get(productRef);
    if (!snapshot.exists()) throw new Error("Product no longer exists in shared inventory.");
    const product = { id: snapshot.id, ...snapshot.data() };
    const total = Math.max(0, Number(product.quantity || 0));
    const inProducts = product.checkoutQuantity != null && Number.isInteger(Number(product.checkoutQuantity))
      ? Math.min(total, Math.max(0, Number(product.checkoutQuantity)))
      : product.catalogListed === false ? 0 : total;
    const inInventory = total - inProducts;
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > inInventory) {
      throw new Error("Only " + inInventory + " units are available in Inventory. Refresh and try again.");
    }
    const checkoutQuantity = inProducts + quantity;
    const updated = { ...product, checkoutQuantity, catalogListed: true };
    transaction.update(productRef, {
      checkoutQuantity,
      catalogListed: true,
      updatedAt: serverTimestamp(),
    });
    return updated;
  });
}

async function commitSaleToFirestore(businessId, cartLines, saleBase) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const references = cartLines.map((line) => ({
    line,
    ref: doc(db, "businesses", businessId, "products", line.id),
  }));
  const saleRef = doc(db, "businesses", businessId, "sales", saleBase.id);
  return runTransaction(db, async (transaction) => {
    const snapshots = [];
    for (const entry of references) snapshots.push(await transaction.get(entry.ref));
    const saleLines = [];
    const updatedProducts = [];
    for (let index = 0; index < references.length; index++) {
      const { line, ref } = references[index];
      const snapshot = snapshots[index];
      if (!snapshot.exists()) throw new Error("A checkout product is no longer available. Refresh and try again.");
      const product = { id: snapshot.id, ...snapshot.data() };
      const quantity = Number(line.quantity);
      if (!Number.isInteger(quantity) || quantity < 1) throw new Error("Review the checkout quantities.");
      const checkoutQuantity = product.checkoutQuantity != null && Number.isInteger(Number(product.checkoutQuantity))
        ? Math.min(Number(product.quantity || 0), Math.max(0, Number(product.checkoutQuantity)))
        : product.catalogListed === false ? 0 : Number(product.quantity || 0);
      if (quantity > checkoutQuantity) throw new Error("Only " + checkoutQuantity + " units of " + product.name + " are available in Products. Refresh and try again.");
      const unitPriceCents = Number.isInteger(product.priceCents)
        ? product.priceCents
        : Math.round(Number(product.price || 0) * 100);
      saleLines.push({
        itemId: product.id,
        nameSnapshot: product.name,
        unitPriceSnapshot: unitPriceCents / 100,
        unitPriceCents,
        qty: quantity,
        subtotal: (unitPriceCents * quantity) / 100,
        subtotalCents: unitPriceCents * quantity,
      });
      const updated = {
        ...product,
        quantity: Number(product.quantity || 0) - quantity,
        checkoutQuantity: checkoutQuantity - quantity,
        catalogListed: checkoutQuantity - quantity > 0,
      };
      let batches = Array.isArray(product.batches) ? product.batches.map((batch) => ({ ...batch })) : [];
      if (!batches.length && Number(product.quantity || 0) > 0) batches = [{ id: "legacy-" + product.id, quantity: Number(product.quantity || 0), expiryDate: "", receivedAt: product.createdAt || "" }];
      let remaining = quantity;
      batches.sort((a, b) => !a.expiryDate ? (b.expiryDate ? 1 : 0) : !b.expiryDate ? -1 : a.expiryDate.localeCompare(b.expiryDate));
      for (const batch of batches) {
        const used = Math.min(Number(batch.quantity || 0), remaining);
        batch.quantity = Number(batch.quantity || 0) - used;
        remaining -= used;
      }
      updated.batches = batches.filter((batch) => Number(batch.quantity || 0) > 0);
      updated.lastStockUpdateAt = new Date().toISOString();
      updatedProducts.push(updated);
      transaction.update(ref, {
        quantity: updated.quantity,
        checkoutQuantity: updated.checkoutQuantity,
        catalogListed: updated.catalogListed,
        batches: updated.batches,
        lastStockUpdateAt: updated.lastStockUpdateAt,
        updatedAt: serverTimestamp(),
      });
    }
    const totalCents = saleLines.reduce((sum, line) => sum + line.subtotalCents, 0);
    const sale = {
      ...saleBase,
      items: saleLines,
      totalCents,
      total: totalCents / 100,
      createdAt: serverTimestamp(),
    };
    transaction.set(saleRef, sale);
    return { sale: { ...sale, createdAt: saleBase.timestamp }, products: updatedProducts };
  });
}

async function saveRequestToFirestore(businessId, request) {
  if (!db || !hasSharedFirebaseSession()) return null;
  const requestRef = doc(db, "businesses", businessId, "requests", request.id);
  const counterRef = doc(db, "businesses", businessId, "requestQueue", "state");
  return runTransaction(db, async (transaction) => {
    const counter = await transaction.get(counterRef);
    const queueNumber = Number(counter.exists() ? counter.data().lastNumber || 0 : 0) + 1;
    transaction.set(counterRef, { lastNumber: queueNumber, updatedAt: serverTimestamp() });
    transaction.set(requestRef, { ...request, queueNumber, createdAt: serverTimestamp() });
    return { ...request, queueNumber };
  });
}

function subscribeRequestsFromFirestore(businessId, onUpdate, onError) {
  if (!db || !hasSharedFirebaseSession()) return function () {};
  return onSnapshot(
    collection(db, "businesses", businessId, "requests"),
    (snapshot) => {
      const cutoff = Date.now() - 30 * 24 * 60 * 60 * 1000;
      const expiredIds = [];
      const requests = snapshot.docs.map((entry) => {
        const data = entry.data();
        const createdAt = data.createdAt && typeof data.createdAt.toDate === "function"
          ? data.createdAt.toDate().toISOString()
          : data.date;
        const resolved = data.status && data.status !== "pending";
        const resolvedDate = data.resolvedAt && typeof data.resolvedAt.toDate === "function"
          ? data.resolvedAt.toDate()
          : new Date(data.resolvedAt || createdAt || 0);
        if (resolved && Number.isFinite(resolvedDate.getTime()) && resolvedDate.getTime() < cutoff) {
          expiredIds.push(entry.id);
          return null;
        }
        return { id: entry.id, ...data, date: createdAt };
      }).filter(Boolean).sort((a, b) => Number(a.queueNumber || Number.MAX_SAFE_INTEGER) - Number(b.queueNumber || Number.MAX_SAFE_INTEGER));
      expiredIds.forEach((id) => {
        deleteDoc(doc(db, "businesses", businessId, "requests", id)).catch((error) => {
          console.warn("Could not remove an expired request:", error);
        });
      });
      onUpdate(requests);
    },
    onError,
  );
}

async function resolveRequestInFirestore(businessId, requestId, status) {
  if (!db || !hasSharedFirebaseSession()) return false;
  await runTransaction(db, async (transaction) => {
    const requestRef = doc(db, "businesses", businessId, "requests", requestId);
    const snapshot = await transaction.get(requestRef);
    if (!snapshot.exists()) throw new Error("Request no longer exists.");
    if (snapshot.data().status !== "pending") throw new Error("This request was already handled.");
    transaction.update(requestRef, { status, resolvedAt: serverTimestamp() });
  });
  return true;
}

window.saveProductToFirestore = saveProductToFirestore;
window.updateProductMetadataInFirestore = updateProductMetadataInFirestore;
window.deleteProductFromFirestore = deleteProductFromFirestore;
window.loadProductsFromFirestore = loadProductsFromFirestore;
window.subscribeProductsFromFirestore = subscribeProductsFromFirestore;
window.subscribeSalesFromFirestore = subscribeSalesFromFirestore;
window.saveHistoryToFirestore = saveHistoryToFirestore;
window.subscribeHistoryFromFirestore = subscribeHistoryFromFirestore;
window.changeProductStockInFirestore = changeProductStockInFirestore;
window.moveCatalogStockToInventoryInFirestore = moveCatalogStockToInventoryInFirestore;
window.moveInventoryStockToProductsInFirestore = moveInventoryStockToProductsInFirestore;
window.commitSaleToFirestore = commitSaleToFirestore;
window.saveRequestToFirestore = saveRequestToFirestore;
window.subscribeRequestsFromFirestore = subscribeRequestsFromFirestore;
window.resolveRequestInFirestore = resolveRequestInFirestore;

/* Account provisioning helpers used by app.js */
window.createAuthAccount = createAuthAccount;
window.signInAuthAccount = signInAuthAccount;
window.saveAuthAccountProfile = saveAuthAccountProfile;
window.updateAuthAccountProfile = updateAuthAccountProfile;
window.recordAuthAccountActivity = recordAuthAccountActivity;
window.sendAccountPasswordReset = sendAccountPasswordReset;
window.signOutCurrentAccount = signOutCurrentAccount;
window.findAuthAccountProfile = findAuthAccountProfile;
window.getAuthAccountProfile = getAuthAccountProfile;
window.findAuthAccountProfileByUsername = findAuthAccountProfileByUsername;
window.listAdminAccounts = listAdminAccounts;
window.listManagedAccounts = listManagedAccounts;
window.listBusinessStaffAccounts = listBusinessStaffAccounts;
window.saveBusinessToFirestore = saveBusinessToFirestore;
window.loadBusinessesFromFirestore = loadBusinessesFromFirestore;
window.listBusinessesFromFirestore = listBusinessesFromFirestore;
window.clearBusinessDataFromFirestore = clearBusinessDataFromFirestore;
window.townMartFirebaseReady = true;
window.dispatchEvent(new Event("townmart-firebase-ready"));
