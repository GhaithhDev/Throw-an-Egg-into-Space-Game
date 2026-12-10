--!strict
--[[
	TemplateLoansConfig

	The animal and egg templates live in ServerStorage.ServerAssets, so no
	client loads all of them. When a client needs one to show (the placement
	ghost, the fuse reveal), it asks TemplateLoansService, which copies that
	one model into a folder in the player's PlayerGui. Only that player gets
	the copy, and it stays there for the rest of their session, so asking for
	it again costs nothing.
]]

local TemplateLoansConfig = {}

-- Name of the Folder in the player's PlayerGui that holds their copies.
TemplateLoansConfig.FOLDER_NAME = "TemplateLoans"

-- Seconds the client waits for a requested copy to arrive before it gives up
-- and shows the moment without that model.
TemplateLoansConfig.AWAIT_TIMEOUT = 5

-- Longest animal or egg name the server will look up, in characters.
TemplateLoansConfig.MAX_NAME_LENGTH = 64

-- Most different models one player can borrow in a session. Normal play only
-- borrows what the player places or fuses; this stops a client from pulling
-- the whole catalogue (about 580 models) down at once.
TemplateLoansConfig.MAX_LOANS_PER_PLAYER = 120

-- Most requests per player per second; more than that are refused.
TemplateLoansConfig.MAX_REQUESTS_PER_SECOND = 10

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
