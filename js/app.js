(function () {
  "use strict";

  /*
   * Production work still required: server-side authentication, hashed passwords,
   * database rules scoped by businessId, transactional server-side stock deduction,
   * and an audit log that clients cannot rewrite.
   */

  const keys = {
    inventory: "inventory",
    history: "history",
    profile: "townMartAdminProfile",
    accounts: "accounts",
    preferences: "preferences",
    sales: "sales",
  };
  const defaultProfile = { name: "Admin Name", email: "", photo: "" };
  const stateKey = "inventoryPrototypeData";
  const sessionKey = "inventoryPrototypeSession";
  const ownerUnlockKey = "inventoryOwnerUnlocked";
  let memoryState = null;
  let memorySession = null;
  let memoryBusinessId = "townmart";
  let memoryToast = "";
  let memoryOwnerUnlocked = 0;
  let remoteAccountMode = false;

  const accountThemeKey = "townMartThemeByAccount";

  function appearanceScope() {
    if (document.body?.classList.contains("login-body")) return "";
    const user = getCurrentUser();
    if (user) return "account:" + String(user.uid || user.id);
    const page = location.pathname.toLowerCase();
    return page.endsWith("/owner.html") || page === "owner.html" || page === "/owner.html"
      ? "team-admin-panel"
      : "";
  }

  function readAccountThemes() {
    try {
      const value = JSON.parse(localStorage.getItem(accountThemeKey) || "{}");
      return value && typeof value === "object" ? value : {};
    } catch (error) {
      return {};
    }
  }

  function applyAppearance(mode) {
    document.documentElement.dataset.theme = mode === "dark" ? "dark" : "light";
  }

  function setAppearance(mode) {
    const selected = mode === "dark" ? "dark" : "light";
    applyAppearance(selected);
    const scope = appearanceScope();
    if (!scope) return;
    try {
      const themes = readAccountThemes();
      themes[scope] = selected;
      localStorage.setItem(accountThemeKey, JSON.stringify(themes));
      localStorage.removeItem("townMartTheme");
    } catch (error) {
      /* keep the current page usable if storage is unavailable */
    }
  }

  function initializeAppearance() {
    const scope = appearanceScope();
    applyAppearance(scope ? readAccountThemes()[scope] : "light");
    try { localStorage.removeItem("townMartTheme"); } catch (error) { /* old shared setting is unused */ }
  }

  initializeAppearance();

  function readTabFallback() {
    try {
      const value = window.name || "";
      return value.startsWith("inventory-fallback:")
        ? JSON.parse(value.slice("inventory-fallback:".length))
        : null;
    } catch (error) {
      return null;
    }
  }

  function persistTabFallback() {
    try {
      window.name =
        "inventory-fallback:" +
        JSON.stringify({
          state: memoryState,
          session: memorySession,
          businessId: memoryBusinessId,
          toast: memoryToast,
        });
    } catch (error) {
      /* Keep this page usable when tab storage is unavailable too. */
    }
  }

  function seedData() {
    const businesses = {};
    (window.INVENTORY_MOCK_DATA.businesses || []).forEach(function (business) {
      businesses[business.id] = {
        ...business,
        categories: [
          "Food",
          "Drinks",
          "Grocery",
          "Household",
          "Personal care",
          "Other",
        ].map(function (name) {
          return {
            id: makeId(),
            businessId: business.id,
            name: name,
          };
        }),
        items: [],
        sales: [],
        stockMovements: [],
        history: [],
        requests: [],
        preferences: { compactCards: false, lowStockThreshold: 5 },
      };
      const names =
        business.id === "tagpuan"
          ? [
              { name: "Pandesal", price: 25 },
              { name: "Iced Latte", price: 120 },
              { name: "Rice 5kg", price: 285 },
            ]
          : [
              { name: "Iced Latte", price: 120 },
              { name: "Coffee Beans", price: 390 },
              { name: "Milk Tea", price: 95 },
            ];
      const weekdays = [2, 4, 6, 3, 5, 12, 8];
      for (let day = 27; day >= 0; day--) {
        const date = new Date();
        date.setDate(date.getDate() - day);
        date.setHours(9 + (day % 9), 15, 0, 0);
        const index = (date.getDay() + 6) % 7;
        const product = names[(day + index) % names.length];
        const qty = weekdays[index] + (day % 4);
        const totalCents = Math.round(product.price * 100) * qty;
        businesses[business.id].sales.push({
          id: makeId(),
          businessId: business.id,
          userId: "demo",
          userName: "Demo Sales",
          role: "Admin",
          timestamp: date.toISOString(),
          items: [
            {
              itemId: "demo-" + product.name,
              nameSnapshot: product.name,
              unitPriceCents: Math.round(product.price * 100),
              qty: qty,
              subtotalCents: totalCents,
            },
          ],
          totalCents: totalCents,
          demo: true,
        });
      }
    });
    return {
      version: 2,
      businesses: businesses,
      users: [window.INVENTORY_MOCK_DATA.admin],
      profile: { ...defaultProfile },
    };
  }

  function getState() {
    if (memoryState) return memoryState;
    try {
      const stored = localStorage.getItem(stateKey);
      if (stored) {
        memoryState = JSON.parse(stored);
        if (memoryState.version !== 2) memoryState = migrateState(memoryState);
      } else {
        const tabFallback = readTabFallback();
        memoryState = tabFallback?.state || seedData();
        memorySession = tabFallback?.session || memorySession;
        memoryBusinessId = tabFallback?.businessId || memoryBusinessId;
        memoryToast = tabFallback?.toast || memoryToast;
        if (tabFallback?.state) return memoryState;
        const legacyItems = safeParse(
          localStorage.getItem("townMartInventory"),
          [],
        );
        const legacyHistory = safeParse(
          localStorage.getItem("townMartHistory"),
          [],
        );
        const legacySales = safeParse(
          localStorage.getItem("townMartSales"),
          [],
        );
        const legacyAccounts = safeParse(
          localStorage.getItem("townMartAccounts"),
          [],
        );
        const legacyProfile = safeParse(
          localStorage.getItem("townMartAdminProfile"),
          null,
        );
        const legacyPreferences = safeParse(
          localStorage.getItem("townMartPreferences"),
          null,
        );
        const townmart = memoryState.businesses.townmart;
        if (townmart) {
          townmart.items = legacyItems.map(function (item) {
            return {
              ...item,
              businessId: "townmart",
              priceCents: Math.round(Number(item.price || 0) * 100),
            };
          });
          townmart.history = legacyHistory.map(function (entry) {
            return {
              ...entry,
              businessId: "townmart",
              userId: "admin-tm",
              userName: "Admin Name",
              role: "Admin",
              action:
                entry.type === "added" ? "STOCK_ADDED" : "PRODUCT_DELETED",
              details: entry.name || "Inventory updated",
              timestamp: entry.date || new Date().toISOString(),
            };
          });
          townmart.sales = townmart.sales.concat(
            legacySales.map(function (sale) {
              return {
                ...sale,
                businessId: "townmart",
                timestamp:
                  sale.timestamp ||
                  sale.date ||
                  sale.createdAt ||
                  new Date().toISOString(),
              };
            }),
          );
          townmart.requests = safeParse(
            localStorage.getItem("townMartRequests"),
            [],
          );
          if (legacyPreferences)
            townmart.preferences = {
              ...townmart.preferences,
              ...legacyPreferences,
            };
        }
        if (legacyProfile)
          memoryState.profile = { ...memoryState.profile, ...legacyProfile };
        memoryState.users = memoryState.users.concat(
          legacyAccounts.map(function (account) {
            return {
              ...account,
              username:
                account.username ||
                String(account.email || "staff").split("@")[0],
              password: account.password || "",
              role:
                account.role === "Admin"
                  ? "Admin"
                  : account.role === "Manager"
                    ? "Manager"
                    : "Staff",
              businessIds: account.businessIds || ["townmart"],
              active: false,
            };
          }),
        );
      }
    } catch (error) {
      const tabFallback = readTabFallback();
      memoryState = tabFallback?.state || seedData();
      memorySession = tabFallback?.session || memorySession;
      memoryBusinessId = tabFallback?.businessId || memoryBusinessId;
      memoryToast = tabFallback?.toast || memoryToast;
    }
    if (!memoryState || !memoryState.businesses) memoryState = seedData();
    return memoryState;
  }

  function safeParse(value, fallback) {
    try {
      return value ? JSON.parse(value) : fallback;
    } catch (error) {
      return fallback;
    }
  }

  function migrateState(oldState) {
    const next = seedData();
    if (oldState && Array.isArray(oldState.users)) next.users = oldState.users;
    return next;
  }

  function persistState() {
    try {
      localStorage.setItem(stateKey, JSON.stringify(memoryState));
      return true;
    } catch (error) {
      persistTabFallback();
      return true;
    }
  }

  function activeBusinessId() {
    try {
      return (
        localStorage.getItem("inventoryActiveBusiness") || memoryBusinessId
      );
    } catch (error) {
      return readTabFallback()?.businessId || memoryBusinessId;
    }
  }

  function getActiveBusiness() {
    const state = getState();
    return (
      state.businesses[activeBusinessId()] ||
      state.businesses.townmart ||
      Object.values(state.businesses)[0]
    );
  }

  function readSession() {
    try {
      return JSON.parse(localStorage.getItem(sessionKey) || "null");
    } catch (error) {
      return memorySession || readTabFallback()?.session || null;
    }
  }

  function getCurrentUser() {
    const session = readSession();
    if (!session) return null;
    const user = getState().users.find(function (item) {
      return item.id === session.userId && item.active !== false;
    });
    if (!user) return null;
    if (!user.businessIds || !user.businessIds.length)
      user.businessIds = user.role === "Owner" ? [] : ["townmart"];
    if (user.role !== "Admin" && user.businessIds.length && !user.businessIds.includes(activeBusinessId())) {
      memoryBusinessId = user.businessIds[0];
      try {
        localStorage.setItem("inventoryActiveBusiness", memoryBusinessId);
      } catch (error) {
        persistTabFallback();
      }
    }
    return user;
  }

  const permissions = {
    Admin: ["*"],
    Owner: ["dashboard.view", "product.add", "product.edit", "product.delete", "product.publish", "checkout.create", "stock.add", "stock.adjust", "request.create", "business.add", "business.rename", "account.create", "account.manage"],
    Staff: [
      "dashboard.view",
      "product.add",
      "product.publish",
      "checkout.create",
      "stock.add",
      "request.create",
    ],
    Manager: [
      "dashboard.view",
      "product.add",
      "product.publish",
      "checkout.create",
      "stock.add",
      "request.create",
    ],
  };

  function can(role, action) {
    const rules = permissions[role] || [];
    return rules.includes("*") || rules.includes(action);
  }

  // Replace this browser-only data layer with API calls when a backend is available.
  function getItems(businessId) {
    const user = getCurrentUser();
    if (
      !user ||
      !can(user.role, "dashboard.view") ||
      (user.role !== "Admin" && !(user.businessIds || []).includes(businessId))
    )
      return [];
    return getState().businesses[businessId]?.items || [];
  }

  function recordStockMovement(itemId, quantity, direction, user) {
    const business = getActiveBusiness();
    const actor = user || getCurrentUser();
    business.stockMovements = business.stockMovements || [];
    business.stockMovements.push({
      id: makeId(),
      businessId: business.id,
      itemId: itemId,
      direction: direction,
      quantity: quantity,
      userId: actor.id,
      userName: actor.name || actor.username,
      role: actor.role,
      timestamp: new Date().toISOString(),
    });
  }

  function localDateString(date) {
    const value = date || new Date();
    return value.getFullYear() + "-" + String(value.getMonth() + 1).padStart(2, "0") + "-" + String(value.getDate()).padStart(2, "0");
  }

  function currentStockBatches(item) {
    const batches = Array.isArray(item.batches) ? item.batches : [];
    if (batches.length || Number(item.quantity || 0) < 1) return batches;
    // Older inventory has no known expiry; keep it visible as an undated batch.
    return [{ id: "legacy-" + item.id, quantity: Number(item.quantity || 0), expiryDate: "", receivedAt: item.createdAt || "" }];
  }

  function receiveStockBatch(item, quantity, expiryDate) {
    const now = new Date().toISOString();
    const batches = currentStockBatches(item).map(function (batch) { return { ...batch }; });
    batches.push({ id: makeId(), quantity: quantity, expiryDate: expiryDate || "", receivedAt: now });
    item.batches = batches;
    item.lastStockUpdateAt = now;
  }

  function consumeStockBatches(item, quantity) {
    let remaining = quantity;
    const batches = currentStockBatches(item).map(function (batch) { return { ...batch }; });
    batches.sort(function (a, b) {
      if (!a.expiryDate) return b.expiryDate ? 1 : 0;
      if (!b.expiryDate) return -1;
      return a.expiryDate.localeCompare(b.expiryDate);
    });
    batches.forEach(function (batch) {
      const used = Math.min(Number(batch.quantity || 0), remaining);
      batch.quantity = Number(batch.quantity || 0) - used;
      remaining -= used;
    });
    item.batches = batches.filter(function (batch) { return batch.quantity > 0; });
    item.lastStockUpdateAt = new Date().toISOString();
  }

  function batchExpirySummary(item) {
    return currentStockBatches(item).filter(function (batch) { return Number(batch.quantity || 0) > 0; })
      .sort(function (a, b) { return (a.expiryDate || "9999-12-31").localeCompare(b.expiryDate || "9999-12-31"); })[0] || null;
  }

  function daysUntilDate(dateString) {
    if (!dateString) return null;
    const today = localDateString();
    return Math.round((new Date(dateString + "T00:00:00") - new Date(today + "T00:00:00")) / 86400000);
  }

  function stockAgeDays(item) {
    const date = item.lastStockUpdateAt || item.createdAt;
    if (!date) return null;
    return Math.max(0, Math.floor((Date.now() - new Date(date).getTime()) / 86400000));
  }

  function expiryLabel(item) {
    const batch = batchExpirySummary(item);
    if (!batch) return "No stock";
    if (!batch.expiryDate) return "Expiry not recorded";
    const days = daysUntilDate(batch.expiryDate);
    return days < 0
      ? "Expired " + batch.expiryDate + " (" + Math.abs(days) + "d ago)"
      : days === 0
        ? "Expires today · " + batch.expiryDate
        : "Next expiry: " + batch.expiryDate + " (in " + days + "d)";
  }

  function stockTrackingElement(item) {
    const wrap = document.createElement("div");
    wrap.className = "stock-tracking";
    const expiry = document.createElement("strong");
    expiry.className = "stock-expiry-label";
    expiry.textContent = expiryLabel(item);
    const age = document.createElement("span");
    const ageDays = stockAgeDays(item);
    age.textContent = ageDays == null ? "Stock age unavailable" : "Stock updated " + ageDays + "d ago";
    wrap.append(expiry, age);
    const batches = currentStockBatches(item).filter(function (batch) { return Number(batch.quantity || 0) > 0; });
    if (batches.length) {
      const details = document.createElement("details");
      details.className = "stock-batch-details";
      const summary = document.createElement("summary");
      summary.textContent = batches.length + (batches.length === 1 ? " stock batch" : " stock batches");
      const list = document.createElement("ul");
      batches.forEach(function (batch) {
        const line = document.createElement("li");
        line.textContent = batch.quantity + " units · " + (batch.expiryDate ? "expires " + batch.expiryDate : "expiry not recorded");
        list.appendChild(line);
      });
      details.append(summary, list);
      wrap.appendChild(details);
    }
    return wrap;
  }

  function checkoutAvailableQuantity(item) {
    const total = Math.max(0, Number(item.quantity || 0));
    if (item.checkoutQuantity != null && Number.isInteger(Number(item.checkoutQuantity))) {
      return Math.min(total, Math.max(0, Number(item.checkoutQuantity)));
    }
    return item.catalogListed === false ? 0 : total;
  }

  async function addItem(item) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "product.add"))
      return { ok: false, error: "You don't have access to add products." };
    const business = getActiveBusiness();
    if (user.role !== "Admin" && !(user.businessIds || []).includes(business.id)) return { ok: false, error: "Choose or add a business in Settings before adding products." };
    const name = String(item.name || "").trim();
    const price = Number(item.price);
    const quantity = Number(item.quantity);
    if (
      !name ||
      !item.category ||
      !Number.isFinite(price) ||
      price < 0 ||
      price > 1000000 ||
      !Number.isInteger(quantity) ||
      quantity < 0 ||
      quantity > 100000 ||
      (quantity > 0 && (!item.expiryDate || daysUntilDate(item.expiryDate) < 0))
    )
      return {
        ok: false,
        error: "Check the product name, category, price, and stock amount.",
      };
    business.categories = business.categories || [];
    const items = business.items || [];
    if (
      items.some(function (existing) {
        return (
          existing.name.trim().toLowerCase() === item.name.trim().toLowerCase()
        );
      })
    )
      return { ok: false, error: "A product with this name already exists." };
    const barcode = String(item.barcode || "").trim();
    if (barcode && items.some(function (existing) {
      return [existing.barcode, existing.code, existing.sku].some(function (value) {
        return value && String(value).trim().toLowerCase() === barcode.toLowerCase();
      });
    })) return { ok: false, error: "This barcode is already assigned to another product." };
    const saved = {
      ...item,
      name: name,
      barcode: barcode,
      catalogListed: item.catalogListed !== false,
      checkoutQuantity: item.catalogListed === false ? 0 : quantity,
      id: makeId(),
      businessId: business.id,
      priceCents: Math.round(price * 100),
      createdAt: new Date().toISOString(),
      lastStockUpdateAt: quantity > 0 ? new Date().toISOString() : "",
      batches: quantity > 0 ? [{ id: makeId(), quantity: quantity, expiryDate: item.expiryDate, receivedAt: new Date().toISOString() }] : [],
      lowStockThreshold: 5,
    };
    if (typeof window.saveProductToFirestore === "function") {
      try {
        await window.saveProductToFirestore(business.id, saved);
      } catch (error) {
        return { ok: false, error: error.message || "Could not save this product to shared inventory." };
      }
    }
    business.items = [saved].concat(items);
    if (quantity > 0) recordStockMovement(saved.id, quantity, "IN", user);
    if (
      !business.categories.some(function (category) {
        return category.name === item.category;
      })
    )
      business.categories.push({
        id: makeId(),
        businessId: business.id,
        name: item.category,
      });
    appendAction(
      "PRODUCT_ADDED",
      saved.name + " · " + saved.quantity + " units" + (quantity > 0 ? " · expires " + item.expiryDate : ""),
      user,
    );
    persistState();
    return { ok: true, item: saved };
  }

  async function addStock(itemId, quantity, expiryDate) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "stock.add"))
      return { ok: false, error: "You don't have access to add stock." };
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > 100000)
      return { ok: false, error: "Enter a whole quantity from 1 to 100,000." };
    if (!expiryDate || daysUntilDate(expiryDate) < 0) return { ok: false, error: "Enter a valid expiry date today or later." };
    const business = getActiveBusiness();
    const item = business.items.find(function (entry) {
      return entry.id === itemId;
    });
    if (!item) return { ok: false, error: "Product could not be found." };
    let sharedItem = null;
    if (typeof window.changeProductStockInFirestore === "function") {
      try {
        sharedItem = await window.changeProductStockInFirestore(business.id, itemId, quantity, { direction: "IN", expiryDate: expiryDate, batchId: makeId() });
      } catch (error) {
        return { ok: false, error: error.message || "Stock update failed. Refresh and try again." };
      }
    }
    if (!sharedItem && Number(item.quantity || 0) + quantity > 100000)
      return { ok: false, error: "Stock cannot exceed 100,000 units." };
    item.quantity = sharedItem ? Number(sharedItem.quantity) : Number(item.quantity || 0) + quantity;
    if (sharedItem?.batches) { item.batches = sharedItem.batches; item.lastStockUpdateAt = sharedItem.lastStockUpdateAt; }
    else receiveStockBatch(item, quantity, expiryDate);
    recordStockMovement(item.id, quantity, "IN", user);
    appendAction("STOCK_ADDED", item.name + " · " + quantity + " units", user);
    persistState();
    // Keep legacy local-only mode synced when Firestore is not configured.
    if (!sharedItem && typeof window.saveProductToFirestore === "function") {
      window.saveProductToFirestore(business.id, item).catch(function (err) {
        console.warn("Firestore product sync failed:", err);
      });
    }
    return { ok: true, item: item };
  }

  async function adjustStock(itemId, quantity, direction, expiryDate) {
    const user = getCurrentUser();
    const movement = String(direction || "").toUpperCase();
    if (!user || !can(user.role, "stock.add"))
      return { ok: false, error: "You don't have access to change stock." };
    if ((movement !== "IN" && movement !== "OUT") || !Number.isInteger(quantity) || quantity < 1 || quantity > 100000)
      return { ok: false, error: "Enter a whole quantity from 1 to 100,000." };
    const business = getActiveBusiness();
    const item = (business.items || []).find(function (entry) { return entry.id === itemId; });
    if (!item) return { ok: false, error: "Product could not be found." };
    if (movement === "IN" && (!expiryDate || daysUntilDate(expiryDate) < 0)) return { ok: false, error: "Enter a valid expiry date today or later." };
    const delta = movement === "OUT" ? -quantity : quantity;
    let sharedItem = null;
    if (typeof window.changeProductStockInFirestore === "function") {
      try {
        sharedItem = await window.changeProductStockInFirestore(business.id, itemId, delta, { direction: movement, expiryDate: expiryDate || "", batchId: makeId() });
      } catch (error) {
        return { ok: false, error: error.message || "Stock update failed. Refresh and try again." };
      }
    }
    const nextQuantity = sharedItem ? Number(sharedItem.quantity) : Number(item.quantity || 0) + delta;
    if (!sharedItem && nextQuantity < 0)
      return { ok: false, error: "There isn't enough stock for that quantity." };
    if (!sharedItem && nextQuantity > 100000)
      return { ok: false, error: "Stock cannot exceed 100,000 units." };
    const currentCheckoutQuantity = checkoutAvailableQuantity(item);
    item.quantity = nextQuantity;
    if (sharedItem?.batches) { item.batches = sharedItem.batches; item.lastStockUpdateAt = sharedItem.lastStockUpdateAt; }
    else if (movement === "IN") receiveStockBatch(item, quantity, expiryDate);
    else consumeStockBatches(item, quantity);
    item.checkoutQuantity = sharedItem && sharedItem.checkoutQuantity != null
      ? Number(sharedItem.checkoutQuantity)
      : Math.min(nextQuantity, currentCheckoutQuantity);
    if (item.checkoutQuantity < 1) item.catalogListed = false;
    recordStockMovement(item.id, quantity, movement, user);
    appendAction(movement === "OUT" ? "STOCK_DEDUCTED" : "STOCK_ADDED", item.name + " · " + quantity + " units" + (movement === "IN" ? " · expires " + expiryDate : ""), user);
    persistState();
    if (!sharedItem && typeof window.saveProductToFirestore === "function") {
      window.saveProductToFirestore(business.id, item).catch(function (err) {
        console.warn("Firestore product sync failed:", err);
      });
    }
    return { ok: true, item: item };
  }

  async function editItem(itemId, updates) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "product.edit"))
      return { ok: false, error: "You don't have access to edit products." };
    const business = getActiveBusiness();
    const name = String(updates.name || "").trim();
    const price = Number(updates.price);
    if (!name || !Number.isFinite(price) || price < 0 || price > 1000000)
      return { ok: false, error: "Enter a product name and valid price." };
    if (
      business.items.some(function (item) {
        return (
          item.id !== itemId &&
          item.name.trim().toLowerCase() === name.toLowerCase()
        );
      })
    )
      return { ok: false, error: "A product with this name already exists." };
    const item = business.items.find(function (entry) {
      return entry.id === itemId;
    });
    if (!item) return { ok: false, error: "Product could not be found." };
    const barcode = String(updates.barcode || "").trim();
    if (barcode && business.items.some(function (other) {
      return other.id !== itemId && [other.barcode, other.code, other.sku].some(function (value) {
        return value && String(value).trim().toLowerCase() === barcode.toLowerCase();
      });
    })) return { ok: false, error: "This barcode is already assigned to another product." };
    const updated = Object.assign({}, item, updates, {
      name: name,
      barcode: barcode,
      price: price,
      priceCents: Math.round(price * 100),
      businessId: business.id,
    });
    if (typeof window.updateProductMetadataInFirestore === "function") {
      try {
        const shared = await window.updateProductMetadataInFirestore(business.id, updated);
        if (shared) {
          updated.quantity = Number(shared.quantity || 0);
          if (shared.checkoutQuantity != null) updated.checkoutQuantity = Number(shared.checkoutQuantity);
        }
      } catch (error) {
        return { ok: false, error: error.message || "Could not save this product to shared inventory." };
      }
    }
    Object.assign(item, updated);
    business.categories = business.categories || [];
    if (
      updates.category &&
      !business.categories.some(function (category) {
        return category.name === updates.category;
      })
    )
      business.categories.push({
        id: makeId(),
        businessId: business.id,
        name: updates.category,
      });
    appendAction("PRODUCT_EDITED", name, user);
    persistState();
    return { ok: true, item: item };
  }

  async function publishProductToCatalog(itemId) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "product.publish"))
      return { ok: false, error: "You don't have access to publish products." };
    const business = getActiveBusiness();
    const item = (business.items || []).find(function (entry) { return entry.id === itemId; });
    if (!item) return { ok: false, error: "Product could not be found." };
    if (item.catalogListed !== false) return { ok: true, item: item };
    const updated = {
      ...item,
      catalogListed: true,
      checkoutQuantity: Number(item.quantity || 0),
    };
    if (typeof window.updateProductMetadataInFirestore === "function") {
      try {
        await window.updateProductMetadataInFirestore(business.id, updated);
      } catch (error) {
        return { ok: false, error: error.message || "Could not publish this product." };
      }
    }
    Object.assign(item, updated);
    appendAction("PRODUCT_PUBLISHED", item.name + " added to checkout", user);
    persistState();
    return { ok: true, item: item };
  }

  async function moveCheckoutStockToInventory(itemId, quantity) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "product.edit"))
      return { ok: false, error: "You don't have access to move stock into inventory." };
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > 100000)
      return { ok: false, error: "Enter a whole quantity from 1 to 100,000." };
    const business = getActiveBusiness();
    const item = (business.items || []).find(function (entry) { return entry.id === itemId; });
    if (!item) return { ok: false, error: "Product could not be found." };
    let updated;
    if (typeof window.moveCatalogStockToInventoryInFirestore === "function") {
      try {
        updated = await window.moveCatalogStockToInventoryInFirestore(business.id, itemId, quantity);
      } catch (error) {
        return { ok: false, error: error.message || "Could not move stock. Refresh and try again." };
      }
    }
    if (!updated) {
      const available = checkoutAvailableQuantity(item);
      if (quantity > available)
        return { ok: false, error: "Only " + available + " units are available in Products." };
      const remaining = available - quantity;
      updated = { ...item, checkoutQuantity: remaining, catalogListed: remaining > 0 };
    }
    Object.assign(item, updated);
    appendAction("MOVED_TO_INVENTORY", item.name + " · " + quantity + " units", user);
    persistState();
    return { ok: true, item: item, moved: quantity };
  }

  async function moveInventoryStockToProducts(itemId, quantity) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "product.edit"))
      return { ok: false, error: "You don't have access to move stock into Products." };
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > 100000)
      return { ok: false, error: "Enter a whole quantity from 1 to 100,000." };
    const business = getActiveBusiness();
    const item = (business.items || []).find(function (entry) { return entry.id === itemId; });
    if (!item) return { ok: false, error: "Product could not be found." };
    let updated;
    if (typeof window.moveInventoryStockToProductsInFirestore === "function") {
      try {
        updated = await window.moveInventoryStockToProductsInFirestore(business.id, itemId, quantity);
      } catch (error) {
        return { ok: false, error: error.message || "Could not move stock. Refresh and try again." };
      }
    }
    if (!updated) {
      const total = Math.max(0, Number(item.quantity || 0));
      const inProducts = checkoutAvailableQuantity(item);
      const inInventory = total - inProducts;
      if (quantity > inInventory)
        return { ok: false, error: "Only " + inInventory + " units are available in Inventory." };
      updated = { ...item, checkoutQuantity: inProducts + quantity, catalogListed: true };
    }
    Object.assign(item, updated);
    appendAction("MOVED_TO_PRODUCTS", item.name + " · " + quantity + " units", user);
    persistState();
    return { ok: true, item: item, moved: quantity };
  }

  async function removeItems(itemIds) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "product.delete"))
      return { ok: false, error: "You don't have access to remove products." };
    const business = getActiveBusiness();
    const removed = business.items.filter(function (item) {
      return itemIds.includes(item.id);
    });
    if (typeof window.deleteProductFromFirestore === "function") {
      try {
        for (const item of removed) await window.deleteProductFromFirestore(business.id, item.id);
      } catch (error) {
        return { ok: false, error: error.message || "Could not remove the product from shared inventory." };
      }
    }
    business.items = business.items.filter(function (item) {
      return !itemIds.includes(item.id);
    });
    removed.forEach(function (item) {
      appendAction("PRODUCT_DELETED", item.name, user);
    });
    persistState();
    return { ok: true, removed: removed };
  }

  async function createSale(cartLines) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "checkout.create"))
      return { ok: false, error: "You don't have access to checkout." };
    const business = getActiveBusiness();
    const items = business.items || [];
    const lines = [];
    for (const line of cartLines) {
      const item = items.find(function (entry) {
        return entry.id === line.id;
      });
      const qty = Number(line.quantity);
      if (!item || !Number.isInteger(qty) || qty < 1)
        return { ok: false, error: "Review the checkout quantities." };
      const available = checkoutAvailableQuantity(item);
      if (qty > available)
        return {
          ok: false,
          error:
            "Only " +
            available +
            " left of " +
            item.name +
            ".",
        };
      const unitPriceCents = Number.isInteger(item.priceCents)
        ? item.priceCents
        : Math.round(Number(item.price || 0) * 100);
      lines.push({
        item: item,
        qty: qty,
        unitPriceCents: unitPriceCents,
        subtotalCents: unitPriceCents * qty,
      });
    }
    if (!lines.length)
      return { ok: false, error: "Add a product to the checkout first." };
    const sale = {
      id: makeId(),
      businessId: business.id,
      userId: user.id,
      userName: user.name || user.username,
      role: user.role,
      timestamp: new Date().toISOString(),
      items: lines.map(function (line) {
        return {
          itemId: line.item.id,
          nameSnapshot: line.item.name,
          unitPriceSnapshot: line.unitPriceCents / 100,
          unitPriceCents: line.unitPriceCents,
          qty: line.qty,
          subtotal: line.subtotalCents / 100,
          subtotalCents: line.subtotalCents,
        };
      }),
      total:
        lines.reduce(function (sum, line) {
          return sum + line.subtotalCents;
        }, 0) / 100,
      totalCents: lines.reduce(function (sum, line) {
        return sum + line.subtotalCents;
      }, 0),
    };
    let sharedCommit = null;
    if (typeof window.commitSaleToFirestore === "function") {
      try {
        sharedCommit = await window.commitSaleToFirestore(business.id, cartLines, sale);
      } catch (error) {
        return { ok: false, error: error.message || "Checkout failed. Refresh inventory and try again." };
      }
    }
    business.items = items.map(function (item) {
      const remote = sharedCommit && sharedCommit.products.find(function (entry) { return entry.id === item.id; });
      const line = lines.find(function (entry) { return entry.item.id === item.id; });
      if (remote) return { ...item, ...remote };
      if (!line) return item;
      const updated = { ...item, quantity: Number(item.quantity) - line.qty,
        checkoutQuantity: checkoutAvailableQuantity(item) - line.qty,
        catalogListed: checkoutAvailableQuantity(item) - line.qty > 0 };
      consumeStockBatches(updated, line.qty);
      return updated;
    });
    lines.forEach(function (line) {
      recordStockMovement(line.item.id, line.qty, "OUT", user);
    });
    const committedSale = sharedCommit ? sharedCommit.sale : sale;
    business.sales = (business.sales || []).concat(committedSale);
    const checkoutHistory = appendAction(
      "CHECKOUT",
      committedSale.items
        .map(function (line) {
          return line.nameSnapshot + " × " + line.qty;
        })
        .join(", ") +
        " · " +
        moneyCents(committedSale.totalCents),
      user,
    );
    // Keep a direct link from the history row to its source sale so history
    // can recover checkout rows even if an older saved history snapshot is stale.
    const historyEntry = business.history.find(function (entry) {
      return entry.id === checkoutHistory;
    });
    if (historyEntry) historyEntry.saleId = sale.id;
    persistState();
    // Sync updated stock to Firestore.
    if (typeof window.saveProductToFirestore === "function") {
      lines.forEach(function (line) {
        const updatedItem = business.items.find(function (i) {
          return i.id === line.item.id;
        });
      if (updatedItem && !sharedCommit) {
          window.saveProductToFirestore(business.id, updatedItem).catch(function (err) {
            console.warn("Firestore stock sync failed:", err);
          });
        }
      });
    }
    return { ok: true, sale: committedSale };
  }

  async function createBusiness(name, accent, ownerUid, ownerAccount) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "business.add"))
      return { ok: false, error: "You don't have access to add businesses." };
    const cleanName = String(name || "").trim();
    if (cleanName.length < 2 || cleanName.length > 40)
      return { ok: false, error: "Business names must be 2 to 40 characters." };
    if (
      Object.values(getState().businesses).some(function (business) {
        return business.name.toLowerCase() === cleanName.toLowerCase();
      })
    )
      return { ok: false, error: "That business name is already in use." };
    const id =
      cleanName
        .toLowerCase()
        .replace(/[^a-z0-9]+/g, "-")
        .replace(/^-|-$/g, "") +
      "-" +
      makeId().slice(0, 6);
    const business = {
      id: id,
      name: cleanName,
      createdAt: new Date().toISOString(),
      accent: accent || "",
      categories: [],
      items: [],
      sales: [],
      stockMovements: [],
      history: [],
      requests: [],
      preferences: { compactCards: false, lowStockThreshold: 5 },
      ownerUid: ownerUid || (user.role === "Owner" ? (user.uid || "") : ""),
    };
    let savedRemotely = false;
    if (typeof window.saveBusinessToFirestore === "function") {
      try {
        savedRemotely = Boolean(await window.saveBusinessToFirestore(business));
      } catch (error) {
        return { ok: false, error: error.message || "Could not sync this business with staff accounts." };
      }
    }
    if (user.role === "Owner" && !user.businessIds.includes(id)) {
      const businessIds = user.businessIds.concat(id);
      if (savedRemotely && user.uid && typeof window.updateAuthAccountProfile === "function") {
        try {
          await window.updateAuthAccountProfile(user.uid, { businessIds: businessIds });
        } catch (error) {
          return { ok: false, error: error.message || "Business was created, but account access could not be synced." };
        }
      }
      if (!user.businessIds.length) {
        memoryBusinessId = id;
        try { localStorage.setItem("inventoryActiveBusiness", id); } catch (error) { persistTabFallback(); }
      }
      user.businessIds = businessIds;
    }
    if (ownerAccount) {
      if (savedRemotely && ownerUid && typeof window.updateAuthAccountProfile === "function") {
        try { await window.updateAuthAccountProfile(ownerUid, { businessIds: [id] }); }
        catch (error) { return { ok: false, error: error.message || "Business owner profile could not be linked to the new business." }; }
      }
      ownerAccount.businessIds = [id];
    }
    getState().businesses[id] = business;
    appendAction("BUSINESS_ADDED", cleanName, user, id);
    persistState();
    return { ok: true, business: business };
  }

  async function renameBusiness(businessId, name) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "business.rename"))
      return {
        ok: false,
        error: "You don't have access to rename businesses.",
      };
    const business = getState().businesses[businessId];
    const cleanName = String(name || "").trim();
    if (!business || cleanName.length < 2 || cleanName.length > 40)
      return { ok: false, error: "Business names must be 2 to 40 characters." };
    if (
      Object.values(getState().businesses).some(function (entry) {
        return (
          entry.id !== businessId &&
          entry.name.toLowerCase() === cleanName.toLowerCase()
        );
      })
    )
      return { ok: false, error: "That business name is already in use." };
    const updated = { ...business, name: cleanName };
    if (typeof window.saveBusinessToFirestore === "function") {
      try {
        await window.saveBusinessToFirestore(updated);
      } catch (error) {
        return { ok: false, error: error.message || "Could not sync the business name to staff accounts." };
      }
    }
    business.name = cleanName;
    appendAction("BUSINESS_RENAMED", cleanName, user, businessId);
    persistState();
    return { ok: true, business: business };
  }

  /*
   * Creates the Firebase Auth user behind a new account and mirrors the
   * profile (username, role, businesses) into Firestore.
   *
   * localStorage only exists on the device that creates the account, so
   * without this a sign-in on another device would authenticate against
   * Firebase but find nobody to open a session for.
   *
   * Creation happens on a secondary Firebase app (see firebase.js) so the
   * owner/admin who is creating the account keeps their own session.
   *
   * Returns { ok: true } when the account is ready (also when Firebase is
   * not configured, which keeps the app usable as a local-only demo), or
   * { ok: false, error } when Firebase rejected the request.
   */
  async function provisionAuthAccount(profile) {
    if (typeof window.createAuthAccount !== "function") return { ok: true };
    // Demo accounts use the browser repository. Avoid creating orphan Firebase
    // Auth users when there is no signed-in team account to authorize a profile.
    if (!window.auth?.currentUser) return { ok: true };

    let creator;
    if (typeof window.getAuthAccountProfile === "function") {
      try { creator = await window.getAuthAccountProfile(window.auth.currentUser.uid); }
      catch (error) { return { ok: false, error: "Could not verify the signed-in Firebase account." }; }
      if (!creator || !["Admin", "Owner"].includes(creator.role)) {
        return { ok: false, error: "Sign in with an authorized Town Mart account before creating shared accounts." };
      }
      if (creator.role === "Owner" && (
        !["Staff", "Manager"].includes(profile.role) ||
        !(profile.businessIds || []).length ||
        (profile.businessIds || []).some(function (id) { return !(creator.businessIds || []).includes(id); })
      )) return { ok: false, error: "Business Owners can create Staff or Manager accounts for their own businesses only." };
    }
    if (creator?.role === "Admin") {
      try {
        const existingEmail = typeof window.findAuthAccountProfile === "function"
          ? await window.findAuthAccountProfile(profile.email)
          : null;
        const existingUsername = typeof window.findAuthAccountProfileByUsername === "function"
          ? await window.findAuthAccountProfileByUsername(profile.username)
          : null;
        if (existingEmail || existingUsername) {
          return { ok: false, error: existingEmail ? "That email address is already registered." : "That username is already in use." };
        }
      } catch (error) {
        return { ok: false, error: "Could not check existing cloud accounts. Refresh the account list and try again." };
      }
    }

    let created;
    try {
      created = await window.createAuthAccount(profile.email, profile.password);
    } catch (error) {
      // If the Auth user already exists (e.g. created before Firestore was
      // set up), try to sign in to recover its UID and create the profile.
      if (
        creator?.role === "Admin" && error &&
        error.code === "auth/email-already-in-use" &&
        typeof window.signInAuthAccount === "function"
      ) {
        try {
          created = await window.signInAuthAccount(profile.email, profile.password);
        } catch (signInError) {
          return { ok: false, error: describeAuthError(error) };
        }
      } else {
        return { ok: false, error: describeAuthError(error) };
      }
    }

    if (typeof window.saveAuthAccountProfile === "function") {
      try {
        await window.saveAuthAccountProfile({ ...profile, uid: created.uid });
      } catch (error) {
        console.warn(
          "Firebase Auth user created, but the account profile could not be saved to Firestore:",
          error
        );
        return {
          ok: false,
          error: "The sign-in account was created, but its shared profile could not be saved. Try creating the account again to finish syncing it.",
        };
      }
    }
    return { ok: true, uid: created.uid };
  }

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
        return "Firestore denied this account write. Deploy firestore.rules and sign in with an authorized Team Admin or Business Owner account.";
      default:
        console.warn("Firebase account error:", error);
        return "Firebase could not create the account: " +
          ((error && error.message) || "unknown error");
    }
  }

  async function createStaffAccount(account) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "account.create"))
      return { ok: false, error: "You don't have access to create accounts." };
    // Team Admin accounts can only be created from the Team Panel.
    if (account.role === "Admin" || account.role === "Owner" && user.role !== "Admin")
      return {
        ok: false,
        error: "Team Admin accounts must be created from the Team Panel.",
      };
    const state = getState();
    if (!/^[^\s]{3,20}$/.test(String(account.username || "")))
      return {
        ok: false,
        error: "Username must be 3 to 20 characters with no spaces.",
      };
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(String(account.email || "")))
      return { ok: false, error: "Enter a valid email address." };
    if (String(account.password || "").length < 8)
      return { ok: false, error: "Password must be at least 8 characters." };
    if (!String(account.name || "").trim())
      return { ok: false, error: "Enter the staff member's name." };
    if (
      state.users.some(function (entry) {
        return (
          (entry.username || "").toLowerCase() ===
          account.username.toLowerCase()
        );
      })
    )
      return { ok: false, error: "That username is already in use." };
    if (
      state.users.some(function (entry) {
        return (
          (entry.email || "").toLowerCase() === account.email.toLowerCase()
        );
      })
    )
      return { ok: false, error: "That email address is already in use." };
    if (user.role === "Owner" && (account.businessIds || []).some(function (id) {
      return !(user.businessIds || []).includes(id);
    })) return { ok: false, error: "You can only assign staff to your own businesses." };
    if (
      (account.role !== "Owner" && !account.businessIds.length) ||
      account.businessIds.some(function (id) {
        return !state.businesses[id];
      })
    )
      return {
        ok: false,
        error: "Assign this staff account to at least one business.",
      };
    const saved = {
      ...account,
      ownerUids: Array.from(new Set((account.businessIds || []).map(function (id) { return state.businesses[id]?.ownerUid || (user.role === "Owner" && (user.businessIds || []).includes(id) ? user.uid : ""); }).filter(Boolean))),
      name: account.name.trim(),
      id: makeId(),
      role: ["Manager", "Owner"].includes(account.role) ? account.role : "Staff",
      active: true,
    };
    const provisioned = await provisionAuthAccount(saved);
    if (!provisioned.ok) return { ok: false, error: provisioned.error };
    saved.uid = provisioned.uid || "";
    getState().users.push(saved);
    appendAction("ACCOUNT_CREATED", saved.username + " · " + saved.role, user);
    persistState();
    return { ok: true, account: saved };
  }

  async function setAccountActive(accountId, active) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "account.manage"))
      return { ok: false, error: "You don't have access to manage accounts." };
    const manageableRoles = user.role === "Admin" ? ["Owner", "Staff", "Manager"] : ["Staff", "Manager"];
    const account = getState().users.find(function (entry) {
      return entry.id === accountId && manageableRoles.includes(entry.role);
    });
    if (!account) return { ok: false, error: "Account could not be found." };
    if (user.role === "Owner" && (!(account.businessIds || []).length || !(account.businessIds || []).every(function (id) { return (user.businessIds || []).includes(id); })))
      return { ok: false, error: "You can only manage staff assigned to your own businesses." };
    if (account.uid && typeof window.updateAuthAccountProfile === "function") {
      try {
        await window.updateAuthAccountProfile(account.uid, { active: Boolean(active) });
      } catch (error) {
        return { ok: false, error: error.message || "Could not sync the account status." };
      }
    }
    account.active = Boolean(active);
    appendAction(
      active ? "ACCOUNT_ENABLED" : "ACCOUNT_DISABLED",
      account.username,
      user,
    );
    persistState();
    return { ok: true, account: account };
  }

  function resetStaffPassword(accountId, password) {
    const user = getCurrentUser();
    if (!user || !can(user.role, "account.manage"))
      return { ok: false, error: "You don't have access to reset passwords." };
    if (String(password || "").length < 8)
      return { ok: false, error: "Password must be at least 8 characters." };
    const account = getState().users.find(function (entry) {
      return entry.id === accountId && ["Staff", "Manager"].includes(entry.role);
    });
    if (!account) return { ok: false, error: "Staff account could not be found." };
    if (user.role === "Owner" && (!(account.businessIds || []).length || !(account.businessIds || []).every(function (id) { return (user.businessIds || []).includes(id); })))
      return { ok: false, error: "You can only reset passwords for staff assigned to your own businesses." };
    account.password = password;
    appendAction("PASSWORD_RESET", account.username, user);
    persistState();
    return { ok: true };
  }

  /*
   * Team Panel: a separate area for creating and maintaining Team Admin and
   * customer accounts. Access requires the signed-in Team Admin role.
   */
  function ownerUnlocked() {
    const config = window.INVENTORY_OWNER_CONFIG || {};
    const localDemo = ["localhost", "127.0.0.1", "::1"].includes(location.hostname);
    if (!config.apiBaseUrl && !localDemo) return false;
    const maxAge = (Number(config.unlockMinutes) || 30) * 60 * 1000;
    try {
      const unlockedAt = Number(sessionStorage.getItem(ownerUnlockKey) || 0);
      return unlockedAt > 0 && Date.now() - unlockedAt < maxAge;
    } catch (error) {
      return memoryOwnerUnlocked > 0 && Date.now() - memoryOwnerUnlocked < maxAge;
    }
  }

  function markOwnerUnlocked() {
    memoryOwnerUnlocked = Date.now();
    try { sessionStorage.setItem(ownerUnlockKey, String(memoryOwnerUnlocked)); } catch (error) { /* use the in-memory fallback */ }
  }

  function lockOwnerConsole() {
    memoryOwnerUnlocked = 0;
    try { sessionStorage.removeItem(ownerUnlockKey); } catch (error) { /* use the in-memory fallback */ }
  }

  function ownerActor() {
    return getCurrentUser() || { id: "team", name: "Town Mart Team", role: "Admin" };
  }

  function findAdminAccount(accountId) {
    return getState().users.find(function (entry) {
      return (entry.id === accountId || entry.uid === accountId) && entry.role === "Admin";
    });
  }

  async function createAdminAccount(account) {
    if (!ownerUnlocked())
      return { ok: false, error: "Sign in with a Team Admin account to use the Team Panel." };
    const state = getState();
    const username = String(account.username || "").trim();
    const name = String(account.name || "").trim();
    const email = String(account.email || "").trim();
    if (!/^[^\s]{3,20}$/.test(username))
      return {
        ok: false,
        error: "Username must be 3 to 20 characters with no spaces.",
      };
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))
      return { ok: false, error: "Enter a valid email address." };
    if (String(account.password || "").length < 8)
      return { ok: false, error: "Password must be at least 8 characters." };
    if (!name) return { ok: false, error: "Enter the admin's name." };
    if (
      state.users.some(function (entry) {
        return (
          (entry.username || "").toLowerCase() === username.toLowerCase()
        );
      })
    )
      return { ok: false, error: "That username is already in use." };
    if (
      state.users.some(function (entry) {
        return (entry.email || "").toLowerCase() === email.toLowerCase();
      })
    )
      return { ok: false, error: "That email address is already in use." };
    const saved = {
      ...account,
      username: username,
      name: name,
      email: email,
      // Team Admins have workspace-wide access and are not assigned to a
      // customer business. Business Owners manage their own businessIds.
      businessIds: [],
      id: makeId(),
      role: "Admin",
      active: true,
    };
    const provisioned = await provisionAuthAccount(saved);
    if (!provisioned.ok) return { ok: false, error: provisioned.error };
    saved.uid = provisioned.uid || "";
    getState().users.push(saved);
    appendAction(
      "ADMIN_CREATED",
      saved.username + " · Admin",
      ownerActor(),
      undefined
    );
    persistState();
    return { ok: true, account: saved };
  }

  async function ownerSetAdminActive(accountId, active) {
    if (!ownerUnlocked())
      return { ok: false, error: "Sign in with a Team Admin account to use the Team Panel." };
    const account = findAdminAccount(accountId);
    const remoteAccount = account || { id: accountId, uid: accountId, role: "Admin" };
    if (!active) {
      let activeCount = getState().users.filter(function (entry) { return entry.role === "Admin" && entry.active !== false; }).length;
      if (window.auth?.currentUser && typeof window.listAdminAccounts === "function") {
        try { activeCount = (await window.listAdminAccounts()).filter(function (entry) { return entry.active !== false; }).length; }
        catch (error) { return { ok: false, error: "Could not verify the active Team Admin count." }; }
      }
      if (activeCount <= 1)
        return {
          ok: false,
          error: "At least one active admin account is required.",
        };
    }
    if (!account && typeof window.updateAuthAccountProfile === "function") {
      try { await window.updateAuthAccountProfile(remoteAccount.uid, { active: Boolean(active) }); }
      catch (error) { return { ok: false, error: error.message || "Could not sync the admin status." }; }
      return { ok: true, account: { ...remoteAccount, active: Boolean(active) } };
    }
    if (!account) return { ok: false, error: "Admin account not found." };
    if (account.uid && typeof window.updateAuthAccountProfile === "function") {
      try { await window.updateAuthAccountProfile(account.uid, { active: Boolean(active) }); }
      catch (error) { return { ok: false, error: error.message || "Could not sync the admin status." }; }
    }
    account.active = Boolean(active);
    appendAction(
      active ? "ADMIN_ENABLED" : "ADMIN_DISABLED",
      account.username,
      ownerActor(),
      (account.businessIds || [])[0]
    );
    persistState();
    return { ok: true, account: account };
  }

  function ownerResetAdminPassword(accountId, password) {
    if (!ownerUnlocked())
      return { ok: false, error: "Sign in with a Team Admin account to use the Team Panel." };
    if (String(password || "").length < 8)
      return { ok: false, error: "Password must be at least 8 characters." };
    const account = findAdminAccount(accountId);
    if (!account) return { ok: false, error: "Admin account not found." };
    account.password = password;
    appendAction(
      "ADMIN_PASSWORD_RESET",
      account.username,
      ownerActor(),
      (account.businessIds || [])[0]
    );
    persistState();
    return { ok: true };
  }

  function moneyCents(cents) {
    return new Intl.NumberFormat("en-PH", {
      style: "currency",
      currency: "PHP",
      minimumFractionDigits: 2,
    }).format(Number(cents || 0) / 100);
  }

  function formatDateManila(value) {
    return new Intl.DateTimeFormat("en-US", {
      timeZone: "Asia/Manila",
      month: "short",
      day: "numeric",
      year: "numeric",
      hour: "numeric",
      minute: "2-digit",
    }).format(new Date(value));
  }

  function read(key, fallback) {
    const state = getState();
    const business = getActiveBusiness();
    const user = getCurrentUser();
    const businessScopedKeys = [
      keys.inventory,
      keys.history,
      keys.sales,
      keys.preferences,
      "townMartInventory",
      "townMartHistory",
      "townMartSales",
      "townMartRequests",
    ];
    if (
      businessScopedKeys.includes(key) &&
      (!user || (user.role !== "Admin" && !(user.businessIds || []).includes(business.id)))
    )
      return fallback;
    if (key === keys.accounts && (!user || !can(user.role, "account.manage")))
      return fallback;
    if (key === keys.inventory) return business.items || fallback;
    if (key === keys.history) return business.history || fallback;
    if (key === keys.sales) return business.sales || fallback;
    if (key === keys.preferences) return business.preferences || fallback;
    if (key === keys.accounts) {
      const currentUser = getCurrentUser();
      return state.users.filter(function (account) {
        if (!["Staff", "Manager"].includes(account.role)) return false;
        if (currentUser?.role === "Admin") return true;
        const owned = currentUser?.businessIds || [];
        return owned.length > 0 && (account.businessIds || []).length > 0 &&
          (account.businessIds || []).every(function (id) { return owned.includes(id); });
      });
    }
    if (key === "townMartSales") return business.sales || fallback;
    if (key === "townMartInventory") return business.items || fallback;
    if (key === "townMartHistory") return business.history || fallback;
    if (key === keys.profile) return state.profile || fallback;
    if (key === "townMartRequests") return business.requests || fallback;
    return fallback;
  }

  function write(key, value) {
    const state = getState();
    const business = getActiveBusiness();
    const user = getCurrentUser();
    if (
      [
        keys.inventory,
        keys.history,
        keys.sales,
        keys.preferences,
        "townMartInventory",
        "townMartHistory",
        "townMartSales",
      ].includes(key) &&
      (!user || (user.role !== "Admin" && !(user.businessIds || []).includes(business.id)))
    )
      return false;
    if (
      key === "townMartRequests" &&
      (!user || (!can(user.role, "request.create") && user.role !== "Admin"))
    )
      return false;
    if (key === keys.accounts && (!user || !can(user.role, "account.manage")))
      return false;
    if (key === keys.inventory || key === "townMartInventory")
      business.items = value;
    else if (key === keys.history || key === "townMartHistory")
      business.history = value;
    else if (key === keys.sales || key === "townMartSales")
      business.sales = value;
    else if (key === keys.preferences) business.preferences = value;
    else if (key === keys.accounts) {
      // Preserve Team Admin accounts created by the Team Panel.
      const admins = state.users.filter(function (entry) {
        return ["Admin", "Owner"].includes(entry.role);
      });
      state.users = admins.concat(value);
    } else if (key === keys.profile) state.profile = value;
    else if (key === "townMartRequests") business.requests = value;
    else return false;
    return persistState();
  }

  function notify(message) {
    const toast = document.getElementById("appToast");
    if (!toast) return;
    toast.textContent = message;
    toast.classList.add("show");
    window.clearTimeout(notify.timer);
    notify.timer = window.setTimeout(function () {
      toast.classList.remove("show");
    }, 2600);
  }

  function appendAction(action, details, user, businessId) {
    const actor = user || getCurrentUser() || window.INVENTORY_MOCK_DATA.admin;
    const business =
      getState().businesses[businessId || activeBusinessId()] ||
      getActiveBusiness();
    business.history = business.history || [];
    const entry = {
      id: makeId(),
      businessId: business.id,
      userId: actor.id,
      userName: actor.name || actor.username,
      role: actor.role,
      action: action,
      details: details,
      timestamp: new Date().toISOString(),
    };
    business.history.unshift(entry);
    persistState();
    if (typeof window.saveHistoryToFirestore === "function") {
      window.saveHistoryToFirestore(business.id, entry).catch(function (error) {
        console.warn("Could not sync the activity entry across accounts:", error);
      });
    }
    return entry.id;
  }

  function initOwner() {
    const ownerTheme = document.getElementById("ownerThemeModeInput");
    if (ownerTheme) {
      ownerTheme.value = document.documentElement.dataset.theme || "light";
      ownerTheme.addEventListener("change", function () { setAppearance(ownerTheme.value); });
    }
    const gate = document.getElementById("ownerGate");
    const consoleSection = document.getElementById("ownerConsole");
    if (!gate || !consoleSection) return;
    const unlockForm = document.getElementById("ownerUnlockForm");
    const codeInput = document.getElementById("ownerAccessCode");
    const gateError = document.getElementById("ownerGateError");
    const unlockButton = document.getElementById("ownerUnlockButton");
    const config = window.INVENTORY_OWNER_CONFIG || {};
    const adminForm = document.getElementById("ownerAdminForm");
    const adminError = document.getElementById("ownerAdminError");
    const saveButton = document.getElementById("ownerSaveAdminButton");
    const adminList = document.getElementById("ownerAdminList");
    const adminEmpty = document.getElementById("ownerAdminEmpty");
    const success = document.getElementById("ownerSuccessMessage");
    const managedForm = document.getElementById("teamBusinessOwnerForm");
    const managedError = document.getElementById("teamOwnerError");
    let managedAccountsCache = [];
    let managedAccountsLoaded = false;
    let failedAttempts = 0;
    let lockedUntil = 0;
    function setUnlocked(unlocked) {
      gate.hidden = unlocked;
      consoleSection.hidden = !unlocked;
      if (unlocked) {
        markOwnerUnlocked();
        renderOwnerAdmins();
        renderManagedOwners();
      }
    }

    unlockForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (Date.now() < lockedUntil) {
        gateError.textContent = "Too many attempts. Try again in " + Math.ceil((lockedUntil - Date.now()) / 1000) + " seconds.";
        gateError.hidden = false;
        return;
      }
      unlockButton.disabled = true;
      gateError.hidden = true;
      try {
        if (config.apiBaseUrl) {
          const response = await fetch(String(config.apiBaseUrl).replace(/\/$/, "") + "/api/owner/login", {
            method: "POST",
            headers: { "content-type": "application/json" },
            body: JSON.stringify({ accessCode: codeInput.value }),
          });
          const result = await response.json();
          if (!response.ok) throw new Error(result.error || "Could not unlock the Admin Panel.");
          sessionStorage.setItem("inventoryOwnerApiToken", result.token || "");
        } else if (!["localhost", "127.0.0.1", "::1"].includes(location.hostname)) {
          throw new Error("Secure code verification is not configured. Set apiBaseUrl and OWNER_ACCESS_CODE on the Admin API.");
        } else if (!config.accessCode || codeInput.value !== String(config.accessCode)) {
          throw new Error("Incorrect Admin Panel access code.");
        }
        failedAttempts = 0;
        codeInput.value = "";
        gateError.hidden = true;
        setUnlocked(true);
      } catch (error) {
        failedAttempts++;
        gateError.textContent = error.message || "Could not unlock the Admin Panel.";
        if (failedAttempts >= 5) {
          failedAttempts = 0;
          lockedUntil = Date.now() + 60000;
          gateError.textContent = "Too many attempts. Locked for 60 seconds.";
        }
        gateError.hidden = false;
        codeInput.select();
      } finally { unlockButton.disabled = false; }
    });
    document.getElementById("ownerLockButton")?.addEventListener("click", async function () {
      const token = sessionStorage.getItem("inventoryOwnerApiToken") || "";
      if (config.apiBaseUrl && token) {
        try { await fetch(String(config.apiBaseUrl).replace(/\/$/, "") + "/api/owner/logout", { method: "POST", headers: { authorization: "Bearer " + token } }); } catch (error) { /* server session expires automatically */ }
      }
      lockOwnerConsole();
      try { sessionStorage.removeItem("inventoryOwnerApiToken"); } catch (error) { /* token expires on the server too */ }
      setUnlocked(false);
      showSuccess("");
      codeInput.focus();
    });

    const views = ["ownerRegistrationView", "ownerMonitoringView", "ownerTeamView"];
    const tabs = ["ownerRegistrationTab", "ownerMonitoringTab", "ownerTeamTab"];
    function showOwnerView(viewId) {
      views.forEach(function (id) { const view = document.getElementById(id); if (view) view.hidden = id !== viewId; });
      tabs.forEach(function (id) {
        const tab = document.getElementById(id);
        if (!tab) return;
        const selected = tab.getAttribute("aria-controls") === viewId;
        tab.classList.toggle("active", selected);
        tab.setAttribute("aria-selected", String(selected));
      });
      if (viewId === "ownerMonitoringView") renderManagedOwners();
      try { sessionStorage.setItem("inventoryOwnerActiveView", viewId); } catch (error) { /* optional */ }
    }
    tabs.forEach(function (id) {
      document.getElementById(id)?.addEventListener("click", function () { showOwnerView(this.getAttribute("aria-controls")); });
    });
    document.getElementById("monitorSearch")?.addEventListener("input", renderManagedOwners);
    document.getElementById("monitorFilter")?.addEventListener("change", renderManagedOwners);

    async function renderOwnerAdmins() {
      const admins = getState().users.filter(function (entry) { return entry.role === "Admin"; });
      if (window.auth?.currentUser && typeof window.listManagedAccounts === "function") {
        try {
          const remote = await window.listManagedAccounts();
          remote.filter(function (entry) { return entry.role === "Admin"; }).forEach(function (entry) {
            const local = admins.find(function (item) { return item.uid === entry.uid || item.id === entry.uid; });
            if (local) Object.assign(local, entry);
            else admins.push({ ...entry, id: entry.uid });
          });
        } catch (error) { adminError.textContent = error.message || "Could not load Admin accounts from Firestore."; adminError.hidden = false; }
      }
      adminList.replaceChildren();
      adminEmpty.hidden = admins.length > 0;
      admins.forEach(function (account) {
        const row = document.createElement("article");
        row.className = "owner-admin-row";
        const identity = document.createElement("div");
        identity.className = "owner-admin-identity";
        const name = document.createElement("strong");
        name.textContent = account.name;
        const username = document.createElement("small");
        username.textContent = "@" + (account.username || "");
        const email = document.createElement("small");
        email.textContent = account.email || "";
        identity.append(name, username, email);

        const state = document.createElement("span");
        state.className =
          "account-role" + (account.active === false ? " is-disabled" : "");
        state.textContent = account.active === false ? "Disabled" : "Active";

        const wasActive = account.active !== false;
        const stateButton = document.createElement("button");
        stateButton.type = "button";
        stateButton.className = "button button-soft";
        stateButton.textContent = wasActive ? "Disable" : "Enable";
        stateButton.addEventListener("click", async function () {
          stateButton.disabled = true;
          const result = await ownerSetAdminActive(account.id, !wasActive);
          stateButton.disabled = false;
          if (!result.ok) {
            adminError.textContent = result.error;
            adminError.hidden = false;
            return;
          }
          adminError.hidden = true;
          renderOwnerAdmins();
          showSuccess(wasActive ? "Admin disabled." : "Admin enabled.");
        });

        const resetButton = document.createElement("button");
        resetButton.type = "button";
        resetButton.className = "button button-soft";
        resetButton.textContent = account.uid ? "Send reset email" : "Reset password";
        resetButton.addEventListener("click", function () {
          if (account.uid && typeof window.sendAccountPasswordReset === "function") {
            resetButton.disabled = true;
            window.sendAccountPasswordReset(account.email).then(function () {
              showSuccess("Password reset email sent to " + account.email + ".");
            }).catch(function (error) {
              adminError.textContent = error.message || "Could not send a password reset email.";
              adminError.hidden = false;
            }).finally(function () { resetButton.disabled = false; });
            return;
          }
          const nextPassword = window.prompt(
            "Enter a new admin password (at least 8 characters):"
          );
          if (nextPassword === null) return;
          const result = ownerResetAdminPassword(account.id, nextPassword);
          if (!result.ok) {
            adminError.textContent = result.error;
            adminError.hidden = false;
            return;
          }
          adminError.hidden = true;
          showSuccess("Admin password reset.");
        });

        const actions = document.createElement("div");
        actions.className = "owner-admin-actions";
        actions.append(stateButton, resetButton);
        row.append(identity, state, actions);
        adminList.appendChild(row);
      });
    }

    async function renderManagedOwners(forceRefresh) {
      const list = document.getElementById("businessOwnerList");
      const empty = document.getElementById("businessOwnerEmpty");
      const notice = document.getElementById("teamAccountNotice");
      if (!list || !empty) return;
      let accounts = getState().users.slice();
      if (window.auth?.currentUser && typeof window.listManagedAccounts === "function" && (!managedAccountsLoaded || forceRefresh)) {
        try {
          const remote = await window.listManagedAccounts();
          managedAccountsCache = remote;
          managedAccountsLoaded = true;
          if (typeof window.listBusinessesFromFirestore === "function") {
            const businesses = await window.listBusinessesFromFirestore();
            businesses.forEach(function (business) {
              const current = getState().businesses[business.id];
              if (current) current.name = business.name || current.name;
              else getState().businesses[business.id] = { id: business.id, name: business.name || business.id };
            });
          }
          if (notice) notice.textContent = "Shared account register loaded from Firebase.";
        } catch (error) {
          if (notice) notice.textContent = "Cloud account list could not be loaded: " + (error.message || "check Firestore access");
        }
      } else if (notice && managedAccountsLoaded) {
        notice.textContent = "Shared account register loaded from Firebase.";
      } else if (notice) {
        notice.textContent = "Showing accounts saved on this device. Sign in with a Firebase Team Admin account to load the shared account register.";
      }
      if (managedAccountsLoaded) {
        managedAccountsCache.forEach(function (entry) {
          const local = accounts.find(function (item) { return item.uid === entry.uid || item.id === entry.uid; });
          if (local) Object.assign(local, entry);
          else accounts.push({ ...entry, id: entry.uid });
        });
      }
      managedAccountsCache = accounts;
      const dateValue = function (value) {
        if (!value) return null;
        if (typeof value.toDate === "function") return value.toDate();
        const date = new Date(value);
        return Number.isNaN(date.getTime()) ? null : date;
      };
      const activityAgeDays = function (account) {
        const last = dateValue(account.lastActiveAt);
        return last ? (Date.now() - last.getTime()) / 86400000 : null;
      };
      const inactiveWeek = accounts.filter(function (account) { const days = activityAgeDays(account); return days !== null && days >= 7; }).length;
      const inactiveFortnight = accounts.filter(function (account) { const days = activityAgeDays(account); return days !== null && days >= 14; }).length;
      document.getElementById("monitorTotalCount").textContent = String(accounts.length);
      document.getElementById("monitorInactiveWeekCount").textContent = String(inactiveWeek);
      document.getElementById("monitorInactiveFortnightCount").textContent = String(inactiveFortnight);
      document.getElementById("monitorNeverCount").textContent = String(accounts.filter(function (account) { return !account.lastActiveAt; }).length);
      const search = (document.getElementById("monitorSearch")?.value || "").trim().toLowerCase();
      const filter = document.getElementById("monitorFilter")?.value || "all";
      const visible = accounts.filter(function (account) {
        const days = activityAgeDays(account);
        const text = [account.name, account.username, account.email, account.role].join(" ").toLowerCase();
        if (search && !text.includes(search)) return false;
        if (filter === "week" && !(days !== null && days >= 7)) return false;
        if (filter === "fortnight" && !(days !== null && days >= 14)) return false;
        if (filter === "never" && days !== null) return false;
        return true;
      });
      list.replaceChildren();
      empty.hidden = visible.length > 0;
      visible.sort(function (a, b) { return String(a.name || a.username).localeCompare(String(b.name || b.username)); }).forEach(function (account) {
        const row = document.createElement("tr");
        const identity = document.createElement("td");
        const name = document.createElement("strong");
        name.textContent = account.name || account.username || "Unnamed account";
        const meta = document.createElement("small");
        meta.textContent = "@" + (account.username || "") + " · " + (account.email || "");
        identity.append(name, meta);
        const role = document.createElement("td");
        role.textContent = account.role || "Account";
        const accessCell = document.createElement("td");
        const businesses = (account.businessIds || []).map(function (id) { return getState().businesses[id]?.name || id; });
        accessCell.textContent = account.role === "Admin" ? "All businesses" : (businesses.join(", ") || "No business linked");
        const lastCell = document.createElement("td");
        const lastActive = dateValue(account.lastActiveAt);
        const lastText = document.createElement("span");
        const days = activityAgeDays(account);
        lastText.textContent = lastActive
          ? new Intl.DateTimeFormat("en-PH", { dateStyle: "medium", timeStyle: "short" }).format(lastActive)
          : "No sign-in recorded";
        const relative = document.createElement("small");
        const created = dateValue(account.createdAt);
        const createdDays = created ? Math.floor((Date.now() - created.getTime()) / 86400000) : null;
        relative.textContent = days === null
          ? (createdDays === null ? "No activity recorded" : "Never signed in · account " + createdDays + " days old")
          : days < 1 ? "Active in the last day" : Math.floor(days) + " days ago";
        lastCell.append(lastText, relative);
        const status = document.createElement("td");
        const pill = document.createElement("span");
        const inactive = days !== null && days >= 7;
        pill.className = "account-role" + (account.active === false ? " is-disabled" : inactive ? " is-inactive" : "");
        pill.textContent = account.active === false ? "Disabled" : inactive ? (days >= 14 ? "Inactive 14+ days" : "Inactive 7+ days") : "Active";
        status.appendChild(pill);
        row.append(identity, role, accessCell, lastCell, status);
        list.appendChild(row);
      });
    }

    managedForm?.addEventListener("submit", async function (event) {
      event.preventDefault();
      const button = document.getElementById("teamOwnerCreateButton");
      if (button.disabled) return;
      const password = document.getElementById("teamOwnerPassword").value;
      const confirm = document.getElementById("teamOwnerConfirmPassword").value;
      const businessName = document.getElementById("teamOwnerBusinessName").value.trim();
      managedError.hidden = true;
      managedError.textContent = "";
      if (password !== confirm) managedError.textContent = "Passwords do not match.";
      else if (businessName.length < 2 || businessName.length > 40) managedError.textContent = "Business names must be 2 to 40 characters.";
      else if (Object.values(getState().businesses).some(function (business) { return business.name.toLowerCase() === businessName.toLowerCase(); })) managedError.textContent = "That business name is already in use.";
      if (managedError.textContent) { managedError.hidden = false; return; }
      const name = document.getElementById("teamOwnerName").value.trim();
      const username = document.getElementById("teamOwnerUsername").value.trim();
      const email = document.getElementById("teamOwnerEmail").value.trim().toLowerCase();
      if (!/^[^\s]{3,20}$/.test(username)) managedError.textContent = "Username must be 3 to 20 characters with no spaces.";
      else if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) managedError.textContent = "Enter a valid email address.";
      else if (!name) managedError.textContent = "Enter the business owner's name.";
      else if (password.length < 8) managedError.textContent = "Password must be at least 8 characters.";
      else if (password !== confirm) managedError.textContent = "Passwords do not match.";
      else if (managedAccountsCache.some(function (account) { return String(account.username || "").toLowerCase() === username.toLowerCase(); })) managedError.textContent = "That username is already in use.";
      else if (managedAccountsCache.some(function (account) { return String(account.email || "").toLowerCase() === email; })) managedError.textContent = "That email address is already in use.";
      if (managedError.textContent) { managedError.hidden = false; return; }
      button.disabled = true;
      try {
        const account = {
          id: makeId(),
          username: username,
          name: name,
          email: email,
          password: password,
          role: "Owner",
          active: true,
          createdAt: new Date().toISOString(),
          businessIds: [],
          lastActiveAt: null,
        };
        const provisioned = await provisionAuthAccount(account);
        if (!provisioned.ok) throw new Error(provisioned.error);
        account.uid = provisioned.uid || "";
        const businessId = businessName.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") + "-" + makeId().slice(0, 6);
        const business = {
          id: businessId,
          name: businessName,
          createdAt: new Date().toISOString(),
          accent: "",
          categories: [],
          items: [],
          sales: [],
          stockMovements: [],
          history: [],
          requests: [],
          preferences: { compactCards: false, lowStockThreshold: 5 },
          ownerUid: account.uid,
        };
        if (account.uid && window.auth?.currentUser) {
          await window.saveBusinessToFirestore(business);
          await window.updateAuthAccountProfile(account.uid, { businessIds: [businessId] });
        }
        account.businessIds = [businessId];
        getState().users.push(account);
        getState().businesses[businessId] = business;
        appendAction("ACCOUNT_CREATED", username + " · Business Owner", ownerActor(), businessId);
        persistState();
        managedForm.reset();
        managedError.hidden = true;
        showSuccess(account.uid ? "Business Owner account and first business created." : "Business Owner account created in this browser demo.");
        managedAccountsLoaded = false;
        await renderManagedOwners(true);
      } catch (error) {
        managedError.textContent = error.message || "Could not create the Business Owner account.";
        managedError.hidden = false;
      } finally { button.disabled = false; }
    });
    document.getElementById("refreshManagedAccounts")?.addEventListener("click", async function () {
      await Promise.all([renderOwnerAdmins(), renderManagedOwners(true)]);
    });

    function showSuccess(message) {
      success.textContent = message;
      success.hidden = !message;
    }

    document
      .getElementById("ownerShowPassword")
      .addEventListener("change", function () {
        const type = this.checked ? "text" : "password";
        document.getElementById("ownerPasswordInput").type = type;
        document.getElementById("ownerConfirmPasswordInput").type = type;
      });

    document
      .getElementById("ownerGeneratePassword")
      .addEventListener("click", function () {
        const value = "Admin-" + Math.random().toString(36).slice(2, 10) + "!";
        document.getElementById("ownerPasswordInput").value = value;
        document.getElementById("ownerConfirmPasswordInput").value = value;
      });

    adminForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (saveButton.disabled) return;
      saveButton.disabled = true;
      adminError.hidden = true;
      showSuccess("");
      const password = document.getElementById("ownerPasswordInput").value;
      const confirm = document.getElementById("ownerConfirmPasswordInput")
        .value;
      if (password !== confirm) {
        adminError.textContent = "Passwords do not match.";
        adminError.hidden = false;
        saveButton.disabled = false;
        return;
      }
      const result = await createAdminAccount({
        name: document.getElementById("ownerNameInput").value,
        username: document.getElementById("ownerUsernameInput").value,
        email: document.getElementById("ownerEmailInput").value,
        password: password,
        businessIds: [],
      });
      saveButton.disabled = false;
      if (!result.ok) {
        adminError.textContent = result.error;
        adminError.hidden = false;
        return;
      }
      adminForm.reset();
      document.getElementById("ownerPasswordInput").type = "password";
      document.getElementById("ownerConfirmPasswordInput").type = "password";
      renderOwnerAdmins();
      showSuccess(result.account.uid
        ? "Admin account created and saved to the shared account database: @" + result.account.username
        : "Admin demo account created on this browser: @" + result.account.username + ". Sign in with Firebase as a Team Admin to create a cloud account.");
    });

    showOwnerView(sessionStorage.getItem("inventoryOwnerActiveView") || "ownerRegistrationView");
    if (ownerUnlocked() && config.apiBaseUrl) {
      const token = sessionStorage.getItem("inventoryOwnerApiToken") || "";
      if (!token) setUnlocked(false);
      else fetch(String(config.apiBaseUrl).replace(/\/$/, "") + "/api/owner/me", { headers: { authorization: "Bearer " + token } })
        .then(function (response) { if (!response.ok) throw new Error("Expired Admin Panel session"); return response.json(); })
        .then(function () { setUnlocked(true); })
        .catch(function () { lockOwnerConsole(); sessionStorage.removeItem("inventoryOwnerApiToken"); setUnlocked(false); });
    } else {
      setUnlocked(ownerUnlocked());
    }
  }

  function initLogin() {
    const form = document.getElementById("loginForm");
    if (!form) return;
    const username = document.getElementById("loginEmail");
    const password = document.getElementById("loginPassword");
    const show = document.getElementById("loginShowPassword");
    const error = document.getElementById("loginError");
    const submit = document.getElementById("loginSubmitButton");
    const submitLabel = document.getElementById("loginSubmitLabel");
    const adminMode = document.getElementById("adminLoginModeButton");
    const staffMode = document.getElementById("staffLoginModeButton");
    const teamPortal = document.body.dataset.loginPortal === "team";
    let loginRole = teamPortal ? "Admin" : "Owner";
    function setLoginRole(role) {
      loginRole = role;
      const isStaff = role === "Staff";
      const isOwner = role === "Owner";
      const ownerMode = document.getElementById("ownerLoginModeButton");
      adminMode?.classList.toggle("active", role === "Admin");
      staffMode?.classList.toggle("active", isStaff);
      if (ownerMode) { ownerMode.classList.toggle("active", isOwner); ownerMode.setAttribute("aria-pressed", String(isOwner)); }
      adminMode?.setAttribute("aria-pressed", String(role === "Admin"));
      staffMode?.setAttribute("aria-pressed", String(isStaff));
      document.getElementById("loginHeading").textContent = isStaff
        ? "Staff sign in"
        : isOwner ? "Business owner sign in" : "Team Admin sign in";
      document.querySelector(".login-intro").textContent = isStaff
        ? "Sign in with the staff username and password assigned by your administrator."
        : isOwner ? "Sign in to manage your business and its stores." : "Sign in to manage the Town Mart workspace.";
      submitLabel.textContent = role === "Admin" ? "TEAM ADMIN LOGIN" : isStaff ? "STAFF LOGIN" : "BUSINESS OWNER LOGIN";
      error.hidden = true;
    }
    adminMode?.addEventListener("click", function () { setLoginRole("Admin"); });
    staffMode?.addEventListener("click", function () { setLoginRole("Staff"); });
    document.getElementById("ownerLoginModeButton")?.addEventListener("click", function () { setLoginRole("Owner"); });
    setLoginRole(loginRole);
    show.addEventListener("change", function () {
      password.type = show.checked ? "text" : "password";
    });
    const sessionUser = getCurrentUser();
    if (sessionUser) {
      location.replace(
        ["Admin", "Owner"].includes(sessionUser.role) ? "dashboard.html" : "StaffDashboard.html",
      );
      return;
    }
    form.addEventListener("submit", function (event) {
      event.preventDefault();
      if (submit.disabled) return;
      submit.disabled = true;
      submitLabel.textContent = "SIGNING IN...";
      error.hidden = true;

      // Firebase Auth path: sign in with the entered email/password.
      if (
        window.auth &&
        typeof window.signInWithEmailAndPassword === "function"
      ) {
        window.signInWithEmailAndPassword(
          window.auth,
          username.value.trim(),
          password.value
        )
          .then(function (firebaseUser) {
            return loadRemoteAccount(firebaseUser).then(function (remote) {
              const identifier = String(firebaseUser.email || "").toLowerCase();
              const local = getState().users.find(function (item) {
                return String(item.email || "").toLowerCase() === identifier;
              });
              if (!remote) remoteAccountMode = false;
              openSession(remote || local);
            });
          })
          .catch(function (signInError) {
            if (signInError && signInError.__profileLookupFailed) {
              console.warn("Account profile lookup failed:", signInError.cause || signInError);
              const detail =
                signInError.cause && signInError.cause.message
                  ? " (" + signInError.cause.message + ")"
                  : "";
              showLoginError(
                "Signed in, but the account profile could not be loaded" +
                  detail +
                  ". Check the Firebase Firestore rules and try again."
              );
              return;
            }
            // Firebase rejected the credentials -> fall back to the
            // built-in demo login below.
            remoteAccountMode = false;
            legacyLogin();
          });
        return;
      }
      legacyLogin();
    });

    // Pulls the Firestore profile for a Firebase user that this device has
    // never seen. Returns the matched local record, or null when no account
    // exists for that email.
    function loadRemoteAccount(firebaseUser) {
      const email = String(firebaseUser.email || "").toLowerCase();
      if (typeof window.getAuthAccountProfile !== "function" && typeof window.findAuthAccountProfile !== "function")
        return Promise.resolve(null);
      const profileLookup = typeof window.getAuthAccountProfile === "function"
        ? window.getAuthAccountProfile(firebaseUser.uid)
        : window.findAuthAccountProfile(email);
      return profileLookup.then(async function (profile) {
          if (!profile) return null;
          remoteAccountMode = true;
          const state = getState();
          const businessIds = Array.isArray(profile.businessIds)
            ? profile.businessIds
            : profile.role === "Owner" ? [] : ["townmart"];
          let remoteBusinesses = [];
          if (typeof window.loadBusinessesFromFirestore === "function") {
            try {
              remoteBusinesses = await window.loadBusinessesFromFirestore(businessIds);
            } catch (error) {
              console.warn("Could not load shared business details:", error);
            }
          }
          const businessById = new Map(remoteBusinesses.map(function (business) {
            return [business.id, business];
          }));
          businessIds.forEach(function (businessId) {
            const remoteBusiness = businessById.get(businessId) || {};
            const existingBusiness = state.businesses[businessId];
            if (existingBusiness) {
              if (remoteBusiness.name) existingBusiness.name = remoteBusiness.name;
              if (remoteBusiness.accent !== undefined) existingBusiness.accent = remoteBusiness.accent;
              if (remoteBusiness.ownerUid !== undefined) existingBusiness.ownerUid = remoteBusiness.ownerUid;
              existingBusiness.categories = remoteBusiness.categories || [];
              existingBusiness.items = [];
              existingBusiness.sales = [];
              existingBusiness.stockMovements = [];
              existingBusiness.history = [];
              existingBusiness.requests = [];
              existingBusiness.preferences = remoteBusiness.preferences || { compactCards: false, lowStockThreshold: 5 };
              return;
            }
            const readableName = String(businessId)
              .replace(/[-_]+/g, " ")
              .replace(/\b\w/g, function (letter) { return letter.toUpperCase(); });
            state.businesses[businessId] = {
              id: businessId,
              name: remoteBusiness.name || readableName,
              createdAt: remoteBusiness.createdAt || new Date().toISOString(),
              accent: remoteBusiness.accent || "",
              ownerUid: remoteBusiness.ownerUid || "",
              categories: [],
              items: [],
              sales: [],
              stockMovements: [],
              history: [],
              requests: [],
              preferences: { compactCards: false, lowStockThreshold: 5 },
            };
          });
          const existing = state.users.find(function (item) {
            return String(item.email || "").toLowerCase() === email;
          });
          const remoteProfile = {
            uid: profile.uid || "",
            username: profile.username || String(email || "staff").split("@")[0],
            name: profile.name || "",
            email: profile.email || email,
            photo: profile.photo || "",
            password: null,
            role:
              profile.role === "Admin"
                ? "Admin"
                : profile.role === "Owner" ? "Owner"
                : profile.role === "Manager"
                  ? "Manager"
                  : "Staff",
            active: profile.active !== false,
            businessIds: businessIds,
          };
          if (existing) {
            Object.assign(existing, remoteProfile);
            persistState();
            return existing;
          }
          const saved = {
            id: makeId(),
            ...remoteProfile,
          };
          state.users.push(saved);
          persistState();
          return saved;
        })
        .catch(function (error) {
          const wrapped = new Error(
            "Could not read the account profile from Firestore"
          );
          wrapped.__profileLookupFailed = true;
          wrapped.cause = error;
          throw wrapped;
        });
    }

    function showLoginError(message) {
      error.textContent = message;
      error.hidden = false;
      submit.disabled = false;
      submitLabel.textContent = loginRole.toUpperCase() + " LOGIN";
      password.value = "";
    }

    // Creates the app session for a validated user and redirects to the
    // dashboard. Shared by the Firebase path and the demo login path.
    function openSession(user) {
      if (!user) {
        showLoginError(
          "This email is registered with Firebase, but no Town Mart account " +
            "exists for it yet. Create the account from the Team Panel or " +
            "the Accounts panel first."
        );
        return;
      }
      if (user.active === false) {
        showLoginError("This account is disabled. Contact a Town Mart administrator.");
        return;
      }
      if (user.role !== loginRole) {
        showLoginError("Choose the " + (user.role === "Owner" ? "Business owner" : user.role) + " sign-in option for this account.");
        return;
      }
      user.lastActiveAt = new Date().toISOString();
      if (user.uid && window.auth?.currentUser?.uid === user.uid && typeof window.recordAuthAccountActivity === "function") {
        window.recordAuthAccountActivity(user.uid).catch(function (activityError) {
          console.warn("Could not update the account last-activity marker:", activityError);
        });
      }
      memorySession = { userId: user.id, createdAt: new Date().toISOString() };
      memoryBusinessId = user.businessIds[0] || "townmart";
      try {
        localStorage.setItem(sessionKey, JSON.stringify(memorySession));
      } catch (storageError) {
        /* use in-memory session */
      }
      try {
        localStorage.setItem("inventoryActiveBusiness", memoryBusinessId);
      } catch (storageError) {
        persistTabFallback();
      }
      appendAction("LOGIN", "Signed in", user);
      persistState();
      location.replace(
        ["Admin", "Owner"].includes(user.role) ? "dashboard.html" : "StaffDashboard.html"
      );
    }

    function legacyLogin() {
      remoteAccountMode = false;
      const identifier = username.value.trim().toLowerCase();
      const user = getState().users.find(function (item) {
        // Accept either the username or the email address, so accounts
        // created with an email can still be opened without Firebase.
        return (
          (item.username || "").toLowerCase() === identifier ||
          String(item.email || "").toLowerCase() === identifier
        );
      });
      if (!user || user.password !== password.value) {
        error.textContent =
          user && user.active === false
            ? "This account is disabled. Contact the admin."
            : "Incorrect username or password";
        error.hidden = false;
        submit.disabled = false;
        submitLabel.textContent = loginRole.toUpperCase() + " LOGIN";
        password.value = "";
        return;
      }
      if (
        user.role !== loginRole
      ) {
        error.textContent =
          "This account is not a " + (loginRole === "Owner" ? "business owner" : loginRole.toLowerCase()) + " account. Choose the matching sign-in option.";
        error.hidden = false;
        submit.disabled = false;
        submitLabel.textContent = loginRole.toUpperCase() + " LOGIN";
        password.value = "";
        return;
      }
      if (user.active === false) {
        error.textContent = "This account is disabled. Contact the admin.";
        error.hidden = false;
        submit.disabled = false;
        submitLabel.textContent = loginRole.toUpperCase() + " LOGIN";
        return;
      }
      openSession(user);
    }
  }

  function protectRoute() {
    const page = location.pathname.split("/").pop().toLowerCase();
    const user = getCurrentUser();
    if (page === "" || page === "index.html") return user;
    if (!user) {
      location.replace("index.html");
      return null;
    }
    const staffOnlyPages = [
      "staffdashboard.html",
      "staffrequest.html",
      "staffsettings.html",
    ];
    const adminOnlyPages = [
      "admin-panel.html",
      "history.html",
      "dashboard.html",
    ];
    if (!(["Admin", "Owner"].includes(user.role)) && adminOnlyPages.includes(page)) {
      try {
        sessionStorage.setItem(
          "inventoryRouteToast",
          "You don't have access to that page.",
        );
      } catch (error) {
        memoryToast = "You don't have access to that page.";
        persistTabFallback();
      }
      location.replace("StaffDashboard.html");
      return null;
    }
    if (["Admin", "Owner"].includes(user.role) && staffOnlyPages.includes(page)) {
      location.replace("dashboard.html");
      return null;
    }
    if (page === "owner.html" && user.role !== "Admin") {
      location.replace("admin-panel.html");
      return null;
    }
    const allowed = user.businessIds || ["townmart"];
    if (allowed.length && !allowed.includes(activeBusinessId())) {
      memoryBusinessId = allowed[0];
      try {
        localStorage.setItem("inventoryActiveBusiness", memoryBusinessId);
      } catch (error) {
        persistTabFallback();
      }
    }
    return user;
  }

  function addAppChrome(user) {
    const roleLabel = document.querySelector(".admin-profile-summary small");
    if (roleLabel) roleLabel.textContent = user.role === "Owner" ? "Business owner" : user.role === "Admin" ? "Town Mart team Admin" : user.role;
    const teamLink = document.getElementById("teamPanelLink");
    if (teamLink) teamLink.hidden = user.role !== "Admin";
    const checkoutAdminNav = document.getElementById("checkoutAdminNavigation");
    if (checkoutAdminNav) {
      checkoutAdminNav.hidden = !["Admin", "Owner"].includes(user.role);
      const staffNav = checkoutAdminNav.previousElementSibling;
      if (staffNav) staffNav.hidden = ["Admin", "Owner"].includes(user.role);
    }
    const headers = [
      document.querySelector(".app-header"),
      document.querySelector(".admin-topbar"),
    ].filter(Boolean);
    const activeBusiness = getActiveBusiness();
    document
      .querySelectorAll(".brand span:last-child")
      .forEach(function (node) {
        node.textContent = activeBusiness.name;
      });
    document.querySelectorAll(".brand-seal").forEach(function (node) {
      node.style.backgroundColor = activeBusiness.accent || "";
    });
    headers.forEach(function (header) {
      if (header.querySelector(".app-context-controls")) return;
      const controls = document.createElement("div");
      controls.className = "app-context-controls";
      const businessIds = user.businessIds || ["townmart"];
      if (["Admin", "Owner"].includes(user.role) || businessIds.length > 1) {
        const select = document.createElement("select");
        select.className = "business-switcher";
        select.setAttribute("aria-label", "Active business");
        getState().businesses &&
          Object.values(getState().businesses)
            .filter(function (business) {
              return user.role === "Admin" || businessIds.includes(business.id);
            })
            .forEach(function (business) {
              const option = document.createElement("option");
              option.value = business.id;
              option.textContent = business.name + " ▼";
              select.appendChild(option);
            });
        select.value = activeBusinessId();
        select.addEventListener("change", function () {
          if (
            window.inventoryCartCount > 0 &&
            !window.confirm(
              "Switching businesses clears the current checkout. Continue?",
            )
          ) {
            select.value = activeBusinessId();
            return;
          }
          memoryBusinessId = select.value;
          try {
            localStorage.setItem("inventoryActiveBusiness", select.value);
          } catch (error) {
            /* active business uses default in memory */
          }
          try {
            localStorage.setItem(
              "inventorySwitchToast",
              "Switched to " +
                select.options[select.selectedIndex].text.replace(" ▼", ""),
            );
          } catch (error) {
            memoryToast = "Switched to " + select.options[select.selectedIndex].text.replace(" ▼", "");
          }
          persistTabFallback();
          location.reload();
        });
        controls.appendChild(select);
      }
      const logout = document.createElement("button");
      logout.type = "button";
      logout.className = "button button-soft logout-button";
      logout.textContent = "Log out";
      logout.addEventListener("click", function () {
        appendAction("LOGOUT", "Signed out", user);
        try {
          localStorage.removeItem(sessionKey);
        } catch (error) {
          /* in-memory session cleared below */
        }
        memorySession = null;
        persistState();
        location.replace("index.html");
      });
      controls.appendChild(logout);
      header.appendChild(controls);
    });
    const shell = document.querySelector(".app-frame, .admin-shell");
    if (shell && !shell.querySelector(".team-credit")) {
      const credit = document.createElement("footer");
      credit.className = "team-credit";
      const logo = document.createElement("img");
      logo.src = "assets/sleepydevs-coding-cat-logo.png";
      logo.alt = "";
      const label = document.createElement("span");
      label.textContent = "© 2026 SleepyDevs";
      credit.append(logo, label);
      shell.appendChild(credit);
    }
    if (user.role === "Staff" || user.role === "Manager") {
      document
        .querySelectorAll('a[href="admin-panel.html"], a[href="history.html"]')
        .forEach(function (link) {
          link.hidden = true;
        });
      document.querySelectorAll(".profile-link").forEach(function (link) {
        link.href = "StaffSettings.html";
        link.setAttribute("aria-label", "Open staff profile settings");
      });
    }
    const staffRequestLink = document.getElementById("productsStaffRequestNavLink");
    if (staffRequestLink) staffRequestLink.hidden = ["Admin", "Owner"].includes(user.role);
    let toast = "";
    try {
      toast = sessionStorage.getItem("inventoryRouteToast") || "";
      sessionStorage.removeItem("inventoryRouteToast");
    } catch (error) {
      /* ignore */
    }
    if (toast) notify(toast);
    try {
      toast = localStorage.getItem("inventorySwitchToast") || "";
      localStorage.removeItem("inventorySwitchToast");
    } catch (error) {
      /* ignore */
    }
    if (toast) notify(toast);
    if (!toast && memoryToast) toast = memoryToast;
    if (toast) { memoryToast = ""; persistTabFallback(); notify(toast); }
  }

  function makeId() {
    return window.crypto && window.crypto.randomUUID
      ? window.crypto.randomUUID()
      : "id-" +
          Date.now().toString(36) +
          "-" +
          Math.random().toString(36).slice(2);
  }

  function initials(name) {
    return (
      (name || "A")
        .trim()
        .split(/\s+/)
        .slice(0, 2)
        .map(function (part) {
          return part.charAt(0);
        })
        .join("")
        .toUpperCase() || "A"
    );
  }

  function setAvatar(node, profile) {
    if (!node) return;
    node.textContent = "";
    if (profile.photo) {
      const image = document.createElement("img");
      image.src = profile.photo;
      image.alt = "";
      node.appendChild(image);
    } else {
      node.textContent = initials(profile.name);
    }
  }

  function currentAccountProfile() {
    const user = getCurrentUser();
    if (!user) return Object.assign({}, defaultProfile, read(keys.profile, {}));
    return {
      name: user.name || defaultProfile.name,
      email: user.email || "",
      photo: user.photo || "",
    };
  }

  function updateSharedProfile() {
    const profile = currentAccountProfile();
    setAvatar(document.getElementById("headerAvatar"), profile);
    setAvatar(document.getElementById("historyHeaderAvatar"), profile);
    setAvatar(document.getElementById("panelSidebarAvatar"), profile);
    const name = document.getElementById("panelSidebarName");
    if (name) name.textContent = profile.name || defaultProfile.name;
  }

  function initInventory() {
    const grid = document.getElementById("inventoryGrid");
    if (!grid) return;
    let products = read(keys.inventory, []);
    let selected = new Set();
    let selectMode = false;
    let moveToProductsItemId = "";
    let movingToProducts = false;
    const empty = document.getElementById("emptyInventory");
    const count = document.getElementById("productCountBadge");
    const units = document.getElementById("stockUnitCount");
    const search = document.getElementById("inventorySearchInput");
    const category = document.getElementById("categoryFilterSelect");
    const selectButton = document.getElementById("multiSelectButton");
    const removeButton = document.getElementById("removeProductButton");
    const selectedCount = document.getElementById("selectedProductCount");
    const removeDialog = document.getElementById("removeConfirmDialog");
    const expiryReminderButton = document.getElementById("enableExpiryReminders");
    const moveToProductsDialog = document.getElementById("moveToProductsDialog");
    const moveToProductsForm = document.getElementById("moveToProductsForm");
    function updateSelectionControls() {
      selectedCount.textContent = String(selected.size);
      removeButton.disabled = selected.size === 0;
    }

    function render() {
      products = read(keys.inventory, []);
      const totalUnits = products.reduce(function (sum, item) {
        return sum + Number(item.quantity || 0);
      }, 0);
      const stockBars = Array.from(document.querySelectorAll(".stat-bars i"));
      const plottedProducts = products.slice(0, stockBars.length);
      const maxStock = plottedProducts.reduce(function (max, item) {
        return Math.max(max, Number(item.quantity || 0));
      }, 0);
      stockBars.forEach(function (bar, index) {
        const quantity = plottedProducts[index]
          ? Number(plottedProducts[index].quantity || 0)
          : 0;
        bar.style.height =
          maxStock > 0 && quantity > 0
            ? Math.max(6, Math.round((quantity / maxStock) * 57)) + "px"
            : "0px";
        bar.setAttribute("aria-label", quantity + " units in stock");
      });
      count.textContent = String(products.length);
      units.textContent = String(totalUnits);
      const dueBatches = products.flatMap(function (item) {
        return currentStockBatches(item).filter(function (batch) {
          const days = daysUntilDate(batch.expiryDate);
          return Number(batch.quantity || 0) > 0 && batch.expiryDate && Number.isFinite(days) && days <= 30;
        }).map(function (batch) { return { item: item, batch: batch, days: daysUntilDate(batch.expiryDate) }; });
      }).sort(function (a, b) { return a.days - b.days; });
      const expiryChecks = products.flatMap(function (item) {
        return currentStockBatches(item).filter(function (batch) {
          return Number(batch.quantity || 0) > 0 && (!batch.expiryDate || !Number.isFinite(daysUntilDate(batch.expiryDate)));
        }).map(function (batch) { return { item: item, batch: batch }; });
      });
      const noticeTitle = document.getElementById("inventoryNoticeTitle");
      const noticeText = document.getElementById("inventoryNoticeText");
      const noticeIcon = document.querySelector(
        "#inventoryNotice .placeholder-icon",
      );
      if (dueBatches.length || expiryChecks.length) {
        const expiringLines = dueBatches.slice(0, 3).map(function (entry) {
          if (entry.days < 0) return entry.item.name + " · expired " + entry.batch.expiryDate + " · " + entry.batch.quantity + " units";
          if (entry.days === 0) return entry.item.name + " · expires today · " + entry.batch.quantity + " units";
          return entry.item.name + " · " + entry.batch.expiryDate + " (" + entry.days + "d) · " + entry.batch.quantity + " units";
        });
        const checkLines = Array.from(new Set(expiryChecks.map(function (entry) { return entry.item.name; }))).slice(0, 3);
        const sections = [];
        if (dueBatches.length) sections.push("Near expiry: " + expiringLines.join("; ") + (dueBatches.length > 3 ? "; +" + (dueBatches.length - 3) + " more batch(es)" : ""));
        if (expiryChecks.length) sections.push("Check expiry: " + checkLines.join(", ") + (checkLines.length < new Set(expiryChecks.map(function (entry) { return entry.item.name; })).size ? "; more products" : ""));
        noticeTitle.textContent = dueBatches.length ? "Products nearing expiry" : "Products to check for expiry";
        noticeText.textContent = sections.join("\n");
        noticeIcon.textContent = "!";
        noticeIcon.classList.add("warning");
      } else {
        noticeTitle.textContent = "Expiry watch is clear";
        noticeText.textContent = "No active stock is nearing expiry or missing an expiry date.";
        noticeIcon.textContent = "✓";
        noticeIcon.classList.remove("warning");
      }
      if (window.Notification?.permission === "granted" && dueBatches.length) {
        let seen = {};
        try { seen = JSON.parse(window.localStorage.getItem("townMartExpiryNotified:" + activeBusinessId()) || "{}"); } catch (error) { seen = {}; }
        const unseen = dueBatches.filter(function (item) {
          const stage = item.days < 0 ? "expired" : item.days <= 7 ? "7d" : item.days <= 21 ? "21d" : "30d";
          const notificationKey = item.batch.id + ":" + stage;
          if (seen[notificationKey]) return false;
          seen[notificationKey] = true;
          return true;
        });
        if (unseen.length) {
          const lines = unseen.slice(0, 3).map(function (item) {
            return item.item.name + " · " + item.batch.quantity + " units · " + (item.days < 0 ? "expired" : "expires " + item.batch.expiryDate);
          });
          if (unseen.length > 3) lines.push("and " + (unseen.length - 3) + " more batch(es)");
          new Notification(unseen.some(function (item) { return item.days < 0; }) ? "Town Mart · Expired stock" : "Town Mart · Expiry reminder", { body: lines.join("\n") });
          try { window.localStorage.setItem("townMartExpiryNotified:" + activeBusinessId(), JSON.stringify(seen)); } catch (error) { /* In-app reminder remains available. */ }
        }
      }
      const query = (search.value || "").trim().toLowerCase();
      const selectedCategory = category.value;
      const visible = products.filter(function (item) {
        return (
          (!query ||
            (item.name + " " + item.category + " " + item.store)
              .toLowerCase()
              .includes(query)) &&
          (!selectedCategory || item.category === selectedCategory)
        );
      });
      empty.hidden = products.length > 0;
      grid.replaceChildren();
      grid.hidden = visible.length === 0;
      if (products.length > 0 && visible.length === 0) {
        empty.hidden = false;
        empty.querySelector("h2").textContent = "No matching products";
        empty.querySelector("p").textContent =
          "Try another search or category.";
        empty.querySelector(".empty-shelf").hidden = true;
        empty.querySelector("#emptyAddProductButton").hidden = true;
      } else if (products.length === 0) {
        empty.querySelector("h2").textContent = "No products yet";
        empty.querySelector("p").textContent =
          "Products will appear here after you add them to your inventory.";
        empty.querySelector(".empty-shelf").hidden = false;
        empty.querySelector("#emptyAddProductButton").hidden = false;
      }

      visible.forEach(function (product) {
        const card = document.createElement("article");
        card.className =
          "product-card" + (selected.has(product.id) ? " selected" : "");
        card.dataset.productId = product.id;
        const top = document.createElement("div");
        top.className = "product-card-top";
        const code = document.createElement("span");
        code.className = "product-code";
        code.textContent =
          product.code ||
          "TM-" + String(products.indexOf(product) + 1).padStart(3, "0");
        const checkLabel = document.createElement("label");
        checkLabel.className = "product-select-label";
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.className = "product-select-input";
        checkbox.id = "productSelect_" + product.id;
        checkbox.checked = selected.has(product.id);
        checkbox.setAttribute("aria-label", "Select " + product.name);
        checkbox.addEventListener("change", function () {
          if (checkbox.checked) selected.add(product.id);
          else selected.delete(product.id);
          card.classList.toggle("selected", checkbox.checked);
          updateSelectionControls();
        });
        checkLabel.appendChild(checkbox);
        checkLabel.appendChild(document.createTextNode("Select"));
        const imageFrame = document.createElement("div");
        imageFrame.className = "product-photo";
        if (product.photo) {
          const image = document.createElement("img");
          image.src = product.photo;
          image.alt = product.name;
          imageFrame.appendChild(image);
        } else {
          imageFrame.textContent = "▱";
          imageFrame.setAttribute("aria-label", "No product photo");
        }
        const name = document.createElement("h2");
        name.className = "product-name";
        name.textContent = product.name;
        const detail = document.createElement("div");
        detail.className = "product-detail";
        const categoryText = document.createElement("span");
        categoryText.textContent = product.category + " · " + product.store;
        const productsQuantity = checkoutAvailableQuantity(product);
        const inventoryQuantity = Math.max(0, Number(product.quantity || 0) - productsQuantity);
        const allocationBadge = document.createElement("span");
        allocationBadge.className = "product-allocation-badge";
        allocationBadge.setAttribute(
          "aria-label",
          productsQuantity + " units in Products; " + inventoryQuantity + " units in Inventory",
        );
        [["Products", productsQuantity], ["Inventory", inventoryQuantity]].forEach(function (entry) {
          const line = document.createElement("span");
          line.className = "product-allocation-line";
          const label = document.createElement("span");
          label.textContent = entry[0];
          const count = document.createElement("strong");
          count.textContent = String(entry[1]);
          line.append(label, count);
          allocationBadge.appendChild(line);
        });
        top.append(code, checkLabel);
        const allocation = document.createElement("div");
        allocation.className = "stock-allocation";
        [["Total stock", Number(product.quantity || 0), "total"]].forEach(function (entry) {
          const row = document.createElement("div");
          row.className = "stock-allocation-row " + entry[2];
          const label = document.createElement("span");
          label.textContent = entry[0];
          const amount = document.createElement("strong");
          amount.textContent = String(entry[1]);
          row.append(label, amount);
          allocation.appendChild(row);
        });
        detail.append(categoryText, allocationBadge, allocation, stockTrackingElement(product));
        const price = document.createElement("p");
        price.className = "product-price";
        price.textContent = moneyCents(
          Number.isInteger(product.priceCents)
            ? product.priceCents
            : Math.round(Number(product.price || 0) * 100),
        );
        card.append(top, imageFrame, name, detail, price);
        if (["Admin", "Owner"].includes(getCurrentUser()?.role)) {
          const transferControls = document.createElement("div");
          transferControls.className = "inventory-transfer-controls";
          const catalogStatus = document.createElement("span");
          catalogStatus.className = "inventory-catalog-status";
          catalogStatus.textContent = productsQuantity > 0 ? "In Products" : "Inventory only";
          const catalogButton = document.createElement("button");
          catalogButton.type = "button";
          catalogButton.className = "button inventory-catalog-action";
          catalogButton.textContent = "+";
          catalogButton.title = "Choose how many units to move from Inventory to Products";
          catalogButton.setAttribute("aria-label", "Choose quantity to move from Inventory to Products for " + product.name);
          catalogButton.disabled = inventoryQuantity < 1;
          catalogButton.addEventListener("click", function () {
            moveToProductsItemId = product.id;
            document.getElementById("moveToProductsHeading").textContent = "Move " + product.name + " to Products";
            document.getElementById("moveToProductsAvailable").textContent = inventoryQuantity + " units available in Inventory. Choose how many to move.";
            document.getElementById("moveToProductsQuantity").max = String(inventoryQuantity);
            document.getElementById("moveToProductsQuantity").value = "1";
            document.getElementById("moveToProductsError").textContent = "";
            document.getElementById("confirmMoveToProductsButton").disabled = inventoryQuantity < 1;
            moveToProductsDialog.showModal();
          });
          transferControls.append(catalogStatus, catalogButton);
          card.appendChild(transferControls);
        }
        grid.appendChild(card);
      });
      grid.classList.toggle("selection-mode", selectMode);
      document.getElementById("selectionTools").hidden = !selectMode;
      grid.classList.toggle(
        "compact-grid",
        Boolean(read(keys.preferences, {}).compactCards),
      );
      updateSelectionControls();
    }

    selectButton.addEventListener("click", function () {
      selectMode = !selectMode;
      selectButton.setAttribute("aria-pressed", String(selectMode));
      selectButton.textContent = selectMode ? "Done selecting" : "Select items";
      if (!selectMode) selected.clear();
      render();
    });
    removeButton.addEventListener("click", function () {
      if (!selected.size) return;
      const chosen = products.filter(function (item) {
        return selected.has(item.id);
      });
      document.getElementById("removeConfirmText").textContent =
        "Remove " +
        chosen.length +
        (chosen.length === 1 ? " product" : " products") +
        " from this browser’s demo inventory?";
      removeDialog.showModal();
    });
    document
      .getElementById("cancelRemoveButton")
      .addEventListener("click", function () {
        removeDialog.close();
      });
    document
      .getElementById("confirmRemoveButton")
      .addEventListener("click", async function () {
        const result = await removeItems(Array.from(selected));
        if (!result.ok) {
          notify(result.error);
          return;
        }
        const chosen = result.removed;
        selected.clear();
        selectMode = false;
        selectButton.setAttribute("aria-pressed", "false");
        selectButton.textContent = "Select items";
        removeDialog.close();
        render();
        notify(
          chosen.length +
            (chosen.length === 1 ? " product removed." : " products removed."),
        );
      });
    function closeMoveToProductsDialog() {
      moveToProductsDialog.close();
      moveToProductsItemId = "";
      document.getElementById("moveToProductsQuantity").removeAttribute("max");
    }
    document.getElementById("closeMoveToProductsButton").addEventListener("click", closeMoveToProductsDialog);
    document.getElementById("cancelMoveToProductsButton").addEventListener("click", closeMoveToProductsDialog);
    moveToProductsForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (movingToProducts) return;
      const quantity = Number(document.getElementById("moveToProductsQuantity").value);
      const product = products.find(function (item) { return item.id === moveToProductsItemId; });
      const available = product
        ? Math.max(0, Number(product.quantity || 0) - checkoutAvailableQuantity(product))
        : 0;
      const error = document.getElementById("moveToProductsError");
      if (!product || !Number.isInteger(quantity) || quantity < 1 || quantity > available) {
        error.textContent = "Enter a whole quantity from 1 to " + available + ".";
        return;
      }
      movingToProducts = true;
      const submit = document.getElementById("confirmMoveToProductsButton");
      submit.disabled = true;
      try {
        const result = await moveInventoryStockToProducts(moveToProductsItemId, quantity);
        if (!result.ok) {
          error.textContent = result.error;
          return;
        }
        closeMoveToProductsDialog();
        render();
        notify(quantity + " units moved from Inventory to Products.");
      } catch (transferError) {
        error.textContent = transferError.message || "Could not move stock. Please try again.";
      } finally {
        movingToProducts = false;
        submit.disabled = false;
      }
    });
    search.addEventListener("input", render);
    category.addEventListener("change", render);
    window.addEventListener("storage", function (event) {
      if (event.key === stateKey)
        render();
    });
    window.addEventListener("townmart:products-updated", render);
    updateSharedProfile();
    render();
  }

  function initStaffDashboard() {
    const grid = document.getElementById("staffProductGrid");
    if (!grid) return;
    const search = document.getElementById("staffInventorySearchInput");
    const category = document.getElementById("staffCategoryFilterSelect");
    const empty = document.getElementById("staffEmptyInventory");
    const dialog = document.getElementById("staffProductDialog");
    const form = document.getElementById("staffProductForm");
    const saveButton = document.getElementById("saveStaffProductButton");
    const stockDialog = document.getElementById("staffStockMovementDialog");
    const stockForm = document.getElementById("staffStockMovementForm");
    let stockProductId = "";
    let stockDirection = "OUT";
    let savingProduct = false;
    stockDialog.querySelectorAll("[data-close-stock-movement]").forEach(function (button) {
      button.addEventListener("click", function () { stockDialog.close(); });
    });
    function render() {
      const products = getItems(activeBusinessId());
      const query = search.value.trim().toLowerCase();
      const visible = products.filter(function (item) {
        return (
          (!query ||
            (item.name + " " + item.category).toLowerCase().includes(query)) &&
          (!category.value || item.category === category.value)
        );
      });
      grid.replaceChildren();
      empty.hidden = products.length > 0;
      grid.hidden = visible.length === 0;
      document.getElementById("staffUnitsTotal").textContent = String(
        products.reduce(function (sum, item) {
          return sum + Number(item.quantity || 0);
        }, 0),
      );
      document.getElementById("staffStockNoticeTitle").textContent =
        products.length
          ? products.length + " products in inventory"
          : "Stock overview";
      document.getElementById("staffStockNoticeText").textContent =
        products.length
          ? "Low stock items are marked on their cards."
          : "Inventory will appear here when products are added.";
      visible.forEach(function (item) {
        const card = document.createElement("article");
        card.className = "staff-product-card";
        const top = document.createElement("div");
        top.className = "product-card-top staff-product-card-top";
        const code = document.createElement("span");
        code.className = "product-code";
        code.textContent = item.code || "TM-" + String(products.indexOf(item) + 1).padStart(3, "0");
        top.appendChild(code);
        const photoFrame = document.createElement("div");
        photoFrame.className = "product-photo staff-product-photo";
        if (item.photo) {
          const photo = document.createElement("img");
          photo.src = item.photo;
          photo.alt = item.name;
          photoFrame.appendChild(photo);
        } else {
          photoFrame.textContent = "▱";
          photoFrame.setAttribute("aria-label", "No product photo");
        }
        const name = document.createElement("h2");
        name.className = "product-name staff-product-name";
        name.textContent = item.name;
        const detail = document.createElement("div");
        detail.className = "product-detail staff-product-detail";
        const categoryText = document.createElement("span");
        categoryText.className = "staff-product-category";
        categoryText.textContent = item.category + " · " + item.store;
        const productsQuantity = checkoutAvailableQuantity(item);
        const inventoryQuantity = Math.max(0, Number(item.quantity || 0) - productsQuantity);
        const allocations = document.createElement("span");
        allocations.className = "product-allocation-badge";
        [["Products", productsQuantity], ["Inventory", inventoryQuantity]].forEach(function (entry) {
          const line = document.createElement("span");
          line.className = "product-allocation-line";
          const label = document.createElement("span");
          label.textContent = entry[0];
          const count = document.createElement("strong");
          count.textContent = String(entry[1]);
          line.append(label, count);
          allocations.appendChild(line);
        });
        const totalStock = document.createElement("div");
        totalStock.className = "stock-allocation";
        const totalRow = document.createElement("div");
        totalRow.className = "stock-allocation-row total";
        const totalLabel = document.createElement("span");
        totalLabel.textContent = "Total stock";
        const totalCount = document.createElement("strong");
        totalCount.textContent = String(Number(item.quantity || 0));
        totalRow.append(totalLabel, totalCount);
        totalStock.appendChild(totalRow);
        detail.append(categoryText, allocations, totalStock, stockTrackingElement(item));
        const price = document.createElement("p");
        price.className = "product-price staff-product-price";
        price.textContent = moneyCents(
          item.priceCents ?? Math.round(Number(item.price || 0) * 100),
        );
        const actions = document.createElement("div");
        actions.className = "staff-product-actions";
        if (item.catalogListed === false) {
          const publish = document.createElement("button");
          publish.type = "button";
          publish.className = "button button-soft staff-publish-product";
          publish.textContent = "Add to Products";
          publish.addEventListener("click", async function () {
            publish.disabled = true;
            const result = await publishProductToCatalog(item.id);
            if (!result.ok) {
              publish.disabled = false;
              notify(result.error);
              return;
            }
            render();
            notify(item.name + " is now available at checkout.");
          });
          actions.appendChild(publish);
        }
        ["OUT", "IN"].forEach(function (direction) {
          const movementButton = document.createElement("button");
          movementButton.type = "button";
          movementButton.className = direction === "OUT" ? "button button-remove staff-stock-action" : "button button-soft staff-stock-action";
          movementButton.textContent = direction === "OUT" ? "Remove stock" : "Add stock batch";
          movementButton.disabled = direction === "OUT"
            ? Number(item.quantity || 0) < 1
            : Number(item.quantity || 0) >= 100000;
          movementButton.addEventListener("click", function () {
            stockProductId = item.id;
            stockDirection = direction;
            document.getElementById("staffStockMovementHeading").textContent = direction === "OUT" ? "Remove stock" : "Add stock batch";
            document.getElementById("staffStockMovementProduct").textContent = item.name;
            document.getElementById("staffStockMovementAvailable").textContent = "Current stock: " + Number(item.quantity || 0) + " units";
            document.getElementById("staffStockMovementQuantity").max = direction === "OUT" ? String(Number(item.quantity || 0)) : String(100000 - Number(item.quantity || 0));
            document.getElementById("staffStockMovementQuantity").value = "1";
            document.getElementById("staffStockExpiryField").hidden = direction !== "IN";
            document.getElementById("staffStockExpiryDate").required = direction === "IN";
            document.getElementById("staffStockExpiryDate").min = localDateString();
            document.getElementById("staffStockExpiryDate").value = "";
            document.getElementById("staffStockMovementError").textContent = "";
            document.getElementById("saveStaffStockMovementButton").textContent = direction === "OUT" ? "Confirm removal" : "Save stock batch";
            stockDialog.showModal();
          });
          actions.appendChild(movementButton);
        });
        card.append(top, photoFrame, name, detail, price, actions);
        grid.appendChild(card);
      });
      if (products.length && !visible.length) {
        empty.hidden = false;
        empty.querySelector("h2").textContent = "No matching products";
        empty.querySelector("p").textContent =
          "Try another search or category.";
      }
    }
    document
      .getElementById("openStaffProductButton")
      .addEventListener("click", function () {
        form.reset();
        document.getElementById("staffProductExpiryDate").min = localDateString();
        document.getElementById("staffProductError").textContent = "";
        dialog.showModal();
      });
    document
      .getElementById("cancelStaffProductButton")
      .addEventListener("click", function () {
        dialog.close();
      });
    document
      .getElementById("closeStaffProductButton")
      .addEventListener("click", function () {
        dialog.close();
      });
    form.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (savingProduct) return;
      savingProduct = true;
      saveButton.disabled = true;
      const name = document.getElementById("staffProductName").value.trim();
      const price = Number(document.getElementById("staffProductPrice").value);
      const stock = Number(document.getElementById("staffProductStock").value);
      const expiryDate = document.getElementById("staffProductExpiryDate").value;
      const error = document.getElementById("staffProductError");
      if (
        !name ||
        name.length > 70 ||
        !Number.isFinite(price) ||
        price < 0 ||
        price > 1000000 ||
        !Number.isInteger(stock) ||
        stock < 0 ||
        stock > 100000
      ) {
        error.textContent =
          "Enter a product name, a valid price, and whole stock from 0 to 100,000.";
        savingProduct = false;
        saveButton.disabled = false;
        return;
      }
      if (stock > 0 && (!expiryDate || daysUntilDate(expiryDate) < 0)) {
        error.textContent = "Choose an expiry date today or later for the starting stock.";
        savingProduct = false;
        saveButton.disabled = false;
        return;
      }
      const result = await addItem({
        name: name,
        category: document.getElementById("staffProductCategory").value,
        price: price,
        quantity: stock,
        expiryDate: expiryDate,
        store: getActiveBusiness().name,
        emoji: document.getElementById("staffProductEmoji").value.trim(),
      });
      if (!result.ok) {
        error.textContent = result.error;
        savingProduct = false;
        saveButton.disabled = false;
        return;
      }
      dialog.close();
      render();
      notify("Product added.");
      savingProduct = false;
      saveButton.disabled = false;
    });
    stockForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      const quantity = Number(document.getElementById("staffStockMovementQuantity").value);
      const error = document.getElementById("staffStockMovementError");
      const submit = document.getElementById("saveStaffStockMovementButton");
      const current = getItems(activeBusinessId()).find(function (item) { return item.id === stockProductId; });
      if (!current || !Number.isInteger(quantity) || quantity < 1 || (stockDirection === "OUT" && quantity > Number(current.quantity || 0)) || (stockDirection === "IN" && Number(current.quantity || 0) + quantity > 100000)) {
        error.textContent = stockDirection === "OUT" ? "Enter a whole quantity up to the available total stock." : "Enter a whole quantity that keeps stock at or below 100,000.";
        return;
      }
      submit.disabled = true;
      const result = await adjustStock(stockProductId, quantity, stockDirection, document.getElementById("staffStockExpiryDate").value);
      submit.disabled = false;
      if (!result.ok) { error.textContent = result.error; return; }
      stockDialog.close();
      render();
      notify((stockDirection === "OUT" ? "Removed " : "Returned ") + quantity + " units of " + result.item.name + ".");
    });
    search.addEventListener("input", render);
    category.addEventListener("change", render);
    window.addEventListener("townmart:products-updated", render);
    render();
  }

  function initStaffRequest() {
    const form = document.querySelector(".staff-request-form");
    if (!form) return;
    const button = document.getElementById("submitStaffRequestButton");
    const photoInput = document.getElementById("staffRequestPhotoInput");
    const photoLabel = document.querySelector(".staff-request-photo");
    const photoPreview = document.getElementById("staffRequestPhotoPreview");
    let requestPhoto = "";
    let photoProcessing = false;
    let requestSaving = false;
    function clearRequestPhoto() {
      requestPhoto = "";
      photoInput.value = "";
      photoPreview.hidden = true;
      photoPreview.removeAttribute("src");
      photoLabel.classList.remove("has-photo");
    }
    photoInput.addEventListener("change", function () {
      const file = photoInput.files && photoInput.files[0];
      if (!file) return;
      if (!file.type.startsWith("image/") || file.size > 8000000) {
        notify("Choose an image smaller than 8 MB.");
        clearRequestPhoto();
        return;
      }
      photoProcessing = true;
      button.disabled = true;
      const reader = new FileReader();
      reader.onerror = function () {
        photoProcessing = false;
        button.disabled = false;
        notify("Could not read that image. Try another photo.");
        clearRequestPhoto();
      };
      reader.onload = function () {
        adjustPhoto(String(reader.result || ""))
          .then(function (adjusted) {
            return adjusted ? compressImage(adjusted, 800, 0.68) : null;
          })
          .then(function (compressed) {
            if (compressed == null) return;
            if (compressed.length > 850000) {
              throw new Error("That photo is too large after compression. Choose a smaller image.");
            }
            requestPhoto = compressed;
            photoPreview.src = compressed;
            photoPreview.hidden = false;
            photoLabel.classList.add("has-photo");
          })
          .catch(function (error) {
            clearRequestPhoto();
            notify(error.message || "Could not prepare that image. Try another photo.");
          })
          .finally(function () {
            photoProcessing = false;
            button.disabled = false;
          });
      };
      reader.readAsDataURL(file);
    });
    form.addEventListener("reset", clearRequestPhoto);
    form.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (requestSaving) return;
      if (photoProcessing) {
        notify("Wait for the photo to finish loading.");
        return;
      }
      if (!can(getCurrentUser()?.role, "request.create")) {
        notify("You don't have access to create requests.");
        return;
      }
      requestSaving = true;
      button.disabled = true;
      const type = document.getElementById("staffRequestTypeSelect").value;
      const details = document
        .getElementById("staffRequestDetailsInput")
        .value.trim();
      if (!type || !details) {
        notify("Choose a request type and enter details.");
        requestSaving = false;
        button.disabled = false;
        return;
      }
      const user = getCurrentUser();
      const request = {
        id: makeId(),
        businessId: activeBusinessId(),
        userId: user.id,
        userName: user.name || user.username,
        name: user.name || user.username,
        type: type,
        product: details,
        quantity: 1,
        photo: requestPhoto,
        status: "pending",
        date: new Date().toISOString(),
      };
      try {
        let storedRemotely = false;
        if (typeof window.saveRequestToFirestore === "function") {
          storedRemotely = Boolean(await window.saveRequestToFirestore(request.businessId, request));
        }
        if (!storedRemotely) {
          const requests = read("townMartRequests", []);
          requests.unshift(request);
          if (!write("townMartRequests", requests)) throw new Error("Could not save the request on this device.");
        }
        appendAction("STOCK_REQUESTED", type + " · " + details, user);
        form.reset();
        notify("Request received.");
      } catch (error) {
        notify(error.message || "Could not send the request. Check your connection and try again.");
      } finally {
        requestSaving = false;
        button.disabled = false;
      }
    });
  }

  function initHistory() {
    const list = document.getElementById("historyList");
    if (!list) return;
    const empty = document.getElementById("emptyHistory");
    const from = document.getElementById("historyDateFrom");
    const actionFilter = document.getElementById("historyTypeSelect");
    const userFilter = document.getElementById("historyUserFilter");
    const search = document.getElementById("historySearchInput");
    const more = document.getElementById("historyLoadMore");
    let limit = 25;
    const dayInManila = function (value) {
      return new Intl.DateTimeFormat("en-CA", {
        timeZone: "Asia/Manila",
        year: "numeric",
        month: "2-digit",
        day: "2-digit",
      }).format(new Date(value));
    };
    function render() {
      const history = read(keys.history, []);
      const sales = read(keys.sales, []);
      const checkoutRows = sales.map(function (sale) {
        const entry = history.find(function (item) {
          return item.saleId === sale.id;
        });
        return entry || {
          id: "sale-" + sale.id,
          saleId: sale.id,
          businessId: sale.businessId,
          userName: sale.userName,
          role: sale.role,
          action: "CHECKOUT",
          timestamp: sale.timestamp,
          details: (sale.items || []).map(function (item) {
            return (item.nameSnapshot || item.name || "Product") + " × " + item.qty;
          }).join(", ") + " · " + moneyCents(sale.totalCents || Math.round(Number(sale.total || 0) * 100)),
        };
      });
      const all = history.concat(checkoutRows.filter(function (saleRow) {
        return !history.some(function (entry) {
          return entry.saleId === saleRow.saleId ||
            (entry.action === "CHECKOUT" && entry.timestamp === saleRow.timestamp);
        });
      }))
        .filter(function (entry) {
          return !entry.businessId || entry.businessId === activeBusinessId();
        })
        .sort(function (a, b) {
          return (
            new Date(b.timestamp || b.date) - new Date(a.timestamp || a.date)
          );
        });
      const actions = Array.from(
        new Set(
          all.map(function (entry) {
            return (
              entry.action ||
              (entry.type === "added" ? "STOCK_ADDED" : "PRODUCT_DELETED")
            );
          }),
        ),
      ).sort();
      const previousAction = actionFilter.value;
      actionFilter.replaceChildren();
      const allAction = document.createElement("option");
      allAction.value = "";
      allAction.textContent = "All actions";
      actionFilter.appendChild(allAction);
      actions.forEach(function (action) {
        const option = document.createElement("option");
        option.value = action;
        option.textContent = action.replaceAll("_", " ");
        actionFilter.appendChild(option);
      });
      actionFilter.value = actions.includes(previousAction)
        ? previousAction
        : "";
      const users = Array.from(
        new Set(
          all.map(function (entry) {
            return entry.userName || entry.actor || "Admin";
          }),
        ),
      ).sort();
      const previousUser = userFilter.value;
      userFilter.replaceChildren();
      const allUsers = document.createElement("option");
      allUsers.value = "";
      allUsers.textContent = "All users";
      userFilter.appendChild(allUsers);
      users.forEach(function (user) {
        const option = document.createElement("option");
        option.value = user;
        option.textContent = user;
        userFilter.appendChild(option);
      });
      userFilter.value = users.includes(previousUser) ? previousUser : "";
      const query = search.value.trim().toLowerCase();
      const filtered = all.filter(function (entry) {
        const timestamp = entry.timestamp || entry.date;
        const date = dayInManila(timestamp);
        const action =
          entry.action ||
          (entry.type === "added" ? "STOCK_ADDED" : "PRODUCT_DELETED");
        const user = entry.userName || entry.actor || "Admin";
        const details = entry.details || entry.name || "Inventory updated";
        return (
          (!from.value || date === from.value) &&
          (!actionFilter.value || action === actionFilter.value) &&
          (!userFilter.value || user === userFilter.value) &&
          (!query ||
            (action + " " + user + " " + details).toLowerCase().includes(query))
        );
      });
      const visible = filtered.slice(0, limit);
      list.replaceChildren();
      visible.forEach(function (entry) {
        const row = document.createElement("article");
        row.className = "history-row";
        const badge = document.createElement("span");
        badge.className = "history-product-badge";
        badge.textContent =
          entry.action === "CHECKOUT"
            ? "$"
            : entry.action === "STOCK_ADDED" || entry.type === "added"
              ? "+"
              : entry.action === "STOCK_DEDUCTED"
                ? "−"
              : "•";
        const detail = document.createElement("div");
        detail.className = "history-product-name";
        const title = document.createElement("strong");
        title.textContent = (
          entry.action ||
          entry.type ||
          "Activity"
        ).replaceAll("_", " ");
        const subtitle = document.createElement("small");
        subtitle.textContent =
          entry.details || entry.name || "Inventory updated";
        detail.append(title, subtitle);
        const actor = document.createElement("span");
        actor.className = "history-actor";
        actor.textContent =
          (entry.userName || entry.actor || "Admin") +
          " · " +
          (entry.role || "Admin");
        const date = document.createElement("time");
        date.className = "history-date";
        date.dateTime = entry.timestamp || entry.date;
        date.textContent = formatDateManila(entry.timestamp || entry.date);
        row.append(badge, detail, actor, date);
        list.appendChild(row);
      });
      empty.hidden = visible.length > 0;
      empty.querySelector("h2").textContent = filtered.length
        ? "No matching activity"
        : "No activity yet";
      empty.querySelector("p").textContent = filtered.length
        ? "Try another date or filter."
        : "Actions for this business will appear here.";
      more.hidden = filtered.length <= limit;
    }
    [from, actionFilter, userFilter].forEach(function (control) {
      control.addEventListener("change", function () {
        limit = 25;
        render();
      });
    });
    search.addEventListener("input", function () {
      limit = 25;
      render();
    });
    more.addEventListener("click", function () {
      limit += 25;
      render();
    });
    window.addEventListener("storage", function (event) {
      if (event.key === stateKey) render();
    });
    window.addEventListener("townmart:business-data-updated", render);
    updateSharedProfile();
    render();
  }

  // Compress an image data URL to fit within Firestore's 1MB document limit.
  function compressImage(dataUrl, maxWidth, quality) {
    return new Promise(function (resolve) {
      if (!dataUrl) {
        resolve("");
        return;
      }
      const img = new Image();
      img.onload = function () {
        const scale = Math.min(1, maxWidth / img.width);
        const canvas = document.createElement("canvas");
        canvas.width = Math.round(img.width * scale);
        canvas.height = Math.round(img.height * scale);
        const ctx = canvas.getContext("2d");
        ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
        resolve(canvas.toDataURL("image/jpeg", quality));
      };
      img.onerror = function () {
        resolve(dataUrl);
      };
      img.src = dataUrl;
    });
  }

  function adjustPhoto(dataUrl) {
    return new Promise(function (resolve, reject) {
      const image = new Image();
      image.onerror = function () { reject(new Error("Could not open that photo.")); };
      image.onload = function () {
        const dialog = document.createElement("dialog");
        dialog.className = "app-dialog photo-adjust-dialog";
        dialog.innerHTML = '<div class="dialog-heading"><div><p class="eyebrow">PHOTO ADJUSTMENT</p><h2>Fit your picture</h2></div><button class="dialog-close" type="button" aria-label="Close">×</button></div><p class="form-note">Drag to reposition and use the slider to zoom.</p><canvas class="photo-adjust-canvas" width="640" height="640" aria-label="Picture crop preview"></canvas><label class="form-field photo-zoom-label">Zoom<input class="photo-zoom" type="range" min="1" max="3" step="0.01" value="1"></label><div class="dialog-actions"><button class="button button-cancel photo-cancel" type="button">Cancel</button><button class="button button-primary photo-apply" type="button">Use picture</button></div>';
        document.body.appendChild(dialog);
        const canvas = dialog.querySelector("canvas");
        const ctx = canvas.getContext("2d");
        const zoomInput = dialog.querySelector(".photo-zoom");
        const baseScale = Math.max(canvas.width / image.width, canvas.height / image.height);
        let zoom = 1;
        let offsetX = 0;
        let offsetY = 0;
        let pointer = null;
        let result = null;
        function draw() {
          const width = image.width * baseScale * zoom;
          const height = image.height * baseScale * zoom;
          const x = Math.max(canvas.width - width, Math.min(0, (canvas.width - width) / 2 + offsetX));
          const y = Math.max(canvas.height - height, Math.min(0, (canvas.height - height) / 2 + offsetY));
          offsetX = x - (canvas.width - width) / 2;
          offsetY = y - (canvas.height - height) / 2;
          ctx.clearRect(0, 0, canvas.width, canvas.height);
          ctx.drawImage(image, x, y, width, height);
        }
        function finish(value) {
          result = value;
          dialog.close();
        }
        canvas.addEventListener("pointerdown", function (event) {
          pointer = { id: event.pointerId, x: event.clientX, y: event.clientY };
          canvas.setPointerCapture(event.pointerId);
        });
        canvas.addEventListener("pointermove", function (event) {
          if (!pointer || pointer.id !== event.pointerId) return;
          const scale = canvas.width / canvas.getBoundingClientRect().width;
          offsetX += (event.clientX - pointer.x) * scale;
          offsetY += (event.clientY - pointer.y) * scale;
          pointer.x = event.clientX;
          pointer.y = event.clientY;
          draw();
        });
        canvas.addEventListener("pointerup", function () { pointer = null; });
        canvas.addEventListener("pointercancel", function () { pointer = null; });
        zoomInput.addEventListener("input", function () {
          zoom = Number(zoomInput.value);
          draw();
        });
        dialog.querySelector(".dialog-close").addEventListener("click", function () { finish(null); });
        dialog.querySelector(".photo-cancel").addEventListener("click", function () { finish(null); });
        dialog.querySelector(".photo-apply").addEventListener("click", function () {
          finish(canvas.toDataURL("image/jpeg", 0.86));
        });
        dialog.addEventListener("close", function () {
          dialog.remove();
          if (!result) { resolve(null); return; }
          resolve(result);
        }, { once: true });
        draw();
        dialog.showModal();
      };
      image.src = dataUrl;
    });
  }

  function initProducts() {
    const rows = document.getElementById("productTableRows");
    if (!rows) return;
    const search = document.getElementById("productSearchInput");
    const category = document.getElementById("productCategoryFilter");
    const status = document.getElementById("productStatusFilter");
    const empty = document.getElementById("productPageEmpty");
    const productDialog = document.getElementById("productDialog");
    const productForm = document.getElementById("productForm");
    const productPhotoInput = document.getElementById("productPhotoInput");
    const productPhotoPreview = document.getElementById("productPhotoPreview");
    const productPhotoHint = document.getElementById("productPhotoHint");
    const productFormMessage = document.getElementById("productFormMessage");
    const addStockDialog = document.getElementById("addStockDialog");
    const addStockForm = document.getElementById("addStockForm");
    const moveToInventoryDialog = document.getElementById("moveToInventoryDialog");
    const moveToInventoryForm = document.getElementById("moveToInventoryForm");
    const productStoreSelect = document.getElementById("productStoreInput");
    if (productStoreSelect) {
      productStoreSelect.replaceChildren();
      const storeOption = document.createElement("option");
      storeOption.value = getActiveBusiness().name;
      storeOption.textContent = getActiveBusiness().name;
      productStoreSelect.appendChild(storeOption);
    }
    let photoData = "";
    let stockProductId = "";
    let stockDirection = "IN";
    let moveProductId = "";
    let editingProductId = "";
    let productSaving = false;
    const selectedProducts = new Set();
    const removeProductsDialog = document.getElementById(
      "removeProductsConfirm",
    );
    const removeSelectedButton = document.getElementById(
      "removeSelectedProducts",
    );
    const selectAll = document.getElementById("selectAllProducts");
    function resetPhoto() {
      photoData = "";
      productPhotoInput.value = "";
      productPhotoPreview.removeAttribute("src");
      productPhotoPreview.hidden = true;
      productPhotoHint.hidden = false;
    }
    function openProductDialog() {
      editingProductId = "";
      productForm.reset();
      resetPhoto();
      document.getElementById("productExpiryDateInput").min = localDateString();
      document.getElementById("productExpiryDateInput").required = false;
      productFormMessage.textContent = "";
      document.getElementById("productDialogHeading").textContent =
        "Add Product";
      productForm.querySelector('[type="submit"]').textContent = "Add product";
      productDialog.showModal();
      document.getElementById("productNameInput").focus();
    }
    function render() {
      const products = read(keys.inventory, []).filter(function (product) {
        return product.catalogListed !== false;
      });
      const staffView = !["Admin", "Owner"].includes(getCurrentUser()?.role);
      removeSelectedButton.hidden = staffView;
      const productIds = new Set(
        products.map(function (product) {
          return product.id;
        }),
      );
      Array.from(selectedProducts).forEach(function (id) {
        if (!productIds.has(id)) selectedProducts.delete(id);
      });
      const matches = products.filter(function (product) {
        const query = search.value.trim().toLowerCase();
        const isOut = checkoutAvailableQuantity(product) === 0;
        return (
          (!query ||
            (product.name + " " + product.category + " " + product.store)
              .toLowerCase()
              .includes(query)) &&
          (!category.value || product.category === category.value) &&
          (!status.value || (status.value === "out" ? isOut : !isOut))
        );
      });
      document.getElementById("reportProductTotal").textContent = String(
        products.length,
      );
      document.getElementById("reportActiveTotal").textContent = String(
        products.filter(function (p) {
          return checkoutAvailableQuantity(p) > 0;
        }).length,
      );
      document.getElementById("reportOutTotal").textContent = String(
        products.filter(function (p) {
          return checkoutAvailableQuantity(p) === 0;
        }).length,
      );
      const savedLowStockThreshold = Number(
        read(keys.preferences, {}).lowStockThreshold ?? 5,
      );
      document.getElementById("reportLowStockTotal").textContent = String(
        products.filter(function (product) {
          const quantity = checkoutAvailableQuantity(product);
          return (
            quantity > 0 &&
            quantity <=
              Number(product.lowStockThreshold ?? savedLowStockThreshold)
          );
        }).length,
      );
      rows.replaceChildren();
      matches.forEach(function (product) {
        const row = document.createElement("tr");
        const selectCell = document.createElement("td");
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.className = "product-row-select";
        checkbox.checked = selectedProducts.has(product.id);
        checkbox.setAttribute("aria-label", "Select " + product.name);
        checkbox.addEventListener("change", function () {
          if (checkbox.checked) selectedProducts.add(product.id);
          else selectedProducts.delete(product.id);
          updateSelectionControls(matches);
        });
        selectCell.appendChild(checkbox);
        const name = document.createElement("td");
        const nameWrap = document.createElement("span");
        nameWrap.className = "product-table-name";
        if (product.photo) {
          const image = document.createElement("img");
          image.src = product.photo;
          image.alt = "";
          nameWrap.appendChild(image);
        } else {
          const icon = document.createElement("span");
          icon.className = "product-table-icon";
          icon.textContent = "▱";
          nameWrap.appendChild(icon);
        }
        nameWrap.appendChild(document.createTextNode(product.name));
        name.appendChild(nameWrap);
        const cat = document.createElement("td");
        cat.textContent = product.category;
        const price = document.createElement("td");
        price.textContent = moneyCents(
          Number.isInteger(product.priceCents)
            ? product.priceCents
            : Math.round(Number(product.price || 0) * 100),
        );
        const quantity = document.createElement("td");
        quantity.textContent = String(checkoutAvailableQuantity(product));
        const expiry = document.createElement("td");
        expiry.appendChild(stockTrackingElement(product));
        const state = document.createElement("td");
        const badge = document.createElement("span");
        const out = checkoutAvailableQuantity(product) === 0;
        const low =
          !out &&
          checkoutAvailableQuantity(product) <=
            Number(product.lowStockThreshold ?? 5);
        badge.className = "report-status" + (out ? " out" : low ? " low" : "");
        badge.textContent = out ? "Out of stock" : low ? "Low stock" : "Active";
        state.appendChild(badge);
        const action = document.createElement("td");
        const addStockButton = document.createElement("button");
        addStockButton.type = "button";
        addStockButton.className = "button button-soft add-stock-action";
        addStockButton.textContent = "＋ Add stock";
        addStockButton.addEventListener("click", function () {
          stockProductId = product.id;
          stockDirection = "IN";
          document.getElementById("addStockHeading").textContent = "Add stock batch · " + product.name;
          document.getElementById("stockProductCurrent").textContent =
            "Current quantity: " + Number(product.quantity || 0) + " units";
          document.getElementById("stockQuantityLabel").textContent = "Quantity in this batch";
          document.getElementById("stockExpiryField").hidden = false;
          document.getElementById("stockExpiryDateInput").required = true;
          document.getElementById("stockExpiryDateInput").min = localDateString();
          document.getElementById("stockExpiryDateInput").value = "";
          document.getElementById("stockQuantityInput").value = "1";
          document.getElementById("stockQuantityInput").removeAttribute("max");
          document.getElementById("addStockSubmitButton").textContent = "Save stock batch";
          addStockDialog.showModal();
        });
        action.appendChild(addStockButton);
        if (staffView) {
          const sendStockButton = document.createElement("button");
          sendStockButton.type = "button";
          sendStockButton.className = "button button-remove add-stock-action";
          sendStockButton.textContent = "− Remove stock";
          sendStockButton.disabled = Number(product.quantity || 0) < 1;
          sendStockButton.addEventListener("click", function () {
            stockProductId = product.id;
            stockDirection = "OUT";
            document.getElementById("addStockHeading").textContent = "Remove stock · " + product.name;
            document.getElementById("stockProductCurrent").textContent = "Current total stock: " + Number(product.quantity || 0) + " units. This removes units from TownMart.";
            document.getElementById("stockQuantityLabel").textContent = "Quantity to remove";
            document.getElementById("stockExpiryField").hidden = true;
            document.getElementById("stockExpiryDateInput").required = false;
            document.getElementById("stockQuantityInput").max = String(Number(product.quantity || 0));
            document.getElementById("stockQuantityInput").value = "1";
            document.getElementById("addStockSubmitButton").textContent = "Confirm removal";
            addStockDialog.showModal();
          });
          action.appendChild(sendStockButton);
        } else {
          const catalogButton = document.createElement("button");
          catalogButton.type = "button";
          catalogButton.className = "button button-soft add-stock-action";
          catalogButton.textContent = "Move to Inventory";
          catalogButton.disabled = checkoutAvailableQuantity(product) < 1;
          catalogButton.addEventListener("click", function () {
            moveProductId = product.id;
            const available = checkoutAvailableQuantity(product);
            document.getElementById("moveToInventoryHeading").textContent = "Move " + product.name + " to Inventory";
            document.getElementById("moveToInventoryAvailable").textContent = available + " units available in Products. Choose how many to move.";
            document.getElementById("moveToInventoryQuantity").max = String(available);
            document.getElementById("moveToInventoryQuantity").value = String(available > 0 ? 1 : 0);
            document.getElementById("moveToInventoryError").textContent = "";
            document.getElementById("confirmMoveToInventoryButton").disabled = available < 1;
            moveToInventoryDialog.showModal();
          });
          action.appendChild(catalogButton);
          const editButton = document.createElement("button");
          editButton.type = "button";
          editButton.className = "button button-soft add-stock-action";
          editButton.textContent = "Edit";
          editButton.addEventListener("click", function () {
            editingProductId = product.id;
            productForm.reset();
            document.getElementById("productNameInput").value = product.name;
            document.getElementById("productCategoryInput").value =
              product.category;
            document.getElementById("productStoreInput").value =
              product.store || getActiveBusiness().name;
            document.getElementById("productQuantityInput").value = String(
              product.quantity || 0,
            );
            document.getElementById("productPriceInput").value = String(
              product.price || Number(product.priceCents || 0) / 100,
            );
            photoData = product.photo || "";
            if (photoData) {
              productPhotoPreview.src = photoData;
              productPhotoPreview.hidden = false;
              productPhotoHint.hidden = true;
            }
            document.getElementById("productDialogHeading").textContent =
              "Edit Product";
            productForm.querySelector('[type="submit"]').textContent =
              "Save changes";
            productFormMessage.textContent = "";
            productDialog.showModal();
          });
          action.appendChild(editButton);
        }
        selectCell.hidden = staffView;
        row.append(selectCell, name, cat, price, quantity, expiry, state, action);
        rows.appendChild(row);
      });
      empty.hidden = matches.length > 0;
      updateSelectionControls(matches);
    }
    function updateSelectionControls(visibleProducts) {
      document.getElementById("selectedProductCount").textContent = String(
        selectedProducts.size,
      );
      removeSelectedButton.disabled = selectedProducts.size === 0;
      const visible = visibleProducts || [];
      const selectedVisible = visible.filter(function (product) {
        return selectedProducts.has(product.id);
      }).length;
      selectAll.checked =
        visible.length > 0 && selectedVisible === visible.length;
      selectAll.indeterminate =
        selectedVisible > 0 && selectedVisible < visible.length;
      selectAll.disabled =
        visible.length === 0 || !["Admin", "Owner"].includes(getCurrentUser()?.role);
      selectAll.closest("th").hidden = !["Admin", "Owner"].includes(getCurrentUser()?.role);
    }
    [search, category, status].forEach(function (control) {
      control.addEventListener(control === search ? "input" : "change", render);
    });
    window.addEventListener("storage", function (event) {
      if (event.key === stateKey) render();
    });
    document
      .getElementById("openProductDialogButton")
      .addEventListener("click", openProductDialog);
    document
      .getElementById("cancelProductButton")
      .addEventListener("click", function () {
        productDialog.close();
      });
    document
      .getElementById("closeProductDialogButton")
      .addEventListener("click", function () {
        productDialog.close();
      });
    document
      .getElementById("resetProductPhotoButton")
      .addEventListener("click", resetPhoto);
    productForm.addEventListener("reset", function () {
      window.setTimeout(resetPhoto, 0);
      productFormMessage.textContent = "";
    });
    productPhotoInput.addEventListener("change", function () {
      const file = productPhotoInput.files && productPhotoInput.files[0];
      if (!file) return;
      if (!file.type.startsWith("image/")) {
        productFormMessage.textContent = "Choose an image file.";
        resetPhoto();
        return;
      }
      if (file.size > 1200000) {
        productFormMessage.textContent = "Choose a photo smaller than 1.2 MB.";
        resetPhoto();
        return;
      }
      const reader = new FileReader();
      reader.onload = function () {
        // Compress the image to fit within Firestore's 1MB document limit.
        adjustPhoto(String(reader.result || ""))
          .then(function (adjusted) {
            return adjusted ? compressImage(adjusted, 800, 0.7) : null;
          }).then(function (compressed) {
          if (!compressed) {
            productSaving = false;
            submitButton.disabled = false;
            return;
          }
          photoData = compressed;
          productPhotoPreview.src = photoData;
          productPhotoPreview.hidden = false;
          productPhotoHint.hidden = true;
          productFormMessage.textContent = "";
        });
      };
      reader.readAsDataURL(file);
    });
    productForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (productSaving) return;
      productSaving = true;
      const submitButton = productForm.querySelector('[type="submit"]');
      submitButton.disabled = true;
      const product = {
        name: document.getElementById("productNameInput").value.trim(),
        category: document.getElementById("productCategoryInput").value,
        store: document.getElementById("productStoreInput").value,
        quantity: Number(document.getElementById("productQuantityInput").value),
        expiryDate: document.getElementById("productExpiryDateInput").value,
        price: Number(document.getElementById("productPriceInput").value),
        photo: photoData,
        // New stock starts in Inventory. An admin can allocate units to
        // Products / checkout when they are ready.
        catalogListed: editingProductId
          ? Boolean(read(keys.inventory, []).find((item) => item.id === editingProductId)?.catalogListed !== false)
          : false,
      };
      if (
        !product.name ||
        !product.category ||
        !product.store ||
        !Number.isInteger(product.quantity) ||
        product.quantity < 0 ||
        !Number.isFinite(product.price) ||
        product.price < 0
      ) {
        productSaving = false;
        submitButton.disabled = false;
        return;
      }
      if (product.quantity > 100000 || product.price > 1000000) {
        productFormMessage.textContent =
          "Use whole stock from 0 to 100,000 and a price from 0 to 1,000,000.";
        productSaving = false;
        submitButton.disabled = false;
        return;
      }
      const wasEditing = Boolean(editingProductId);
      if (!wasEditing && product.quantity > 0 && (!product.expiryDate || daysUntilDate(product.expiryDate) < 0)) {
        productFormMessage.textContent = "Choose an expiry date today or later for the starting stock.";
        productSaving = false;
        submitButton.disabled = false;
        return;
      }
      const actionText = wasEditing ? "Save these product changes?" : "Add this product to inventory?";
      if (!window.confirm(actionText + "\n\n" + product.name + " · " + product.quantity + " units · " + moneyCents(Math.round(product.price * 100)))) {
        productSaving = false;
        submitButton.disabled = false;
        return;
      }
      const result = await (wasEditing
        ? editItem(editingProductId, product)
        : addItem(product));
      if (!result.ok) {
        productFormMessage.textContent = result.error;
        productSaving = false;
        submitButton.disabled = false;
        return;
      }
      productDialog.close();
      editingProductId = "";
      productSaving = false;
      submitButton.disabled = false;
      render();
      notify(wasEditing ? "Product updated." : "Product added to Inventory. Move units to Products when they are ready for checkout.");
    });
    function closeStockDialog() {
      addStockDialog.close();
      stockProductId = "";
      document.getElementById("stockQuantityInput").removeAttribute("max");
    }
    document
      .getElementById("closeAddStockButton")
      .addEventListener("click", closeStockDialog);
    document
      .getElementById("cancelAddStockButton")
      .addEventListener("click", closeStockDialog);
    function closeMoveToInventoryDialog() {
      moveToInventoryDialog.close();
      moveProductId = "";
      document.getElementById("moveToInventoryQuantity").removeAttribute("max");
    }
    document.getElementById("closeMoveToInventoryButton").addEventListener("click", closeMoveToInventoryDialog);
    document.getElementById("cancelMoveToInventoryButton").addEventListener("click", closeMoveToInventoryDialog);
    let movingToInventory = false;
    moveToInventoryForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (movingToInventory) return;
      const quantity = Number(document.getElementById("moveToInventoryQuantity").value);
      const product = getItems(activeBusinessId()).find(function (item) { return item.id === moveProductId; });
      const available = product ? checkoutAvailableQuantity(product) : 0;
      const error = document.getElementById("moveToInventoryError");
      if (!product || !Number.isInteger(quantity) || quantity < 1 || quantity > available) {
        error.textContent = "Enter a whole quantity from 1 to " + available + ".";
        return;
      }
      movingToInventory = true;
      const submit = document.getElementById("confirmMoveToInventoryButton");
      submit.disabled = true;
      const result = await moveCheckoutStockToInventory(moveProductId, quantity);
      movingToInventory = false;
      if (!result.ok) {
        error.textContent = result.error;
        submit.disabled = false;
        return;
      }
      closeMoveToInventoryDialog();
      render();
      notify(quantity + " units moved from Products to Inventory. " + checkoutAvailableQuantity(result.item) + " remain in Products.");
      submit.disabled = false;
    });
    let addingStock = false;
    addStockForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      if (addingStock) return;
      addingStock = true;
      const submitButton = addStockForm.querySelector('[type="submit"]');
      submitButton.disabled = true;
      const quantityToAdd = Number(
        document.getElementById("stockQuantityInput").value,
      );
      const result = await adjustStock(stockProductId, quantityToAdd, stockDirection, document.getElementById("stockExpiryDateInput").value);
      if (!result.ok) {
        notify(result.error);
        addingStock = false;
        submitButton.disabled = false;
        return;
      }
      const product = result.item;
      closeStockDialog();
      render();
      notify((stockDirection === "OUT" ? "Removed " : "Put back ") + quantityToAdd + " units of " + product.name + ".");
      addingStock = false;
      submitButton.disabled = false;
    });
    selectAll.addEventListener("change", function () {
      const products = read(keys.inventory, []);
      const query = search.value.trim().toLowerCase();
      const visible = products.filter(function (product) {
        const isOut = Number(product.quantity || 0) === 0;
        return (
          (!query ||
            (product.name + " " + product.category + " " + product.store)
              .toLowerCase()
              .includes(query)) &&
          (!category.value || product.category === category.value) &&
          (!status.value || (status.value === "out" ? isOut : !isOut))
        );
      });
      visible.forEach(function (product) {
        if (selectAll.checked) selectedProducts.add(product.id);
        else selectedProducts.delete(product.id);
      });
      render();
    });
    removeSelectedButton.addEventListener("click", function () {
      if (!selectedProducts.size) return;
      const chosen = read(keys.inventory, []).filter(function (product) {
        return selectedProducts.has(product.id);
      });
      document.getElementById("removeProductsConfirmText").textContent =
        "Remove " +
        chosen.length +
        (chosen.length === 1 ? " product from" : " products from") +
        " your inventory? This action cannot be undone.";
      removeProductsDialog.showModal();
    });
    document
      .getElementById("cancelRemoveProducts")
      .addEventListener("click", function () {
        removeProductsDialog.close();
      });
    document
      .getElementById("confirmRemoveProducts")
      .addEventListener("click", async function () {
        if (!can(getCurrentUser()?.role, "product.delete")) {
          notify("You don't have access to remove products.");
          return;
        }
        const result = await removeItems(Array.from(selectedProducts));
        if (!result.ok) {
          notify(result.error);
          return;
        }
        const chosen = result.removed;
        if (!chosen.length) {
          removeProductsDialog.close();
          return;
        }
        selectedProducts.clear();
        removeProductsDialog.close();
        render();
        notify(
          chosen.length +
            (chosen.length === 1 ? " product removed." : " products removed."),
        );
      });
    updateSharedProfile();
    setAvatar(
      document.getElementById("productHeaderAvatar"),
      currentAccountProfile(),
    );
    window.addEventListener("townmart:products-updated", render);
    render();
  }

  function initCheckout() {
    const grid = document.getElementById("checkoutProductGrid");
    if (!grid) return;
    const search = document.getElementById("checkoutSearch");
    const category = document.getElementById("checkoutCategory");
    const cart = new Map();
    function renderProducts() {
      const products = getItems(activeBusinessId()).filter(function (product) {
        return product.catalogListed !== false;
      });
      const available = products.filter(function (product) {
        return checkoutAvailableQuantity(product) > 0;
      });
      const query = search.value.trim().toLowerCase();
      const visible = products.filter(function (product) {
        return (
          (!query ||
            (product.name + " " + product.category)
              .toLowerCase()
              .includes(query)) &&
          (!category.value || product.category === category.value)
        );
      });
      document.getElementById("checkoutProductCount").textContent =
        available.length +
        (available.length === 1 ? " product available" : " products available");
      document.getElementById("checkoutNoProducts").hidden = visible.length > 0;
      if (!visible.length)
        document.getElementById("checkoutNoProducts").textContent =
          available.length
            ? "No products match your search."
            : "All products are out of stock. Restock to continue.";
      grid.replaceChildren();
      visible.forEach(function (product) {
        const card = document.createElement("button");
        card.type = "button";
        const availableQuantity = checkoutAvailableQuantity(product);
        const outOfStock = availableQuantity < 1;
        card.className =
          "checkout-product-card" + (outOfStock ? " out-of-stock" : "");
        card.disabled = outOfStock;
        const image = document.createElement("span");
        image.className = "checkout-product-image";
        if (product.photo) {
          const photo = document.createElement("img");
          photo.src = product.photo;
          photo.alt = "";
          image.appendChild(photo);
        } else image.textContent = "▱";
        const details = document.createElement("span");
        details.className = "checkout-product-details";
        const name = document.createElement("strong");
        name.textContent = product.name;
        const meta = document.createElement("small");
        meta.textContent =
          product.category + " · " + availableQuantity + " available";
        const price = document.createElement("b");
        price.textContent = moneyCents(
          Number.isInteger(product.priceCents)
            ? product.priceCents
            : Math.round(Number(product.price || 0) * 100),
        );
        details.append(name, meta, price);
        const add = document.createElement("span");
        add.className = "checkout-add-mark";
        add.textContent = cart.has(product.id)
          ? "＋ " + cart.get(product.id)
          : "＋ Add";
        card.append(image, details, add);
        card.addEventListener("click", function () {
          const line = cart.get(product.id) || { id: product.id, quantity: 0 };
          if (line.quantity < availableQuantity) line.quantity++;
          cart.set(product.id, line);
          renderProducts();
          renderCart();
        });
        grid.appendChild(card);
      });
    }
    function renderCart() {
      const items = document.getElementById("checkoutCartItems");
      items.replaceChildren();
      const products = getItems(activeBusinessId());
      let total = 0;
      let count = 0;
      Array.from(cart.entries()).forEach(function (entry) {
        const product = products.find(function (item) {
          return item.id === entry[0];
        });
        const availableQuantity = product ? checkoutAvailableQuantity(product) : 0;
        if (!product || availableQuantity <= 0) {
          cart.delete(entry[0]);
          return;
        }
        entry[1].quantity = Math.min(
          entry[1].quantity,
          availableQuantity,
        );
        const unitCents = Number.isInteger(product.priceCents)
          ? product.priceCents
          : Math.round(Number(product.price || 0) * 100);
        const lineTotal = unitCents * entry[1].quantity;
        total += lineTotal;
        count += entry[1].quantity;
        const row = document.createElement("div");
        row.className = "checkout-cart-item";
        const info = document.createElement("div");
        info.className = "checkout-cart-info";
        const name = document.createElement("strong");
        name.textContent = product.name;
        const price = document.createElement("small");
        price.textContent =
          moneyCents(unitCents) + " each · " + availableQuantity + " available";
        info.append(name, price);
        const controls = document.createElement("div");
        controls.className = "checkout-quantity-controls";
        const minus = document.createElement("button");
        minus.type = "button";
        minus.textContent = "−";
        minus.setAttribute(
          "aria-label",
          "Decrease " + product.name + " quantity",
        );
        const quantity = document.createElement("input");
        quantity.type = "number";
        quantity.min = "1";
        quantity.step = "1";
        quantity.max = String(availableQuantity);
        quantity.value = String(entry[1].quantity);
        quantity.setAttribute("aria-label", product.name + " quantity");
        const plus = document.createElement("button");
        plus.type = "button";
        plus.textContent = "+";
        plus.setAttribute(
          "aria-label",
          "Increase " + product.name + " quantity",
        );
        plus.disabled = entry[1].quantity >= availableQuantity;
        minus.addEventListener("click", function () {
          if (entry[1].quantity <= 1) cart.delete(product.id);
          else entry[1].quantity--;
          renderCart();
          renderProducts();
        });
        plus.addEventListener("click", function () {
          if (entry[1].quantity < availableQuantity) entry[1].quantity++;
          renderCart();
          renderProducts();
        });
        quantity.addEventListener("change", function () {
          const next = Number(quantity.value);
          if (
            !Number.isInteger(next) ||
            next < 1 ||
            next > availableQuantity
          ) {
            notify(
              "Enter a whole quantity from 1 to " + availableQuantity + ".",
            );
            quantity.value = String(entry[1].quantity);
            return;
          }
          entry[1].quantity = next;
          renderCart();
          renderProducts();
        });
        controls.append(minus, quantity, plus);
        const amount = document.createElement("b");
        amount.className = "checkout-line-total";
        amount.textContent = moneyCents(lineTotal);
        row.append(info, controls, amount);
        items.appendChild(row);
      });
      if (!cart.size) {
        const empty = document.createElement("p");
        empty.className = "checkout-cart-empty";
        empty.textContent = "Select a product to add it to this checkout.";
        items.appendChild(empty);
      }
      window.inventoryCartCount = count;
      document.getElementById("checkoutTotal").textContent = moneyCents(total);
      document.getElementById("completeCheckout").disabled = count === 0;
    }
    search.addEventListener("input", renderProducts);
    category.addEventListener("change", renderProducts);
    window.addEventListener("townmart:products-updated", function () {
      renderProducts();
      renderCart();
    });
    document
      .getElementById("clearCheckout")
      .addEventListener("click", function () {
        cart.clear();
        renderProducts();
        renderCart();
      });
    let checkoutSubmitting = false;
    document
      .getElementById("completeCheckout")
      .addEventListener("click", async function () {
        if (checkoutSubmitting || !cart.size) return;
        const cartLines = Array.from(cart.entries()).map(function (entry) {
          return { id: entry[0], quantity: entry[1].quantity };
        });
        const checkoutItems = getItems(activeBusinessId());
        const cartTotal = cartLines.reduce(function (sum, line) {
          const item = checkoutItems.find(function (product) { return product.id === line.id; });
          return sum + (item ? (Number.isInteger(item.priceCents) ? item.priceCents : Math.round(Number(item.price || 0) * 100)) * line.quantity : 0);
        }, 0);
        if (!window.confirm("Complete this checkout?\n\n" + cart.size + " product type(s) · " + moneyCents(cartTotal))) return;
        checkoutSubmitting = true;
        const button = document.getElementById("completeCheckout");
        button.disabled = true;
        const result = await createSale(cartLines);
        checkoutSubmitting = false;
        if (!result.ok) {
          notify(result.error);
          button.disabled = false;
          return;
        }
        cart.clear();
        renderProducts();
        renderCart();
        notify(
          "Checkout complete · " +
            moneyCents(result.sale.totalCents) +
            " recorded.",
        );
      });
    window.addEventListener("storage", function (event) {
      if (event.key === stateKey) {
        renderProducts();
        renderCart();
      }
    });
    updateSharedProfile();
    setAvatar(
      document.getElementById("checkoutHeaderAvatar"),
      currentAccountProfile(),
    );
    renderProducts();
    renderCart();
  }

  function syncActiveBusinessProducts() {
    if (typeof window.subscribeProductsFromFirestore !== "function") return;
    const businessId = activeBusinessId();
    let initialProductsSnapshotHandled = false;
    let migratingLocalProducts = false;
    window.subscribeProductsFromFirestore(businessId, function (products) {
      const business = getState().businesses[businessId];
      if (!business) return;
      if (migratingLocalProducts) return;
      const localItems = business.items || [];
      if (!initialProductsSnapshotHandled && products.length === 0 && localItems.length > 0 && remoteAccountMode) {
        initialProductsSnapshotHandled = true;
        business.items = [];
        persistState();
        window.dispatchEvent(new Event("townmart:products-updated"));
        return;
      }
      if (!initialProductsSnapshotHandled && products.length === 0 && localItems.length > 0 && typeof window.saveProductToFirestore === "function") {
        initialProductsSnapshotHandled = true;
        migratingLocalProducts = true;
        Promise.all(localItems.map(function (item) {
          return window.saveProductToFirestore(businessId, item);
        })).then(async function () {
          const sharedItems = typeof window.loadProductsFromFirestore === "function"
            ? await window.loadProductsFromFirestore(businessId)
            : null;
          business.items = (sharedItems || localItems).map(function (product) {
            return Object.assign({ businessId: businessId }, product);
          });
          persistState();
          window.dispatchEvent(new Event("townmart:products-updated"));
        }).catch(function (error) {
          console.warn("Could not sync existing inventory to shared storage:", error);
          notify("Existing inventory could not be shared. Check the connection and try again.");
        }).finally(function () {
          migratingLocalProducts = false;
        });
        return;
      }
      initialProductsSnapshotHandled = true;
      business.items = products.map(function (product) {
        return Object.assign({ businessId: businessId }, product);
      });
      persistState();
      window.dispatchEvent(new Event("townmart:products-updated"));
    }, function (error) {
      console.warn("Could not receive shared inventory:", error);
      notify("Shared inventory could not be refreshed. Check your connection.");
    });
    if (typeof window.subscribeSalesFromFirestore === "function") {
      window.subscribeSalesFromFirestore(businessId, function (sales) {
        const business = getState().businesses[businessId];
        if (!business) return;
        const remoteIds = new Set(sales.map(function (sale) { return sale.id; }));
        const localOnlySales = (remoteAccountMode ? [] : business.sales || []).filter(function (sale) {
          return !remoteIds.has(sale.id);
        });
        business.sales = sales.concat(localOnlySales).sort(function (a, b) {
          return new Date(b.timestamp || b.date || 0) - new Date(a.timestamp || a.date || 0);
        });
        persistState();
        window.dispatchEvent(new Event("townmart:business-data-updated"));
      }, function (error) {
        console.warn("Could not receive shared sales:", error);
      });
    }
    if (typeof window.subscribeHistoryFromFirestore === "function") {
      window.subscribeHistoryFromFirestore(businessId, function (history) {
        const business = getState().businesses[businessId];
        if (!business) return;
        const remoteIds = new Set(history.map(function (entry) { return entry.id; }));
        const localOnlyHistory = (remoteAccountMode ? [] : business.history || []).filter(function (entry) {
          return !remoteIds.has(entry.id);
        });
        business.history = history.concat(localOnlyHistory).sort(function (a, b) {
          return new Date(b.timestamp || b.date || 0) - new Date(a.timestamp || a.date || 0);
        });
        persistState();
        window.dispatchEvent(new Event("townmart:business-data-updated"));
      }, function (error) {
        console.warn("Could not receive shared activity history:", error);
      });
    }
  }

  function initPanel() {
    const views = Array.from(document.querySelectorAll("[data-panel-view]"));
    if (!views.length) return;
    const buttons = Array.from(
      document.querySelectorAll("[data-panel-target]"),
    );
    const accountsList = document.getElementById("accountList");
    const accountEmpty = document.getElementById("emptyAccounts");
    const requestList = document.getElementById("requestList");
    const requestEmpty = document.getElementById("emptyRequests");
    let remoteRequests = null;
    let ownerStaffSyncStarted = false;
    let seenInitialRequests = false;
    let lastPendingRequestIds = new Set();
    const accountDialog = document.getElementById("accountDialog");
    let profilePhoto = "";
    const profileForm = document.getElementById("profileSettingsForm");
    const profileNameInput = document.getElementById("profileNameInput");
    const profileEmailInput = document.getElementById("profileEmailInput");
    const profilePhotoPreview = document.getElementById(
      "profilePicturePreview",
    );

    function showView(viewId, updateHash) {
      let target = document.getElementById(viewId) ? viewId : "accountsView";
      if (!["Admin", "Owner"].includes(getCurrentUser()?.role) && target !== "settingsView") target = "settingsView";
      views.forEach(function (view) {
        const active = view.id === target;
        view.hidden = !active;
        view.classList.toggle("active", active);
      });
      buttons.forEach(function (button) {
        const active = button.dataset.panelTarget === target;
        button.classList.toggle("active", active);
        button.setAttribute("aria-current", active ? "page" : "false");
      });
      if (updateHash) history.replaceState(null, "", "#" + target);
      if (target === "reportsView") {
        try {
          renderReport();
        } catch (err) {
          console.error("Report render failed:", err);
        }
      }
    }
    const isTeamAdmin = getCurrentUser()?.role === "Admin";
    const canManageWorkspace = ["Admin", "Owner"].includes(getCurrentUser()?.role);
    ["panelAccountsNavButton", "panelRequestsNavButton", "panelReportsNavButton"].forEach(function (id) {
      const button = document.getElementById(id);
      if (button) button.hidden = !canManageWorkspace;
    });
    const ownerAccountCard = document.getElementById("businessOwnerAccountsCard");
    if (ownerAccountCard) ownerAccountCard.hidden = !isTeamAdmin;
    window.addEventListener("townmart:business-data-updated", function () {
      const reports = document.getElementById("reportsView");
      if (reports && !reports.hidden) renderReport();
    });

    let reportPeriodOffset = 0;
    function renderReport() {
      const allSales = read("townMartSales", []);
      const period =
        document.querySelector("[data-sales-period].active")?.dataset
          .salesPeriod || "week";
      const now = new Date();
      let start;
      let end;
      let buckets = [];
      if (period === "day") {
        start = new Date(now);
        start.setHours(0, 0, 0, 0);
        start.setDate(start.getDate() + reportPeriodOffset);
        end = new Date(start);
        end.setDate(end.getDate() + 1);
        for (let hour = 0; hour < 24; hour++)
          buckets.push({
            key: hour,
            label: (hour % 12 || 12) + (hour < 12 ? "a" : "p"),
            total: 0,
          });
      } else if (period === "week") {
        start = new Date(now);
        start.setHours(0, 0, 0, 0);
        start.setDate(
          start.getDate() - ((start.getDay() + 6) % 7) + reportPeriodOffset * 7,
        );
        end = new Date(start);
        end.setDate(end.getDate() + 7);
        for (let day = 0; day < 7; day++) {
          const date = new Date(start);
          date.setDate(date.getDate() + day);
          buckets.push({
            key: date.toDateString(),
            label: date.toLocaleDateString(undefined, { weekday: "short" }),
            total: 0,
          });
        }
      } else if (period === "month") {
        start = new Date(
          now.getFullYear(),
          now.getMonth() + reportPeriodOffset,
          1,
        );
        end = new Date(start.getFullYear(), start.getMonth() + 1, 1);
        for (
          let day = 0;
          day <
          new Date(start.getFullYear(), start.getMonth() + 1, 0).getDate();
          day++
        ) {
          const date = new Date(start.getFullYear(), start.getMonth(), day + 1);
          buckets.push({
            key: date.toDateString(),
            label: String(day + 1),
            total: 0,
          });
        }
      } else {
        start = new Date(now.getFullYear() + reportPeriodOffset, 0, 1);
        end = new Date(start.getFullYear() + 1, 0, 1);
        for (let month = 0; month < 12; month++) {
          const date = new Date(start.getFullYear(), month, 1);
          buckets.push({
            key: date.getFullYear() + "-" + date.getMonth(),
            label: date.toLocaleDateString(undefined, { month: "short" }),
            total: 0,
          });
        }
      }
      const formatDate = function (date) {
        return date.toLocaleDateString(undefined, {
          month: "short",
          day: "numeric",
          year: "numeric",
        });
      };
      const current = reportPeriodOffset === 0;
      const periodName = {
        day: "day",
        week: "week",
        month: "month",
        year: "year",
      }[period];
      const rangeLabel = current
        ? "This " + periodName
        : formatDate(start) + " – " + formatDate(new Date(end.getTime() - 1));
      document.getElementById("reportPeriodLabel").textContent = rangeLabel;
      document.getElementById("salesPeriodCaption").textContent =
        "Sales " + (current ? "this " + periodName : "for " + rangeLabel);
      document.getElementById("salesPeriodPrevious").disabled = false;
      document.getElementById("salesPeriodNext").disabled = current;

      const sales = allSales.filter(function (sale) {
        const date = new Date(
          sale.timestamp || sale.date || sale.createdAt || sale.soldAt || "",
        );
        return !Number.isNaN(date.getTime()) && date >= start && date < end;
      });
      const saleAmount = function (sale) {
        if (Number.isInteger(sale.totalCents)) return sale.totalCents / 100;
        if (Array.isArray(sale.items))
          return sale.items.reduce(function (sum, item) {
            return (
              sum +
              (Number(item.subtotalCents) / 100 ||
                Number(item.unitPriceSnapshot || item.price || 0) *
                  Number(item.qty || item.quantity || 0))
            );
          }, 0);
        const quantity = Number(sale.quantity || sale.itemsSold || 1);
        return Number(
          sale.total || sale.amount || Number(sale.price || 0) * quantity,
        );
      };
      const totalSales = sales.reduce(function (sum, sale) {
        return sum + saleAmount(sale);
      }, 0);
      const orderIds = new Set(
        sales.map(function (sale, index) {
          return (
            sale.orderId ||
            sale.transactionId ||
            sale.id ||
            (sale.productId || sale.productName || sale.name || "sale") +
              "-" +
              index
          );
        }),
      );
      document.getElementById("reportTotalSales").textContent = moneyCents(
        Math.round(totalSales * 100),
      );
      document.getElementById("reportTotalOrders").textContent = String(
        orderIds.size,
      );
      document.getElementById("reportSummaryText").textContent = sales.length
        ? "Average order value: " +
          moneyCents(Math.round((totalSales / orderIds.size) * 100))
        : "No checkout sales recorded for this period yet.";

      const totals = new Map();
      sales.forEach(function (sale) {
        const saleItems = Array.isArray(sale.items)
          ? sale.items
          : [
              {
                itemId: sale.productId,
                nameSnapshot: sale.productName || sale.name || "Product",
                qty: sale.quantity || sale.itemsSold || 1,
                subtotalCents: Math.round(
                  Number(
                    sale.total ||
                      sale.amount ||
                      Number(sale.price || 0) * Number(sale.quantity || 1),
                  ) * 100,
                ),
              },
            ];
        saleItems.forEach(function (line) {
          const name =
            line.nameSnapshot || line.productName || line.name || "Product";
          const id = line.itemId || line.productId || name;
          const item = totals.get(id) || {
            id: id,
            name: name,
            quantity: 0,
            amount: 0,
          };
          item.quantity += Number(line.qty || line.quantity || 1);
          item.amount +=
            Number(line.subtotalCents) / 100 ||
            Number(line.subtotal || line.total || 0);
          totals.set(id, item);
        });
      });
      const ranked = Array.from(totals.values()).sort(function (a, b) {
        return b.quantity - a.quantity || b.amount - a.amount;
      });
      const rows = document.getElementById("topSellingRows");
      rows.replaceChildren();
      ranked.slice(0, 8).forEach(function (product, index) {
        const row = document.createElement("tr");
        [
          String(index + 1),
          product.name,
          String(product.quantity),
          moneyCents(Math.round(product.amount * 100)),
        ].forEach(function (value) {
          const cell = document.createElement("td");
          cell.textContent = value;
          row.appendChild(cell);
        });
        rows.appendChild(row);
      });
      document.getElementById("topSellingEmpty").hidden = ranked.length > 0;

      const bucketMap = new Map(
        buckets.map(function (bucket) {
          return [bucket.key, bucket];
        }),
      );
      sales.forEach(function (sale) {
        const date = new Date(
          sale.timestamp || sale.date || sale.createdAt || sale.soldAt || "",
        );
        const key =
          period === "day"
            ? date.getHours()
            : period === "week" || period === "month"
              ? date.toDateString()
              : date.getFullYear() + "-" + date.getMonth();
        const bucket = bucketMap.get(key);
        if (bucket) bucket.total += saleAmount(sale);
      });
      const chart = document.getElementById("salesChart");
      chart.replaceChildren();
      const max = Math.max(
        1,
        ...buckets.map(function (bucket) {
          return bucket.total;
        }),
      );
      buckets.forEach(function (bucket) {
        const item = document.createElement("div");
        item.className = "sales-chart-column";
        const bar = document.createElement("span");
        bar.className = "sales-chart-bar";
        bar.style.height = bucket.total
          ? Math.max(4, (bucket.total / max) * 125) + "px"
          : "0px";
        bar.title =
          bucket.label + ": " + moneyCents(Math.round(bucket.total * 100));
        const label = document.createElement("small");
        label.textContent = bucket.label;
        item.append(bar, label);
        chart.appendChild(item);
      });
      document.getElementById("salesGraphEmpty").hidden = sales.length > 0;
      try {
        renderBestDay();
      } catch (err) {
        console.error("Best-day render failed:", err);
      }
    }
    function renderBestDay() {
      const allSales = read(keys.sales, []);
      const range = document.getElementById("bestDayRange");
      const productSelect = document.getElementById("bestDayProduct");
      const chart = document.getElementById("bestDayChart");
      const legend = document.getElementById("bestDayLegend");
      const summary = document.getElementById("bestDaySummary");
      const empty = document.getElementById("bestDayEmpty");
      const now = new Date();
      const manilaParts = function (date) {
        return new Intl.DateTimeFormat("en-CA", {
          timeZone: "Asia/Manila",
          year: "numeric",
          month: "2-digit",
          day: "2-digit",
          weekday: "long",
        })
          .formatToParts(date)
          .reduce(function (out, part) {
            out[part.type] = part.value;
            return out;
          }, {});
      };
      let start = null;
      if (range.value === "7" || range.value === "30") {
        start = new Date(now);
        start.setDate(start.getDate() - Number(range.value));
      }
      const monthNow = manilaParts(now);
      const sales = allSales.filter(function (sale) {
        const date = new Date(sale.timestamp || sale.date || "");
        if (Number.isNaN(date.getTime())) return false;
        if (start && date < start) return false;
        if (range.value === "month") {
          const parts = manilaParts(date);
          return parts.year === monthNow.year && parts.month === monthNow.month;
        }
        return true;
      });
      const totals = new Map();
      sales.forEach(function (sale) {
        const lines = Array.isArray(sale.items)
          ? sale.items
          : [
              {
                itemId: sale.productId,
                nameSnapshot: sale.productName || sale.name || "Product",
                qty: sale.quantity || 1,
              },
            ];
        lines.forEach(function (line) {
          const id = line.itemId || line.productId || line.nameSnapshot;
          const item = totals.get(id) || {
            id: id,
            name:
              line.nameSnapshot || line.productName || line.name || "Product",
            days: [0, 0, 0, 0, 0, 0, 0],
          };
          const weekday = manilaParts(
            new Date(sale.timestamp || sale.date),
          ).weekday;
          const dayIndex = [
            "Monday",
            "Tuesday",
            "Wednesday",
            "Thursday",
            "Friday",
            "Saturday",
            "Sunday",
          ].indexOf(weekday);
          if (dayIndex >= 0)
            item.days[dayIndex] += Number(line.qty || line.quantity || 1);
          totals.set(id, item);
        });
      });
      const products = Array.from(totals.values())
        .sort(function (a, b) {
          return (
            b.days.reduce((x, y) => x + y, 0) -
            a.days.reduce((x, y) => x + y, 0)
          );
        })
        .slice(0, 5);
      const previous = productSelect.value;
      productSelect.replaceChildren();
      const allOption = document.createElement("option");
      allOption.value = "all";
      allOption.textContent = "All top products";
      productSelect.appendChild(allOption);
      products.forEach(function (item) {
        const option = document.createElement("option");
        option.value = item.id;
        option.textContent = item.name;
        productSelect.appendChild(option);
      });
      productSelect.value = products.some(function (item) {
        return item.id === previous;
      })
        ? previous
        : "all";
      const selected = products.filter(function (item) {
        return productSelect.value === "all" || item.id === productSelect.value;
      });
      chart.replaceChildren();
      legend.replaceChildren();
      summary.replaceChildren();
      empty.hidden = sales.length > 0;
      if (!sales.length) return;
      const palette = ["#d87513", "#71834e", "#4b87a5", "#a35b87", "#d6a321"];
      const days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
      const fullDays = [
        "Monday",
        "Tuesday",
        "Wednesday",
        "Thursday",
        "Friday",
        "Saturday",
        "Sunday",
      ];
      const max = Math.max(
        1,
        ...selected.flatMap(function (item) {
          return item.days;
        }),
      );
      chart.style.setProperty("--bar-count", String(selected.length));
      days.forEach(function (day, index) {
        const group = document.createElement("div");
        group.className = "best-day-group";
        const bars = document.createElement("div");
        bars.className = "best-day-bars";
        selected.forEach(function (item) {
          const bar = document.createElement("span");
          bar.className = "best-day-bar";
          const value = item.days[index];
          bar.style.height =
            (value ? Math.max(2, (value / max) * 140) : 0) + "px";
          bar.style.backgroundColor = palette[products.indexOf(item)];
          bar.title = item.name + " · " + day + ": " + value + " units";
          bar.setAttribute("aria-label", bar.title);
          bars.appendChild(bar);
        });
        const label = document.createElement("small");
        label.textContent = day;
        group.append(bars, label);
        chart.appendChild(group);
      });
      selected.forEach(function (item) {
        const key = products.indexOf(item);
        const entry = document.createElement("span");
        entry.className = "best-day-legend-item";
        const swatch = document.createElement("i");
        swatch.style.backgroundColor = palette[key];
        const name = document.createElement("span");
        name.textContent = item.name;
        entry.append(swatch, name);
        legend.appendChild(entry);
        const best = Math.max(...item.days);
        const bestDays = item.days
          .map(function (value, index) {
            return value === best ? fullDays[index] : null;
          })
          .filter(Boolean);
        const line = document.createElement("p");
        line.textContent =
          item.name +
          " sells best on " +
          bestDays.join(" and ") +
          " (" +
          best +
          " units)";
        summary.appendChild(line);
      });
    }

    document
      .getElementById("bestDayRange")
      .addEventListener("change", renderBestDay);
    document
      .getElementById("bestDayProduct")
      .addEventListener("change", renderBestDay);
    document
      .getElementById("refreshReportButton")
      .addEventListener("click", renderReport);
    document
      .getElementById("salesPeriodPrevious")
      .addEventListener("click", function () {
        reportPeriodOffset--;
        renderReport();
      });
    document
      .getElementById("salesPeriodNext")
      .addEventListener("click", function () {
        if (reportPeriodOffset < 0) reportPeriodOffset++;
        renderReport();
      });
    document.querySelectorAll("[data-sales-period]").forEach(function (button) {
      button.addEventListener("click", function () {
        document
          .querySelectorAll("[data-sales-period]")
          .forEach(function (control) {
            const active = control === button;
            control.classList.toggle("active", active);
            control.setAttribute("aria-pressed", String(active));
          });
        reportPeriodOffset = 0;
        renderReport();
      });
    });
    window.addEventListener("storage", function (event) {
      if (event.key === stateKey) renderReport();
    });

    function renderAccounts() {
      const accounts = read(keys.accounts, []);
      const query = (document.getElementById("accountSearchInput").value || "")
        .trim()
        .toLowerCase();
      const visible = accounts.filter(function (account) {
        return (account.name + " " + account.email + " " + account.role)
          .toLowerCase()
          .includes(query);
      });
      accountsList.replaceChildren();
      accountEmpty.hidden = accounts.length > 0;
      accountsList.hidden = visible.length === 0;
      if (accounts.length && !visible.length) {
        accountEmpty.hidden = false;
        accountEmpty.querySelector("h2").textContent = "No matching accounts";
        accountEmpty.querySelector("p").textContent =
          "Try a different name or email.";
        accountEmpty.querySelector("#emptyCreateAccountButton").hidden = true;
      } else if (!accounts.length) {
        accountEmpty.querySelector("h2").textContent = "No staff accounts yet";
        accountEmpty.querySelector("p").textContent =
          "Create an account to add a staff member to the panel.";
        accountEmpty.querySelector("#emptyCreateAccountButton").hidden = false;
      }
      visible.forEach(function (account) {
        const row = document.createElement("article");
        row.className = "account-row";
        const avatar = document.createElement("span");
        avatar.className = "account-row-avatar";
        avatar.textContent = initials(account.name);
        const identity = document.createElement("div");
        identity.className = "account-identity";
        const name = document.createElement("strong");
        name.textContent = account.name;
        const email = document.createElement("small");
        email.textContent = account.email;
        const username = document.createElement("small");
        username.textContent = "@" + (account.username || "");
        identity.append(name, email, username);
        const role = document.createElement("span");
        role.className = "account-role";
        role.textContent = account.role;
        const stateButton = document.createElement("button");
        stateButton.type = "button";
        stateButton.className = "button button-soft account-state-button";
        stateButton.textContent =
          account.active === false ? "Enable" : "Disable";
        stateButton.addEventListener("click", async function () {
          stateButton.disabled = true;
          const result = await setAccountActive(account.id, account.active === false);
          stateButton.disabled = false;
          if (!result.ok) {
            notify(result.error);
            return;
          }
          renderAccounts();
          notify(
            account.active === false ? "Account enabled." : "Account disabled.",
          );
        });
        const resetButton = document.createElement("button");
        resetButton.type = "button";
        resetButton.className = "button button-soft";
        resetButton.textContent = account.uid && typeof window.sendAccountPasswordReset === "function" ? "Send reset email" : "Reset password";
        resetButton.addEventListener("click", async function () {
          if (account.uid && typeof window.sendAccountPasswordReset === "function") {
            resetButton.disabled = true;
            try {
              await window.sendAccountPasswordReset(account.email);
              notify("Password reset email sent to " + account.email + ".");
            } catch (error) {
              notify(error.message || "Could not send the password reset email.");
            } finally { resetButton.disabled = false; }
            return;
          }
          const nextPassword = window.prompt("Enter a new password (at least 8 characters):");
          if (nextPassword === null) return;
          const result = resetStaffPassword(account.id, nextPassword);
          if (!result.ok) { notify(result.error); return; }
          notify("Password reset.");
        });
        row.append(avatar, identity, role, stateButton, resetButton);
        accountsList.appendChild(row);
      });
    }

    function loadBusinessStaffAccounts() {
      const owner = getCurrentUser();
      if (ownerStaffSyncStarted || owner?.role !== "Owner" || !window.auth?.currentUser || typeof window.listBusinessStaffAccounts !== "function") return;
      ownerStaffSyncStarted = true;
      window.listBusinessStaffAccounts(owner.businessIds || []).then(function (remoteAccounts) {
        const state = getState();
        remoteAccounts.forEach(function (remote) {
          const existing = state.users.find(function (account) {
            return account.uid === remote.uid || account.id === remote.uid ||
              String(account.email || "").toLowerCase() === String(remote.email || "").toLowerCase();
          });
          if (existing) {
            const localId = existing.id;
            Object.assign(existing, remote, { id: localId, uid: remote.uid });
          } else {
            state.users.push(Object.assign({}, remote, { id: remote.uid }));
          }
        });
        persistState();
        renderAccounts();
      }).catch(function (error) {
        ownerStaffSyncStarted = false;
        notify(error.message || "Could not load staff accounts from your businesses.");
      });
    }

    function renderBusinessList() {
      const list = document.getElementById("businessSettingsList");
      if (!list) return;
      list.replaceChildren();
      const user = getCurrentUser();
      Object.values(getState().businesses).filter(function (business) {
        return user?.role === "Admin" || (user?.businessIds || []).includes(business.id);
      }).forEach(function (business) {
        const row = document.createElement("div");
        row.className = "business-setting-row";
        const info = document.createElement("div");
        const name = document.createElement("strong");
        name.textContent = business.name;
        const date = document.createElement("small");
        date.textContent = business.id === activeBusinessId()
          ? "Default store · Created " +
            new Intl.DateTimeFormat("en-US", {
              timeZone: "Asia/Manila",
              month: "short",
              day: "numeric",
              year: "numeric",
            }).format(new Date(business.createdAt))
          : "Created " +
          new Intl.DateTimeFormat("en-US", {
            timeZone: "Asia/Manila",
            month: "short",
            day: "numeric",
            year: "numeric",
          }).format(new Date(business.createdAt));
        info.append(name, date);
        const rename = document.createElement("button");
        rename.type = "button";
        rename.className = "button button-soft";
        rename.textContent = "Rename";
        rename.addEventListener("click", async function () {
          const value = window.prompt(
            "Rename business (2–40 characters):",
            business.name,
          );
          if (value === null) return;
          const nextName = value.trim();
          if (nextName.length < 2 || nextName.length > 40) {
            notify("Business names must be 2 to 40 characters.");
            return;
          }
          if (
            Object.values(getState().businesses).some(function (item) {
              return (
                item.id !== business.id &&
                item.name.toLowerCase() === nextName.toLowerCase()
              );
            })
          ) {
            notify("That business name is already in use.");
            return;
          }
          rename.disabled = true;
          const result = await renameBusiness(business.id, nextName);
          rename.disabled = false;
          if (!result.ok) {
            notify(result.error);
            return;
          }
          renderBusinessList();
          updateBusinessControls();
          notify("Business renamed.");
        });
        const setDefault = document.createElement("button");
        setDefault.type = "button";
        setDefault.className = "button button-soft";
        setDefault.textContent = business.id === activeBusinessId()
          ? "Default store"
          : "Set as default";
        setDefault.disabled = business.id === activeBusinessId();
        setDefault.addEventListener("click", function () {
          memoryBusinessId = business.id;
          try {
            localStorage.setItem("inventoryActiveBusiness", business.id);
          } catch (error) {
            persistTabFallback();
          }
          updateBusinessControls();
          renderBusinessList();
          notify("Default store updated.");
        });
        row.append(info, setDefault, rename);
        list.appendChild(row);
      });
    }
    function renderBusinessOwners() {
      const list = document.getElementById("businessOwnerList");
      if (!list) return;
      list.replaceChildren();
      getState().users.filter(function (account) { return account.role === "Owner"; }).forEach(function (account) {
        const row = document.createElement("div");
        row.className = "business-owner-row";
        const name = document.createElement("strong");
        name.textContent = account.name || account.username;
        const details = document.createElement("small");
        const names = (account.businessIds || []).map(function (id) { return getState().businesses[id]?.name || id; });
        details.textContent = (account.email || account.username) + " · " + names.join(", ");
        const state = document.createElement("span");
        state.className = "account-role" + (account.active === false ? " is-disabled" : "");
        state.textContent = account.active === false ? "Disabled" : "Active";
        const stateButton = document.createElement("button");
        stateButton.type = "button";
        stateButton.className = "button button-soft";
        stateButton.textContent = account.active === false ? "Enable" : "Disable";
        stateButton.addEventListener("click", async function () {
          const enabling = account.active === false;
          stateButton.disabled = true;
          const result = await setAccountActive(account.id, enabling);
          stateButton.disabled = false;
          if (!result.ok) { notify(result.error); return; }
          renderBusinessOwners();
          notify(enabling ? "Business owner enabled." : "Business owner disabled.");
        });
        row.append(name, details, state, stateButton);
        list.appendChild(row);
      });
    }
    function updateBusinessControls() {
      const state = getState();
      document
        .querySelectorAll(".business-switcher")
        .forEach(function (select) {
          const selected = activeBusinessId();
          select.replaceChildren();
          const user = getCurrentUser();
          Object.values(state.businesses).filter(function (business) {
            return user?.role === "Admin" || (user?.businessIds || []).includes(business.id);
          }).forEach(function (business) {
            const option = document.createElement("option");
            option.value = business.id;
            option.textContent = business.name + " ▼";
            select.appendChild(option);
          });
          select.value = selected;
        });
      document
        .querySelectorAll(".brand span:last-child")
        .forEach(function (node) {
          node.textContent = getActiveBusiness().name;
        });
      document.querySelectorAll(".brand-seal").forEach(function (node) {
        node.style.backgroundColor = getActiveBusiness().accent || "";
      });
      const store = document.getElementById("productStoreInput");
      if (store) {
        store.replaceChildren();
        const option = document.createElement("option");
        option.value = getActiveBusiness().name;
        option.textContent = getActiveBusiness().name;
        store.appendChild(option);
      }
    }

    function refreshProfileForm() {
      const user = getCurrentUser();
      const profile = currentAccountProfile();
      profileNameInput.value = user?.name || profile.name || "";
      profileEmailInput.value = user?.email || profile.email;
      profileEmailInput.readOnly = true;
      profilePhoto = user?.photo || "";
      setAvatar(profilePhotoPreview, profile);
    }

    buttons.forEach(function (button) {
      button.addEventListener("click", function () {
        showView(button.dataset.panelTarget, true);
      });
    });
    window.addEventListener("hashchange", function () {
      showView(location.hash.slice(1), false);
    });
    document
      .getElementById("closeAccountDialogButton")
      .addEventListener("click", function () {
        accountDialog.close();
      });
    document
      .getElementById("cancelAccountButton")
      .addEventListener("click", function () {
        accountDialog.close();
      });
    function renderAccountBusinessOptions() {
      const container = document.getElementById("accountBusinessOptions");
      container.replaceChildren();
      const currentUser = getCurrentUser();
      Object.values(getState().businesses).filter(function (business) {
        return currentUser?.role === "Admin" || (currentUser?.businessIds || []).includes(business.id);
      }).forEach(function (business) {
        const label = document.createElement("label");
        label.className = "business-check-option";
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.name = "assignedBusiness";
        checkbox.value = business.id;
        checkbox.checked = business.id === activeBusinessId();
        const text = document.createElement("span");
        text.textContent = business.name;
        label.append(checkbox, text);
        container.appendChild(label);
      });
    }
    function openAccountDialog() {
      document.getElementById("accountForm").reset();
      document.getElementById("accountFormError").textContent = "";
      document.getElementById("accountPasswordInput").type = "password";
      document.getElementById("accountConfirmPasswordInput").type = "password";
      renderAccountBusinessOptions();
      accountDialog.showModal();
    }
    document
      .getElementById("accountShowPassword")
      .addEventListener("change", function () {
        const type = this.checked ? "text" : "password";
        document.getElementById("accountPasswordInput").type = type;
        document.getElementById("accountConfirmPasswordInput").type = type;
      });
    document
      .getElementById("generateAccountPassword")
      .addEventListener("click", function () {
        const value = "Staff-" + Math.random().toString(36).slice(2, 8) + "!";
        document.getElementById("accountPasswordInput").value = value;
        document.getElementById("accountConfirmPasswordInput").value = value;
      });
    document
      .getElementById("accountForm")
      .addEventListener("submit", async function (event) {
        event.preventDefault();
        const button = document.getElementById("saveAccountButton");
        if (button.disabled) return;
        button.disabled = true;
        const username = document
          .getElementById("accountUsernameInput")
          .value.trim();
        const name = document.getElementById("accountNameInput").value.trim();
        const email = document.getElementById("accountEmailInput").value.trim();
        const password = document.getElementById("accountPasswordInput").value;
        const confirm = document.getElementById(
          "accountConfirmPasswordInput",
        ).value;
        const businesses = Array.from(
          document.querySelectorAll("input[name='assignedBusiness']:checked"),
        ).map(function (input) {
          return input.value;
        });
        const error = document.getElementById("accountFormError");
        error.textContent = "";
        const accounts = read(keys.accounts, []);
        if (!/^[^\s]{3,20}$/.test(username))
          error.textContent =
            "Username must be 3 to 20 characters with no spaces.";
        else if (
          accounts.some(function (account) {
            return (
              (account.username || "").toLowerCase() === username.toLowerCase()
            );
          }) ||
          username.toLowerCase() === "admintm"
        )
          error.textContent = "That username is already in use.";
        else if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))
          error.textContent = "Enter a valid email address.";
        else if (
          accounts.some(function (account) {
            return (account.email || "").toLowerCase() === email.toLowerCase();
          })
        )
          error.textContent = "That email address is already in use.";
        else if (password.length < 8)
          error.textContent = "Password must be at least 8 characters.";
        else if (password !== confirm)
          error.textContent = "Passwords do not match.";
        else if (!businesses.length)
          error.textContent =
            "Assign this staff account to at least one business.";
        else if (!name) error.textContent = "Enter the staff member's name.";
        if (error.textContent) {
          button.disabled = false;
          return;
        }
        const result = await createStaffAccount({
          username: username,
          name: name,
          email: email,
          password: password,
          role: document.getElementById("accountRoleSelect").value || "Staff",
          businessIds: businesses,
        });
        if (!result.ok) {
          error.textContent = result.error;
          button.disabled = false;
          return;
        }
        button.disabled = false;
        accountDialog.close();
        renderAccounts();
        notify("Staff account created.");
      });
    document
      .getElementById("accountSearchInput")
      .addEventListener("input", renderAccounts);
    document
      .getElementById("createAccountButton")
      .addEventListener("click", openAccountDialog);
    document
      .getElementById("emptyCreateAccountButton")
      .addEventListener("click", openAccountDialog);
    document.getElementById("businessOwnerCreateForm")?.addEventListener("submit", async function (event) {
      event.preventDefault();
      const button = document.getElementById("businessOwnerCreateButton");
      const error = document.getElementById("businessOwnerCreateError");
      error.textContent = "";
      const businessName = document.getElementById("businessOwnerBusinessName").value.trim();
      const password = document.getElementById("businessOwnerPassword").value;
      const confirmPassword = document.getElementById("businessOwnerConfirmPassword").value;
      if (businessName.length < 2 || businessName.length > 40) error.textContent = "Business names must be 2 to 40 characters.";
      else if (Object.values(getState().businesses).some(function (business) { return business.name.toLowerCase() === businessName.toLowerCase(); })) error.textContent = "That business name is already in use.";
      else if (password.length < 8) error.textContent = "Password must be at least 8 characters.";
      else if (password !== confirmPassword) error.textContent = "Passwords do not match.";
      if (error.textContent) { error.hidden = false; return; }
      button.disabled = true;
      const result = await createStaffAccount({
        name: document.getElementById("businessOwnerName").value.trim(),
        username: document.getElementById("businessOwnerUsername").value.trim(),
        email: document.getElementById("businessOwnerEmail").value.trim(),
        password: password,
        role: "Owner",
        businessIds: [],
      });
      if (!result.ok) { button.disabled = false; error.textContent = result.error; error.hidden = false; return; }
      const businessResult = await createBusiness(businessName, "", result.account.uid, result.account);
      button.disabled = false;
      if (!businessResult.ok) {
        error.textContent = "Owner account was created, but its first business could not be linked: " + businessResult.error;
        error.hidden = false;
        return;
      }
      error.hidden = true;
      this.reset();
      updateBusinessControls();
      renderBusinessList();
      renderBusinessOwners();
      notify(result.account.uid
        ? "Business owner account created. They can add more businesses in Settings."
        : "Local demo owner created on this browser. Sign in with Firebase as a Team Admin to sync the account.");
    });
    document
      .getElementById("addBusinessButton")
      .addEventListener("click", function () {
        document.getElementById("businessForm").reset();
        document.getElementById("businessFormError").textContent = "";
        document.getElementById("businessDialog").showModal();
      });
    document
      .getElementById("closeBusinessDialog")
      .addEventListener("click", function () {
        document.getElementById("businessDialog").close();
      });
    document
      .getElementById("cancelBusinessButton")
      .addEventListener("click", function () {
        document.getElementById("businessDialog").close();
      });
    document
      .getElementById("businessForm")
      .addEventListener("submit", async function (event) {
        event.preventDefault();
        const button = document.getElementById("saveBusinessButton");
        if (button.disabled) return;
        button.disabled = true;
        const name = document.getElementById("businessNameInput").value.trim();
        const error = document.getElementById("businessFormError");
        error.textContent = "";
        if (name.length < 2 || name.length > 40)
          error.textContent = "Business names must be 2 to 40 characters.";
        else if (
          Object.values(getState().businesses).some(function (business) {
            return business.name.toLowerCase() === name.toLowerCase();
          })
        )
          error.textContent = "That business name is already in use.";
        if (error.textContent) {
          button.disabled = false;
          return;
        }
        const result = await createBusiness(
          name,
          document.getElementById("businessAccentInput").value,
        );
        if (!result.ok) {
          error.textContent = result.error;
          button.disabled = false;
          return;
        }
        updateBusinessControls();
        renderBusinessList();
        renderAccountBusinessOptions();
        renderBusinessOwners();
        button.disabled = false;
        document.getElementById("businessDialog").close();
        notify("Business added.");
      });
    function renderRequests() {
      const input = document.getElementById("requestSearchInput");
      let requests = remoteRequests || read("townMartRequests", []);
      if (!remoteRequests) {
        const cutoff = Date.now() - 30 * 24 * 60 * 60 * 1000;
        const retained = requests.filter(function (request) {
          if (request.status === "pending") return true;
          const resolved = new Date(request.resolvedAt || request.date || 0).getTime();
          return !Number.isFinite(resolved) || resolved >= cutoff;
        });
        if (retained.length !== requests.length) {
          write("townMartRequests", retained);
          requests = retained;
        }
      }
      const query = input.value.trim().toLowerCase();
      const matches = requests.filter(function (request) {
        return (request.name + " " + request.product + " " + request.status)
          .toLowerCase()
          .includes(query);
      });
      requestList.replaceChildren();
      requestEmpty.hidden = matches.length > 0;
      matches.forEach(function (request) {
        const row = document.createElement("article");
        row.className = "request-row";
        const header = document.createElement("div");
        header.className = "request-row-header";
        const name = document.createElement("strong");
        name.textContent = request.name;
        const date = document.createElement("time");
        date.textContent = request.date && Number.isFinite(new Date(request.date).getTime())
          ? new Date(request.date).toLocaleString()
          : "Just now";
        const queue = document.createElement("span");
        queue.className = "request-queue-number";
        queue.textContent = request.queueNumber ? "Request #" + request.queueNumber : "Staff request";
        header.append(name, queue, date);
        const body = document.createElement("div");
        body.className = "request-row-body";
        body.id = "requestDetails_" + request.id;
        if (request.photo) {
          body.classList.add("has-photo");
          const photo = document.createElement("img");
          photo.className = "request-photo-thumb";
          photo.src = request.photo;
          photo.alt = "Photo attached to request from " + request.name;
          photo.loading = "lazy";
          body.appendChild(photo);
        }
        const text = document.createElement("p");
        text.textContent = request.type + ": " + request.product;
        body.appendChild(text);
        const actions = document.createElement("div");
        actions.className = "request-actions";
        const detailsToggle = document.createElement("button");
        detailsToggle.type = "button";
        detailsToggle.className = "button button-soft request-details-toggle";
        detailsToggle.textContent = "Details";
        detailsToggle.setAttribute("aria-expanded", "false");
        detailsToggle.setAttribute("aria-controls", body.id);
        detailsToggle.addEventListener("click", function () {
          const expanded = row.classList.toggle("is-expanded");
          detailsToggle.textContent = expanded ? "Hide" : "Details";
          detailsToggle.setAttribute("aria-expanded", String(expanded));
        });
        actions.appendChild(detailsToggle);
        if (request.status === "pending") ["Approve", "Deny"].forEach(function (label) {
          const action = document.createElement("button");
          action.type = "button";
          action.className = "button " + (label === "Approve" ? "button-soft" : "button-cancel");
          action.textContent = label;
          action.addEventListener("click", async function () {
            action.disabled = true;
            const status = label === "Approve" ? "approved" : "denied";
            try {
              if (remoteRequests && typeof window.resolveRequestInFirestore === "function") {
                await window.resolveRequestInFirestore(activeBusinessId(), request.id, status);
              } else {
                request.status = status;
                request.resolvedAt = new Date().toISOString();
                write("townMartRequests", requests.map(function (item) { return item.id === request.id ? request : item; }));
                renderRequests();
              }
              notify(label === "Approve" ? "Request approved." : "Request denied.");
            } catch (error) {
              action.disabled = false;
              notify(error.message || "Could not update the request. Refresh and try again.");
            }
          });
          actions.appendChild(action);
        });
        const status = document.createElement("span");
        status.className = "request-status-badge";
        status.textContent = request.status === "pending" ? "Pending" : request.status;
        row.append(header, body, status, actions);
        requestList.appendChild(row);
      });
    }
    document.getElementById("requestSearchInput").addEventListener("input", renderRequests);
    if (typeof window.subscribeRequestsFromFirestore === "function") {
      window.subscribeRequestsFromFirestore(activeBusinessId(), function (requests) {
        remoteRequests = requests;
        const pending = requests.filter(function (request) { return request.status === "pending"; });
        const badge = document.getElementById("pendingRequestBadge");
        if (badge) {
          badge.textContent = String(pending.length);
          badge.hidden = pending.length === 0;
        }
        const pendingIds = new Set(pending.map(function (request) { return request.id; }));
        if (seenInitialRequests) {
          const arrived = pending.find(function (request) { return !lastPendingRequestIds.has(request.id); });
          if (arrived) notify("New staff request from " + arrived.name + ".");
        }
        seenInitialRequests = true;
        lastPendingRequestIds = pendingIds;
        renderRequests();
      }, function (error) {
        console.warn("Could not receive shared staff requests:", error);
        notify("Live staff requests are unavailable. Check the connection and try again.");
      });
    }
    document
      .getElementById("profilePictureInput")
      .addEventListener("change", function () {
        const file = this.files && this.files[0];
        if (!file) return;
        if (!file.type.startsWith("image/") || file.size > 1200000) {
          notify("Choose an image smaller than 1.2 MB.");
          this.value = "";
          return;
        }
        const reader = new FileReader();
        reader.onload = function () {
          adjustPhoto(String(reader.result || "")).then(function (adjusted) {
            if (!adjusted) return;
            profilePhoto = adjusted;
            const current = {
              name: profileNameInput.value || defaultProfile.name,
              photo: profilePhoto,
            };
            setAvatar(profilePhotoPreview, current);
          }).catch(function (error) {
            notify(error.message || "Could not adjust that photo.");
          });
        };
        reader.readAsDataURL(file);
      });
    profileForm.addEventListener("submit", async function (event) {
      event.preventDefault();
      const currentUser = getCurrentUser();
      const profile = {
        name: profileNameInput.value.trim(),
        email: currentUser?.email || profileEmailInput.value.trim(),
        photo: profilePhoto,
      };
      if (!profile.name) {
        profileNameInput.focus();
        return;
      }
      if (!currentUser) return;
      currentUser.name = profile.name;
      currentUser.photo = profile.photo;
      persistState();
      const status = document.getElementById("profileSaveMessage");
      status.textContent = "Saved on this browser.";
      if (currentUser.uid && window.auth?.currentUser?.uid === currentUser.uid && typeof window.updateAuthAccountProfile === "function") {
        try {
          await window.updateAuthAccountProfile(currentUser.uid, { name: profile.name, photo: profile.photo });
          status.textContent = "Saved to your shared account.";
        } catch (error) {
          status.textContent = "Saved on this browser; cloud profile sync failed: " + (error.message || "check Firestore rules");
        }
      }
      updateSharedProfile();
      notify(status.textContent.startsWith("Saved to") ? "Profile settings saved to your shared account." : "Profile settings saved on this browser.");
    });

    const preferences = Object.assign(
      { compactCards: false, lowStockThreshold: 5 },
      read(keys.preferences, {}),
    );
    const compact = document.getElementById("compactCardsInput");
    const threshold = document.getElementById("lowStockThresholdInput");
    const themeMode = document.getElementById("themeModeInput");
    themeMode.value = document.documentElement.dataset.theme || "light";
    themeMode.addEventListener("change", function () { setAppearance(themeMode.value); });
    compact.checked = Boolean(preferences.compactCards);
    threshold.value = String(preferences.lowStockThreshold);
    function savePreferences() {
      preferences.compactCards = compact.checked;
      preferences.lowStockThreshold = Math.max(
        0,
        Math.floor(Number(threshold.value) || 0),
      );
      write(keys.preferences, preferences);
    }
    compact.addEventListener("change", savePreferences);
    threshold.addEventListener("change", savePreferences);
    document.querySelectorAll("[data-clear-business-data]").forEach(function (button) {
      button.addEventListener("click", async function () {
        const kind = button.dataset.clearBusinessData;
        const business = getActiveBusiness();
        const labels = { products: "product and stock movement", history: "history", reports: "sales and report", requests: "request", all: "all product, stock, history, sales, and request" };
        const label = labels[kind];
        if (!label || !window.confirm("Clear " + label + " data for " + business.name + "? This cannot be undone.")) return;
        button.disabled = true;
        try {
          if (window.auth?.currentUser && typeof window.clearBusinessDataFromFirestore === "function") {
            await window.clearBusinessDataFromFirestore(business.id, kind);
          }
          if (kind === "products" || kind === "all") { business.items = []; business.stockMovements = []; business.categories = []; }
          if (kind === "history" || kind === "all") business.history = [];
          if (kind === "reports" || kind === "all") business.sales = [];
          if (kind === "requests" || kind === "all") business.requests = [];
          persistState();
          if (kind === "products" || kind === "all") window.dispatchEvent(new Event("townmart:products-updated"));
          if (kind === "requests" || kind === "all") remoteRequests = null;
          window.dispatchEvent(new Event("townmart:business-data-updated"));
          if (kind === "requests" || kind === "all") document.getElementById("requestSearchInput")?.dispatchEvent(new Event("input"));
          notify(kind === "all" ? "Business data reset." : "Business " + label + " data cleared.");
        } catch (error) {
          notify(error.message || "Could not clear the shared business data.");
        } finally { button.disabled = false; }
      });
    });
    refreshProfileForm();
    updateSharedProfile();
    renderAccounts();
    loadBusinessStaffAccounts();
    renderBusinessList();
    updateBusinessControls();
    document
      .getElementById("requestSearchInput")
      .dispatchEvent(new Event("input"));
    renderBusinessOwners();
    showView(location.hash.slice(1) || (isTeamAdmin ? "accountsView" : "settingsView"), false);
  }

  function bootApplication() {
  const pageName = location.pathname.split("/").pop().toLowerCase();
  if (pageName === "owner.html") {
    initOwner();
    return;
  }
  const currentUser = protectRoute();
  if (document.body.classList.contains("login-body")) {
    initLogin();
    return;
  }
  if (!currentUser) return;
  if (
    ["", "index.html"].includes(
      location.pathname.split("/").pop().toLowerCase(),
    )
  ) {
    location.replace(
      ["Admin", "Owner"].includes(currentUser.role) ? "dashboard.html" : "StaffDashboard.html",
    );
    return;
  }
  window.addEventListener("storage", function (event) { if (event.key === stateKey) memoryState = null; });
  addAppChrome(currentUser);
  updateSharedProfile();
  syncActiveBusinessProducts();
  initStaffDashboard();
  initStaffRequest();
  initInventory();
  initProducts();
  initCheckout();
  initHistory();
  initPanel();
  }

  const firebaseExpected = Array.from(document.scripts).some(function (script) {
    return script.type === "module" && script.src.includes("firebase.js");
  });
  if (!firebaseExpected || window.townMartFirebaseReady) {
    bootApplication();
  } else {
    let booted = false;
    const start = function () {
      if (booted) return;
      booted = true;
      bootApplication();
    };
    window.addEventListener("townmart-firebase-ready", start, { once: true });
    window.setTimeout(start, 3000);
  }
})();
