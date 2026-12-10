--!strict
--[[
	ProductPrice

	Robux prices of developer products and game passes, looked up once and
	cached for the session. Get yields on the first lookup of an id; nil means
	the id is 0 (not created yet) or the lookup failed (it's retried next time).
]]

local MarketplaceService = game:GetService("MarketplaceService")

local ProductPrice = {}

local cache: { [string]: number } = {}

function ProductPrice.Get(id: number, infoType: Enum.InfoType?): number?
	if typeof(id) ~= "number" or id <= 0 then
		return nil
	end
	local kind = infoType or Enum.InfoType.Product
	local key = `{kind.Name}:{id}`
	if cache[key] == nil then
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, kind)
		if ok and info and typeof(info.PriceInRobux) == "number" then
			cache[key] = info.PriceInRobux
		end
	end
	return cache[key]
end

return ProductPrice
