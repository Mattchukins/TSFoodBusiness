# Read-only public menu — staging acceptance

The customer menu is a **development-only opt-in**. No publishing control exists yet: when enabled, any connected player who knows a business UUID can view its saved recipe names and prices. **Do not use it in production.** This is not checkout, ordering, stock availability or an advertised complete POS.

## Setup

1. In a disposable FiveM staging environment, back up the database. Apply the current `sql/install.sql`, ensure the schema gate succeeds, and build the NUI: `cd web && npm ci && npm run check && npm run build`.
2. Keep `orders`, `finance` and `kitchen` disabled unless separately verified; temporarily set `FoodBusiness.Modules.publicMenus = true` and restart.
3. Use an authorized owner to create a business and at least one recipe. Record the UUID and saved recipe prices.
4. As an unrelated connected character, run `/foodbusiness_menu <business UUID>`. Confirm recipe names/prices match the database and that no ingredient list or private owner/staff fields are returned.
5. From a separate client-side resource, call `exports['ts-foodbusiness']:OpenBusinessMenu(businessId)` with a valid UUID. Confirm the screen opens and returns `true`.
6. Test Escape, close, focus return, Tab/Shift+Tab containment, repeated open, empty catalogue, long names and the 100-item limit. Verify no menu action places an order or removes money/stock.
7. Test nonexistent/invalid UUID, corrupt stored price data, delayed database response, source disconnect and character identity changes. Confirm failure is visible without stale-menu display.
8. Set `publicMenus = false`, restart, and confirm the export returns false and the command refuses to open the menu.
9. Repeat on ESX, QBCore and QBox, recording exact framework, ox resources and server artifact versions, screenshots, SQL before/after and console logs.

## Sign-off

Mark each case PASS/FAIL/BLOCKED with dated evidence. Automated Lua mocks and TypeScript CI only validate code contracts. They do **not** prove FiveM runtime behaviour, UI focus release or customer business workflows.
