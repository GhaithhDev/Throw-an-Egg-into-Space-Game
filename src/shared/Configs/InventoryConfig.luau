local InventoryConfig = {}

InventoryConfig.CATEGORY_ATTRIBUTE = "Category"
InventoryConfig.RARITY_ATTRIBUTE = "Rarity"
InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE = "ActiveCategory"

InventoryConfig.Categories = {
	Pets = "Pets",
}

InventoryConfig.DEFAULT_CATEGORY = InventoryConfig.Categories.Pets

-- Most animals a player can carry (InventoryAnimals, one Backpack Tool each).
-- A throw or a received gift is refused at this many, so saved data and the
-- Tools rebuilt on every respawn can't grow without end; selling or placing
-- makes room.
InventoryConfig.MAX_ANIMALS = 100

return InventoryConfig
