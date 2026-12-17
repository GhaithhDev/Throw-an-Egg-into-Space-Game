--!strict
--[[
	TemplateLoansConfig

	The animal and egg templates live in ServerStorage.ServerAssets, so no
	client loads all of them. When a client needs one to show (the placement
	ghost, the thrown eggs, the hatched animal, the fuse reveal), it asks TemplateLoansService, which copies that
	one model into a folder in the player's PlayerGui. Only that player gets
	the copy, and it stays there, so asking for it again costs nothing.
]]

local TemplateLoansConfig = {}

-- Name of the Folder in the player's PlayerGui that holds their copies.
TemplateLoansConfig.FOLDER_NAME = "TemplateLoans"

-- Seconds the client waits for a requested copy to arrive before it gives up
-- and shows the moment without that model.
TemplateLoansConfig.AWAIT_TIMEOUT = 5

-- Longest animal or egg name the server will look up, in characters.
TemplateLoansConfig.MAX_NAME_LENGTH = 64

-- Most models one player holds at a time, so a long session (or a client asking
-- for the whole catalogue of about 580) doesn't fill their memory. Past this, the
-- oldest animal copy is dropped; it's lent again if it's needed.
TemplateLoansConfig.MAX_LOANS_PER_PLAYER = 120

-- Most requests per player per second; more than that are refused. Joining asks
-- for every area's egg at once (ThrowProps.LoadEggs), so keep it well over the
-- number of areas.
TemplateLoansConfig.MAX_REQUESTS_PER_SECOND = 40

-- What can be asked for: the ServerStorage.ServerAssets folder each kind is read from.
TemplateLoansConfig.Kinds = {
	Animal = "Animals",
	Egg = "Eggs",
}

export type Kind = "Animal" | "Egg"

-- The copy's name in the folder. Both sides build it the same way, so the
-- client knows which child to wait for. `mutation` must already be cleaned
-- (MutationsConfig.Clean), so an unknown one names the normal model.
function TemplateLoansConfig.Key(kind: Kind, name: string, mutation: string?): string
	return `{kind}|{name}|{mutation or ""}`
end

return TemplateLoansConfig
