dofile('shared/jobs.lua')
FoodBusiness.Modules = { publicMenus = true, recipes = true, businesses = true }
local businessId = '12345678-1234-1234-1234-123456789abc'
local recipeId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
local actor = 'character-one'
local current = actor
Framework = { player = function(src) return src == 42 and { id = current } or nil end }
local fail, missing, badPrice, changed = false, false, false, false
local lookups = 0
MySQL = {
    single = { await = function(sql, values)
        lookups = lookups + 1
        assert(sql:find('WHERE id = ?', 1, true))
        assert(#values == 1 and values[1] == businessId)
        if fail then error('database unavailable') end
        return not missing and { id = businessId, name = 'Harbour Cafe', type = 'cafe' } or nil
    end },
    query = { await = function(sql, values)
        assert(sql:find('WHERE business_id = ?', 1, true))
        assert(#values == 1 and values[1] == businessId)
        if changed then current = 'character-two' end
        return { { id = recipeId, name = 'Coffee', price_cents = badPrice and -1 or 450 } }
    end },
}
dofile('server/public_menu.lua')
local data = { businessId = businessId }
local result = PublicMenu.handle(42, actor, data)
assert(result.ok and result.menu.businessName == 'Harbour Cafe')
assert(#result.menu.recipes == 1 and result.menu.recipes[1].priceCents == 450)
assert(result.menu.recipes[1].name == 'Coffee')
assert(result.menu.recipes[1].ingredients == nil)
assert(PublicMenu.handle(42, actor, { businessId = 'not-uuid' }).error == 'invalid_payload')
assert(PublicMenu.handle(42, actor, { businessId = businessId, ownerId = actor }).error == 'invalid_payload')
assert(PublicMenu.handle(42, 'wrong-character', data).error == 'identity_unavailable')
assert(PublicMenu.handle(0, actor, data).error == 'identity_unavailable')
missing = true
assert(PublicMenu.handle(42, actor, data).error == 'not_found')
missing = false
badPrice = true
assert(PublicMenu.handle(42, actor, data).error == 'database_error')
badPrice = false
changed = true
assert(PublicMenu.handle(42, actor, data).error == 'identity_unavailable')
changed = false
current = actor
fail = true
assert(PublicMenu.handle(42, actor, data).error == 'database_error')
fail = false
FoodBusiness.Modules.publicMenus = false
local before = lookups
assert(PublicMenu.handle(42, actor, data).error == 'menus_disabled')
assert(lookups == before)
print('read-only public menu, identity and disabled-by-default tests passed')
