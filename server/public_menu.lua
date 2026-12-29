-- Read-only customer catalogue. No inventory, payment or order mutations.
PublicMenu = {}

local function validText(value, limit)
    return type(value) == 'string' and #value >= 2 and #value <= limit
        and not value:find('[%c]')
end

local function validPrice(value)
    local number = tonumber(value)
    return number ~= nil and number == math.floor(number)
        and number >= 1 and number <= 10000000
end

function PublicMenu.handle(src, actor, data)
    if not FoodBusiness.Modules.publicMenus or not FoodBusiness.Modules.recipes
        or not FoodBusiness.Modules.businesses then
        return { ok = false, error = 'menus_disabled' }
    end
    if type(data) ~= 'table' or not FoodBusiness.validJobId(data.businessId) then
        return { ok = false, error = 'invalid_payload' }
    end
    for key in pairs(data) do
        if key ~= 'businessId' then return { ok = false, error = 'invalid_payload' } end
    end
    if not validText(actor, 80) then
        return { ok = false, error = 'identity_unavailable' }
    end
    local initial = Framework.player(src)
    if not initial or initial.id ~= actor then
        return { ok = false, error = 'identity_unavailable' }
    end
    local ok, result = pcall(function()
        local business = MySQL.single.await(
            'SELECT id, name, type FROM tsfb_businesses WHERE id = ?',
            { data.businessId })
        if not business then return { ok = false, error = 'not_found' } end
        if business.id ~= data.businessId or not validText(business.name, 80)
            or not validText(business.type, 24) then
            return { ok = false, error = 'database_error' }
        end
        local rows = MySQL.query.await([[
            SELECT id, name, price_cents FROM tsfb_recipes
            WHERE business_id = ? ORDER BY name, id LIMIT 100
        ]], { data.businessId })
        if type(rows) ~= 'table' or #rows > 100 then
            return { ok = false, error = 'database_error' }
        end
        local recipes = {}
        for index, item in ipairs(rows) do
            if not FoodBusiness.validJobId(item.id) or not validText(item.name, 80)
                or not validPrice(item.price_cents) then
                return { ok = false, error = 'database_error' }
            end
            recipes[index] = { id = item.id, name = item.name,
                priceCents = tonumber(item.price_cents) }
        end
        local current = Framework.player(src)
        if not current or current.id ~= actor then
            return { ok = false, error = 'identity_unavailable' }
        end
        return { ok = true, menu = { businessId = business.id,
            businessName = business.name, businessType = business.type,
            recipes = recipes } }
    end)
    return ok and result or { ok = false, error = 'database_error' }
end
