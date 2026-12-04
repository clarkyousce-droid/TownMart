/* DEMO CREDENTIALS - replace with real auth + hashed passwords before production. */
window.INVENTORY_MOCK_DATA = {
  businesses: [
    {
      id: "townmart",
      name: "Town Mart",
      createdAt: "2026-01-01T00:00:00.000Z",
      accent: "#e77c1f",
    },
    {
      id: "tagpuan",
      name: "Tagpuan",
      createdAt: "2026-01-01T00:00:00.000Z",
      accent: "#71834e",
    },
  ],
  admin: {
    id: "admin-tm",
    username: "adminTM",
    password: "adminadmin123",
    name: "Admin Name",
    email: "admin@townmart.com",
    role: "Admin",
    active: true,
    businessIds: ["townmart", "tagpuan"],
  },
};
