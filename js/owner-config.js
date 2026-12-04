/*
 * Admin Panel access configuration.
 *
 * A blank apiBaseUrl enables only the local demo access-code check on
 * localhost. For deployed use, configure the Admin API URL and set
 * OWNER_ACCESS_CODE on that server; never publish the real code here.
 *
 * This file is public. The accessCode below is a demonstration code only;
 * deployed code verification must use the server-side /api/owner/login route.
 */
window.INVENTORY_OWNER_CONFIG = {
  apiBaseUrl: "",
  accessCode: "TM-OWNER-9F3C7A1E",
  unlockMinutes: 30,
};
