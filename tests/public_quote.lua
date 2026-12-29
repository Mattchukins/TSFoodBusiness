dofile('shared/jobs.lua')
FoodBusiness.Modules = { publicMenus = true, recipes = true, businesses = true }
local business = '12345678-1234-1234-1234-123456789abc'
local a = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'
local b = 'bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee'
local src, actor, identity, seenSQL = 42, 'person-one', 'person-one', ''
Framework = { player = function(source) return source == src and { id = identity } or nil end }
local broken, missing, changed, invalid = false, false, false, false
MySQL = { query = { await = function(sql, params)
    seenSQL = sql
    assert(sql:find('WHERE business_id = ? AND id IN (?,?) LIMIT 16', 1, true))
    assert(params[1] == business and params[2] == a and params[3] == b)
    if broken then error('database down') end
    if changed then identity = 'person-two' end
    if missing then return { { id = a, name = 'Coffee', price_cents = 450 } } end
    return { { id = a, name = 'Coffee', price_cents = invalid and -3 or 450 },
        { id = b, name = 'Cake', price_cents = 1200 } }
end } }
dofile('server/public_menu.lua')
local lines = { { recipeId = a, quantity = 2 }, { recipeId = b, quantity = 1 } }
local request = { businessId = business, items = lines }
local result = PublicMenu.quote(src, actor, request)
assert(result.ok and result.cartQuote.totalCents == 2100)
assert(result.cartQuote.businessId == business)
assert(#result.cartQuote.lines == 2)
assert(result.cartQuote.lines[1].unitPriceCents == 450)
assert(result.cartQuote.lines[1].lineTotalCents == 900)
assert(result.cartQuote.lines[2].lineTotalCents == 1200)
assert(result.cartQuote.receipt == nil and result.cartQuote.payment == nil)
assert(PublicMenu.quote(src, actor, { businessId = business, items = {} }).error == 'invalid_payload')
assert(PublicMenu.quote(src, actor, { businessId = business, items = lines, totalCents = 1 }).error == 'invalid_payload')
assert(PublicMenu.quote(src, actor, { businessId = business, items = { lines[1], lines[1] } }).error == 'invalid_payload')
assert(PublicMenu.quote(src, actor, { businessId = business, items = { { recipeId = a, quantity = 0 } } }).error == 'invalid_payload')
assert(PublicMenu.quote(src, actor, { businessId = business, items = { { recipeId = a, quantity = 21 } } }).error == 'invalid_payload')
assert(PublicMenu.quote(src, actor, { businessId = business, items = { { recipeId = a, quantity = 1, priceCents = 1 } } }).error == 'invalid_payload')
assert(PublicMenu.quote(src, 'forged', request).error == 'identity_unavailable')
local sparse = { [1] = lines[1], [3] = lines[2] }
assert(PublicMenu.quote(src, actor, { businessId = business, items = sparse }).error == 'invalid_payload')
missing = true
assert(PublicMenu.quote(src, actor, request).error == 'not_found')
missing = false
invalid = true
assert(PublicMenu.quote(src, actor, request).error == 'database_error')
invalid = false
changed = true
assert(PublicMenu.quote(src, actor, request).error == 'identity_unavailable')
changed = false
identity = actor
broken = true
assert(PublicMenu.quote(src, actor, request).error == 'database_error')
broken = false
FoodBusiness.Modules.publicMenus = false
assert(PublicMenu.quote(src, actor, request).error == 'menus_disabled')
print('read-only server-priced cart quote and adversarial payload tests passed')
