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

-- Price-only cart snapshot. A quote cannot be used as a payment authorization.
-- Future checkout must recompute prices and make a durable order/settlement.
function PublicMenu.quote(src, actor, data)
    if not FoodBusiness.Modules.publicMenus or not FoodBusiness.Modules.recipes
        or not FoodBusiness.Modules.businesses then
        return { ok = false, error = 'menus_disabled' }
    end
    if type(data) ~= 'table' or not FoodBusiness.validJobId(data.businessId)
        or type(data.items) ~= 'table' or #data.items < 1 or #data.items > 16 then
        return { ok = false, error = 'invalid_payload' }
    end
    for key in pairs(data) do
        if key ~= 'businessId' and key ~= 'items' then
            return { ok = false, error = 'invalid_payload' }
        end
    end
    local count, seen = 0, {}
    for index, line in pairs(data.items) do
        count = count + 1
        if type(index) ~= 'number' or index ~= math.floor(index)
            or index < 1 or index > #data.items
            or type(line) ~= 'table' or not FoodBusiness.validJobId(line.recipeId)
            or type(line.quantity) ~= 'number'
            or line.quantity ~= math.floor(line.quantity)
            or line.quantity < 1 or line.quantity > 20 or seen[line.recipeId] then
            return { ok = false, error = 'invalid_payload' }
        end
        for key in pairs(line) do
            if key ~= 'recipeId' and key ~= 'quantity' then
                return { ok = false, error = 'invalid_payload' }
            end
        end
        seen[line.recipeId] = true
    end
    if count ~= #data.items then return { ok = false, error = 'invalid_payload' } end
    for index = 1, #data.items do
        if not data.items[index] then return { ok = false, error = 'invalid_payload' } end
    end
    if not validText(actor, 80) then return { ok = false, error = 'identity_unavailable' } end
    local initial = Framework.player(src)
    if not initial or initial.id ~= actor then
        return { ok = false, error = 'identity_unavailable' }
    end

    local placeholders, params = {}, { data.businessId }
    for _, line in ipairs(data.items) do
        placeholders[#placeholders + 1] = '?'
        params[#params + 1] = line.recipeId
    end
    local query = 'SELECT id, name, price_cents FROM tsfb_recipes WHERE business_id = ? AND id IN ('
        .. table.concat(placeholders, ',') .. ') LIMIT 16'
    local ok, result = pcall(function()
        local rows = MySQL.query.await(query, params)
        if type(rows) ~= 'table' or #rows > #data.items then
            return { ok = false, error = 'database_error' }
        end
        local prices = {}
        for _, row in ipairs(rows) do
            if not seen[row.id] or prices[row.id] or not validText(row.name, 80)
                or not validPrice(row.price_cents) then
                return { ok = false, error = 'database_error' }
            end
            prices[row.id] = { name = row.name, unitPriceCents = tonumber(row.price_cents) }
        end
        local lines, totalCents = {}, 0
        for _, line in ipairs(data.items) do
            local item = prices[line.recipeId]
            if not item then return { ok = false, error = 'not_found' } end
            local lineTotal = item.unitPriceCents * line.quantity
            totalCents = totalCents + lineTotal
            lines[#lines + 1] = { recipeId = line.recipeId, name = item.name,
                quantity = line.quantity, unitPriceCents = item.unitPriceCents,
                lineTotalCents = lineTotal }
        end
        local current = Framework.player(src)
        if not current or current.id ~= actor then
            return { ok = false, error = 'identity_unavailable' }
        end
        return { ok = true, cartQuote = { businessId = data.businessId,
            lines = lines, totalCents = totalCents } }
    end)
    return ok and result or { ok = false, error = 'database_error' }
end
